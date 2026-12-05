// BASIC statements -> machine code.

pub struct LVal {
pub mut:
	ty   Ty
	slot int
	arr  bool
	n    int // number of indices (arrays)
	id   int
	pct  bool // integer (%) variable
}

fn (mut c Comp) stmt_list(in_if bool) ! {
	for {
		if c.at_eof() {
			return
		}
		if in_if && c.is_kw('ELSE') {
			return
		}
		if c.is_op(':') {
			c.next()
			continue
		}
		c.statement()!
		if c.need_reset {
			c.rt_call(rt_treset)
			c.need_reset = false
		}
		if c.is_op(':') || c.at_eof() || (in_if && c.is_kw('ELSE')) {
			continue
		}
		return error('Syntax error')
	}
}

fn (mut c Comp) at_stmt_end() bool {
	return c.at_eof() || c.is_op(':') || c.is_kw('ELSE')
}

fn (mut c Comp) statement() ! {
	t := c.cur()
	if t.kind == .ident && t.s == 'MID$' && c.toks[c.p + 1].kind == .op && c.toks[c.p + 1].s == '(' {
		c.stmt_mid_assign()!
		return
	}
	if t.kind == .ident {
		c.assignment()!
		return
	}
	if t.kind != .kw {
		return error('Syntax error')
	}
	c.next()
	match t.s {
		'REM' {}
		'LET' {
			c.assignment()!
		}
		'PRINT' {
			c.stmt_print()!
		}
		'INPUT' {
			c.stmt_input()!
		}
		'LINE' {
			if c.is_kw('INPUT') {
				c.next()
				c.stmt_line_input()!
			} else {
				c.stmt_line()!
			}
		}
		'IF' {
			c.stmt_if()!
		}
		'FOR' {
			c.stmt_for()!
		}
		'NEXT' {
			c.stmt_next()!
		}
		'WHILE' {
			c.stmt_while()!
		}
		'WEND' {
			c.stmt_wend()!
		}
		'GOTO' {
			c.stmt_goto()!
		}
		'GOSUB' {
			c.stmt_gosub()!
		}
		'RETURN' {
			c.a.gs_pop_jmp()
		}
		'ON' {
			c.stmt_on()!
		}
		'END' {
			if c.is_kw('IF') {
				c.next()
				c.stmt_end_if()!
			} else if c.is_kw('SELECT') {
				c.next()
				c.stmt_end_select()!
			} else {
				c.a.jmp(c.end_label)
			}
		}
		'DO' {
			c.stmt_do()!
		}
		'LOOP' {
			c.stmt_loop()!
		}
		'EXIT' {
			c.stmt_exit()!
		}
		'ELSEIF' {
			c.stmt_elseif()!
		}
		'ELSE' {
			c.stmt_block_else()!
		}
		'SELECT' {
			c.stmt_select()!
		}
		'CASE' {
			c.stmt_case()!
		}
		'RESUME' {
			c.stmt_resume()!
		}
		'ERROR' {
			c.stmt_error()!
		}
		'WRITE' {
			c.stmt_write()!
		}
		'ERASE' {
			c.stmt_erase()!
		}
		'GET' {
			c.stmt_get()!
		}
		'PUT' {
			c.stmt_put()!
		}
		'PLAY' {
			c.call_stmt(rt_play, 's', 1, 0.0)!
		}
		'BLOAD' {
			c.stmt_bload(rt_bload)!
		}
		'BLOADP' {
			c.stmt_bload(rt_bloadp)!
		}
		'BSAVE' {
			c.stmt_bsave(rt_bsave)!
		}
		'BSAVEP' {
			c.stmt_bsave(rt_bsavep)!
		}
		'CONST' {
			c.assignment()!
		}
		'RMDIR' {
			c.call_stmt(rt_rmdir, 's', 1, 0.0)!
		}
		'SLEEP' {
			c.stmt_sleep()!
		}
		'STOP' {
			c.rt_call(rt_stop)
		}
		'SYSTEM' {
			c.rt_call(rt_system)
		}
		'DIM' {
			c.stmt_dim()!
		}
		'DATA' {
			c.next() // payload token (handled by the data pre-pass)
		}
		'READ' {
			c.stmt_read()!
		}
		'RESTORE' {
			c.stmt_restore()!
		}
		'DEF' {
			c.stmt_def()!
		}
		'SWAP' {
			c.stmt_swap()!
		}
		'POKE', 'POKEW', 'POKEP', 'POKEPW', 'POKEPD' {
			c.stmt_poke(t.s)!
		}
		'OUT' {
			c.stmt_out()!
		}
		'CALL' {
			e := c.expr()!
			c.need_num(e)!
			c.a.cvttsd2si_rax()
			c.a.call_rax()
		}
		'CLS' {
			c.rt_call(rt_cls)
		}
		'BEEP' {
			c.rt_call(rt_beep)
		}
		'LOCATE' {
			c.call_stmt(rt_locate, 'nnn', 1, -1.0)!
		}
		'COLOR' {
			c.call_stmt(rt_color, 'nn', 1, -1.0)!
		}
		'SCREEN' {
			c.call_stmt(rt_screen, 'nnnn', 1, -1.0)!
		}
		'WIDTH' {
			c.call_stmt(rt_width, 'nn', 1, -1.0)!
		}
		'SOUND' {
			c.call_stmt(rt_sound, 'nn', 2, 0.0)!
		}
		'DELAY' {
			c.call_stmt(rt_delay, 'n', 1, 0.0)!
		}
		'RANDOMIZE' {
			c.call_stmt(rt_randomize, 'n', 0, -1.0)!
		}
		'PSET', 'PRESET' {
			c.stmt_pset(t.s == 'PRESET')!
		}
		'CIRCLE' {
			c.stmt_circle()!
		}
		'PAINT' {
			c.stmt_paint()!
		}
		'FILES' {
			c.call_stmt_s(rt_files)!
		}
		'LOAD' {
			c.call_stmt(rt_load, 's', 1, 0.0)!
		}
		'SAVE' {
			c.call_stmt(rt_save, 's', 1, 0.0)!
		}
		'RUN' {
			c.call_stmt_s(rt_run)!
		}
		'LIST' {
			c.call_stmt(rt_list, 'nn', 0, -1.0)!
		}
		'NEW' {
			c.rt_call(rt_new)
		}
		'KILL' {
			c.call_stmt(rt_kill, 's', 1, 0.0)!
		}
		'NAME' {
			c.stmt_name()!
		}
		'CHDIR', 'CD' {
			c.call_stmt(rt_chdir, 's', 1, 0.0)!
		}
		'MKDIR' {
			c.call_stmt(rt_mkdir, 's', 1, 0.0)!
		}
		'CLEAR' {
			c.rt_call(rt_clear)
		}
		'MOUNT' {
			c.call_stmt(rt_mount, 'n', 0, -1.0)!
		}
		'GUI' {
			c.rt_call(rt_gui)
		}
		'EDIT' {
			c.call_stmt_s(rt_edit)!
		}
		'OPEN' {
			c.stmt_open()!
		}
		'CLOSE' {
			c.stmt_close()!
		}
		'TRON', 'TROFF' {}
		'VIEW', 'CONT' {}
		else {
			return error('Syntax error')
		}
	}
}

