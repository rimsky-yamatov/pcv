// BASIC runtime: screen, graphics and sound statements.

__global gfx_fg int = 7

fn color_of(c f64) u32 {
	if c < 0 {
		return palette[gfx_fg & 15]
	}
	if c <= 15 {
		return palette[int(c)]
	}
	return u32(i64(c)) & 0xFFFFFF
}

fn rtf_cls() {
	if console_ready {
		con.clear()
		console_flush()
	}
}

fn rtf_locate(x f64, y f64, z f64) {
	if !console_ready {
		return
	}
	nx := if x >= 0 { int(x) } else { con.cx }
	ny := if y >= 0 { int(y) } else { con.cy }
	con.hide_cursor()
	con.locate(nx, ny)
	if z >= 0 {
		con.cur_vis = z != 0
	}
}

fn rtf_color(f f64, b f64) {
	if !console_ready {
		return
	}
	if f >= 0 {
		gfx_fg = int(f) & 15
		con.fg = u8(gfx_fg)
	}
	if b >= 0 {
		con.bg = u8(int(b) & 15)
	}
}

fn rtf_screen(a f64, b f64, c f64, d f64) {}

fn rtf_width(w f64, h f64) {}

fn set_last(x int, y int) {
	poke32(ctl_lastx, u32(x))
	poke32(ctl_lasty, u32(y))
}

fn rtf_pset(x f64, y f64, c f64) {
	put_pixel(int(x), int(y), color_of(c))
	set_last(int(x), int(y))
	mark_dirty(int(x), int(y), int(x) + 1, int(y) + 1)
}

fn rtf_preset(x f64, y f64, c f64) {
	put_pixel(int(x), int(y), if c < 0 { u32(0) } else { color_of(c) })
	set_last(int(x), int(y))
	mark_dirty(int(x), int(y), int(x) + 1, int(y) + 1)
}

fn rtf_line(x1 f64, y1 f64, x2 f64, y2 f64, c f64, mode f64) {
	mut ax := int(x1)
	mut ay := int(y1)
	if x1 <= -99999 {
		ax = int(peek32(ctl_lastx))
		ay = int(peek32(ctl_lasty))
	}
	bx := int(x2)
	by := int(y2)
	col := color_of(c)
	m := int(mode)
	if m == 0 {
		line(ax, ay, bx, by, col)
	} else {
		lx := if ax < bx { ax } else { bx }
		ly := if ay < by { ay } else { by }
		w := (if ax < bx { bx - ax } else { ax - bx }) + 1
		h := (if ay < by { by - ay } else { ay - by }) + 1
		if m == 1 {
			rect(lx, ly, w, h, col)
		} else {
			fill_rect(lx, ly, w, h, col)
		}
	}
	set_last(bx, by)
}

fn rtf_circle(x f64, y f64, r f64, c f64, a0 f64, a1 f64, asp f64) {
	col := color_of(c)
	cx := int(x)
	cy := int(y)
	mut rx := r
	mut ry := r
	if asp > 0 && asp < 1 {
		ry = r * asp
	} else if asp > 1 {
		rx = r / asp
	}
	set_last(cx, cy)
	if a0 < 0 && a1 < 0 && rx == ry {
		circle(cx, cy, int(r), col)
		return
	}
	two_pi := 6.283185307179586
	start := if a0 < 0 { 0.0 } else { a0 }
	mut end := if a1 < 0 { two_pi } else { a1 }
	if end < start {
		end += two_pi
	}
	big := if rx > ry { rx } else { ry }
	mut steps := int((end - start) * big)
	if steps < 16 {
		steps = 16
	}
	for i in 0 .. steps + 1 {
		a := start + (end - start) * f64(i) / f64(steps)
		px := cx + int(C.kx87_cos(a) * rx + 0.5)
		py := cy - int(C.kx87_sin(a) * ry + 0.5)
		put_pixel(px, py, col)
	}
	mark_dirty(cx - int(rx) - 1, cy - int(ry) - 1, cx + int(rx) + 2, cy + int(ry) + 2)
}

fn rtf_paint(x f64, y f64, c f64, border f64) {
	fillc := color_of(c)
	sx := int(x)
	sy := int(y)
	if sx < 0 || sy < 0 || sx >= scr_w || sy >= scr_h {
		return
	}
	target := get_pixel(sx, sy)
	has_border := border >= 0
	bcol := color_of(border)
	if !has_border && target == fillc {
		return
	}
	mut stack := []int{}
	stack << sx
	stack << sy
	for stack.len > 0 {
		py := stack.pop()
		px := stack.pop()
		if px < 0 || py < 0 || px >= scr_w || py >= scr_h {
			continue
		}
		cur := get_pixel(px, py)
		if has_border {
			if cur == bcol || cur == fillc {
				continue
			}
		} else if cur != target {
			continue
		}
		put_pixel(px, py, fillc)
		stack << px + 1
		stack << py
		stack << px - 1
		stack << py
		stack << px
		stack << py + 1
		stack << px
		stack << py - 1
		if stack.len > 4000000 {
			break
		}
	}
	mark_dirty(0, 0, scr_w, scr_h)
}

fn rtf_point(x f64, y f64) f64 {
	px := get_pixel(int(x), int(y))
	for i in 0 .. 16 {
		if palette[i] == px {
			return f64(i)
		}
	}
	return 0
}

// ---- sound (PC speaker on PIT channel 2) ----
fn speaker_on(freq int) {
	if freq < 20 {
		return
	}
	div := 1193182 / freq
	outb(0x43, 0xB6)
	outb(0x42, u8(div & 0xFF))
	outb(0x42, u8((div >> 8) & 0xFF))
	outb(0x61, inb(0x61) | 3)
}

fn speaker_off() {
	outb(0x61, inb(0x61) & 0xFC)
}

fn rtf_beep() {
	speaker_on(880)
	sleep_ms(180)
	speaker_off()
}

fn rtf_sound(freq f64, dur f64) {
	speaker_on(int(freq))
	sleep_ms(u32(dur * 55.0))
	speaker_off()
}

fn rtf_delay(ms f64) {
	present() // show what has been drawn before waiting
	if ms > 0 {
		sleep_ms(u32(ms))
	}
}
