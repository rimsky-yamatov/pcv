// Desktop applications: Notepad, Files, Paint, Calculator, Clock, System Info.

fn join_path(base string, name string) string {
	if base == '/' || base == '' {
		return '/' + name
	}
	return base + '/' + name
}

fn parent_path(p string) string {
	if p == '/' || p == '' {
		return '/'
	}
	mut i := p.len - 1
	for i > 0 && p[i] != `/` {
		i--
	}
	if i <= 0 {
		return '/'
	}
	return p[..i]
}

fn base_name(p string) string {
	mut i := p.len - 1
	for i >= 0 && p[i] != `/` {
		i--
	}
	return p[i + 1..]
}

// ================= Notepad =================
fn notepad_load(mut w Window, name string) {
	w.filename = name
	w.title = 'Notepad - ${base_name(name)}'
	data := fs_read_file(name) or {
		w.lines = ['']
		return
	}
	mut lines := []string{}
	mut cur := []u8{}
	for b in data {
		if b == `\n` {
			lines << cur.bytestr()
			cur = []u8{}
		} else if b == `\t` {
			for _ in 0 .. 4 {
				cur << ` `
			}
		} else if b != `\r` {
			cur << b
		}
	}
	lines << cur.bytestr()
	w.lines = lines
	w.cx = 0
	w.cy = 0
	w.top = 0
	w.left = 0
	w.modified = false
}

fn notepad_save(mut w Window) bool {
	mut out := []u8{}
	for i, l in w.lines {
		for k in 0 .. l.len {
			out << l[k]
		}
		if i + 1 < w.lines.len {
			out << `\r`
			out << `\n`
		}
	}
	if fs_write_file(w.filename, out) {
		w.modified = false
		w.title = 'Notepad - ${base_name(w.filename)}'
		return true
	}
	return false
}

fn np_dims(w &Window) (int, int) {
	cols := (content_w(w) - 12) / 8
	rows := (content_h(w) - 24) / 16
	return cols, rows
}

fn notepad_draw(w &Window, active bool) {
	cx := content_x(w)
	cy := content_y(w)
	cols, rows := np_dims(w)
	fill_rect(cx + 2, cy + 2, content_w(w) - 4, rows * 16 + 8, col_light)
	bevel(cx + 2, cy + 2, content_w(w) - 4, rows * 16 + 8, false)
	for r in 0 .. rows {
		li := w.top + r
		if li >= w.lines.len {
			break
		}
		l := w.lines[li]
		if w.left < l.len {
			end := if l.len - w.left > cols { w.left + cols } else { l.len }
			draw_text(cx + 6, cy + 6 + r * 16, l[w.left..end], col_text, col_light, false)
		}
	}
	if active {
		ccx := w.cx - w.left
		ccy := w.cy - w.top
		if ccx >= 0 && ccx < cols && ccy >= 0 && ccy < rows {
			ch := if w.cy < w.lines.len && w.cx < w.lines[w.cy].len {
				w.lines[w.cy][w.cx]
			} else {
				u8(` `)
			}
			draw_char(cx + 6 + ccx * 8, cy + 6 + ccy * 16, ch, col_light, col_text, true)
		}
	}
	st := ' Ln ${w.cy + 1} Col ${w.cx + 1}${if w.modified { '  *' } else { '' }}   Ctrl+S save  F5 run'
	draw_text(cx + 4, cy + rows * 16 + 12, clip_text(st, (content_w(w) - 8) / 8), col_text, col_face,
		false)
}

fn np_fix(mut w Window) {
	if w.cy < 0 {
		w.cy = 0
	}
	if w.cy >= w.lines.len {
		w.cy = w.lines.len - 1
	}
	if w.cx < 0 {
		w.cx = 0
	}
	if w.cx > w.lines[w.cy].len {
		w.cx = w.lines[w.cy].len
	}
	cols, rows := np_dims(w)
	if w.cy < w.top {
		w.top = w.cy
	}
	if w.cy >= w.top + rows {
		w.top = w.cy - rows + 1
	}
	if w.cx < w.left {
		w.left = w.cx
	}
	if w.cx >= w.left + cols {
		w.left = w.cx - cols + 1
	}
}

