// Terminal window: a small shell over the file system.

const term_max_lines = 300

fn term_init(mut w Window) {
	w.path = if is_directory('/HOME') { '/HOME' } else { '/' }
	w.lines = ['PC-V Terminal - type "help"']
	w.entry = ''
}

fn term_dims(w &Window) (int, int) {
	return (content_w(w) - 8) / 8, (content_h(w) - 4) / 16
}

fn term_print(mut w Window, s string) {
	cols, _ := term_dims(w)
	mut rest := s
	for rest.len > cols {
		w.lines << rest[..cols]
		rest = rest[cols..]
	}
	w.lines << rest
	for w.lines.len > term_max_lines {
		w.lines.delete(0)
	}
}

fn term_draw(w &Window, active bool) {
	cx := content_x(w)
	cy := content_y(w)
	cols, rows := term_dims(w)
	fill_rect(cx, cy, content_w(w), content_h(w), 0)
	// scrollback followed by the input line (wrapped)
	mut all := w.lines.clone()
	mut inp := '${w.path}> ${w.entry}' + if active { '_' } else { '' }
	for inp.len > cols {
		all << inp[..cols]
		inp = inp[cols..]
	}
	all << inp
	mut first := all.len - rows - w.scroll
	if first < 0 {
		first = 0
	}
	for r in 0 .. rows {
		if first + r >= all.len {
			break
		}
		draw_text(cx + 4, cy + 2 + r * 16, all[first + r], col_light, 0, false)
	}
}

fn term_list(mut w Window, path string) {
	e := fs_stat(path) or {
		term_print(mut w, 'ls: not found: ${path}')
		return
	}
	if !e.is_dir() {
		term_print(mut w, '${e.name}  ${e.size}')
		return
	}
	list := sorted_entries(path)
	for f in list {
		if f.name == '..' {
			continue
		}
		mut n := f.name
		for n.len < 14 {
			n += ' '
		}
		term_print(mut w, n + if f.is_dir() { '<DIR>' } else { '${f.size}' })
	}
	term_print(mut w, '${fat_free_bytes() / 1024} KiB free')
}

fn term_complete(mut w Window) {
	mut i := w.entry.len
	for i > 0 && w.entry[i - 1] != ` ` && w.entry[i - 1] != `/` {
		i--
	}
	pre := str_upper(w.entry[i..])
	mut j := i
	for j > 0 && w.entry[j - 1] != ` ` {
		j--
	}
	dir := norm_path(w.path, w.entry[j..i])
	mut hits := []DirEnt{}
	for f in sorted_entries(dir) {
		if f.name != '..' && f.name.starts_with(pre) {
			hits << f
		}
	}
	if hits.len == 1 {
		w.entry = w.entry[..i] + hits[0].name + if hits[0].is_dir() { '/' } else { ' ' }
	} else if hits.len > 1 {
		mut s := ''
		for f in hits {
			s += f.name + '  '
		}
		term_print(mut w, s)
	}
}

