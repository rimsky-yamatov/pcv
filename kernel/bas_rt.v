// BASIC runtime: strings, maths, arrays, DATA. Called from compiled code.
// Strings are [len u32][bytes...][0] blocks; null means "". Temporaries live
// in a bump arena reset after every statement; variables own heap copies.

const temp_size = 1 << 20

__global temp_base u64
__global temp_pos u64
__global rnd_state u64 = 0x2545F4914F6CDD1D
__global rnd_last f64

pub fn rt_runtime_init() {
	temp_base = u64(heap_alloc(u64(temp_size)))
	temp_pos = 0
}

fn bs_len(p u64) int {
	if p == 0 {
		return 0
	}
	return int(peek32(p))
}

fn bs_ptr(p u64) &u8 {
	return unsafe { &u8(p + 4) }
}

fn bs_string(p u64) string {
	n := bs_len(p)
	if n == 0 {
		return ''
	}
	return unsafe { tos(&u8(p + 4), n) }
}

fn temp_alloc(n int) u64 {
	need := u64(n + 5 + 7) & ~u64(7)
	if temp_pos + need > u64(temp_size) {
		rt_fail('String space overflow')
		return 0
	}
	p := temp_base + temp_pos
	temp_pos += need
	poke32(p, u32(n))
	poke8(p + 4 + u64(n), 0)
	return p
}

fn temp_from_bytes(p &u8, n int) u64 {
	if n <= 0 {
		return 0
	}
	r := temp_alloc(n)
	unsafe { C.memcpy(voidptr(r + 4), voidptr(p), u64(n)) }
	return r
}

fn temp_str(s string) u64 {
	return temp_from_bytes(s.str, s.len)
}

fn rtf_treset() {
	temp_pos = 0
}

fn rtf_sassign(slot u64, src u64) {
	old := peek64(slot)
	n := bs_len(src)
	mut np := u64(0)
	if n > 0 {
		np = u64(heap_alloc(u64(n + 5)))
		if np == 0 {
			rt_fail('Out of memory')
			return
		}
		unsafe { C.memcpy(voidptr(np), voidptr(src), u64(n + 5)) }
	}
	poke64(slot, np)
	if old != 0 {
		heap_free(voidptr(old))
	}
}

fn rtf_cat(a u64, b u64) u64 {
	la := bs_len(a)
	lb := bs_len(b)
	if la + lb > 65535 {
		rt_fail('String too long')
		return 0
	}
	if lb == 0 {
		return a
	}
	if la == 0 {
		return b
	}
	r := temp_alloc(la + lb)
	unsafe {
		C.memcpy(voidptr(r + 4), voidptr(a + 4), u64(la))
		C.memcpy(voidptr(r + 4 + u64(la)), voidptr(b + 4), u64(lb))
	}
	return r
}

fn rtf_scmp(a u64, b u64) int {
	la := bs_len(a)
	lb := bs_len(b)
	n := if la < lb { la } else { lb }
	for i in 0 .. n {
		ca := peek8(a + 4 + u64(i))
		cb := peek8(b + 4 + u64(i))
		if ca != cb {
			return if ca < cb { -1 } else { 1 }
		}
	}
	if la == lb {
		return 0
	}
	return if la < lb { -1 } else { 1 }
}

// ---- numeric functions ----
fn rtf_pow(x f64, y f64) f64 {
	if y == 0 {
		return 1
	}
	if x == 0 {
		if y < 0 {
			rt_fail('Division by zero')
		}
		return 0
	}
	if x > 0 {
		return C.kx87_pow(x, y)
	}
	t := C.kx87_trunc(y)
	if t != y {
		rt_fail('Illegal function call')
		return 0
	}
	r := C.kx87_pow(-x, y)
	n := i64(y)
	return if (n & 1) != 0 { -r } else { r }
}

fn rtf_mod(a f64, b f64) f64 {
	ia := i64(a)
	ib := i64(b)
	if ib == 0 {
		rt_fail('Division by zero')
		return 0
	}
	return f64(ia % ib)
}

fn rtf_idiv(a f64, b f64) f64 {
	ia := i64(a)
	ib := i64(b)
	if ib == 0 {
		rt_fail('Division by zero')
		return 0
	}
	return f64(ia / ib)
}

fn rtf_int(x f64) f64 {
	return C.kx87_floor(x)
}

fn rtf_fix(x f64) f64 {
	return C.kx87_trunc(x)
}

fn rtf_sgn(x f64) f64 {
	if x > 0 {
		return 1
	}
	if x < 0 {
		return -1
	}
	return 0
}

