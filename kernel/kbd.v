// PS/2 keyboard (IRQ1, scancode set 1, US layout).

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
pub const key_f1 = 0x110 // f1..f10 = 0x110..0x119
pub const key_esc = 27

const sc_normal = [u8(0), 27, `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`, `9`, `0`, `-`, `=`, 8, 9, `q`,
	`w`, `e`, `r`, `t`, `y`, `u`, `i`, `o`, `p`, `[`, `]`, 10, 0, `a`, `s`, `d`, `f`, `g`, `h`, `j`,
	`k`, `l`, `;`, `'`, `\``, 0, `\\`, `z`, `x`, `c`, `v`, `b`, `n`, `m`, `,`, `.`, `/`, 0, `*`, 0,
	` `]

const sc_shift = [u8(0), 27, `!`, `@`, `#`, `$`, `%`, `^`, `&`, `*`, `(`, `)`, `_`, `+`, 8, 9, `Q`,
	`W`, `E`, `R`, `T`, `Y`, `U`, `I`, `O`, `P`, `{`, `}`, 10, 0, `A`, `S`, `D`, `F`, `G`, `H`, `J`,
	`K`, `L`, `:`, `"`, `~`, 0, `|`, `Z`, `X`, `C`, `V`, `B`, `N`, `M`, `<`, `>`, `?`, 0, `*`, 0,
	` `]

const kq_size = 64

__global kq [64]u16
__global kq_head int
__global kq_tail int
__global k_shift bool
__global k_ctrl bool
__global k_alt bool
__global k_caps bool
__global k_ext bool
__global key_state [128]bool // physical key down state by scancode
__global key_state_ext [128]bool // the same for E0-prefixed keys (arrows, ...)

fn kq_push(c u16) {
	next := (kq_head + 1) % kq_size
	if next == kq_tail {
		return // full: drop
	}
	kq[kq_head] = c
	kq_head = next
}

pub fn kbd_init() {
	// flush any pending bytes
	for (inb(0x64) & 1) != 0 {
		inb(0x60)
	}
}

pub fn kbd_irq() {
	sc := inb(0x60)
	if sc == 0xE0 {
		k_ext = true
		return
	}
	released := (sc & 0x80) != 0
	code := sc & 0x7F
	ext := k_ext
	k_ext = false
	if ext {
		key_state_ext[code] = !released
	} else {
		key_state[code] = !released
	}
	match code {
		0x2A, 0x36 {
			if !ext {
				k_shift = !released
			}
			return
		}
		0x1D {
			k_ctrl = !released
			return
		}
		0x38 {
			k_alt = !released
			return
		}
		else {}
	}
	if released {
		return
	}
	if code == 0x3A && !ext {
		k_caps = !k_caps
		return
	}
	if ext {
		r := match code {
			0x48 { key_up }
			0x50 { key_down }
			0x4B { key_left }
			0x4D { key_right }
			0x47 { key_home }
			0x4F { key_end }
			0x49 { key_pgup }
			0x51 { key_pgdn }
			0x52 { key_ins }
			0x53 { key_del }
			0x1C { 10 } // keypad enter
			0x35 { int(`/`) }
			else { 0 }
		}
		if r != 0 {
			kq_push(u16(r))
		}
		return
	}
	if code >= 0x3B && code <= 0x44 {
		kq_push(u16(key_f1 + int(code) - 0x3B))
		return
	}
	if code >= sc_normal.len {
		return
	}
	mut c := sc_normal[code]
	if c == 0 {
		return
	}
	mut shifted := k_shift
	if c >= `a` && c <= `z` && k_caps {
		shifted = !shifted
	}
	if shifted {
		if c >= `a` && c <= `z` {
			c = c - 32
		} else if !(c >= `a` && c <= `z`) {
			c = sc_shift[code]
		}
	}
	if k_ctrl {
		if c >= `a` && c <= `z` {
			c = c - `a` + 1
		} else if c >= `A` && c <= `Z` {
			c = c - `A` + 1
		}
	}
	if c == 3 {
		poke8(ctl_poll, 2) // Ctrl+C: ask the running program to break
	}
	kq_push(u16(c))
}

// Non-blocking read: returns -1 when no key is waiting.
pub fn kbd_getc() int {
	if kq_head == kq_tail {
		return -1
	}
	c := kq[kq_tail]
	kq_tail = (kq_tail + 1) % kq_size
	return int(c)
}

// Blocking read (sleeps in HLT between interrupts).
pub fn kbd_wait() int {
	for {
		c := kbd_getc()
		if c >= 0 {
			return c
		}
		console_flush()
		hlt()
	}
	return -1
}

pub fn kbd_pending() bool {
	return kq_head != kq_tail
}

pub fn kbd_ctrl() bool {
	return k_ctrl
}

pub fn kbd_alt() bool {
	return k_alt
}

pub fn kbd_shift() bool {
	return k_shift
}
