// Path-based file system API on top of the FAT16 layer.
// Paths use '/' or '\' separators; names are 8.3 and case-insensitive.

__global fs_cwd u16
__global fs_cwd_path string = '/'

fn split_path(path string) (bool, []string) {
	mut abs := false
	mut parts := []string{}
	mut cur := ''
	for i in 0 .. path.len {
		c := path[i]
		if i == 0 && (c == `/` || c == `\\`) {
			abs = true
			continue
		}
		if c == `/` || c == `\\` {
			if cur.len > 0 {
				parts << cur
			}
			cur = ''
		} else {
			cur += u8(c).ascii_str()
		}
	}
	if cur.len > 0 {
		parts << cur
	}
	return abs, parts
}

// Resolve directory components to a directory cluster (0 = root).
fn walk(abs bool, parts []string) ?u16 {
	mut clus := if abs { u16(0) } else { fs_cwd }
	for p in parts {
		if p == '.' {
			continue
		}
		d := dir_load(clus)?
		idx := find_entry(d, p)
		if idx < 0 {
			return none
		}
		e := dirent_at(d, idx)
		if !e.is_dir() {
			return none
		}
		clus = e.cluster
	}
	return clus
}

// Split "a/b/c.txt" into (cluster of a/b, "c.txt").
fn parent_and_leaf(path string) ?(u16, string) {
	abs, parts := split_path(path)
	if parts.len == 0 {
		return none
	}
	dirs := parts[..parts.len - 1]
	clus := walk(abs, dirs)?
	return clus, parts[parts.len - 1]
}

pub fn fs_stat(path string) ?DirEnt {
	abs, parts := split_path(path)
	if parts.len == 0 {
		return DirEnt{
			name: '/'
			attr: attr_dir
		}
	}
	clus := walk(abs, parts[..parts.len - 1])?
	d := dir_load(clus)?
	idx := find_entry(d, parts[parts.len - 1])
	if idx < 0 {
		return none
	}
	return dirent_at(d, idx)
}

pub fn fs_exists(path string) bool {
	_ = fs_stat(path) or { return false }
	return true
}

pub fn fs_list(path string) ?[]DirEnt {
	abs, parts := split_path(path)
	clus := walk(abs, parts)?
	d := dir_load(clus)?
	mut out := []DirEnt{}
	for i in 0 .. d.count() {
		if d.buf[i * 32] == 0 {
			break
		}
		if entry_in_use(d, i) {
			out << dirent_at(d, i)
		}
	}
	return out
}

pub fn fs_read_file(path string) ?[]u8 {
	e := fs_stat(path)?
	if e.is_dir() {
		return none
	}
	mut out := []u8{len: int(e.size)}
	if e.size == 0 {
		return out
	}
	chain := chain_of(e.cluster)
	cb := cluster_bytes()
	mut tmp := []u8{len: cb}
	mut pos := 0
	for c in chain {
		if pos >= out.len {
			break
		}
		if !read_cluster(c, mut tmp, 0) {
			return none
		}
		n := if out.len - pos < cb { out.len - pos } else { cb }
		for i in 0 .. n {
			out[pos + i] = tmp[i]
		}
		pos += n
	}
	return out
}

pub fn fs_write_file(path string, data []u8) bool {
	parent, leaf := parent_and_leaf(path) or { return false }
	key := to_83(leaf) or { return false }
	mut d := dir_load(parent) or { return false }
	idx := find_entry(d, leaf)
	mut slot := idx
	if idx >= 0 {
		old := dirent_at(d, idx)
		if old.is_dir() {
			return false
		}
	} else {
		slot = d.alloc_entry()
		if slot < 0 {
			return false
		}
	}
	cb := cluster_bytes()
	need := (data.len + cb - 1) / cb
	chain := alloc_chain(need)
	if need > 0 && chain.len == 0 {
		return false
	}
	mut tmp := []u8{len: cb}
	for i, c in chain {
		for j in 0 .. cb {
			p := i * cb + j
			tmp[j] = if p < data.len { data[p] } else { u8(0) }
		}
		if !write_cluster(c, tmp, 0) {
			free_chain(chain[0])
			return false
		}
	}
	// release the old data only after the new data is safely written
	if idx >= 0 {
		old := dirent_at(d, idx)
		if old.cluster >= 2 {
			free_chain(old.cluster)
		}
	}
	first := if chain.len > 0 { chain[0] } else { u16(0) }
	set_entry(mut d, slot, key, attr_arch, first, u32(data.len))
	if !d.flush_entry(slot) {
		return false
	}
	return fat_flush()
}

