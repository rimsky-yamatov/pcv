// PC-V BASIC: shared definitions for the compiler and the VM.
//
// Source lines are compiled to a flat []int bytecode (opcode followed by
// inline operands) and run on a stack machine. Values are numbers (f64) or
// strings; types are resolved at compile time from name suffixes ($ = string).

pub struct Val {
pub mut:
	n f64
	s string
}

pub enum Ty {
	num
	str
}

pub struct BArray {
pub mut:
	dims   []int // upper bounds per dimension (inclusive); empty = not yet dimensioned
	data   []Val
	is_str bool
}

pub struct ForRec {
pub mut:
	slot  int
	limit f64
	step  f64
	body  int
}

pub struct FnDef {
pub mut:
	params []int // variable slots of the parameters
	entry  int
	is_str bool
	name   string
}

pub struct DataItem {
pub:
	s      string
	n      f64
	is_num bool
}

// ---- opcodes ----
const op_halt = 0
const op_ln = 1 // line number marker: ln
const op_pushn = 2 // const index
const op_pushs = 3 // const index
const op_loadv = 4 // slot
const op_storev = 5 // slot
const op_arrload = 6 // arr, ndims
const op_arrstore = 7 // arr, ndims
const op_dim = 8 // arr, ndims
const op_add = 10
const op_sub = 11
const op_mul = 12
const op_div = 13
const op_idiv = 14
const op_mod = 15
const op_pow = 16
const op_neg = 17
const op_and = 18
const op_or = 19
const op_xor = 20
const op_not = 21
const op_eqv = 22
const op_imp = 23
const op_eq = 24
const op_ne = 25
const op_lt = 26
const op_gt = 27
const op_le = 28
const op_ge = 29
const op_seq = 30
const op_sne = 31
const op_slt = 32
const op_sgt = 33
const op_sle = 34
const op_sge = 35
const op_cat = 36
const op_cint = 37 // truncate top of stack (for % variables)
const op_jmp = 40 // target
const op_jz = 41 // target
const op_jnz = 42 // target
const op_gosub = 43 // target
const op_return = 44
const op_ongoto = 45 // n, t1..tn
const op_ongosub = 46 // n, t1..tn
const op_forsetup = 47 // slot, exit_target
const op_next = 48 // slot (-1 = innermost)
const op_print_n = 50
const op_print_s = 51
const op_print_nl = 52
const op_print_comma = 53
const op_print_tab = 54 // pops n
const op_print_spc = 55 // pops n
const op_setout = 56 // pops channel
const op_clrout = 57
const op_input_start = 58 // prompt const (-1 none), flags
const op_input_fld_n = 59
const op_input_fld_s = 60
const op_lineinput = 61 // prompt const (-1 none), has_chan
const op_read_n = 62
const op_read_s = 63
const op_restore = 64 // data index (-1 = start)
const op_callf = 65 // func id, nargs
const op_stmt = 66 // stmt id, nargs
const op_fncall = 67 // fn index
const op_fnret = 68
const op_pop = 69

// ---- built-in functions ----
const f_abs = 1
const f_int = 2
const f_fix = 3
const f_sgn = 4
const f_sqr = 5
const f_sin = 6
const f_cos = 7
const f_tan = 8
const f_atn = 9
const f_exp = 10
const f_log = 11
const f_rnd = 12
const f_len = 13
const f_asc = 14
const f_val = 15
const f_instr = 16
const f_peek = 17
const f_peekw = 18
const f_peekp = 19
const f_peekpw = 20
const f_peekpd = 21
const f_inp = 22
const f_timer = 23
const f_point = 24
const f_fre = 25
const f_cint = 26
const f_eof = 27
const f_chr = 30
const f_left = 31
const f_right = 32
const f_mid = 33
const f_str = 34
const f_hex = 35
const f_oct = 36
const f_bin = 37
const f_string = 38
const f_space = 39
const f_inkey = 40
const f_date = 41
const f_time = 42
const f_ucase = 43
const f_lcase = 44
const f_ltrim = 45
const f_rtrim = 46
const f_pos = 47
const f_csrlin = 48
const f_instr3 = 49
const f_inputs = 50
const f_lof = 51

pub struct FuncSpec {
pub:
	name string
	id   int
	args string // one letter per argument: n or s
	opt  int    // number of trailing optional arguments
	ret  Ty
}

