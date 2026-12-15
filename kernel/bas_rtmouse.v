// MOUSE(n) for BASIC programs: 0 = x, 1 = y, 2 = buttons held,
// 3 = buttons newly pressed since the last MOUSE(3).
fn rtf_mouse(n f64) f64 {
	match int(n) {
		0 {
			mouse_overlay = true
			present()
			return f64(mouse_x)
		}
		1 {
			return f64(mouse_y)
		}
		2 {
			return f64(mouse_btn)
		}
		else {
			e := mouse_pressed_edge
			mouse_pressed_edge = 0
			return f64(e)
		}
	}
}

// KEYDOWN(n): 1 while the key with PS/2 scancode n is held, else 0.
// Keys behind the E0 prefix are n + 128: arrows are up 200, left 203,
// right 205, down 208; PgUp 201, PgDn 209.
fn rtf_keydown(n f64) f64 {
	k := int(n)
	if k < 0 || k > 255 {
		return 0
	}
	down := if k >= 128 { key_state_ext[k - 128] } else { key_state[k] }
	return if down { 1.0 } else { 0.0 }
}
