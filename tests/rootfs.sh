#!/bin/sh
# The release rootfs tarball: packages, apps, overlay, user, services, mixer defaults, no build tools.
# Run: ./build.sh run tests/rootfs.sh
set -eu
r=out/rootfs/rootfs.tar
[ -f "$r" ] || { echo "FAIL: $r missing (./build.sh rootfs)"; exit 1; }
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
tar --numeric-owner -tvf "$r" > "$t/list"
fail=0
bad() { echo "FAIL: $*"; fail=1; }
has() { awk -v p="./$1" '$6 == p {f=1} END {exit !f}' "$t/list"; }
owner() { awk -v p="./$1" '$6 == p {print $1, $2}' "$t/list"; }
file() { tar -xOf "$r" "./$1"; }

for p in usr/local/lib/emulationstation/emulationstation usr/local/lib/libretro/pcsx_rearmed_libretro.so \
	usr/bin/retroarch usr/lib/arm-linux-gnueabihf/libGL.so.1 usr/lib/arm-linux-gnueabihf/libretro/nestopia_libretro.so \
	usr/lib/arm-linux-gnueabihf/libretro/gambatte_libretro.so etc/emulationstation/themes/carbon/readme.txt etc/emulationstation/themes/epicnoir/theme.xml \
	etc/emulationstation/themes/carbon/tools/theme.xml etc/emulationstation/themes/carbon/tools/art/system.svg \
	etc/emulationstation/themes/epicnoir/tools/theme.xml etc/emulationstation/es_input.cfg \
	etc/systemd/system/multi-user.target.wants/emulationstation.service \
	etc/systemd/system/multi-user.target.wants/ga36-roms.service usr/local/sbin/ga36-roms-part \
	etc/systemd/system/getty.target.wants/serial-getty@ttyGS0.service var/log/journal/ home/ga36/ roms/ \
	etc/systemd/system/timers.target.wants/ga36-lowbat.timer usr/lib/systemd/system-sleep/ga36-alsa etc/systemd/logind.conf.d/ga36.conf \
	etc/triggerhappy/triggers.d/ga36.conf usr/sbin/thd usr/local/sbin/ga36-charge usr/sbin/hwclock; do
	has "$p" || bad "$p missing"
done
file etc/emulationstation/es_input.cfg > "$t/input.cfg" 2>/dev/null || true
[ "$(grep -c '<input ' "$t/input.cfg")" -ge 17 ] || bad "es_input.cfg has fewer than 17 inputs"
# thd combos are EVENT+MODIFIER: the modifier (FN) comes last.
file etc/triggerhappy/triggers.d/ga36.conf > "$t/thd.conf"
grep -q "^KEY_VOLUMEUP+KEY_FN" "$t/thd.conf" || bad "thd: no KEY_VOLUMEUP+KEY_FN trigger"
grep -q "^KEY_VOLUMEDOWN+KEY_FN" "$t/thd.conf" || bad "thd: no KEY_VOLUMEDOWN+KEY_FN trigger"
grep -q "^KEY_FN+" "$t/thd.conf" && bad "thd: KEY_FN+ order is not valid"
file etc/fstab | grep -q '^LABEL=ROMS /roms exfat ' || bad "fstab ROMS"
file etc/systemd/system/ga36-roms.service | grep ^ExecStart= | sed -n 2,3p | tr "\n" " " | grep -q "^ExecStart=-/usr/sbin/fsck.exfat -p /dev/mmcblk0p3 ExecStart=-/bin/mount /roms " || bad "ga36-roms fsck then tolerant mount"
for p in usr/bin/gcc usr/bin/cmake etc/emulationstation/themes/carbon/.git/ etc/emulationstation/themes/epicnoir/.git/ \
	etc/emulationstation/themes/epicnoir/.DS_Store; do
	has "$p" && bad "$p present"