const funcs = [
	FuncSpec{'ABS', f_abs, 'n', 0, .num},
	FuncSpec{'INT', f_int, 'n', 0, .num},
	FuncSpec{'FIX', f_fix, 'n', 0, .num},
	FuncSpec{'SGN', f_sgn, 'n', 0, .num},
	FuncSpec{'SQR', f_sqr, 'n', 0, .num},
	FuncSpec{'SIN', f_sin, 'n', 0, .num},
	FuncSpec{'COS', f_cos, 'n', 0, .num},
	FuncSpec{'TAN', f_tan, 'n', 0, .num},
	FuncSpec{'ATN', f_atn, 'n', 0, .num},
	FuncSpec{'EXP', f_exp, 'n', 0, .num},
	FuncSpec{'LOG', f_log, 'n', 0, .num},
	FuncSpec{'RND', f_rnd, 'n', 1, .num},
	FuncSpec{'LEN', f_len, 's', 0, .num},
	FuncSpec{'ASC', f_asc, 's', 0, .num},
	FuncSpec{'VAL', f_val, 's', 0, .num},
	FuncSpec{'PEEK', f_peek, 'n', 0, .num},
	FuncSpec{'PEEKW', f_peekw, 'n', 0, .num},
	FuncSpec{'PEEKP', f_peekp, 'n', 0, .num},
	FuncSpec{'PEEKPW', f_peekpw, 'n', 0, .num},
	FuncSpec{'PEEKPD', f_peekpd, 'n', 0, .num},
	FuncSpec{'INP', f_inp, 'n', 0, .num},
	FuncSpec{'TIMER', f_timer, '', 0, .num},
	FuncSpec{'POINT', f_point, 'nn', 0, .num},
	FuncSpec{'FRE', f_fre, 'n', 1, .num},
	FuncSpec{'CINT', f_cint, 'n', 0, .num},
	FuncSpec{'CSNG', f_abs + 1000, 'n', 0, .num},
	FuncSpec{'CDBL', f_abs + 1000, 'n', 0, .num},
	FuncSpec{'EOF', f_eof, 'n', 0, .num},
	FuncSpec{'LOF', f_lof, 'n', 0, .num},
	FuncSpec{'POS', f_pos, 'n', 1, .num},
	FuncSpec{'CSRLIN', f_csrlin, '', 0, .num},
	FuncSpec{'CHR$', f_chr, 'n', 0, .str},
	FuncSpec{'LEFT$', f_left, 'sn', 0, .str},
	FuncSpec{'RIGHT$', f_right, 'sn', 0, .str},
	FuncSpec{'MID$', f_mid, 'snn', 1, .str},
	FuncSpec{'STR$', f_str, 'n', 0, .str},
	FuncSpec{'HEX$', f_hex, 'n', 0, .str},
	FuncSpec{'OCT$', f_oct, 'n', 0, .str},
	FuncSpec{'BIN$', f_bin, 'n', 0, .str},
	FuncSpec{'STRING$', f_string, 'nn', 0, .str},
	FuncSpec{'SPACE$', f_space, 'n', 0, .str},
	FuncSpec{'INKEY$', f_inkey, '', 0, .str},
	FuncSpec{'DATE$', f_date, '', 0, .str},
	FuncSpec{'TIME$', f_time, '', 0, .str},
	FuncSpec{'UCASE$', f_ucase, 's', 0, .str},
	FuncSpec{'LCASE$', f_lcase, 's', 0, .str},
	FuncSpec{'LTRIM$', f_ltrim, 's', 0, .str},
	FuncSpec{'RTRIM$', f_rtrim, 's', 0, .str},
	FuncSpec{'INPUT$', f_inputs, 'nn', 1, .str},
]

pub fn find_func(name string) ?FuncSpec {
	for f in funcs {
		if f.name == name {
			return f
		}
	}
	return none
}

// ---- statements dispatched through op_stmt ----
const s_cls = 1
const s_locate = 2
const s_color = 3
const s_screen = 4
const s_pset = 5
const s_preset = 6
const s_line = 7
const s_circle = 8
const s_paint = 9
const s_width = 10
const s_beep = 11
const s_sound = 12
const s_poke = 13
const s_pokew = 14
const s_pokep = 15
const s_pokepw = 16
const s_pokepd = 17
const s_out = 18
const s_call = 19
const s_randomize = 20
const s_files = 21
const s_load = 22
const s_save = 23
const s_run = 24
const s_list = 25
const s_new = 26
const s_kill = 27
const s_name = 28
const s_chdir = 29
const s_mkdir = 30
const s_clear = 31
const s_gui = 32
const s_delay = 33
const s_open = 34
const s_close = 35
const s_defseg = 36
const s_system = 37
const s_rmdir = 38
const s_edit = 39
