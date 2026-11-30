; PC-V kernel entry point. Loaded at 0x10000 by stage2 in 32-bit protected
; mode with a flat GDT; eax = 'PCV1', ebx = pointer to BOOTINFO.
%include "../boot/config.inc"
[bits 32]

extern main
extern __bss_start
extern __bss_end

section .text.entry
global _start
_start:
    cld
    cmp eax, PCV_MAGIC
    jne .bad
    mov esp, KERNEL_STACK
    mov [bootinfo_ptr], ebx

    ; zero .bss
    mov edi, __bss_start
    mov ecx, __bss_end
    sub ecx, edi
    shr ecx, 2
    xor eax, eax
    rep stosd

    ; enable the x87 FPU: CR0.EM=0, CR0.MP=1, CR0.NE=1, CR0.TS=0
    mov eax, cr0
    and eax, ~((1 << 2) | (1 << 3))
    or eax, (1 << 1) | (1 << 5)
    mov cr0, eax
    fninit

    push dword 0
    push dword 0
    call main
    add esp, 8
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
    mov eax, [bootinfo_ptr]
    ret

; void kbios_call(struct bios_regs *r): tail-call the stage2 thunk
global kbios_call
kbios_call:
    jmp dword [BOOTINFO + BI_THUNK]

; void kcall_addr(uint32_t addr): call a machine-code routine
global kcall_addr
kcall_addr:
    mov eax, [esp + 4]
    pushad
    call eax
    popad
    ret

section .data
bootinfo_ptr: dd 0
