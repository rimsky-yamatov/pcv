// FAT16 volume: mounting, the FAT table and cluster I/O.
// The data partition is partition 1 of the boot disk (see tools/mkimage.sh).

pub struct Fat {
pub mut:
	ok           bool
	part_lba     u32
	spc          u32 // sectors per cluster
	nfats        u32
	root_entries u32
	root_lba     u32
	root_secs    u32
	fat_lba      u32
	fat_secs     u32
	data_lba     u32
	clusters     u32
	fat          []u8
	fat_dirty    []bool
	label        string
	drive        u32
	writable     bool
}

__global fs Fat

fn rd16(b []u8, off int) u16 {
	return u16(b[off]) | u16(b[off + 1]) << 8
}

fn rd32(b []u8, off int) u32 {
	return u32(b[off]) | u32(b[off + 1]) << 8 | u32(b[off + 2]) << 16 | u32(b[off + 3]) << 24
}

fn wr16(mut b []u8, off int, v u16) {
	b[off] = u8(v & 0xFF)
	b[off + 1] = u8(v >> 8)
}

fn wr32(mut b []u8, off int, v u32) {
	b[off] = u8(v & 0xFF)
	b[off + 1] = u8((v >> 8) & 0xFF)
	b[off + 2] = u8((v >> 16) & 0xFF)
	b[off + 3] = u8((v >> 24) & 0xFF)
}

// Mount the FAT16 volume on the currently selected disk.
pub fn fat_mount() bool {
	fs = Fat{}
	mut mbr := []u8{len: 512}
	if !disk_read(0, 1, mbr.data) {
		return false
	}
	if mbr[510] != 0x55 || mbr[511] != 0xAA {
		return false
	}
	// first partition with a FAT16 type id
	mut start := u32(0)
	for i in 0 .. 4 {
		o := 446 + i * 16
		t := mbr[o + 4]
		if t == 0x04 || t == 0x06 || t == 0x0E {
			start = rd32(mbr, o + 8)
			break
		}
	}
	if start == 0 {
		return false
	}
	mut bs := []u8{len: 512}
	if !disk_read(start, 1, bs.data) {
		return false
	}
	if rd16(bs, 11) != 512 {
		return false
	}
	spc := u32(bs[13])
	reserved := u32(rd16(bs, 14))
	nfats := u32(bs[16])
	root_entries := u32(rd16(bs, 17))
	mut total := u32(rd16(bs, 19))
	if total == 0 {
		total = rd32(bs, 32)
	}
	fat_secs := u32(rd16(bs, 22))
	if spc == 0 || nfats == 0 || fat_secs == 0 {
		return false
	}
	fs.part_lba = start
	fs.spc = spc
	fs.nfats = nfats
	fs.root_entries = root_entries
	fs.fat_lba = start + reserved
	fs.fat_secs = fat_secs
	fs.root_lba = fs.fat_lba + nfats * fat_secs
	fs.root_secs = (root_entries * 32 + 511) / 512
	fs.data_lba = fs.root_lba + fs.root_secs
	fs.clusters = (total - (fs.data_lba - start)) / spc
	if fs.clusters < 4085 || fs.clusters >= 65525 {
		return false // not FAT16
	}
	fs.fat = []u8{len: int(fat_secs * 512)}
	fs.fat_dirty = []bool{len: int(fat_secs)}
	if !disk_read(fs.fat_lba, fat_secs, fs.fat.data) {
		return false
	}
	mut lab := []u8{}
	for i in 43 .. 54 {
		if bs[i] != ` ` {
			lab << bs[i]
		}
	}
	fs.label = lab.bytestr()
	fs.drive = disk_drive
	// writable? write the boot sector back unchanged
	fs.writable = disk_write(start, 1, bs.data)
	fs.ok = true
	fs_cwd = 0
	fs_cwd_path = '/'
	return true
}

// Drive scan: a disk whose volume label is PCVDATA is the persistent volume.
// Otherwise the boot disk is used.
pub fn fat_mount_auto() bool {
	for d in u32(0x80) .. u32(0x90) {
		if !disk_select(d) {
			continue
		}
		if fat_mount() && fs.label == 'PCVDATA' {
			return true
		}
	}
	disk_select(bi.drive)
	return fat_mount()
}

pub fn fat_mount_drive(drive u32) bool {
	if !disk_select(drive) {
		return false
	}
	return fat_mount()
}

pub fn fat_describe() string {
	mode := if fs.writable { 'writable' } else { 'READ-ONLY' }
	return 'Volume ${fs.label} on drive ${hex_str(fs.drive)}h (${mode})'
}

@[inline]
fn fat_get(c u16) u16 {
	return rd16(fs.fat, int(c) * 2)
}

fn fat_set(c u16, v u16) {
	wr16(mut fs.fat, int(c) * 2, v)
	fs.fat_dirty[int(c) * 2 / 512] = true
}

// Write modified FAT sectors to every FAT copy.
fn fat_flush() bool {
	mut ok := true
	for s in 0 .. fs.fat_secs {
		if !fs.fat_dirty[int(s)] {
			continue
		}
		fs.fat_dirty[int(s)] = false
		for n in 0 .. fs.nfats {
			if !disk_write(fs.fat_lba + n * fs.fat_secs + s, 1, unsafe { voidptr(&u8(fs.fat.data) + int(s) * 512) }) {
				ok = false
			}
		}
	}
	return ok
}

@[inline]
fn cluster_lba(c u16) u32 {
	return fs.data_lba + u32(int(c) - 2) * fs.spc
}

fn cluster_bytes() int {
	return int(fs.spc) * 512
}

fn read_cluster(c u16, mut buf []u8, off int) bool {
	return disk_read(cluster_lba(c), fs.spc, unsafe { voidptr(&u8(buf.data) + off) })
}

fn write_cluster(c u16, buf []u8, off int) bool {
	return disk_write(cluster_lba(c), fs.spc, unsafe { voidptr(&u8(buf.data) + off) })
}

// Follow a cluster chain, returning every cluster in order.
fn chain_of(start u16) []u16 {
	mut out := []u16{}
	mut c := start
	mut guard := 0
	for c >= 2 && c < 0xFFF0 && guard < 70000 {
		out << c
		c = fat_get(c)
		guard++
	}
	return out
}

fn free_chain(start u16) {
	mut c := start
	mut guard := 0
	for c >= 2 && c < 0xFFF0 && guard < 70000 {
		next := fat_get(c)
		fat_set(c, 0)
		c = next
		guard++
	}
}

// Allocate n free clusters linked into a chain; returns [] on failure.
fn alloc_chain(n int) []u16 {
	mut got := []u16{}
	if n <= 0 {
		return got
	}
	mut c := u16(2)
	for int(c) < int(fs.clusters) + 2 && got.len < n {
		if fat_get(c) == 0 {
			got << c
		}
		c++
	}
	if got.len < n {
		return []u16{}
	}
	for i in 0 .. got.len {
		if i + 1 < got.len {
			fat_set(got[i], got[i + 1])
		} else {
			fat_set(got[i], 0xFFFF)
		}
	}
	return got
}

pub fn fat_free_bytes() u32 {
	mut n := u32(0)
	for c in 2 .. int(fs.clusters) + 2 {
		if fat_get(u16(c)) == 0 {
			n++
		}
	}
	return n * u32(cluster_bytes())
}

pub fn fat_total_bytes() u32 {
	return fs.clusters * u32(cluster_bytes())
}
