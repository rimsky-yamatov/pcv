; The part of the C library that V's generated code needs and that is not in
; libc.asm (memory/string routines): allocation and exit go to the kernel.
[bits 64]
section .text
extern svc_malloc
extern svc_calloc
extern svc_realloc
extern svc_free
extern svc_fwrite
extern svc_exit

global malloc
malloc:
    jmp svc_malloc
global calloc
calloc:
    jmp svc_calloc
global realloc
realloc:
    jmp svc_realloc
global free
free:
    jmp svc_free
global aligned_alloc
aligned_alloc:
    mov rdi, rsi
    jmp svc_malloc
global fwrite
fwrite:
    jmp svc_fwrite
global exit
exit:
    jmp svc_exit
global abort
abort:
    mov edi, 134
    jmp svc_exit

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
