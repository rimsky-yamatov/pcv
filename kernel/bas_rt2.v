// BASIC runtime, part 3: errors, PRINT USING, PLAY, binary files, GET/PUT,
// WRITE, MID$ =, extra maths.

__global on_error_line int
__global in_handler bool
__global err_code int
__global err_line int
__global errtab_ptr u64

fn err_code_of(msg string) int {
	return match msg {
		'Out of DATA' { 4 }
		'Illegal function call' { 5 }
		'Out of memory' { 7 }
		'Subscript out of range' { 9 }
		'Division by zero' { 11 }
		'Type mismatch' { 13 }
		'String too long', 'String space overflow' { 15 }
		'Bad file number' { 52 }
		'File not found' { 53 }
		'File already open' { 55 }
		'Disk write error', 'Disk not found' { 57 }
		'Input past end' { 62 }
		'Path not found' { 76 }
		else { 255 }
	}
}

fn msg_of_code(code int) string {
	return match code {
		4 { 'Out of DATA' }
		5 { 'Illegal function call' }
		7 { 'Out of memory' }
		9 { 'Subscript out of range' }
		11 { 'Division by zero' }
		13 { 'Type mismatch' }
		15 { 'String too long' }
		52 { 'Bad file number' }
		53 { 'File not found' }
		55 { 'File already open' }
		57 { 'Disk write error' }
		62 { 'Input past end' }
		76 { 'Path not found' }
		else { 'Unprintable error' }
	}
}

// address of a program line (from the table the compiler embedded), or 0
fn errtab_find(line int) u64 {
	if errtab_ptr == 0 {
		return 0
	}
	n := int(peek32(errtab_ptr))
	for i in 0 .. n {
		e := errtab_ptr + 4 + u64(i) * 8
		if int(peek32(e)) == line {
			return u64(peek32(e + 4))
		}
	}
	return 0
}

fn errtab_next(line int) u64 {
	if errtab_ptr == 0 {
		return 0
	}
	n := int(peek32(errtab_ptr))
	for i in 0 .. n {
		e := errtab_ptr + 4 + u64(i) * 8
		if int(peek32(e)) == line && i + 1 < n {
			return u64(peek32(e + 4 + 8))
		}
	}
	return 0
}

fn rt_fail(msg string) {
	rt_fail_with(err_code_of(msg), msg)
}

fn rt_fail_with(code int, msg string) {
	if on_error_line != 0 && !in_handler && errtab_ptr != 0 {
		addr := errtab_find(on_error_line)
		if addr != 0 {
			err_code = code
			err_line = int(peek32(ctl_line))
			in_handler = true
			C.kerr_jump(addr)
			return
		}
	}
	out_flush_console()
	ln := peek32(ctl_line)
	if ln == 0 {
		kprint('\n${msg}\n')
	} else {
		kprint('\n${msg} in ${ln}\n')
	}
	elf_abort(102)
}

fn rtf_errtab(p u64) {
	errtab_ptr = p
	on_error_line = 0
	in_handler = false
}

fn rtf_on_error(line f64) {
	on_error_line = int(line)
	in_handler = false
}

fn rtf_resume(mode f64) {
	if !in_handler {
		rt_fail_with(20, 'RESUME without error')
		return
	}
	in_handler = false
	m := int(mode)
	addr := if m == 0 {
		errtab_find(err_line)
	} else if m < 0 {
		errtab_next(err_line)
	} else {
		errtab_find(m)
	}
	if addr == 0 {
		// no such line: end the program
		elf_abort(0)
		return
	}
	C.kerr_jump(addr)
}

fn rtf_err() f64 {
	return f64(err_code)
}

fn rtf_erl() f64 {
	return f64(err_line)
}

fn rtf_raise(n f64) {
	code := int(n)
	rt_fail_with(code, msg_of_code(code))
}

// ---- extra maths ----
fn rtf_atan2(y f64, x f64) f64 {
	return C.kx87_atan2(y, x)
}

fn rtf_log10(x f64) f64 {
	if x <= 0 {
		rt_fail('Illegal function call')
		return 0
	}
	return C.kx87_log(x) / 2.302585092994046
}

fn rtf_min(a f64, b f64) f64 {
	return if a < b { a } else { b }
}

fn rtf_max(a f64, b f64) f64 {
	return if a > b { a } else { b }
}

fn rtf_floor(x f64) f64 {
	return C.kx87_floor(x)
}

