// More BASIC statements: DO/LOOP, EXIT, block IF, SELECT CASE, PRINT USING,
// ON ERROR / RESUME / ERROR, PLAY, BLOAD/BSAVE, GET/PUT, WRITE, MID$ =, ERASE.

// ---- conditions ----
fn (mut c Comp) cond_jump(target int, when_true bool) ! {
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
	c.a.jcc(if when_true { cc_ne } else { cc_e }, target)
}

// ---- DO / LOOP / EXIT ----
fn (mut c Comp) stmt_do() ! {
	top := c.a.new_label()
	exit := c.a.new_label()
	c.a.bind(top)
	if c.is_kw('WHILE') || c.is_kw('UNTIL') {
		until := c.next().s == 'UNTIL'
		c.cond_jump(exit, until)!
	}
	c.loops << LoopCtx{top, exit}
}

fn (mut c Comp) stmt_loop() ! {
	if c.loops.len == 0 {
		return error('LOOP without DO')
	}
	ctx := c.loops.last()
	c.loops.delete_last()
	if c.is_kw('WHILE') || c.is_kw('UNTIL') {
		until := c.next().s == 'UNTIL'
		c.cond_jump(ctx.top, !until)!
	} else {
		c.a.jmp(ctx.top)
	}
	c.a.bind(ctx.exit)
}

fn (mut c Comp) stmt_exit() ! {
	t := c.next()
	if t.kind != .kw {
		return error('Syntax error')
	}
	match t.s {
		'FOR' {
			if c.fors.len == 0 {
				return error('EXIT FOR outside FOR')
			}
			c.a.jmp(c.fors.last().exit)
		}
		'DO' {
			if c.loops.len == 0 {
				return error('EXIT DO outside DO')
			}
			c.a.jmp(c.loops.last().exit)
		}
		'WHILE' {
			if c.whiles.len == 0 {
				return error('EXIT WHILE outside WHILE')
			}
			c.a.jmp(c.whiles.last().exit)
		}
		else {
			return error('Syntax error')
		}
	}
}

// ---- block IF ----
fn (mut c Comp) stmt_elseif() ! {
	if c.ifs.len == 0 {
		return error('ELSEIF without IF')
	}
	i := c.ifs.len - 1
	c.a.jmp(c.ifs[i].end_l)
	c.a.bind(c.ifs[i].else_l)
	nl := c.a.new_label()
	c.ifs[i].else_l = nl
	c.cond_jump(nl, false)!
	c.expect_kw('THEN')!
}

fn (mut c Comp) stmt_block_else() ! {
	if c.ifs.len == 0 {
		return error('ELSE without IF')
	}
	i := c.ifs.len - 1
	c.a.jmp(c.ifs[i].end_l)
	c.a.bind(c.ifs[i].else_l)
	c.ifs[i].has_else = true
}

fn (mut c Comp) stmt_end_if() ! {
	if c.ifs.len == 0 {
		return error('END IF without IF')
	}
	ctx := c.ifs.last()
	c.ifs.delete_last()
	if !ctx.has_else {
		c.a.bind(ctx.else_l)
	}
	c.a.bind(ctx.end_l)
}

// ---- SELECT CASE ----
fn (mut c Comp) stmt_select() ! {
	c.expect_kw('CASE')!
	t := c.expr()!
	slot := c.new_slot()!
	if t == .num {
		c.a.movsd_store(slot_addr(slot), 0)
	} else {
		c.store_var(slot, .str)
	}
	c.sels << SelCtx{
		slot: slot
		ty: t
		end_l: c.a.new_label()
		next_l: -1
	}
}

fn rel_cc(op string, is_str bool) !int {
	return match op {
		'=' { cc_e }
		'<>' { cc_ne }
		'<' { if is_str { cc_l } else { cc_b } }
		'>' { if is_str { cc_g } else { cc_a } }
		'<=' { if is_str { cc_le } else { cc_be } }
		'>=' { if is_str { cc_ge } else { cc_ae } }
		else { return error('Syntax error') }
	}
}

