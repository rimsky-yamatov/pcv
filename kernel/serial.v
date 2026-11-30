// COM1 serial port (115200 8N1). Used for kernel logging; QEMU captures it.

const com1 = u16(0x3f8)

__global serial_ready = false

pub fn serial_init() {
	outb(com1 + 1, 0x00) // no interrupts
	outb(com1 + 3, 0x80) // DLAB on
	outb(com1 + 0, 0x01) // divisor 1 = 115200 baud
	outb(com1 + 1, 0x00)
	outb(com1 + 3, 0x03) // 8N1
	outb(com1 + 2, 0xC7) // FIFO on
	outb(com1 + 4, 0x0B) // RTS/DSR set
	serial_ready = true
}

pub fn serial_putc(c u8) {
	if !serial_ready {
		return
	}
	mut spin := 0
	for (inb(com1 + 5) & 0x20) == 0 {
		spin++
		if spin > 100000 {
			return
		}
	}
	outb(com1, c)
}

pub fn serial_write(p &u8, n int) {
	for i in 0 .. n {
		c := unsafe { p[i] }
		if c == `\n` {
			serial_putc(`\r`)
		}
		serial_putc(c)
	}
}

pub fn serial_puts(s string) {
	serial_write(s.str, s.len)
}
