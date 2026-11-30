; PC-V stage2 loader.
; Runs in real mode at 0000:8000. Enables A20, loads the kernel to 0x10000,
; reads the memory map, copies the BIOS font, sets a VBE graphics mode,
; then enters 32-bit protected mode and jumps to the kernel.
; The BIOS thunk (bios_call) stays resident at its address in BOOTINFO.
%include "config.inc"
[bits 16]
[org STAGE2_ADDR]

stage2:
    jmp short start
    nop
    nop
kernel_sectors: dd 0                ; patched by tools/mkimage.sh (offset 4)

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti
    cld
    mov [boot_drive], dl

    ; clear BOOTINFO and fill the basics
    mov di, BOOTINFO
    mov cx, 0x100 / 4
    xor eax, eax
    rep stosd
    mov dword [BOOTINFO + BI_MAGIC], PCV_MAGIC
    movzx eax, byte [boot_drive]
    mov [BOOTINFO + BI_DRIVE], eax
    mov eax, [kernel_sectors]
    mov [BOOTINFO + BI_KSECTORS], eax
    mov dword [BOOTINFO + BI_THUNK], bios_call

    mov si, msg_boot
    call puts
    call enable_a20
    call disk_init
    call load_kernel
    call detect_memory
    call copy_font
    call setup_vbe

    ; ---- enter protected mode ----
    cli
    lgdt [gdtr]
    mov eax, cr0
    or al, 1
    mov cr0, eax
    jmp 0x08:pm_entry

load_kernel:
    mov edx, [kernel_sectors]
    mov ax, KERNEL_SEG
    mov es, ax
    mov eax, KERNEL_LBA
.loop:
    test edx, edx
    jz .done
    mov ecx, 32
    cmp edx, ecx
    jae .go
    mov ecx, edx
.go:
    push ecx
    push edx
    xor bx, bx
    call read_sectors
    pop edx
    pop ecx
    add eax, ecx
    sub edx, ecx
    shl ecx, 5                      ; sectors -> paragraphs (512/16)
    mov bx, es
    add bx, cx
    mov es, bx
    jmp .loop
.done:
    xor ax, ax
    mov es, ax
    ret

puts:
    lodsb
    test al, al
    jz .r
    mov ah, 0x0E
    mov bx, 7
    int 0x10
    jmp puts
.r: ret

%include "a20.inc"
%include "disk16.inc"
%include "e820.inc"
%include "vbe.inc"

boot_drive: db 0
msg_boot:   db "PC-V loader", 13, 10, 0

[bits 32]
pm_entry:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, KERNEL_STACK
    mov eax, PCV_MAGIC
    mov ebx, BOOTINFO
    mov ecx, KERNEL_ADDR
    jmp ecx

%include "thunk.inc"

align 8
gdt:
    dq 0x0000000000000000
    dq 0x00CF9A000000FFFF           ; 0x08 code32 flat
    dq 0x00CF92000000FFFF           ; 0x10 data32 flat
    dq 0x00009A000000FFFF           ; 0x18 code16 (64 KiB)
    dq 0x000092000000FFFF           ; 0x20 data16 (64 KiB)
gdt_end:
gdtr:
    dw gdt_end - gdt - 1
    dd gdt

times (STAGE2_SECTORS * 512) - ($ - $$) db 0
