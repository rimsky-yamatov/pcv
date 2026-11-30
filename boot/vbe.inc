; VBE setup: find a 640x480 linear-framebuffer direct-colour mode
; (preference 32bpp > 24bpp > 16bpp), set it, and record it in BOOTINFO.
; Also copies the 8x16 BIOS ROM font to FONT_BUF (done before the mode switch).

copy_font:
    push ds
    push es
    mov ax, 0x1130
    mov bh, 0x06                    ; 8x16 font
    int 0x10
    push es
    pop ds
    mov si, bp
    xor ax, ax
    mov es, ax
    mov di, FONT_BUF
    mov cx, 2048
    cld
    rep movsw
    pop es
    pop ds
    mov dword [BOOTINFO + BI_FONT], FONT_BUF
    ret

setup_vbe:
    mov dword [VBE_BUF], 'VBE2'
    mov ax, 0x4F00
    mov di, VBE_BUF
    int 0x10
    cmp ax, 0x004F
    jne .fail
    mov si, [VBE_BUF + 14]          ; mode list far pointer
    mov ax, [VBE_BUF + 16]
    mov fs, ax
    mov word [best_score], 0
.scan:
    mov cx, [fs:si]
    add si, 2
    cmp cx, 0xFFFF
    je .chosen
    push si
    push fs
    mov ax, 0x4F01
    mov di, VBE_MODEINFO
    int 0x10
    pop fs
    pop si
    cmp ax, 0x004F
    jne .scan
    mov ax, [VBE_MODEINFO]
    and ax, 0x0091                  ; supported + graphics + LFB
    cmp ax, 0x0091
    jne .scan
    cmp byte [VBE_MODEINFO + 0x1B], 6   ; direct colour
    jne .scan
    cmp word [VBE_MODEINFO + 0x12], 640
    jne .scan
    cmp word [VBE_MODEINFO + 0x14], 480
    jne .scan
    movzx ax, byte [VBE_MODEINFO + 0x19]
    mov bx, 30
    cmp ax, 32
    je .score
    mov bx, 20
    cmp ax, 24
    je .score
    mov bx, 10
    cmp ax, 16
    jne .scan
.score:
    cmp bx, [best_score]
    jbe .scan
    mov [best_score], bx
    mov [best_mode], cx
    jmp .scan
.chosen:
    cmp word [best_score], 0
    je .fail
    mov cx, [best_mode]
    mov ax, 0x4F01
    mov di, VBE_MODEINFO
    int 0x10
    mov ax, 0x4F02
    mov bx, [best_mode]
    or bx, 0x4000                   ; use linear framebuffer
    int 0x10
    cmp ax, 0x004F
    jne .fail
    movzx eax, word [best_mode]
    mov [BOOTINFO + BI_VBE_MODE], eax
    mov eax, [VBE_MODEINFO + 0x28]
    mov [BOOTINFO + BI_FB_ADDR], eax
    movzx eax, word [VBE_MODEINFO + 0x10]
    mov [BOOTINFO + BI_FB_PITCH], eax
    movzx eax, word [VBE_MODEINFO + 0x12]
    mov [BOOTINFO + BI_FB_WIDTH], eax
    movzx eax, word [VBE_MODEINFO + 0x14]
    mov [BOOTINFO + BI_FB_HEIGHT], eax
    movzx eax, byte [VBE_MODEINFO + 0x19]
    mov [BOOTINFO + BI_FB_BPP], eax
    movzx eax, byte [VBE_MODEINFO + 0x20]   ; red pos
    mov dl, [VBE_MODEINFO + 0x1F]           ; red size
    mov ah, dl
    movzx eax, ax
    mov [BOOTINFO + BI_RED], eax
    movzx eax, byte [VBE_MODEINFO + 0x22]
    mov ah, [VBE_MODEINFO + 0x21]
    movzx eax, ax
    mov [BOOTINFO + BI_GREEN], eax
    movzx eax, byte [VBE_MODEINFO + 0x24]
    mov ah, [VBE_MODEINFO + 0x23]
    movzx eax, ax
    mov [BOOTINFO + BI_BLUE], eax
    mov dword [BOOTINFO + BI_VBE_OK], 1
    ret
.fail:
    mov si, msg_vbe
    call puts
    xor eax, eax
    mov [BOOTINFO + BI_VBE_OK], eax
    ret

best_score: dw 0
best_mode:  dw 0
msg_vbe:    db "PC-V: VBE 640x480 mode not available", 13, 10, 0
