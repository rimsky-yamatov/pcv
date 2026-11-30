// Boot information block handed over by stage2 (see boot/config.inc).

const bootinfo_addr = u32(0x500)
const e820_addr = u32(0x600)

pub struct BootInfo {
pub mut:
	drive     u32
	e820_n    u32
	fb_addr   u32
	fb_pitch  u32
	fb_width  u32
	fb_height u32
	fb_bpp    u32
	red       u32 // pos | size << 8
	green     u32
	blue      u32
	font      u32
	thunk     u32
	ksectors  u32
	edd       u32
	geom      u32
	vbe_mode  u32
	vbe_ok    u32
}

__global bi BootInfo

pub fn bootinfo_load() bool {
	if peek32(bootinfo_addr) != 0x31564350 {
		return false
	}
	bi.drive = peek32(bootinfo_addr + 0x04)
	bi.e820_n = peek32(bootinfo_addr + 0x08)
	bi.fb_addr = peek32(bootinfo_addr + 0x0C)
	bi.fb_pitch = peek32(bootinfo_addr + 0x10)
	bi.fb_width = peek32(bootinfo_addr + 0x14)
	bi.fb_height = peek32(bootinfo_addr + 0x18)
	bi.fb_bpp = peek32(bootinfo_addr + 0x1C)
	bi.red = peek32(bootinfo_addr + 0x20)
	bi.green = peek32(bootinfo_addr + 0x24)
	bi.blue = peek32(bootinfo_addr + 0x28)
	bi.font = peek32(bootinfo_addr + 0x2C)
	bi.thunk = peek32(bootinfo_addr + 0x30)
	bi.ksectors = peek32(bootinfo_addr + 0x34)
	bi.edd = peek32(bootinfo_addr + 0x38)
	bi.geom = peek32(bootinfo_addr + 0x3C)
	bi.vbe_mode = peek32(bootinfo_addr + 0x40)
	bi.vbe_ok = peek32(bootinfo_addr + 0x44)
	return true
}

// One E820 entry. Only the low 32 bits of base/length are used; anything
// that lives above 4 GiB is ignored by this 32-bit kernel.
pub struct MemRegion {
pub:
	base  u32
	len   u32
	kind  u32
	extra bool // true when the region extends beyond 4 GiB (clamped)
}

pub fn e820_region(i u32) MemRegion {
	a := e820_addr + i * 24
	base_lo := peek32(a)
	base_hi := peek32(a + 4)
	len_lo := peek32(a + 8)
	len_hi := peek32(a + 12)
	kind := peek32(a + 16)
	if base_hi != 0 {
		return MemRegion{0, 0, kind, true}
	}
	mut l := len_lo
	mut clamped := false
	if len_hi != 0 || u64(base_lo) + u64(len_lo) > 0x100000000 {
		l = u32(0x100000000 - u64(base_lo))
		clamped = true
	}
	return MemRegion{base_lo, l, kind, clamped}
}

// Largest usable (type 1) region that starts at or above 1 MiB.
pub fn largest_free_region() MemRegion {
	mut best := MemRegion{0, 0, 0, false}
	for i in 0 .. bi.e820_n {
		r := e820_region(i)
		if r.kind != 1 || r.len == 0 {
			continue
		}
		if r.base < 0x100000 {
			// trim to start at 1 MiB if it covers it
			if u64(r.base) + u64(r.len) <= 0x100000 {
				continue
			}
			trimmed := MemRegion{0x100000, u32(u64(r.base) + u64(r.len) - 0x100000), 1, r.extra}
			if trimmed.len > best.len {
				best = trimmed
			}
			continue
		}
		if r.len > best.len {
			best = r
		}
	}
	return best
}
