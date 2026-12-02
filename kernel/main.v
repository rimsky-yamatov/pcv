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
	if fat_mount() {
		println('FAT16 ok: ${fat_free_bytes() / 1024} KiB free of ${fat_total_bytes() / 1024} KiB')
		ents := fs_list('/') or { []DirEnt{} }
		for e in ents {
			println('${e.name:-12} ${e.size:8} ${if e.is_dir() { '<DIR>' } else { '' }}')
		}
		data := fs_read_file('HELLO.TXT') or { []u8{} }
		println('read ${data.len} bytes')
		mut w := []u8{}
		for i in 0 .. 5000 {
			w << u8(`A` + i % 26)
		}
		println('write: ${fs_write_file('TEST.BIN', w)}')
		println('mkdir: ${fs_mkdir('SUB')}')
		println('write2: ${fs_write_file('SUB/IN.TXT', 'inside'.bytes())}')
		println('rename: ${fs_rename('HELLO.TXT', 'HI.TXT')}')
		img := fs_read_file('TEST.ELF') or { []u8{} }
		if img.len > 0 {
			println('running TEST.ELF (${img.len} bytes)')
			code := elf_exec(img) or {
				println('exec failed: ${err.msg()}')
				-1
			}
			println('exit code ${code}')
		}
	} else {
		println('FAT mount failed')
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
