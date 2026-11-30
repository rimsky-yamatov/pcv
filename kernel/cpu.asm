; Port I/O and CPU control helpers (cdecl).
[bits 32]
section .text

global kinb
kinb:
    mov edx, [esp + 4]
    xor eax, eax
    in al, dx
    ret
global kinw
kinw:
    mov edx, [esp + 4]
    xor eax, eax
    in ax, dx
    ret
global kind
kind:
    mov edx, [esp + 4]
    in eax, dx
    ret
global koutb
koutb:
    mov edx, [esp + 4]
    mov eax, [esp + 8]
    out dx, al
    ret
global koutw
koutw:
    mov edx, [esp + 4]
    mov eax, [esp + 8]
    out dx, ax
    ret
global koutd
koutd:
    mov edx, [esp + 4]
    mov eax, [esp + 8]
    out dx, eax
    ret
; void kinsw(port, buf, words)
global kinsw
kinsw:
    push edi
    mov edx, [esp + 8]
    mov edi, [esp + 12]
    mov ecx, [esp + 16]
    cld
    rep insw
    pop edi
    ret
; void koutsw(port, buf, words)
global koutsw
koutsw:
    push esi
    mov edx, [esp + 8]
    mov esi, [esp + 12]
    mov ecx, [esp + 16]
    cld
    rep outsw
    pop esi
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
    pushfd
    pop eax
    ret
global kget_cr0
kget_cr0:
    mov eax, cr0
    ret
global kget_cr2
kget_cr2:
    mov eax, cr2
    ret
global kload_idt
kload_idt:
    mov eax, [esp + 4]
    lidt [eax]
    ret
global kload_gdt
kload_gdt:
    mov eax, [esp + 4]
    lgdt [eax]
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    jmp 0x08:.flush
.flush:
    ret
