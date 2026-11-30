; PC-V master boot record (446 bytes of code + partition table + signature)
; Loads stage2 from LBA 1 to 0000:8000 and jumps to it.
[bits 16]
[org 0x7C00]
%include "config.inc"

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti
    cld
    mov [drive], dl

    ; --- try INT 13h extensions (LBA) ---
    mov si, dap
    mov ah, 0x42
    int 0x13
    jnc launch

    ; --- fall back to CHS reads ---
    mov dl, [drive]
    mov ah, 0x08
    xor di, di
    int 0x13
    jc fail
    and cx, 0x3F
    mov [spt], cx
    movzx dx, dh
    inc dx
    mov [heads], dx
    mov word [lba], STAGE2_LBA
    mov word [bufoff], STAGE2_ADDR
    mov word [cnt], STAGE2_SECTORS
.chs:
    mov ax, [lba]
    xor dx, dx
    div word [spt]
    inc dx
    mov [sec], dl
    xor dx, dx
    div word [heads]
    mov dh, dl
    mov ch, al
    mov cl, ah
    shl cl, 6
    or cl, [sec]
    mov dl, [drive]
    mov bx, [bufoff]
    mov ax, 0x0201
    int 0x13
    jc fail
    add word [bufoff], 512
    inc word [lba]
    dec word [cnt]
    jnz .chs

launch:
    mov dl, [drive]
    jmp 0x0000:STAGE2_ADDR

fail:
    mov si, msg
.p: lodsb
    test al, al
    jz .h
    mov ah, 0x0E
    mov bx, 7
    int 0x10
    jmp .p
.h: hlt
    jmp .h

msg:    db "PC-V: disk error", 0
drive:  db 0
sec:    db 0
spt:    dw 0
heads:  dw 0
lba:    dw 0
bufoff: dw 0
cnt:    dw 0
align 4
dap:
    db 0x10, 0
    dw STAGE2_SECTORS
    dw STAGE2_ADDR, 0
    dq STAGE2_LBA

times 446-($-$$) db 0
; partition table (filled in by tools/mkimage.sh)
times 64 db 0
dw 0xAA55