fn (mut c Comp) case_alt(si int, body int) ! {
	slot := c.sels[si].slot
	ty := c.sels[si].ty
	if ty == .str {
		mut op := '='
		if c.is_kw('IS') {
			c.next()
			op = c.next().s
		}
		t := c.expr()!
		c.need_str(t)!
		c.a.mov_rsi_rax()
		c.a.load64(r_rdi, slot_addr(slot))
		c.rt_call(rt_scmp)
		c.a.cmp_eax_0()
		c.a.jcc(rel_cc(op, true)!, body)
		return
	}
	if c.is_kw('IS') {
		c.next()
		op := c.next().s
		t := c.expr()!
		c.need_num(t)!
		c.a.movsd_rr(1, 0)
		c.a.movsd_load(0, slot_addr(slot))
		c.a.ucomisd_rr(0, 1)
		c.a.jcc(rel_cc(op, false)!, body)
		return
	}
	t := c.expr()!
	c.need_num(t)!
	if c.is_kw('TO') {
		c.next()
		c.a.vs_push_xmm0()
		t2 := c.expr()!
		c.need_num(t2)!
		c.a.movsd_rr(1, 0)
		c.a.vs_pop_xmm(2)
		c.a.movsd_load(0, slot_addr(slot))
		skip := c.a.new_label()
		c.a.ucomisd_rr(0, 2)
		c.a.jcc(cc_b, skip)
		c.a.ucomisd_rr(0, 1)
		c.a.jcc(cc_a, skip)
		c.a.jmp(body)
		c.a.bind(skip)
		return
	}
	c.a.movsd_rr(1, 0)
	c.a.movsd_load(0, slot_addr(slot))
	c.a.ucomisd_rr(0, 1)
	c.a.jcc(cc_e, body)
}

