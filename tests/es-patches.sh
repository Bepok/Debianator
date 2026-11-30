#!/bin/sh
# The ES tree carries the GA36 patches: no libgo2, the AXP battery, the Headphone mixer, a backlight floor, no ArkOS
# shell calls in the main menu, no crash on an empty time zone or scraper list, and the image version in the
# menu.
# Run: ./build.sh run tests/es-patches.sh
set -eu
s=out/src/emulationstation
[ -d "$s" ] || { echo "FAIL: $s missing (./build.sh run scripts/fetch-apps.sh)"; exit 1; }
fail=0
bad() { echo "FAIL: $*"; fail=1; }
grep -rqs '^#include <go2/' "$s/es-core/src" "$s/es-app/src" && bad "go2 include left"
grep -q 'find("battery")' "$s/es-core/src/platform.cpp" || bad "battery lookup does not match axp20x-battery"
grep -q 'mStringMap\["AudioDevice"\] = "Headphone";' "$s/es-core/src/Settings.cpp" || bad "AudioDevice default not Headphone"
grep -q 'current_volume\|/sys/class/power_supply/battery/capacity' "$s/es-app/src/guis/GuiMenu.cpp" && bad "menu status line shells out"
grep -q 'if (value < 20)' "$s/es-app/src/ApiSystem.cpp" || bad "no backlight floor"
m=$s/es-app/src/guis/GuiMenu.cpp
grep -q 'es_timezones->hasSelection()' "$m" || bad "time zone save not guarded against an empty list"
grep -q 'sudo -n /usr/local/sbin/ga36-settz' "$m" || bad "time zone not set through ga36-settz"
grep -q 'openScraperSettings(); }, "iconScraper"' "$m" && bad "SCRAPER still in the main menu"
grep -q 'text.plymouth' "$m" && bad "version line reads the Plymouth theme"
grep -q '/etc/debianator-version' "$m" || bad "version line does not read /etc/debianator-version"
[ $fail = 0 ] && echo PASS
exit $fail
