#!/bin/sh
# Runs inside the throwaway armhf chroot of scripts/build-apps.sh. Builds into /stage and writes the Debian packages
# the results link at run time to /stage/runtime-deps.list.
set -eu
j=$(nproc)
es=/stage/usr/local/lib/emulationstation
lr=/stage/usr/local/lib/libretro
mkdir -p "$es" "$lr"

cmake -S /src/emulationstation -B /tmp/es -DGLES=ON -DCMAKE_BUILD_TYPE=Release
make -C /tmp/es -j"$j"
# ES writes its binary into the source directory and looks for resources/ beside it.
cp /src/emulationstation/emulationstation "$es/"
cp -r /src/emulationstation/resources "$es/"

core() { # tree makefile output
	make -C "/src/$1" -f "$2" platform=classic_armv7_a7 LIBM=-lm -j"$j"
	cp "/src/$1/$3" "$lr/"
}
core snes9x2010 Makefile.libretro snes9x2010_libretro.so
core gpsp Makefile gpsp_libretro.so
core picodrive Makefile.libretro picodrive_libretro.so
core beetle-pce-fast Makefile mednafen_pce_fast_libretro.so
core pcsx_rearmed Makefile.libretro pcsx_rearmed_libretro.so
# DOSBox Pure has no classic_armv7_a7 platform, and its Makefile picks Cortex-A72 flags from uname -m (armv7l under
# qemu), code that can crash on the A7: set the flags here.
make -C /src/dosbox-pure CPUFLAGS="-marm -mcpu=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard" -j"$j"
cp /src/dosbox-pure/dosbox_pure_libretro.so "$lr/"

# Cores cross-compiled by scripts/build-cross.sh; staged before the ldd scan below so their libraries ship.
cp -a /src/cross/. /stage/

# Charge screen, run as init= on a charger power-on (apps/ga36-charge.c).
mkdir -p /stage/usr/local/sbin
cc -O2 -Wall -Wextra -Werror -o /stage/usr/local/sbin/ga36-charge /src/ga36-charge.c

# Gamepad-to-key mapper for LÖVE games (ga36-love).
cmake -S /src/gptokeyb -B /tmp/gptokeyb -DCMAKE_BUILD_TYPE=Release -DENABLE_X11=OFF
make -C /tmp/gptokeyb -j"$j"
mkdir -p /stage/usr/local/bin
cp /tmp/gptokeyb/gptokeyb /stage/usr/local/bin/

for f in "$es/emulationstation" "$lr"/*.so /stage/usr/local/sbin/ga36-charge /stage/usr/local/bin/gptokeyb; do ldd "$f"; done | awk '/=> \//{print $3}' | sort -u > /tmp/libs
while read -r lib; do
	dpkg -S "$(realpath "$lib")" 2>/dev/null || dpkg -S "$lib"
done < /tmp/libs > /tmp/owners
cut -d: -f1 /tmp/owners | sort -u > /stage/runtime-deps.list