fn (mut c Comp) stmt_case() ! {
	if c.sels.len == 0 {
		return error('CASE without SELECT')
	}
	si := c.sels.len - 1
	if c.sels[si].next_l >= 0 {
		c.a.jmp(c.sels[si].end_l)
		c.a.bind(c.sels[si].next_l)
		c.sels[si].next_l = -1
	}
	if c.is_kw('ELSE') {
		c.next()
		return
	}
	body := c.a.new_label()
	nl := c.a.new_label()
	for {
		c.case_alt(si, body)!
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
	c.a.jmp(nl)
	c.a.bind(body)
	c.sels[si].next_l = nl
}

fn (mut c Comp) stmt_end_select() ! {
	if c.sels.len == 0 {
		return error('END SELECT without SELECT')
	}
	ctx := c.sels.last()
	c.sels.delete_last()
	if ctx.next_l >= 0 {
		c.a.bind(ctx.next_l)
	}
	c.a.bind(ctx.end_l)
}

// ---- PRINT USING ----
fn (mut c Comp) print_using() ! {
	c.next() // USING
	t := c.expr()!
	c.need_str(t)!
	slot := c.new_slot()!
	c.a.store64(slot_addr(slot), r_rax)
	c.a.mov_rdi_rax()
	c.rt_call(rt_using_begin)
	c.expect_op(';')!
	mut newline := true
	for !c.at_stmt_end() {
		if c.is_op(';') || c.is_op(',') {
			c.next()
			newline = false
			continue
		}
		v := c.expr()!
		if v == .num {
			c.a.load64(r_rdi, slot_addr(slot))
			c.rt_call(rt_using_n)
		} else {
			c.a.mov_rsi_rax()
			c.a.load64(r_rdi, slot_addr(slot))
			c.rt_call(rt_using_s)
		}
		c.a.mov_rdi_rax()
		c.rt_call(rt_print_str)
		newline = true
	}
	c.rt_call(rt_using_end)
	c.a.mov_rdi_rax()
	c.rt_call(rt_print_str)
	if newline {
		c.rt_call(rt_print_nl)
	}
}

// ---- errors ----
fn (mut c Comp) stmt_on_error() ! {
	c.next() // ERROR
	c.expect_kw('GOTO')!
	if c.cur().kind != .num {
		return error('Syntax error')
	}
	n := int(c.next().num)
	if n != 0 {
		c.ref_line(n)
	}
	c.const_num(f64(n))
	c.rt_call(rt_on_error)
}

fn (mut c Comp) stmt_resume() ! {
	if c.is_kw('NEXT') {
		c.next()
		c.const_num(-1.0)
	} else if c.cur().kind == .num {
		n := int(c.next().num)
		c.ref_line(n)
		c.const_num(f64(n))
	} else {
		c.const_num(0.0)
	}
	c.rt_call(rt_resume)
}

fn (mut c Comp) stmt_error() ! {
	t := c.expr()!
	c.need_num(t)!
	c.rt_call(rt_raise)
}

// ---- WRITE ----
fn (mut c Comp) stmt_write() ! {
	mut has_chan := false
	if c.is_op('#') {
		c.next()
		t := c.expr()!
		c.need_num(t)!
		c.rt_call(rt_set_out)
		c.expect_op(',')!
		has_chan = true
	}
	mut first := true
	for !c.at_stmt_end() {
		if !first {
			c.expect_op(',')!
			c.rt_call(rt_write_sep)
		}
		first = false
		t := c.expr()!
		if t == .num {
			c.rt_call(rt_write_n)
		} else {
			c.a.mov_rdi_rax()
			c.rt_call(rt_write_s)
		}
	}
	c.rt_call(rt_print_nl)
	if has_chan {
		c.rt_call(rt_clr_out)
	}
	c.need_reset = true
}

// ---- MID$(a$, s[, n]) = b$ ----
fn (mut c Comp) stmt_mid_assign() ! {
	c.next() // MID$
	c.expect_op('(')!
	v := c.next()
	if v.kind != .ident || !is_str_name(v.s) {
		return error('Type mismatch')
	}
	slot := c.var_slot(v.s)!
	c.a.load64(r_rax, slot_addr(slot))
	c.a.vs_push_rax()
	c.expect_op(',')!
	s := c.expr()!
	c.need_num(s)!
	c.a.vs_push_xmm0()
	if c.is_op(',') {
		c.next()
		n := c.expr()!
		c.need_num(n)!
		c.a.vs_push_xmm0()
	} else {
		c.push_const(65535.0)
	}
	c.expect_op(')')!
	c.expect_op('=')!
	r := c.expr()!
	c.need_str(r)!
	c.a.vs_push_rax()
	c.rt_call_stack(rt_midset, [Ty.str, Ty.num, Ty.num, Ty.str])
	c.store_var(slot, .str)
}

// ---- ERASE ----
fn (mut c Comp) stmt_erase() ! {
	for {
		t := c.next()
		if t.kind != .ident {
			return error('Syntax error')
		}
		c.a.mov_imm32(r_rdi, u32(c.arr_id(t.s)))
		c.rt_call(rt_erase)
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
}

// ---- GET / PUT (graphics blocks stored in a numeric array) ----
fn (mut c Comp) stmt_get() ! {
	c.parse_point()!
	c.expect_op('-')!
	c.parse_point()!
	c.expect_op(',')!
	t := c.next()
	if t.kind != .ident || is_str_name(t.s) {
		return error('Type mismatch')
	}
	c.push_int(c.arr_id(t.s))
	c.rt_call_stack(rt_get, [Ty.num, Ty.num, Ty.num, Ty.num, Ty.str])
}

fn (mut c Comp) stmt_put() ! {
	c.parse_point()!
	c.expect_op(',')!
	t := c.next()
	if t.kind != .ident || is_str_name(t.s) {
		return error('Type mismatch')
	}
	c.push_int(c.arr_id(t.s))
	mut mode := 0.0
	if c.is_op(',') {
		c.next()
		m := c.next()
		mode = match m.s {
			'PSET' { 0.0 }
			'PRESET' { 1.0 }
			'XOR' { 2.0 }
			'OR' { 3.0 }
			'AND' { 4.0 }
			else { return error('Syntax error') }
		}
	}
	c.push_const(mode)
	c.rt_call_stack(rt_put, [Ty.num, Ty.num, Ty.str, Ty.num])
}

// ---- BLOAD / BSAVE ----
fn (mut c Comp) stmt_bload(idx int) ! {
	c.call_stmt(idx, 'sn', 2, 0.0)!
}

fn (mut c Comp) stmt_bsave(idx int) ! {
	c.call_stmt(idx, 'snn', 3, 0.0)!
}

fn (mut c Comp) stmt_sleep() ! {
	t := c.expr()!
	c.need_num(t)!
	c.a.sse_rlit(0x59, 0, c.a.lit_f64(1000.0))
	c.rt_call(rt_delay)
}