// ---- helpers for simple statements ----
// Parse up to spec.len comma separated arguments (types from spec), fill
// missing optional ones with `dflt`, and call the runtime function.
fn (mut c Comp) call_stmt(idx int, spec string, nreq int, dflt f64) ! {
	mut types := []Ty{}
	mut i := 0
	for i < spec.len && !c.at_stmt_end() {
		if i > 0 {
			c.expect_op(',')!
		}
		want := if spec[i] == `s` { Ty.str } else { Ty.num }
		t := c.expr()!
		if t != want {
			return error('Type mismatch')
		}
		c.push_acc(t)
		types << t
		i++
	}
	if i < nreq {
		return error('Missing operand')
	}
	for i < spec.len {
		if spec[i] == `s` {
			c.a.mov_imm32(r_rax, 0)
			c.a.vs_push_rax()
			types << Ty.str
		} else {
			c.const_num(dflt)
			c.a.vs_push_xmm0()
			types << Ty.num
		}
		i++
	}
	c.rt_call_stack(idx, types)
}

// statement with one optional string argument (null pointer when absent)
fn (mut c Comp) call_stmt_s(idx int) ! {
	if c.at_stmt_end() {
		c.a.mov_imm32(r_rdi, 0)
		c.rt_call(idx)
		return
	}
	t := c.expr()!
	if t == .num {
		// RUN 100 style: pass a null string and let the line number go through xmm0
		c.a.mov_imm32(r_rdi, 0)
		c.rt_call(idx)
		return
	}
	c.a.mov_rdi_rax()
	c.rt_call(idx)
}

