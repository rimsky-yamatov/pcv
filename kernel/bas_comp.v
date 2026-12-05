// PC-V BASIC compiler: source -> x86-64 machine code.
//
// Register conventions inside generated code:
//   xmm0  numeric accumulator          rax  string accumulator (BStr pointer)
//   r12   BASIC value stack pointer    r13  GOSUB return-address stack pointer
// Variables are 8-byte slots at fixed addresses (var_area). Runtime services
// are called through the table at rt_table_addr (System V AMD64 ABI).

pub struct FnDefC {
pub mut:
	params []string
	body   []Token
}

pub struct ForCtx {
pub:
	name       string
	var_slot   int
	limit_slot int
	step_slot  int
	body       int
	exit       int
}

pub struct WhileCtx {
pub:
	cond int
	exit int
}

pub struct LoopCtx {
pub:
	top  int
	exit int
}

pub struct IfCtx {
pub mut:
	else_l   int
	end_l    int
	has_else bool
}

pub struct SelCtx {
pub mut:
	slot    int
	ty      Ty
	end_l   int
	next_l  int
	started bool
}

pub struct Comp {
pub mut:
	a           Asm
	toks        []Token
	p           int
	line        int
	vars        map[string]int
	nvars       int
	arrs        map[string]int
	narrs       int
	fns         map[string]FnDefC
	fn_depth    int
	scope       map[string]int
	line_labels map[int]int
	line_bound  map[int]bool
	line_refs   []int
	fors        []ForCtx
	whiles      []WhileCtx
	loops       []LoopCtx
	ifs         []IfCtx
	sels        []SelCtx
	data_off    map[int]int
	data_tab    []u8
	end_label   int
	errtab_off  int = -1
	need_reset  bool
}

__global bc Comp

fn is_str_name(n string) bool {
	return n.len > 0 && n[n.len - 1] == `$`
}

fn (mut c Comp) fail(msg string) !int {
	return error(msg)
}

fn (c &Comp) cur() Token {
	return c.toks[c.p]
}

fn (mut c Comp) next() Token {
	t := c.toks[c.p]
	if c.p < c.toks.len - 1 {
		c.p++
	}
	return t
}

fn (c &Comp) is_op(s string) bool {
	t := c.toks[c.p]
	return t.kind == .op && t.s == s
}

fn (c &Comp) is_kw(s string) bool {
	t := c.toks[c.p]
	return t.kind == .kw && t.s == s
}

fn (c &Comp) at_eof() bool {
	return c.toks[c.p].kind == .eof
}

fn (mut c Comp) expect_op(s string) ! {
	if !c.is_op(s) {
		return error('Syntax error')
	}
	c.p++
}

fn (mut c Comp) expect_kw(s string) ! {
	if !c.is_kw(s) {
		return error('Syntax error')
	}
	c.p++
}

fn (mut c Comp) need_num(t Ty) ! {
	if t != .num {
		return error('Type mismatch')
	}
}

fn (mut c Comp) need_str(t Ty) ! {
	if t != .str {
		return error('Type mismatch')
	}
}

// ---- symbol tables ----
pub fn comp_symbols_reset() {
	bc.vars = map[string]int{}
	bc.nvars = 0
	bc.arrs = map[string]int{}
	bc.narrs = 0
	bc.fns = map[string]FnDefC{}
	bc.scope = map[string]int{}
}

fn (mut c Comp) new_slot() !int {
	if var_area + u64(c.nvars + 1) * 8 > var_area_end {
		return error('Out of memory')
	}
	c.nvars++
	return c.nvars - 1
}

fn (mut c Comp) var_slot(name string) !int {
	if name in c.scope {
		return c.scope[name]
	}
	if name in c.vars {
		return c.vars[name]
	}
	s := c.new_slot()!
	c.vars[name] = s
	return s
}

fn slot_addr(slot int) u32 {
	return u32(var_area + u64(slot) * 8)
}

fn (mut c Comp) arr_id(name string) int {
	if name in c.arrs {
		return c.arrs[name]
	}
	c.arrs[name] = c.narrs
	c.narrs++
	return c.narrs - 1
}

fn (mut c Comp) line_label(n int) int {
	if n in c.line_labels {
		return c.line_labels[n]
	}
	l := c.a.new_label()
	c.line_labels[n] = l
	return l
}

fn (mut c Comp) ref_line(n int) int {
	c.line_refs << n
	return c.line_label(n)
}

