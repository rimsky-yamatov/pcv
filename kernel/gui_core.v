// PC-V desktop: window manager, widgets, mouse cursor and the event loop.
// Applications live in gui_apps.v.

pub const col_desktop = u32(0x008080)
pub const col_face = u32(0xC0C0C0)
pub const col_light = u32(0xFFFFFF)
pub const col_shadow = u32(0x808080)
pub const col_dark = u32(0x000000)
pub const col_title = u32(0x000080)
pub const col_title_off = u32(0x808080)
pub const col_text = u32(0x000000)
pub const col_sel = u32(0x000080)

const title_h = 20
const task_h = 28

pub enum AppKind {
	notepad
	files
	paint
	calc
	clock
	info
	terminal
}

pub struct Window {
pub mut:
	kind  AppKind
	title string
	x     int
	y     int
	w     int
	h     int
	// notepad
	lines    []string
	cx       int
	cy       int
	top      int
	left     int
	filename string
	modified bool
	// files
	path       string
	ents       []DirEnt
	sel        int
	scroll     int
	last_click u32
	msg        string
	// terminal
	hist []string
	hpos int
	// paint
	canvas  &u32 = unsafe { nil }
	cw      int
	ch      int
	color   u32
	tool    int
	sx      int
	sy      int
	drawing bool
	// calc
	acc   f64
	entry string
	op    u8
	fresh bool
}

pub struct Dialog {
pub mut:
	active  bool
	prompt  string
	text    string
	purpose int // 1 = save notepad, 2 = new folder, 3 = save paint, 4 = rename
	win     int // index of the window the dialog belongs to (by kind lookup)
}

__global wins []Window
__global dlg Dialog
__global gui_dirty bool
__global gui_quit bool
__global menu_open bool
__global drag_win int = -1
__global drag_dx int
__global drag_dy int
__global prev_btn int
__global last_icon_click u32
__global last_icon int = -1
__global cur_saved [256]u32
__global cur_sx int
__global cur_sy int
__global cur_shown bool
__global last_sec int = -1

const cursor_shape = ['X           ', 'XX          ', 'X.X         ', 'X..X        ',
	'X...X       ', 'X....X      ', 'X.....X     ', 'X......X    ', 'X.......X   ',
	'X........X  ', 'X.....XXXXX ', 'X..X..X     ', 'X.X X..X    ', 'XX  X..X    ',
	'X    X..X   ', '     X..X   ', '      XX    ']

// ---- widgets ----
pub fn bevel(x int, y int, w int, h int, raised bool) {
	tl := if raised { col_light } else { col_shadow }
	br := if raised { col_shadow } else { col_light }
	hline(x, y, w, tl)
	vline(x, y, h, tl)
	hline(x, y + h - 1, w, br)
	vline(x + w - 1, y, h, br)
	hline(x + 1, y + h - 2, w - 2, if raised { col_dark } else { col_face })
	vline(x + w - 2, y + 1, h - 2, if raised { col_dark } else { col_face })
}

pub fn panel(x int, y int, w int, h int, raised bool) {
	fill_rect(x, y, w, h, col_face)
	bevel(x, y, w, h, raised)
}

pub fn text_w(s string) int {
	return s.len * 8
}

pub fn button(x int, y int, w int, h int, label string, pressed bool) {
	panel(x, y, w, h, !pressed)
	tx := x + (w - text_w(label)) / 2 + if pressed { 1 } else { 0 }
	ty := y + (h - 16) / 2 + if pressed { 1 } else { 0 }
	draw_text(tx, ty, label, col_text, col_face, false)
}

pub fn in_rect(px int, py int, x int, y int, w int, h int) bool {
	return px >= x && py >= y && px < x + w && py < y + h
}

fn clip_text(s string, maxc int) string {
	if s.len <= maxc {
		return s
	}
	if maxc <= 0 {
		return ''
	}
	return s[..maxc]
}

pub fn label(x int, y int, s string) {
	draw_text(x, y, s, col_text, col_face, false)
}

// ---- window geometry ----
fn content_x(w &Window) int {
	return w.x + 3
}

fn content_y(w &Window) int {
	return w.y + title_h + 3
}

fn content_w(w &Window) int {
	return w.w - 6
}

fn content_h(w &Window) int {
	return w.h - title_h - 6
}

fn focus_idx() int {
	return wins.len - 1
}

fn raise_window(i int) {
	if i < 0 || i >= wins.len || i == wins.len - 1 {
		return
	}
	w := wins[i]
	wins.delete(i)
	wins << w
}

fn close_window(i int) {
	if i < 0 || i >= wins.len {
		return
	}
	if wins[i].kind == .paint && wins[i].canvas != unsafe { nil } {
		heap_free(voidptr(wins[i].canvas))
	}
	wins.delete(i)
	dlg.active = false
}

