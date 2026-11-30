; x87 FPU maths (cdecl, doubles on the stack, result in st0).
; Exported under both kx87_* (used by V code) and libc names.
[bits 32]
section .text

%macro DEF 2
global %1
global %2
%1:
%2:
%endmacro

DEF kx87_sin, sin
    fld qword [esp + 4]
    fsin
    ret
DEF kx87_cos, cos
    fld qword [esp + 4]
    fcos
    ret
DEF kx87_tan, tan
    fld qword [esp + 4]
    fptan
    fstp st0
    ret
DEF kx87_atan, atan
    fld qword [esp + 4]
    fld1
    fpatan
    ret
DEF kx87_atan2, atan2
    fld qword [esp + 4]
    fld qword [esp + 12]
    fpatan
    ret
DEF kx87_sqrt, sqrt
    fld qword [esp + 4]
    fsqrt
    ret
DEF kx87_fabs, fabs
    fld qword [esp + 4]
    fabs
    ret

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
    fld qword [esp + 4]
    fldl2e
    fmulp st1, st0
    call exp2_st0
    ret
DEF kx87_log, log
    fldln2
    fld qword [esp + 4]
    fyl2x
    ret
DEF kx87_pow, pow
    fld qword [esp + 12]
    fld qword [esp + 4]
    fyl2x
    call exp2_st0
    ret

; rounding helpers: mode in %1 (0x0400 = down, 0x0800 = up, 0x0C00 = trunc)
%macro ROUND 3
DEF %1, %2
    sub esp, 8
    fnstcw [esp]
    mov ax, [esp]
    and ax, 0xF3FF
    or ax, %3
    mov [esp + 2], ax
    fldcw [esp + 2]
    fld qword [esp + 12]
    frndint
    fldcw [esp]
    add esp, 8
    ret
%endmacro

ROUND kx87_floor, floor, 0x0400
ROUND kx87_ceil, ceil, 0x0800
ROUND kx87_trunc, trunc, 0x0C00