// ---- runtime calls ----
fn rt_addr(idx int) u32 {
	return u32(rt_table_addr + u64(idx) * 8)
}

fn (mut c Comp) rt_call(idx int) {
	c.a.call_abs(rt_addr(idx))
}

const int_regs = [r_rdi, r_rsi, r_rdx, r_rcx, r_r8, r_r9]

// Arguments were pushed on the value stack in order; pop them into the
// System V argument registers and call runtime function idx.
fn (mut c Comp) rt_call_stack(idx int, args []Ty) {
	mut ireg := []int{}
	mut xreg := []int{}
	mut ni := 0
	mut nx := 0
	for t in args {
		if t == .num {
			xreg << nx
			ireg << -1
			nx++
		} else {
			ireg << int_regs[ni]
			xreg << -1
			ni++
		}
	}
	for i := args.len - 1; i >= 0; i-- {
		if args[i] == .num {
			c.a.vs_pop_xmm(xreg[i])
		} else {
			c.a.vs_pop_reg(ireg[i])
		}
	}
	c.rt_call(idx)
}

fn (mut c Comp) push_acc(t Ty) {
	if t == .num {
		c.a.vs_push_xmm0()
	} else {
		c.a.vs_push_rax()
	}
}

fn (mut c Comp) zero_xmm0() {
	c.a.xorpd(0, 0)
}

fn (mut c Comp) const_num(v f64) {
	if v == 0 {
		c.a.xorpd(0, 0)
	} else {
		c.a.movsd_lit(0, c.a.lit_f64(v))
	}
}

// ---- expressions ----
pub fn (mut c Comp) expr() !Ty {
	return c.e_or()
}

fn (mut c Comp) logic_op(op string) {
	// left is on the value stack, right in xmm0
	c.a.cvttsd2si_rcx()
	c.a.vs_pop_xmm(0)
	c.a.cvttsd2si_rax()
	match op {
		'AND' {
			c.a.and_rax_rcx()
		}
		'OR' {
			c.a.or_rax_rcx()
		}
		'XOR' {
			c.a.xor_rax_rcx()
		}
		'EQV' {
			c.a.xor_rax_rcx()
			c.a.not_rax()
		}
		else { // IMP
			c.a.not_rax()
			c.a.or_rax_rcx()
		}
	}
	c.a.cvtsi2sd_rax()
}

fn (mut c Comp) e_or() !Ty {
	mut t := c.e_and()!
	for c.is_kw('OR') || c.is_kw('XOR') || c.is_kw('EQV') || c.is_kw('IMP') {
		op := c.next().s
		c.need_num(t)!
		c.a.vs_push_xmm0()
		rt := c.e_and()!
		c.need_num(rt)!
		c.logic_op(op)
		t = .num
	}
	return t
}

fn (mut c Comp) e_and() !Ty {
	mut t := c.e_not()!
	for c.is_kw('AND') {
		c.next()
		c.need_num(t)!
		c.a.vs_push_xmm0()
		rt := c.e_not()!
		c.need_num(rt)!
		c.logic_op('AND')
		t = .num
	}
	return t
}

fn (mut c Comp) e_not() !Ty {
	if c.is_kw('NOT') {
		c.next()
		t := c.e_not()!
		c.need_num(t)!
		c.a.cvttsd2si_rax()
		c.a.not_rax()
		c.a.cvtsi2sd_rax()
		return .num
	}
	return c.e_cmp()
}

fn (mut c Comp) e_cmp() !Ty {
	mut t := c.e_add()!
	for c.cur().kind == .op
		&& (c.cur().s == '=' || c.cur().s == '<>' || c.cur().s == '<' || c.cur().s == '>' || c.cur().s == '<=' || c.cur().s == '>=') {
		op := c.next().s
		if t == .num {
			c.a.vs_push_xmm0()
			rt := c.e_add()!
			c.need_num(rt)!
			c.a.movsd_rr(1, 0)
			c.a.vs_pop_xmm(0)
			c.a.ucomisd_rr(0, 1)
			cc_code := match op {
				'=' { cc_e }
				'<>' { cc_ne }
				'<' { cc_b }
				'>' { cc_a }
				'<=' { cc_be }
				else { cc_ae }
			}
			c.a.set_bool_xmm0(cc_code)
		} else {
			c.a.vs_push_rax()
			rt := c.e_add()!
			c.need_str(rt)!
			c.a.mov_rsi_rax()
			c.a.vs_pop_reg(r_rdi)
			c.rt_call(rt_scmp)
			c.a.cmp_eax_0()
			cc_code := match op {
				'=' { cc_e }
				'<>' { cc_ne }
				'<' { cc_l }
				'>' { cc_g }
				'<=' { cc_le }
				else { cc_ge }
			}
			c.a.set_bool_xmm0(cc_code)
		}
		t = .num
	}
	return t
}

