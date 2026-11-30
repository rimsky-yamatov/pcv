; Real-mode disk helpers used while loading the kernel.
;   read_sectors: eax = LBA, cx = sector count (<=127), es:bx = destination
;   Uses EDD (INT 13h AH=42h) when available, CHS (AH=02h) otherwise.

disk_init:
    mov dl, [boot_drive]
    mov ah, 0x41
    mov bx, 0x55AA
    int 0x13
    jc .noedd
    cmp bx, 0xAA55
    jne .noedd
    test cx, 1
    jz .noedd
    mov byte [edd_ok], 1
    mov dword [BOOTINFO + BI_EDD], 1
.noedd:
    mov dl, [boot_drive]
    mov ah, 0x08
    xor di, di
    push es
    int 0x13
    pop es
    jc .nogeo
    and cx, 0x3F
    mov [geo_spt], cx
    movzx dx, dh
    inc dx
    mov [geo_heads], dx
    shl edx, 16
    mov dx, cx
    mov [BOOTINFO + BI_GEOM], edx
.nogeo:
    ret

read_sectors:
    pushad
    cmp byte [edd_ok], 0
    je .chs
    mov [rd_dap + 2], cx
    mov [rd_dap + 4], bx
    mov [rd_dap + 6], es
    mov [rd_dap + 8], eax
    mov dword [rd_dap + 12], 0
    mov si, rd_dap
    mov dl, [boot_drive]
    mov ah, 0x42
    int 0x13
    jc disk_fail
    popad
    ret
.chs:
    ; cx sectors, one at a time
.chs_loop:
    push eax
    push cx
    xor edx, edx
    movzx ecx, word [geo_spt]
    div ecx                         ; eax = lba / spt, edx = lba % spt
    inc dx
    mov [rd_sec], dl
    xor edx, edx
    movzx ecx, word [geo_heads]
    div ecx                         ; eax = cyl, edx = head
    mov dh, dl
    mov ch, al
    mov cl, ah
    shl cl, 6
    or cl, [rd_sec]
    mov dl, [boot_drive]
    mov ax, 0x0201
    int 0x13
    jc disk_fail
    pop cx
    pop eax
    inc eax
    add bx, 512
    jnc .nocarry
    mov dx, es
    add dx, 0x1000
    mov es, dx
.nocarry:
    dec cx
    jnz .chs_loop
    popad
    ret

disk_fail:
    mov si, msg_disk
    call puts
.h: hlt
    jmp .h

edd_ok:     db 0
rd_sec:     db 0
geo_spt:    dw 0
geo_heads:  dw 0
align 4
rd_dap:
    db 0x10, 0
    dw 0
    dw 0, 0
    dq 0
msg_disk:   db "PC-V: kernel read error", 13, 10, 0
