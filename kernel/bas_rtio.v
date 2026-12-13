// BASIC runtime: console I/O, files, program-control commands.

__global out_chan int
__global in_chan int
__global in_fields []string
__global in_idx int
__global pending_cmd string
__global pending_arg string

struct FileH {
mut:
	open bool
	mode int // 0 input, 1 output, 2 append
	name string
	data []u8
	pos  int
}

__global files [17]FileH

fn out_flush_console() {
	console_flush()
}

fn out_write(s string) {
	if out_chan > 0 {
		for i in 0 .. s.len {
			files[out_chan].data << s[i]
		}
		return
	}
	kprint(s)
}

fn cur_col() int {
	if out_chan > 0 || !console_ready {
		return 0
	}
	return con.cx
}

fn rtf_print_str(p u64) {
	out_write(bs_string(p))
}

fn rtf_print_num(x f64) {
	s := fmt_num(x)
	if x >= 0 {
		out_write(' ' + s + ' ')
	} else {
		out_write(s + ' ')
	}
}

fn rtf_print_nl() {
	out_write('\n')
}

fn spaces(n int) string {
	mut s := ''
	for _ in 0 .. n {
		s += ' '
	}
	return s
}

fn rtf_print_comma() {
	col := cur_col()
	target := (col / 14 + 1) * 14
	out_write(spaces(target - col))
}

fn rtf_print_tab(n f64) {
	col := cur_col()
	target := int(n) - 1
	if target > col {
		out_write(spaces(target - col))
	}
}

fn rtf_print_spc(n f64) {
	if int(n) > 0 {
		out_write(spaces(int(n)))
	}
}

fn rtf_set_out(n f64) {
	k := int(n)
	if k < 1 || k > 16 || !files[k].open || files[k].mode == 0 {
		rt_fail('Bad file number')
		return
	}
	out_chan = k
}

fn rtf_clr_out() {
	out_chan = 0
}

fn rtf_set_in(n f64) {
	k := int(n)
	if k < 1 || k > 16 || !files[k].open || files[k].mode != 0 {
		rt_fail('Bad file number')
		return
	}
	in_chan = k
}

fn rtf_clr_in() {
	in_chan = 0
}

// ---- line input ----
fn do_break() {
	console_flush()
	ln := peek32(ctl_line)
	if ln == 0 {
		kprint('\nBreak\n')
	} else {
		kprint('\nBreak in ${ln}\n')
	}
	elf_abort(103)
}

__global hist []string
__global hist_pos int

fn replace_line(mut buf []u8, text string) {
	for buf.len > 0 {
		buf.delete_last()
		kprint('\b \b')
	}
	for i in 0 .. text.len {
		buf << text[i]
	}
	kprint(text)
}

pub fn read_line() string {
	mut buf := []u8{}
	hist_pos = hist.len
	for {
		k := kbd_wait()
		if k == key_up && hist_pos > 0 {
			hist_pos--
			replace_line(mut buf, hist[hist_pos])
			continue
		}
		if k == key_down && hist_pos < hist.len {
			hist_pos++
			replace_line(mut buf, if hist_pos < hist.len { hist[hist_pos] } else { '' })
			continue
		}
		if k == 13 || k == 10 {
			kprint('\n')
			if buf.len > 0 && (hist.len == 0 || hist[hist.len - 1] != buf.bytestr()) {
				hist << buf.bytestr()
			}
			break
		}
		if k == 3 {
			do_break()
			return ''
		}
		if k == 8 {
			if buf.len > 0 {
				buf.delete_last()
				kprint('\b \b')
			}
			continue
		}
		if k == 27 {
			for buf.len > 0 {
				buf.delete_last()
				kprint('\b \b')
			}
			continue
		}
		if k >= 32 && k < 256 {
			buf << u8(k)
			kprint(u8(k).ascii_str())
		}
	}
	return buf.bytestr()
}

fn file_read_line(k int) ?string {
	mut f := &files[k]
	if f.pos >= f.data.len {
		return none
	}
	mut s := []u8{}
	for f.pos < f.data.len {
		c := f.data[f.pos]
		f.pos++
		if c == `\n` {
			break
		}
		if c != `\r` {
			s << c
		}
	}
	return s.bytestr()
}

fn split_fields(line string) []string {
	mut out := []string{}
	mut i := 0
	for i <= line.len {
		for i < line.len && line[i] == ` ` {
			i++
		}
		if i < line.len && line[i] == `"` {
			mut j := i + 1
			for j < line.len && line[j] != `"` {
				j++
			}
			out << line[i + 1..j]
			i = j + 1
			for i < line.len && line[i] != `,` {
				i++
			}
			i++
			continue
		}
		mut j := i
		for j < line.len && line[j] != `,` {
			j++
		}
		mut f := line[i..j]
		for f.len > 0 && f[f.len - 1] == ` ` {
			f = f[..f.len - 1]
		}
		out << f
		i = j + 1
	}
	return out
}

