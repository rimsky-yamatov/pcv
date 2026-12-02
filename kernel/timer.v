// PIT channel 0: 100 Hz system tick.

const pit_hz = 100

__global tick_count u32

pub fn timer_init() {
	div := u32(1193182 / pit_hz)
	outb(0x43, 0x36)
	outb(0x40, u8(div & 0xFF))
	outb(0x40, u8(div >> 8))
}

pub fn timer_irq() {
	tick_count++
	if (tick_count & 1) == 0 && peek8(ctl_poll) == 0 {
		poke8(ctl_poll, 1)
	}
}

pub fn ticks() u32 {
	return tick_count
}

pub fn uptime_ms() u32 {
	return tick_count * (1000 / pit_hz)
}

pub fn sleep_ms(ms u32) {
	end := tick_count + (ms + 9) / 10
	for tick_count < end {
		hlt()
	}
}
