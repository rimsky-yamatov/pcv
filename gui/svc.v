// The desktop's view of the kernel: thin wrappers over the call stubs that
// entry.asm generates from kernel/svc.v. The names and signatures are the
// ones the kernel used to have, so the rest of the desktop did not change.

// ---- the call stubs (see kernel/svc.v for what each one does) ----
fn C.svc_fill_rect(x int, y int, w int, h int, c u32)
fn C.svc_hline(x int, y int, w int, c u32)
fn C.svc_vline(x int, y int, h int, c u32)
fn C.svc_rect(x int, y int, w int, h int, c u32)
fn C.svc_line(x0 int, y0 int, x1 int, y1 int, c u32)
fn C.svc_circle(cx int, cy int, r int, c u32)
fn C.svc_put_pixel(x int, y int, c u32)
fn C.svc_get_pixel(x int, y int) u32
fn C.svc_draw_char(x int, y int, ch int, fg u32, bg u32, opaque int)
fn C.svc_draw_text(x int, y int, p voidptr, n int, fg u32, bg u32, opaque int)
fn C.svc_present()
fn C.svc_cursor_show()
fn C.svc_cursor_hide()
fn C.svc_cursor_forget()
fn C.svc_mouse(out &int)
fn C.svc_kbd_pending() int
fn C.svc_kbd_getc() int
fn C.svc_kbd_wait() int
fn C.svc_kbd_flush()
fn C.svc_kbd_ctrl() int
fn C.svc_hlt()
fn C.svc_ticks() u32
fn C.svc_rtc(out &int)
fn C.svc_fs_stat(p voidptr, n int, out &RawEnt) int
fn C.svc_fs_list(p voidptr, n int, buf &RawEnt, max int) int
fn C.svc_fs_read(p voidptr, n int, buf voidptr, max int) int
fn C.svc_fs_write(p voidptr, n int, data voidptr, dlen int) int
fn C.svc_fs_delete(p voidptr, n int) int
fn C.svc_fs_mkdir(p voidptr, n int) int
fn C.svc_fs_rename(p voidptr, n int, q voidptr, m int) int
fn C.svc_fs_chdir(p voidptr, n int) int
fn C.svc_fs_cwd(buf voidptr, max int) int
fn C.svc_fat_free() u32
fn C.svc_fat_total() u32
fn C.svc_run(p voidptr, n int, wait int)
fn C.svc_find_program(p voidptr, n int, buf voidptr, max int) int
fn C.svc_heap(out &u64)
fn C.svc_reboot()
fn C.svc_fmt_num(x f64, buf voidptr, max int) int
fn C.svc_parse_num(p voidptr, n int, out &f64) int
fn C.svc_puts(p voidptr, n int)
fn C.svc_uptime_ms() u32
fn C.svc_blit(x int, y int, w int, h int, src &u32)
fn C.kx87_sin(x f64) f64
fn C.kx87_cos(x f64) f64
fn C.kx87_sqrt(x f64) f64

// ---- constants shared with the kernel (gfx.v, kbd.v, fatdir.v) ----
pub const scr_w = 640
pub const scr_h = 480
pub const palette = [u32(0x000000), 0x0000FF, 0xFF0000, 0xFF00FF, 0x00FF00, 0x00FFFF, 0xFFFF00,
	0xFFFFFF, 0x808080, 0x000080, 0x800000, 0x800080, 0x008000, 0x008080, 0x808000, 0xC0C0C0]
pub const key_up = 0x101
pub const key_down = 0x102
pub const key_left = 0x103
pub const key_right = 0x104
pub const key_home = 0x105
pub const key_end = 0x106
pub const key_pgup = 0x107
pub const key_pgdn = 0x108
pub const key_ins = 0x109
pub const key_del = 0x10A
pub const key_esc = 27
pub const key_f1 = 0x110 // f1..f10 = 0x110..0x119
const attr_dir = 0x10

pub struct DateTime {
pub:
	year  int
	month int
	day   int
	hour  int
	min   int
	sec   int
}

pub struct DirEnt {
pub mut:
	name    string // "NAME.EXT"
	attr    u8
	cluster u16
	size    u32
	wdate   u16
	wtime   u16
}

pub fn (e &DirEnt) is_dir() bool {
	return (e.attr & attr_dir) != 0
}

