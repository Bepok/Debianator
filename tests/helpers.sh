#!/bin/sh
# The date, time zone and backup helpers that ES calls: argument checks, the output ES reads, and the backup copy.
# date -s, hwclock and ln are stubbed through PATH; the stubs log their calls, so every case asserts whether the
# helper reached them. Run: ./build.sh run tests/helpers.sh
set -eu
o=rootfs/overlay/usr/local
settime=$o/sbin/ga36-settime settz=$o/sbin/ga36-settz tz=$o/bin/timezones backup=$o/bin/ga36-backup
for f in "$settime" "$settz" "$tz" "$backup"; do [ -x "$f" ] || { echo "FAIL: $f missing or not executable"; exit 1; }; done
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }

mkdir "$t/bin"
real_date=$(command -v date)
cat > "$t/bin/date" <<EOF
#!/bin/sh
case " \$* " in *" -s "*) echo "date \$*" >> "$t/log"; exit 0 ;; esac
exec $real_date "\$@"
EOF
printf '#!/bin/sh\necho "hwclock $*" >> "%s/log"\n' "$t" > "$t/bin/hwclock"
printf '#!/bin/sh\necho "ln $*" >> "%s/log"\n' "$t" > "$t/bin/ln"
chmod +x "$t/bin/"*
stubbed() { : > "$t/log"; PATH="$t/bin:$PATH" "$@" > "$t/out" 2>&1; }
logged() { grep -q "$1" "$t/log"; }

# Rejected arguments exit 2 before touching the clock or /etc/localtime.
for a in '' '2026-13-40 25:61' '2026-11-30 10:00 x' '2026-02-30 10:00' '2034-01-01 00:00' '26-11-30 10:00'; do
	rc=0; stubbed "$settime" "$a" || rc=$?
	[ $rc = 2 ] || bad "ga36-settime '$a' exit $rc, want 2"
	[ -s "$t/log" ] && bad "ga36-settime '$a' reached: $(cat "$t/log")"
done
rc=0; stubbed "$settime" || rc=$?; [ $rc = 2 ] || bad "ga36-settime without argument exit $rc, want 2"
for a in '../../etc/shadow' '/etc/shadow' 'Nowhere/City' 'localtime' 'leapseconds' '' 'Europe/Warsaw x'; do
	rc=0; stubbed "$settz" "$a" || rc=$?
	[ $rc = 2 ] || bad "ga36-settz '$a' exit $rc, want 2"
	[ -s "$t/log" ] && bad "ga36-settz '$a' reached: $(cat "$t/log")"
done

# Accepted arguments reach the stubs.
stubbed "$settime" '2026-11-30 10:00' || bad "ga36-settime '2026-11-30 10:00' failed: $(cat "$t/out")"
logged '^date .*-s' || bad "ga36-settime did not set the clock"
logged '^hwclock .*-w' || bad "ga36-settime did not write the RTC"
stubbed "$settz" Europe/Warsaw || bad "ga36-settz Europe/Warsaw failed: $(cat "$t/out")"
logged '^ln -sf /usr/share/zoneinfo/Europe/Warsaw /etc/localtime$' || bad "ga36-settz did not link /etc/localtime"

# getShOutput drops the last byte of every 255-byte chunk: one zone per line, each ending in a comma.
"$tz" available > "$t/zones"
[ "$(wc -l < "$t/zones")" -gt 300 ] || bad "timezones available lists $(wc -l < "$t/zones") zones"
grep -qv ',$' "$t/zones" && bad "a timezones line does not end in a comma"
awk 'length > 254 {f=1} END {exit !f}' "$t/zones" && bad "a timezones line is 255 bytes or longer"
grep -qx 'Europe/Warsaw,' "$t/zones" || bad "Europe/Warsaw not listed"
grep -qx 'localtime,\|leapseconds,' "$t/zones" && bad "a non-zone is listed"
c=$("$tz" current)
[ "$("$tz" current | wc -l)" = 1 ] || bad "timezones current is not one line"
grep -qxF "$c," "$t/zones" || bad "timezones current '$c' is not in the list"
[ -z "$("$tz" setrepo)" ] || bad "timezones setrepo printed something"

# Backup: a new folder per run, one output line, the sources that exist.
r=$t/roms
mkdir -p "$r/saves/Gambatte"
echo save > "$r/saves/Gambatte/a.srm"
out=$("$backup" "$r") || bad "ga36-backup failed: $out"
[ "$(printf '%s\n' "$out" | wc -l)" = 1 ] || bad "ga36-backup printed more than one line"
[ -f "$out/saves/Gambatte/a.srm" ] || bad "backup has no saves/Gambatte/a.srm in '$out'"
case $out in "$r"/backups/*) ;; *) bad "backup folder '$out' not under backups" ;; esac
mkdir -p "$r/heroes3/Saves"
echo game > "$r/heroes3/Saves/h.vsgm1"
out2=$("$backup" "$r") || bad "second ga36-backup failed: $out2"
[ "$out2" != "$out" ] || bad "two backups share the folder $out"
[ -f "$out2/heroes3/Saves/h.vsgm1" ] || bad "backup has no heroes3/Saves"
[ "$(ls "$r/backups" | wc -l)" = 2 ] || bad "want 2 backup folders, have $(ls "$r/backups")"
rm -rf "$r/saves" "$r/heroes3"
rc=0; out=$("$backup" "$r") || rc=$?
[ $rc = 1 ] || bad "ga36-backup without saves exit $rc, want 1"
[ "$(printf '%s\n' "$out" | wc -l)" = 1 ] && [ -n "$out" ] || bad "ga36-backup without saves must print one line"

[ $fail = 0 ] && echo PASS
exit $fail
