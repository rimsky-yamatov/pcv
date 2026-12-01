; Interrupt/exception entry stubs (x86-64). Every vector builds the same
; frame and calls the V function isr_dispatch(frame).
;
; Frame layout seen by V (lowest address first):
;   r15 r14 r13 r12 r11 r10 r9 r8 rdi rsi rbp rbx rdx rcx rax |
;   int_no err | rip cs rflags rsp ss
; The SSE/x87 state is saved with fxsave below the frame.
[bits 64]
section .text
extern isr_dispatch

%macro ISR_NOERR 1
isr%1:
    push qword 0
    push qword %1
    jmp isr_common
%endmacro

%macro ISR_ERR 1
isr%1:
    push qword %1
    jmp isr_common
%endmacro

isr_common:
    push rax
    push rcx
    push rdx
    push rbx
    push rbp
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp
    sub rsp, 512
    and rsp, -16
    fxsave [rsp]
    mov rdi, rbp
    cld
    call isr_dispatch
    fxrstor [rsp]
    mov rsp, rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdi
    pop rsi
    pop rbp
    pop rbx
    pop rdx
    pop rcx
    pop rax
    add rsp, 16
    iretq

ISR_NOERR 0
ISR_NOERR 1
ISR_NOERR 2
ISR_NOERR 3
ISR_NOERR 4
ISR_NOERR 5
ISR_NOERR 6
ISR_NOERR 7
ISR_ERR   8
ISR_NOERR 9
ISR_ERR   10
ISR_ERR   11
ISR_ERR   12
ISR_ERR   13
ISR_ERR   14
ISR_NOERR 15
ISR_NOERR 16
ISR_ERR   17
ISR_NOERR 18
ISR_NOERR 19
ISR_NOERR 20
ISR_NOERR 21
ISR_NOERR 22
ISR_NOERR 23
ISR_NOERR 24
ISR_NOERR 25
ISR_NOERR 26
ISR_NOERR 27
ISR_NOERR 28
ISR_NOERR 29
ISR_NOERR 30
ISR_NOERR 31
%assign i 32
%rep 16
ISR_NOERR i
%assign i i+1
%endrep
ISR_NOERR 128

; uint64_t kisr_addr(uint32_t vector): address of the stub for a vector
global kisr_addr
kisr_addr:
    mov eax, edi
    cmp eax, 128
    je .sys
    lea rdx, [rel isr_table]
    mov rax, [rdx + rax * 8]
    ret
.sys:
    lea rax, [rel isr128]
    ret

section .data
align 8
isr_table:
%assign i 0
%rep 48
    dq isr %+ i
%assign i i+1
%endrep