fn notepad_key(mut w Window, k int) {
	_, rows := np_dims(w)
	w.modified = w.modified || (k >= 32 && k < 127) || k == 8 || k == 13 || k == 10 || k == key_del
	if k == 19 { // Ctrl+S
		if w.filename == '' {
			dlg = Dialog{
				active: true
				prompt: 'Save as (e.g. MEMO.TXT):'
				purpose: 1
			}
		} else if !notepad_save(mut w) {
			w.title = 'Notepad - SAVE FAILED'
		}
		return
	}
	if k == key_f1 + 4 { // F5: run the BASIC program in this window
		if w.filename == '' || !has_ext(w.filename, '.BAS') {
			w.title = 'Notepad - save as .BAS first (Ctrl+S)'
			return
		}
		if w.modified {
			notepad_save(mut w)
		}
		gui_run_fullscreen(w.filename)
		return
	}
	line := w.lines[w.cy]
	match k {
		13, 10 {
			rest := if w.cx < line.len { line[w.cx..] } else { '' }
			w.lines[w.cy] = line[..w.cx]
			w.lines.insert(w.cy + 1, rest)
			w.cy++
			w.cx = 0
		}
		8 {
			if w.cx > 0 {
				w.lines[w.cy] = line[..w.cx - 1] + line[w.cx..]
				w.cx--
			} else if w.cy > 0 {
				prev := w.lines[w.cy - 1]
				w.cx = prev.len
				w.lines[w.cy - 1] = prev + line
				w.lines.delete(w.cy)
				w.cy--
			}
		}
		key_del {
			if w.cx < line.len {
				w.lines[w.cy] = line[..w.cx] + line[w.cx + 1..]
			} else if w.cy + 1 < w.lines.len {
				w.lines[w.cy] = line + w.lines[w.cy + 1]
				w.lines.delete(w.cy + 1)
			}
		}
		key_left {
			if w.cx > 0 {
				w.cx--
			} else if w.cy > 0 {
				w.cy--
				w.cx = w.lines[w.cy].len
			}
		}
		key_right {
			if w.cx < line.len {
				w.cx++
			} else if w.cy + 1 < w.lines.len {
				w.cy++
				w.cx = 0
			}
		}
		key_up {
			w.cy--
		}
		key_down {
			w.cy++
		}
		key_home {
			w.cx = 0
		}
		key_end {
			w.cx = line.len
		}
		key_pgup {
			w.cy -= rows
		}
		key_pgdn {
			w.cy += rows
		}
		9 {
			w.lines[w.cy] = line[..w.cx] + '    ' + line[w.cx..]
			w.cx += 4
		}
		else {
			if k >= 32 && k < 256 {
				w.lines[w.cy] = line[..w.cx] + u8(k).ascii_str() + line[w.cx..]
				w.cx++
			}
		}
	}
	np_fix(mut w)
}

fn notepad_click(mut w Window, px int, py int) {
	cx := content_x(w)
	cy := content_y(w)
	cols, rows := np_dims(w)
	if in_rect(px, py, cx + 6, cy + 6, cols * 8, rows * 16) {
		w.cy = w.top + (py - cy - 6) / 16
		w.cx = w.left + (px - cx - 6) / 8
		np_fix(mut w)
	}
}

// ================= Files =================
__global clip_path string
__global clip_cut bool

// ".." first, then directories, then files; each group by name.
fn sorted_entries(path string) []DirEnt {
	list := fs_list(path) or { []DirEnt{} }
	mut out := []DirEnt{}
	for e in list {
		if e.name == '.' {
			continue
		}
		mut at := 0
		for at < out.len && !entry_before(e, out[at]) {
			at++
		}
		out.insert(at, e)
	}
	return out
}

fn entry_before(a DirEnt, b DirEnt) bool {
	if a.name == '..' || b.name == '..' {
		return a.name == '..'
	}
	if a.is_dir() != b.is_dir() {
		return a.is_dir()
	}
	return a.name < b.name
}

