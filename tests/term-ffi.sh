#!/bin/sh
# The terminal's FFI declarations (ga36_vterm.lua) against libvterm 0.3.3's and glibc's headers for armhf: the
# structure sizes and offsets LuaJIT computes (checked by the host compiler, as this LuaJIT is the host's), the
# constants and the function prototypes (checked by the armhf compiler) must all match, or the check does not compile.
# Run: ./build.sh run tests/term-ffi.sh
set -eu
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
luajit tests/term-ffi.lua rootfs/overlay/usr/local/share/ga36-term > "$t/check.c"
gcc -std=gnu11 -Wall -Werror -DLAYOUT -c -o "$t/layout.o" "$t/check.c"
arm-linux-gnueabihf-gcc -std=gnu11 -Wall -Werror -c -o "$t/check.o" "$t/check.c"
echo PASS
