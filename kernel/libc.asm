; Minimal libc surface needed by V's generated C and gcc itself.
; Memory/string primitives are implemented here; allocation, stdio and exit
; are forwarded to V functions (k_malloc, k_fwrite, ...).
[bits 32]
section .text

global memcpy
memcpy:
    push esi
    push edi
    mov edi, [esp + 12]
    mov esi, [esp + 16]
    mov ecx, [esp + 20]
    mov eax, edi
    mov edx, ecx
    cld
    shr ecx, 2
    rep movsd
    mov ecx, edx
    and ecx, 3
    rep movsb
    pop edi
    pop esi
    ret

global memmove
memmove:
    push esi
    push edi
    mov edi, [esp + 12]
    mov esi, [esp + 16]
    mov ecx, [esp + 20]
    mov eax, edi
    cmp edi, esi
    jbe .fwd
    lea edx, [esi + ecx]
    cmp edi, edx
    jae .fwd
    ; overlapping, copy backwards
    lea esi, [esi + ecx - 1]
    lea edi, [edi + ecx - 1]
    std
    rep movsb
    cld
    jmp .done
.fwd:
    mov edx, ecx
    cld
    shr ecx, 2
    rep movsd
    mov ecx, edx
    and ecx, 3
    rep movsb
.done:
    pop edi
    pop esi
    ret

global memset
memset:
    push edi
    mov edi, [esp + 8]
    movzx eax, byte [esp + 12]
    mov ecx, [esp + 16]
    mov edx, eax
    shl edx, 8
    or eax, edx
    mov edx, eax
    shl edx, 16
    or eax, edx
    mov edx, ecx
    cld
    shr ecx, 2
    rep stosd
    mov ecx, edx
    and ecx, 3
    rep stosb
    mov eax, [esp + 8]
    pop edi
    ret

global memcmp
memcmp:
    push esi
    push edi
    mov esi, [esp + 12]
    mov edi, [esp + 16]
    mov ecx, [esp + 20]
    xor eax, eax
    test ecx, ecx
    jz .eq
    cld
    repe cmpsb
    je .eq
    movzx eax, byte [esi - 1]
    movzx edx, byte [edi - 1]
    sub eax, edx
.eq:
    pop edi
    pop esi
    ret

global memchr
memchr:
    push edi
    mov edi, [esp + 8]
    mov eax, [esp + 12]
    mov ecx, [esp + 16]
    test ecx, ecx
    jz .none
    cld
    repne scasb
    jne .none
    lea eax, [edi - 1]
    pop edi
    ret
.none:
    xor eax, eax
    pop edi
    ret

global strchr
strchr:
    mov edx, [esp + 4]
    movzx ecx, byte [esp + 8]
.l: movzx eax, byte [edx]
    cmp eax, ecx
    je .f
    test eax, eax
    jz .n
    inc edx
    jmp .l
.f: mov eax, edx
    ret
.n: xor eax, eax
    ret

global strlen
strlen:
    push edi
    mov edi, [esp + 8]
    xor eax, eax
    mov ecx, 0xFFFFFFFF
    cld
    repne scasb
    mov eax, 0xFFFFFFFE
    sub eax, ecx
    pop edi
    ret

global strcmp
strcmp:
    push esi
    push edi
    mov esi, [esp + 12]
    mov edi, [esp + 16]
.l: movzx eax, byte [esi]
    movzx edx, byte [edi]
    cmp eax, edx
    jne .d
    test eax, eax
    jz .d
    inc esi
    inc edi
    jmp .l
.d: sub eax, edx
    pop edi
    pop esi
    ret

; ---- allocation: forward to V heap ----
extern k_malloc
extern k_calloc
extern k_realloc
extern k_free
extern k_fwrite
extern k_exit

global malloc
malloc:
    jmp k_malloc
global calloc
calloc:
    jmp k_calloc
global realloc
realloc:
    jmp k_realloc
global free
free:
    jmp k_free
global aligned_alloc          ; (alignment, size): our heap is 16-byte aligned
aligned_alloc:
    mov eax, [esp + 8]
    mov [esp + 4], eax
    jmp k_malloc
global fwrite
fwrite:
    jmp k_fwrite
global exit
exit:
    jmp k_exit
global abort
abort:
    push dword 134
    call k_exit

; ---- stdio / process stubs (no-ops) ----
global fflush
fflush:
    xor eax, eax
    ret
global setvbuf
setvbuf:
    xor eax, eax
    ret
global fprintf
fprintf:
    xor eax, eax
    ret
global printf
printf:
    xor eax, eax
    ret
global getenv
getenv:
    xor eax, eax
    ret
global setenv
setenv:
    xor eax, eax
    ret
global getpid
getpid:
    mov eax, 1
    ret
global syscall
syscall:
    mov eax, -1
    ret

section .data
global stdout
global stderr
global stdin
stdin:  dd 0
stdout: dd 1
stderr: dd 2