// numeric binary operation: left on value stack, right in xmm0
fn (mut c Comp) num_binop(sse_op u8) {
	c.a.movsd_rr(1, 0)
	c.a.vs_pop_xmm(0)
	c.a.sse_rr(sse_op, 0, 1)
}

// left on the value stack, right (divisor) in xmm0: check for zero, then divide
fn (mut c Comp) num_div() {
	ok := c.a.new_label()
	c.a.movsd_rr(1, 0)
	c.a.xorpd(2, 2)
	c.a.ucomisd_rr(1, 2)
	c.a.jcc(cc_ne, ok)
	c.rt_call(rt_divzero)
	c.a.bind(ok)
	c.a.vs_pop_xmm(0)
	c.a.sse_rr(0x5E, 0, 1)
}

fn (mut c Comp) num_binop_rt(idx int) {
	c.a.movsd_rr(1, 0)
	c.a.vs_pop_xmm(0)
	c.rt_call(idx)
}

fn (mut c Comp) e_add() !Ty {
	mut t := c.e_mod()!
	for c.is_op('+') || c.is_op('-') {
		op := c.next().s
		if t == .str {
			if op != '+' {
				return error('Type mismatch')
			}
			c.a.vs_push_rax()
			rt := c.e_mod()!
			c.need_str(rt)!
			c.a.mov_rsi_rax()
			c.a.vs_pop_reg(r_rdi)
			c.rt_call(rt_cat)
			continue
		}
		c.a.vs_push_xmm0()
		rt := c.e_mod()!
		c.need_num(rt)!
		c.num_binop(if op == '+' { u8(0x58) } else { u8(0x5C) })
	}
	return t
}

fn (mut c Comp) e_mod() !Ty {
	mut t := c.e_idiv()!
	for c.is_kw('MOD') {
		c.next()
		c.need_num(t)!
		c.a.vs_push_xmm0()
		rt := c.e_idiv()!
		c.need_num(rt)!
		c.num_binop_rt(rt_mod)
		t = .num
	}
	return t
}

fn (mut c Comp) e_idiv() !Ty {
	mut t := c.e_mul()!
	for c.is_op('\\') {
		c.next()
		c.need_num(t)!
		c.a.vs_push_xmm0()
		rt := c.e_mul()!
		c.need_num(rt)!
		c.num_binop_rt(rt_idiv)
		t = .num
	}
	return t
}

fn (mut c Comp) e_mul() !Ty {
	mut t := c.e_neg()!
	for c.is_op('*') || c.is_op('/') {
		op := c.next().s
		c.need_num(t)!
		c.a.vs_push_xmm0()
		rt := c.e_neg()!
		c.need_num(rt)!
		if op == '*' {
			c.num_binop(u8(0x59))
		} else {
			c.num_div()
		}
	}
	return t
}

fn (mut c Comp) e_neg() !Ty {
	if c.is_op('-') {
		c.next()
		t := c.e_neg()!
		c.need_num(t)!
		c.a.sse_rlit(0x59, 0, c.a.lit_f64(-1.0))
		return .num
	}
	if c.is_op('+') {
		c.next()
		return c.e_neg()
	}
	return c.e_pow()
}

fn (mut c Comp) e_pow() !Ty {
	mut t := c.primary()!
	for c.is_op('^') {
		c.next()
		c.need_num(t)!
		c.a.vs_push_xmm0()
		rt := c.e_neg()!
		c.need_num(rt)!
		c.num_binop_rt(rt_pow)
		t = .num
	}
	return t
}

fn (mut c Comp) primary() !Ty {
	t := c.next()
	match t.kind {
		.num {
			c.const_num(t.num)
			return .num
		}
		.str {
			c.a.mov_lit(r_rax, c.a.lit_str(t.s))
			return .str
		}
		.op {
			if t.s == '(' {
				r := c.expr()!
				c.expect_op(')')!
				return r
			}
			return error('Syntax error')
		}
		.ident {
			return c.ident_expr(t.s)!
		}
		else {
			return error('Syntax error')
		}
	}
}

