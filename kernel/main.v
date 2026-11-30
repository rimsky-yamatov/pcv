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
	mut buf := [512]u8{}
	if disk_read(0, 1, &buf[0]) {
		println('MBR sig ${buf[510]:02x}${buf[511]:02x} part1 lba=${u32(buf[454]) | u32(buf[455]) << 8}')
	} else {
		println('disk read failed')
	}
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
