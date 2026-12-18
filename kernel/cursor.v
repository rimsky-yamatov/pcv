// The mouse pointer: drawn into the back buffer over whatever is there, with
// the pixels underneath saved so that it can be taken off again. gfx.present()
// uses it for programs that call MOUSE(), and the desktop uses it through the
// kernel services.

__global cur_saved [256]u32
__global cur_sx int
__global cur_sy int
__global cur_shown bool

const cursor_shape = ['X           ', 'XX          ', 'X.X         ', 'X..X        ',
	'X...X       ', 'X....X      ', 'X.....X     ', 'X......X    ', 'X.......X   ',
	'X........X  ', 'X.....XXXXX ', 'X..X..X     ', 'X.X X..X    ', 'XX  X..X    ',
	'X    X..X   ', '     X..X   ', '      XX    ']

// ---- mouse cursor with save-under ----
pub fn cursor_hide() {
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

pub fn cursor_show() {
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

// The screen was redrawn under the pointer: forget what was saved.
pub fn cursor_forget() {
	cur_shown = false
}