fn (mut c Comp) load_var(slot int, ty Ty) {
	if ty == .num {
		c.a.movsd_load(0, slot_addr(slot))
	} else {
		c.a.load64(r_rax, slot_addr(slot))
	}
}

fn (mut c Comp) store_var(slot int, ty Ty) {
	if ty == .num {
		c.a.movsd_store(slot_addr(slot), 0)
	} else {
		// strings are copied into variable-owned storage by the runtime
		c.a.mov_rsi_rax()
		c.a.mov_imm32(r_rdi, slot_addr(slot))
		c.rt_call(rt_sassign)
		c.need_reset = true
	}
}

fn name_ty(name string) Ty {
	return if is_str_name(name) { Ty.str } else { Ty.num }
}

fn (mut c Comp) ident_expr(name string) !Ty {
	if name in c.scope {
		c.load_var(c.scope[name], name_ty(name))
		return name_ty(name)
	}
	if c.is_op('(') {
		if f := find_func(name) {
			return c.call_func(f)!
		}
		if name.starts_with('FN') && name in c.fns {
			return c.call_fn(name)!
		}
		return c.array_get(name)!
	}
	if f := find_func(name) {
		if f.args.len == 0 || f.opt > 0 {
			return c.call_func(f)!
		}
	}
	slot := c.var_slot(name)!
	ty := name_ty(name)
	c.load_var(slot, ty)
	return ty
}

