# PC-V build system
V        ?= v
CC       ?= gcc
NASM     ?= nasm
LD       ?= ld
OBJCOPY  ?= objcopy
QEMU     ?= qemu-system-x86_64

BUILD    := build
LIBGCC   := $(shell $(CC) -m64 -print-libgcc-file-name)

CFLAGS   := -m64 -mcmodel=small -ffreestanding -fno-pic -fno-pie -mno-red-zone \
            -fno-stack-protector -fno-builtin -fno-asynchronous-unwind-tables \
            -fno-tree-loop-distribute-patterns -O2 -w -nostdlib \
            -D_Thread_local= -Dthread_local= -include kernel/ksupport.h
VFLAGS   := -gc none -enable-globals -d no_backtrace -d no_segfault_handler -b c

VSRC     := $(wildcard kernel/*.v)
ASMSRC   := $(wildcard kernel/*.asm)
ASMOBJ   := $(patsubst kernel/%.asm,$(BUILD)/%.o,$(ASMSRC))

.PHONY: all run run-serial clean zip
all: $(BUILD)/pcv.img

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/mbr.bin: boot/mbr.asm boot/config.inc | $(BUILD)
	$(NASM) -f bin -i boot/ $< -o $@

$(BUILD)/stage2.bin: boot/stage2.asm boot/config.inc $(wildcard boot/*.inc) | $(BUILD)
	$(NASM) -f bin -i boot/ $< -o $@

$(BUILD)/%.o: kernel/%.asm boot/config.inc | $(BUILD)
	$(NASM) -f elf64 -i kernel/ $< -o $@

$(BUILD)/kernel_v.c: $(VSRC) | $(BUILD)
	$(V) $(VFLAGS) -o $@ kernel

$(BUILD)/kernel_v.o: $(BUILD)/kernel_v.c kernel/ksupport.h Makefile
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD)/kernel.elf: $(ASMOBJ) $(BUILD)/kernel_v.o kernel/kernel.ld
	$(LD) -m elf_x86_64 -z max-page-size=0x1000 -z noexecstack -T kernel/kernel.ld -nostdlib -o $@ $(BUILD)/entry.o $(filter-out $(BUILD)/entry.o,$(ASMOBJ)) $(BUILD)/kernel_v.o $(LIBGCC)

$(BUILD)/kernel.bin: $(BUILD)/kernel.elf
	$(OBJCOPY) -O binary $< $@

$(BUILD)/pcv.img: $(BUILD)/mbr.bin $(BUILD)/stage2.bin $(BUILD)/kernel.bin tools/mkimage.sh $(shell find rootfs -type f)
	sh tools/mkimage.sh $@ $(BUILD)/mbr.bin $(BUILD)/stage2.bin $(BUILD)/kernel.bin rootfs

run: $(BUILD)/pcv.img
	$(QEMU) -drive file=$<,format=raw -serial stdio -m 128

run-serial: $(BUILD)/pcv.img
	timeout 10 $(QEMU) -drive file=$<,format=raw -display none -serial stdio -monitor none -m 128 || true

clean:
	rm -rf $(BUILD)
