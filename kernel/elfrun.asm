; Run a loaded program: kelf_run(entry) calls it and returns its exit code;
; kelf_abort(code) unwinds back to kelf_run from anywhere (break, errors).
[bits 64]
section .text

global kelf_run
kelf_run:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    push qword [rel elf_rsp]       ; the caller's frame: a program may run programs
    push rax                       ; (padding: keeps the program's entry 16-byte aligned for SSE)
    mov [rel elf_rsp], rsp
    sub rsp, 8
    call rdi
    xor eax, eax
.out:
    mov rsp, [rel elf_rsp]
    add rsp, 8
    pop qword [rel elf_rsp]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

global kelf_abort
kelf_abort:
    mov eax, edi
    jmp kelf_run.out

; kerr_jump(handler): ON ERROR - drop back to the program frame and jump to the
; handler address (program value/GOSUB stacks are reset)
global kerr_jump
kerr_jump:
    mov rsp, [0x301018]
    mov r12d, 0x380000
    mov r13d, 0x390000
    jmp rdi

section .data
align 8
elf_rsp: dq 0
