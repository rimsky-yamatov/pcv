; Memory map detection: E820, with an INT 15h AH=88h fallback.
detect_memory:
    xor ebx, ebx
    xor bp, bp
    mov di, E820_BUF
.next:
    mov eax, 0xE820
    mov edx, 0x534D4150             ; 'SMAP'
    mov ecx, 24
    mov dword [es:di + 20], 1
    int 0x15
    jc .done
    cmp eax, 0x534D4150
    jne .done
    cmp ecx, 20
    jb .skip
    inc bp
    add di, 24
    cmp bp, E820_MAX
    jae .done
.skip:
    test ebx, ebx
    jnz .next
.done:
    test bp, bp
    jnz .store
    ; fallback: AH=88h returns KiB above 1 MiB (max 64 MiB)
    mov ah, 0x88
    int 0x15
    jc .store
    movzx eax, ax
    shl eax, 10
    mov di, E820_BUF
    mov dword [di + 0], 0x100000
    mov dword [di + 4], 0
    mov [di + 8], eax
    mov dword [di + 12], 0
    mov dword [di + 16], 1
    mov dword [di + 20], 1
    mov bp, 1
.store:
    movzx eax, bp
    mov [BOOTINFO + BI_E820_COUNT], eax
    ret
