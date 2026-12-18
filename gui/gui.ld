/* PC-V desktop: an ELF that the kernel loads at 0xA00000 (kernel/kmem.v). */
ENTRY(_start)
SECTIONS
{
    . = 0xA00000;
    .text : {
        *(.text.entry)
        *(.text .text.*)
    }
    .rodata : { *(.rodata .rodata.*) }
    . = ALIGN(16);
    .data : { *(.data .data.*) }
    . = ALIGN(16);
    .bss : {
        *(COMMON)
        *(.bss .bss.*)
    }
    ASSERT(. <= 0x1000000, "desktop too large: must end below 0x1000000")
    /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) *(.note.gnu.property) }
}
