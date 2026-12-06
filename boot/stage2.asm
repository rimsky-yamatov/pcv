; PC-V stage2 loader.
; Runs in real mode at 0000:8000. Enables A20, loads the kernel to 0x100000 (1 MiB),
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

; The kernel is read in 16 KiB pieces into a low bounce buffer and copied above
; 1 MiB with INT 15h AH=87h (works from real mode, A20 is already on).
load_kernel:
    mov eax, [kernel_sectors]
    mov [k_left], eax
    mov dword [k_lba], KERNEL_LBA
    mov dword [k_dest], KERNEL_ADDR
.loop:
    mov edx, [k_left]
    test edx, edx
    jz .done
    mov ecx, 32
    cmp edx, ecx
    jae .go
    mov ecx, edx
.go:
    mov [k_chunk], ecx
    mov eax, [k_lba]
    mov bx, BOUNCE_SEG
    mov es, bx
    xor bx, bx
    call read_sectors               ; eax = LBA, cx = count, es:bx = buffer
    xor ax, ax
    mov es, ax
    mov eax, BOUNCE_ADDR
    mov bx, 0x10
    call set_desc                   ; source descriptor
    mov eax, [k_dest]
    mov bx, 0x18
    call set_desc                   ; destination descriptor
    mov ecx, [k_chunk]
    shl ecx, 8                      ; sectors -> 16-bit words
    mov si, xmm_gdt
    mov ah, 0x87
    int 0x15
    jc disk_fail
    mov ecx, [k_chunk]
    add [k_lba], ecx
    sub [k_left], ecx
    shl ecx, 9
    add [k_dest], ecx
    jmp .loop
.done:
    xor ax, ax
    mov es, ax
    ret

; eax = linear base, bx = descriptor offset inside xmm_gdt
set_desc:
    mov word [xmm_gdt + bx], 0xFFFF
    mov [xmm_gdt + bx + 2], ax
    shr eax, 16
    mov [xmm_gdt + bx + 4], al
    mov byte [xmm_gdt + bx + 5], 0x93
    mov byte [xmm_gdt + bx + 6], 0
    mov [xmm_gdt + bx + 7], ah
    ret

k_left:  dd 0
k_lba:   dd 0
k_dest:  dd 0
k_chunk: dd 0
align 8
xmm_gdt: times 48 db 0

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

    ; --- build identity-mapped page tables: 4 GiB with 2 MiB pages ---
    mov edi, PML4
    mov ecx, (0x6000 / 4)
    xor eax, eax
    cld
    rep stosd
    mov dword [PML4], PDPT | 3
    mov dword [PDPT + 0],  (PD0 + 0x0000) | 3
    mov dword [PDPT + 8],  (PD0 + 0x1000) | 3
    mov dword [PDPT + 16], (PD0 + 0x2000) | 3
    mov dword [PDPT + 24], (PD0 + 0x3000) | 3
    mov edi, PD0
    xor ecx, ecx
.pd:
    mov eax, ecx
    shl eax, 21
    mov edx, 0x83                   ; present | writable | 2 MiB page
    cmp ecx, 1536                   ; >= 3 GiB: device space, uncached
    jb .wr
    mov edx, 0x9B
.wr:
    or eax, edx
    mov [edi], eax
    mov dword [edi + 4], 0
    add edi, 8
    inc ecx
    cmp ecx, 2048
    jb .pd

    ; --- enter long mode ---
    mov eax, cr4
    or eax, 0x20                    ; PAE
    mov cr4, eax
    mov eax, PML4
    mov cr3, eax
    mov ecx, 0xC0000080             ; IA32_EFER
    rdmsr
    or eax, 0x100                   ; LME
    wrmsr
    mov eax, cr0
    or eax, 0x80000000              ; PG
    mov cr0, eax
    jmp 0x28:lm_entry

[bits 64]
lm_entry:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov rsp, KERNEL_STACK
    ; enable SSE: CR0.EM=0, CR0.MP=1, CR4.OSFXSR|OSXMMEXCPT
    mov rax, cr0
    and ax, 0xFFFB
    or ax, 0x0022                   ; MP | NE
    mov cr0, rax
    mov rax, cr4
    or ax, 0x0600
    mov cr4, rax
    fninit
    mov eax, PCV_MAGIC
    mov ebx, BOOTINFO
    mov ecx, KERNEL_ADDR
    jmp rcx

%include "thunk.inc"

align 8
gdt:
    dq 0x0000000000000000
    dq 0x00CF9A000000FFFF           ; 0x08 code32 flat
    dq 0x00CF92000000FFFF           ; 0x10 data32 flat
    dq 0x00009A000000FFFF           ; 0x18 code16 (64 KiB)
    dq 0x000092000000FFFF           ; 0x20 data16 (64 KiB)
    dq 0x00AF9A000000FFFF           ; 0x28 code64
gdt_end:
gdtr:
    dw gdt_end - gdt - 1
    dd gdt

times (STAGE2_SECTORS * 512) - ($ - $$) db 0