pub fn open_window(kind AppKind, arg string) {
	mut w := Window{
		kind: kind
		fresh: true
		color: 0x000000
		path: '/'
		lines: ['']
	}
	n := wins.len
	w.x = 90 + (n % 6) * 28
	w.y = 24 + (n % 6) * 24
	match kind {
		.notepad {
			w.title = 'Notepad'
			w.w = 480
			w.h = 360
			if arg != '' {
				notepad_load(mut w, arg)
			}
		}
		.files {
			w.title = 'Files'
			w.w = 400
			w.h = 320
			if arg != '' {
				w.path = arg
			}
			files_refresh(mut w)
		}
		.paint {
			w.title = 'Paint'
			w.w = 440
			w.h = 360
			paint_init(mut w)
			if arg != '' {
				paint_open(mut w, arg)
			}
		}
		.calc {
			w.title = 'Calculator'
			w.w = 196
			w.h = 270
			w.entry = '0'
		}
		.clock {
			w.title = 'Clock'
			w.w = 220
			w.h = 270
		}
		.info {
			w.title = 'System Info'
			w.w = 360
			w.h = 200
		}
		.terminal {
			w.title = 'Terminal'
			w.w = 488
			w.h = 328
			term_init(mut w)
		}
	}
	if w.x + w.w > scr_w {
		w.x = scr_w - w.w - 4
	}
	if w.y + w.h > scr_h - task_h {
		w.y = scr_h - task_h - w.h - 2
	}
	if w.x < 0 {
		w.x = 0
	}
	if w.y < 0 {
		w.y = 0
	}
	wins << w
	gui_dirty = true
}

// ---- drawing ----
const icon_names = ['BASIC', 'Files', 'Notepad', 'Paint', 'Calc', 'Clock', 'Terminal', 'Chess']
const icon_cols = [u32(0x0000AA), 0xFFFF55, 0xFFFFFF, 0xFF5555, 0x55FF55, 0x55FFFF, 0x202020, 0xAA5500]

fn icon_pos(i int) (int, int) {
	if i == 7 {
		return scr_w - 64, 16 // second column, on the right
	}
	return 16, 16 + i * 64
}

fn draw_desktop() {
	fill_rect(0, 0, scr_w, scr_h - task_h, col_desktop)
	for i in 0 .. icon_names.len {
		x, y := icon_pos(i)
		if icon_has[i] {
			icon_draw(i, x + 8, y)
		} else {
			fill_rect(x + 8, y, 32, 32, icon_cols[i])
			rect(x + 8, y, 32, 32, col_dark)
			fill_rect(x + 12, y + 4, 24, 4, col_dark)
		}
		draw_text(x + 24 - text_w(icon_names[i]) / 2, y + 36, icon_names[i], col_light, col_desktop,
			false)
	}
}

fn draw_window(i int) {
	w := wins[i]
	active := i == wins.len - 1
	panel(w.x, w.y, w.w, w.h, true)
	fill_rect(w.x + 3, w.y + 3, w.w - 6, title_h - 2, if active { col_title } else { col_title_off })
	draw_text(w.x + 8, w.y + 4, clip_text(w.title, (w.w - 40) / 8), col_light, col_title, false)
	button(w.x + w.w - 20, w.y + 4, 16, 14, 'x', false)
	// client area
	cx := content_x(w)
	cy := content_y(w)
	fill_rect(cx, cy, content_w(w), content_h(w), col_face)
	match w.kind {
		.notepad { notepad_draw(w, active) }
		.files { files_draw(w) }
		.paint { paint_draw(w) }
		.calc { calc_draw(w) }
		.clock { clock_draw(w) }
		.info { info_draw(w) }
		.terminal { term_draw(w, active) }
	}
}

fn draw_taskbar() {
	y := scr_h - task_h
	panel(0, y, scr_w, task_h, true)
	button(4, y + 3, 56, task_h - 6, 'PC-V', menu_open)
	mut x := 68
	for i, w in wins {
		bw := 104
		if x + bw > scr_w - 70 {
			break
		}
		button(x, y + 3, bw, task_h - 6, clip_text(w.title, 12), i == wins.len - 1)
		x += bw + 4
	}
	t := rtc_now()
	ts := '${pad2(t.hour)}:${pad2(t.min)}'
	panel(scr_w - 62, y + 3, 58, task_h - 6, false)
	draw_text(scr_w - 54, y + 6, ts, col_text, col_face, false)
}

const menu_items = ['Notepad', 'Files', 'Paint', 'Calculator', 'Clock', 'System Info', 'Terminal', 'Chess', 'BASIC console',
	'Restart']