fn rtf_ceil(x f64) f64 {
	return C.kx87_ceil(x)
}

// ---- PRINT USING ----
fn is_numfield(c u8) bool {
	return c == `#` || c == `,` || c == `.`
}

fn pad_left(s string, w int, fill u8) string {
	if s.len >= w {
		return s
	}
	mut o := []u8{}
	for _ in 0 .. w - s.len {
		o << fill
	}
	for i in 0 .. s.len {
		o << s[i]
	}
	return o.bytestr()
}

fn using_num(fmt string, x f64) string {
	mut p0 := -1
	for i in 0 .. fmt.len {
		if fmt[i] == `#` {
			p0 = i
			break
		}
	}
	if p0 < 0 {
		return fmt
	}
	mut start := p0
	for start > 0 && (fmt[start - 1] == `+` || fmt[start - 1] == `$` || fmt[start - 1] == `*`) {
		start--
	}
	mut end := p0
	for end < fmt.len && is_numfield(fmt[end]) {
		end++
	}
	mut trail := u8(0)
	if end < fmt.len && (fmt[end] == `+` || fmt[end] == `-`) {
		trail = fmt[end]
		end++
	}
	field := fmt[start..end]
	mut lead_plus := false
	mut dollar := false
	mut star := false
	mut before := 0
	mut dec := 0
	mut thousands := false
	mut seen_dot := false
	for i in 0 .. field.len {
		ch := field[i]
		if ch == `+` && i == 0 {
			lead_plus = true
		} else if ch == `$` {
			dollar = true
		} else if ch == `*` {
			star = true
		} else if ch == `.` {
			seen_dot = true
		} else if ch == `,` {
			thousands = true
		} else if ch == `#` {
			if seen_dot {
				dec++
			} else {
				before++
			}
		}
	}
	neg := x < 0
	v := if neg { -x } else { x }
	scaled := u64(v * pow10(dec) + 0.5)
	div := u64(pow10(dec))
	ip := if div > 0 { scaled / div } else { scaled }
	fp := if div > 1 { scaled % div } else { 0 }
	mut ds := if ip == 0 && before == 0 { '' } else { fmt_u64(ip) }
	if thousands && ds.len > 3 {
		mut t := ''
		for i in 0 .. ds.len {
			if i > 0 && (ds.len - i) % 3 == 0 {
				t += ','
			}
			t += u8(ds[i]).ascii_str()
		}
		ds = t
	}
	mut body := ds
	if dec > 0 {
		mut frs := fmt_u64(fp)
		for frs.len < dec {
			frs = "0" + frs
		}
		body += "." + frs
	}
	if dollar {
		body = '$' + body
	}
	if trail == 0 {
		if neg {
			body = '-' + body
		} else if lead_plus {
			body = '+' + body
		}
	} else if trail == `+` {
		body += if neg { '-' } else { '+' }
	} else {
		body += if neg { '-' } else { ' ' }
	}
	w := field.len
	if body.len > w {
		return fmt[..start] + '%' + body + fmt[end..]
	}
	return fmt[..start] + pad_left(body, w, if star { u8(`*`) } else { u8(` `) }) + fmt[end..]
}

fn using_str(fmt string, s string) string {
	for i in 0 .. fmt.len {
		c := fmt[i]
		if c == `!` {
			return fmt[..i] + (if s.len > 0 { s[..1] } else { ' ' }) + fmt[i + 1..]
		}
		if c == `&` {
			return fmt[..i] + s + fmt[i + 1..]
		}
		if c == `\\` {
			mut j := i + 1
			for j < fmt.len && fmt[j] != `\\` {
				j++
			}
			if j < fmt.len {
				w := j - i + 1
				mut body := if s.len > w { s[..w] } else { s }
				for body.len < w {
					body += ' '
				}
				return fmt[..i] + body + fmt[j + 1..]
			}
		}
	}
	return fmt
}

__global using_fmt string
__global using_pos int

// kind (0 none, 1 numeric, 2 string) and end of a format field starting at i
fn field_at(f string, i int) (int, int) {
	c := f[i]
	if c == `!` || c == `&` {
		return 2, i + 1
	}
	if c == `\\` {
		mut j := i + 1
		for j < f.len && f[j] != `\\` {
			j++
		}
		if j < f.len {
			return 2, j + 1
		}
		return 0, i
	}
	mut j := i
	for j < f.len && (f[j] == `+` || f[j] == `$` || f[j] == `*`) {
		j++
	}
	if j < f.len && (f[j] == `#` || (f[j] == `.` && j + 1 < f.len && f[j + 1] == `#`)) {
		for j < f.len && is_numfield(f[j]) {
			j++
		}
		if j < f.len && (f[j] == `+` || f[j] == `-`) {
			j++
		}
		return 1, j
	}
	return 0, i
}

