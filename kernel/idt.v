// IDT, exception handling and IRQ dispatch.

@[packed]
struct IdtEntry {
mut:
	lo    u16
	sel   u16
	ist   u8
	flags u8
	mid   u16
	hi    u32
	zero  u32
}

@[packed]
struct Idtr {
mut:
	limit u16
	base  u64
}

// Register frame pushed by isr.asm (lowest address first).
pub struct Frame {
pub mut:
	r15    u64
	r14    u64
	r13    u64
	r12    u64
	r11    u64
	r10    u64
	r9     u64
	r8     u64
	rdi    u64
	rsi    u64
	rbp    u64
	rbx    u64
	rdx    u64
	rcx    u64
	rax    u64
	int_no u64
	err    u64
	rip    u64
	cs     u64
	rflags u64
	rsp    u64
	ss     u64
}

__global idt [256]IdtEntry
__global idtr Idtr

const exc_names = ['Divide error', 'Debug', 'NMI', 'Breakpoint', 'Overflow', 'Bound range exceeded',
	'Invalid opcode', 'Device not available', 'Double fault', 'Coprocessor overrun', 'Invalid TSS',
	'Segment not present', 'Stack fault', 'General protection fault', 'Page fault', 'Reserved',
	'x87 FPU error', 'Alignment check', 'Machine check', 'SIMD exception', 'Virtualization',
	'Reserved', 'Reserved', 'Reserved', 'Reserved', 'Reserved', 'Reserved', 'Reserved', 'Reserved',
	'Reserved', 'Security', 'Reserved']

fn idt_set_gate(n int, addr u64, flags u8) {
	idt[n].lo = u16(addr & 0xFFFF)
	idt[n].sel = 0x28
	idt[n].ist = 0
	idt[n].flags = flags
	idt[n].mid = u16((addr >> 16) & 0xFFFF)
	idt[n].hi = u32(addr >> 32)
	idt[n].zero = 0
}

pub fn idt_init() {
	for i in 0 .. 256 {
		idt[i].lo = 0
		idt[i].sel = 0
		idt[i].ist = 0
		idt[i].flags = 0
		idt[i].mid = 0
		idt[i].hi = 0
		idt[i].zero = 0
	}
	for i in 0 .. 48 {
		idt_set_gate(i, C.kisr_addr(u32(i)), 0x8E)
	}
	idt_set_gate(0x80, C.kisr_addr(0x80), 0xEE)
	idtr.limit = u16(sizeof(IdtEntry) * 256 - 1)
	idtr.base = u64(&idt[0])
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
	msg += 'RIP=${f.rip:016x} CS=${f.cs:04x} RFLAGS=${f.rflags:08x} ERR=${f.err:08x}\n'
	msg += 'RAX=${f.rax:016x} RBX=${f.rbx:016x} RCX=${f.rcx:016x} RDX=${f.rdx:016x}\n'
	msg += 'RSI=${f.rsi:016x} RDI=${f.rdi:016x} RBP=${f.rbp:016x} RSP=${f.rsp:016x}'
	if n == 14 {
		msg += ' CR2=${C.kget_cr2():016x}'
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
