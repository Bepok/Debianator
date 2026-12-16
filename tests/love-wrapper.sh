#!/bin/sh
# The LÖVE scaling wrapper: its pure maths (ga36_fit.lua: when to scale, where the picture goes, where a click lands),
# then conf.lua and main.lua booted against a stand-in love table with small test games.
# Run: ./build.sh run tests/love-wrapper.sh
set -eu
w=rootfs/overlay/usr/local/share/ga36-love
luajit tests/love-wrapper.lua "$w"
f=$(mktemp)
trap 'rm -f "$f"' EXIT
luajit tests/love-wrapper-boot.lua "$w" "$f"
