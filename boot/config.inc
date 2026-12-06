; PC-V boot configuration shared by mbr.asm / stage2.asm
%define STAGE2_ADDR     0x8000
%define STAGE2_LBA      1
%define STAGE2_SECTORS  32
%define KERNEL_LBA      64
%define KERNEL_ADDR     0x100000        ; kernel image lives at 1 MiB (up to 0x1FFFFF)
%define BOUNCE_SEG      0x2000          ; real-mode bounce buffer (0x20000, 16 KiB)
%define BOUNCE_ADDR     0x20000
%define KERNEL_STACK    0x2F0000        ; stack grows down from here (0x200000-0x2EFFFF)

%define BOOTINFO        0x0500          ; boot information block
%define E820_BUF        0x0600          ; up to 64 entries * 24 bytes
%define E820_MAX        64
%define VBE_BUF         0x2000          ; VBE controller info (512 bytes)
%define VBE_MODEINFO    0x2200          ; VBE mode info (256 bytes)
%define BIOS_REGS       0x2800          ; bounce buffer for bios_call regs
%define BIOS_DAP        0x2900          ; disk address packet scratch
%define BIOS_BUF        0x3000          ; 8 KiB disk bounce buffer (to 0x5000)
%define FONT_BUF        0x5000          ; 8x16 BIOS font copy (4 KiB)
%define RM_STACK        0x7000
%define PML4            0x2F0000        ; long-mode page tables (identity map, 4 GiB)
%define PDPT            0x2F1000
%define PD0             0x2F2000        ; PD0..PD3 are contiguous (4 pages)

; BOOTINFO field offsets
%define BI_MAGIC        0x00
%define BI_DRIVE        0x04
%define BI_E820_COUNT   0x08
%define BI_FB_ADDR      0x0C
%define BI_FB_PITCH     0x10
%define BI_FB_WIDTH     0x14
%define BI_FB_HEIGHT    0x18
%define BI_FB_BPP       0x1C
%define BI_RED          0x20            ; pos | size<<8
%define BI_GREEN        0x24
%define BI_BLUE         0x28
%define BI_FONT         0x2C
%define BI_THUNK        0x30
%define BI_KSECTORS     0x34
%define BI_EDD          0x38
%define BI_GEOM         0x3C            ; heads<<16 | spt
%define BI_VBE_MODE     0x40
%define BI_VBE_OK       0x44
%define PCV_MAGIC       0x31564350      ; 'PCV1'
