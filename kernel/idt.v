// IDT, exception handling and IRQ dispatch.

@[packed]
struct IdtEntry {
mut:
	lo    u16
	sel   u16
	zero  u8
	flags u8
	hi    u16
}

@[packed]
struct Idtr {
mut:
	limit u16
	base  u32
}

// Register frame pushed by isr.asm (lowest address first).
pub struct Frame {
pub mut:
	gs     u32
	fs     u32
	es     u32
	ds     u32
	edi    u32
	esi    u32
	ebp    u32
	esp_d  u32
	ebx    u32
	edx    u32
	ecx    u32
	eax    u32
	int_no u32
	err    u32
	eip    u32
	cs     u32
	eflags u32
}

__global idt [256]IdtEntry
__global idtr Idtr

const exc_names = ['Divide error', 'Debug', 'NMI', 'Breakpoint', 'Overflow', 'Bound range exceeded',
	'Invalid opcode', 'Device not available', 'Double fault', 'Coprocessor overrun', 'Invalid TSS',
	'Segment not present', 'Stack fault', 'General protection fault', 'Page fault', 'Reserved',
	'x87 FPU error', 'Alignment check', 'Machine check', 'SIMD exception', 'Virtualization',
	'Reserved', 'Reserved', 'Reserved', 'Reserved', 'Reserved', 'Reserved', 'Reserved', 'Reserved',
	'Reserved', 'Security', 'Reserved']

fn idt_set_gate(n int, addr u32, flags u8) {
	idt[n].lo = u16(addr & 0xFFFF)
	idt[n].sel = 0x08
	idt[n].zero = 0
	idt[n].flags = flags
	idt[n].hi = u16(addr >> 16)
}

pub fn idt_init() {
	for i in 0 .. 256 {
		idt[i].lo = 0
		idt[i].sel = 0
		idt[i].zero = 0
		idt[i].flags = 0
		idt[i].hi = 0
	}
	for i in 0 .. 48 {
		idt_set_gate(i, C.kisr_addr(u32(i)), 0x8E)
	}
	idt_set_gate(0x80, C.kisr_addr(0x80), 0xEE)
	idtr.limit = u16(sizeof(IdtEntry) * 256 - 1)
	idtr.base = u32(&idt[0])
	C.kload_idt(&idtr)
}

pub fn pic_init() {
	// remap the PICs to vectors 0x20..0x2F
	outb(0x20, 0x11)
	io_wait()
	outb(0xA0, 0x11)
	io_wait()
	outb(0x21, 0x20)
	io_wait()
	outb(0xA1, 0x28)
	io_wait()
	outb(0x21, 0x04)
	io_wait()
	outb(0xA1, 0x02)
	io_wait()
	outb(0x21, 0x01)
	io_wait()
	outb(0xA1, 0x01)
	io_wait()
	outb(0x21, 0xF8) // IRQ0 timer, IRQ1 keyboard, IRQ2 cascade
	outb(0xA1, 0xEF) // IRQ12 mouse
}

fn io_wait() {
	outb(0x80, 0)
}

fn pic_eoi(irq int) {
	if irq >= 8 {
		outb(0xA0, 0x20)
	}
	outb(0x20, 0x20)
}

@[export: 'isr_dispatch']
pub fn isr_dispatch(f &Frame) {
	n := int(f.int_no)
	if n < 32 {
		exception(f)
		return
	}
	if n >= 32 && n < 48 {
		irq := n - 32
		if irq == 7 || irq == 15 {
			// possible spurious interrupt: check the in-service register
			port := if irq == 7 { u16(0x20) } else { u16(0xA0) }
			outb(port, 0x0B)
			if (inb(port) & 0x80) == 0 {
				if irq == 15 {
					outb(0x20, 0x20)
				}
				return
			}
		}
		irq_dispatch(irq)
		pic_eoi(irq)
		return
	}
	if n == 0x80 {
		syscall_dispatch(f)
	}
}

fn syscall_dispatch(f &Frame) {
	_ = f
}

fn irq_dispatch(irq int) {
	match irq {
		0 { timer_irq() }
		1 { kbd_irq() }
		12 { mouse_irq() }
		else {}
	}
}

fn exception(f &Frame) {
	cli()
	n := int(f.int_no)
	name := if n < exc_names.len { exc_names[n] } else { 'Exception' }
	mut msg := 'EXCEPTION ${n}: ${name}\n'
	msg += 'EIP=${f.eip:08x} CS=${f.cs:04x} EFLAGS=${f.eflags:08x} ERR=${f.err:08x}\n'
	msg += 'EAX=${f.eax:08x} EBX=${f.ebx:08x} ECX=${f.ecx:08x} EDX=${f.edx:08x}\n'
	msg += 'ESI=${f.esi:08x} EDI=${f.edi:08x} EBP=${f.ebp:08x}'
	if n == 14 {
		msg += ' CR2=${C.kget_cr2():08x}'
	}
	msg += '\n'
	serial_puts(msg)
	panic_screen(msg)
}

// Replaced with a graphical panic screen once the console exists.
pub fn panic_screen(msg string) {
	_ = msg
	for {
		cli()
		hlt()
	}
}