// Returns a window to open afterwards ('' = none). Opening is left to the
// caller because it may move the window list.
fn term_exec(mut w Window, line string) (string, AppKind) {
	mut args := []string{}
	for a in line.split(' ') {
		if a != '' {
			args << a
		}
	}
	if args.len == 0 {
		return '', AppKind.terminal
	}
	cmd := str_upper(args[0])
	a1 := if args.len > 1 { norm_path(w.path, args[1]) } else { '' }
	mut a2 := if args.len > 2 { norm_path(w.path, args[2]) } else { '' }
	need := match cmd {
		'CAT', 'TYPE', 'MKDIR', 'RMDIR', 'RM', 'DEL', 'TOUCH', 'EDIT', 'RUN' { 2 }
		'CP', 'COPY', 'MV', 'REN' { 3 }
		else { 1 }
	}
	if args.len < need {
		term_print(mut w, '${args[0]}: missing name')
		return '', AppKind.terminal
	}
	match cmd {
		'HELP' {
			for s in ['ls [dir]   cd [dir]   pwd      cat file',
				'mkdir d    rmdir d    touch f  rm [-r] name',
				'cp a b     mv a b     echo text [> file]',
				'edit file  run file   files    free  date',
				'icon name file.bmp | reset   (desktop picture)',
				'clear      exit       (Tab: complete names)'] {
				term_print(mut w, s)
			}
		}
		'LS', 'DIR' {
			term_list(mut w, if a1 == '' { w.path } else { a1 })
		}
		'CD' {
			p := if a1 == '' { '/' } else { a1 }
			if is_directory(p) {
				w.path = p
			} else {
				term_print(mut w, 'cd: no such directory')
			}
		}
		'PWD' {
			term_print(mut w, w.path)
		}
		'CAT', 'TYPE' {
			if data := fs_read_file(a1) {
				mut cur := []u8{}
				for b in data {
					if b == `\n` {
						term_print(mut w, cur.bytestr())
						cur = []u8{}
					} else if b != `\r` {
						cur << if b < 32 { u8(` `) } else { b }
					}
					if cur.len > 1000 {
						break
					}
				}
				if cur.len > 0 {
					term_print(mut w, cur.bytestr())
				}
			} else {
				term_print(mut w, 'cat: cannot read')
			}
		}
		'MKDIR' {
			if !fs_mkdir(a1) {
				term_print(mut w, 'mkdir: failed (8.3 name? exists?)')
			}
		}
		'RMDIR' {
			if !is_directory(a1) || inside(w.path, a1) || !fs_delete(a1) {
				term_print(mut w, 'rmdir: failed (not empty?)')
			}
		}
		'TOUCH' {
			if !fs_exists(a1) && !fs_write_file(a1, []u8{}) {
				term_print(mut w, 'touch: failed')
			}
		}
		'RM', 'DEL' {
			rec := args[1] == '-r'
			p := if rec && args.len > 2 { a2 } else { a1 }
			ok := if rec {
				args.len > 2 && !inside(w.path, p) && remove_tree(p, 0)
			} else {
				!is_directory(p) && fs_delete(p)
			}
			if !ok {
				term_print(mut w, 'rm: failed (directories need -r)')
			}
		}
		'CP', 'COPY', 'MV', 'REN' {
			if is_directory(a2) {
				a2 = join_path(a2, base_name(a1))
			}
			move := cmd == 'MV' || cmd == 'REN'
			ok := if move {
				!inside(w.path, a1) && fs_rename(a1, a2)
			} else {
				copy_path(a1, a2, 0)
			}
			if !ok {
				term_print(mut w, '${args[0]}: failed (target exists?)')
			}
		}
		'ECHO' {
			mut text := []string{}
			mut out := ''
			for i := 1; i < args.len; i++ {
				if args[i] == '>' && i + 1 < args.len {
					out = norm_path(w.path, args[i + 1])
					break
				}
				text << args[i]
			}
			s := text.join(' ')
			if out == '' {
				term_print(mut w, s)
			} else {
				mut data := []u8{}
				for i in 0 .. s.len {
					data << s[i]
				}
				data << `\r`
				data << `\n`
				if !fs_write_file(out, data) {
					term_print(mut w, 'echo: write failed')
				}
			}
		}
		'EDIT' {
			return a1, AppKind.notepad
		}
		'FILES' {
			return w.path, AppKind.files
		}
		'RUN' {
			if fs_exists(a1) && (has_ext(a1, '.BAS') || has_ext(a1, '.ELF')) {
				old := fs_cwd_path
				fs_chdir(w.path)
				gui_run_fullscreen(a1)
				fs_chdir(old)
			} else {
				term_print(mut w, 'run: need a .BAS or .ELF file')
			}
		}
		'FREE' {
			term_print(mut w, '${fat_free_bytes() / 1024} KiB of ${fat_total_bytes() / 1024} KiB free')
		}
		'DATE' {
			t := rtc_now()
			term_print(mut w, '${t.year}-${pad2(t.month)}-${pad2(t.day)} ${pad2(t.hour)}:${pad2(t.min)}')
		}
		'CLEAR', 'CLS' {
			w.lines = []string{}
		}
		'EXIT' {
			return 'EXIT', AppKind.terminal
		}
		'ICON' {
			i := if args.len > 2 { icon_index(args[1]) } else { -1 }
			if i < 0 {
				term_print(mut w, 'usage: icon <name> <file.bmp|reset>')
				term_print(mut w, icon_names.join(' '))
			} else if str_upper(args[2]) == 'RESET' {
				icon_reset(i)
			} else if !icon_set(i, a2) {
				term_print(mut w, 'icon: not a usable BMP')
			}
		}
		else {
			if path := find_program(args[0]) {
				gui_run_fullscreen(norm_path('/', path))
			} else {
				term_print(mut w, '${args[0]}: unknown command')
			}
		}
	}
	return '', AppKind.terminal
}

fn term_key(i int, k int) {
	mut w := unsafe { &wins[i] }
	_, rows := term_dims(w)
	match k {
		13, 10 {
			line := w.entry
			w.entry = ''
			w.scroll = 0
			term_print(mut w, '${w.path}> ${line}')
			if line != '' {
				w.hist << line
			}
			w.hpos = w.hist.len
			arg, kind := term_exec(mut w, line)
			refresh_all_files()
			if arg == 'EXIT' {
				close_window(i)
			} else if arg != '' {
				open_window(kind, arg)
			}
		}
		8 {
			if w.entry.len > 0 {
				w.entry = w.entry[..w.entry.len - 1]
			}
		}
		9 {
			term_complete(mut w)
		}
		27 {
			w.entry = ''
		}
		key_up {
			if w.hpos > 0 {
				w.hpos--
				w.entry = w.hist[w.hpos]
			}
		}
		key_down {
			if w.hpos < w.hist.len {
				w.hpos++
				w.entry = if w.hpos < w.hist.len { w.hist[w.hpos] } else { '' }
			}
		}
		key_pgup {
			if w.scroll + rows <= w.lines.len {
				w.scroll += rows - 1
			}
		}
		key_pgdn {
			w.scroll = if w.scroll > rows - 1 { w.scroll - rows + 1 } else { 0 }
		}
		else {
			if k >= 32 && k < 127 && w.entry.len < 200 {
				w.entry += u8(k).ascii_str()
				w.scroll = 0
			}
		}
	}
}