// next field at or after pos: (start, end, kind), start = -1 when none
fn field_scan(f string, pos int) (int, int, int) {
	mut i := pos
	for i < f.len {
		kind, end := field_at(f, i)
		if kind > 0 {
			return i, end, kind
		}
		i++
	}
	return -1, 0, 0
}

fn rtf_using_begin(fmt u64) {
	using_fmt = bs_string(fmt).clone()
	using_pos = 0
}

fn using_take(is_num bool, x f64, s string) string {
	mut out := ''
	mut st, mut en, mut kind := field_scan(using_fmt, using_pos)
	if st < 0 {
		out += using_fmt[using_pos..]
		using_pos = 0
		st, en, kind = field_scan(using_fmt, 0)
		if st < 0 {
			return out
		}
	}
	out += using_fmt[using_pos..st]
	if (kind == 1) != is_num {
		rt_fail('Type mismatch')
		return out
	}
	field := using_fmt[st..en]
	out += if is_num { using_num(field, x) } else { using_str(field, s) }
	using_pos = en
	return out
}

fn rtf_using_n(fmt u64, x f64) u64 {
	return temp_str(using_take(true, x, ''))
}

fn rtf_using_s(fmt u64, s u64) u64 {
	return temp_str(using_take(false, 0, bs_string(s)))
}

fn rtf_using_end() u64 {
	st, _, _ := field_scan(using_fmt, using_pos)
	tail := if st < 0 { using_fmt[using_pos..] } else { using_fmt[using_pos..st] }
	using_pos = 0
	return temp_str(tail)
}

fn rtf_divzero() {
	rt_fail('Division by zero')
}

// ---- PLAY (music macro language on the PC speaker) ----
fn note_freq(n int) int {
	// n = semitones above C0; A4 = 57 = 440 Hz
	return int(440.0 * C.kx87_pow(2.0, f64(n - 57) / 12.0))
}

fn rtf_play(p u64) {
	s := str_upper(bs_string(p))
	mut i := 0
	mut octave := 4
	mut deflen := 4
	mut tempo := 120
	for i < s.len {
		c := s[i]
		i++
		mut num := 0
		mut has_num := false
		match c {
			`O`, `L`, `T`, `N` {
				for i < s.len && s[i] >= `0` && s[i] <= `9` {
					num = num * 10 + int(s[i] - `0`)
					has_num = true
					i++
				}
				if c == `O` && has_num {
					octave = if num > 7 { 7 } else { num }
				} else if c == `L` && has_num && num > 0 {
					deflen = num
				} else if c == `T` && has_num && num > 0 {
					tempo = num
				} else if c == `N` && has_num {
					dur := 240000 / tempo / deflen
					if num == 0 {
						sleep_ms(u32(dur))
					} else {
						speaker_on(note_freq(num - 1))
						sleep_ms(u32(dur * 7 / 8))
						speaker_off()
						sleep_ms(u32(dur / 8))
					}
				}
			}
			`<` {
				if octave > 0 {
					octave--
				}
			}
			`>` {
				if octave < 7 {
					octave++
				}
			}
			`A`, `B`, `C`, `D`, `E`, `F`, `G`, `R` {
				mut semi := match c {
					`C` { 0 }
					`D` { 2 }
					`E` { 4 }
					`F` { 5 }
					`G` { 7 }
					`A` { 9 }
					`B` { 11 }
					else { -1 }
				}
				for i < s.len && (s[i] == `#` || s[i] == `+` || s[i] == `-`) {
					if semi >= 0 {
						semi += if s[i] == `-` { -1 } else { 1 }
					}
					i++
				}
				mut ln := deflen
				mut has_len := false
				mut l := 0
				for i < s.len && s[i] >= `0` && s[i] <= `9` {
					l = l * 10 + int(s[i] - `0`)
					has_len = true
					i++
				}
				if has_len && l > 0 {
					ln = l
				}
				mut dur := 240000 / tempo / ln
				if i < s.len && s[i] == `.` {
					dur = dur * 3 / 2
					i++
				}
				if semi < 0 {
					sleep_ms(u32(dur))
				} else {
					speaker_on(note_freq(octave * 12 + semi))
					sleep_ms(u32(dur * 7 / 8))
					speaker_off()
					sleep_ms(u32(dur / 8))
				}
			}
			else {}
		}
	}
	speaker_off()
}

