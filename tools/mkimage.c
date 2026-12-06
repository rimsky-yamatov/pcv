/* mkimage: build PC-V disk images (no scripting languages needed).
 *
 *   mkimage boot <out.img> <mbr.bin> <stage2.bin> <kernel.bin> [rootdir]
 *       Bootable 16 MiB image: MBR, stage2 (LBA 1), kernel (LBA 64),
 *       FAT16 partition (label PCV) from LBA 2048, filled from rootdir.
 *   mkimage data <out.img> <size-MiB> [rootdir]
 *       Persistent data disk: empty MBR + one FAT16 partition labelled
 *       PCVDATA. PC-V mounts a disk with that label as its writable volume.
 *
 * FAT16 formatting and file copying use mkfs.fat and mtools.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#define SECTOR 512
#define PART_START 2048
#define KERNEL_LBA 64
#define KERNEL_MAX_SECTORS (PART_START - KERNEL_LBA)
#define STAGE2_LBA 1

static void die(const char *msg, const char *arg)
{
    fprintf(stderr, "mkimage: %s%s%s\n", msg, arg ? ": " : "", arg ? arg : "");
    exit(1);
}

static uint8_t *slurp(const char *path, size_t *len)
{
    FILE *f = fopen(path, "rb");
    if (!f)
        die("cannot open", path);
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    uint8_t *buf = malloc(n ? n : 1);
    if (!buf || fread(buf, 1, n, f) != (size_t)n)
        die("cannot read", path);
    fclose(f);
    *len = (size_t)n;
    return buf;
}

static void put32(uint8_t *p, uint32_t v)
{
    p[0] = v & 0xFF;
    p[1] = (v >> 8) & 0xFF;
    p[2] = (v >> 16) & 0xFF;
    p[3] = (v >> 24) & 0xFF;
}

static void write_at(FILE *f, long off, const void *data, size_t len)
{
    if (fseek(f, off, SEEK_SET) != 0 || fwrite(data, 1, len, f) != len)
        die("write failed", NULL);
}

static void create_blank(const char *path, uint64_t sectors)
{
    FILE *f = fopen(path, "wb");
    if (!f)
        die("cannot create", path);
    if (fseek(f, (long)(sectors * SECTOR - 1), SEEK_SET) != 0 || fputc(0, f) == EOF)
        die("cannot size", path);
    fclose(f);
}

static void partition_entry(uint8_t *mbr, int active, uint32_t start, uint32_t size)
{
    uint8_t *e = mbr + 446;
    e[0] = active ? 0x80 : 0x00;
    e[1] = 0xFE; e[2] = 0xFF; e[3] = 0xFF;      /* CHS: use LBA */
    e[4] = 0x06;                                 /* FAT16 */
    e[5] = 0xFE; e[6] = 0xFF; e[7] = 0xFF;
    put32(e + 8, start);
    put32(e + 12, size);
    mbr[510] = 0x55;
    mbr[511] = 0xAA;
}

static int sectors_per_cluster(uint32_t mib)
{
    if (mib <= 100) return 4;
    if (mib <= 250) return 8;
    if (mib <= 500) return 16;
    return 32;
}

static void format_fat(const char *img, uint32_t part_sectors, const char *label, int spc)
{
    char cmd[1024];
    snprintf(cmd, sizeof cmd,
             "mkfs.fat -F 16 -s %d -S 512 -n %s --offset %d '%s' %u >/dev/null",
             spc, label, PART_START, img, part_sectors / 2);
    if (system(cmd) != 0)
        die("mkfs.fat failed", NULL);
}

static void copy_tree(const char *img, const char *root)
{
    struct stat st;
    if (!root || stat(root, &st) != 0 || !S_ISDIR(st.st_mode))
        return;
    char cmd[2048];
    snprintf(cmd, sizeof cmd,
             "ls '%s' | grep -q . && MTOOLS_SKIP_CHECK=1 mcopy -i '%s@@%d' -s -Q -o '%s'/* ::/ 2>/dev/null; true",
             root, img, PART_START * SECTOR, root);
    if (system(cmd) != 0)
        die("mcopy failed", NULL);
}

static int cmd_boot(int argc, char **argv)
{
    if (argc < 6)
        die("usage: mkimage boot out.img mbr.bin stage2.bin kernel.bin [rootdir]", NULL);
    const char *out = argv[2];
    size_t mbr_len, s2_len, k_len;
    uint8_t *mbr = slurp(argv[3], &mbr_len);
    uint8_t *s2 = slurp(argv[4], &s2_len);
    uint8_t *kern = slurp(argv[5], &k_len);
    if (mbr_len != SECTOR)
        die("mbr.bin must be exactly 512 bytes", NULL);
    uint32_t ksec = (uint32_t)((k_len + SECTOR - 1) / SECTOR);
    if (ksec > KERNEL_MAX_SECTORS)
        die("kernel too large (it must fit between LBA 64 and the FAT partition)", NULL);
    if (s2_len < 8 || s2_len > 32 * SECTOR)
        die("stage2.bin has an unexpected size", NULL);

    const uint32_t total = 32768;
    create_blank(out, total);
    partition_entry(mbr, 1, PART_START, total - PART_START);
    put32(s2 + 4, ksec);                         /* kernel_sectors field */
    FILE *f = fopen(out, "r+b");
    if (!f)
        die("cannot reopen", out);
    write_at(f, 0, mbr, SECTOR);
    write_at(f, STAGE2_LBA * SECTOR, s2, s2_len);
    write_at(f, KERNEL_LBA * SECTOR, kern, k_len);
    fclose(f);
    format_fat(out, total - PART_START, "PCV", 4);
    copy_tree(out, argc > 6 ? argv[6] : NULL);
    printf("built %s (kernel %u sectors)\n", out, ksec);
    return 0;
}

static int cmd_data(int argc, char **argv)
{
    if (argc < 4)
        die("usage: mkimage data out.img size-MiB [rootdir]", NULL);
    const char *out = argv[2];
    uint32_t mib = (uint32_t)atoi(argv[3]);
    if (mib < 10 || mib > 2000)
        die("size must be between 10 and 2000 MiB", NULL);
    uint32_t total = mib * 2048;
    create_blank(out, total);
    uint8_t mbr[SECTOR];
    memset(mbr, 0, sizeof mbr);
    partition_entry(mbr, 0, PART_START, total - PART_START);
    FILE *f = fopen(out, "r+b");
    if (!f)
        die("cannot reopen", out);
    write_at(f, 0, mbr, SECTOR);
    fclose(f);
    format_fat(out, total - PART_START, "PCVDATA", sectors_per_cluster(mib));
    copy_tree(out, argc > 4 ? argv[4] : NULL);
    printf("built %s (%u MiB persistent data disk, label PCVDATA)\n", out, mib);
    return 0;
}

int main(int argc, char **argv)
{
    if (argc >= 2 && strcmp(argv[1], "boot") == 0)
        return cmd_boot(argc, argv);
    if (argc >= 2 && strcmp(argv[1], "data") == 0)
        return cmd_data(argc, argv);
    die("usage: mkimage boot|data ...", NULL);
    return 1;
}
