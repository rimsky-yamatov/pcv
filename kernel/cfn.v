// Declarations of the assembly helpers (see cpu.asm / x87.asm / entry.asm).
// Prototypes for the C compiler live in ksupport.h.

fn C.kinb(port u16) u8
fn C.kinw(port u16) u16
fn C.kind(port u16) u32
fn C.koutb(port u16, v u8)
fn C.koutw(port u16, v u16)
fn C.koutd(port u16, v u32)
fn C.kinsw(port u16, buf voidptr, words u32)
fn C.koutsw(port u16, buf voidptr, words u32)

fn C.kcli()
fn C.ksti()
fn C.khlt()
fn C.kget_eflags() u64
fn C.kget_cr0() u64
fn C.kget_cr2() u64
fn C.kload_idt(idtr voidptr)
fn C.kbios_call(regs voidptr)

fn C.kx87_sin(x f64) f64
fn C.kx87_cos(x f64) f64
fn C.kx87_tan(x f64) f64
fn C.kx87_atan(x f64) f64
fn C.kx87_atan2(y f64, x f64) f64
fn C.kx87_sqrt(x f64) f64
fn C.kx87_exp(x f64) f64
fn C.kx87_log(x f64) f64
fn C.kx87_pow(x f64, y f64) f64
fn C.kx87_floor(x f64) f64
fn C.kx87_ceil(x f64) f64
fn C.kx87_trunc(x f64) f64

fn C.kisr_addr(v u32) u64
fn C.kbootinfo() u64

// Thin V-style wrappers
@[inline]
pub fn inb(port u16) u8 {
	return C.kinb(port)
}

@[inline]
pub fn inw(port u16) u16 {
	return C.kinw(port)
}

@[inline]
pub fn ind(port u16) u32 {
	return C.kind(port)
}

@[inline]
pub fn outb(port u16, v u8) {
	C.koutb(port, v)
}

@[inline]
pub fn outw(port u16, v u16) {
	C.koutw(port, v)
}

@[inline]
pub fn outd(port u16, v u32) {
	C.koutd(port, v)
}

@[inline]
pub fn cli() {
	C.kcli()
}

@[inline]
pub fn sti() {
	C.ksti()
}

@[inline]
pub fn hlt() {
	C.khlt()
}

// Raw physical memory access (flat 32-bit segments, no paging).
@[inline]
pub fn peek8(addr u64) u8 {
	return unsafe { *(&u8(addr)) }
}

@[inline]
pub fn peek16(addr u64) u16 {
	return unsafe { *(&u16(addr)) }
}

@[inline]
pub fn peek32(addr u64) u32 {
	return unsafe { *(&u32(addr)) }
}

@[inline]
pub fn poke8(addr u64, v u8) {
	unsafe {
		*(&u8(addr)) = v
	}
}

@[inline]
pub fn poke16(addr u64, v u16) {
	unsafe {
		*(&u16(addr)) = v
	}
}

@[inline]
pub fn poke32(addr u64, v u32) {
	unsafe {
		*(&u32(addr)) = v
	}
}

@[inline]
pub fn peek64(addr u64) u64 {
	return unsafe { *(&u64(addr)) }
}

@[inline]
pub fn poke64(addr u64, v u64) {
	unsafe {
		*(&u64(addr)) = v
	}
}

fn C.kerr_jump(addr u64)
