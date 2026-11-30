// PC-V kernel main.

fn main() {
	serial_init()
	serial_puts('PC-V kernel starting\n')
	if !bootinfo_load() {
		serial_puts('bad bootinfo\n')
		return
	}
	r := largest_free_region()
	mut hend := r.base + r.len
	if hend > 0xC0000000 {
		hend = 0xC0000000
	}
	heap_init(r.base, hend)
	serial_puts('heap region base=${r.base:08x} len=${r.len:08x}\n')
	if !gfx_init() {
		serial_puts('no graphics mode\n')
	} else {
		console_init()
	}
	idt_init()
	pic_init()
	timer_init()
	kbd_init()
	mouse_init()
	sti()
	println('PC-V')
	println('heap ${heap_total() / 1024 / 1024} MiB, mouse ${mouse_ok}')
	for {
		c := kbd_wait()
		if c < 256 {
			con.putc(u8(c))
		} else {
			print('<${c:x}>')
		}
		console_flush()
	}
}