// ---- binary files ----
fn seg_base(addr f64) u64 {
	return u64(i64(addr)) + u64(peek32(ctl_defseg)) * 16
}

fn do_bload(name u64, base u64) {
	data := fs_read_file(bs_string(name)) or {
		rt_fail('File not found')
		return
	}
	if data.len > 0 {
		unsafe { C.memcpy(voidptr(base), data.data, u64(data.len)) }
	}
}

fn do_bsave(name u64, base u64, n int) {
	if n < 0 {
		rt_fail('Illegal function call')
		return
	}
	mut buf := []u8{len: n}
	if n > 0 {
		unsafe { C.memcpy(buf.data, voidptr(base), u64(n)) }
	}
	if !fs_write_file(bs_string(name), buf) {
		rt_fail('Disk write error')
	}
}

fn rtf_bload(name u64, addr f64) {
	do_bload(name, seg_base(addr))
}

fn rtf_bloadp(name u64, addr f64) {
	do_bload(name, u64(i64(addr)))
}

fn rtf_bsave(name u64, addr f64, n f64) {
	do_bsave(name, seg_base(addr), int(n))
}

fn rtf_bsavep(name u64, addr f64, n f64) {
	do_bsave(name, u64(i64(addr)), int(n))
}

// ---- GET / PUT ----
fn rtf_get(x1 f64, y1 f64, x2 f64, y2 f64, id u64) {
	k := int(id)
	arr_ensure(k)
	ax := if x1 < x2 { int(x1) } else { int(x2) }
	ay := if y1 < y2 { int(y1) } else { int(y2) }
	w := (if x1 < x2 { int(x2) - int(x1) } else { int(x1) - int(x2) }) + 1
	h := (if y1 < y2 { int(y2) - int(y1) } else { int(y1) - int(y2) }) + 1
	if arrs[k].is_str || arrs[k].nd.len < w * h + 2 {
		rt_fail('Subscript out of range')
		return
	}
	arrs[k].nd[0] = f64(w)
	arrs[k].nd[1] = f64(h)
	for yy in 0 .. h {
		for xx in 0 .. w {
			arrs[k].nd[2 + yy * w + xx] = f64(get_pixel(ax + xx, ay + yy))
		}
	}
}

fn rtf_put(x f64, y f64, id u64, mode f64) {
	k := int(id)
	arr_ensure(k)
	if arrs[k].is_str || arrs[k].nd.len < 2 {
		rt_fail('Subscript out of range')
		return
	}
	w := int(arrs[k].nd[0])
	h := int(arrs[k].nd[1])
	if w <= 0 || h <= 0 || arrs[k].nd.len < w * h + 2 {
		rt_fail('Illegal function call')
		return
	}
	m := int(mode)
	for yy in 0 .. h {
		for xx in 0 .. w {
			src := u32(arrs[k].nd[2 + yy * w + xx])
			px := int(x) + xx
			py := int(y) + yy
			dst := get_pixel(px, py)
			c := match m {
				1 { ~src & 0xFFFFFF }
				2 { src ^ dst }
				3 { src | dst }
				4 { src & dst }
				else { src }
			}
			put_pixel(px, py, c)
		}
	}
	mark_dirty(int(x), int(y), int(x) + w, int(y) + h)
}

// ---- WRITE ----
fn rtf_write_n(x f64) {
	out_write(fmt_num(x))
}

fn rtf_write_s(p u64) {
	out_write('"' + bs_string(p) + '"')
}

fn rtf_write_sep() {
	out_write(',')
}

// ---- MID$ = ----
fn rtf_midset(cur u64, start f64, n f64, repl u64) u64 {
	mut b := bs_string(cur).bytes()
	r := bs_string(repl)
	s := int(start) - 1
	mut k := int(n)
	if s < 0 || s >= b.len {
		return cur
	}
	if k > r.len {
		k = r.len
	}
	if s + k > b.len {
		k = b.len - s
	}
	for i in 0 .. k {
		b[s + i] = r[i]
	}
	return temp_from_bytes(b.data, b.len)
}

fn rtf_erase(id u64) {
	arr_free(int(id))
}

fn rtf_rmdir(name u64) {
	if !fs_delete(bs_string(name)) {
		rt_fail('Path not found')
	}
}
