// Tiny x86-64 machine-code emitter used by the BASIC compiler.
// Only the instructions the compiler needs are provided. Addresses of
// variables/runtime slots are absolute 32-bit values (everything lives in the
// low identity-mapped 4 GiB), so no relocation machinery is required except
// for jump labels and literal-pool references, which are patched at the end.

pub const r_rax = 0
pub const r_rcx = 1
pub const r_rdx = 2
pub const r_rbx = 3
pub const r_rsp = 4
pub const r_rbp = 5
pub const r_rsi = 6
pub const r_rdi = 7
pub const r_r8 = 8
pub const r_r9 = 9

// condition codes (second byte of 0F 8x / 0F 9x)
pub const cc_b = 0x2
pub const cc_ae = 0x3
pub const cc_e = 0x4
pub const cc_ne = 0x5
pub const cc_be = 0x6
pub const cc_a = 0x7
pub const cc_p = 0xA
pub const cc_np = 0xB
pub const cc_l = 0xC
pub const cc_ge = 0xD
pub const cc_le = 0xE
pub const cc_g = 0xF

struct Fixup {
	pos   int // offset of a rel32 field
	label int
}

struct LitRef {
	pos int // offset of an imm32 field to receive (lit_base + off)
	off int
}

struct LabRef {
	pos   int // offset in the literal pool receiving a code address
	label int
}

pub struct Asm {
pub mut:
	code   []u8
	labels []int
	fixups []Fixup
	lits   []u8 // literal pool (strings, constants), appended after the code
	refs   []LitRef
	lab_refs []LabRef
}

pub fn (mut a Asm) b(x u8) {
	a.code << x
}

pub fn (mut a Asm) w32(x u32) {
	a.code << u8(x & 0xFF)
	a.code << u8((x >> 8) & 0xFF)
	a.code << u8((x >> 16) & 0xFF)
	a.code << u8((x >> 24) & 0xFF)
}

pub fn (mut a Asm) w64(x u64) {
	a.w32(u32(x & 0xFFFFFFFF))
	a.w32(u32(x >> 32))
}

pub fn (mut a Asm) pos() int {
	return a.code.len
}

pub fn (mut a Asm) new_label() int {
	a.labels << -1
	return a.labels.len - 1
}

pub fn (mut a Asm) bind(l int) {
	a.labels[l] = a.code.len
}

fn (mut a Asm) rel32(l int) {
	a.fixups << Fixup{a.code.len, l}
	a.w32(0)
}

pub fn (mut a Asm) jmp(l int) {
	a.b(0xE9)
	a.rel32(l)
}

pub fn (mut a Asm) jcc(cc int, l int) {
	a.b(0x0F)
	a.b(u8(0x80 + cc))
	a.rel32(l)
}

// lea rax, [rip + label]
pub fn (mut a Asm) lea_rax_label(l int) {
	a.b(0x48)
	a.b(0x8D)
	a.b(0x05)
	a.rel32(l)
}

pub fn (mut a Asm) ret() {
	a.b(0xC3)
}

// ---- literal pool ----
pub fn (mut a Asm) lit_align8() {
	for a.lits.len % 8 != 0 {
		a.lits << 0
	}
}

// Add a string block [len u32][bytes][0] and return its pool offset.
pub fn (mut a Asm) lit_str(s string) int {
	a.lit_align8()
	off := a.lits.len
	n := u32(s.len)
	a.lits << u8(n & 0xFF)
	a.lits << u8((n >> 8) & 0xFF)
	a.lits << u8((n >> 16) & 0xFF)
	a.lits << u8((n >> 24) & 0xFF)
	for i in 0 .. s.len {
		a.lits << s[i]
	}
	a.lits << 0
	return off
}

pub fn (mut a Asm) lit_f64(x f64) int {
	a.lit_align8()
	off := a.lits.len
	bits := unsafe { *(&u64(&x)) }
	for i in 0 .. 8 {
		a.lits << u8((bits >> u64(i * 8)) & 0xFF)
	}
	return off
}

// imm32 field that will hold the absolute address of pool item `off`
pub fn (mut a Asm) w32_litref(off int) {
	a.refs << LitRef{a.code.len, off}
	a.w32(0)
}

// ---- moves ----
// mov r32, imm32 (zero-extends into the 64-bit register)
pub fn (mut a Asm) mov_imm32(reg int, imm u32) {
	if reg >= 8 {
		a.b(0x41)
	}
	a.b(u8(0xB8 + (reg & 7)))
	a.w32(imm)
}

// mov r32, <address of literal>
pub fn (mut a Asm) mov_lit(reg int, off int) {
	if reg >= 8 {
		a.b(0x41)
	}
	a.b(u8(0xB8 + (reg & 7)))
	a.w32_litref(off)
}