fn refresh_all_files() {
	for i in 0 .. wins.len {
		mut w := unsafe { &wins[i] }
		if w.kind == .files {
			if !is_directory(w.path) {
				w.path = '/'
			}
			files_refresh(mut w)
		}
	}
}

fn files_refresh(mut w Window) {
	w.ents = sorted_entries(w.path)
	if w.scroll >= w.ents.len {
		w.scroll = 0
	}
	if w.sel >= w.ents.len {
		w.sel = w.ents.len - 1
	}
	if w.sel < 0 {
		w.sel = 0
	}
}

fn files_rows(w &Window) int {
	return (content_h(w) - 62) / 16
}

fn files_draw(w &Window) {
	cx := content_x(w)
	cy := content_y(w)
	label(cx + 6, cy + 4, clip_text(w.path, (content_w(w) - 12) / 8))
	mut bx := cx + 4
	for i, name in file_buttons {
		bw := name.len * 8 + 10
		button(bx, cy + 24, bw, 20, name, false)
		bx += bw + 2
		_ = i
	}
	ly := cy + 50
	rows := files_rows(w)
	fill_rect(cx + 2, ly, content_w(w) - 4, rows * 16 + 4, col_light)
	bevel(cx + 2, ly, content_w(w) - 4, rows * 16 + 4, false)
	for r in 0 .. rows {
		i := w.scroll + r
		if i >= w.ents.len {
			break
		}
		e := w.ents[i]
		y := ly + 2 + r * 16
		fg := if i == w.sel { col_light } else { col_text }
		bg := if i == w.sel { col_sel } else { col_light }
		fill_rect(cx + 4, y, content_w(w) - 8, 16, bg)
		mut name := e.name
		if e.is_dir() {
			name += '/'
		}
		draw_text(cx + 6, y, clip_text(name, 14), fg, bg, false)
		info := if e.is_dir() { '<DIR>' } else { '${e.size}' }
		draw_text(cx + content_w(w) - 12 - info.len * 8, y, info, fg, bg, false)
	}
	label(cx + 6, ly + rows * 16 + 8, clip_text(w.msg, (content_w(w) - 12) / 8))
}

fn files_open(mut w Window, idx int) {
	if idx < 0 || idx >= w.ents.len {
		return
	}
	e := w.ents[idx]
	if e.is_dir() {
		if e.name == '.' {
			return
		}
		if e.name == '..' {
			w.path = parent_path(w.path)
		} else {
			w.path = join_path(w.path, e.name)
		}
		w.sel = 0
		w.scroll = 0
		files_refresh(mut w)
		return
	}
	full := join_path(w.path, e.name)
	if has_ext(e.name, '.ELF') {
		gui_run_fullscreen(full)
	} else if has_ext(e.name, '.BMP') {
		open_window(.paint, full)
	} else {
		open_window(.notepad, full)
	}
}

const file_buttons = ['Up', '+Dir', '+File', 'Copy', 'Cut', 'Paste', 'Del', 'Ren', 'Term']

fn files_selected(w &Window) string {
	if w.sel < 0 || w.sel >= w.ents.len || w.ents[w.sel].name == '..' {
		return ''
	}
	return join_path(w.path, w.ents[w.sel].name)
}

fn files_button(mut w Window, b int) {
	sel := files_selected(w)
	match b {
		0 {
			w.path = parent_path(w.path)
			w.sel = 0
			w.scroll = 0
			files_refresh(mut w)
		}
		1, 2 {
			dlg = Dialog{
				active: true
				prompt: if b == 1 { 'New folder name:' } else { 'New file name:' }
				purpose: if b == 1 { 2 } else { 5 }
			}
		}
		3, 4 {
			if sel != '' {
				clip_path = sel
				clip_cut = b == 4
				w.msg = '${if clip_cut { 'Cut' } else { 'Copied' }} ${base_name(sel)}'
			}
		}
		5 {
			files_paste(mut w)
		}
		6 {
			files_delete(mut w)
		}
		7 {
			if sel != '' {
				dlg = Dialog{
					active: true
					prompt: 'Rename to:'
					text: base_name(sel)
					purpose: 4
				}
			}
		}
		8 {
			path := w.path
			open_window(.terminal, '')
			wins[wins.len - 1].path = path
		}
		else {}
	}
}

