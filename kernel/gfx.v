// Framebuffer graphics. All drawing goes to a 32-bit back buffer in RAM;
// present() converts the dirty area to the real VBE pixel format.

pub const scr_w = 640
pub const scr_h = 480

__global bb &u32 // back buffer, scr_w * scr_h pixels (0x00RRGGBB)
__global gfx_ok = false
__global fb_base u32
__global fb_pitch u32
__global fb_bpp u32
__global fb_rp u32
__global fb_rs u32
__global fb_gp u32
__global fb_gs u32
__global fb_bp u32
__global fb_bs u32
__global dirty_x0 int
__global dirty_y0 int
__global dirty_x1 int
__global dirty_y1 int

// PC-98 style colour order for text/graphics colour codes 0..7, then dim.
pub const palette = [u32(0x000000), 0x0000FF, 0xFF0000, 0xFF00FF, 0x00FF00, 0x00FFFF, 0xFFFF00,
	0xFFFFFF, 0x808080, 0x000080, 0x800000, 0x800080, 0x008000, 0x008080, 0x808000, 0xC0C0C0]

pub fn gfx_init() bool {
	if bi.vbe_ok == 0 || bi.fb_width != scr_w || bi.fb_height != scr_h {
		return false
	}
	fb_base = bi.fb_addr
	fb_pitch = bi.fb_pitch
	fb_bpp = bi.fb_bpp
	fb_rp = bi.red & 0xFF
	fb_rs = (bi.red >> 8) & 0xFF
	fb_gp = bi.green & 0xFF
	fb_gs = (bi.green >> 8) & 0xFF
	fb_bp = bi.blue & 0xFF
	fb_bs = (bi.blue >> 8) & 0xFF
	bb = unsafe { &u32(heap_alloc(u64(scr_w * scr_h * 4))) }
	if bb == unsafe { nil } {
		return false
	}
	gfx_ok = true
	fill_rect(0, 0, scr_w, scr_h, 0)
	present_all()
	return true
}

@[inline]
pub fn put_pixel(x int, y int, c u32) {
	if x < 0 || y < 0 || x >= scr_w || y >= scr_h {
		return
	}
	unsafe {
		bb[y * scr_w + x] = c
	}
}

@[inline]
pub fn get_pixel(x int, y int) u32 {
	if x < 0 || y < 0 || x >= scr_w || y >= scr_h {
		return 0
	}
	return unsafe { bb[y * scr_w + x] }
}

fn mark_dirty(x0 int, y0 int, x1 int, y1 int) {
	if dirty_x1 <= dirty_x0 || dirty_y1 <= dirty_y0 {
		dirty_x0 = x0
		dirty_y0 = y0
		dirty_x1 = x1
		dirty_y1 = y1
		return
	}
	if x0 < dirty_x0 {
		dirty_x0 = x0
	}
	if y0 < dirty_y0 {
		dirty_y0 = y0
	}
	if x1 > dirty_x1 {
		dirty_x1 = x1
	}
	if y1 > dirty_y1 {
		dirty_y1 = y1
	}
}

pub fn fill_rect(x int, y int, w int, h int, c u32) {
	mut x0 := x
	mut y0 := y
	mut x1 := x + w
	mut y1 := y + h
	if x0 < 0 {
		x0 = 0
	}
	if y0 < 0 {
		y0 = 0
	}
	if x1 > scr_w {
		x1 = scr_w
	}
	if y1 > scr_h {
		y1 = scr_h
	}
	if x1 <= x0 || y1 <= y0 {
		return
	}
	for yy in y0 .. y1 {
		unsafe {
			mut p := &bb[yy * scr_w + x0]
			for _ in x0 .. x1 {
				*p = c
				p = p + 1
			}
		}
	}
	mark_dirty(x0, y0, x1, y1)
}

pub fn hline(x int, y int, w int, c u32) {
	fill_rect(x, y, w, 1, c)
}

pub fn vline(x int, y int, h int, c u32) {
	fill_rect(x, y, 1, h, c)
}

pub fn rect(x int, y int, w int, h int, c u32) {
	hline(x, y, w, c)
	hline(x, y + h - 1, w, c)
	vline(x, y, h, c)
	vline(x + w - 1, y, h, c)
}

pub fn line(x0 int, y0 int, x1 int, y1 int, c u32) {
	mut x := x0
	mut y := y0
	dx := if x1 > x0 { x1 - x0 } else { x0 - x1 }
	dy := if y1 > y0 { y0 - y1 } else { y1 - y0 } // negative abs
	sx := if x0 < x1 { 1 } else { -1 }
	sy := if y0 < y1 { 1 } else { -1 }
	mut err := dx + dy
	for {
		put_pixel(x, y, c)
		if x == x1 && y == y1 {
			break
		}
		e2 := 2 * err
		if e2 >= dy {
			err += dy
			x += sx
		}
		if e2 <= dx {
			err += dx
			y += sy
		}
	}
	lx0 := if x0 < x1 { x0 } else { x1 }
	ly0 := if y0 < y1 { y0 } else { y1 }
	lx1 := if x0 < x1 { x1 } else { x0 }
	ly1 := if y0 < y1 { y1 } else { y0 }
	mark_dirty(lx0, ly0, lx1 + 1, ly1 + 1)
}