// ---- arrays ----
fn (mut c Comp) parse_indices() !int {
	c.expect_op('(')!
	mut n := 0
	for {
		t := c.expr()!
		c.need_num(t)!
		c.a.vs_push_xmm0()
		n++
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
	c.expect_op(')')!
	if n > 3 {
		return error('Too many dimensions')
	}
	return n
}

fn (mut c Comp) push_int(v int) {
	c.a.mov_imm32(r_rax, u32(v))
	c.a.vs_push_rax()
}

fn (mut c Comp) array_get(name string) !Ty {
	id := c.arr_id(name)
	c.push_int(id)
	n := c.parse_indices()!
	ty := name_ty(name)
	mut args := [Ty.str]
	for _ in 0 .. n {
		args << Ty.num
	}
	base := if ty == .num { rt_aget1 } else { rt_agets1 }
	c.rt_call_stack(base + n - 1, args)
	return ty
}

// ---- built-in functions ----
fn (mut c Comp) call_func(f FuncSpec) !Ty {
	// zero-argument form
	if f.args.len == 0 {
		if c.is_op('(') {
			c.next()
			c.expect_op(')')!
		}
		c.rt_call(f.rt)
		return f.ret
	}
	if !c.is_op('(') {
		if f.opt >= f.args.len {
			// all arguments optional: call with defaults
			c.default_args(f, 0)
			c.rt_call_stack(f.rt, c.spec_types(f, f.args.len))
			return f.ret
		}
		return error('Syntax error')
	}
	c.next()
	if f.name == 'VARPTR' {
		v := c.next()
		if v.kind != .ident {
			return error('Syntax error')
		}
		slot := c.var_slot(v.s)!
		c.expect_op(')')!
		c.const_num(f64(slot_addr(slot)))
		return .num
	}
	// inline single-argument forms
	match f.name {
		'SQR', 'CINT', 'CSNG', 'CDBL', 'PEEK', 'PEEKW', 'PEEKP', 'PEEKPW', 'PEEKPD', 'INP' {
			t := c.expr()!
			c.need_num(t)!
			c.expect_op(')')!
			c.inline_func(f.name)
			return .num
		}
		else {}
	}
	mut got := []Ty{}
	for {
		t := c.expr()!
		got << t
		c.push_acc(t)
		if c.is_op(',') {
			c.next()
			continue
		}
		break
	}
	c.expect_op(')')!
	mut rt := f.rt
	mut spec := f.args
	if f.name == 'INSTR' {
		if got.len == 3 {
			rt = rt_instr3
			spec = 'nss'
		} else {
			spec = 'ss'
		}
	}
	if f.name == 'MID$' && got.len == 2 {
		rt = rt_mid2
		spec = 'sn'
	}
	if f.name == 'FRE' && got.len == 1 {
		spec = if got[0] == .str { 's' } else { 'n' }
	}
	min_args := spec.len - (if f.name == 'MID$' || f.name == 'INSTR' || f.name == 'FRE' {
		0
	} else {
		f.opt
	})
	if got.len < min_args || got.len > spec.len {
		return error('Illegal function call')
	}
	for i in 0 .. got.len {
		want := if spec[i] == `s` { Ty.str } else { Ty.num }
		if got[i] != want {
			return error('Type mismatch')
		}
	}
	// optional trailing numeric arguments left out
	mut types := got.clone()
	for types.len < spec.len {
		c.const_num(if f.name == 'RND' { 1.0 } else { 0.0 })
		c.a.vs_push_xmm0()
		types << Ty.num
	}
	c.rt_call_stack(rt, types)
	return f.ret
}

fn (mut c Comp) spec_types(f FuncSpec, n int) []Ty {
	mut out := []Ty{}
	for i in 0 .. n {
		out << if f.args[i] == `s` { Ty.str } else { Ty.num }
	}
	return out
}

fn (mut c Comp) default_args(f FuncSpec, from int) {
	for i in from .. f.args.len {
		c.const_num(if f.name == 'RND' { 1.0 } else { 0.0 })
		c.a.vs_push_xmm0()
	}
}

// Single numeric argument in xmm0, result in xmm0.
fn (mut c Comp) inline_func(name string) {
	match name {
		'SQR' {
			c.a.sse_rr(0x51, 0, 0)
		}
		'CSNG', 'CDBL' {}
		'CINT' {
			c.a.cvtsd2si_rax()
			c.a.cvtsi2sd_rax()
		}
		'INP' {
			c.a.cvttsd2si_rax()
			c.a.code << [u8(0x89), 0xC2] // mov edx, eax
			c.a.code << [u8(0x31), 0xC0] // xor eax, eax
			c.a.code << [u8(0xEC)] // in al, dx
			c.a.cvtsi2sd_eax()
		}
		else {
			// PEEK family: address -> rax
			c.a.cvttsd2si_rax()
			if name == 'PEEK' || name == 'PEEKW' {
				// add DEF SEG * 16
				c.a.load32(r_rcx, u32(ctl_defseg))
				c.a.code << [u8(0x48), 0xC1, 0xE1, 0x04] // shl rcx, 4
				c.a.code << [u8(0x48), 0x01, 0xC8] // add rax, rcx
			}
			match name {
				'PEEK', 'PEEKP' {
					c.a.code << [u8(0x0F), 0xB6, 0x00] // movzx eax, byte [rax]
				}
				'PEEKW', 'PEEKPW' {
					c.a.code << [u8(0x0F), 0xB7, 0x00] // movzx eax, word [rax]
				}
				else {
					c.a.code << [u8(0x8B), 0x00] // mov eax, [rax]
				}
			}
			c.a.code << [u8(0x89), 0xC0] // mov eax, eax (zero-extend to 64 bits)
			c.a.cvtsi2sd_rax()
		}
	}
}

// ---- user functions (DEF FN): expanded inline at each call ----
fn (mut c Comp) call_fn(name string) !Ty {
	def := c.fns[name]
	c.expect_op('(')!
	mut slots := []int{}
	for i, pname in def.params {
		t := c.expr()!
		if t != name_ty(pname) {
			return error('Type mismatch')
		}
		slot := c.new_hidden(name + '.' + pname)!
		slots << slot
		c.store_arg(slot, t)
		if i + 1 < def.params.len {
			c.expect_op(',')!
		}
	}
	c.expect_op(')')!
	if c.fn_depth > 8 {
		return error('Out of memory')
	}
	// compile the body with the parameters mapped to their hidden slots
	saved_toks := c.toks
	saved_p := c.p
	saved_scope := c.scope.clone()
	for i, pname in def.params {
		c.scope[pname] = slots[i]
	}
	c.toks = def.body
	c.p = 0
	c.fn_depth++
	t := c.expr()!
	c.fn_depth--
	c.toks = saved_toks
	c.p = saved_p
	c.scope = saved_scope.clone()
	return t
}

fn (mut c Comp) new_hidden(key string) !int {
	if key in c.vars {
		return c.vars[key]
	}
	s := c.new_slot()!
	c.vars[key] = s
	return s
}

// store an FN argument without going through the string-copy path twice
fn (mut c Comp) store_arg(slot int, t Ty) {
	if t == .num {
		c.a.movsd_store(slot_addr(slot), 0)
	} else {
		c.a.store64(slot_addr(slot), r_rax)
	}
}
