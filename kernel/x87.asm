; x87 FPU maths (System V AMD64: doubles in xmm0/xmm1, result in xmm0).
; Exported under both kx87_* (used by V code) and libc names.
[bits 64]
section .text

%macro DEF 2
global %1
global %2
%1:
%2:
%endmacro

; load xmm0 -> st0 (uses stack scratch, interrupts may push below rsp so
; space is reserved explicitly)
%macro LD0 0
    sub rsp, 24
    movsd [rsp], xmm0
    fld qword [rsp]
%endmacro
; store st0 -> xmm0 and return
%macro RET0 0
    fstp qword [rsp]
    movsd xmm0, [rsp]
    add rsp, 24
    ret
%endmacro

DEF kx87_sin, sin
    LD0
    fsin
    RET0
DEF kx87_cos, cos
    LD0
    fcos
    RET0
DEF kx87_tan, tan
    LD0
    fptan
    fstp st0
    RET0
DEF kx87_atan, atan
    LD0
    fld1
    fpatan
    RET0
DEF kx87_atan2, atan2          ; atan2(y = xmm0, x = xmm1)
    sub rsp, 24
    movsd [rsp], xmm0
    movsd [rsp + 8], xmm1
    fld qword [rsp]
    fld qword [rsp + 8]
    fpatan
    RET0
DEF kx87_sqrt, sqrt
    sqrtsd xmm0, xmm0
    ret
DEF kx87_fabs, fabs
    LD0
    fabs
    RET0

; st0 = 2^st0
exp2_st0:
    fld st0
    frndint
    fsub st1, st0
    fxch
    f2xm1
    fld1
    faddp st1, st0
    fscale
    fstp st1
    ret

DEF kx87_exp, exp
    LD0
    fldl2e
    fmulp st1, st0
    call exp2_st0
    RET0
DEF kx87_log, log
    sub rsp, 24
    movsd [rsp], xmm0
    fldln2
    fld qword [rsp]
    fyl2x
    RET0
DEF kx87_pow, pow               ; pow(x = xmm0, y = xmm1)
    sub rsp, 24
    movsd [rsp], xmm0
    movsd [rsp + 8], xmm1
    fld qword [rsp + 8]
    fld qword [rsp]
    fyl2x
    call exp2_st0
    RET0

; rounding helpers: mode bits in %3 (0x0400 = down, 0x0800 = up, 0x0C00 = trunc)
%macro ROUND 3
DEF %1, %2
    sub rsp, 24
    movsd [rsp + 8], xmm0
    fnstcw [rsp]
    mov ax, [rsp]
    and ax, 0xF3FF
    or ax, %3
    mov [rsp + 2], ax
    fldcw [rsp + 2]
    fld qword [rsp + 8]
    frndint
    fldcw [rsp]
    fstp qword [rsp + 8]
    movsd xmm0, [rsp + 8]
    add rsp, 24
    ret
%endmacro

ROUND kx87_floor, floor, 0x0400
ROUND kx87_ceil, ceil, 0x0800
ROUND kx87_trunc, trunc, 0x0C00
