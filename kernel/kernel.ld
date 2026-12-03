/* PC-V kernel linker script: flat binary loaded at 0x10000 */
ENTRY(_start)
SECTIONS
{
    . = 0x10000;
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
    /* 0xA0000 and up is the VGA window: kernel image + bss must stay below it */
    ASSERT(__kernel_end <= 0x9F000, "kernel image too large: must end below 0x9F000")
    /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) *(.note.gnu.property) }
}
