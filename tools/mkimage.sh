#!/bin/sh
# Build the PC-V disk image.
#   usage: mkimage.sh <out.img> <mbr.bin> <stage2.bin> <kernel.bin> [rootdir]
# Layout (512-byte sectors):
#   LBA 0            MBR + partition table
#   LBA 1..32        stage2 loader
#   LBA 64..         kernel
#   LBA 2048..32767  FAT16 data partition (type 0x06)
set -e
OUT=$1; MBR=$2; S2=$3; KERN=$4; ROOT=$5
TOTAL=32768
PSTART=2048
PSIZE=$((TOTAL - PSTART))
KSIZE=$(stat -c %s "$KERN")
KSEC=$(( (KSIZE + 511) / 512 ))
[ $KSEC -le 896 ] || { echo "kernel too large: $KSEC sectors (max 896)"; exit 1; }

dd if=/dev/zero of="$OUT" bs=512 count=$TOTAL status=none
python3 - "$OUT" "$MBR" "$S2" "$KERN" $KSEC $PSTART $PSIZE <<'PY'
import sys, struct
out, mbr, s2, kern, ksec, pstart, psize = sys.argv[1:5] + [int(x) for x in sys.argv[5:8]]
m = bytearray(open(mbr,'rb').read())
assert len(m) == 512
# partition entry 1: active, FAT16 (0x06), LBA addressed
entry = struct.pack('<B3sB3sII', 0x80, b'\xFE\xFF\xFF', 0x06, b'\xFE\xFF\xFF', pstart, psize)
m[446:462] = entry
m[510:512] = b'\x55\xAA'
s = bytearray(open(s2,'rb').read())
s[4:8] = struct.pack('<I', ksec)
k = open(kern,'rb').read()
with open(out, 'r+b') as f:
    f.seek(0); f.write(m)
    f.seek(512); f.write(s)
    f.seek(64*512); f.write(k)
PY
# FAT16 volume inside the image
mkfs.fat -F 16 -s 4 -S 512 -n PCV --offset $PSTART "$OUT" $((PSIZE / 2)) >/dev/null
if [ -n "$ROOT" ] && [ -d "$ROOT" ]; then
    MTOOLS_SKIP_CHECK=1 mcopy -i "$OUT@@$((PSTART * 512))" -s -Q "$ROOT"/* ::/ 2>/dev/null || true
fi
echo "built $OUT (kernel $KSEC sectors)"
