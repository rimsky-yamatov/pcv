// Kernel services for system programs.
//
// The desktop is an ordinary ELF (/SYSTEM/GUI.ELF, linked above the user
// programs) and reaches the kernel only through this table of functions at a
// fixed address. Every function takes and returns plain integers and
// pointers, so the ABI is the C one and a program in any language can use it.
//
// The order of the svc_put lines IS the interface: the desktop's call stubs
// are generated from the "//svc name" markers in this file (see the Makefile),
// so a new service goes at the END of the list.

const svc_addr = u64(0x2F8000) // below the runtime table, above the page tables

__global svc_n int

// Directory entry as the desktop sees it (fixed layout, no pointers).
pub struct RawEnt {
pub mut:
	name    [16]u8 // NUL-terminated "NAME.EXT"
	attr    u32
	cluster u32
	size    u32
	wdate   u32
	wtime   u32
}

fn svc_put(f voidptr) {
	poke64(svc_addr + 8 + u64(svc_n) * 8, u64(f))
	svc_n++
}

fn svc_str(p voidptr, n int) string {
	return unsafe { tos(&u8(p), n) }.clone()
}

pub fn svc_init() {
	svc_n = 0
	// ---- drawing ----
	svc_put(voidptr(svc_fill_rect)) //svc fill_rect
	svc_put(voidptr(svc_hline)) //svc hline
	svc_put(voidptr(svc_vline)) //svc vline
	svc_put(voidptr(svc_rect)) //svc rect
	svc_put(voidptr(svc_line)) //svc line
	svc_put(voidptr(svc_circle)) //svc circle
	svc_put(voidptr(svc_put_pixel)) //svc put_pixel
	svc_put(voidptr(svc_get_pixel)) //svc get_pixel
	svc_put(voidptr(svc_draw_char)) //svc draw_char
	svc_put(voidptr(svc_draw_text)) //svc draw_text
	svc_put(voidptr(svc_present)) //svc present
	svc_put(voidptr(svc_cursor_show)) //svc cursor_show
	svc_put(voidptr(svc_cursor_hide)) //svc cursor_hide
	svc_put(voidptr(svc_cursor_forget)) //svc cursor_forget
	// ---- input and time ----
	svc_put(voidptr(svc_mouse)) //svc mouse
	svc_put(voidptr(svc_kbd_pending)) //svc kbd_pending
	svc_put(voidptr(svc_kbd_getc)) //svc kbd_getc
	svc_put(voidptr(svc_kbd_wait)) //svc kbd_wait
	svc_put(voidptr(svc_kbd_flush)) //svc kbd_flush
	svc_put(voidptr(svc_kbd_ctrl)) //svc kbd_ctrl
	svc_put(voidptr(svc_hlt)) //svc hlt
	svc_put(voidptr(svc_ticks)) //svc ticks
	svc_put(voidptr(svc_rtc)) //svc rtc
	// ---- files ----
	svc_put(voidptr(svc_fs_stat)) //svc fs_stat
	svc_put(voidptr(svc_fs_list)) //svc fs_list
	svc_put(voidptr(svc_fs_read)) //svc fs_read
	svc_put(voidptr(svc_fs_write)) //svc fs_write
	svc_put(voidptr(svc_fs_delete)) //svc fs_delete
	svc_put(voidptr(svc_fs_mkdir)) //svc fs_mkdir
	svc_put(voidptr(svc_fs_rename)) //svc fs_rename
	svc_put(voidptr(svc_fs_chdir)) //svc fs_chdir
	svc_put(voidptr(svc_fs_cwd)) //svc fs_cwd
	svc_put(voidptr(svc_fat_free)) //svc fat_free
	svc_put(voidptr(svc_fat_total)) //svc fat_total
	// ---- system ----
	svc_put(voidptr(svc_run)) //svc run
	svc_put(voidptr(svc_find_program)) //svc find_program
	svc_put(voidptr(svc_heap)) //svc heap
	svc_put(voidptr(svc_reboot)) //svc reboot
	svc_put(voidptr(svc_fmt_num)) //svc fmt_num
	svc_put(voidptr(svc_parse_num)) //svc parse_num
	svc_put(voidptr(svc_puts)) //svc puts
	// ---- C library hooks for the program's own runtime ----
	svc_put(voidptr(k_malloc)) //svc malloc
	svc_put(voidptr(k_calloc)) //svc calloc
	svc_put(voidptr(k_realloc)) //svc realloc
	svc_put(voidptr(k_free)) //svc free
	svc_put(voidptr(k_fwrite)) //svc fwrite
	svc_put(voidptr(svc_exit)) //svc exit
	// ---- added later ----
	svc_put(voidptr(svc_blit)) //svc blit
	svc_put(voidptr(svc_uptime_ms)) //svc uptime_ms
	poke64(svc_addr, u64(svc_n))
}

