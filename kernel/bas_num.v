// Number <-> text conversion for BASIC (no libc printf/strtod).

fn pow10(e int) f64 {
	mut n := if e < 0 { -e } else { e }
	mut r := f64(1)
	mut b := f64(10)
	for n > 0 {
		if (n & 1) != 0 {
			r *= b
		}
		b *= b
		n >>= 1
	}
	return if e < 0 { 1.0 / r } else { r }
}

pub fn fmt_u64(v u64) string {
	if v == 0 {
		return '0'
	}
	mut buf := []u8{len: 20}
	mut i := 20
	mut x := v
	for x > 0 {
		i--
		buf[i] = u8(`0` + int(x % 10))
		x /= 10
	}
	return buf[i..].bytestr()
}

// Format a number the way BASIC prints it (up to 10 significant digits).
pub fn fmt_num(x f64) string {
	if x != x {
		return 'NaN'
	}
	if x == 0 {
		return '0'
	}
	neg := x < 0
	v := if neg { -x } else { x }
	if v > 1.7e308 {
		return if neg { '-Inf' } else { 'Inf' }
	}
	if v < 1e15 && v == C.kx87_trunc(v) {
		s := fmt_u64(u64(v))
		return if neg { '-' + s } else { s }
	}
	mut e := int(C.kx87_floor(C.kx87_log(v) / 2.302585092994046))
	mut m := v / pow10(e)
	if m >= 10 {
		m /= 10
		e++
	}
	if m < 1 {
		m *= 10
		e--
	}
	mut digits := u64(m * 1e9 + 0.5)
	if digits >= 10000000000 {
		digits /= 10
		e++
	}
	mut ds := fmt_u64(digits)
	for ds.len < 10 {
		ds = '0' + ds
	}
	// trim trailing zeros
	mut end := ds.len
	for end > 1 && ds[end - 1] == `0` {
		end--
	}
	ds = ds[..end]
	mut out := ''
	if e >= 10 || e < -5 {
		out = ds[..1]
		if ds.len > 1 {
			out += '.' + ds[1..]
		}
		out += 'E' + (if e < 0 { '-' } else { '+' })
		ae := if e < 0 { -e } else { e }
		if ae < 10 {
			out += '0'
		}
		out += fmt_u64(u64(ae))
	} else if e >= 0 {
		if ds.len <= e + 1 {
			out = ds
			for out.len < e + 1 {
				out += '0'
			}
		} else {
			out = ds[..e + 1] + '.' + ds[e + 1..]
		}
	} else {
		mut z := ''
		for _ in 0 .. (-e - 1) {
			z += '0'
		}
		out = '.' + z + ds
	}
	return if neg { '-' + out } else { out }
}

fn is_digit(c u8) bool {
	return c >= `0` && c <= `9`
}

fn hex_val(c u8) int {
	if c >= `0` && c <= `9` {
		return int(c - `0`)
	}
	if c >= `a` && c <= `f` {
		return int(c - `a`) + 10
	}
	if c >= `A` && c <= `F` {
		return int(c - `A`) + 10
	}
	return -1
}

// Parse a number at the start of s. Returns (value, bytes consumed).
// Accepts decimal, exponents, and &H / &O / &B prefixes.
pub fn parse_num(s string) (f64, int) {
	mut i := 0
	for i < s.len && (s[i] == ` ` || s[i] == `\t`) {
		i++
	}
	start := i
	mut neg := false
	if i < s.len && (s[i] == `-` || s[i] == `+`) {
		neg = s[i] == `-`
		i++
	}
	if i + 1 < s.len && s[i] == `&` {
		mut base := 0
		c := s[i + 1]
		if c == `H` || c == `h` {
			base = 16
		} else if c == `O` || c == `o` {
			base = 8
		} else if c == `B` || c == `b` {
			base = 2
		}
		if base != 0 {
			mut j := i + 2
			mut v := f64(0)
			for j < s.len {
				d := hex_val(s[j])
				if d < 0 || d >= base {
					break
				}
				v = v * f64(base) + f64(d)
				j++
			}
			if j > i + 2 {
				return if neg { -v } else { v }, j
			}
		}
	}
	mut v := f64(0)
	mut any := false
	for i < s.len && is_digit(s[i]) {
		v = v * 10 + f64(s[i] - `0`)
		i++
		any = true
	}
	if i < s.len && s[i] == `.` {
		i++
		mut scale := f64(0.1)
		for i < s.len && is_digit(s[i]) {
			v += f64(s[i] - `0`) * scale
			scale /= 10
			i++
			any = true
		}
	}
	if !any {
		return 0, 0
	}
	if i < s.len && (s[i] == `E` || s[i] == `e` || s[i] == `D` || s[i] == `d`) {
		mut j := i + 1
		mut eneg := false
		if j < s.len && (s[j] == `-` || s[j] == `+`) {
			eneg = s[j] == `-`
			j++
		}
		if j < s.len && is_digit(s[j]) {
			mut ev := 0
			for j < s.len && is_digit(s[j]) {
				ev = ev * 10 + int(s[j] - `0`)
				j++
			}
			v = v * pow10(if eneg { -ev } else { ev })
			i = j
		}
	}
	_ = start
	return if neg { -v } else { v }, i
}

pub fn hex_str(v u32) string {
	if v == 0 {
		return '0'
	}
	digits := '0123456789ABCDEF'
	mut buf := []u8{len: 8}
	mut i := 8
	mut x := v
	for x > 0 {
		i--
		buf[i] = digits[int(x & 15)]
		x >>= 4
	}
	return buf[i..].bytestr()
}

pub fn oct_str(v u32) string {
	if v == 0 {
		return '0'
	}
	mut buf := []u8{len: 11}
	mut i := 11
	mut x := v
	for x > 0 {
		i--
		buf[i] = u8(`0` + int(x & 7))
		x >>= 3
	}
	return buf[i..].bytestr()
}
