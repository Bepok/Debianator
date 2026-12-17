#!/bin/sh
# The terminal's on-screen keyboard (ga36_osk.lua): layout, moving the highlight, Shift and Ctrl.
# Run: ./build.sh run tests/term.sh
set -eu
# The LÖVE side is only run on the console: here it must at least compile.
for f in main.lua conf.lua; do luajit -bl rootfs/overlay/usr/local/share/ga36-term/$f > /dev/null; done
exec luajit tests/term.lua rootfs/overlay/usr/local/share/ga36-term
