#!/bin/sh
# Boot the image in QEMU headless and save a screenshot: shot.sh out.png [seconds] [qemu args...]
OUT=${1:-/tmp/shot.png}; SEC=${2:-3}; shift 2 2>/dev/null
(sleep $SEC; echo "screendump /tmp/_pcv.ppm"; sleep 1; echo quit) | \
  timeout $((SEC + 8)) ${QEMU:-qemu-system-x86_64} -drive file=build/pcv.img,format=raw \
  -display none -serial file:/tmp/_pcv_serial.txt -monitor stdio -m 128 "$@" >/dev/null 2>&1
python3 -c "
from PIL import Image
Image.open('/tmp/_pcv.ppm').save('$OUT')"