fn files_paste(mut w Window) {
	if clip_path == '' {
		w.msg = 'Nothing to paste'
		return
	}
	dst := join_path(w.path, base_name(clip_path))
	if fs_exists(dst) {
		w.msg = 'Already exists'
	} else if clip_cut {
		if fs_rename(clip_path, dst) {
			clip_path = ''
			w.msg = 'Moved'
		} else {
			w.msg = 'Cannot move'
		}
	} else {
		w.msg = if copy_path(clip_path, dst, 0) { 'Pasted' } else { 'Cannot copy' }
	}
	refresh_all_files()
}

fn files_click(mut w Window, px int, py int) {
	cx := content_x(w)
	cy := content_y(w)
	mut bx := cx + 4
	for i, name in file_buttons {
		bw := name.len * 8 + 10
		if in_rect(px, py, bx, cy + 24, bw, 20) {
			files_button(mut w, i)
			return
		}
		bx += bw + 2
	}
	ly := cy + 50
	rows := files_rows(w)
	if in_rect(px, py, cx + 2, ly, content_w(w) - 4, rows * 16 + 4) {
		i := w.scroll + (py - ly - 2) / 16
		if i >= 0 && i < w.ents.len {
			if i == w.sel && tick_count - w.last_click < 50 {
				files_open(mut w, i)
			} else {
				w.sel = i
				w.last_click = tick_count
			}
		}
	}
}

fn files_delete(mut w Window) {
	if w.sel < 0 || w.sel >= w.ents.len {
		return
	}
	name := w.ents[w.sel].name
	if name == '.' || name == '..' {
		return
	}
	if fs_delete(join_path(w.path, name)) {
		w.msg = 'Deleted ${name}'
	} else {
		w.msg = 'Cannot delete ${name}'
	}
	files_refresh(mut w)
}

fn files_key(mut w Window, k int) {
	rows := files_rows(w)
	match k {
		key_up {
			if w.sel > 0 {
				w.sel--
			}
		}
		key_down {
			if w.sel + 1 < w.ents.len {
				w.sel++
			}
		}
		13, 10 {
			files_open(mut w, w.sel)
		}
		8 {
			w.path = parent_path(w.path)
			w.sel = 0
			w.scroll = 0
			files_refresh(mut w)
		}
		key_del {
			files_delete(mut w)
		}
		else {}
	}
	if w.sel < w.scroll {
		w.scroll = w.sel
	}
	if w.sel >= w.scroll + rows {
		w.scroll = w.sel - rows + 1
	}
}

// ================= Paint =================
const canvas_w = 360
const canvas_h = 290
const tool_names = ['Pen', 'Erase', 'Line', 'Rect', 'Fill R', 'Circle', 'Bucket']

fn paint_init(mut w Window) {
	w.cw = canvas_w
	w.ch = canvas_h
	w.canvas = unsafe { &u32(heap_alloc(u64(canvas_w * canvas_h * 4))) }
	w.color = 0x000000
	w.tool = 0
	paint_clear(mut w)
}

fn paint_clear(mut w Window) {
	for i in 0 .. canvas_w * canvas_h {
		unsafe {
			w.canvas[i] = 0xFFFFFF
		}
	}
}

fn cv_set(mut w Window, x int, y int, c u32) {
	if x >= 0 && y >= 0 && x < w.cw && y < w.ch {
		unsafe {
			w.canvas[y * w.cw + x] = c
		}
	}
}

fn cv_get(w &Window, x int, y int) u32 {
	if x >= 0 && y >= 0 && x < w.cw && y < w.ch {
		return unsafe { w.canvas[y * w.cw + x] }
	}
	return 0
}