// ---- assignment ----
fn (mut c Comp) parse_lvalue() !LVal {
	t := c.next()
	if t.kind != .ident {
		return error('Syntax error')
	}
	name := t.s
	mut lv := LVal{
		ty: name_ty(name)
		pct: name.ends_with('%')
	}
	if c.is_op('(') && !(name in c.scope) {
		lv.arr = true
		lv.id = c.arr_id(name)
		c.push_int(lv.id)
		lv.n = c.parse_indices()!
	} else {
		lv.slot = c.var_slot(name)!
	}
	return lv
}

// value is in the accumulator (xmm0 / rax); store it into lv
fn (mut c Comp) assign_lval(lv LVal) {
	if lv.arr {
		c.push_acc(lv.ty)
		mut args := [Ty.str]
		for _ in 0 .. lv.n {
			args << Ty.num
		}
		args << lv.ty
		base := if lv.ty == .num { rt_aset1 } else { rt_asets1 }
		c.rt_call_stack(base + lv.n - 1, args)
		if lv.ty == .str {
			c.need_reset = true
		}
		return
	}
	if lv.pct {
		c.a.cvtsd2si_rax()
		c.a.cvtsi2sd_rax()
	}
	c.store_var(lv.slot, lv.ty)
}

fn (mut c Comp) assignment() ! {
	lv := c.parse_lvalue()!
	c.expect_op('=')!
	t := c.expr()!
	if t != lv.ty {
		return error('Type mismatch')
	}
	c.assign_lval(lv)
}

// ---- PRINT ----
fn (mut c Comp) stmt_print() ! {
	mut has_chan := false
	if c.is_op('#') {
		c.next()
		t := c.expr()!
		c.need_num(t)!
		c.rt_call(rt_set_out)
		c.expect_op(',')!
		has_chan = true
	}
	if c.is_kw('USING') {
		c.print_using()!
		if has_chan {
			c.rt_call(rt_clr_out)
		}
		c.need_reset = true
		return
	}
	mut newline := true
	for !c.at_stmt_end() {
		if c.is_op(';') {
			c.next()
			newline = false
			continue
		}
		if c.is_op(',') {
			c.next()
			c.rt_call(rt_print_comma)
			newline = false
			continue
		}
		tk := c.cur()
		if tk.kind == .ident && (tk.s == 'TAB' || tk.s == 'SPC') && c.toks[c.p + 1].kind == .op
			&& c.toks[c.p + 1].s == '(' {
			c.next()
			c.next()
			t := c.expr()!
			c.need_num(t)!
			c.expect_op(')')!
			c.rt_call(if tk.s == 'TAB' { rt_print_tab } else { rt_print_spc })
			newline = true
			continue
		}
		t := c.expr()!
		if t == .num {
			c.rt_call(rt_print_num)
		} else {
			c.a.mov_rdi_rax()
			c.rt_call(rt_print_str)
		}
		newline = true
	}
	if newline {
		c.rt_call(rt_print_nl)
	}
	if has_chan {
		c.rt_call(rt_clr_out)
	}
	c.need_reset = true
}

