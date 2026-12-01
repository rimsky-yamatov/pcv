// Sector I/O on the boot disk via BIOS INT 13h (EDD LBA, CHS fallback).
// Works for anything the BIOS can boot from: HDD, SATA, USB sticks.

__global disk_errors u32

fn disk_xfer(write bool, lba u32, count u32) bool {
	mut tries := 0
	for tries < 3 {
		mut r := BiosRegs{}
		if bi.edd != 0 {
			poke8(bios_dap, 0x10)
			poke8(bios_dap + 1, 0)
			poke16(bios_dap + 2, u16(count))
			poke16(bios_dap + 4, u16(bios_buf & 0xFFFF))
			poke16(bios_dap + 6, 0)
			poke32(bios_dap + 8, lba)
			poke32(bios_dap + 12, 0)
			r.eax = if write { u32(0x4300) } else { u32(0x4200) }
			r.edx = bi.drive
			r.esi = bios_dap
			r.ds = 0
		} else {
			spt := bi.geom & 0xFFFF
			heads := bi.geom >> 16
			if spt == 0 || heads == 0 {
				return false
			}
			c := lba / (spt * heads)
			h := (lba / spt) % heads
			s := lba % spt + 1
			r.eax = (if write { u32(0x0300) } else { u32(0x0200) }) | count
			r.ecx = ((c & 0xFF) << 8) | ((c >> 2) & 0xC0) | s
			r.edx = (h << 8) | bi.drive
			r.ebx = bios_buf
			r.es = 0
		}
		bios_int(0x13, mut r)
		if (r.flags & 1) == 0 {
			return true
		}
		// reset and retry
		mut rr := BiosRegs{}
		rr.eax = 0
		rr.edx = bi.drive
		bios_int(0x13, mut rr)
		tries++
	}
	disk_errors++
	return false
}

pub fn disk_read(lba u32, count u32, dst voidptr) bool {
	mut done := u32(0)
	for done < count {
		n := if count - done > 8 { u32(8) } else { count - done } // 4 KiB per call
		if !disk_xfer(false, lba + done, n) {
			return false
		}
		unsafe {
			C.memcpy(voidptr(u64(dst) + u64(done) * 512), voidptr(u64(bios_buf)), u64(n) * 512)
		}
		done += n
	}
	return true
}

pub fn disk_write(lba u32, count u32, src voidptr) bool {
	mut done := u32(0)
	for done < count {
		n := if count - done > 8 { u32(8) } else { count - done }
		unsafe {
			C.memcpy(voidptr(u64(bios_buf)), voidptr(u64(src) + u64(done) * 512), u64(n) * 512)
		}
		if !disk_xfer(true, lba + done, n) {
			return false
		}
		done += n
	}
	return true
}