fn cv_line(mut w Window, x0 int, y0 int, x1 int, y1 int, c u32, thick int) {
	mut x := x0
	mut y := y0
	dx := if x1 > x0 { x1 - x0 } else { x0 - x1 }
	dy := if y1 > y0 { y0 - y1 } else { y1 - y0 }
	sx := if x0 < x1 { 1 } else { -1 }
	sy := if y0 < y1 { 1 } else { -1 }
	mut err := dx + dy
	for {
		for oy in 0 .. thick {
			for ox in 0 .. thick {
				cv_set(mut w, x + ox, y + oy, c)
			}
		}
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
}

fn cv_rect(mut w Window, x0 int, y0 int, x1 int, y1 int, c u32, filled bool) {
	lx := if x0 < x1 { x0 } else { x1 }
	hx := if x0 < x1 { x1 } else { x0 }
	ly := if y0 < y1 { y0 } else { y1 }
	hy := if y0 < y1 { y1 } else { y0 }
	for y in ly .. hy + 1 {
		for x in lx .. hx + 1 {
			if filled || x == lx || x == hx || y == ly || y == hy {
				cv_set(mut w, x, y, c)
			}
		}
	}
}

fn cv_circle(mut w Window, cx int, cy int, r int, c u32) {
	mut x := r
	mut y := 0
	mut err := 1 - r
	for x >= y {
		for p in [[x, y], [y, x], [-y, x], [-x, y], [-x, -y], [-y, -x], [y, -x], [x, -y]] {
			cv_set(mut w, cx + p[0], cy + p[1], c)
		}
		y++
		if err < 0 {
			err += 2 * y + 1
		} else {
			x--
			err += 2 * (y - x) + 1
		}
	}
}

fn cv_fill(mut w Window, sx int, sy int, c u32) {
	target := cv_get(w, sx, sy)
	if target == c || sx < 0 || sy < 0 || sx >= w.cw || sy >= w.ch {
		return
	}
	mut stack := [sx, sy]
	for stack.len > 0 {
		y := stack.pop()
		x := stack.pop()
		if x < 0 || y < 0 || x >= w.cw || y >= w.ch || cv_get(w, x, y) != target {
			continue
		}
		cv_set(mut w, x, y, c)
		stack << [x + 1, y, x - 1, y, x, y + 1, x, y - 1]
		if stack.len > 2000000 {
			break
		}
	}
}

fn paint_origin(w &Window) (int, int) {
	return content_x(w) + 66, content_y(w) + 4
}

fn paint_draw(w &Window) {
	cx := content_x(w)
	cy := content_y(w)
	for i, t in tool_names {
		button(cx + 4, cy + 4 + i * 22, 56, 20, t, i == w.tool)
	}
	button(cx + 4, cy + 4 + 7 * 22, 56, 20, 'Clear', false)
	button(cx + 4, cy + 4 + 8 * 22, 56, 20, 'Save', false)
	// palette (2 columns)
	for i in 0 .. 16 {
		px := cx + 4 + (i % 2) * 28
		py := cy + 4 + 9 * 22 + 4 + (i / 2) * 14
		if py + 12 > cy + content_h(w) {
			continue
		}
		fill_rect(px, py, 26, 12, palette[i])
		rect(px, py, 26, 12, if palette[i] == w.color { u32(0xFF0000) } else { col_dark })
	}
	ox, oy := paint_origin(w)
	bevel(ox - 2, oy - 2, w.cw + 4, w.ch + 4, false)
	blit(ox, oy, w.cw, w.ch, w.canvas)
}

fn paint_click(mut w Window, px int, py int) {
	cx := content_x(w)
	cy := content_y(w)
	for i in 0 .. tool_names.len {
		if in_rect(px, py, cx + 4, cy + 4 + i * 22, 56, 20) {
			w.tool = i
			return
		}
	}
	if in_rect(px, py, cx + 4, cy + 4 + 7 * 22, 56, 20) {
		paint_clear(mut w)
		return
	}
	if in_rect(px, py, cx + 4, cy + 4 + 8 * 22, 56, 20) {
		dlg = Dialog{
			active: true
			prompt: 'Save BMP as (e.g. ART.BMP):'
			purpose: 3
		}
		return
	}
	for i in 0 .. 16 {
		ppx := cx + 4 + (i % 2) * 28
		ppy := cy + 4 + 9 * 22 + 4 + (i / 2) * 14
		if in_rect(px, py, ppx, ppy, 26, 12) {
			w.color = palette[i]
			return
		}
	}
	ox, oy := paint_origin(w)
	if in_rect(px, py, ox, oy, w.cw, w.ch) {
		x := px - ox
		y := py - oy
		w.sx = x
		w.sy = y
		w.drawing = true
		match w.tool {
			0 { cv_set(mut w, x, y, w.color) }
			1 { cv_rect(mut w, x - 3, y - 3, x + 4, y + 4, 0xFFFFFF, true) }
			6 { cv_fill(mut w, x, y, w.color) }
			else {}
		}
	}
}

fn paint_drag(mut w Window, px int, py int) {
	if !w.drawing {
		return
	}
	ox, oy := paint_origin(w)
	x := px - ox
	y := py - oy
	if w.tool == 0 {
		cv_line(mut w, w.sx, w.sy, x, y, w.color, 1)
		w.sx = x
		w.sy = y
		gui_dirty = true
	} else if w.tool == 1 {
		cv_rect(mut w, x - 3, y - 3, x + 4, y + 4, 0xFFFFFF, true)
		gui_dirty = true
	}
}

fn paint_up(mut w Window, px int, py int) {
	if !w.drawing {
		return
	}
	w.drawing = false
	ox, oy := paint_origin(w)
	x := px - ox
	y := py - oy
	match w.tool {
		2 { cv_line(mut w, w.sx, w.sy, x, y, w.color, 1) }
		3 { cv_rect(mut w, w.sx, w.sy, x, y, w.color, false) }
		4 { cv_rect(mut w, w.sx, w.sy, x, y, w.color, true) }
		5 {
			dx := x - w.sx
			dy := y - w.sy
			r := int(C.kx87_sqrt(f64(dx * dx + dy * dy)))
			cv_circle(mut w, w.sx, w.sy, r, w.color)
		}
		else {}
	}
	gui_dirty = true
}

fn paint_save(mut w Window, name string) bool {
	row := (w.cw * 3 + 3) & ~3
	size := 54 + row * w.ch
	mut b := []u8{len: size}
	b[0] = `B`
	b[1] = `M`
	wr32(mut b, 2, u32(size))
	wr32(mut b, 10, 54)
	wr32(mut b, 14, 40)
	wr32(mut b, 18, u32(w.cw))
	wr32(mut b, 22, u32(w.ch))
	wr16(mut b, 26, 1)
	wr16(mut b, 28, 24)
	wr32(mut b, 34, u32(row * w.ch))
	for y in 0 .. w.ch {
		for x in 0 .. w.cw {
			c := cv_get(w, x, w.ch - 1 - y)
			o := 54 + y * row + x * 3
			b[o] = u8(c & 0xFF)
			b[o + 1] = u8((c >> 8) & 0xFF)
			b[o + 2] = u8((c >> 16) & 0xFF)
		}
	}
	return fs_write_file(name, b)
}

fn paint_open(mut w Window, name string) {
	data := fs_read_file(name) or { return }
	if data.len < 54 || data[0] != `B` || data[1] != `M` || rd16(data, 28) != 24 {
		return
	}
	off := int(rd32(data, 10))
	bw := int(rd32(data, 18))
	bh := int(rd32(data, 22))
	row := (bw * 3 + 3) & ~3
	w.title = 'Paint - ${base_name(name)}'
	for y in 0 .. bh {
		for x in 0 .. bw {
			o := off + y * row + x * 3
			if o + 2 >= data.len {
				continue
			}
			c := u32(data[o]) | u32(data[o + 1]) << 8 | u32(data[o + 2]) << 16
			cv_set(mut w, x, bh - 1 - y, c)
		}
	}
}

// ================= Calculator =================
const calc_keys = ['7', '8', '9', '/', '4', '5', '6', '*', '1', '2', '3', '-', '0', '.', '=', '+']

fn calc_draw(w &Window) {
	cx := content_x(w)
	cy := content_y(w)
	fill_rect(cx + 6, cy + 6, content_w(w) - 12, 26, col_light)
	bevel(cx + 6, cy + 6, content_w(w) - 12, 26, false)
	e := clip_text(w.entry, 17)
	draw_text(cx + content_w(w) - 12 - e.len * 8, cy + 11, e, col_text, col_light, false)
	for i, k in calc_keys {
		button(cx + 8 + (i % 4) * 44, cy + 44 + (i / 4) * 38, 40, 34, k, false)
	}
	button(cx + 8, cy + 44 + 4 * 38, 172, 30, 'C', false)
}

fn calc_apply(mut w Window) {
	v, _ := parse_num(w.entry)
	match w.op {
		`+` { w.acc += v }
		`-` { w.acc -= v }
		`*` { w.acc *= v }
		`/` {
			if v == 0 {
				w.entry = 'Error'
				w.acc = 0
				w.op = 0
				w.fresh = true
				return
			}
			w.acc /= v
		}
		else {
			w.acc = v
		}
	}
	w.entry = fmt_num(w.acc)
}

fn calc_press(mut w Window, k u8) {
	if w.entry == 'Error' {
		w.entry = '0'
	}
	if (k >= `0` && k <= `9`) || k == `.` {
		if w.fresh {
			w.entry = if k == `.` { '0.' } else { u8(k).ascii_str() }
			w.fresh = false
		} else if w.entry.len < 16 {
			if k == `.` && w.entry.contains('.') {
				return
			}
			w.entry = if w.entry == '0' && k != `.` {
				u8(k).ascii_str()
			} else {
				w.entry + u8(k).ascii_str()
			}
		}
		return
	}
	if k == `C` || k == `c` {
		w.acc = 0
		w.entry = '0'
		w.op = 0
		w.fresh = true
		return
	}
	if k == `+` || k == `-` || k == `*` || k == `/` || k == `=` {
		if !w.fresh || w.op == 0 {
			calc_apply(mut w)
		}
		w.op = if k == `=` { u8(0) } else { k }
		w.fresh = true
	}
}

fn calc_click(mut w Window, px int, py int) {
	cx := content_x(w)
	cy := content_y(w)
	for i, k in calc_keys {
		if in_rect(px, py, cx + 8 + (i % 4) * 44, cy + 44 + (i / 4) * 38, 40, 34) {
			calc_press(mut w, k[0])
			return
		}
	}
	if in_rect(px, py, cx + 8, cy + 44 + 4 * 38, 172, 30) {
		calc_press(mut w, `C`)
	}
}

// ================= Clock =================
fn clock_draw(w &Window) {
	cx := content_x(w) + content_w(w) / 2
	cy := content_y(w) + 100
	t := rtc_now()
	r := 80
	circle(cx, cy, r, col_dark)
	circle(cx, cy, r - 1, col_dark)
	for i in 0 .. 12 {
		a := f64(i) * 0.5235987756
		s := C.kx87_sin(a)
		c := C.kx87_cos(a)
		line(cx + int(s * f64(r - 8)), cy - int(c * f64(r - 8)), cx + int(s * f64(r - 2)),
			cy - int(c * f64(r - 2)), col_dark)
	}
	hand(cx, cy, f64(t.hour % 12) * 0.5235987756 + f64(t.min) * 0.0087266463, 40, col_dark)
	hand(cx, cy, f64(t.min) * 0.1047197551, 58, col_title)
	hand(cx, cy, f64(t.sec) * 0.1047197551, 68, u32(0xFF0000))
	label(cx - 32, cy + 96, '${pad2(t.hour)}:${pad2(t.min)}:${pad2(t.sec)}')
	label(cx - 40, cy + 114, '${t.year}-${pad2(t.month)}-${pad2(t.day)}')
}

fn hand(cx int, cy int, a f64, len int, c u32) {
	line(cx, cy, cx + int(C.kx87_sin(a) * f64(len)), cy - int(C.kx87_cos(a) * f64(len)), c)
}

// ================= System info =================
fn info_draw(w &Window) {
	cx := content_x(w) + 10
	cy := content_y(w) + 8
	mut lines := []string{}
	lines << 'PC-V  x86-64 native OS written in V'
	lines << 'BASIC compiles to x86-64 ELF programs'
	lines << ''
	lines << 'RAM heap : ${heap_total() / 1024 / 1024} MiB (${heap_used() / 1024} KiB used)'
	lines << 'Disk free: ${fat_free_bytes() / 1024} KiB of ${fat_total_bytes() / 1024} KiB'
	lines << 'Screen   : ${scr_w}x${scr_h}x${bi.fb_bpp}'
	lines << 'Uptime   : ${uptime_ms() / 1000} s'
	for i, l in lines {
		label(cx, cy + i * 18, clip_text(l, (content_w(w) - 20) / 8))
	}
}

// ================= dispatch =================
fn app_key(i int, k int) {
	if wins[i].kind == .terminal {
		// may open or close windows, so no window pointer is kept here
		term_key(i, k)
		gui_dirty = true
		return
	}
	mut w := unsafe { &wins[i] }
	match w.kind {
		.notepad {
			notepad_key(mut w, k)
		}
		.files {
			files_key(mut w, k)
		}
		.calc {
			if k == 13 || k == 10 {
				calc_press(mut w, `=`)
			} else if k == 8 {
				if w.entry.len > 1 {
					w.entry = w.entry[..w.entry.len - 1]
				} else {
					w.entry = '0'
				}
			} else if k < 128 {
				calc_press(mut w, u8(k))
			}
		}
		else {}
	}
	gui_dirty = true
}

fn app_mouse_down(i int, px int, py int) {
	mut w := unsafe { &wins[i] }
	match w.kind {
		.notepad { notepad_click(mut w, px, py) }
		.files { files_click(mut w, px, py) }
		.paint { paint_click(mut w, px, py) }
		.calc { calc_click(mut w, px, py) }
		else {}
	}
	gui_dirty = true
}

fn app_mouse_drag(i int, px int, py int) {
	mut w := unsafe { &wins[i] }
	if w.kind == .paint {
		paint_drag(mut w, px, py)
	}
}

fn app_mouse_up(i int, px int, py int) {
	mut w := unsafe { &wins[i] }
	if w.kind == .paint {
		paint_up(mut w, px, py)
	}
}

fn dialog_accept() {
	dlg.active = false
	gui_dirty = true
	text := dlg.text
	if dlg.purpose == 6 {
		if text == '' {
			icon_reset(dlg.win)
		} else if !icon_set(dlg.win, norm_path('/', text)) {
			dlg = Dialog{
				active: true
				prompt: 'Not a usable BMP. Try again:'
				text: text
				purpose: 6
				win: dlg.win
			}
		}
		return
	}
	if wins.len == 0 {
		return
	}
	mut w := unsafe { &wins[wins.len - 1] }
	if text.len == 0 {
		return
	}
	match dlg.purpose {
		1 {
			w.filename = if text.contains('.') { text } else { text + '.TXT' }
			if !notepad_save(mut w) {
				w.title = 'Notepad - SAVE FAILED'
			}
		}
		2 {
			if fs_mkdir(join_path(w.path, text)) {
				w.msg = 'Created ${text}'
			} else {
				w.msg = 'Cannot create ${text}'
			}
			files_refresh(mut w)
		}
		3 {
			name := if text.contains('.') { text } else { text + '.BMP' }
			w.title = if paint_save(mut w, name) { 'Paint - ${name}' } else { 'Paint - SAVE FAILED' }
		}
		5 {
			p := join_path(w.path, text)
			w.msg = if !fs_exists(p) && fs_write_file(p, []u8{}) { 'Created ${text}' } else { 'Cannot create' }
			files_refresh(mut w)
		}
		4 {
			if w.sel < w.ents.len {
				old := join_path(w.path, w.ents[w.sel].name)
				nw := join_path(w.path, text)
				w.msg = if fs_rename(old, nw) { 'Renamed' } else { 'Cannot rename' }
				files_refresh(mut w)
			}
		}
		else {}
	}
}
