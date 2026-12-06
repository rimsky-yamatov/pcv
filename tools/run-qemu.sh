#!/bin/sh
# Boot PC-V from the ISO with a persistent data disk (created on first run).
#   run-qemu.sh [pcv.iso] [pcv-data.img]
ISO=${1:-$(ls pcv-*.iso 2>/dev/null | head -1)}
DATA=${2:-pcv-data.img}
[ -f "$ISO" ] || { echo "ISO not found (pass it as the first argument)"; exit 1; }
if [ ! -f "$DATA" ]; then
    if [ -f "$DATA.gz" ]; then gunzip -k "$DATA.gz"; else
        echo "$DATA not found: download pcv-data-*.img.gz from the release, or build one with"
        echo "  mkimage data $DATA 64"; exit 1
    fi
fi
exec qemu-system-x86_64 -m 128 -cdrom "$ISO" -boot d \
     -drive file="$DATA",format=raw,if=ide,index=1 "$@"