// mov r64, [abs32]
pub fn (mut a Asm) load64(reg int, addr u32) {
	a.b(if reg >= 8 { u8(0x4C) } else { u8(0x48) })
	a.b(0x8B)
	a.b(u8(0x04 | ((reg & 7) << 3)))
	a.b(0x25)
	a.w32(addr)
}

// mov [abs32], r64
pub fn (mut a Asm) store64(addr u32, reg int) {
	a.b(if reg >= 8 { u8(0x4C) } else { u8(0x48) })
	a.b(0x89)
	a.b(u8(0x04 | ((reg & 7) << 3)))
	a.b(0x25)
	a.w32(addr)
}

// mov r32, [abs32]
pub fn (mut a Asm) load32(reg int, addr u32) {
	if reg >= 8 {
		a.b(0x44)
	}
	a.b(0x8B)
	a.b(u8(0x04 | ((reg & 7) << 3)))
	a.b(0x25)
	a.w32(addr)
}

// mov dword [abs32], imm32
pub fn (mut a Asm) store_imm32(addr u32, imm u32) {
	a.b(0xC7)
	a.b(0x04)
	a.b(0x25)
	a.w32(addr)
	a.w32(imm)
}

// cmp byte [abs32], imm8
pub fn (mut a Asm) cmp_byte_abs(addr u32, imm u8) {
	a.b(0x80)
	a.b(0x3C)
	a.b(0x25)
	a.w32(addr)
	a.b(imm)
}

// call [abs32]
pub fn (mut a Asm) call_abs(addr u32) {
	a.b(0xFF)
	a.b(0x14)
	a.b(0x25)
	a.w32(addr)
}

pub fn (mut a Asm) call_rax() {
	a.b(0xFF)
	a.b(0xD0)
}

pub fn (mut a Asm) jmp_rax() {
	a.b(0xFF)
	a.b(0xE0)
}

// mov r64, r64
pub fn (mut a Asm) mov_rr(dst int, src int) {
	mut rex := u8(0x48)
	if src >= 8 {
		rex |= 4
	}
	if dst >= 8 {
		rex |= 1
	}
	a.b(rex)
	a.b(0x89)
	a.b(u8(0xC0 | ((src & 7) << 3) | (dst & 7)))
}

pub fn (mut a Asm) push_r(reg int) {
	if reg >= 8 {
		a.b(0x41)
	}
	a.b(u8(0x50 + (reg & 7)))
}

pub fn (mut a Asm) pop_r(reg int) {
	if reg >= 8 {
		a.b(0x41)
	}
	a.b(u8(0x58 + (reg & 7)))
}

pub fn (mut a Asm) sub_rsp(n int) {
	a.b(0x48)
	a.b(0x83)
	a.b(0xEC)
	a.b(u8(n))
}

pub fn (mut a Asm) add_rsp(n int) {
	a.b(0x48)
	a.b(0x83)
	a.b(0xC4)
	a.b(u8(n))
}

// ---- BASIC value stack (r12 points to the next free 8-byte slot) ----
pub fn (mut a Asm) vs_push_xmm0() {
	// movsd [r12], xmm0 ; add r12, 8
	a.code << [u8(0xF2), 0x41, 0x0F, 0x11, 0x04, 0x24, 0x49, 0x83, 0xC4, 0x08]
}

pub fn (mut a Asm) vs_push_rax() {
	// mov [r12], rax ; add r12, 8
	a.code << [u8(0x49), 0x89, 0x04, 0x24, 0x49, 0x83, 0xC4, 0x08]
}

// sub r12, 8 ; movsd xmmN, [r12]
pub fn (mut a Asm) vs_pop_xmm(n int) {
	a.code << [u8(0x49), 0x83, 0xEC, 0x08]
	a.code << [u8(0xF2), 0x41, 0x0F, 0x10, u8(0x04 | (n << 3)), 0x24]
}

// sub r12, 8 ; mov reg, [r12]
pub fn (mut a Asm) vs_pop_reg(reg int) {
	a.code << [u8(0x49), 0x83, 0xEC, 0x08]
	a.b(if reg >= 8 { u8(0x4D) } else { u8(0x49) })
	a.b(0x8B)
	a.b(u8(0x04 | ((reg & 7) << 3)))
	a.b(0x24)
}

// ---- SSE2 scalar double ----
// movsd xmmN, [abs32]
pub fn (mut a Asm) movsd_load(n int, addr u32) {
	a.code << [u8(0xF2), 0x0F, 0x10, u8(0x04 | (n << 3)), 0x25]
	a.w32(addr)
}

