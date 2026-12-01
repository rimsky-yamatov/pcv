// Runtime library for compiled programs.
//
// Compiled code calls these through a table of function pointers at
// rt_table_addr (call [rt_table_addr + index*8]) using the System V AMD64
// calling convention. Strings are pointers to [len u32][bytes...] blocks;
// a null pointer is the empty string.

pub const rt_print_str = 0
pub const rt_print_num = 1
pub const rt_print_nl = 2

fn rt_set(idx int, f voidptr) {
	poke64(rt_table_addr + u64(idx) * 8, u64(f))
}

pub fn rt_init() {
	rt_set(rt_print_str, voidptr(rtf_print_str))
	rt_set(rt_print_num, voidptr(rtf_print_num))
	rt_set(rt_print_nl, voidptr(rtf_print_nl))
}

// ---- string blocks ----
fn bs_len(p u64) int {
	if p == 0 {
		return 0
	}
	return int(peek32(p))
}

fn bs_string(p u64) string {
	n := bs_len(p)
	if n == 0 {
		return ''
	}
	return unsafe { tos(&u8(p + 4), n) }
}

// ---- console output (channel 0 = screen) ----
fn out_write(s string) {
	kprint(s)
}

fn rtf_print_str(p u64) {
	out_write(bs_string(p))
}

fn rtf_print_num(x f64) {
	s := fmt_num(x)
	out_write(if x >= 0 { ' ' + s + ' ' } else { s + ' ' })
}

fn rtf_print_nl() {
	out_write('\n')
}