fn menu_rect() (int, int, int, int) {
	h := menu_items.len * 20 + 6
	return 4, scr_h - task_h - h, 150, h
}

fn draw_menu() {
	x, y, w, h := menu_rect()
	panel(x, y, w, h, true)
	for i, it in menu_items {
		draw_text(x + 10, y + 5 + i * 20, it, col_text, col_face, false)
	}
}

fn draw_dialog() {
	if !dlg.active {
		return
	}
	w := 360
	h := 84
	x := (scr_w - w) / 2
	y := (scr_h - h) / 2 - 20
	panel(x, y, w, h, true)
	fill_rect(x + 3, y + 3, w - 6, 18, col_title)
	draw_text(x + 8, y + 4, 'PC-V', col_light, col_title, false)
	label(x + 12, y + 28, dlg.prompt)
	fill_rect(x + 12, y + 48, w - 24, 20, col_light)
	bevel(x + 12, y + 48, w - 24, 20, false)
	draw_text(x + 16, y + 50, clip_text(dlg.text, (w - 40) / 8 - 1) + '_', col_text, col_light, false)
}

fn redraw_all() {
	draw_desktop()
	for i in 0 .. wins.len {
		draw_window(i)
	}
	draw_taskbar()
	if menu_open {
		draw_menu()
	}
	draw_dialog()
	cur_shown = false
}

// ---- mouse cursor with save-under ----
fn cursor_hide() {
	if !cur_shown {
		return
	}
	for r in 0 .. 17 {
		for c in 0 .. 12 {
			put_pixel(cur_sx + c, cur_sy + r, cur_saved[r * 12 + c])
		}
	}
	mark_dirty(cur_sx, cur_sy, cur_sx + 12, cur_sy + 17)
	cur_shown = false
}

fn cursor_show() {
	cur_sx = mouse_x
	cur_sy = mouse_y
	for r in 0 .. 17 {
		for c in 0 .. 12 {
			cur_saved[r * 12 + c] = get_pixel(cur_sx + c, cur_sy + r)
		}
	}
	for r in 0 .. 17 {
		row := cursor_shape[r]
		for c in 0 .. 12 {
			ch := row[c]
			if ch == `X` {
				put_pixel(cur_sx + c, cur_sy + r, 0x000000)
			} else if ch == `.` {
				put_pixel(cur_sx + c, cur_sy + r, 0xFFFFFF)
			}
		}
	}
	mark_dirty(cur_sx, cur_sy, cur_sx + 12, cur_sy + 17)
	cur_shown = true
}

// ---- hit testing & events ----
fn window_at(px int, py int) int {
	for i := wins.len - 1; i >= 0; i-- {
		w := wins[i]
		if in_rect(px, py, w.x, w.y, w.w, w.h) {
			return i
		}
	}
	return -1
}

fn start_app(kind AppKind, arg string) {
	menu_open = false
	open_window(kind, arg)
}

fn menu_click(idx int) {
	menu_open = false
	gui_dirty = true
	match idx {
		0 { open_window(.notepad, '') }
		1 { open_window(.files, '') }
		2 { open_window(.paint, '') }
		3 { open_window(.calc, '') }
		4 { open_window(.clock, '') }
		5 { open_window(.info, '') }
		6 { open_window(.terminal, '') }
		7 { run_chess() }
		8 { gui_quit = true }
		9 { reboot() }
		else {}
	}
}

fn icon_click(i int) {
	match i {
		0 { gui_quit = true }
		1 { open_window(.files, '') }
		2 { open_window(.notepad, '') }
		3 { open_window(.paint, '') }
		4 { open_window(.calc, '') }
		5 { open_window(.clock, '') }
		6 { open_window(.terminal, '') }
		7 { run_chess() }
		else {}
	}
}

fn mouse_down(px int, py int) {
	// dialog is modal
	if dlg.active {
		return
	}
	if menu_open {
		x, y, w, h := menu_rect()
		if in_rect(px, py, x, y, w, h) {
			menu_click((py - y - 3) / 20)
			return
		}
		menu_open = false
		gui_dirty = true
		if py >= scr_h - task_h {
			return
		}
	}
	// taskbar
	if py >= scr_h - task_h {
		if in_rect(px, py, 4, scr_h - task_h + 3, 56, task_h - 6) {
			menu_open = !menu_open
			gui_dirty = true
			return
		}
		mut x := 68
		for i in 0 .. wins.len {
			if x + 104 > scr_w - 70 {
				break
			}
			if in_rect(px, py, x, scr_h - task_h + 3, 104, task_h - 6) {
				raise_window(i)
				gui_dirty = true
				return
			}
			x += 108
		}
		return
	}
	i := window_at(px, py)
	if i >= 0 {
		raise_window(i)
		gui_dirty = true
		wi := wins.len - 1
		w := wins[wi]
		if in_rect(px, py, w.x + w.w - 20, w.y + 4, 16, 14) {
			close_window(wi)
			return
		}
		if py < w.y + title_h + 3 {
			drag_win = wi
			drag_dx = px - w.x
			drag_dy = py - w.y
			return
		}
		app_mouse_down(wi, px, py)
		return
	}
	// desktop icons
	for k in 0 .. icon_names.len {
		x, y := icon_pos(k)
		if in_rect(px, py, x, y, 48, 52) {
			if last_icon == k && tick_count - last_icon_click < 50 {
				icon_click(k)
				last_icon = -1
			} else {
				last_icon = k
				last_icon_click = tick_count
			}
			return
		}
	}
}

