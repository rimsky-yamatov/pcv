// Text console: a grid of character cells that can be drawn full-screen
// (the boot console) or into a GUI window.

pub struct TextBuf {
pub mut:
	cols      int
	rows      int
	cx        int
	cy        int
	fg        u8 = 7
	bg        u8
	cells     &u16 = unsafe { nil } // low byte: char, high byte: bg<<4 | fg
	screen    bool // true when drawn at 0,0 of the real screen
	px        int  // pixel origin used by draw helpers
	py        int
	cur_shown bool
	cur_vis   bool = true
	wrapped   []bool // row continues the line above (auto wrap)
}

pub fn new_textbuf(cols int, rows int) &TextBuf {
	mut t := &TextBuf{
		cols: cols
		rows: rows
		wrapped: []bool{len: rows}
	}
	n := cols * rows
	t.cells = unsafe { &u16(heap_alloc(u64(n * 2))) }
	t.clear()
	return t
}

@[inline]
fn (t &TextBuf) attr() u16 {
	return u16(t.bg) << 12 | u16(t.fg) << 8
}

pub fn (mut t TextBuf) clear() {
	a := t.attr()
	for i in 0 .. t.cols * t.rows {
		unsafe {
			t.cells[i] = a | 0x20
		}
	}
	for y in 0 .. t.rows {
		t.wrapped[y] = false
	}
	t.cx = 0
	t.cy = 0
	t.cur_shown = false
	if t.screen {
		t.draw_all()
	}
}

pub fn (t &TextBuf) draw_cell(x int, y int) {
	v := unsafe { t.cells[y * t.cols + x] }
	fg := palette[(v >> 8) & 0xF]
	bg := palette[(v >> 12) & 0xF]
	draw_char(t.px + x * 8, t.py + y * 16, u8(v & 0xFF), fg, bg, true)
}

pub fn (t &TextBuf) draw_all() {
	for y in 0 .. t.rows {
		for x in 0 .. t.cols {
			t.draw_cell(x, y)
		}
	}
}

pub fn (mut t TextBuf) hide_cursor() {
	if t.cur_shown {
		t.cur_shown = false
		if t.cx < t.cols && t.cy < t.rows {
			t.draw_cell(t.cx, t.cy)
		}
	}
}

pub fn (mut t TextBuf) show_cursor() {
	if t.cur_vis && !t.cur_shown && t.cx < t.cols && t.cy < t.rows {
		v := unsafe { t.cells[t.cy * t.cols + t.cx] }
		fg := palette[(v >> 8) & 0xF]
		draw_char(t.px + t.cx * 8, t.py + t.cy * 16, u8(v & 0xFF), palette[(v >> 12) & 0xF], fg,
			true)
		t.cur_shown = true
	}
}

pub fn (mut t TextBuf) scroll_up() {
	cols := t.cols
	unsafe {
		C.memmove(voidptr(t.cells), voidptr(&t.cells[cols]), u64((t.rows - 1) * cols * 2))
		a := t.attr() | 0x20
		for x in 0 .. cols {
			t.cells[(t.rows - 1) * cols + x] = a
		}
	}
	for y in 0 .. t.rows - 1 {
		t.wrapped[y] = t.wrapped[y + 1]
	}
	t.wrapped[t.rows - 1] = false
	if t.screen {
		t.draw_all()
	}
}

pub fn (mut t TextBuf) putc(c u8) {
	t.hide_cursor()
	match c {
		`\n` {
			t.cx = 0
			t.cy++
			if t.cy < t.rows {
				t.wrapped[t.cy] = false
			}
		}
		`\r` {
			t.cx = 0
		}
		8 {
			if t.cx > 0 {
				t.cx--
			}
		}
		`\t` {
			t.cx = (t.cx / 8 + 1) * 8
			if t.cx >= t.cols {
				t.cx = 0
				t.cy++
			}
		}
		7 {} // bell
		else {
			mut wrap := false
			if t.cx >= t.cols {
				wrap = true
				t.cx = 0
				t.cy++
			}
			if t.cy >= t.rows {
				t.scroll_up()
				t.cy = t.rows - 1
			}
			if t.cx == 0 {
				t.wrapped[t.cy] = wrap
			}
			unsafe {
				t.cells[t.cy * t.cols + t.cx] = t.attr() | u16(c)
			}
			if t.screen || t.px >= 0 {
				t.draw_cell(t.cx, t.cy)
			}
			t.cx++
		}
	}
	if t.cy >= t.rows {
		t.scroll_up()
		t.cy = t.rows - 1
	}
}

pub fn (mut t TextBuf) write_bytes(p &u8, n int) {
	for i in 0 .. n {
		t.putc(unsafe { p[i] })
	}
}

pub fn (mut t TextBuf) write(s string) {
	t.write_bytes(s.str, s.len)
}

pub fn (mut t TextBuf) locate(x int, y int) {
	t.hide_cursor()
	t.cx = if x < 0 { 0 } else if x >= t.cols { t.cols - 1 } else { x }
	t.cy = if y < 0 { 0 } else if y >= t.rows { t.rows - 1 } else { y }
}

pub fn (mut t TextBuf) set_color(fg u8, bg u8) {
	t.fg = fg & 0xF
	t.bg = bg & 0xF
}

// Erase from the cursor to the end of the current line.
pub fn (mut t TextBuf) clear_eol() {
	t.hide_cursor()
	a := t.attr() | 0x20
	for x in t.cx .. t.cols {
		unsafe {
			t.cells[t.cy * t.cols + x] = a
		}
		t.draw_cell(x, t.cy)
	}
}

// Blank the cursor row and everything below it.
pub fn (mut t TextBuf) clear_below() {
	t.hide_cursor()
	a := t.attr() | 0x20
	for y in t.cy .. t.rows {
		for x in 0 .. t.cols {
			unsafe {
				t.cells[y * t.cols + x] = a
			}
			t.draw_cell(x, y)
		}
		t.wrapped[y] = false
	}
}

// ---- the boot / full-screen console ----

__global con &TextBuf

pub fn console_init() {
	con = new_textbuf(scr_w / 8, scr_h / 16)
	con.screen = true
	con.draw_all()
	console_ready = true
}

pub fn console_flush() {
	if !console_ready {
		return
	}
	con.show_cursor()
	present()
}

pub fn console_write_bytes(p &u8, n int) {
	if !console_ready {
		return
	}
	con.write_bytes(p, n)
	console_flush()
}

__global serial_mirror = false

pub fn kprint(s string) {
	if serial_mirror {
		serial_puts(s)
	}
	if console_ready {
		con.write(s)
		console_flush()
	}
}
