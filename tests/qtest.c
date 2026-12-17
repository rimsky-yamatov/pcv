/* qtest: PC-V test runner written in C. Boots disk images in QEMU, drives the
 * monitor (keyboard/mouse/screendump) and checks serial output and pixels.
 *
 *   qtest suite <boot.img> <dir>            run the .bas files in <dir>, compare with .out files
 *   qtest record <boot.img> <prog.bas> <out> run one program and store its output as expected
 *   qtest shot  <boot.img> <out.ppm> <secs> [type:TEXT ...]
 *   qtest edit  <boot.img>                  BASIC screen editor test
 *   qtest gui   <boot.img>                  desktop smoke test (pixel checks)
 *   qtest persist <boot.img|boot.iso> <data.img>   data disk survives reboots
 */
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define PART_OFFSET (2048 * 512)
#define MAX_JOBS 4

static const char *qemu_bin(void)
{
    const char *e = getenv("QEMU");
    return e ? e : "qemu-system-x86_64";
}

static void msleep(int ms)
{
    struct timespec ts = {ms / 1000, (ms % 1000) * 1000000L};
    nanosleep(&ts, NULL);
}

static double now_s(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

/* ---------------- QEMU process ---------------- */
struct vm {
    pid_t pid;
    FILE *mon;
    char serial[256];
};

static int run_cmd(const char *fmt, ...)
{
    char cmd[2048];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(cmd, sizeof cmd, fmt, ap);
    va_end(ap);
    return system(cmd);
}

static int vm_start(struct vm *vm, const char *boot, const char *data)
{
    int pipefd[2];
    if (pipe(pipefd) != 0)
        return -1;
    snprintf(vm->serial, sizeof vm->serial, "/tmp/qtest_%d_%ld.serial", getpid(), (long)clock());
    unlink(vm->serial);
    int is_iso = strlen(boot) > 4 && strcmp(boot + strlen(boot) - 4, ".iso") == 0;
    char boot_arg[600], data_arg[600], serial_arg[300];
    if (is_iso)
        snprintf(boot_arg, sizeof boot_arg, "%s", boot);
    else
        snprintf(boot_arg, sizeof boot_arg, "file=%s,format=raw,if=ide,index=0", boot);
    snprintf(data_arg, sizeof data_arg, "file=%s,format=raw,if=ide,index=1", data ? data : "");
    snprintf(serial_arg, sizeof serial_arg, "file:%s", vm->serial);
    vm->pid = fork();
    if (vm->pid == 0) {
        dup2(pipefd[0], 0);
        close(pipefd[0]);
        close(pipefd[1]);
        int nul = open("/dev/null", O_WRONLY);
        dup2(nul, 1);
        dup2(nul, 2);
        const char *argv[24];
        int n = 0;
        argv[n++] = qemu_bin();
        if (is_iso) {
            argv[n++] = "-cdrom";
            argv[n++] = boot_arg;
            argv[n++] = "-boot";
            argv[n++] = "d";
        } else {
            argv[n++] = "-drive";
            argv[n++] = boot_arg;
        }
        if (data) {
            argv[n++] = "-drive";
            argv[n++] = data_arg;
        }
        argv[n++] = "-display"; argv[n++] = "none";
        argv[n++] = "-serial";  argv[n++] = serial_arg;
        argv[n++] = "-monitor"; argv[n++] = "stdio";
        argv[n++] = "-m";       argv[n++] = "128";
        argv[n++] = "-no-reboot";
        argv[n] = NULL;
        execvp(argv[0], (char *const *)argv);
        _exit(127);
    }
    close(pipefd[0]);
    vm->mon = fdopen(pipefd[1], "w");
    setvbuf(vm->mon, NULL, _IOLBF, 0);
    return 0;
}

static void mon(struct vm *vm, const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    vfprintf(vm->mon, fmt, ap);
    va_end(ap);
    fputc('\n', vm->mon);
    fflush(vm->mon);
}

static void vm_stop(struct vm *vm)
{
    mon(vm, "quit");
    fclose(vm->mon);
    for (int i = 0; i < 50; i++) {
        int st;
        if (waitpid(vm->pid, &st, WNOHANG) == vm->pid)
            goto done;
        msleep(100);
    }
    kill(vm->pid, SIGKILL);
    waitpid(vm->pid, NULL, 0);
done:;
}

/* read the whole serial log with CRs removed */
static char *serial_text(struct vm *vm)
{
    FILE *f = fopen(vm->serial, "rb");
    char *buf = calloc(1, 1 << 20);
    size_t n = 0;
    if (f) {
        int c;
        while ((c = fgetc(f)) != EOF && n < (1 << 20) - 1)
            if (c != '\r')
                buf[n++] = (char)c;
        fclose(f);
    }
    buf[n] = 0;
    /* drop the kernel's early boot log lines (they contain machine-specific numbers) */
    char *start = buf;
    while (!strncmp(start, "PC-V kernel starting\n", 21) || !strncmp(start, "heap region", 11)) {
        char *nl = strchr(start, '\n');
        if (!nl)
            break;
        start = nl + 1;
    }
    if (start != buf)
        memmove(buf, start, strlen(start) + 1);
    return buf;
}

static int wait_serial_end(struct vm *vm, const char *needle, double timeout)
{
    double end = now_s() + timeout;
    size_t nl = strlen(needle);
    while (now_s() < end) {
        char *t = serial_text(vm);
        size_t l = strlen(t);
        int ok = l >= nl && strcmp(t + l - nl, needle) == 0;
        free(t);
        if (ok)
            return 1;
        msleep(200);
    }
    return 0;
}

/* ---------------- keyboard / mouse ---------------- */
static const char *key_name(char c, char *buf)
{
    if (c >= 'a' && c <= 'z') { buf[0] = c; buf[1] = 0; return buf; }
    if (c >= 'A' && c <= 'Z') { snprintf(buf, 16, "shift-%c", c + 32); return buf; }
    if (c >= '0' && c <= '9') { buf[0] = c; buf[1] = 0; return buf; }
    static const struct { char c; const char *k; } map[] = {
        {' ', "spc"}, {'"', "shift-apostrophe"}, {'\'', "apostrophe"}, {'=', "equal"},
        {'+', "shift-equal"}, {'-', "minus"}, {'*', "shift-8"}, {'/', "slash"},
        {'(', "shift-9"}, {')', "shift-0"}, {',', "comma"}, {'.', "dot"}, {';', "semicolon"},
        {':', "shift-semicolon"}, {'<', "shift-comma"}, {'>', "shift-dot"}, {'$', "shift-4"},
        {'%', "shift-5"}, {'#', "shift-3"}, {'?', "shift-slash"}, {'\\', "backslash"},
        {'_', "shift-minus"}, {'!', "shift-1"}, {'&', "shift-7"}, {'^', "shift-6"},
        {'@', "shift-2"}, {'[', "bracket_left"}, {']', "bracket_right"}, {'|', "shift-backslash"},
    };
    for (size_t i = 0; i < sizeof map / sizeof map[0]; i++)
        if (map[i].c == c)
            return map[i].k;
    return NULL;
}

static void type_text(struct vm *vm, const char *s, int enter)
{
    char tmp[16];
    for (; *s; s++) {
        const char *k = key_name(*s, tmp);
        if (k)
            mon(vm, "sendkey %s", k);
        msleep(70);
    }
    if (enter)
        mon(vm, "sendkey ret");
    msleep(300);
}

static void mouse_to(struct vm *vm, int x, int y)
{
    /* PS/2 packets carry 9-bit deltas: go to the corner in small steps */
    for (int i = 0; i < 12; i++) {
        mon(vm, "mouse_move -60 -60");
        msleep(40);
    }
    msleep(200);
    int cx = 0, cy = 0;
    while (cx != x || cy != y) {
        int dx = x - cx, dy = y - cy;
        if (dx > 60) dx = 60;
        if (dx < -60) dx = -60;
        if (dy > 60) dy = 60;
        if (dy < -60) dy = -60;
        mon(vm, "mouse_move %d %d", dx, dy);
        cx += dx;
        cy += dy;
        msleep(60);
    }
    msleep(150);
}

static void mouse_click(struct vm *vm, int x, int y)
{
    mouse_to(vm, x, y);
    mon(vm, "mouse_button 1");
    msleep(150);
    mon(vm, "mouse_button 0");
    msleep(400);
}

/* ---------------- screenshots ---------------- */
struct ppm { int w, h; unsigned char *px; };

static int ppm_load(const char *path, struct ppm *p)
{
    FILE *f = fopen(path, "rb");
    int maxv;
    if (!f)
        return -1;
    if (fscanf(f, "P6 %d %d %d", &p->w, &p->h, &maxv) != 3) {
        fclose(f);
        return -1;
    }
    fgetc(f);
    p->px = malloc((size_t)p->w * p->h * 3);
    size_t got = fread(p->px, 1, (size_t)p->w * p->h * 3, f);
    fclose(f);
    return got == (size_t)p->w * p->h * 3 ? 0 : -1;
}

static unsigned ppm_at(const struct ppm *p, int x, int y)
{
    const unsigned char *q = p->px + ((size_t)y * p->w + x) * 3;
    return (q[0] << 16) | (q[1] << 8) | q[2];
}

static int screendump(struct vm *vm, const char *path, struct ppm *out)
{
    unlink(path);
    mon(vm, "screendump %s", path);
    for (int i = 0; i < 30; i++) {
        msleep(200);
        struct stat st;
        if (stat(path, &st) == 0 && st.st_size > 100) {
            msleep(200);
            return out ? ppm_load(path, out) : 0;
        }
    }
    return -1;
}

/* ---------------- tests ---------------- */
static void report(int ok, const char *name, const char *detail)
{
    char line[1024];
    int n = snprintf(line, sizeof line, "%s  %s%s%s\n", ok ? "PASS" : "FAIL", name,
                     detail && *detail ? "\n" : "", detail ? detail : "");
    if (write(1, line, n) < 0) { }
}

static char *slurp_text(const char *path)
{
    FILE *f = fopen(path, "rb");
    if (!f)
        return NULL;
    char *buf = calloc(1, 1 << 20);
    size_t n = fread(buf, 1, (1 << 20) - 1, f);
    fclose(f);
    buf[n] = 0;
    return buf;
}

static int run_bas_test(const char *boot, const char *bas, const char *expected_path, int idx)
{
    char img[300];
    snprintf(img, sizeof img, "/tmp/qtest_%d_%d.img", getpid(), idx);
    run_cmd("cp '%s' '%s'", boot, img);
    run_cmd("MTOOLS_SKIP_CHECK=1 mcopy -o -i '%s@@%d' '%s' ::AUTOEXEC.BAS 2>/dev/null", img,
            PART_OFFSET, bas);
    struct vm vm;
    vm_start(&vm, img, NULL);
    int finished = wait_serial_end(&vm, "Ok\n", 40.0);
    char *got = serial_text(&vm);
    vm_stop(&vm);
    char *want = slurp_text(expected_path);
    int ok = finished && want && strcmp(got, want) == 0;
    char detail[3000] = "";
    if (!ok) {
        snprintf(detail, sizeof detail, "--- expected\n%s\n--- got%s\n%s", want ? want : "(missing .out)",
                 finished ? "" : " (timeout)", got);
    }
    report(ok, bas, detail);
    free(got);
    free(want);
    unlink(img);
    unlink(vm.serial);
    return ok ? 0 : 1;
}

static int cmd_record(const char *boot, const char *bas, const char *out)
{
    char img[300];
    snprintf(img, sizeof img, "/tmp/qtest_rec_%d.img", getpid());
    run_cmd("cp '%s' '%s'", boot, img);
    run_cmd("MTOOLS_SKIP_CHECK=1 mcopy -o -i '%s@@%d' '%s' ::AUTOEXEC.BAS 2>/dev/null", img, PART_OFFSET, bas);
    struct vm vm;
    vm_start(&vm, img, NULL);
    int fin = wait_serial_end(&vm, "Ok\n", 40.0);
    char *t = serial_text(&vm);
    vm_stop(&vm);
    FILE *f = fopen(out, "w");
    fputs(t, f);
    fclose(f);
    free(t);
    unlink(img);
    return fin ? 0 : 1;
}

static int cmp_str(const void *a, const void *b)
{
    return strcmp(*(char *const *)a, *(char *const *)b);
}

static int cmd_suite(const char *boot, const char *dir)
{
    char *names[512];
    int n = 0;
    DIR *d = opendir(dir);
    if (!d) {
        perror(dir);
        return 2;
    }
    struct dirent *e;
    while ((e = readdir(d)) && n < 512) {
        size_t l = strlen(e->d_name);
        if (l > 4 && strcmp(e->d_name + l - 4, ".bas") == 0)
            names[n++] = strdup(e->d_name);
    }
    closedir(d);
    qsort(names, n, sizeof names[0], cmp_str);
    int running = 0, failed = 0;
    for (int i = 0; i < n; i++) {
        if (running == MAX_JOBS) {
            int st;
            wait(&st);
            running--;
            if (!WIFEXITED(st) || WEXITSTATUS(st) != 0)
                failed++;
        }
        pid_t pid = fork();
        if (pid == 0) {
            char bas[600], out[600];
            snprintf(bas, sizeof bas, "%s/%s", dir, names[i]);
            snprintf(out, sizeof out, "%s/%.*s.out", dir, (int)(strlen(names[i]) - 4), names[i]);
            _exit(run_bas_test(boot, bas, out, i));
        }
        running++;
    }
    while (running > 0) {
        int st;
        wait(&st);
        running--;
        if (!WIFEXITED(st) || WEXITSTATUS(st) != 0)
            failed++;
    }
    printf("\n%d tests, %d failed\n", n, failed);
    return failed ? 1 : 0;
}

/* Start every sample program by name and make sure none reports an error
 * while compiling or in its first seconds. */
static int run_sample(const char *boot, const char *name, int slot)
{
    /* every VM gets its own copy of the disk: they write to it and run in parallel */
    char img[300];
    snprintf(img, sizeof img, "/tmp/qtest_%d_%d.img", getpid(), slot);
    run_cmd("cp '%s' '%s'", boot, img);
    struct vm vm;
    vm_start(&vm, img, NULL);
    int bad = !wait_serial_end(&vm, "Ok\n", 40.0);
    type_text(&vm, name, 1);
    msleep(3500);
    char *got = serial_text(&vm);
    vm_stop(&vm);
    char *e = strstr(got, "rror");
    char *e2 = strstr(got, "ut of range");
    /* "Syntax error", "Subscript out of range", ... end up on the serial line too */
    bad += (e != NULL) + (e2 != NULL);
    report(!bad, name, bad ? got : NULL);
    free(got);
    unlink(vm.serial);
    unlink(img);
    return bad ? 1 : 0;
}

static int cmd_samples(const char *boot, int argc, char **argv)
{
    int running = 0, failed = 0;
    for (int i = 0; i < argc; i++) {
        if (running == MAX_JOBS) {
            int st;
            wait(&st);
            running--;
            if (!WIFEXITED(st) || WEXITSTATUS(st) != 0)
                failed++;
        }
        pid_t pid = fork();
        if (pid == 0)
            _exit(run_sample(boot, argv[i], i));
        running++;
    }
    while (running > 0) {
        int st;
        wait(&st);
        running--;
        if (!WIFEXITED(st) || WEXITSTATUS(st) != 0)
            failed++;
    }
    printf("\n%d samples, %d failed\n", argc, failed);
    return failed ? 1 : 0;
}

static int cmd_shot(int argc, char **argv)
{
    struct vm vm;
    vm_start(&vm, argv[2], NULL);
    msleep(atoi(argv[4]) * 1000);
    for (int i = 5; i < argc; i++)
        if (strncmp(argv[i], "type:", 5) == 0) {
            type_text(&vm, argv[i] + 5, 1);
            msleep(1500);
        }
    int rc = screendump(&vm, argv[3], NULL);
    vm_stop(&vm);
    return rc ? 1 : 0;
}

static int check_px(const struct ppm *p, int x, int y, unsigned want, const char *what, int *bad)
{
    unsigned got = ppm_at(p, x, y);
    if (got != want) {
        printf("  %s: pixel (%d,%d) is %06X, expected %06X\n", what, x, y, got, want);
        (*bad)++;
        return 0;
    }
    return 1;
}

static int cmd_gui(const char *boot)
{
    struct vm vm;
    int bad = 0;
    vm_start(&vm, boot, NULL);
    msleep(5000);
    type_text(&vm, "GUI", 1);
    msleep(3000);
    struct ppm p;
    if (screendump(&vm, "/tmp/qtest_gui.ppm", &p) != 0) {
        report(0, "gui: screendump", "no screenshot");
        vm_stop(&vm);
        return 1;
    }
    check_px(&p, 600, 300, 0x008080, "desktop background", &bad);
    check_px(&p, 300, 470, 0xC0C0C0, "taskbar face", &bad);
    check_px(&p, 120, 36, 0x000080, "file manager title bar", &bad);
    /* open the start menu and check the panel appears */
    mouse_click(&vm, 30, 466);
    msleep(500);
    struct ppm m;
    if (screendump(&vm, "/tmp/qtest_gui2.ppm", &m) == 0)
        check_px(&m, 146, 300, 0xC0C0C0, "start menu panel", &bad);
    else
        bad++;
    vm_stop(&vm);
    report(bad == 0, "gui smoke (desktop, taskbar, window, start menu)", NULL);
    return bad ? 1 : 0;
}

/* Screen editor: numbered lines print no "Ok", and a LISTed line can be edited
 * in place with the cursor keys. */
static int cmd_edit(const char *boot)
{
    struct vm vm;
    vm_start(&vm, boot, NULL);
    int bad = !wait_serial_end(&vm, "Ok\n", 40.0);
    type_text(&vm, "10 PRINT \"AB\"", 1);
    type_text(&vm, "LIST", 1);
    msleep(1500);
    const char *keys[] = {"up", "up", "home"};
    for (int i = 0; i < 3; i++) {
        mon(&vm, "sendkey %s", keys[i]);
        msleep(150);
    }
    for (int i = 0; i < 10; i++) {
        mon(&vm, "sendkey right");
        msleep(100);
    }
    type_text(&vm, "X", 1);
    type_text(&vm, "RUN", 1);
    const char *want = "Ok\n10 PRINT \"AB\"\nLIST\n10 PRINT \"AB\"\nOk\n10 PRINT \"XB\"\nRUN\nXB\nOk\n";
    bad += !wait_serial_end(&vm, "XB\nOk\n", 20.0);
    char *got = serial_text(&vm);
    vm_stop(&vm);
    bad += strcmp(got, want) != 0;
    report(!bad, "screen editor (no Ok after program lines, in-place edit)", bad ? got : NULL);
    free(got);
    unlink(vm.serial);
    return bad ? 1 : 0;
}

static int file_has(const char *img, const char *name, const char *want)
{
    char cmd[1024], out[256] = "";
    snprintf(cmd, sizeof cmd, "MTOOLS_SKIP_CHECK=1 mtype -i '%s@@%d' ::%s 2>/dev/null", img, PART_OFFSET, name);
    FILE *p = popen(cmd, "r");
    if (!p)
        return 0;
    size_t n = fread(out, 1, sizeof out - 1, p);
    out[n] = 0;
    pclose(p);
    return strstr(out, want) != NULL;
}

/* Boot with a data disk attached, let a BASIC program write a file there, then
 * check the file landed on the data disk and a second boot can read it back. */
static int cmd_persist(const char *boot, const char *data)
{
    char prog1[] = "/tmp/qtest_persist1.bas", prog2[] = "/tmp/qtest_persist2.bas";
    FILE *f = fopen(prog1, "w");
    fputs("10 OPEN \"SAVED.TXT\" FOR OUTPUT AS #1\n20 PRINT #1, \"persistent-ok\"\n30 CLOSE #1\n40 PRINT \"written\"\n", f);
    fclose(f);
    f = fopen(prog2, "w");
    fputs("10 OPEN \"SAVED.TXT\" FOR INPUT AS #1\n20 LINE INPUT #1, A$\n30 PRINT \"read back: \"; A$\n", f);
    fclose(f);
    int bad = 0;
    char img1[300], img2[300];
    int is_iso = strlen(boot) > 4 && strcmp(boot + strlen(boot) - 4, ".iso") == 0;
    if (is_iso) {
        /* the program is injected into the data disk and started from there */
        snprintf(img1, sizeof img1, "%s", boot);
        run_cmd("MTOOLS_SKIP_CHECK=1 mcopy -o -i '%s@@%d' %s ::AUTOEXEC.BAS", data, PART_OFFSET, prog1);
    } else {
        snprintf(img1, sizeof img1, "/tmp/qtest_persist_boot.img");
        run_cmd("cp '%s' '%s'", boot, img1);
        run_cmd("MTOOLS_SKIP_CHECK=1 mcopy -o -i '%s@@%d' %s ::AUTOEXEC.BAS", data, PART_OFFSET, prog1);
    }
    struct vm vm;
    vm_start(&vm, img1, data);
    int fin = wait_serial_end(&vm, "Ok\n", 40.0);
    char *t = serial_text(&vm);
    vm_stop(&vm);
    if (!fin || !strstr(t, "written")) {
        printf("  first boot did not finish: %s\n", t);
        bad++;
    }
    free(t);
    if (!file_has(data, "SAVED.TXT", "persistent-ok")) {
        printf("  SAVED.TXT is missing on the data disk\n");
        bad++;
    }
    run_cmd("MTOOLS_SKIP_CHECK=1 mcopy -o -i '%s@@%d' %s ::AUTOEXEC.BAS", data, PART_OFFSET, prog2);
    snprintf(img2, sizeof img2, "%s", img1);
    vm_start(&vm, img2, data);
    fin = wait_serial_end(&vm, "Ok\n", 40.0);
    t = serial_text(&vm);
    vm_stop(&vm);
    if (!fin || !strstr(t, "read back: persistent-ok")) {
        printf("  second boot could not read the file back: %s\n", t);
        bad++;
    }
    free(t);
    report(bad == 0, "persistent data disk (write, reboot, read back)", NULL);
    return bad ? 1 : 0;
}

int main(int argc, char **argv)
{
    /* if QEMU dies early, writing to its monitor must not kill the test */
    signal(SIGPIPE, SIG_IGN);
    if (argc >= 4 && strcmp(argv[1], "suite") == 0)
        return cmd_suite(argv[2], argv[3]);
    if (argc >= 5 && strcmp(argv[1], "record") == 0)
        return cmd_record(argv[2], argv[3], argv[4]);
    if (argc >= 5 && strcmp(argv[1], "shot") == 0)
        return cmd_shot(argc, argv);
    if (argc >= 4 && strcmp(argv[1], "samples") == 0)
        return cmd_samples(argv[2], argc - 3, argv + 3);
    if (argc >= 3 && strcmp(argv[1], "edit") == 0)
        return cmd_edit(argv[2]);
    if (argc >= 3 && strcmp(argv[1], "gui") == 0)
        return cmd_gui(argv[2]);
    if (argc >= 4 && strcmp(argv[1], "persist") == 0)
        return cmd_persist(argv[2], argv[3]);
    fprintf(stderr, "usage: qtest suite|shot|gui|persist ...\n");
    return 2;
}
