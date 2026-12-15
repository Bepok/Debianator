#!/bin/sh
# The LÖVE scaling wrapper's pure maths (ga36_fit.lua): when to scale, where the picture goes, where a click lands.
# Run: ./build.sh run tests/love-wrapper.sh
set -eu
exec luajit tests/love-wrapper.lua rootfs/overlay/usr/local/share/ga36-love