fn rtf_abs(x f64) f64 {
	return if x < 0 { -x } else { x }
}

fn rtf_sin(x f64) f64 {
	return C.kx87_sin(x)
}

fn rtf_cos(x f64) f64 {
	return C.kx87_cos(x)
}

fn rtf_tan(x f64) f64 {
	return C.kx87_tan(x)
}

fn rtf_atn(x f64) f64 {
	return C.kx87_atan(x)
}

fn rtf_exp(x f64) f64 {
	return C.kx87_exp(x)
}

fn rtf_log(x f64) f64 {
	if x <= 0 {
		rt_fail('Illegal function call')
		return 0
	}
	return C.kx87_log(x)
}

fn rnd_next() f64 {
	mut x := rnd_state
	x ^= x >> 12
	x ^= x << 25
	x ^= x >> 27
	rnd_state = x
	r := (x * u64(0x2545F4914F6CDD1D)) >> 11
	return f64(r) / 9007199254740992.0
}

fn rtf_rnd(x f64) f64 {
	if x < 0 {
		rnd_state = u64(i64(x * 1000.0)) ^ 0x9E3779B97F4A7C15
		if rnd_state == 0 {
			rnd_state = 1
		}
		rnd_last = rnd_next()
		return rnd_last
	}
	if x == 0 {
		return rnd_last
	}
	rnd_last = rnd_next()
	return rnd_last
}

fn rtf_randomize(seed f64) {
	mut s := u64(tick_count) * 2654435761
	if seed >= 0 {
		s = u64(seed * 1000.0) ^ 0xA5A5A5A5
	} else {
		now := rtc_now()
		s ^= u64(now.sec + now.min * 60 + now.hour * 3600) << 20
	}
	rnd_state = s | 1
	rnd_next()
}

// ---- string functions ----
fn rtf_len(p u64) f64 {
	return f64(bs_len(p))
}

fn rtf_asc(p u64) f64 {
	if bs_len(p) == 0 {
		rt_fail('Illegal function call')
		return 0
	}
	return f64(peek8(p + 4))
}

fn rtf_val(p u64) f64 {
	s := bs_string(p)
	v, _ := parse_num(s)
	return v
}

fn find_sub(hay string, needle string, start int) int {
	if needle.len == 0 {
		return if start <= hay.len { start + 1 } else { 0 }
	}
	mut i := start
	for i + needle.len <= hay.len {
		mut ok := true
		for j in 0 .. needle.len {
			if hay[i + j] != needle[j] {
				ok = false
				break
			}
		}
		if ok {
			return i + 1
		}
		i++
	}
	return 0
}

fn rtf_instr(a u64, b u64) f64 {
	return f64(find_sub(bs_string(a), bs_string(b), 0))
}

fn rtf_instr3(n f64, a u64, b u64) f64 {
	mut s := int(n) - 1
	if s < 0 {
		s = 0
	}
	return f64(find_sub(bs_string(a), bs_string(b), s))
}

fn rtf_chr(n f64) u64 {
	mut b := [u8(int(n) & 0xFF)]
	return temp_from_bytes(b.data, 1)
}

fn rtf_left(p u64, n f64) u64 {
	mut k := int(n)
	l := bs_len(p)
	if k < 0 {
		k = 0
	}
	if k > l {
		k = l
	}
	return temp_from_bytes(bs_ptr(p), k)
}

fn rtf_right(p u64, n f64) u64 {
	mut k := int(n)
	l := bs_len(p)
	if k < 0 {
		k = 0
	}
	if k > l {
		k = l
	}
	return temp_from_bytes(unsafe { bs_ptr(p) + (l - k) }, k)
}

fn rtf_mid(p u64, start f64, n f64) u64 {
	l := bs_len(p)
	mut s := int(start) - 1
	mut k := int(n)
	if s < 0 {
		s = 0
	}
	if s >= l || k <= 0 {
		return 0
	}
	if s + k > l {
		k = l - s
	}
	return temp_from_bytes(unsafe { bs_ptr(p) + s }, k)
}

fn rtf_mid2(p u64, start f64) u64 {
	return rtf_mid(p, start, 65535.0)
}

fn rtf_str(x f64) u64 {
	s := fmt_num(x)
	return temp_str(if x >= 0 { ' ' + s } else { s })
}

fn rtf_hex(x f64) u64 {
	return temp_str(hex_str(u32(i64(x))))
}

fn rtf_oct(x f64) u64 {
	return temp_str(oct_str(u32(i64(x))))
}

