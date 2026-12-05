// BASIC program store and the compile driver (source -> ELF image).

pub struct ProgLine {
pub mut:
	num  int
	text string
}

__global prog []ProgLine

pub fn prog_find(n int) int {
	for i, l in prog {
		if l.num == n {
			return i
		}
	}
	return -1
}

pub fn prog_set(n int, text string) {
	i := prog_find(n)
	if i >= 0 {
		prog[i].text = text
		return
	}
	mut at := prog.len
	for j, l in prog {
		if l.num > n {
			at = j
			break
		}
	}
	prog.insert(at, ProgLine{n, text})
}

pub fn prog_delete(n int) {
	i := prog_find(n)
	if i >= 0 {
		prog.delete(i)
	}
}

pub fn prog_clear() {
	prog = []ProgLine{}
}

// ---- DATA pre-pass ----
fn data_u32(mut t []u8, v u32) {
	t << u8(v & 0xFF)
	t << u8((v >> 8) & 0xFF)
	t << u8((v >> 16) & 0xFF)
	t << u8((v >> 24) & 0xFF)
}

fn data_add(mut t []u8, item string, quoted bool) {
	if !quoted {
		v, n := parse_num(item)
		if n > 0 && n == item.len {
			data_u32(mut t, 0)
			data_u32(mut t, 0)
			bits := unsafe { *(&u64(&v)) }
			data_u32(mut t, u32(bits & 0xFFFFFFFF))
			data_u32(mut t, u32(bits >> 32))
			return
		}
	}
	data_u32(mut t, 1)
	data_u32(mut t, u32(item.len))
	for i in 0 .. item.len {
		t << item[i]
	}
	for t.len % 4 != 0 {
		t << 0
	}
}

fn parse_data_line(mut t []u8, s string) {
	mut i := 0
	for i < s.len {
		for i < s.len && (s[i] == ` ` || s[i] == `\t`) {
			i++
		}
		if i >= s.len {
			break
		}
		if s[i] == `"` {
			mut j := i + 1
			mut item := ''
			for j < s.len && s[j] != `"` {
				item += u8(s[j]).ascii_str()
				j++
			}
			data_add(mut t, item, true)
			i = j + 1
			for i < s.len && s[i] != `,` {
				i++
			}
			i++
		} else {
			mut j := i
			for j < s.len && s[j] != `,` {
				j++
			}
			mut item := s[i..j]
			for item.len > 0 && (item[item.len - 1] == ` ` || item[item.len - 1] == `\t`) {
				item = item[..item.len - 1]
			}
			data_add(mut t, item, false)
			i = j + 1
		}
	}
}

fn (mut c Comp) data_pre_pass(lines []ProgLine) ! {
	mut t := []u8{}
	for l in lines {
		toks := lex(l.text) or { continue }
		mut i := 0
		for i + 1 < toks.len {
			if toks[i].kind == .kw && toks[i].s == 'DATA' && toks[i + 1].kind == .str {
				if l.num !in c.data_off {
					c.data_off[l.num] = t.len
				}
				parse_data_line(mut t, toks[i + 1].s)
			}
			i++
		}
	}
	c.data_tab = t.clone()
	// literal pool starts with [size u64][items...]; offset 0 is the table
	mut pool := []u8{}
	n := u64(t.len)
	for k in 0 .. 8 {
		pool << u8((n >> u64(k * 8)) & 0xFF)
	}
	pool << t
	// line table for ON ERROR / RESUME: [count u32] then (line u32, address u32)*
	for pool.len % 8 != 0 {
		pool << 0
	}
	c.errtab_off = pool.len
	data_u32(mut pool, u32(lines.len))
	mut refs := []LabRef{}
	for l in lines {
		data_u32(mut pool, u32(l.num))
		refs << LabRef{pool.len, c.line_label(l.num)}
		data_u32(mut pool, 0)
	}
	c.a.lits = pool
	c.a.lab_refs = refs
}

// ---- compile driver ----
fn (mut c Comp) begin() {
	c.a = Asm{}
	c.p = 0
	c.line = 0
	c.line_labels = map[int]int{}
	c.line_bound = map[int]bool{}
	c.line_refs = []int{}
	c.fors = []ForCtx{}
	c.whiles = []WhileCtx{}
	c.loops = []LoopCtx{}
	c.ifs = []IfCtx{}
	c.sels = []SelCtx{}
	c.data_off = map[int]int{}
	c.data_tab = []u8{}
	c.need_reset = false
	c.fn_depth = 0
	c.scope = map[string]int{}
	c.end_label = c.a.new_label()
	c.errtab_off = -1
}

fn (mut c Comp) prologue() {
	c.a.push_r(r_rbx)
	c.a.push_r(r_rbp)
	c.a.push_r(12)
	c.a.push_r(13)
	c.a.push_r(14)
	c.a.push_r(15)
	c.a.sub_rsp(8)
	c.a.mov_imm32(12, u32(vstack_addr))
	c.a.mov_imm32(13, u32(gstack_addr))
	c.a.store_rsp(u32(ctl_rsp))
	c.a.mov_lit(r_rdi, 0) // data table
	c.rt_call(rt_dinit)
	if c.errtab_off >= 0 {
		c.a.mov_lit(r_rdi, c.errtab_off)
	} else {
		c.a.mov_imm32(r_rdi, 0)
	}
	c.rt_call(rt_errtab)
}

fn (mut c Comp) epilogue() {
	c.a.bind(c.end_label)
	c.a.add_rsp(8)
	c.a.pop_r(15)
	c.a.pop_r(14)
	c.a.pop_r(13)
	c.a.pop_r(12)
	c.a.pop_r(r_rbp)
	c.a.pop_r(r_rbx)
	c.a.ret()
}

fn (mut c Comp) compile_line(num int, text string, direct bool) ! {
	c.line = num
	if !direct {
		l := c.line_label(num)
		c.a.bind(l)
		c.line_bound[num] = true
	}
	c.a.store_imm32(u32(ctl_line), u32(num))
	skip := c.a.new_label()
	c.a.cmp_byte_abs(u32(ctl_poll), 0)
	c.a.jcc(cc_e, skip)
	c.rt_call(rt_poll)
	c.a.bind(skip)
	c.toks = lex(text)!
	c.p = 0
	c.stmt_list(false)!
}

fn (mut c Comp) finish_image() ![]u8 {
	if c.fors.len > 0 {
		return error('FOR without NEXT')
	}
	if c.whiles.len > 0 {
		return error('WHILE without WEND')
	}
	for n in c.line_refs {
		if !c.line_bound[n] {
			return error('Undefined line number ${n}')
		}
	}
	c.epilogue()
	body := c.a.finish(prog_base + 120)!
	return elf_wrap(body, 0)
}

// Compile the whole stored program. Variables are reset (as for RUN).
pub fn compile_program() ![]u8 {
	comp_symbols_reset()
	bc.begin()
	bc.data_pre_pass(prog)!
	bc.prologue()
	for l in prog {
		bc.compile_line(l.num, l.text, false) or { return error('${err.msg()} in ${l.num}') }
	}
	return bc.finish_image()
}

// Compile one immediate-mode statement line; symbols persist.
pub fn compile_direct(text string) ![]u8 {
	bc.begin()
	bc.a.lits = []u8{len: 8}
	bc.prologue()
	bc.compile_line(0, text, true)!
	return bc.finish_image()
}
