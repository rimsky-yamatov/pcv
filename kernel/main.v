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
	mut hstart := u64(r.base)
	if hstart < heap_base {
		hstart = heap_base // below that: kernel, runtime area and program space
	}
	heap_init(hstart, u64(hend))
	rt_init()
	rt_runtime_init()
	svc_init()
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
	disk_init()
	if fat_mount_auto() {
		fs_cwd_path = '/'
	} else {
		kprint('FAT16 volume not found - file commands are unavailable\n')
	}
	basic_main()
}
