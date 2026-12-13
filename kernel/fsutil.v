// Path helpers and recursive operations shared by the Terminal and Files apps.

// Turn p (relative to cwd) into a clean absolute upper-case path.
fn norm_path(cwd string, p string) string {
	mut stack := []string{}
	if !(p.len > 0 && (p[0] == `/` || p[0] == `\\`)) {
		_, c := split_path(cwd)
		for x in c {
			stack << x
		}
	}
	_, parts := split_path(p)
	for x in parts {
		if x == '..' {
			if stack.len > 0 {
				stack.delete_last()
			}
		} else if x != '.' {
			stack << str_upper(x)
		}
	}
	mut out := ''
	for x in stack {
		out += '/' + x
	}
	return if out == '' { '/' } else { out }
}

fn is_directory(path string) bool {
	e := fs_stat(path) or { return false }
	return e.is_dir()
}

fn inside(path string, dir string) bool {
	return path == dir || dir == '/' || path.starts_with(dir + '/')
}

// Copy a file or a whole directory tree. Both paths are absolute.
fn copy_path(src string, dst string, depth int) bool {
	e := fs_stat(src) or { return false }
	if !e.is_dir() {
		if src == dst {
			return false
		}
		data := fs_read_file(src) or { return false }
		return fs_write_file(dst, data)
	}
	if depth > 12 || inside(dst, src) {
		return false
	}
	if !is_directory(dst) && !fs_mkdir(dst) {
		return false
	}
	list := fs_list(src) or { return false }
	for f in list {
		if f.name != '.' && f.name != '..' {
			if !copy_path(join_path(src, f.name), join_path(dst, f.name), depth + 1) {
				return false
			}
		}
	}
	return true
}

fn remove_tree(path string, depth int) bool {
	if path == '/' || depth > 12 {
		return false
	}
	if is_directory(path) {
		list := fs_list(path) or { return false }
		for f in list {
			if f.name != '.' && f.name != '..' {
				if !remove_tree(join_path(path, f.name), depth + 1) {
					return false
				}
			}
		}
	}
	return fs_delete(path)
}
