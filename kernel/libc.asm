; Minimal libc surface needed by V's generated C and gcc itself (x86-64).
; Memory/string primitives live here; allocation, stdio and exit are
; forwarded to V functions (k_malloc, k_fwrite, ...).
[bits 64]
section .text

global memcpy
memcpy:
    mov rax, rdi
    mov rcx, rdx
    shr rcx, 3
    cld
    rep movsq
    mov rcx, rdx
    and ecx, 7
    rep movsb
    ret

global memmove
memmove:
    mov rax, rdi
    cmp rdi, rsi
    jbe .fwd
    lea rcx, [rsi + rdx]
    cmp rdi, rcx
    jae .fwd
    lea rsi, [rsi + rdx - 1]
    lea rdi, [rdi + rdx - 1]
    mov rcx, rdx
    std
    rep movsb
    cld
    ret
.fwd:
    mov rcx, rdx
    shr rcx, 3
    cld
    rep movsq
    mov rcx, rdx
    and ecx, 7
    rep movsb
    ret

global memset
memset:
    mov r8, rdi
    movzx eax, sil
    mov rcx, 0x0101010101010101
    imul rax, rcx
    mov rcx, rdx
    shr rcx, 3
    cld
    rep stosq
    mov rcx, rdx
    and ecx, 7
    rep stosb
    mov rax, r8
    ret

global memcmp
memcmp:
    mov rcx, rdx
    xor eax, eax
    test rcx, rcx
    jz .e
    cld
    repe cmpsb
    je .e
    movzx eax, byte [rdi - 1]
    movzx ecx, byte [rsi - 1]
    sub eax, ecx
.e: ret

global memchr
memchr:
    mov rcx, rdx
    mov eax, esi
    test rcx, rcx
    jz .none
    cld
    repne scasb
    jne .none
    lea rax, [rdi - 1]
    ret
.none:
    xor eax, eax
    ret

global strchr
strchr:
    movzx ecx, sil
.l: movzx eax, byte [rdi]
    cmp eax, ecx
    je .f
    test eax, eax
    jz .n
    inc rdi
    jmp .l
.f: mov rax, rdi
    ret
.n: xor eax, eax
    ret

global strlen
strlen:
    xor eax, eax
    mov rcx, -1
    cld
    repne scasb
    mov rax, -2
    sub rax, rcx
    ret

global strcmp
strcmp:
.l: movzx eax, byte [rdi]
    movzx ecx, byte [rsi]
    cmp eax, ecx
    jne .d
    test eax, eax
    jz .d
    inc rdi
    inc rsi
    jmp .l
.d: sub eax, ecx
    ret

