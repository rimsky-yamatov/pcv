#!/bin/sh
# Install the build/test dependencies and build the pinned V compiler (.v-version).
# Used by the GitHub Actions workflows; also handy on a fresh Debian/Ubuntu box.
set -e
SUDO=""
[ "$(id -u)" -ne 0 ] && SUDO="sudo"
$SUDO apt-get update -qq
$SUDO apt-get install -y -qq build-essential nasm mtools dosfstools xorriso \
    qemu-system-x86 qemu-utils git make
VSHA=$(cat "$(dirname "$0")/../.v-version")
VDIR=${V_DIR:-$HOME/v}
if [ ! -x "$VDIR/v" ]; then
    mkdir -p "$VDIR"
    git -C "$VDIR" init -q
    git -C "$VDIR" fetch -q --depth 1 https://github.com/vlang/v.git "$VSHA"
    git -C "$VDIR" checkout -q FETCH_HEAD
    make -C "$VDIR" >/dev/null
fi
echo "V: $("$VDIR/v" version)"
