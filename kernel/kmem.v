// Fixed physical memory layout (identity mapped, long mode).
//
//   0x000100000  kernel image + bss    (loaded by stage2 via INT 15h/87h, up to 0x1F0000)
//   0x000200000..0x2F0000  kernel stack (grows down from 0x2F0000)
//   0x0002F0000  long-mode page tables
//   0x000300000  runtime function table for compiled programs
//   0x000301000  program control page (poll flag, current line, ...)
//   0x000302000  BASIC variable slots (8 bytes each)
//   0x000380000  BASIC value stack
//   0x000390000  BASIC GOSUB stack
//   0x000400000  program space: user ELF images are loaded here (to 0xA00000)
//   0x000A00000  the desktop, /SYSTEM/GUI.ELF (to 0x1000000)
//   0x001000000  kernel heap (to the end of RAM)

pub const rt_table_addr = u64(0x300000)
pub const ctl_addr = u64(0x301000)
pub const var_area = u64(0x302000)
pub const var_area_end = u64(0x380000)
pub const vstack_addr = u64(0x380000)
pub const gstack_addr = u64(0x390000)
pub const prog_base = u64(0x400000)
pub const gui_base = u64(0xA00000) // the desktop (a system ELF) lives above the user programs
pub const prog_end = u64(0x1000000)
pub const heap_base = u64(0x1000000)

// control page fields
pub const ctl_poll = ctl_addr + 0 // u8: set by the timer/keyboard IRQ
pub const ctl_line = ctl_addr + 4 // u32: line number being executed
pub const ctl_defseg = ctl_addr + 8 // u32: DEF SEG value
pub const ctl_lastx = ctl_addr + 12 // i32: last graphics point
pub const ctl_lasty = ctl_addr + 16 // i32
pub const ctl_rsp = ctl_addr + 24 // u64: rsp of the running program (for ON ERROR)
