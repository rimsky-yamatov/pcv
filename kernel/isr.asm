; Interrupt/exception entry stubs. Every vector builds the same frame and
; calls the V function isr_dispatch(frame).
;
; Frame layout seen by V (lowest address first):
;   gs fs es ds | edi esi ebp esp_dummy ebx edx ecx eax | int_no err | eip cs eflags
[bits 32]
section .text
extern isr_dispatch

%macro ISR_NOERR 1
isr%1:
    push dword 0
    push dword %1
    jmp isr_common
%endmacro

%macro ISR_ERR 1
isr%1:
    push dword %1
    jmp isr_common
%endmacro

isr_common:
    pushad
    push ds
    push es
    push fs
    push gs
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    cld
    push esp
    call isr_dispatch
    add esp, 4
    pop gs
    pop fs
    pop es
    pop ds
    popad
    add esp, 8
    iretd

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
; software interrupt 0x80: system call gate for BASIC CALL / future use
ISR_NOERR 128

; uint32_t kisr_addr(uint32_t vector): address of the stub for a vector
global kisr_addr
kisr_addr:
    mov eax, [esp + 4]
    cmp eax, 128
    je .sys
    mov eax, [isr_table + eax * 4]
    ret
.sys:
    mov eax, isr128
    ret

section .data
isr_table:
%assign i 0
%rep 48
    dd isr %+ i
%assign i i+1
%endrep