// ---- drawing ----
fn svc_fill_rect(x int, y int, w int, h int, c u32) {
	fill_rect(x, y, w, h, c)
}

fn svc_hline(x int, y int, w int, c u32) {
	hline(x, y, w, c)
}

fn svc_vline(x int, y int, h int, c u32) {
	vline(x, y, h, c)
}

fn svc_rect(x int, y int, w int, h int, c u32) {
	rect(x, y, w, h, c)
}

fn svc_line(x0 int, y0 int, x1 int, y1 int, c u32) {
	line(x0, y0, x1, y1, c)
}

fn svc_circle(cx int, cy int, r int, c u32) {
	circle(cx, cy, r, c)
}

fn svc_put_pixel(x int, y int, c u32) {
	put_pixel(x, y, c)
}

fn svc_get_pixel(x int, y int) u32 {
	return get_pixel(x, y)
}

fn svc_draw_char(x int, y int, ch int, fg u32, bg u32, opaque int) {
	draw_char(x, y, u8(ch), fg, bg, opaque != 0)
}

fn svc_draw_text(x int, y int, p voidptr, n int, fg u32, bg u32, opaque int) {
	draw_text(x, y, unsafe { tos(&u8(p), n) }, fg, bg, opaque != 0)
}

fn svc_blit(x int, y int, w int, h int, src &u32) {
	blit(x, y, w, h, src)
}

fn svc_present() {
	present()
}

fn svc_cursor_show() {
	cursor_show()
}

fn svc_cursor_hide() {
	cursor_hide()
}

fn svc_cursor_forget() {
	cursor_forget()
}

// ---- input and time ----
// out[0..3] = x, y, buttons, moved-since-last-call (cleared by this call)
fn svc_mouse(out &int) {
	unsafe {
		out[0] = mouse_x
		out[1] = mouse_y
		out[2] = mouse_btn
		out[3] = if mouse_moved { 1 } else { 0 }
	}
	mouse_moved = false
}

fn svc_kbd_pending() int {
	return if kbd_pending() { 1 } else { 0 }
}

fn svc_kbd_getc() int {
	return kbd_getc()
}

fn svc_kbd_wait() int {
	return kbd_wait()
}

fn svc_kbd_flush() {
	kbd_flush()
}

fn svc_kbd_ctrl() int {
	return if kbd_ctrl() { 1 } else { 0 }
}

fn svc_hlt() {
	hlt()
}

fn svc_uptime_ms() u32 {
	return uptime_ms()
}

fn svc_ticks() u32 {
	return tick_count
}

// out[0..5] = year, month, day, hour, minute, second
fn svc_rtc(out &int) {
	t := rtc_now()
	unsafe {
		out[0] = t.year
		out[1] = t.month
		out[2] = t.day
		out[3] = t.hour
		out[4] = t.min
		out[5] = t.sec
	}
}

// ---- files ----
fn raw_ent(e DirEnt, out &RawEnt) {
	unsafe {
		for i in 0 .. 16 {
			out.name[i] = if i < e.name.len && i < 15 { e.name[i] } else { u8(0) }
		}
		out.attr = u32(e.attr)
		out.cluster = u32(e.cluster)
		out.size = e.size
		out.wdate = u32(e.wdate)
		out.wtime = u32(e.wtime)
	}
}

fn svc_fs_stat(p voidptr, n int, out &RawEnt) int {
	e := fs_stat(svc_str(p, n)) or { return 0 }
	raw_ent(e, out)
	return 1
}

// Fills buf (room for max entries); returns the count, or -1 if not a directory.
fn svc_fs_list(p voidptr, n int, buf &RawEnt, max int) int {
	list := fs_list(svc_str(p, n)) or { return -1 }
	mut k := 0
	for e in list {
		if k >= max {
			break
		}
		unsafe { raw_ent(e, &buf[k]) }
		k++
	}
	return k
}

