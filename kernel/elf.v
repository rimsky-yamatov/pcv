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

// Validate and load an ELF64 image. Returns the entry point address.
pub fn elf_load(img []u8) !u64 {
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
		if vaddr < prog_base || vaddr + memsz > prog_end {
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
	if entry < prog_base || entry >= prog_end {
		return error('Entry point outside program space')
	}
	return entry
}

// Load and run an ELF image. Returns the program's exit code.
pub fn elf_exec(img []u8) !int {
	entry := elf_load(img)!
	return C.kelf_run(entry)
}

pub fn elf_abort(code int) {
	C.kelf_abort(code)
}
