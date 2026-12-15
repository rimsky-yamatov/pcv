// Desktop icon pictures. Defaults are /ICONS/<NAME>.BMP; a picture chosen by
// the user is stored as /ICONS/USER/<NAME>.BMP and wins over the default.
// Magenta (FF00FF) is transparent.

const icon_px = 32
const icon_clear = u32(0xFF00FF)

__global icon_img [8192]u32 // 8 icons of 32 x 32
__global icon_has [8]bool

fn icon_file(i int, user bool) string {
	dir := if user { '/ICONS/USER/' } else { '/ICONS/' }
	return dir + str_upper(icon_names[i]) + '.BMP'
}

fn icon_index(name string) int {
	for i in 0 .. icon_names.len {
		if str_upper(icon_names[i]) == str_upper(name) {
			return i
		}
	}
	return -1
}

// Decode a 24/32-bit BMP of any size up to 1024x1024 into a 32x32 picture,
// averaging the source pixels that fall into each icon pixel.
fn bmp_to_icon(path string) ?[]u32 {
	data := fs_read_file(path) or { return none }
	if data.len < 54 || data[0] != `B` || data[1] != `M` {
		return none
	}
	bpp := int(rd16(data, 28))
	off := int(rd32(data, 10))
	bw := int(rd32(data, 18))
	mut bh := int(rd32(data, 22))
	top_down := bh < 0
	if top_down {
		bh = -bh
	}
	if (bpp != 24 && bpp != 32) || bw < 1 || bh < 1 || bw > 1024 || bh > 1024 || off < 54 {
		return none
	}
	bytes := bpp / 8
	row := (bw * bytes + 3) & ~3
	if data.len < off + row * bh {
		return none
	}
	mut out := []u32{len: icon_px * icon_px}
	for y in 0 .. icon_px {
		y0 := y * bh / icon_px
		mut y1 := (y + 1) * bh / icon_px
		if y1 <= y0 {
			y1 = y0 + 1
		}
		for x in 0 .. icon_px {
			x0 := x * bw / icon_px
			mut x1 := (x + 1) * bw / icon_px
			if x1 <= x0 {
				x1 = x0 + 1
			}
			mut r := 0
			mut g := 0
			mut b := 0
			mut n := 0
			for sy in y0 .. y1 {
				line := if top_down { sy } else { bh - 1 - sy }
				for sx in x0 .. x1 {
					o := off + line * row + sx * bytes
					c := u32(data[o]) | u32(data[o + 1]) << 8 | u32(data[o + 2]) << 16
					if c != icon_clear {
						b += int(data[o])
						g += int(data[o + 1])
						r += int(data[o + 2])
						n++
					}
				}
			}
			out[y * icon_px + x] = if n * 2 < (x1 - x0) * (y1 - y0) {
				icon_clear
			} else {
				u32(r / n) << 16 | u32(g / n) << 8 | u32(b / n)
			}
		}
	}
	return out
}

fn icons_load() {
	for i in 0 .. icon_names.len {
		icon_has[i] = false
		for user in [true, false] {
			path := icon_file(i, user)
			if !fs_exists(path) {
				continue
			}
			pix := bmp_to_icon(path) or { continue }
			for k in 0 .. icon_px * icon_px {
				icon_img[i * icon_px * icon_px + k] = pix[k]
			}
			icon_has[i] = true
			break
		}
	}
}

fn icon_draw(i int, x int, y int) {
	for py in 0 .. icon_px {
		for px in 0 .. icon_px {
			c := icon_img[i * icon_px * icon_px + py * icon_px + px]
			if c != icon_clear {
				fill_rect(x + px, y + py, 1, 1, c)
			}
		}
	}
}

// Use the picture in `path` for icon i (stored shrunk, so the source may go).
fn icon_set(i int, path string) bool {
	pix := bmp_to_icon(path) or { return false }
	row := icon_px * 3
	mut b := []u8{len: 54 + row * icon_px}
	b[0] = `B`
	b[1] = `M`
	wr32(mut b, 2, u32(b.len))
	wr32(mut b, 10, 54)
	wr32(mut b, 14, 40)
	wr32(mut b, 18, u32(icon_px))
	wr32(mut b, 22, u32(icon_px))
	wr16(mut b, 26, 1)
	wr16(mut b, 28, 24)
	wr32(mut b, 34, u32(row * icon_px))
	for y in 0 .. icon_px {
		for x in 0 .. icon_px {
			c := pix[(icon_px - 1 - y) * icon_px + x]
			o := 54 + y * row + x * 3
			b[o] = u8(c & 0xFF)
			b[o + 1] = u8((c >> 8) & 0xFF)
			b[o + 2] = u8((c >> 16) & 0xFF)
		}
	}
	for dir in ['/ICONS', '/ICONS/USER'] {
		if !is_directory(dir) && !fs_mkdir(dir) {
			return false
		}
	}
	if !fs_write_file(icon_file(i, true), b) {
		return false
	}
	icons_load()
	gui_dirty = true
	return true
}

fn icon_reset(i int) {
	fs_delete(icon_file(i, true))
	icons_load()
	gui_dirty = true
}

// Right click on a desktop icon: ask for a picture. A .BMP selected in a
// Files window is offered as the answer.
fn icon_ask(px int, py int) {
	if dlg.active || menu_open || window_at(px, py) >= 0 {
		return
	}
	for i in 0 .. icon_names.len {
		x, y := icon_pos(i)
		if !in_rect(px, py, x, y, 48, 52) {
			continue
		}
		mut pick := ''
		for w in wins {
			if w.kind == .files && has_ext(files_selected(w), '.BMP') {
				pick = files_selected(w)
			}
		}
		dlg = Dialog{
			active: true
			prompt: '${icon_names[i]} icon BMP (empty=default):'
			text: pick
			purpose: 6
			win: i
		}
		gui_dirty = true
		return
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