// movsd [abs32], xmmN
pub fn (mut a Asm) movsd_store(addr u32, n int) {
	a.code << [u8(0xF2), 0x0F, 0x11, u8(0x04 | (n << 3)), 0x25]
	a.w32(addr)
}

// movsd xmm0, <literal pool f64>
pub fn (mut a Asm) movsd_lit(n int, off int) {
	a.code << [u8(0xF2), 0x0F, 0x10, u8(0x04 | (n << 3)), 0x25]
	a.w32_litref(off)
}

// F2 0F <op> modrm: arithmetic xmmD, xmmS (op: 58 add, 5C sub, 59 mul, 5E div, 51 sqrt)
pub fn (mut a Asm) sse_rr(op u8, dst int, src int) {
	a.code << [u8(0xF2), 0x0F, op, u8(0xC0 | (dst << 3) | src)]
}

// arithmetic with absolute memory operand
pub fn (mut a Asm) sse_rm(op u8, dst int, addr u32) {
	a.code << [u8(0xF2), 0x0F, op, u8(0x04 | (dst << 3)), 0x25]
	a.w32(addr)
}

pub fn (mut a Asm) sse_rlit(op u8, dst int, off int) {
	a.code << [u8(0xF2), 0x0F, op, u8(0x04 | (dst << 3)), 0x25]
	a.w32_litref(off)
}

pub fn (mut a Asm) movsd_rr(dst int, src int) {
	a.code << [u8(0xF2), 0x0F, 0x10, u8(0xC0 | (dst << 3) | src)]
}

pub fn (mut a Asm) ucomisd_rr(x int, y int) {
	a.code << [u8(0x66), 0x0F, 0x2E, u8(0xC0 | (x << 3) | y)]
}

pub fn (mut a Asm) xorpd(x int, y int) {
	a.code << [u8(0x66), 0x0F, 0x57, u8(0xC0 | (x << 3) | y)]
}

// cvttsd2si rax, xmm0  (truncate)
pub fn (mut a Asm) cvttsd2si_rax() {
	a.code << [u8(0xF2), 0x48, 0x0F, 0x2C, 0xC0]
}

// cvtsd2si rax, xmm0 (round to nearest)
pub fn (mut a Asm) cvtsd2si_rax() {
	a.code << [u8(0xF2), 0x48, 0x0F, 0x2D, 0xC0]
}

// cvtsi2sd xmm0, rax
pub fn (mut a Asm) cvtsi2sd_rax() {
	a.code << [u8(0xF2), 0x48, 0x0F, 0x2A, 0xC0]
}

// cvtsi2sd xmm0, eax (32-bit signed)
pub fn (mut a Asm) cvtsi2sd_eax() {
	a.code << [u8(0xF2), 0x0F, 0x2A, 0xC0]
}

// movq rax, xmm0 / movq xmm0, rax
pub fn (mut a Asm) movq_rax_xmm0() {
	a.code << [u8(0x66), 0x48, 0x0F, 0x7E, 0xC0]
}

pub fn (mut a Asm) movq_xmm0_rax() {
	a.code << [u8(0x66), 0x48, 0x0F, 0x6E, 0xC0]
}

// setcc al ; movzx eax, al ; neg eax ; cvtsi2sd xmm0, eax   (true = -1.0)
pub fn (mut a Asm) set_bool_xmm0(cc int) {
	a.code << [u8(0x0F), u8(0x90 + cc), 0xC0]
	a.code << [u8(0x0F), 0xB6, 0xC0]
	a.code << [u8(0xF7), 0xD8]
	a.cvtsi2sd_eax()
}

// ---- finishing ----
// Resolve labels and literal references given the load address of code[0].
pub fn (mut a Asm) finish(base u64) ![]u8 {
	lit_off := (a.code.len + 15) & ~15
	for lit_pad := a.code.len; lit_pad < lit_off; lit_pad++ {
		a.code << 0xCC
	}
	for f in a.fixups {
		target := a.labels[f.label]
		if target < 0 {
			return error('internal: unbound label')
		}
		rel := i64(target) - i64(f.pos + 4)
		v := u32(rel & 0xFFFFFFFF)
		a.code[f.pos] = u8(v & 0xFF)
		a.code[f.pos + 1] = u8((v >> 8) & 0xFF)
		a.code[f.pos + 2] = u8((v >> 16) & 0xFF)
		a.code[f.pos + 3] = u8((v >> 24) & 0xFF)
	}
	for r in a.refs {
		addr := u32(base + u64(lit_off) + u64(r.off))
		a.code[r.pos] = u8(addr & 0xFF)
		a.code[r.pos + 1] = u8((addr >> 8) & 0xFF)
		a.code[r.pos + 2] = u8((addr >> 16) & 0xFF)
		a.code[r.pos + 3] = u8((addr >> 24) & 0xFF)
	}
	for r in a.lab_refs {
		t := a.labels[r.label]
		if t < 0 {
			return error('internal: unbound label in table')
		}
		addr := u32(base + u64(t))
		a.lits[r.pos] = u8(addr & 0xFF)
		a.lits[r.pos + 1] = u8((addr >> 8) & 0xFF)
		a.lits[r.pos + 2] = u8((addr >> 16) & 0xFF)
		a.lits[r.pos + 3] = u8((addr >> 24) & 0xFF)
	}
	mut out := a.code.clone()
	out << a.lits
	return out
}

