#!/bin/sh
# The terminal's on-screen keyboard (ga36_osk.lua): layout, moving the highlight, Shift and Ctrl.
# Run: ./build.sh run tests/term.sh
set -eu
exec luajit tests/term.lua rootfs/overlay/usr/local/share/ga36-term