fn rtf_bin(x f64) u64 {
	mut v := u32(i64(x))
	if v == 0 {
		return temp_str('0')
	}
	mut s := ''
	for v > 0 {
		s = (if (v & 1) != 0 { '1' } else { '0' }) + s
		v >>= 1
	}
	return temp_str(s)
}

fn rtf_string(n f64, c f64) u64 {
	k := int(n)
	if k <= 0 {
		return 0
	}
	if k > 65535 {
		rt_fail('String too long')
		return 0
	}
	r := temp_alloc(k)
	unsafe { C.memset(voidptr(r + 4), int(c) & 0xFF, u64(k)) }
	return r
}

fn rtf_space(n f64) u64 {
	return rtf_string(n, 32.0)
}

fn rtf_ucase(p u64) u64 {
	n := bs_len(p)
	if n == 0 {
		return 0
	}
	r := temp_alloc(n)
	for i in 0 .. n {
		mut c := peek8(p + 4 + u64(i))
		if c >= `a` && c <= `z` {
			c -= 32
		}
		poke8(r + 4 + u64(i), c)
	}
	return r
}

fn rtf_lcase(p u64) u64 {
	n := bs_len(p)
	if n == 0 {
		return 0
	}
	r := temp_alloc(n)
	for i in 0 .. n {
		mut c := peek8(p + 4 + u64(i))
		if c >= `A` && c <= `Z` {
			c += 32
		}
		poke8(r + 4 + u64(i), c)
	}
	return r
}

fn rtf_ltrim(p u64) u64 {
	n := bs_len(p)
	mut i := 0
	for i < n && peek8(p + 4 + u64(i)) == ` ` {
		i++
	}
	return temp_from_bytes(unsafe { bs_ptr(p) + i }, n - i)
}

fn rtf_rtrim(p u64) u64 {
	mut n := bs_len(p)
	for n > 0 && peek8(p + 4 + u64(n - 1)) == ` ` {
		n--
	}
	return temp_from_bytes(bs_ptr(p), n)
}

fn rtf_timer() f64 {
	return f64(tick_count) / f64(pit_hz)
}

fn rtf_date() u64 {
	t := rtc_now()
	return temp_str('${pad2(t.month)}-${pad2(t.day)}-${t.year}')
}

fn rtf_time() u64 {
	t := rtc_now()
	return temp_str('${pad2(t.hour)}:${pad2(t.min)}:${pad2(t.sec)}')
}

fn pad2(n int) string {
	return if n < 10 { '0${n}' } else { '${n}' }
}

fn rtf_fre(x f64) f64 {
	return f64(heap_total() - heap_used())
}

// ---- arrays ----
struct BArr {
mut:
	dims   []int
	nd     []f64
	sd     []u64
	is_str bool
}

__global arrs []BArr

fn arr_free(id int) {
	if id >= arrs.len {
		return
	}
	if arrs[id].is_str {
		for p in arrs[id].sd {
			if p != 0 {
				heap_free(voidptr(p))
			}
		}
	}
	arrs[id] = BArr{}
}

pub fn arrays_clear() {
	for i in 0 .. arrs.len {
		arr_free(i)
	}
	arrs = []BArr{}
}

fn arr_ensure(id int) {
	for arrs.len <= id {
		arrs << BArr{}
	}
}

fn rtf_dim(id u64, kind u64, d1 f64, d2 f64, d3 f64) {
	arr_ensure(int(id))
	arr_free(int(id))
	mut dims := []int{}
	for d in [d1, d2, d3] {
		if d >= 0 {
			dims << int(d)
		}
	}
	mut total := 1
	for d in dims {
		total *= d + 1
		if total > 20000000 {
			rt_fail('Out of memory')
			return
		}
	}
	arrs[int(id)].dims = dims
	arrs[int(id)].is_str = kind == 1
	if kind == 1 {
		arrs[int(id)].sd = []u64{len: total}
	} else {
		arrs[int(id)].nd = []f64{len: total}
	}
}

// No allocation in here: it runs on every element access, and the kernel has
// no garbage collector.
fn arr_index(id int, is_str bool, n int, i f64, j f64, k f64) int {
	arr_ensure(id)
	if arrs[id].dims.len == 0 {
		// auto-dimension like classic BASIC: 0..10 per dimension
		rtf_dim(u64(id), if is_str { u64(1) } else { u64(0) }, 10.0, if n > 1 { 10.0 } else { -1.0 },
			if n > 2 { 10.0 } else { -1.0 })
	}
	if arrs[id].dims.len != n || arrs[id].is_str != is_str {
		rt_fail('Subscript out of range')
		return 0
	}
	mut flat := 0
	for d in 0 .. n {
		v := int(if d == 0 {
			i
		} else if d == 1 {
			j
		} else {
			k
		})
		max := arrs[id].dims[d]
		if v < 0 || v > max {
			rt_fail('Subscript out of range')
			return 0
		}
		flat = flat * (max + 1) + v
	}
	return flat
}

