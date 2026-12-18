; PC-V desktop: entry point and the call stubs into the kernel.
; The kernel keeps a table of function pointers at SVC_TABLE (kernel/svc.v):
; slot 0 holds the number of services, slot N the N-th one. The stubs are
; generated from the same list (build/svc.inc), so they cannot drift apart.
[bits 64]
%define SVC_TABLE 0x2F8000

%macro SVC 2                    ; SVC name, index
global svc_%1
svc_%1:
    jmp [SVC_TABLE + 8 + 8*%2]
%endmacro

section .text
%include "svc.inc"          ; the call stubs, and SVC_COUNT

extern main
global _start
_start:
    sub rsp, 8                  ; the kernel called us: rsp is 8 mod 16
    cmp qword [SVC_TABLE], SVC_COUNT
    jb .old_kernel
    xor edi, edi
    xor esi, esi
    call main
    add rsp, 8
    xor eax, eax
    ret
.old_kernel:                    ; the kernel has fewer services than we use
    add rsp, 8
    mov eax, 2
    ret

