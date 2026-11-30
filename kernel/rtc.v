// CMOS real-time clock.

fn cmos_read(reg u8) u8 {
	outb(0x70, reg)
	return inb(0x71)
}

fn bcd(v u8, is_bin bool) int {
	if is_bin {
		return int(v)
	}
	return int((v & 0x0F) + (v >> 4) * 10)
}

pub struct DateTime {
pub:
	year  int
	month int
	day   int
	hour  int
	min   int
	sec   int
}

pub fn rtc_now() DateTime {
	// wait until no update is in progress
	mut n := 0
	for (cmos_read(0x0A) & 0x80) != 0 && n < 100000 {
		n++
	}
	b := cmos_read(0x0B)
	is_bin := (b & 4) != 0
	sec := bcd(cmos_read(0), is_bin)
	min := bcd(cmos_read(2), is_bin)
	mut hr_raw := cmos_read(4)
	pm := (hr_raw & 0x80) != 0
	hr_raw &= 0x7F
	mut hour := bcd(hr_raw, is_bin)
	if (b & 2) == 0 { // 12-hour mode
		if pm && hour < 12 {
			hour += 12
		}
		if !pm && hour == 12 {
			hour = 0
		}
	}
	day := bcd(cmos_read(7), is_bin)
	month := bcd(cmos_read(8), is_bin)
	mut year := bcd(cmos_read(9), is_bin)
	century := bcd(cmos_read(0x32), is_bin)
	year += if century >= 19 && century <= 30 { century * 100 } else { 2000 }
	return DateTime{year, month, day, hour, min, sec}
}

pub fn dos_date(t DateTime) u16 {
	mut y := t.year - 1980
	if y < 0 {
		y = 0
	}
	return u16((y << 9) | (t.month << 5) | t.day)
}

pub fn dos_time(t DateTime) u16 {
	return u16((t.hour << 11) | (t.min << 5) | (t.sec / 2))
}
