/* Prototypes for assembly helpers and V-exported entry points.
 * Force-included into the C that V generates. */
#ifndef PCV_KSUPPORT_H
#define PCV_KSUPPORT_H
#include <stdint.h>
#include <stddef.h>

/* entry.asm: port I/O */
uint8_t  kinb(uint16_t port);
uint16_t kinw(uint16_t port);
uint32_t kind(uint16_t port);
void koutb(uint16_t port, uint8_t v);
void koutw(uint16_t port, uint16_t v);
void koutd(uint16_t port, uint32_t v);
void kinsw(uint16_t port, void *buf, uint32_t words);
void koutsw(uint16_t port, const void *buf, uint32_t words);

/* entry.asm: CPU helpers */
void kcli(void);
void ksti(void);
void khlt(void);
uint32_t kget_eflags(void);
uint32_t kget_cr0(void);
uint32_t kget_cr2(void);
void kload_idt(void *idtr);
void kload_gdt(void *gdtr);
void kbios_call(void *regs);

/* entry.asm: x87 maths */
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
double kx87_trunc(double x);

/* entry.asm: misc */
uint32_t kbootinfo(void);
void kcall_addr(uint32_t addr);

/* V-exported libc back-ends */
void *k_malloc(uint32_t n);
void *k_calloc(uint32_t n, uint32_t m);
void *k_realloc(void *p, uint32_t n);
void k_free(void *p);
uint32_t k_fwrite(const void *p, uint32_t size, uint32_t n, void *f);
void k_exit(int code);
#endif
