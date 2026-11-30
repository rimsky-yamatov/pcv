; A20 gate enabling. Tries BIOS, fast A20 (port 0x92), then the keyboard controller.

; test_a20: ZF=0 -> enabled, ZF=1 -> disabled. Preserves registers.
test_a20:
    pushad
    push ds
    push es
    xor ax, ax
    mov ds, ax
    not ax
    mov es, ax                      ; es = 0xFFFF
    mov si, 0x0500
    mov di, 0x0510
    mov al, [ds:si]
    mov bl, [es:di]
    push ax
    push bx
    mov byte [ds:si], 0x00
    mov byte [es:di], 0xFF
    cmp byte [ds:si], 0xFF          ; equal => wrapped => A20 off
    pop bx
    pop ax
    mov [ds:si], al
    mov [es:di], bl
    pop es
    pop ds
    popad
    ret

enable_a20:
    call test_a20
    jnz .done
    mov ax, 0x2401                  ; BIOS
    int 0x15
    call test_a20
    jnz .done
    in al, 0x92                     ; fast A20
    test al, 2
    jnz .kbc
    or al, 2
    and al, 0xFE
    out 0x92, al
    call test_a20
    jnz .done
.kbc:
    call .wait_in
    mov al, 0xAD
    out 0x64, al
    call .wait_in
    mov al, 0xD0
    out 0x64, al
    call .wait_out
    in al, 0x60
    push ax
    call .wait_in
    mov al, 0xD1
    out 0x64, al
    call .wait_in
    pop ax
    or al, 2
    out 0x60, al
    call .wait_in
    mov al, 0xAE
    out 0x64, al
    call .wait_in
    call test_a20
    jnz .done
    mov si, msg_a20
    call puts
.hang:
    hlt
    jmp .hang
.done:
    ret
.wait_in:
    in al, 0x64
    test al, 2
    jnz .wait_in
    ret
.wait_out:
    in al, 0x64
    test al, 1
    jz .wait_out
    ret

msg_a20: db "PC-V: A20 failed", 13, 10, 0
