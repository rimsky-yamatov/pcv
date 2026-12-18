; The kernel's side of the C library: allocation goes to the V heap, the
; stdio/process entry points are stubs. (libc.asm has the memory/string
; routines that the desktop program links as well.)
[bits 64]
section .text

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
    mov rdi, rsi
    jmp k_malloc
global fwrite
fwrite:
    jmp k_fwrite
global exit
exit:
    jmp k_exit
global abort
abort:
    mov edi, 134
    jmp k_exit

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
    mov rax, -1
    ret

section .data
align 8
global stdout
global stderr
global stdin
stdin:  dq 0
stdout: dq 1
stderr: dq 2
