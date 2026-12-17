#!/bin/sh
# The terminal's FFI declarations (ga36_vterm.lua) against libvterm 0.3.3's and glibc's headers for armhf: the
# structure sizes and offsets LuaJIT computes, the constants and the function prototypes must all match, or the
# armhf compiler rejects the generated check.
# Run: ./build.sh run tests/term-ffi.sh
set -eu
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
luajit tests/term-ffi.lua rootfs/overlay/usr/local/share/ga36-term > "$t/check.c"
arm-linux-gnueabihf-gcc -std=gnu11 -Wall -Werror -c -o "$t/check.o" "$t/check.c"
echo PASS