pub fn circle(cx int, cy int, r int, c u32) {
	mut x := r
	mut y := 0
	mut err := 1 - r
	for x >= y {
		put_pixel(cx + x, cy + y, c)
		put_pixel(cx + y, cy + x, c)
		put_pixel(cx - y, cy + x, c)
		put_pixel(cx - x, cy + y, c)
		put_pixel(cx - x, cy - y, c)
		put_pixel(cx - y, cy - x, c)
		put_pixel(cx + y, cy - x, c)
		put_pixel(cx + x, cy - y, c)
		y++
		if err < 0 {
			err += 2 * y + 1
		} else {
			x--
			err += 2 * (y - x) + 1
		}
	}
	mark_dirty(cx - r, cy - r, cx + r + 1, cy + r + 1)
}

// Copy a w*h block of 0x00RRGGBB pixels to the back buffer.
pub fn blit(x int, y int, w int, h int, src &u32) {
	for yy in 0 .. h {
		for xx in 0 .. w {
			put_pixel(x + xx, y + yy, unsafe { src[yy * w + xx] })
		}
	}
	mark_dirty(x, y, x + w, y + h)
}

// 8x16 glyph from the BIOS ROM font (copied by stage2).
pub fn draw_char(x int, y int, ch u8, fg u32, bg u32, opaque bool) {
	glyph := bi.font + u32(ch) * 16
	for row in 0 .. 16 {
		bits := peek8(glyph + u32(row))
		for col in 0 .. 8 {
			if (bits & (0x80 >> u8(col))) != 0 {
				put_pixel(x + col, y + row, fg)
			} else if opaque {
				put_pixel(x + col, y + row, bg)
			}
		}
	}
	mark_dirty(x, y, x + 8, y + 16)
}

pub fn draw_text(x int, y int, s string, fg u32, bg u32, opaque bool) {
	mut cx := x
	for i in 0 .. s.len {
		draw_char(cx, y, unsafe { s.str[i] }, fg, bg, opaque)
		cx += 8
	}
}

@[inline]
fn pack_pixel(c u32) u32 {
	r := (c >> 16) & 0xFF
	g := (c >> 8) & 0xFF
	b := c & 0xFF
	return ((r >> (8 - fb_rs)) << fb_rp) | ((g >> (8 - fb_gs)) << fb_gp) | ((b >> (8 - fb_bs)) << fb_bp)
}

// set by MOUSE(): draw the pointer on top of every frame a program presents
__global mouse_overlay = false

// Push the dirty rectangle of the back buffer to the framebuffer.
pub fn present() {
	overlay := mouse_overlay && !cur_shown
	if overlay {
		cursor_show()
	}
	present_dirty()
	if overlay {
		cursor_hide() // stays dirty, so the next frame cleans up the old spot
	}
}

fn present_dirty() {
	if !gfx_ok || dirty_x1 <= dirty_x0 || dirty_y1 <= dirty_y0 {
		return
	}
	present_rect(dirty_x0, dirty_y0, dirty_x1, dirty_y1)
	dirty_x0 = 0
	dirty_y0 = 0
	dirty_x1 = 0
	dirty_y1 = 0
}

pub fn present_all() {
	if !gfx_ok {
		return
	}
	present_rect(0, 0, scr_w, scr_h)
	dirty_x0 = 0
	dirty_y0 = 0
	dirty_x1 = 0
	dirty_y1 = 0
}

fn present_rect(x0 int, y0 int, x1 int, y1 int) {
	for y in y0 .. y1 {
		unsafe {
			src := &bb[y * scr_w + x0]
			dst := u64(fb_base) + u64(y) * u64(fb_pitch) + u64(x0) * u64(fb_bpp / 8)
			if fb_bpp == 32 && fb_rp == 16 && fb_gp == 8 && fb_bp == 0 {
				C.memcpy(voidptr(dst), src, u64((x1 - x0) * 4))
			} else if fb_bpp == 32 {
				mut d := &u32(dst)
				for i in 0 .. (x1 - x0) {
					d[i] = pack_pixel(src[i])
				}
			} else if fb_bpp == 24 {
				mut d := &u8(dst)
				for i in 0 .. (x1 - x0) {
					v := pack_pixel(src[i])
					d[i * 3] = u8(v & 0xFF)
					d[i * 3 + 1] = u8((v >> 8) & 0xFF)
					d[i * 3 + 2] = u8((v >> 16) & 0xFF)
				}
			} else {
				mut d := &u16(dst)
				for i in 0 .. (x1 - x0) {
					d[i] = u16(pack_pixel(src[i]))
				}
			}
		}
	}
}