// Copies the file into buf (at most max bytes); returns its size, or -1.
fn svc_fs_read(p voidptr, n int, buf voidptr, max int) int {
	data := fs_read_file(svc_str(p, n)) or { return -1 }
	m := if data.len < max { data.len } else { max }
	if m > 0 {
		unsafe { C.memcpy(buf, data.data, u64(m)) }
	}
	return data.len
}

fn svc_fs_write(p voidptr, n int, data voidptr, dlen int) int {
	mut b := []u8{len: dlen}
	if dlen > 0 {
		unsafe { C.memcpy(b.data, data, u64(dlen)) }
	}
	return if fs_write_file(svc_str(p, n), b) { 1 } else { 0 }
}

fn svc_fs_delete(p voidptr, n int) int {
	return if fs_delete(svc_str(p, n)) { 1 } else { 0 }
}

fn svc_fs_mkdir(p voidptr, n int) int {
	return if fs_mkdir(svc_str(p, n)) { 1 } else { 0 }
}

fn svc_fs_rename(p voidptr, n int, q voidptr, m int) int {
	return if fs_rename(svc_str(p, n), svc_str(q, m)) { 1 } else { 0 }
}

fn svc_fs_chdir(p voidptr, n int) int {
	return if fs_chdir(svc_str(p, n)) { 1 } else { 0 }
}

// Current directory into buf; returns its length.
fn svc_fs_cwd(buf voidptr, max int) int {
	m := if fs_cwd_path.len < max { fs_cwd_path.len } else { max }
	if m > 0 {
		unsafe { C.memcpy(buf, fs_cwd_path.str, u64(m)) }
	}
	return m
}

fn svc_fat_free() u32 {
	return fat_free_bytes()
}

fn svc_fat_total() u32 {
	return fat_total_bytes()
}

// ---- system ----
// Run a program (BASIC source or ELF) with the whole screen, then come back.
// With wait != 0 the program's output stays up until a key is pressed.
fn svc_run(p voidptr, n int, wait int) {
	name := svc_str(p, n)
	cursor_hide()
	fill_rect(0, 0, scr_w, scr_h, 0)
	con.clear()
	console_flush()
	run_file(name)
	if wait != 0 {
		kprint('\n[Press any key to return to the desktop]')
		console_flush()
		kbd_flush()
		kbd_wait()
	}
	mouse_overlay = false
	kbd_flush()
}

// Program that a bare word at the prompt would start; path into buf, returns
// its length, or 0.
fn svc_find_program(p voidptr, n int, buf voidptr, max int) int {
	path := find_program(svc_str(p, n)) or { return 0 }
	m := if path.len < max { path.len } else { max }
	unsafe { C.memcpy(buf, path.str, u64(m)) }
	return m
}

// out[0] = bytes in use, out[1] = total
fn svc_heap(out &u64) {
	unsafe {
		out[0] = heap_used()
		out[1] = heap_total()
	}
}

fn svc_reboot() {
	reboot()
}

// Number as BASIC prints it; returns the length written to buf.
fn svc_fmt_num(x f64, buf voidptr, max int) int {
	s := fmt_num(x)
	m := if s.len < max { s.len } else { max }
	unsafe { C.memcpy(buf, s.str, u64(m)) }
	return m
}

// Parses a number at the start of the text; returns the characters used and
// stores the value in *out.
fn svc_parse_num(p voidptr, n int, out &f64) int {
	v, used := parse_num(svc_str(p, n))
	unsafe {
		*out = v
	}
	return used
}

fn svc_puts(p voidptr, n int) {
	serial_write(unsafe { &u8(p) }, n)
}

fn svc_exit(code int) {
	elf_abort(code)
}

// ---- starting the desktop ----
pub fn gui_launch() {
	if !gfx_ok {
		kprint('no graphics mode\n')
		return
	}
	img := fs_read_file('/SYSTEM/GUI.ELF') or {
		kprint('/SYSTEM/GUI.ELF not found\n')
		return
	}
	code := elf_exec_system(img) or {
		kprint('GUI.ELF: ${err}\n')
		return
	}
	cursor_hide()
	mouse_overlay = false
	con.cx = 0
	con.cy = 0
	con.clear()
	console_flush()
	if code != 0 {
		kprint('GUI exited with code ${code}\n')
	}
}
