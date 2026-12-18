// The BASIC environment: direct mode, program entry, RUN / COMPILE.
// This is what PC-V boots into (like N88-BASIC on a PC-98).


fn str_upper(s string) string {
	mut o := []u8{}
	for i in 0 .. s.len {
		c := s[i]
		o << if c >= `a` && c <= `z` { c - 32 } else { c }
	}
	return o.bytestr()
}

fn trim_sp(s string) string {
	mut a := 0
	mut b := s.len
	for a < b && (s[a] == ` ` || s[a] == `\t`) {
		a++
	}
	for b > a && (s[b - 1] == ` ` || s[b - 1] == `\t`) {
		b--
	}
	return s[a..b]
}

fn unquote(s string) string {
	t := trim_sp(s)
	if t.len >= 2 && t[0] == `"` && t[t.len - 1] == `"` {
		return t[1..t.len - 1]
	}
	if t.len >= 1 && t[0] == `"` {
		return t[1..]
	}
	return t
}

fn has_ext(name string, ext string) bool {
	u := str_upper(name)
	return u.len >= ext.len && u[u.len - ext.len..] == ext
}

// Run a compiled image and report how it ended.
fn exec_image(img []u8) {
	files_close_all()
	poke8(ctl_poll, 0)
	kbd_flush()
	code := elf_exec(img) or {
		kprint('${err.msg()}\n')
		-1
	}
	out_chan = 0
	in_chan = 0
	console_flush()
	if code == 101 {
		handle_pending()
	}
}

fn kbd_flush() {
	kq_tail = kq_head
}

fn run_program() {
	runtime_clear_vars()
	img := compile_program() or {
		kprint('${err.msg()}\n')
		return
	}
	exec_image(img)
}

fn run_file(name string) {
	if has_ext(name, '.ELF') {
		data := fs_read_file(name) or {
			kprint('File not found\n')
			return
		}
		exec_image(data)
		return
	}
	if !prog_load(name) {
		kprint('File not found\n')
		return
	}
	run_program()
}

fn compile_to_file(name string) {
	runtime_clear_vars()
	img := compile_program() or {
		kprint('${err.msg()}\n')
		return
	}
	out := with_ext(name, '.ELF')
	if fs_write_file(out, img) {
		kprint('Written ${str_upper(out)} (${img.len} bytes)\n')
	} else {
		kprint('Disk write error\n')
	}
}

fn handle_pending() {
	cmd := pending_cmd
	arg := pending_arg
	pending_cmd = ''
	pending_arg = ''
	match cmd {
		'RUN' {
			if arg == '' {
				run_program()
			} else {
				run_file(arg)
			}
		}
		'SYSTEM' {
			files_close_all()
			reboot()
		}
		'GUI' {
			gui_launch()
		}
		else {}
	}
}

pub fn reboot() {
	cli()
	for _ in 0 .. 100000 {
		if (inb(0x64) & 2) == 0 {
			break
		}
	}
	outb(0x64, 0xFE)
	for {
		hlt()
	}
}

// Execute one line typed at the prompt.
// Returns true when "Ok" should be printed afterwards.
fn direct_line(line string) bool {
	t := trim_sp(line)
	if t.len == 0 || t == 'Ok' {
		return false
	}
	if t[0] >= `0` && t[0] <= `9` {
		prog_add_text(t)
		return false
	}
	// don't let the output mix with old screen contents
	con.clear_below()
	console_flush() // present now, so it can't overwrite what the program draws directly
	run_command(t)
	return true
}

fn run_command(t string) {
	u := str_upper(t)
	if u == 'RUN' {
		run_program()
		return
	}
	if u.starts_with('RUN ') || u.starts_with('RUN"') {
		rest := trim_sp(t[3..])
		if rest.len > 0 && rest[0] >= `0` && rest[0] <= `9` {
			run_program()
		} else {
			run_file(unquote(rest))
		}
		return
	}
	if u.starts_with('COMPILE') {
		rest := unquote(t[7..])
		compile_to_file(if rest.len > 0 { rest } else { 'A' })
		return
	}
	if has_ext(t, '.ELF') && !t.contains(' ') {
		run_file(t)
		return
	}
	// "CHESS" alone starts CHESS.BAS from here or from /SAMPLES
	if path := find_program(t) {
		run_file(path)
		return
	}
	img := compile_direct(t) or {
		kprint('${err.msg()}\n')
		return
	}
	exec_image(img)
}

pub fn basic_main() {
	kprint('PC-V ${pcv_version}  BASIC (native x86-64 compiler)\n')
	kprint('${heap_total() / 1024 / 1024} MiB RAM  ${fat_free_bytes() / 1024} KiB free\n')
	if fs.ok {
		kprint('${fat_describe()}\n')
	}
	bc.begin()
	comp_symbols_reset()
	serial_mirror = true // from here on, console output is mirrored to COM1 (used by the tests)
	// optional auto-start
	if fs_exists('AUTOEXEC.ELF') {
		run_file('AUTOEXEC.ELF')
	} else if fs_exists('AUTOEXEC.BAS') {
		run_file('AUTOEXEC.BAS')
	}
	mut ok := true
	for {
		if ok {
			kprint('Ok\n')
		}
		console_flush()
		con.cur_vis = true // a program may have hidden it
		mouse_overlay = false
		ok = direct_line(screen_edit())
	}
}

// Name typed at the prompt that is not a statement: find a program to run.
fn find_program(word string) ?string {
	name := str_upper(word)
	if name.len < 1 || name.len > 8 || name[0] < `A` || name[0] > `Z` || is_keyword(name) {
		return none
	}
	for c in name {
		if !((c >= `A` && c <= `Z`) || (c >= `0` && c <= `9`) || c == `_`) {
			return none
		}
	}
	for path in ['${name}.ELF', '${name}.BAS', '/SAMPLES/${name}.BAS', '/SAMPLES/${name}.ELF'] {
		if fs_exists(path) {
			return path
		}
	}
	return none
}