done
grep -q '/\.DS_Store$' "$t/list" && bad "a .DS_Store is in the rootfs"
# ES writes a system's gamelist into its folder unless one exists in ~/.emulationstation/gamelists; Tools' folder is
# root's.
for h in etc/skel home/ga36; do
	file $h/.emulationstation/gamelists/tools/gamelist.xml 2>/dev/null | grep -qF '<path>./Terminal.sh</path>' ||
		bad "$h has no Tools gamelist with Terminal"
done
# The Debian RetroArch build must carry the KMS/GBM context (video_driver gl without X11).
file usr/bin/retroarch > "$t/retroarch" 2>/dev/null || true
readelf -d "$t/retroarch" | grep -q 'libgbm\.so\.1' || bad "retroarch does not link libgbm"
[ "$(owner usr/local/lib/emulationstation/emulationstation)" = "-rwxr-xr-x 0/0" ] || bad "ES not root-owned 755"
[ "$(owner etc/sudoers.d/ga36)" = "-r--r----- 0/0" ] || bad "sudoers drop-in not root 0440"
[ "$(owner home/ga36/ | cut -d' ' -f2)" = 1000/1000 ] || bad "home not owned by ga36"
# Player themes: ES reads ~/.emulationstation/themes, a link to the ROMS folder ga36-roms-dirs makes.
awk '$6 == "./home/ga36/.emulationstation/themes" && $1 ~ /^l/ && $8 == "/roms/themes" {f=1} END {exit !f}' "$t/list" \
	|| bad "themes link"
# Carbon is picked explicitly: with no ThemeSet, ES takes the first set by name, which a player theme can be.
file home/ga36/.emulationstation/es_settings.cfg 2>/dev/null | grep -q '<string name="ThemeSet" value="carbon" />' \
	|| bad "es_settings.cfg does not pick carbon"
for p in home/ga36/.emulationstation/ home/ga36/.emulationstation/themes home/ga36/.emulationstation/es_settings.cfg \
	home/ga36/.emulationstation/gamelists/tools/ home/ga36/.emulationstation/gamelists/tools/gamelist.xml; do
	[ "$(owner $p | cut -d' ' -f2)" = 1000/1000 ] || bad ".emulationstation owner: $p"
	# ES saves settings and gamelists there as ga36.
	case "$(owner $p | cut -d' ' -f1)" in drwx*|-rw-*|l*) ;; *) bad ".emulationstation not writable by ga36: $p" ;; esac
