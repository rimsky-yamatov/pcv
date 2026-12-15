// BASIC built-in function table (compile-time view).

pub enum Ty {
	num
	str
}

pub struct FuncSpec {
pub:
	name string
	rt   int    // runtime table index (-1: generated inline)
	args string // one letter per argument: n = number, s = string
	opt  int    // number of trailing optional arguments
	ret  Ty
}

const funcs = [
	FuncSpec{'ABS', rt_abs, 'n', 0, .num},
	FuncSpec{'INT', rt_int, 'n', 0, .num},
	FuncSpec{'FIX', rt_fix, 'n', 0, .num},
	FuncSpec{'SGN', rt_sgn, 'n', 0, .num},
	FuncSpec{'SQR', -1, 'n', 0, .num},
	FuncSpec{'SIN', rt_sin, 'n', 0, .num},
	FuncSpec{'COS', rt_cos, 'n', 0, .num},
	FuncSpec{'TAN', rt_tan, 'n', 0, .num},
	FuncSpec{'ATN', rt_atn, 'n', 0, .num},
	FuncSpec{'EXP', rt_exp, 'n', 0, .num},
	FuncSpec{'LOG', rt_log, 'n', 0, .num},
	FuncSpec{'RND', rt_rnd, 'n', 1, .num},
	FuncSpec{'LEN', rt_len, 's', 0, .num},
	FuncSpec{'ASC', rt_asc, 's', 0, .num},
	FuncSpec{'VAL', rt_val, 's', 0, .num},
	FuncSpec{'INSTR', rt_instr, 'ss', 0, .num},
	FuncSpec{'PEEK', -1, 'n', 0, .num},
	FuncSpec{'PEEKW', -1, 'n', 0, .num},
	FuncSpec{'PEEKP', -1, 'n', 0, .num},
	FuncSpec{'PEEKPW', -1, 'n', 0, .num},
	FuncSpec{'PEEKPD', -1, 'n', 0, .num},
	FuncSpec{'INP', -1, 'n', 0, .num},
	FuncSpec{'TIMER', rt_timer, '', 0, .num},
	FuncSpec{'POINT', rt_point, 'nn', 0, .num},
	FuncSpec{'FRE', rt_fre, 'n', 1, .num},
	FuncSpec{'CINT', -1, 'n', 0, .num},
	FuncSpec{'CSNG', -1, 'n', 0, .num},
	FuncSpec{'CDBL', -1, 'n', 0, .num},
	FuncSpec{'EOF', rt_eof, 'n', 0, .num},
	FuncSpec{'LOF', rt_lof, 'n', 0, .num},
	FuncSpec{'POS', rt_pos, 'n', 1, .num},
	FuncSpec{'CSRLIN', rt_csrlin, '', 0, .num},
	FuncSpec{'CHR$', rt_chr, 'n', 0, .str},
	FuncSpec{'LEFT$', rt_left, 'sn', 0, .str},
	FuncSpec{'RIGHT$', rt_right, 'sn', 0, .str},
	FuncSpec{'MID$', rt_mid, 'snn', 1, .str},
	FuncSpec{'STR$', rt_str, 'n', 0, .str},
	FuncSpec{'HEX$', rt_hex, 'n', 0, .str},
	FuncSpec{'OCT$', rt_oct, 'n', 0, .str},
	FuncSpec{'BIN$', rt_bin, 'n', 0, .str},
	FuncSpec{'STRING$', rt_string, 'nn', 0, .str},
	FuncSpec{'SPACE$', rt_space, 'n', 0, .str},
	FuncSpec{'INKEY$', rt_inkey, '', 0, .str},
	FuncSpec{'MOUSE', rt_mouse, 'n', 0, .num},
	FuncSpec{'KEYDOWN', rt_keydown, 'n', 0, .num},
	FuncSpec{'DATE$', rt_date, '', 0, .str},
	FuncSpec{'TIME$', rt_time, '', 0, .str},
	FuncSpec{'UCASE$', rt_ucase, 's', 0, .str},
	FuncSpec{'LCASE$', rt_lcase, 's', 0, .str},
	FuncSpec{'LTRIM$', rt_ltrim, 's', 0, .str},
	FuncSpec{'RTRIM$', rt_rtrim, 's', 0, .str},
	FuncSpec{'INPUT$', rt_inputs, 'nn', 1, .str},
	FuncSpec{'ATAN2', rt_atan2, 'nn', 0, .num},
	FuncSpec{'LOG10', rt_log10, 'n', 0, .num},
	FuncSpec{'MIN', rt_min, 'nn', 0, .num},
	FuncSpec{'MAX', rt_max, 'nn', 0, .num},
	FuncSpec{'FLOOR', rt_floor, 'n', 0, .num},
	FuncSpec{'CEIL', rt_ceil, 'n', 0, .num},
	FuncSpec{'ERR', rt_err, '', 0, .num},
	FuncSpec{'ERL', rt_erl, '', 0, .num},
	FuncSpec{'VARPTR', -1, 's', 0, .num},
]

pub fn find_func(name string) ?FuncSpec {
	for f in funcs {
		if f.name == name {
			return f
		}
	}
	return none
}
