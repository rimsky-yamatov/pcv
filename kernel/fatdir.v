// FAT16 directories: loading, searching, creating entries, 8.3 names.

pub const attr_ro = u8(0x01)
pub const attr_hidden = u8(0x02)
pub const attr_system = u8(0x04)
pub const attr_vol = u8(0x08)
pub const attr_dir = u8(0x10)
pub const attr_arch = u8(0x20)

pub struct DirEnt {
pub mut:
	name    string // "NAME.EXT"
	attr    u8
	cluster u16
	size    u32
	wdate   u16
	wtime   u16
}

pub fn (e &DirEnt) is_dir() bool {
	return (e.attr & attr_dir) != 0
}

struct Dir {
mut:
	clus  u16 // 0 = root directory
	chain []u16
	buf   []u8
}

fn dir_load(clus u16) ?Dir {
	mut d := Dir{
		clus: clus
	}
	if clus == 0 {
		d.buf = []u8{len: int(fs.root_secs) * 512}
		if !disk_read(fs.root_lba, fs.root_secs, d.buf.data) {
			return none
		}
		return d
	}
	d.chain = chain_of(clus)
	if d.chain.len == 0 {
		return none
	}
	cb := cluster_bytes()
	d.buf = []u8{len: d.chain.len * cb}
	for i, c in d.chain {
		if !read_cluster(c, mut d.buf, i * cb) {
			return none
		}
	}
	return d
}

fn (d &Dir) count() int {
	return d.buf.len / 32
}

fn (d &Dir) sector_lba(off int) u32 {
	if d.clus == 0 {
		return fs.root_lba + u32(off / 512)
	}
	cb := cluster_bytes()
	return cluster_lba(d.chain[off / cb]) + u32((off % cb) / 512)
}

fn (mut d Dir) flush_entry(idx int) bool {
	off := idx * 32
	base := off / 512 * 512
	return disk_write(d.sector_lba(off), 1, unsafe { voidptr(&u8(d.buf.data) + base) })
}

// Find a free slot, growing a sub-directory by one cluster when full.
fn (mut d Dir) alloc_entry() int {
	for i in 0 .. d.count() {
		b := d.buf[i * 32]
		if b == 0x00 || b == 0xE5 {
			return i
		}
	}
	if d.clus == 0 {
		return -1
	}
	nc := alloc_chain(1)
	if nc.len == 0 {
		return -1
	}
	last := d.chain[d.chain.len - 1]
	fat_set(last, nc[0])
	cb := cluster_bytes()
	zero := []u8{len: cb}
	if !write_cluster(nc[0], zero, 0) {
		return -1
	}
	fat_flush()
	first := d.buf.len / 32
	d.chain << nc[0]
	d.buf << zero
	return first
}

fn raw_name(d &Dir, idx int) string {
	mut s := ''
	for i in 0 .. 8 {
		c := d.buf[idx * 32 + i]
		if c == ` ` {
			break
		}
		s += u8(c).ascii_str()
	}
	mut ext := ''
	for i in 8 .. 11 {
		c := d.buf[idx * 32 + i]
		if c == ` ` {
			break
		}
		ext += u8(c).ascii_str()
	}
	if ext.len > 0 {
		return s + '.' + ext
	}
	return s
}

fn dirent_at(d &Dir, idx int) DirEnt {
	o := idx * 32
	return DirEnt{
		name: raw_name(d, idx)
		attr: d.buf[o + 11]
		cluster: rd16(d.buf, o + 26)
		size: rd32(d.buf, o + 28)
		wtime: rd16(d.buf, o + 22)
		wdate: rd16(d.buf, o + 24)
	}
}

fn entry_in_use(d &Dir, idx int) bool {
	b := d.buf[idx * 32]
	a := d.buf[idx * 32 + 11]
	return b != 0x00 && b != 0xE5 && a != 0x0F && (a & attr_vol) == 0
}

// "name.ext" -> 11 space-padded upper-case bytes. Returns none if not 8.3.
fn to_83(name string) ?[]u8 {
	mut out := []u8{len: 11, init: ` `}
	if name == '.' {
		out[0] = `.`
		return out
	}
	if name == '..' {
		out[0] = `.`
		out[1] = `.`
		return out
	}
	if name.len == 0 || name.len > 12 {
		return none
	}
	mut dot := -1
	for i in 0 .. name.len {
		if name[i] == `.` {
			dot = i
		}
	}
	base_len := if dot >= 0 { dot } else { name.len }
	ext_len := if dot >= 0 { name.len - dot - 1 } else { 0 }
	if base_len == 0 || base_len > 8 || ext_len > 3 {
		return none
	}
	for i in 0 .. name.len {
		mut c := name[i]
		if i == dot {
			continue
		}
		if c >= `a` && c <= `z` {
			c -= 32
		}
		if !((c >= `A` && c <= `Z`) || (c >= `0` && c <= `9`) || c == `_` || c == `-` || c == `$`
			|| c == `~` || c == `!` || c == `#` || c == `&` || c == `(` || c == `)` || c == `@`) {
			return none
		}
		if dot >= 0 && i > dot {
			out[8 + i - dot - 1] = c
		} else {
			out[i] = c
		}
	}
	return out
}

fn find_entry(d &Dir, name string) int {
	key := to_83(name) or { return -1 }
	for i in 0 .. d.count() {
		if d.buf[i * 32] == 0 {
			break
		}
		if !entry_in_use(d, i) {
			continue
		}
		mut same := true
		for j in 0 .. 11 {
			if d.buf[i * 32 + j] != key[j] {
				same = false
				break
			}
		}
		if same {
			return i
		}
	}
	return -1
}

fn set_entry(mut d Dir, idx int, key []u8, attr u8, cluster u16, size u32) {
	o := idx * 32
	for j in 0 .. 32 {
		d.buf[o + j] = 0
	}
	for j in 0 .. 11 {
		d.buf[o + j] = key[j]
	}
	d.buf[o + 11] = attr
	now := rtc_now()
	wr16(mut d.buf, o + 14, dos_time(now))
	wr16(mut d.buf, o + 16, dos_date(now))
	wr16(mut d.buf, o + 18, dos_date(now))
	wr16(mut d.buf, o + 22, dos_time(now))
	wr16(mut d.buf, o + 24, dos_date(now))
	wr16(mut d.buf, o + 26, cluster)
	wr32(mut d.buf, o + 28, size)
}
