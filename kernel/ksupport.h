/* Prototypes for assembly helpers. Force-included into the C that V generates. */
#ifndef PCV_KSUPPORT_H
#define PCV_KSUPPORT_H
#include <stdint.h>
#include <stddef.h>

/* cpu.asm: port I/O */
uint8_t  kinb(uint16_t port);
uint16_t kinw(uint16_t port);
uint32_t kind(uint16_t port);
void koutb(uint16_t port, uint8_t v);
void koutw(uint16_t port, uint16_t v);
void koutd(uint16_t port, uint32_t v);
void kinsw(uint16_t port, void *buf, uint32_t words);
void koutsw(uint16_t port, const void *buf, uint32_t words);

/* cpu.asm: CPU helpers */
void kcli(void);
void ksti(void);
void khlt(void);
unsigned long long kget_eflags(void);
unsigned long long kget_cr0(void);
unsigned long long kget_cr2(void);
void kload_idt(void *idtr);

/* entry.asm */
unsigned long long kbootinfo(void);
void kbios_call(void *regs);

/* isr.asm */
unsigned long long kisr_addr(uint32_t vector);

/* x87.asm: maths */
double kx87_sin(double x);
double kx87_cos(double x);
double kx87_tan(double x);
double kx87_atan(double x);
double kx87_atan2(double y, double x);
double kx87_sqrt(double x);
double kx87_exp(double x);
double kx87_log(double x);
double kx87_pow(double x, double y);
double kx87_floor(double x);
double kx87_ceil(double x);
double kx87_trunc(double x);
#endif
