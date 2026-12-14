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