// ---- INPUT ----
fn (mut c Comp) stmt_input() ! {
	mut has_chan := false
	mut flag := 1 // print "? " after the prompt
	mut prompt_lit := -1
	if c.is_op('#') {
		c.next()
		t := c.expr()!
		c.need_num(t)!
		c.rt_call(rt_set_in)
		c.expect_op(',')!
		has_chan = true
	} else {
		if c.is_op(';') {
			c.next()
		}
		if c.cur().kind == .str {
			prompt_lit = c.a.lit_str(c.next().s)
			if c.is_op(';') {
				c.next()
			} else if c.is_op(',') {
				c.next()
				flag = 0
			} else {
				return error('Syntax error')
			}
		}
	}
	if prompt_lit >= 0 {
		c.a.mov_lit(r_rdi, prompt_lit)
	} else {
		c.a.mov_imm32(r_rdi, 0)
	}
	c.a.mov_imm32(r_rsi, u32(flag))
	c.rt_call(rt_input_start)
	for {
		lv := c.parse_lvalue()!
		if lv.ty == .num {
			c.rt_call(rt_input_n)
		} else {
			c.rt_call(rt_input_s)
		}
		c.assign_lval(lv)
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
	if has_chan {
		c.rt_call(rt_clr_in)
	}
}

fn (mut c Comp) stmt_line_input() ! {
	mut has_chan := false
	mut prompt_lit := -1
	if c.is_op('#') {
		c.next()
		t := c.expr()!
		c.need_num(t)!
		c.rt_call(rt_set_in)
		c.expect_op(',')!
		has_chan = true
	} else if c.cur().kind == .str {
		prompt_lit = c.a.lit_str(c.next().s)
		c.expect_op(';')!
	}
	lv := c.parse_lvalue()!
	if lv.ty != .str {
		return error('Type mismatch')
	}
	if prompt_lit >= 0 {
		c.a.mov_lit(r_rdi, prompt_lit)
	} else {
		c.a.mov_imm32(r_rdi, 0)
	}
	c.rt_call(rt_line_input)
	c.assign_lval(lv)
	if has_chan {
		c.rt_call(rt_clr_in)
	}
}

// ---- control flow ----
fn (mut c Comp) cond_jump_if_false(target int) ! {
	t := c.expr()!
	c.need_num(t)!
	if c.need_reset {
		c.a.vs_push_xmm0()
		c.rt_call(rt_treset)
		c.need_reset = false
		c.a.vs_pop_xmm(0)
	}
	c.a.xorpd(1, 1)
	c.a.ucomisd_rr(0, 1)
	c.a.jcc(cc_e, target)
}

fn (mut c Comp) then_part() ! {
	if c.cur().kind == .num {
		n := int(c.next().num)
		c.a.jmp(c.ref_line(n))
		return
	}
	c.stmt_list(true)!
}

fn (mut c Comp) stmt_if() ! {
	has_else_pending := false
	else_l := c.a.new_label()
	c.cond_jump_if_false(else_l)!
	if c.is_kw('THEN') {
		c.next()
	} else if c.is_kw('GOTO') {
		// IF x GOTO n
	} else {
		return error('Syntax error')
	}
	if c.is_kw('GOTO') {
		c.next()
		if c.cur().kind != .num {
			return error('Syntax error')
		}
		n := int(c.next().num)
		c.a.jmp(c.ref_line(n))
	} else if c.at_eof() && !has_else_pending {
		c.ifs << IfCtx{
			else_l: else_l
			end_l: c.a.new_label()
		}
		return
	} else {
		c.then_part()!
	}
	if c.is_kw('ELSE') {
		c.next()
		end_l := c.a.new_label()
		c.a.jmp(end_l)
		c.a.bind(else_l)
		c.then_part()!
		c.a.bind(end_l)
	} else {
		c.a.bind(else_l)
	}
}

fn (mut c Comp) emit_loop_cond(v int, lim int, stp int, cont int) {
	end_l := c.a.new_label()
	neg_l := c.a.new_label()
	c.a.movsd_load(0, slot_addr(v))
	c.a.movsd_load(1, slot_addr(lim))
	c.a.movsd_load(2, slot_addr(stp))
	c.a.xorpd(3, 3)
	c.a.ucomisd_rr(2, 3)
	c.a.jcc(cc_b, neg_l)
	c.a.ucomisd_rr(0, 1)
	c.a.jcc(cc_be, cont)
	c.a.jmp(end_l)
	c.a.bind(neg_l)
	c.a.ucomisd_rr(0, 1)
	c.a.jcc(cc_ae, cont)
	c.a.bind(end_l)
}

fn (mut c Comp) stmt_for() ! {
	t := c.next()
	if t.kind != .ident || is_str_name(t.s) {
		return error('Syntax error')
	}
	v := c.var_slot(t.s)!
	c.expect_op('=')!
	e := c.expr()!
	c.need_num(e)!
	c.a.movsd_store(slot_addr(v), 0)
	c.expect_kw('TO')!
	e2 := c.expr()!
	c.need_num(e2)!
	lim := c.new_slot()!
	c.a.movsd_store(slot_addr(lim), 0)
	stp := c.new_slot()!
	if c.is_kw('STEP') {
		c.next()
		e3 := c.expr()!
		c.need_num(e3)!
	} else {
		c.const_num(1.0)
	}
	c.a.movsd_store(slot_addr(stp), 0)
	body := c.a.new_label()
	exit := c.a.new_label()
	c.emit_loop_cond(v, lim, stp, body)
	c.a.jmp(exit)
	c.a.bind(body)
	c.fors << ForCtx{
		name: t.s
		var_slot: v
		limit_slot: lim
		step_slot: stp
		body: body
		exit: exit
	}
}

fn (mut c Comp) stmt_next() ! {
	for {
		if c.fors.len == 0 {
			return error('NEXT without FOR')
		}
		mut name := ''
		if c.cur().kind == .ident {
			name = c.next().s
		}
		ctx := c.fors.last()
		if name != '' && name != ctx.name {
			return error('NEXT without FOR')
		}
		c.fors.delete_last()
		c.a.movsd_load(0, slot_addr(ctx.var_slot))
		c.a.sse_rm(0x58, 0, slot_addr(ctx.step_slot))
		c.a.movsd_store(slot_addr(ctx.var_slot), 0)
		c.emit_loop_cond(ctx.var_slot, ctx.limit_slot, ctx.step_slot, ctx.body)
		c.a.bind(ctx.exit)
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
}

fn (mut c Comp) stmt_while() ! {
	cond := c.a.new_label()
	exit := c.a.new_label()
	c.a.bind(cond)
	c.cond_jump_if_false(exit)!
	c.whiles << WhileCtx{cond, exit}
}

fn (mut c Comp) stmt_wend() ! {
	if c.whiles.len == 0 {
		return error('WEND without WHILE')
	}
	w := c.whiles.last()
	c.whiles.delete_last()
	c.a.jmp(w.cond)
	c.a.bind(w.exit)
}

fn (mut c Comp) line_target() !int {
	if c.cur().kind != .num {
		return error('Syntax error')
	}
	n := int(c.next().num)
	return c.ref_line(n)
}

fn (mut c Comp) stmt_goto() ! {
	c.a.jmp(c.line_target()!)
}

fn (mut c Comp) emit_gosub(target int) {
	ret := c.a.new_label()
	c.a.lea_rax_label(ret)
	c.a.gs_push_rax()
	c.a.jmp(target)
	c.a.bind(ret)
}

fn (mut c Comp) stmt_gosub() ! {
	c.emit_gosub(c.line_target()!)
}

fn (mut c Comp) stmt_on() ! {
	if c.is_kw('ERROR') {
		c.stmt_on_error()!
		return
	}
	t := c.expr()!
	c.need_num(t)!
	c.a.cvttsd2si_rax()
	is_gosub := if c.is_kw('GOSUB') {
		true
	} else if c.is_kw('GOTO') {
		false
	} else {
		return error('Syntax error')
	}
	c.next()
	done := c.a.new_label()
	mut i := 1
	for {
		target := c.line_target()!
		next_l := c.a.new_label()
		c.a.cmp_rax_imm8(i)
		c.a.jcc(cc_ne, next_l)
		if is_gosub {
			c.emit_gosub(target)
			c.a.jmp(done)
		} else {
			c.a.jmp(target)
		}
		c.a.bind(next_l)
		i++
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
	c.a.bind(done)
}

// ---- DIM / DATA / READ / DEF / SWAP ----
fn (mut c Comp) stmt_dim() ! {
	for {
		t := c.next()
		if t.kind != .ident {
			return error('Syntax error')
		}
		id := c.arr_id(t.s)
		c.push_int(id)
		c.push_int(if is_str_name(t.s) { 1 } else { 0 })
		n := c.parse_indices()!
		mut args := [Ty.str, Ty.str]
		for _ in 0 .. n {
			args << Ty.num
		}
		for _ in n .. 3 {
			c.const_num(-1.0)
			c.a.vs_push_xmm0()
			args << Ty.num
		}
		c.rt_call_stack(rt_dim, args)
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
}

fn (mut c Comp) stmt_read() ! {
	for {
		lv := c.parse_lvalue()!
		if lv.ty == .num {
			c.rt_call(rt_read_n)
		} else {
			c.rt_call(rt_read_s)
		}
		c.assign_lval(lv)
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
}

fn (mut c Comp) stmt_restore() ! {
	mut off := 0
	if c.cur().kind == .num {
		n := int(c.next().num)
		off = c.data_offset_from(n)
	}
	c.a.mov_imm32(r_rdi, u32(off))
	c.rt_call(rt_restore)
}

// offset in the data table of the first DATA item at or after `line`
fn (mut c Comp) data_offset_from(line int) int {
	mut best_line := 1 << 30
	mut best_off := c.data_tab.len
	for l, off in c.data_off {
		if l >= line && l < best_line {
			best_line = l
			best_off = off
		}
	}
	return best_off
}

fn (mut c Comp) stmt_def() ! {
	if c.is_kw('SEG') {
		c.next()
		if c.is_op('=') {
			c.next()
			t := c.expr()!
			c.need_num(t)!
			c.a.cvttsd2si_eax()
			c.a.store32_eax(u32(ctl_defseg))
		} else {
			c.a.store_imm32(u32(ctl_defseg), 0)
		}
		return
	}
	t := c.next()
	if t.kind != .ident || !t.s.starts_with('FN') {
		return error('Syntax error')
	}
	mut params := []string{}
	if c.is_op('(') {
		c.next()
		for {
			p := c.next()
			if p.kind != .ident {
				return error('Syntax error')
			}
			params << p.s
			if c.is_op(',') {
				c.next()
				continue
			}
			break
		}
		c.expect_op(')')!
	}
	c.expect_op('=')!
	mut body := []Token{}
	for !c.at_eof() && !c.is_op(':') {
		body << c.next()
	}
	body << Token{
		kind: .eof
	}
	c.fns[t.s] = FnDefC{params, body}
}

fn (mut c Comp) stmt_swap() ! {
	a := c.next()
	c.expect_op(',')!
	b := c.next()
	if a.kind != .ident || b.kind != .ident || name_ty(a.s) != name_ty(b.s) {
		return error('Type mismatch')
	}
	sa := c.var_slot(a.s)!
	sb := c.var_slot(b.s)!
	// swap 64-bit slots through rax / rcx
	c.a.load64(r_rax, slot_addr(sa))
	c.a.load64(r_rcx, slot_addr(sb))
	c.a.store64(slot_addr(sa), r_rcx)
	c.a.store64(slot_addr(sb), r_rax)
}

// ---- POKE / OUT ----
fn (mut c Comp) stmt_poke(kind string) ! {
	t := c.expr()!
	c.need_num(t)!
	c.a.vs_push_xmm0()
	c.expect_op(',')!
	v := c.expr()!
	c.need_num(v)!
	c.a.cvttsd2si_rcx()
	c.a.vs_pop_xmm(0)
	c.a.cvttsd2si_rax()
	if kind == 'POKE' || kind == 'POKEW' {
		c.a.load32(r_rdx, u32(ctl_defseg))
		c.a.code << [u8(0x48), 0xC1, 0xE2, 0x04] // shl rdx, 4
		c.a.code << [u8(0x48), 0x01, 0xD0] // add rax, rdx
	}
	match kind {
		'POKE', 'POKEP' {
			c.a.code << [u8(0x88), 0x08] // mov [rax], cl
		}
		'POKEW', 'POKEPW' {
			c.a.code << [u8(0x66), 0x89, 0x08] // mov [rax], cx
		}
		else {
			c.a.code << [u8(0x89), 0x08] // mov [rax], ecx
		}
	}
}

fn (mut c Comp) stmt_out() ! {
	t := c.expr()!
	c.need_num(t)!
	c.a.vs_push_xmm0()
	c.expect_op(',')!
	v := c.expr()!
	c.need_num(v)!
	c.a.cvttsd2si_rcx()
	c.a.vs_pop_xmm(0)
	c.a.cvttsd2si_rax()
	c.a.code << [u8(0x89), 0xC2] // mov edx, eax
	c.a.code << [u8(0x89), 0xC8] // mov eax, ecx
	c.a.code << [u8(0xEE)] // out dx, al
}

// ---- graphics ----
fn (mut c Comp) parse_point() ! {
	c.expect_op('(')!
	x := c.expr()!
	c.need_num(x)!
	c.a.vs_push_xmm0()
	c.expect_op(',')!
	y := c.expr()!
	c.need_num(y)!
	c.a.vs_push_xmm0()
	c.expect_op(')')!
}

fn (mut c Comp) push_const(v f64) {
	c.const_num(v)
	c.a.vs_push_xmm0()
}

fn (mut c Comp) optional_arg(dflt f64) ! {
	if c.is_op(',') {
		c.next()
		if c.is_op(',') || c.at_stmt_end() {
			c.push_const(dflt)
		} else {
			t := c.expr()!
			c.need_num(t)!
			c.a.vs_push_xmm0()
		}
	} else {
		c.push_const(dflt)
	}
}

fn (mut c Comp) stmt_pset(reset bool) ! {
	c.parse_point()!
	c.optional_arg(-1.0)!
	c.rt_call_stack(if reset { rt_preset } else { rt_pset }, [Ty.num, Ty.num, Ty.num])
}

fn (mut c Comp) stmt_line() ! {
	if c.is_op('(') {
		c.parse_point()!
	} else {
		c.push_const(-99999.0)
		c.push_const(-99999.0)
	}
	c.expect_op('-')!
	c.parse_point()!
	c.optional_arg(-1.0)!
	mut mode := 0.0
	if c.is_op(',') {
		c.next()
		b := c.next()
		if b.kind == .ident && b.s == 'B' {
			mode = 1.0
		} else if b.kind == .ident && b.s == 'BF' {
			mode = 2.0
		} else {
			return error('Syntax error')
		}
	}
	c.push_const(mode)
	c.rt_call_stack(rt_line, [Ty.num, Ty.num, Ty.num, Ty.num, Ty.num, Ty.num])
}

fn (mut c Comp) stmt_circle() ! {
	c.parse_point()!
	c.expect_op(',')!
	r := c.expr()!
	c.need_num(r)!
	c.a.vs_push_xmm0()
	c.optional_arg(-1.0)! // colour
	c.optional_arg(-1.0)! // start angle
	c.optional_arg(-1.0)! // end angle
	c.optional_arg(-1.0)! // aspect ratio
	c.rt_call_stack(rt_circle, [Ty.num, Ty.num, Ty.num, Ty.num, Ty.num, Ty.num, Ty.num])
}

fn (mut c Comp) stmt_paint() ! {
	c.parse_point()!
	c.optional_arg(-1.0)!
	c.optional_arg(-1.0)!
	c.rt_call_stack(rt_paint, [Ty.num, Ty.num, Ty.num, Ty.num])
}

// ---- files ----
fn (mut c Comp) stmt_name() ! {
	a := c.expr()!
	c.need_str(a)!
	c.a.vs_push_rax()
	c.expect_kw('AS')!
	b := c.expr()!
	c.need_str(b)!
	c.a.vs_push_rax()
	c.rt_call_stack(rt_name, [Ty.str, Ty.str])
}

fn (mut c Comp) stmt_open() ! {
	f := c.expr()!
	c.need_str(f)!
	c.a.vs_push_rax()
	c.expect_kw('FOR')!
	m := c.next()
	mode := match m.s {
		'INPUT' { 0.0 }
		'OUTPUT' { 1.0 }
		'APPEND' { 2.0 }
		else { return error('Syntax error') }
	}
	c.push_const(mode)
	c.expect_kw('AS')!
	if c.is_op('#') {
		c.next()
	}
	n := c.expr()!
	c.need_num(n)!
	c.a.vs_push_xmm0()
	c.rt_call_stack(rt_open, [Ty.str, Ty.num, Ty.num])
}

fn (mut c Comp) stmt_close() ! {
	if c.at_stmt_end() {
		c.const_num(-1.0)
		c.rt_call(rt_close)
		return
	}
	for {
		if c.is_op('#') {
			c.next()
		}
		n := c.expr()!
		c.need_num(n)!
		c.rt_call(rt_close)
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
}
