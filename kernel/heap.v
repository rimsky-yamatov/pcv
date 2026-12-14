// Kernel heap: address-ordered first-fit allocator with coalescing.
// Backs malloc/calloc/realloc/free for V's generated code.

struct HeapBlk {
mut:
	size u64 // payload bytes
	used u64
	next &HeapBlk = unsafe { nil }
	prev &HeapBlk = unsafe { nil }
}

const blk_hdr = u64(32)

__global heap_head &HeapBlk
// next-fit: the search resumes here. Without it every allocation walks past all
// the live blocks, which made compiling a few hundred BASIC lines take minutes.
__global heap_rover &HeapBlk
__global heap_lo u64
__global heap_hi u64
__global heap_in_use u64
__global heap_ready = false

// V initialises constant arrays/maps in _vinit(), before main() can set the
// real heap up. Those allocations come from this small static arena and are
// never freed.
const early_size = 65536

__global early_buf [65536]u8
__global early_pos u64

fn early_alloc(n u64) voidptr {
	sz := (n + 15) & ~u64(15)
	start := u64(&early_buf[0]) + early_pos
	if early_pos + blk_hdr + sz > u64(early_size) {
		return unsafe { nil }
	}
	unsafe {
		mut b := &HeapBlk(start)
		b.size = sz
		b.used = 1
		b.next = nil
		b.prev = nil
	}
	early_pos += blk_hdr + sz
	return voidptr(start + blk_hdr)
}

fn in_early(p voidptr) bool {
	a := u64(p)
	base := u64(&early_buf[0])
	return a >= base && a < base + u64(early_size)
}

pub fn heap_init(start u64, end u64) {
	s := (start + 15) & ~u64(15)
	heap_lo = s
	heap_hi = end
	unsafe {
		mut b := &HeapBlk(s)
		b.size = end - s - blk_hdr
		b.used = 0
		b.next = nil
		b.prev = nil
		heap_head = b
		heap_rover = b
	}
	heap_in_use = 0
	heap_ready = true
}

pub fn heap_total() u64 {
	return heap_hi - heap_lo
}

pub fn heap_used() u64 {
	return heap_in_use
}

fn heap_alloc(n u64) voidptr {
	if !heap_ready {
		return early_alloc(n)
	}
	mut sz := (n + 15) & ~u64(15)
	if sz == 0 {
		sz = 16
	}
	unsafe {
		mut b := heap_rover
		mut wrapped := false
		for {
			if b == nil {
				if wrapped {
					break
				}
				wrapped = true
				b = heap_head
				continue
			}
			if wrapped && b == heap_rover {
				break
			}
			if b.used == 0 && b.size >= sz {
				if b.size >= sz + blk_hdr + 32 {
					mut nb := &HeapBlk(u64(b) + blk_hdr + sz)
					nb.size = b.size - sz - blk_hdr
					nb.used = 0
					nb.next = b.next
					nb.prev = b
					if b.next != nil {
						b.next.prev = nb
					}
					b.next = nb
					b.size = sz
				}
				b.used = 1
				heap_rover = b
				heap_in_use += b.size + blk_hdr
				return voidptr(u64(b) + blk_hdr)
			}
			b = b.next
		}
	}
	return unsafe { nil }
}

fn heap_free(p voidptr) {
	if p == unsafe { nil } || in_early(p) {
		return
	}
	unsafe {
		mut b := &HeapBlk(u64(p) - blk_hdr)
		if b.used == 0 {
			return
		}
		b.used = 0
		heap_in_use -= b.size + blk_hdr
		// merge with next
		if b.next != nil && b.next.used == 0 {
			if heap_rover == b.next {
				heap_rover = b
			}
			b.size += blk_hdr + b.next.size
			b.next = b.next.next
			if b.next != nil {
				b.next.prev = b
			}
		}
		// merge with previous
		if b.prev != nil && b.prev.used == 0 {
			mut pb := b.prev
			if heap_rover == b {
				heap_rover = pb
			}
			pb.size += blk_hdr + b.size
			pb.next = b.next
			if b.next != nil {
				b.next.prev = pb
			}
		}
	}
}

@[export: 'k_malloc']
pub fn k_malloc(n u64) voidptr {
	p := heap_alloc(n)
	if p == unsafe { nil } {
		serial_puts('[heap] out of memory\n')
	}
	return p
}

@[export: 'k_calloc']
pub fn k_calloc(n u64, m u64) voidptr {
	total := n * m
	p := heap_alloc(total)
	if p != unsafe { nil } {
		unsafe { C.memset(p, 0, total) }
	}
	return p
}

@[export: 'k_realloc']
pub fn k_realloc(p voidptr, n u64) voidptr {
	if p == unsafe { nil } {
		return heap_alloc(n)
	}
	unsafe {
		b := &HeapBlk(u64(p) - blk_hdr)
		if n <= b.size {
			return p
		}
		np := heap_alloc(n)
		if np == nil {
			return nil
		}
		C.memcpy(np, p, b.size)
		heap_free(p)
		return np
	}
}

@[export: 'k_free']
pub fn k_free(p voidptr) {
	heap_free(p)
}

fn C.memset(p voidptr, c int, n u64) voidptr
fn C.memcpy(d voidptr, s voidptr, n u64) voidptr
fn C.memmove(d voidptr, s voidptr, n u64) voidptr
