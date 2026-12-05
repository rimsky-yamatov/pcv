// BASIC lexer: one source line (without its line number) -> tokens.

pub enum Tk {
	eof
	num
	str
	ident // variable or function name, upper-cased, suffix kept
	kw    // reserved word, upper-cased
	op    // punctuation / operator
}

pub struct Token {
pub mut:
	kind Tk
	num  f64
	s    string
}

const keywords = ['AND', 'OR', 'XOR', 'NOT', 'MOD', 'EQV', 'IMP', 'TO', 'STEP', 'THEN', 'ELSE', 'IF',
	'FOR', 'NEXT', 'GOTO', 'GOSUB', 'RETURN', 'WHILE', 'WEND', 'PRINT', 'INPUT', 'LINE', 'LET', 'DIM',
	'DATA', 'READ', 'RESTORE', 'REM', 'END', 'STOP', 'SYSTEM', 'ON', 'DEF', 'CLS', 'LOCATE', 'COLOR',
	'SCREEN', 'PSET', 'PRESET', 'CIRCLE', 'PAINT', 'WIDTH', 'BEEP', 'SOUND', 'POKE', 'POKEW', 'POKEP',
	'POKEPW', 'POKEPD', 'OUT', 'CALL', 'RANDOMIZE', 'FILES', 'LOAD', 'SAVE', 'RUN', 'LIST', 'NEW',
	'KILL', 'NAME', 'CHDIR', 'MKDIR', 'SWAP', 'OPEN', 'CLOSE', 'AS', 'OUTPUT', 'APPEND', 'USING',
	'SEG', 'CLEAR', 'GUI', 'DELAY', 'EDIT', 'CONT', 'CD', 'TRON', 'TROFF', 'VIEW', 'SLEEP', 'MOUNT', 'DO', 'LOOP', 'EXIT', 'UNTIL', 'SELECT', 'CASE', 'IS',
	'RESUME', 'ERROR', 'PLAY', 'BLOAD', 'BSAVE', 'BLOADP', 'BSAVEP', 'GET', 'PUT', 'WRITE', 'CONST',
	'ERASE', 'ELSEIF', 'RMDIR']

pub fn is_keyword(s string) bool {
	for k in keywords {
		if k == s {
			return true
		}
	}
	return false
}

fn is_alpha(c u8) bool {
	return (c >= `A` && c <= `Z`) || (c >= `a` && c <= `z`)
}

fn upper_ch(c u8) u8 {
	if c >= `a` && c <= `z` {
		return c - 32
	}
	return c
}

pub fn lex(src string) ![]Token {
	mut toks := []Token{}
	mut i := 0
	for i < src.len {
		c := src[i]
		if c == ` ` || c == `\t` {
			i++
			continue
		}
		if c == `'` {
			break // comment to end of line
		}
		if c == `"` {
			mut j := i + 1
			mut s := ''
			for j < src.len && src[j] != `"` {
				s += u8(src[j]).ascii_str()
				j++
			}
			toks << Token{
				kind: .str
				s: s
			}
			i = if j < src.len { j + 1 } else { j }
			continue
		}
		mut amp_num := false
		if c == `&` && i + 1 < src.len {
			u := upper_ch(src[i + 1])
			amp_num = u == `H` || u == `O` || u == `B`
		}
		dot_num := c == `.` && i + 1 < src.len && is_digit(src[i + 1])
		if is_digit(c) || dot_num || amp_num {
			v, n := parse_num(src[i..])
			if n == 0 {
				return error('Syntax error')
			}
			toks << Token{
				kind: .num
				num: v
			}
			i += n
			continue
		}
		if is_alpha(c) {
			mut j := i
			mut name := ''
			for j < src.len && (is_alpha(src[j]) || is_digit(src[j])) {
				name += u8(upper_ch(src[j])).ascii_str()
				j++
			}
			if j < src.len && (src[j] == `$` || src[j] == `%` || src[j] == `!` || src[j] == `#`) {
				name += u8(src[j]).ascii_str()
				j++
			}
			i = j
			if name == 'REM' {
				toks << Token{
					kind: .kw
					s: 'REM'
				}
				break
			}
			if name == 'DATA' {
				// DATA keeps the rest of the line verbatim
				toks << Token{
					kind: .kw
					s: 'DATA'
				}
				toks << Token{
					kind: .str
					s: src[i..]
				}
				break
			}
			if is_keyword(name) {
				toks << Token{
					kind: .kw
					s: name
				}
			} else {
				toks << Token{
					kind: .ident
					s: name
				}
			}
			continue
		}
		if c == `?` {
			toks << Token{
				kind: .kw
				s: 'PRINT'
			}
			i++
			continue
		}
		// operators
		if i + 1 < src.len {
			two := src[i..i + 2]
			if two == '<=' || two == '>=' || two == '<>' || two == '><' || two == '=<' || two == '=>' {
				mut s := two
				if two == '><' {
					s = '<>'
				} else if two == '=<' {
					s = '<='
				} else if two == '=>' {
					s = '>='
				}
				toks << Token{
					kind: .op
					s: s
				}
				i += 2
				continue
			}
		}
		if c == `+` || c == `-` || c == `*` || c == `/` || c == `\\` || c == `^` || c == `=`
			|| c == `<` || c == `>` || c == `(` || c == `)` || c == `,` || c == `;` || c == `:`
			|| c == `#` {
			toks << Token{
				kind: .op
				s: u8(c).ascii_str()
			}
			i++
			continue
		}
		return error('Syntax error')
	}
	toks << Token{
		kind: .eof
	}
	return toks
}