// Same layout as RawEnt in kernel/svc.v
pub struct RawEnt {
pub mut:
	name    [16]u8
	attr    u32
	cluster u32
	size    u32
	wdate   u32
	wtime   u32
}

// ---- drawing ----
pub fn fill_rect(x int, y int, w int, h int, c u32) {
	C.svc_fill_rect(x, y, w, h, c)
}

pub fn hline(x int, y int, w int, c u32) {
	C.svc_hline(x, y, w, c)
}

pub fn vline(x int, y int, h int, c u32) {
	C.svc_vline(x, y, h, c)
}

pub fn rect(x int, y int, w int, h int, c u32) {
	C.svc_rect(x, y, w, h, c)
}

pub fn line(x0 int, y0 int, x1 int, y1 int, c u32) {
	C.svc_line(x0, y0, x1, y1, c)
}

pub fn circle(cx int, cy int, r int, c u32) {
	C.svc_circle(cx, cy, r, c)
}

pub fn put_pixel(x int, y int, c u32) {
	C.svc_put_pixel(x, y, c)
}

pub fn get_pixel(x int, y int) u32 {
	return C.svc_get_pixel(x, y)
}

pub fn draw_char(x int, y int, ch u8, fg u32, bg u32, opaque bool) {
	C.svc_draw_char(x, y, int(ch), fg, bg, if opaque { 1 } else { 0 })
}

pub fn draw_text(x int, y int, s string, fg u32, bg u32, opaque bool) {
	C.svc_draw_text(x, y, s.str, s.len, fg, bg, if opaque { 1 } else { 0 })
}

pub fn blit(x int, y int, w int, h int, src &u32) {
	C.svc_blit(x, y, w, h, src)
}

pub fn present() {
	C.svc_present()
}

// the pointer is drawn and removed by the kernel; cur_sx/cur_sy are where we left it
__global cur_sx int
__global cur_sy int

fn cursor_show() {
	cur_sx = mouse_x
	cur_sy = mouse_y
	C.svc_cursor_show()
}

fn cursor_hide() {
	C.svc_cursor_hide()
}

fn cursor_forget() {
	C.svc_cursor_forget()
}

// ---- input ----
__global mouse_x int
__global mouse_y int
__global mouse_btn int // bit0 left, bit1 right, bit2 middle
__global mouse_moved bool

// Read the pointer once per pass through the event loop.
fn poll_mouse() {
	mut m := [4]int{}
	C.svc_mouse(&m[0])
	mouse_x = m[0]
	mouse_y = m[1]
	mouse_btn = m[2]
	if m[3] != 0 {
		mouse_moved = true
	}
}

pub fn kbd_pending() bool {
	return C.svc_kbd_pending() != 0
}

pub fn kbd_getc() int {
	return C.svc_kbd_getc()
}

pub fn kbd_wait() int {
	return C.svc_kbd_wait()
}

fn kbd_flush() {
	C.svc_kbd_flush()
}

pub fn kbd_ctrl() bool {
	return C.svc_kbd_ctrl() != 0
}

fn hlt() {
	C.svc_hlt()
}

fn uptime_ms() u32 {
	return C.svc_uptime_ms()
}

fn ticks() u32 {
	return C.svc_ticks()
}

pub fn rtc_now() DateTime {
	mut t := [6]int{}
	C.svc_rtc(&t[0])
	return DateTime{
		year: t[0]
		month: t[1]
		day: t[2]
		hour: t[3]
		min: t[4]
		sec: t[5]
	}
}

// ---- files ----
fn ent_of(r &RawEnt) DirEnt {
	mut n := 0
	for n < 16 && r.name[n] != 0 {
		n++
	}
	return DirEnt{
		name: unsafe { tos(&r.name[0], n) }.clone()
		attr: u8(r.attr)
		cluster: u16(r.cluster)
		size: r.size
		wdate: u16(r.wdate)
		wtime: u16(r.wtime)
	}
}

pub fn fs_stat(path string) ?DirEnt {
	mut r := RawEnt{}
	if C.svc_fs_stat(path.str, path.len, &r) == 0 {
		return none
	}
	return ent_of(&r)
}

pub fn fs_exists(path string) bool {
	return C.svc_fs_stat(path.str, path.len, &RawEnt{}) != 0
}

