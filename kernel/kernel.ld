/* PC-V kernel linker script: flat binary loaded at 0x100000 (1 MiB) */
ENTRY(_start)
SECTIONS
{
    . = 0x100000;
    .text : {
        *(.text.entry)
        *(.text .text.*)
    }
    .rodata : { *(.rodata .rodata.*) }
    . = ALIGN(4);
    .data : { *(.data .data.*) }
    . = ALIGN(4);
    .bss : {
        __bss_start = .;
        *(COMMON)
        *(.bss .bss.*)
        . = ALIGN(4096);
        __bss_end = .;
    }
    __kernel_end = .;
    /* 0x200000 and up holds the kernel stack, page tables, runtime area and programs */
    ASSERT(__kernel_end <= 0x1F0000, "kernel image + bss too large: must end below 0x1F0000")
    /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) *(.note.gnu.property) }
}