fn rtf_input_start(prompt u64, flag u64) {
	in_fields = []string{}
	in_idx = 0
	if in_chan > 0 {
		line := file_read_line(in_chan) or {
			rt_fail('Input past end')
			return
		}
		in_fields = split_fields(line)
		return
	}
	if prompt != 0 {
		out_write(bs_string(prompt))
	}
	if flag != 0 {
		out_write('? ')
	}
	console_flush()
	in_fields = split_fields(read_line())
}

fn next_field() string {
	if in_idx >= in_fields.len {
		if in_chan > 0 {
			rt_fail('Input past end')
			return ''
		}
		out_write('?? ')
		console_flush()
		more := split_fields(read_line())
		for m in more {
			in_fields << m
		}
		if in_idx >= in_fields.len {
			return ''
		}
	}
	f := in_fields[in_idx]
	in_idx++
	return f
}

fn rtf_input_n() f64 {
	f := next_field()
	v, _ := parse_num(f)
	return v
}

fn rtf_input_s() u64 {
	return temp_str(next_field())
}

fn rtf_line_input(prompt u64) u64 {
	if in_chan > 0 {
		line := file_read_line(in_chan) or {
			rt_fail('Input past end')
			return 0
		}
		return temp_str(line)
	}
	if prompt != 0 {
		out_write(bs_string(prompt))
	}
	console_flush()
	return temp_str(read_line())
}

fn rtf_inkey() u64 {
	present() // games poll the keyboard once per frame
	k := kbd_getc()
	if k < 0 {
		return 0
	}
	if k == 3 {
		do_break()
		return 0
	}
	mut b := [u8(0)]
	if k < 256 {
		b[0] = u8(k)
	} else if k == key_right {
		b[0] = 28
	} else if k == key_left {
		b[0] = 29
	} else if k == key_up {
		b[0] = 30
	} else if k == key_down {
		b[0] = 31
	} else {
		return 0
	}
	return temp_from_bytes(b.data, 1)
}

fn rtf_inputs(n f64, f f64) u64 {
	k := int(n)
	if k <= 0 {
		return 0
	}
	r := temp_alloc(k)
	for i in 0 .. k {
		c := kbd_wait()
		if c == 3 {
			do_break()
			return 0
		}
		poke8(r + 4 + u64(i), if c < 256 { u8(c) } else { u8(`?`) })
	}
	return r
}

fn rtf_pos(x f64) f64 {
	return f64(cur_col())
}

fn rtf_csrlin() f64 {
	if !console_ready {
		return 0
	}
	return f64(con.cy)
}

// ---- files ----
fn rtf_open(name u64, mode f64, n f64) {
	k := int(n)
	if k < 1 || k > 16 {
		rt_fail('Bad file number')
		return
	}
	if files[k].open {
		rt_fail('File already open')
		return
	}
	fname := bs_string(name)
	m := int(mode)
	mut f := &files[k]
	f.name = fname
	f.mode = m
	f.pos = 0
	if m == 1 {
		f.data = []u8{}
	} else {
		d := fs_read_file(fname) or {
			if m == 2 {
				[]u8{}
			} else {
				rt_fail('File not found')
				return
			}
		}
		f.data = d
		if m == 2 {
			f.pos = d.len
		}
	}
	f.open = true
}

fn file_close(k int) {
	if k < 1 || k > 16 || !files[k].open {
		return
	}
	mut f := &files[k]
	if f.mode != 0 {
		if !fs_write_file(f.name, f.data) {
			f.open = false
			rt_fail('Disk write error')
			return
		}
	}
	f.open = false
	f.data = []u8{}
	if out_chan == k {
		out_chan = 0
	}
	if in_chan == k {
		in_chan = 0
	}
}

fn rtf_close(n f64) {
	if n < 0 {
		for k in 1 .. 17 {
			file_close(k)
		}
		return
	}
	file_close(int(n))
}

pub fn files_close_all() {
	for k in 1 .. 17 {
		file_close(k)
	}
	out_chan = 0
	in_chan = 0
}

fn rtf_eof(n f64) f64 {
	k := int(n)
	if k < 1 || k > 16 || !files[k].open {
		rt_fail('Bad file number')
		return 0
	}
	return if files[k].pos >= files[k].data.len { -1.0 } else { 0.0 }
}

fn rtf_lof(n f64) f64 {
	k := int(n)
	if k < 1 || k > 16 || !files[k].open {
		rt_fail('Bad file number')
		return 0
	}
	return f64(files[k].data.len)
}

