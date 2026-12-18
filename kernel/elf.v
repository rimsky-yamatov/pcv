// ELF64 loader and runner. Programs (including everything the BASIC
// compiler produces) are static x86-64 ELF executables loaded into the
// identity-mapped program space and run in ring 0.

fn C.kelf_run(entry u64) int
fn C.kelf_abort(code int)

pub const elf_machine_x64 = 62

fn le16(b []u8, off int) int {
	return int(b[off]) | int(b[off + 1]) << 8
}

fn le32(b []u8, off int) u64 {
	return u64(b[off]) | u64(b[off + 1]) << 8 | u64(b[off + 2]) << 16 | u64(b[off + 3]) << 24
}

fn le64(b []u8, off int) u64 {
	return le32(b, off) | le32(b, off + 4) << 32
}

// Load an ELF64 image into the user program space.
pub fn elf_load(img []u8) !u64 {
	return elf_load_in(img, prog_base, gui_base)
}

// Validate and load an ELF64 image whose segments must lie in [lo, hi).
// Returns the entry point address.
pub fn elf_load_in(img []u8, lo u64, hi u64) !u64 {
	if img.len < 64 {
		return error('Not an ELF file')
	}
	if img[0] != 0x7F || img[1] != `E` || img[2] != `L` || img[3] != `F` {
		return error('Not an ELF file')
	}
	if img[4] != 2 || img[5] != 1 {
		return error('Not a 64-bit little-endian ELF')
	}
	if le16(img, 16) != 2 {
		return error('Not an executable ELF (ET_EXEC)')
	}
	if le16(img, 18) != elf_machine_x64 {
		return error('Not an x86-64 ELF')
	}
	entry := le64(img, 24)
	phoff := int(le64(img, 32))
	phentsize := le16(img, 54)
	phnum := le16(img, 56)
	if phentsize < 56 || phoff + phnum * phentsize > img.len {
		return error('Bad program headers')
	}
	mut loaded := 0
	for i in 0 .. phnum {
		ph := phoff + i * phentsize
		if le32(img, ph) != 1 { // PT_LOAD
			continue
		}
		off := int(le64(img, ph + 8))
		vaddr := le64(img, ph + 16)
		filesz := int(le64(img, ph + 32))
		memsz := le64(img, ph + 40)
		if vaddr < lo || vaddr + memsz > hi {
			return error('Segment outside program space')
		}
		if off < 0 || off + filesz > img.len || u64(filesz) > memsz {
			return error('Bad segment')
		}
		unsafe {
			if filesz > 0 {
				C.memcpy(voidptr(vaddr), voidptr(&u8(img.data) + off), u64(filesz))
			}
			if memsz > u64(filesz) {
				C.memset(voidptr(vaddr + u64(filesz)), 0, memsz - u64(filesz))
			}
		}
		loaded++
	}
	if loaded == 0 {
		return error('No loadable segments')
	}
	if entry < lo || entry >= hi {
		return error('Entry point outside program space')
	}
	return entry
}

// Load and run an ELF image. Returns the program's exit code.
pub fn elf_exec(img []u8) !int {
	entry := elf_load(img)!
	return C.kelf_run(entry)
}

// Load and run a system ELF in the region above the user programs. It may run
// programs of its own (kelf_run nests), which is how the desktop works.
pub fn elf_exec_system(img []u8) !int {
	entry := elf_load_in(img, gui_base, prog_end)!
	return C.kelf_run(entry)
}

pub fn elf_abort(code int) {
	C.kelf_abort(code)
}