done
for d in ./ etc/ usr/ usr/local/ var/; do
	[ "$(owner "${d#./}")" = "drwxr-xr-x 0/0" ] || bad "$d not root 755"
done
for g in video render input audio; do
	file etc/group | grep -q "^$g:.*[:,]ga36\(,\|$\)" || bad "ga36 not in $g"
done
file etc/fstab | grep -q '^PARTUUID=47413336-02 / ext4 ' || bad "fstab root"
# Without a fixed size systemd queries it over ttyGS0 and, with no USB cable, holds up EmulationStation's start.
g=$(file etc/systemd/system/serial-getty@ttyGS0.service.d/autologin.conf)
echo "$g" | grep -qx 'TTYRows=24' && echo "$g" | grep -qx 'TTYColumns=80' || bad "ttyGS0 getty has no fixed TTY size"
file etc/locale.conf | grep -qx LANG=C.UTF-8 || bad "locale.conf"
# sudo resolves the hostname; without this line every sudo call warns "unable to resolve host".
file etc/hosts 2>/dev/null | grep -qx "127.0.1.1	$(file etc/hostname)" || bad "hosts has no 127.0.1.1 line for the hostname"
file etc/systemd/zram-generator.conf | grep -qx 'zram-size = 256' || bad "zram size"
file etc/debianator-version 2>/dev/null | grep -qx 'v[0-9].*\|[0-9a-f]\{7,\}.*' || bad "no image version"
# ES shows the file as it is (its trim keeps a newline), so the version has no trailing newline.
[ "$(file etc/debianator-version 2>/dev/null | wc -l)" = 0 ] || bad "image version ends in a newline"
a=$(file var/lib/alsa/asound.state)
echo "$a" | grep -A4 "name 'AIF1 DA0 Playback Volume'" | grep -q 'value.0 160' || bad "AIF1 DA0 not 0 dB"
echo "$a" | grep -A4 "name 'AIF1 DA0 Stereo Playback Route'" | grep -q "value.0 'Reverse Stereo'" || bad "stereo not reversed"
echo "$a" | grep -A4 "name 'DAC Playback Volume'" | grep -q 'value.0 160' || bad "DAC not 0 dB"
echo "$a" | grep -A4 "name 'Headphone Playback Volume'" | grep -q 'value 50' || bad "Headphone default not 50"
es=$(file etc/emulationstation/es_systems.cfg)
for c in $(echo "$es" | sed -n 's:.*-L \([^ ]*\) .*:\1:p'); do
	has "${c#/}" || bad "es_systems core $c missing"
done
[ "$(echo "$es" | grep -c '<system>')" = 16 ] || bad "es_systems does not list 16 systems"
echo "$es" | grep -A3 '<name>pc</name>' | grep '<extension>' | tr ' <>' '\n\n\n' > "$t/pcext"
for e in .zip .ZIP .dosz .DOSZ .exe .EXE .com .COM .bat .BAT .conf .CONF; do grep -qx -- "$e" "$t/pcext" || bad "DOS extension $e missing"; done
echo "$es" | grep '<command>' | grep -v '<command>ga36-retroarch ' | grep -v '<command>ga36-vcmi %ROM%<' |
	grep -v '<command>ga36-love %ROM%<' | grep -qv '<command>%ROM%<' &&
	bad "es_systems command not through ga36-retroarch, ga36-vcmi, ga36-love or a tools script"
# LÖVE games: .love files in ROMS/love2d, run by ga36-love (docs/specs/2026-12-15-love-design.md).
echo "$es" | grep -A7 '<name>love2d</name>' | tr -d '\t' > "$t/love.sys"
for l in '<fullname>LÖVE</fullname>' '<path>/roms/love2d</path>' '<extension>.love .LOVE</extension>' \
	'<command>ga36-love %ROM%</command>' '<platform>love</platform>' '<theme>love</theme>'; do
	grep -qxF "$l" "$t/love.sys" || bad "love2d system lacks $l"
done
[ "$(echo "$es" | grep -o '<name>[^<]*</name>' | tail -3 | tr -d '\n')" = '<name>love2d</name><name>heroes3</name><name>tools</name>' ] ||
	bad "love2d, heroes3 and tools are not the last three systems"
# Terminal: Tools > Terminal runs the LÖVE program in ga36-term (docs/specs/2026-12-17-terminal-design.md).
echo "$es" | grep -A7 '<name>tools</name>' | tr -d '\t' > "$t/tools.sys"
for l in '<fullname>Tools</fullname>' '<path>/usr/local/share/ga36-tools</path>' '<extension>.sh</extension>' \
	'<command>%ROM%</command>' '<platform>tools</platform>' '<theme>tools</theme>'; do
	grep -qxF "$l" "$t/tools.sys" || bad "tools system lacks $l"
done
[ "$(echo "$es" | grep -c '<command>%ROM%</command>')" = 1 ] || bad "a system other than tools runs %ROM% directly"
for p in usr/bin/nano usr/lib/arm-linux-gnueabihf/libvterm.so.0 usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf \
	usr/local/share/ga36-term/conf.lua usr/local/share/ga36-term/main.lua usr/local/share/ga36-term/ga36_osk.lua \
	usr/local/share/ga36-term/ga36_vterm.lua usr/local/share/ga36-term/ga36_scroll.lua; do
	has "$p" || bad "$p missing"
done
for p in usr/local/share/ga36-term/shell usr/local/share/ga36-tools/Terminal.sh; do
	[ "$(owner $p)" = "-rwxr-xr-x 0/0" ] || bad "$p not a root-owned 0755 file"
done
file usr/local/share/ga36-tools/Terminal.sh > "$t/Terminal.sh"
sh -n "$t/Terminal.sh" || bad "Terminal.sh is not valid sh"
for l in 'SDL_VIDEODRIVER=kmsdrm' 'SDL_GAMECONTROLLERCONFIG_FILE=' 'TERM=xterm-256color' 'love /usr/local/share/ga36-term'; do
	grep -qF "$l" "$t/Terminal.sh" || bad "Terminal.sh lacks $l"
done
file usr/local/share/ga36-term/shell > "$t/shell"
bash -n "$t/shell" || bad "ga36-term/shell is not valid bash"
# The fd loop is what keeps a program left running in the background from holding the screen and the pad; the unset
# keeps the launcher's SDL settings out of the shell's programs.
for l in 'for fd in /proc/self/fd/*' 'exec $fd>&-' 'unset SDL_VIDEODRIVER SDL_GAMECONTROLLERCONFIG SDL_GAMECONTROLLERCONFIG_FILE' \
	'cd /home/ga36' 'exec bash -l'; do grep -qF "$l" "$t/shell" || bad "ga36-term/shell lacks $l"; done
for p in usr/bin/love usr/local/bin/gptokeyb usr/local/share/ga36-love/main.lua usr/local/share/ga36-love/conf.lua \
	usr/local/share/ga36-love/ga36_fit.lua usr/local/share/ga36-love/default.gptk etc/udev/rules.d/70-ga36-uinput.rules; do
	has "$p" || bad "$p missing"
done
for p in usr/local/bin/ga36-love usr/local/sbin/ga36-quit; do
	[ "$(owner $p)" = "-rwxr-xr-x 0/0" ] || bad "$p not a root-owned 0755 file"
done
file etc/udev/rules.d/70-ga36-uinput.rules | grep -v '^#' | grep 'KERNEL=="uinput"' | grep 'GROUP="input"' |
	grep -q 'MODE="0660"' || bad "uinput not group input 0660"
file usr/local/share/ga36-love/default.gptk > "$t/gptk"
for l in 'back = esc' 'start = enter' 'a = x' 'b = z' 'x = c' 'y = space' 'up = up' 'down = down' 'left = left' 'right = right' \
	'left_analog_up = w' 'left_analog_down = s' 'left_analog_left = a' 'left_analog_right = d' \
	'right_analog_up = mouse_movement_up' 'right_analog_down = mouse_movement_down' \
	'right_analog_left = mouse_movement_left' 'right_analog_right = mouse_movement_right' \
	'l3 = mouse_right' 'r3 = mouse_left' 'l1 = rightshift' 'r1 = leftshift' 'l2 = home' 'r2 = end'; do
	grep -qxF "$l" "$t/gptk" || bad "default.gptk lacks $l"
done
[ "$(file usr/local/share/ga36/gamecontrollerdb.txt)" = "$(file etc/systemd/system/ga36-vcmi.service |
	sed -n 's/^Environment="SDL_GAMECONTROLLERCONFIG=\(.*\)"$/\1/p')" ] || bad "gamecontrollerdb.txt differs from the VCMI mapping"
file usr/local/bin/ga36-love > "$t/ga36-love"
for l in 'XDG_DATA_HOME=/roms/saves' 'SDL_VIDEODRIVER=kmsdrm' 'SDL_GAMECONTROLLERCONFIG_FILE=' 'love /usr/local/share/ga36-love' 'trap'; do
	grep -qF "$l" "$t/ga36-love" || bad "ga36-love lacks $l"
done
sh -n "$t/ga36-love" || bad "ga36-love is not valid sh"
grep -n '\$1' "$t/ga36-love" | grep -v '"\$1"' | grep -qv '"\${1%\.\*}\.gptk"' && bad "ga36-love uses \$1 unquoted"
echo "$es" | grep -A6 '<name>heroes3</name>' | grep -q '<theme>ports</theme>' || bad "heroes3 not on the ports theme"
has usr/local/bin/ga36-retroarch || bad "ga36-retroarch missing"
# Heroes 3 runs as its own unit so ES can be stopped for the memory; ES comes back however VCMI ends.
has usr/local/bin/ga36-vcmi || bad "ga36-vcmi missing"
file usr/local/bin/ga36-vcmi | grep -q 'sudo -n /usr/bin/systemctl start --no-block ga36-vcmi.service' || bad "ga36-vcmi does not start the unit"
u=$(file etc/systemd/system/ga36-vcmi.service)
for l in 'Conflicts=emulationstation.service' 'After=emulationstation.service' 'User=ga36' 'PAMName=login' 'StandardInput=tty' 'TTYPath=/dev/tty1' \
	'ExecStart=/usr/games/vcmiclient' \
	'ExecStartPre=-/bin/sh -c '\''echo performance > /sys/devices/system/cpu/cpufreq/policy0/scaling_governor'\''' \
	'ExecStopPost=-/bin/sh -c '\''echo schedutil > /sys/devices/system/cpu/cpufreq/policy0/scaling_governor'\''' 'ExecStopPost=+/usr/bin/systemctl start --no-block emulationstation.service'; do
	echo "$u" | grep -qxF "$l" || bad "ga36-vcmi.service lacks $l"
done
echo "$u" | grep -q '^Environment="SDL_GAMECONTROLLERCONFIG=19008d50010000000100000000010000,GA36 Gamepad,' || bad "no SDL pad mapping"
has etc/systemd/system/multi-user.target.wants/ga36-vcmi.service && bad "ga36-vcmi.service enabled"
file etc/sudoers.d/ga36 | grep -qxF 'ga36 ALL=(root) NOPASSWD: /usr/bin/systemctl start --no-block ga36-vcmi.service' || bad "sudo rule for ga36-vcmi"
file etc/sudoers.d/ga36 | grep -qxF 'ga36 ALL=(root) NOPASSWD: /usr/local/sbin/ga36-settime' || bad "sudo rule for ga36-settime"
file etc/sudoers.d/ga36 | grep -qxF 'ga36 ALL=(root) NOPASSWD: /usr/local/sbin/ga36-settz' || bad "sudo rule for ga36-settz"
file etc/sudoers.d/ga36 | grep -qxF 'ga36 ALL=(ALL) NOPASSWD: ALL' || bad "no sudo for everything (the terminal's root)"
[ "$(file etc/sudoers.d/ga36 | grep -c NOPASSWD)" = 5 ] || bad "sudoers drop-in must hold exactly the shutdown, ga36-vcmi, ga36-settime, ga36-settz and ALL rules"
file etc/sudoers.d/ga36 > "$t/sudoers"
# cvtsudoers parses like sudo does; visudo would need the container user in its passwd database.
cvtsudoers -f json -o /dev/null "$t/sudoers" || bad "sudoers drop-in does not parse"
for p in usr/local/sbin/ga36-settime usr/local/sbin/ga36-settz usr/local/bin/timezones usr/local/bin/ga36-backup; do
	owner "$p" | grep -q '^-rwxr-xr-x 0/0$' || bad "$p not a root-owned 0755 file"
done
grep -q '^BTN_START+KEY_FN	1	/usr/local/sbin/ga36-quit$' "$t/thd.conf" || bad "thd: FN+Start does not run ga36-quit"
file usr/local/sbin/ga36-quit > "$t/quit"
# The late SIGKILL goes to the pids that got SIGTERM, not to a LÖVE game (or the terminal) started again within 2 s.
grep -q 'pkill -KILL' "$t/quit" && bad "ga36-quit kills every love process 2 s later, a relaunched one too"
for l in 'systemctl kill --kill-whom=main --signal=SIGKILL ga36-vcmi.service' 'pids=$(pgrep -x love)' \
	'kill -TERM $pids' 'sleep 2' 'kill -KILL $pids'; do
	grep -qF "$l" "$t/quit" || bad "ga36-quit lacks $l"
done
file etc/tmpfiles.d/ga36-cpufreq.conf | grep -q '^z .*/scaling_governor 0664 root ga36 ' || bad "governor not writable by ga36"
ra=$(file home/ga36/.config/retroarch/retroarch.cfg 2>/dev/null || true)
for kv in 'video_context_driver = "kms"' 'video_refresh_rate = "60.037600"' 'video_vsync = "true"' \
	'audio_volume = "0.000000"' 'input_joypad_driver = "udev"' 'input_enable_hotkey_btn = "12"' \
	'input_exit_emulator_btn = "9"' 'input_player1_a_btn = "0"' 'input_player1_b_btn = "1"' \
	'input_player1_up_btn = "13"' 'config_save_on_exit = "false"' 'audio_max_timing_skew = "0.050000"' \
	'input_save_state_btn = "5"' 'input_load_state_btn = "4"' 'input_state_slot_decrease_btn = "15"' \
	'input_state_slot_increase_btn = "16"' \
	'libretro_info_path = "/usr/share/libretro/info"'; do
	echo "$ra" | grep -qxF "$kv" || bad "retroarch.cfg lacks $kv"
done
# RetroArch refuses save states for a core outside libretro_directory or whose info file does not say it supports them.
for c in $(echo "$es" | sed -n 's:.*-L \([^ ]*\) .*:\1:p'); do
	n=$(basename "$c" .so)
	has "usr/local/lib/libretro/$n.so" || bad "$n not in libretro_directory"
	file "usr/share/libretro/info/$n.info" 2>/dev/null | grep -qxF 'savestate = "true"' || bad "no save state info for $n"
done
[ "$(owner home/ga36/.config/retroarch/retroarch.cfg | cut -d' ' -f2)" = 1000/1000 ] || bad "retroarch.cfg not owned by ga36"
# Heroes 3: data and saves on ROMS, the settings checked on the PC, zoom on the D-pad.
awk '$6 == "./home/ga36/.local/share/vcmi" && $8 == "/roms/heroes3" {f=1} END {exit !f}' "$t/list" || bad "vcmi data link"
v=home/ga36/.config/vcmi
file $v/settings.json > "$t/vcmi.json" 2>/dev/null || true
python3 -I - "$t/vcmi.json" <<'PY' || bad "vcmi settings.json"
import json, sys
s = json.load(open(sys.argv[1]))
v = s["video"]
assert v["resolution"] == {"width": 640, "height": 480, "scaling": 0}
assert (v["fontsType"], v["fontScalingFactor"], v["fullscreen"], v["driver"], v["showIntro"]) == ("scalable", 1.4, True, "opengles2", False)
assert s["input"]["enableController"] is True
PY
file $v/shortcutsConfig.json > "$t/vcmi-keys.json" 2>/dev/null || true
python3 -I - "$t/vcmi-keys.json" <<'PY' || bad "vcmi shortcutsConfig.json"
import json, sys
b = json.load(open(sys.argv[1]))["joystickButtons"]
assert (b["adventureZoomIn"], b["adventureZoomOut"]) == ("dpright", "dpleft")
assert b["adventureViewScenario"] == [] and b["adventureThievesGuild"] == []
PY
[ "$(owner $v/settings.json | cut -d' ' -f2)" = 1000/1000 ] || bad "vcmi settings not owned by ga36"
# One gamepad for buttons and sticks (GA36 Gamepad driver); the left stick navigates ES; in games no stick-as-D-pad.
grep -q 'deviceName="GA36 Gamepad" deviceGUID="19008d50010000000100000000010000"' "$t/input.cfg" || bad "es_input.cfg not for GA36 Gamepad"
for m in 'leftanalogup".*id="1" value="-1"' 'leftanalogdown".*id="1" value="1"' 'leftanalogleft".*id="0" value="-1"' 'leftanalogright".*id="0" value="1"'; do
	grep -q "name=\"$m" "$t/input.cfg" || bad "es_input.cfg lacks $m"
done
for kv in 'input_player1_l_x_plus_axis = "+0"' 'input_player1_l_x_minus_axis = "-0"' 'input_player1_l_y_plus_axis = "+1"' \
	'input_player1_l_y_minus_axis = "-1"' 'input_player1_r_x_plus_axis = "+2"' 'input_player1_r_x_minus_axis = "-2"' \
	'input_player1_r_y_plus_axis = "+3"' 'input_player1_r_y_minus_axis = "-3"'; do
	echo "$ra" | grep -qxF "$kv" || bad "retroarch.cfg lacks $kv"
done
echo "$ra" | grep -q '^input_player1_analog_dpad_mode = "[^0]' && bad "left stick acts as D-pad"
# 517 is RETRO_DEVICE_PSE_DUALSHOCK. RetroArch takes the pad type from a remap file, not from a core override.
file home/ga36/.config/retroarch/config/remaps/PCSX-ReARMed/PCSX-ReARMed.rmp 2>/dev/null | grep -qxF 'input_libretro_device_p1 = "517"' || bad "PSX pad is not a DualShock"
has usr/bin/evtest || bad "evtest missing"
# Heroes 3: VCMI from trixie contrib, without its Recommends (ffmpeg, innoextract: PC-side tools).
has usr/games/vcmiclient || bad "vcmiclient missing"
for p in usr/bin/ffmpeg usr/bin/innoextract; do has "$p" && bad "$p present"; done
# N64 and PSP: both letter cases of every extension (files copied from Windows are often upper case).
for s in 'n64:.n64 .z64 .v64 .zip' 'psp:.iso .cso .pbp .chd'; do
	n=${s%%:*}
	echo "$es" | grep -A3 "<name>$n</name>" | grep '<extension>' | tr ' <>' '\n\n\n' > "$t/ext"
	for e in ${s#*:}; do
		u=$(echo "$e" | tr a-z A-Z)
		grep -qx -- "$e" "$t/ext" && grep -qx -- "$u" "$t/ext" || bad "$n extension $e/$u missing"
	done
done
# Starting core options: PSP without frame skip; N64 with the dynarec and the light gln64 renderer at 320x240.
o=home/ga36/.config/retroarch/config
file $o/PPSSPP/PPSSPP.opt 2>/dev/null > "$t/psp.opt" || true
file "$o/ParaLLEl N64/ParaLLEl N64.opt" 2>/dev/null > "$t/n64.opt" || true
grep -qxF 'ppsspp_frameskip = "disabled"' "$t/psp.opt" || bad "PSP frame skip not off"
grep -qxF 'ppsspp_auto_frameskip = "disabled"' "$t/psp.opt" || bad "PSP auto frame skip not off"
grep -qxF 'parallel-n64-cpucore = "dynamic_recompiler"' "$t/n64.opt" || bad "N64 not on the dynarec"
grep -qxF 'parallel-n64-gfxplugin = "gln64"' "$t/n64.opt" || bad "N64 not on gln64"
grep -qxF 'parallel-n64-gfxplugin-accuracy = "low"' "$t/n64.opt" || bad "N64 accuracy not low"
grep -qxF 'parallel-n64-screensize = "320x240"' "$t/n64.opt" || bad "N64 not 320x240"
has usr/local/share/ppsspp/assets/ppge_atlas.zim || bad "PPSSPP assets not in the rootfs"
# Every library the cross-built cores need is installed (a cross build can link one the rootfs lacks).
for c in parallel_n64 ppsspp; do
	file usr/local/lib/libretro/${c}_libretro.so > "$t/core" 2>/dev/null || { bad "$c not in the rootfs"; continue; }
	for l in $(readelf -d "$t/core" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'); do
		grep -q "/$l\( -> .*\)\?\$" "$t/list" || bad "$c needs $l, not in the rootfs"
	done
done
[ $fail = 0 ] && echo PASS
exit $fail