pub fn fs_delete(path string) bool {
	parent, leaf := parent_and_leaf(path) or { return false }
	mut d := dir_load(parent) or { return false }
	idx := find_entry(d, leaf)
	if idx < 0 {
		return false
	}
	e := dirent_at(d, idx)
	if e.is_dir() {
		sub := dir_load(e.cluster) or { return false }
		for i in 0 .. sub.count() {
			if sub.buf[i * 32] == 0 {
				break
			}
			if entry_in_use(sub, i) && sub.buf[i * 32] != `.` {
				return false // not empty
			}
		}
	}
	if e.cluster >= 2 {
		free_chain(e.cluster)
	}
	d.buf[idx * 32] = 0xE5
	if !d.flush_entry(idx) {
		return false
	}
	return fat_flush()
}

pub fn fs_mkdir(path string) bool {
	parent, leaf := parent_and_leaf(path) or { return false }
	key := to_83(leaf) or { return false }
	mut d := dir_load(parent) or { return false }
	if find_entry(d, leaf) >= 0 {
		return false
	}
	slot := d.alloc_entry()
	if slot < 0 {
		return false
	}
	chain := alloc_chain(1)
	if chain.len == 0 {
		return false
	}
	cb := cluster_bytes()
	mut blk := []u8{len: cb}
	dot := to_83('.') or { return false }
	dotdot := to_83('..') or { return false }
	mut sub := Dir{
		clus: chain[0]
		chain: chain
		buf: blk
	}
	set_entry(mut sub, 0, dot, attr_dir, chain[0], 0)
	set_entry(mut sub, 1, dotdot, attr_dir, parent, 0)
	if !write_cluster(chain[0], sub.buf, 0) {
		return false
	}
	set_entry(mut d, slot, key, attr_dir, chain[0], 0)
	if !d.flush_entry(slot) {
		return false
	}
	return fat_flush()
}

pub fn fs_rename(old_path string, new_path string) bool {
	op, ol := parent_and_leaf(old_path) or { return false }
	np, nl := parent_and_leaf(new_path) or { return false }
	nkey := to_83(nl) or { return false }
	mut od := dir_load(op) or { return false }
	oidx := find_entry(od, ol)
	if oidx < 0 {
		return false
	}
	e := dirent_at(od, oidx)
	if op == np {
		if find_entry(od, nl) >= 0 {
			return false
		}
		for j in 0 .. 11 {
			od.buf[oidx * 32 + j] = nkey[j]
		}
		return od.flush_entry(oidx)
	}
	if e.is_dir() {
		// a directory must not be moved inside itself
		abs, parts := split_path(new_path)
		for i in 1 .. parts.len {
			c := walk(abs, parts[..i]) or { return false }
			if c == e.cluster {
				return false
			}
		}
	}
	mut nd := dir_load(np) or { return false }
	if find_entry(nd, nl) >= 0 {
		return false
	}
	slot := nd.alloc_entry()
	if slot < 0 {
		return false
	}
	set_entry(mut nd, slot, nkey, e.attr, e.cluster, e.size)
	if !nd.flush_entry(slot) {
		return false
	}
	od.buf[oidx * 32] = 0xE5
	if !od.flush_entry(oidx) {
		return false
	}
	if e.is_dir() {
		// point ".." at the new parent
		mut sub := dir_load(e.cluster) or { return false }
		dotdot := to_83('..') or { return false }
		set_entry(mut sub, 1, dotdot, attr_dir, np, 0)
		if !sub.flush_entry(1) {
			return false
		}
	}
	return fat_flush()
}

pub fn fs_chdir(path string) bool {
	abs, parts := split_path(path)
	clus := walk(abs, parts) or { return false }
	// rebuild the display path
	mut stack := []string{}
	if !abs {
		_, cur := split_path(fs_cwd_path)
		for p in cur {
			stack << p
		}
	}
	for p in parts {
		if p == '.' {
			continue
		}
		if p == '..' {
			if stack.len > 0 {
				stack.delete_last()
			}
			continue
		}
		mut up := ''
		for i in 0 .. p.len {
			c := p[i]
			up += (if c >= `a` && c <= `z` { c - 32 } else { c }).ascii_str()
		}
		stack << up
	}
	fs_cwd = clus
	mut s := '/'
	for i, p in stack {
		s += p
		if i + 1 < stack.len {
			s += '/'
		}
	}
	fs_cwd_path = s
	return true
}