fn mouse_move_ev(px int, py int) {
	if drag_win >= 0 && drag_win < wins.len {
		wins[drag_win].x = px - drag_dx
		wins[drag_win].y = py - drag_dy
		if wins[drag_win].y < 0 {
			wins[drag_win].y = 0
		}
		gui_dirty = true
		return
	}
	if prev_btn & 1 != 0 && wins.len > 0 {
		app_mouse_drag(wins.len - 1, px, py)
	}
}

fn mouse_up_ev(px int, py int) {
	drag_win = -1
	if wins.len > 0 {
		app_mouse_up(wins.len - 1, px, py)
	}
}

fn dialog_key(k int) {
	if k == 27 {
		dlg.active = false
		gui_dirty = true
		return
	}
	if k == 13 || k == 10 {
		dialog_accept()
		return
	}
	if k == 8 {
		if dlg.text.len > 0 {
			dlg.text = dlg.text[..dlg.text.len - 1]
		}
		gui_dirty = true
		return
	}
	if k >= 32 && k < 127 {
		dlg.text += u8(k).ascii_str()
		gui_dirty = true
	}
}

fn handle_key(k int) {
	if dlg.active {
		dialog_key(k)
		return
	}
	if menu_open && k == 27 {
		menu_open = false
		gui_dirty = true
		return
	}
	if wins.len > 0 {
		app_key(wins.len - 1, k)
	}
}

// The chess game is written in BASIC and takes the whole screen.
fn run_chess() {
	cursor_hide()
	fill_rect(0, 0, scr_w, scr_h, 0)
	con.clear()
	console_flush()
	run_file('/SAMPLES/CHESS.BAS')
	mouse_overlay = false
	kbd_flush()
	gui_dirty = true
}

// Run a program full-screen (ELF image or BASIC source), then come back.
pub fn gui_run_fullscreen(name string) {
	cursor_hide()
	fill_rect(0, 0, scr_w, scr_h, 0)
	con.clear()
	console_flush()
	run_file(name)
	kprint('\n[Press any key to return to the desktop]')
	console_flush()
	kbd_flush()
	kbd_wait()
	kbd_flush()
	gui_dirty = true
}

pub fn gui_main() {
	if !gfx_ok {
		return
	}
	gui_quit = false
	menu_open = false
	dlg.active = false
	drag_win = -1
	if wins.len == 0 {
		open_window(.files, '')
	}
	gui_dirty = true
	icons_load()
	prev_btn = mouse_btn
	last_sec = -1
	for !gui_quit {
		// keyboard
		for kbd_pending() {
			k := kbd_getc()
			if k >= 0 {
				handle_key(k)
			}
		}
		// mouse
		if mouse_moved || mouse_btn != prev_btn {
			mouse_moved = false
			nb := mouse_btn
			if (nb & 2) != 0 && (prev_btn & 2) == 0 {
				icon_ask(mouse_x, mouse_y)
			}
			if (nb & 1) != 0 && (prev_btn & 1) == 0 {
				mouse_down(mouse_x, mouse_y)
				prev_btn = nb
			} else if (nb & 1) == 0 && (prev_btn & 1) != 0 {
				prev_btn = nb
				mouse_up_ev(mouse_x, mouse_y)
			} else {
				prev_btn = nb
				mouse_move_ev(mouse_x, mouse_y)
			}
		}
		// clock tick
		t := rtc_now()
		if t.sec != last_sec {
			last_sec = t.sec
			gui_dirty = true
		}
		if gui_dirty {
			gui_dirty = false
			cursor_hide()
			redraw_all()
			cursor_show()
			present()
		} else if cur_sx != mouse_x || cur_sy != mouse_y {
			cursor_hide()
			cursor_show()
			present()
		}
		hlt()
	}
	cursor_hide()
	// back to the text console
	con.cx = 0
	con.cy = 0
	con.clear()
	console_flush()
}