// Wrap machine code in a minimal static ELF64 executable (one RWX PT_LOAD
// segment mapped at prog_base). `body` is code followed by its literal pool.
pub fn elf_wrap(body []u8, entry_off int) []u8 {
	hdr := 64 + 56
	mut f := []u8{}
	// ELF header
	f << [u8(0x7F), `E`, `L`, `F`, 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]
	f << [u8(2), 0] // ET_EXEC
	f << [u8(62), 0] // EM_X86_64
	f << [u8(1), 0, 0, 0] // version
	elf_w64(mut f, prog_base + u64(hdr + entry_off))
	elf_w64(mut f, 64) // phoff
	elf_w64(mut f, 0) // shoff
	f << [u8(0), 0, 0, 0] // flags
	f << [u8(64), 0, u8(56), 0, 1, 0, 0, 0, 0, 0, 0, 0] // ehsize, phentsize, phnum, shentsize, shnum, shstrndx
	// program header
	total := u64(hdr + body.len)
	f << [u8(1), 0, 0, 0] // PT_LOAD
	f << [u8(7), 0, 0, 0] // RWX
	elf_w64(mut f, 0) // offset
	elf_w64(mut f, prog_base) // vaddr
	elf_w64(mut f, prog_base) // paddr
	elf_w64(mut f, total) // filesz
	elf_w64(mut f, total) // memsz
	elf_w64(mut f, 0x1000) // align
	f << body
	return f
}

fn elf_w64(mut f []u8, v u64) {
	for i in 0 .. 8 {
		f << u8((v >> u64(i * 8)) & 0xFF)
	}
}

// ---- integer helpers used for logical operators, ON GOTO, GOSUB ----
// cvttsd2si rcx, xmm0
pub fn (mut a Asm) cvttsd2si_rcx() {
	a.code << [u8(0xF2), 0x48, 0x0F, 0x2C, 0xC8]
}

pub fn (mut a Asm) and_rax_rcx() {
	a.code << [u8(0x48), 0x21, 0xC8]
}

pub fn (mut a Asm) or_rax_rcx() {
	a.code << [u8(0x48), 0x09, 0xC8]
}

pub fn (mut a Asm) xor_rax_rcx() {
	a.code << [u8(0x48), 0x31, 0xC8]
}

pub fn (mut a Asm) not_rax() {
	a.code << [u8(0x48), 0xF7, 0xD0]
}

// cmp eax, 0
pub fn (mut a Asm) cmp_eax_0() {
	a.code << [u8(0x83), 0xF8, 0x00]
}

// cmp rax, imm8
pub fn (mut a Asm) cmp_rax_imm8(n int) {
	a.code << [u8(0x48), 0x83, 0xF8, u8(n)]
}

// GOSUB return stack in r13: push return address / pop and jump
pub fn (mut a Asm) gs_push_rax() {
	// mov [r13+0], rax ; add r13, 8
	a.code << [u8(0x49), 0x89, 0x45, 0x00, 0x49, 0x83, 0xC5, 0x08]
}

pub fn (mut a Asm) gs_pop_jmp() {
	// sub r13, 8 ; mov rax, [r13+0] ; jmp rax
	a.code << [u8(0x49), 0x83, 0xED, 0x08, 0x49, 0x8B, 0x45, 0x00, 0xFF, 0xE0]
}

// mov rdi, rax / mov rsi, rax
pub fn (mut a Asm) mov_rdi_rax() {
	a.code << [u8(0x48), 0x89, 0xC7]
}

pub fn (mut a Asm) mov_rsi_rax() {
	a.code << [u8(0x48), 0x89, 0xC6]
}

// mov [abs32], eax
pub fn (mut a Asm) store32_eax(addr u32) {
	a.code << [u8(0x89), 0x04, 0x25]
	a.w32(addr)
}

// cvttsd2si eax, xmm0
pub fn (mut a Asm) cvttsd2si_eax() {
	a.code << [u8(0xF2), 0x0F, 0x2C, 0xC0]
}

// mov [abs32], rsp
pub fn (mut a Asm) store_rsp(addr u32) {
	a.code << [u8(0x48), 0x89, 0x24, 0x25]
	a.w32(addr)
}
