; bios_call: call a real-mode BIOS interrupt from 64-bit long mode.
;
;   void bios_call(struct bios_regs *r);        (SysV: r in rdi, interrupts masked)
;
; struct bios_regs (11 dwords):
;   eax ebx ecx edx esi edi ebp es ds flags intno
;
; Path: long mode -> compatibility mode -> 32-bit protected (paging off,
; LME off) -> 16-bit protected -> real mode, and back again. The register
; block is bounced through low memory (BIOS_REGS), so callers must also place
; any buffers below 1 MiB (see BIOS_BUF / BIOS_DAP).

%define R_EAX   0
%define R_EBX   4
%define R_ECX   8
%define R_EDX   12
%define R_ESI   16
%define R_EDI   20
%define R_EBP   24
%define R_ES    28
%define R_DS    32
%define R_FLAGS 36
%define R_INTNO 40

[bits 64]
bios_call:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    pushfq
    cli
    mov [saved_rsp], rsp
    mov [saved_ptr], rdi
    sidt [saved_idt]
    mov rax, cr3
    mov [saved_cr3], rax
    mov rsi, rdi
    mov edi, BIOS_REGS
    mov ecx, 11
    cld
    rep movsd
    push qword 0x08                 ; far return into 32-bit compatibility mode
    lea rax, [rel .compat]
    push rax
    retfq

[bits 32]
.compat:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov eax, cr0
    and eax, 0x7FFFFFFF             ; paging off (leaves long mode)
    mov cr0, eax
    mov ecx, 0xC0000080
    rdmsr
    and eax, ~0x100                 ; LME off
    wrmsr
    mov eax, cr4
    and eax, ~0x20                  ; PAE off
    mov cr4, eax
    jmp 0x18:.p16

[bits 16]
.p16:
    mov ax, 0x20
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov eax, cr0
    and eax, 0x7FFFFFFE
    mov cr0, eax
    jmp 0x0000:.rm
.rm:
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, RM_STACK
    lidt [rm_idtr]
    mov al, [BIOS_REGS + R_INTNO]
    mov [.int_op + 1], al
    mov eax, [BIOS_REGS + R_EAX]
    mov ebx, [BIOS_REGS + R_EBX]
    mov ecx, [BIOS_REGS + R_ECX]
    mov edx, [BIOS_REGS + R_EDX]
    mov esi, [BIOS_REGS + R_ESI]
    mov edi, [BIOS_REGS + R_EDI]
    mov ebp, [BIOS_REGS + R_EBP]
    mov es, [BIOS_REGS + R_ES]
    push word [BIOS_REGS + R_DS]
    pop ds
.int_op:
    int 0x00
    pushfd
    mov [cs:BIOS_REGS + R_EAX], eax
    mov [cs:BIOS_REGS + R_EBX], ebx
    mov [cs:BIOS_REGS + R_ECX], ecx
    mov [cs:BIOS_REGS + R_EDX], edx
    mov [cs:BIOS_REGS + R_ESI], esi
    mov [cs:BIOS_REGS + R_EDI], edi
    mov [cs:BIOS_REGS + R_EBP], ebp
    pop dword [cs:BIOS_REGS + R_FLAGS]
    xor eax, eax
    mov ax, es
    mov [cs:BIOS_REGS + R_ES], eax
    mov ax, ds
    mov [cs:BIOS_REGS + R_DS], eax
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    lgdt [gdtr]
    mov eax, cr0
    or al, 1
    mov cr0, eax
    jmp 0x08:.p32

[bits 32]
.p32:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, [saved_rsp]
    ; back to long mode
    mov eax, cr4
    or eax, 0x20
    mov cr4, eax
    mov eax, [saved_cr3]
    mov cr3, eax
    mov ecx, 0xC0000080
    rdmsr
    or eax, 0x100
    wrmsr
    mov eax, cr0
    or eax, 0x80000000
    mov cr0, eax
    jmp 0x28:.lm

[bits 64]
.lm:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov rsp, [saved_rsp]
    lidt [saved_idt]
    mov esi, BIOS_REGS
    mov rdi, [saved_ptr]
    mov ecx, 11
    cld
    rep movsd
    popfq
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

align 8
saved_rsp:  dq 0
saved_ptr:  dq 0
saved_cr3:  dq 0
saved_idt:  dw 0
            dq 0
rm_idtr:    dw 0x03FF
            dd 0