// ---- file system commands ----
fn rtf_files(pat u64) {
	path := if pat == 0 { '.' } else { bs_string(pat) }
	ents := fs_list(path) or {
		rt_fail('Path not found')
		return
	}
	mut col := 0
	for e in ents {
		mut line := e.name
		if e.is_dir() {
			line += '/'
		}
		for line.len < 14 {
			line += ' '
		}
		out_write(line)
		col++
		if col % 5 == 0 {
			out_write('\n')
		}
	}
	if col % 5 != 0 {
		out_write('\n')
	}
	out_write('${fat_free_bytes() / 1024} KiB free\n')
}

fn rtf_kill(name u64) {
	if !fs_delete(bs_string(name)) {
		rt_fail('File not found')
	}
}

fn rtf_name(a u64, b u64) {
	if !fs_rename(bs_string(a), bs_string(b)) {
		rt_fail('Cannot rename')
	}
}

fn rtf_chdir(p u64) {
	if !fs_chdir(bs_string(p)) {
		rt_fail('Path not found')
	}
}

fn rtf_mkdir(p u64) {
	if !fs_mkdir(bs_string(p)) {
		rt_fail('Cannot create directory')
	}
}

// ---- program store commands ----
fn with_ext(name string, ext string) string {
	for i in 0 .. name.len {
		if name[i] == `.` {
			return name
		}
	}
	return name + ext
}

pub fn prog_save(name string) bool {
	mut out := []u8{}
	for l in prog {
		line := '${l.num} ${l.text}\r\n'
		for i in 0 .. line.len {
			out << line[i]
		}
	}
	return fs_write_file(with_ext(name, '.BAS'), out)
}

pub fn prog_load(name string) bool {
	data := fs_read_file(with_ext(name, '.BAS')) or { return false }
	prog_clear()
	text := data.bytestr()
	mut line := ''
	for i in 0 .. text.len + 1 {
		c := if i < text.len { text[i] } else { `\n` }
		if c == `\n` {
			prog_add_text(line)
			line = ''
		} else if c != `\r` {
			line += u8(c).ascii_str()
		}
	}
	return true
}

// store "100 PRINT X" into the program (or delete the line when empty)
pub fn prog_add_text(line string) {
	mut i := 0
	for i < line.len && line[i] == ` ` {
		i++
	}
	mut j := i
	for j < line.len && line[j] >= `0` && line[j] <= `9` {
		j++
	}
	if j == i {
		return
	}
	n := line[i..j].int()
	mut rest := line[j..]
	if rest.len > 0 && rest[0] == ` ` {
		rest = rest[1..]
	}
	if rest.len == 0 {
		prog_delete(n)
	} else {
		prog_set(n, rest)
	}
}

fn rtf_save(name u64) {
	if !prog_save(bs_string(name)) {
		rt_fail('Disk write error')
	}
}

fn rtf_load(name u64) {
	if !prog_load(bs_string(name)) {
		rt_fail('File not found')
	}
}

fn rtf_list(a f64, b f64) {
	lo := if a < 0 { 0 } else { int(a) }
	hi := if b < 0 { if a < 0 { 1 << 30 } else { lo } } else { int(b) }
	for l in prog {
		if l.num >= lo && l.num <= hi {
			out_write('${l.num} ${l.text}\n')
		}
	}
}

fn rtf_new() {
	runtime_clear_vars()
	prog_clear()
	comp_symbols_reset()
}

fn rtf_clear() {
	runtime_clear_vars()
}

fn queue_cmd(cmd string, arg string) {
	pending_cmd = cmd
	pending_arg = arg
	elf_abort(101)
}

fn rtf_run(p u64) {
	queue_cmd('RUN', bs_string(p))
}

fn rtf_system() {
	queue_cmd('SYSTEM', '')
}

fn rtf_gui() {
	queue_cmd('GUI', '')
}

fn rtf_edit(p u64) {
	queue_cmd('EDIT', bs_string(p))
}

fn rtf_stop() {
	do_break()
}

fn rtf_poll() {
	present()
	if peek8(ctl_poll) == 2 {
		poke8(ctl_poll, 0)
		do_break()
		return
	}
	poke8(ctl_poll, 0)
}

fn rtf_mount(n f64) {
	if n < 0 {
		out_write('Drive  Volume       State\n')
		old := disk_drive
		cwd := fs_cwd
		cwdp := fs_cwd_path
		for d in u32(0x80) .. u32(0x90) {
			if !disk_select(d) {
				continue
			}
			mut cur := fs
			if fat_mount() {
				out_write('${hex_str(d)}h    ${fs.label:-12} ${if fs.writable { 'writable' } else { 'read-only' }}${if fs.drive == cur.drive && cur.ok { '  (current)' } else { '' }}\n')
			}
			fs = cur
			fs_cwd = cwd
			fs_cwd_path = cwdp
		}
		disk_select(old)
		return
	}
	if !fat_mount_drive(u32(n)) {
		rt_fail('Disk not found')
		return
	}
	out_write('${fat_describe()}\n')
}
