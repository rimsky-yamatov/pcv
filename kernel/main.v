// PC-V kernel main.

fn main() {
	serial_init()
	serial_puts('PC-V kernel starting\n')
	if !bootinfo_load() {
		serial_puts('bad bootinfo\n')
		return
	}
	r := largest_free_region()
	// keep the heap below 3 GiB to avoid MMIO windows on odd maps
	mut hend := r.base + r.len
	if hend > 0xC0000000 {
		hend = 0xC0000000
	}
	heap_init(r.base, hend)
	serial_puts('heap region base=${r.base:08x} len=${r.len:08x}\n')
	println('hello from V, heap ${heap_total() / 1024 / 1024} MiB')
	mut a := []int{}
	for i in 0 .. 1000 {
		a << i * i
	}
	println('sum check ${a[999]} used=${heap_used()}')
	idt_init()
	pic_init()
	timer_init()
	sti()
	serial_puts('interrupts on\n')
	mut last := u32(0)
	for {
		hlt()
		if ticks() / 100 != last {
			last = ticks() / 100
			serial_puts('tick ${ticks()}\n')
			if last >= 3 {
				// deliberate test: trigger #DE
				z := int(last) - 3
				serial_puts('div ${10 / z}\n')
			}
		}
	}
}