fn rtf_aget1(id u64, i f64) f64 {
	return arrs[int(id)].nd[arr_index(int(id), false, 1, i, 0, 0)]
}

fn rtf_aget2(id u64, i f64, j f64) f64 {
	return arrs[int(id)].nd[arr_index(int(id), false, 2, i, j, 0)]
}

fn rtf_aget3(id u64, i f64, j f64, k f64) f64 {
	return arrs[int(id)].nd[arr_index(int(id), false, 3, i, j, k)]
}

fn rtf_aset1(id u64, i f64, v f64) {
	k := arr_index(int(id), false, 1, i, 0, 0)
	arrs[int(id)].nd[k] = v
}

fn rtf_aset2(id u64, i f64, j f64, v f64) {
	k := arr_index(int(id), false, 2, i, j, 0)
	arrs[int(id)].nd[k] = v
}

fn rtf_aset3(id u64, i f64, j f64, k f64, v f64) {
	x := arr_index(int(id), false, 3, i, j, k)
	arrs[int(id)].nd[x] = v
}

fn rtf_agets1(id u64, i f64) u64 {
	return arrs[int(id)].sd[arr_index(int(id), true, 1, i, 0, 0)]
}

fn rtf_agets2(id u64, i f64, j f64) u64 {
	return arrs[int(id)].sd[arr_index(int(id), true, 2, i, j, 0)]
}

fn rtf_agets3(id u64, i f64, j f64, k f64) u64 {
	return arrs[int(id)].sd[arr_index(int(id), true, 3, i, j, k)]
}

fn astore_str(id int, flat int, src u64) {
	old := arrs[id].sd[flat]
	n := bs_len(src)
	mut np := u64(0)
	if n > 0 {
		np = u64(heap_alloc(u64(n + 5)))
		unsafe { C.memcpy(voidptr(np), voidptr(src), u64(n + 5)) }
	}
	arrs[id].sd[flat] = np
	if old != 0 {
		heap_free(voidptr(old))
	}
}

fn rtf_asets1(id u64, i f64, v u64) {
	astore_str(int(id), arr_index(int(id), true, 1, i, 0, 0), v)
}

fn rtf_asets2(id u64, i f64, j f64, v u64) {
	astore_str(int(id), arr_index(int(id), true, 2, i, j, 0), v)
}

fn rtf_asets3(id u64, i f64, j f64, k f64, v u64) {
	astore_str(int(id), arr_index(int(id), true, 3, i, j, k), v)
}

// ---- DATA / READ ----
__global data_base u64
__global data_cur u64
__global data_end u64

fn rtf_dinit(table u64) {
	data_base = table
	if table == 0 {
		data_cur = 0
		data_end = 0
		return
	}
	size := peek64(table)
	data_cur = table + 8
	data_end = table + 8 + size
}

fn data_next() (bool, u64) {
	if data_cur == 0 || data_cur >= data_end {
		rt_fail('Out of DATA')
		return false, 0
	}
	p := data_cur
	tag := peek32(p)
	if tag == 0 {
		data_cur += 16
	} else {
		n := u64(peek32(p + 4))
		data_cur += (8 + n + 3) & ~u64(3)
	}
	return tag == 0, p
}

fn rtf_read_n() f64 {
	is_num, p := data_next()
	if is_num {
		bits := peek64(p + 8)
		return unsafe { *(&f64(&bits)) }
	}
	if p == 0 {
		return 0
	}
	v, _ := parse_num(bs_string(p + 4))
	return v
}

fn rtf_read_s() u64 {
	is_num, p := data_next()
	if p == 0 {
		return 0
	}
	if is_num {
		bits := peek64(p + 8)
		x := unsafe { *(&f64(&bits)) }
		return temp_str(fmt_num(x))
	}
	return p + 4
}

fn rtf_restore(off u64) {
	if data_base != 0 {
		data_cur = data_base + 8 + off
	}
}

pub fn runtime_clear_vars() {
	// free string variables and reset every variable slot
	for name, slot in bc.vars {
		if name.ends_with('$') {
			p := peek64(slot_addr(slot))
			if p != 0 && !name.contains('.') {
				heap_free(voidptr(p))
			}
		}
	}
	unsafe { C.memset(voidptr(var_area), 0, u64(bc.nvars) * 8) }
	arrays_clear()
	data_cur = 0
}
