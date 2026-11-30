// PS/2 mouse (IRQ12). Tracks an absolute cursor position clamped to the screen.

__global mouse_x int = 320
__global mouse_y int = 240
__global mouse_btn int // bit0 left, bit1 right, bit2 middle
__global mouse_ok = false
__global m_pkt [3]u8
__global m_idx int
__global mouse_moved = false
__global mouse_pressed_edge int // buttons newly pressed since last read

fn kbc_wait_write() {
	mut n := 0
	for (inb(0x64) & 2) != 0 {
		n++
		if n > 100000 {
			return
		}
	}
}

fn kbc_wait_read() bool {
	mut n := 0
	for (inb(0x64) & 1) == 0 {
		n++
		if n > 100000 {
			return false
		}
	}
	return true
}

fn mouse_write(v u8) u8 {
	kbc_wait_write()
	outb(0x64, 0xD4)
	kbc_wait_write()
	outb(0x60, v)
	if kbc_wait_read() {
		return inb(0x60)
	}
	return 0
}

pub fn mouse_init() {
	kbc_wait_write()
	outb(0x64, 0xA8) // enable aux port
	kbc_wait_write()
	outb(0x64, 0x20) // read config byte
	mut cfg := u8(0)
	if kbc_wait_read() {
		cfg = inb(0x60)
	}
	cfg = (cfg | 0x02) & ~u8(0x20)
	kbc_wait_write()
	outb(0x64, 0x60)
	kbc_wait_write()
	outb(0x60, cfg)
	mouse_write(0xF6) // defaults
	ack := mouse_write(0xF4) // enable data reporting
	mouse_ok = ack == 0xFA
	m_idx = 0
}

pub fn mouse_irq() {
	st := inb(0x64)
	if (st & 0x20) == 0 {
		return
	}
	b := inb(0x60)
	if m_idx == 0 && (b & 0x08) == 0 {
		return // out of sync
	}
	m_pkt[m_idx] = b
	m_idx++
	if m_idx < 3 {
		return
	}
	m_idx = 0
	b0 := m_pkt[0]
	if (b0 & 0xC0) != 0 {
		return // overflow
	}
	mut dx := int(m_pkt[1])
	mut dy := int(m_pkt[2])
	if (b0 & 0x10) != 0 {
		dx -= 256
	}
	if (b0 & 0x20) != 0 {
		dy -= 256
	}
	mouse_x += dx
	mouse_y -= dy
	if mouse_x < 0 {
		mouse_x = 0
	}
	if mouse_y < 0 {
		mouse_y = 0
	}
	if mouse_x >= scr_w {
		mouse_x = scr_w - 1
	}
	if mouse_y >= scr_h {
		mouse_y = scr_h - 1
	}
	nb := int(b0 & 7)
	mouse_pressed_edge |= nb & ~mouse_btn
	mouse_btn = nb
	mouse_moved = true
}
