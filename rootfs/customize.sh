#!/bin/sh
# mmdebstrap customize hook of scripts/build-rootfs.sh; $1 is the new root. Runs as root in the build container.
set -eu
r=$1
# cp -r, not cp -a: existing directories (/ included) keep their owner and mode, new files are root's with the
# source mode minus the umask. cp -a would put the checkout's uid and mode on /, /etc and /usr.
cp -r out/apps/usr/local/. "$r/usr/local/"
cp -r rootfs/overlay/. "$r/"
# RetroArch reads core info, and so allows save states, only for the cores in its libretro_directory.
d=/usr/lib/arm-linux-gnueabihf/libretro
ln -s $d/nestopia_libretro.so $d/gambatte_libretro.so "$r/usr/local/lib/libretro/"
mkdir -p "$r/etc/emulationstation/themes"
cp -r out/src/es-theme-carbon "$r/etc/emulationstation/themes/carbon"
rm -rf "$r/etc/emulationstation/themes/carbon/.git"
cp -r out/src/es-theme-epicnoir "$r/etc/emulationstation/themes/epicnoir"
rm -rf "$r/etc/emulationstation/themes/epicnoir/.git"
find "$r/etc/emulationstation/themes" -name .DS_Store -delete
# The Tools system's logo in both, which have none for it.
cp -r rootfs/themes/. "$r/etc/emulationstation/themes/"
chmod 0440 "$r/etc/sudoers.d/ga36"
# Shown by ES (main menu version line, OPTIONS > VERSION AND BOARD INFO) as it is, so no trailing newline.
printf '%s' "${VERSION:-dev}" > "$r/etc/debianator-version"
chroot "$r" useradd -m -u 1000 -U -G video,render,input,audio -s /bin/bash ga36
# ES lists the theme sets in ~/.emulationstation/themes too: players put theirs in ROMS/themes. es_settings.cfg (from
# /etc/skel) picks carbon: without it ES takes the first set by name, which a player theme can be.
mkdir -p "$r/home/ga36/.emulationstation"
ln -s /roms/themes "$r/home/ga36/.emulationstation/themes"
chown -h 1000:1000 "$r/home/ga36/.emulationstation" "$r/home/ga36/.emulationstation/themes"
mkdir -p "$r/roms" "$r/var/log/journal"
chown 1000:1000 "$r/roms"
chroot "$r" systemctl enable emulationstation.service ga36-roms.service serial-getty@ttyGS0.service ga36-lowbat.timer
