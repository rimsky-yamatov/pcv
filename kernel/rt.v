// Runtime hooks for V's generated C: stdio back-end and process exit.

@[export: 'k_fwrite']
pub fn k_fwrite(p voidptr, size u32, n u32, f voidptr) u32 {
	total := int(size * n)
	pb := unsafe { &u8(p) }
	serial_write(pb, total)
	kconsole_hook(pb, total)
	return n
}

@[export: 'k_exit']
pub fn k_exit(code int) {
	serial_puts('[kernel] exit(${code})\n')
	cli()
	for {
		hlt()
	}
}

// Set by the console once it exists; forwards raw bytes to the screen.
__global console_ready = false

fn kconsole_hook(p &u8, n int) {
	if console_ready {
		console_write_bytes(p, n)
	}
}

pub fn console_write_bytes(p &u8, n int) {
	// replaced once the text console is implemented
	_ = p
	_ = n
}
