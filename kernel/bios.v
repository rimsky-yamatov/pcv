// Calling real-mode BIOS interrupts through the stage2 thunk.

pub struct BiosRegs {
pub mut:
	eax   u32
	ebx   u32
	ecx   u32
	edx   u32
	esi   u32
	edi   u32
	ebp   u32
	es    u32
	ds    u32
	flags u32
	intno u32
}

// Fixed low-memory scratch areas (see boot/config.inc).
const bios_dap = u32(0x2900)
pub const bios_buf = u32(0x3000)
pub const bios_buf_size = u32(0x2000)

pub fn bios_int(intno u32, mut r BiosRegs) {
	r.intno = intno
	// the BIOS may enable interrupts; keep every IRQ masked so none can
	// vector into the real-mode IVT while the PIC is remapped
	m1 := inb(0x21)
	m2 := inb(0xA1)
	outb(0x21, 0xFF)
	outb(0xA1, 0xFF)
	C.kbios_call(voidptr(r))
	outb(0x21, m1)
	outb(0xA1, m2)
}