pub fn fs_list(path string) ?[]DirEnt {
	mut buf := []RawEnt{len: 1024}
	n := C.svc_fs_list(path.str, path.len, buf.data, buf.len)
	if n < 0 {
		return none
	}
	mut out := []DirEnt{cap: n}
	for i in 0 .. n {
		out << ent_of(unsafe { &buf[i] })
	}
	return out
}

pub fn fs_read_file(path string) ?[]u8 {
	size := C.svc_fs_read(path.str, path.len, unsafe { nil }, 0)
	if size < 0 {
		return none
	}
	mut data := []u8{len: size}
	if size > 0 {
		C.svc_fs_read(path.str, path.len, data.data, size)
	}
	return data
}

pub fn fs_write_file(path string, data []u8) bool {
	return C.svc_fs_write(path.str, path.len, data.data, data.len) != 0
}

pub fn fs_delete(path string) bool {
	return C.svc_fs_delete(path.str, path.len) != 0
}

pub fn fs_mkdir(path string) bool {
	return C.svc_fs_mkdir(path.str, path.len) != 0
}

pub fn fs_rename(old_path string, new_path string) bool {
	return C.svc_fs_rename(old_path.str, old_path.len, new_path.str, new_path.len) != 0
}

pub fn fs_chdir(path string) bool {
	return C.svc_fs_chdir(path.str, path.len) != 0
}

fn fs_cwd() string {
	mut buf := [256]u8{}
	n := C.svc_fs_cwd(&buf[0], 256)
	return unsafe { tos(&buf[0], n) }.clone()
}

pub fn fat_free_bytes() u32 {
	return C.svc_fat_free()
}

pub fn fat_total_bytes() u32 {
	return C.svc_fat_total()
}

// ---- system ----
fn reboot() {
	C.svc_reboot()
}

fn heap_used() u64 {
	mut m := [2]u64{}
	C.svc_heap(&m[0])
	return m[0]
}

fn heap_total() u64 {
	mut m := [2]u64{}
	C.svc_heap(&m[0])
	return m[1]
}

fn heap_free() u64 {
	return heap_total() - heap_used()
}

fn find_program(word string) ?string {
	mut buf := [128]u8{}
	n := C.svc_find_program(word.str, word.len, &buf[0], 128)
	if n == 0 {
		return none
	}
	return unsafe { tos(&buf[0], n) }.clone()
}

fn fmt_num(x f64) string {
	mut buf := [64]u8{}
	n := C.svc_fmt_num(x, &buf[0], 64)
	return unsafe { tos(&buf[0], n) }.clone()
}

fn parse_num(s string) (f64, int) {
	mut v := f64(0)
	used := C.svc_parse_num(s.str, s.len, &v)
	return v, used
}

// ---- small helpers the kernel has too ----
fn str_upper(s string) string {
	mut b := []u8{len: s.len}
	for i in 0 .. s.len {
		c := s[i]
		b[i] = if c >= `a` && c <= `z` { c - 32 } else { c }
	}
	return b.bytestr()
}

fn has_ext(name string, ext string) bool {
	return name.len >= ext.len && str_upper(name[name.len - ext.len..]) == ext
}

fn pad2(n int) string {
	return if n < 10 { '0${n}' } else { '${n}' }
}

fn rd16(b []u8, off int) u16 {
	return u16(b[off]) | u16(b[off + 1]) << 8
}

fn rd32(b []u8, off int) u32 {
	return u32(b[off]) | u32(b[off + 1]) << 8 | u32(b[off + 2]) << 16 | u32(b[off + 3]) << 24
}

fn wr16(mut b []u8, off int, v u16) {
	b[off] = u8(v)
	b[off + 1] = u8(v >> 8)
}

fn wr32(mut b []u8, off int, v u32) {
	b[off] = u8(v)
	b[off + 1] = u8(v >> 8)
	b[off + 2] = u8(v >> 16)
	b[off + 3] = u8(v >> 24)
}

fn split_path(path string) (bool, []string) {
	mut abs := false
	mut parts := []string{}
	mut cur := ''
	for i in 0 .. path.len {
		c := path[i]
		if i == 0 && (c == `/` || c == `\\`) {
			abs = true
			continue
		}
		if c == `/` || c == `\\` {
			if cur.len > 0 {
				parts << cur
			}
			cur = ''
		} else {
			cur += u8(c).ascii_str()
		}
	}
	if cur.len > 0 {
		parts << cur
	}
	return abs, parts
}
