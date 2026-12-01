; Hand-assembled ELF64 test program: calls the PC-V runtime table.
bits 64
org 0x400000
ehdr:
    db 0x7F, 'ELF', 2, 1, 1, 0
    times 8 db 0
    dw 2, 62
    dd 1
    dq _start
    dq phdr - $$
    dq 0
    dd 0
    dw 64, 56, 1, 0, 0, 0
phdr:
    dd 1, 7
    dq 0
    dq $$
    dq $$
    dq filesz
    dq filesz
    dq 0x1000
_start:
    sub rsp, 8
    mov edi, msg
    call [0x300000 + 0*8]       ; rt_print_str
    movsd xmm0, [num]
    call [0x300000 + 1*8]       ; rt_print_num
    call [0x300000 + 2*8]       ; rt_print_nl
    add rsp, 8
    ret
msg: dd 22
     db "Hello from an ELF file!"
     db 0
align 8
num: dq 3.14159
filesz equ $ - $$
