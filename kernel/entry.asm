; PC-V kernel entry point (x86-64). Loaded at 0x100000 by stage2 in long mode
; with an identity-mapped 4 GiB address space; eax = 'PCV1', ebx = BOOTINFO.
%include "../boot/config.inc"
[bits 64]

extern main
extern __bss_start
extern __bss_end

section .text.entry
global _start
_start:
    cld
    cmp eax, PCV_MAGIC
    jne .bad
    mov rsp, KERNEL_STACK
    mov [rel bootinfo_ptr], rbx

    ; zero .bss
    mov rdi, __bss_start
    mov rcx, __bss_end
    sub rcx, rdi
    shr rcx, 3
    xor eax, eax
    rep stosq

    xor edi, edi
    xor esi, esi
    call main
.hang:
    cli
    hlt
    jmp .hang
.bad:
    mov dword [0xB8000], 0x4F454F42   ; "BE" in red: bad entry magic
    jmp .hang

section .text
global kbootinfo
kbootinfo:
    mov rax, [rel bootinfo_ptr]
    ret

; void kbios_call(struct bios_regs *r): tail-call the stage2 thunk
global kbios_call
kbios_call:
    mov eax, [BOOTINFO + BI_THUNK]
    jmp rax

section .data
bootinfo_ptr: dq 0
