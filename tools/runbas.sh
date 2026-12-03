#!/bin/sh
# Run a BASIC program as AUTOEXEC.BAS on a scratch disk image and print the
# serial output:  runbas.sh prog.bas [seconds] [shot.png]
PROG=$1; SEC=${2:-5}; SHOT=$3
T=$(mktemp -d)
mkdir -p $T/root
cp rootfs/* $T/root/ 2>/dev/null
cp "$PROG" $T/root/AUTOEXEC.BAS
sh tools/mkimage.sh $T/t.img build/mbr.bin build/stage2.bin build/kernel.bin $T/root >/dev/null
if [ -n "$SHOT" ]; then
  (sleep $SEC; echo "screendump $T/s.ppm"; sleep 1; echo quit) | timeout $((SEC+8)) qemu-system-x86_64 \
    -drive file=$T/t.img,format=raw -display none -serial file:$T/serial.txt -monitor stdio -m 128 >/dev/null 2>&1
  python3 -c "from PIL import Image; Image.open('$T/s.ppm').save('$SHOT')"
else
  timeout $SEC qemu-system-x86_64 -drive file=$T/t.img,format=raw -display none \
    -serial file:$T/serial.txt -monitor none -m 128 >/dev/null 2>&1
fi
tr -d '\r' < $T/serial.txt | sed -n '3,$p'
rm -rf $T
