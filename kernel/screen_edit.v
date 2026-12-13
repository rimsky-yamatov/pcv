// Full-screen line editor for the BASIC prompt (N88-BASIC style): the cursor
// moves anywhere on the screen and Enter submits the logical line under it,
// so lines shown by LIST can be edited in place.

const max_edit_line = 255

__global edit_insert = false // N88-style: overwrite, INS toggles insert

fn (t &TextBuf) line_bounds(row int) (int, int) {
	mut s := row
	for s > 0 && t.wrapped[s] {
		s--
	}
	mut e := row
	for e + 1 < t.rows && t.wrapped[e + 1] {
		e++
	}
	return s, e
}

fn (t &TextBuf) line_chars(s int, e int) []u8 {
	mut out := []u8{}
	for i in s * t.cols .. (e + 1) * t.cols {
		out << u8(unsafe { t.cells[i] } & 0xFF)
	}
	for out.len > 0 && out[out.len - 1] == ` ` {
		out.delete_last()
	}
	return out
}

// Redraw a logical line that starts at row s and owns old_rows rows, growing it
// if needed, and leave the cursor at character offset off.
fn (mut t TextBuf) put_line(s0 int, old_rows int, chars []u8, off int) {
	mut s := s0
	mut have := old_rows
	mut need := chars.len / t.cols + 1
	if off / t.cols + 1 > need {
		need = off / t.cols + 1
	}
	if need < old_rows {
		need = old_rows
	}
	for have < need {
		at := s + have
		if at >= t.rows {
			t.scroll_up()
			s--
		} else {
			if t.line_chars(at, at).len > 0 {
				// make room: push the following rows down
				for r := t.rows - 1; r > at; r-- {
					unsafe { C.memmove(voidptr(&t.cells[r * t.cols]), voidptr(&t.cells[(r - 1) * t.cols]),
						u64(t.cols * 2)) }
					t.wrapped[r] = t.wrapped[r - 1]
				}
				t.draw_all()
			}
		}
		have++
	}
	a := t.attr()
	for i in 0 .. need * t.cols {
		c := if i < chars.len { chars[i] } else { u8(` `) }
		x := i % t.cols
		y := s + i / t.cols
		unsafe {
			t.cells[y * t.cols + x] = a | u16(c)
		}
		t.draw_cell(x, y)
	}
	for k in 0 .. need {
		t.wrapped[s + k] = k > 0
	}
	t.cy = s + off / t.cols
	t.cx = off % t.cols
}

pub fn screen_edit() string {
	for {
		k := kbd_wait()
		mut t := con
		t.hide_cursor()
		if t.cx >= t.cols {
			t.cx = t.cols - 1
		}
		s, e := t.line_bounds(t.cy)
		rows := e - s + 1
		mut off := (t.cy - s) * t.cols + t.cx
		mut chars := t.line_chars(s, e)
		match k {
			13, 10 {
				line := chars.bytestr()
				t.cy = e
				t.cx = 0
				t.putc(`\n`)
				if serial_mirror {
					serial_puts(line + '\n')
				}
				console_flush()
				return line
			}
			3 {
				do_break()
				return ''
			}
			12 { // Ctrl+L
				t.clear()
			}
			key_up {
				if t.cy > 0 {
					t.cy--
				}
			}
			key_down {
				if t.cy + 1 < t.rows {
					t.cy++
				}
			}
			key_left {
				if t.cx > 0 {
					t.cx--
				} else if t.cy > 0 {
					t.cy--
					t.cx = t.cols - 1
				}
			}
			key_right {
				if t.cx + 1 < t.cols {
					t.cx++
				} else if t.cy + 1 < t.rows {
					t.cy++
					t.cx = 0
				}
			}
			key_home {
				t.cy = s
				t.cx = 0
			}
			key_end {
				t.cy = s + chars.len / t.cols
				t.cx = chars.len % t.cols
				if t.cy >= t.rows {
					t.cy = t.rows - 1
					t.cx = t.cols - 1
				}
			}
			key_ins {
				edit_insert = !edit_insert
			}
			key_del {
				if off < chars.len {
					chars.delete(off)
					t.put_line(s, rows, chars, off)
				}
			}
			8 {
				if off > 0 {
					off--
					if off < chars.len {
						chars.delete(off)
					}
					t.put_line(s, rows, chars, off)
				}
			}
			27 {
				t.put_line(s, rows, []u8{}, 0)
			}
			else {
				if (k >= 32 && k < 256) || k == 9 {
					count := if k == 9 { 8 - off % 8 } else { 1 }
					c := if k == 9 { u8(` `) } else { u8(k) }
					for _ in 0 .. count {
						if off >= max_edit_line || chars.len >= max_edit_line {
							break
						}
						for chars.len < off {
							chars << ` `
						}
						if off == chars.len {
							chars << c
						} else if edit_insert {
							chars.insert(off, c)
						} else {
							chars[off] = c
						}
						off++
					}
					t.put_line(s, rows, chars, off)
				}
			}
		}
		console_flush()
	}
	return ''
}
