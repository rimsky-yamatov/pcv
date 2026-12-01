; Port I/O and CPU control helpers (System V AMD64 ABI).
[bits 64]
section .text

global kinb
kinb:
    mov edx, edi
    xor eax, eax
    in al, dx
    ret
global kinw
kinw:
    mov edx, edi
    xor eax, eax
    in ax, dx
    ret
global kind
kind:
    mov edx, edi
    in eax, dx
    ret
global koutb
koutb:
    mov edx, edi
    mov eax, esi
    out dx, al
    ret
global koutw
koutw:
    mov edx, edi
    mov eax, esi
    out dx, ax
    ret
global koutd
koutd:
    mov edx, edi
    mov eax, esi
    out dx, eax
    ret
; void kinsw(port, buf, words)
global kinsw
kinsw:
    mov ecx, edx
    mov edx, edi
    mov rdi, rsi
    cld
    rep insw
    ret
; void koutsw(port, buf, words)
global koutsw
koutsw:
    mov ecx, edx
    mov edx, edi
    cld
    rep outsw
    ret

global kcli
kcli:
    cli
    ret
global ksti
ksti:
    sti
    ret
global khlt
khlt:
    hlt
    ret
global kget_eflags
kget_eflags:
    pushfq
    pop rax
    ret
global kget_cr0
kget_cr0:
    mov rax, cr0
    ret
global kget_cr2
kget_cr2:
    mov rax, cr2
    ret
global kload_idt
kload_idt:
    lidt [rdi]
    ret
