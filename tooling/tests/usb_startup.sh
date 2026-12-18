#!/bin/sh
# Exercise the launcher parsing and scheduling blocks with local data only.
set -eu
root=$1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
CODE=$tmp
f=$root/payload.sh
sed -n '/^NDG_BUILD_DEFAULT=/,/^feat(){/p' "$f" > "$tmp/build"
cat > "$tmp/ndg-build.conf" <<'DATA'
NDG_BUILD=bad;exit
NDG_BUILD=ndg
NDG_BUILD=ignored
NDG_NAME=EV6 Lab-1
NDG_VER=v1.2-a
NDG_BUILT=20261218-1746
NDG_DEBUG=23
NDG_DEBUG=0
NDG_FEATURES=core usb-wifi
NDG_DEBUG_MODULES=ssh
NDG_UNTESTED_MODULES=bad<value
DATA
. "$tmp/build"
[ "$NDG_BUILD/$NDG_DEBUG/$NDG_VER" = ndg/0/v1.2-a ]
[ "$NDG_NAME" = "EV6 Lab-1" ]
[ "$NDG_BUILT" = 20261218-1746 ]
[ "$NDG_DEBUG_MODULES/$NDG_UNTESTED_MODULES" = ssh/ ]
feat usb-wifi
if feat wifi; then exit 1; fi
: > "$tmp/ndg-build.conf"
. "$tmp/build"
[ "$NDG_BUILD/$NDG_DEBUG/$NDG_FEATURES" = "$NDG_BUILD_DEFAULT/1/all" ]
echo "ok build defaults, allowlists and first match"
sed -n '/^SETC=/,/^unset NDG_SETTINGS_PID/p' "$f" | sed 's@/tmp/\.ndg_@$tmp/.ndg_@g' > "$tmp/settings"
HERE=$tmp
stamp(){ echo "$*" > "$tmp/stamp"; }
echo AA_FAST_START=1 > "$tmp/ndg-settings.conf"
echo PROJ_AP_CH=36 > "$tmp/ndg-settings.default.conf"
# The payload itself runs without errexit for optional settings and files.
set +e
NDG_RT=0
. "$tmp/settings"
set -e
grep -q '^AA_FAST_START=1$' "$tmp/.ndg_settings.conf"
grep -q '^PROJ_AP_CH=36$' "$tmp/.ndg_settings.conf"
echo AA_FAST_START=0 > "$tmp/ndg-settings.conf"
NDG_RT=1
NDG_SETTINGS_PID=$$
. "$tmp/settings"
grep -q 'reused settings' "$tmp/stamp"
grep -q '^AA_FAST_START=1$' "$tmp/.ndg_settings.conf"
NDG_SETTINGS_PID=other
set +e
. "$tmp/settings"
set -e
grep -q '^AA_FAST_START=0$' "$tmp/.ndg_settings.conf"
echo "ok RAM handoff and new session settings"
sed -n '/^_ndg_try_bus(){/,/^_ndg_find_bus ||/p' "$root/modules/_common.sh" |
  sed 's@/tmp/session_appmgr@$tmp/session_appmgr@g;s@/proc/@$tmp/proc/@g' > "$tmp/bus"
_sbus_ok(){ echo attempt >> "$tmp/attempts"; [ "$DBUS_SESSION_BUS_ADDRESS" = ready ]; }
pidof(){ touch "$tmp/unnecessary"; return 1; }
DBUS_SESSION_BUS_ADDRESS=ready
. "$tmp/bus"
[ ! -f "$tmp/unnecessary" ]
[ "$(wc -l < "$tmp/attempts")" -eq 1 ]
DBUS_SESSION_BUS_ADDRESS=offline
echo ready > "$tmp/session_appmgr"
. "$tmp/bus"
[ "$DBUS_SESSION_BUS_ADDRESS" = ready ]
[ ! -f "$tmp/unnecessary" ]
[ "$(wc -l < "$tmp/attempts")" -eq 3 ]
echo "ok validated session bus and stale preset fallback"
sed -n '/^  ( dmesg .*awk /,/usb-boot.log/p' "$f" |
  sed 's/^  ( dmesg/cat "$tmp\/kernel"/;s@ > "$OUT/usb-boot.log".*@ > "$tmp/trace"@' > "$tmp/trace.sh"
cat > "$tmp/kernel" <<'DATA'
[  20.013] usb-storage 1-1.3:1.0: USB Mass Storage device detected
[  22.453] sd 2:0:0:0: [sda] Attached SCSI removable disk
[  22.840] FAT-fs (sda1): example
[  23.000] unrelated
[other] Attached SCSI removable disk
DATA
. "$tmp/trace.sh"
[ "$(cat "$tmp/trace")" = "20.013 usb-storage
22.453 removable-disk
22.840 fat-message" ]
echo "ok USB trace includes only timestamp and fixed event types"
sed -n '/^sv(){/,/^done .*settings.conf; }/p' "$root/modules/android-auto/wireless.sh" |
  sed 's@/tmp/\.ndg_@$tmp/.ndg_@g' > "$tmp/sv"
. "$tmp/sv"
[ "$(sv AA_FAST_START)" = 0 ]
[ "$(sv PROJ_AP_CH)" = 36 ]
echo "ok AA numeric setting reads"
sed -n '/^if .*NDG_AA_LIGHT_LOGS/,/^fi$/p' "$root/modules/android-auto/_aa_notice_probe.sh" > "$tmp/probe"
echo 'echo full' >> "$tmp/probe"
for stage in 76-after-native-helper 85-before-ev-inject 85-after-ev-inject; do
  [ "$(STAGE=$stage NDG_AA_LIGHT_LOGS=0 sh "$tmp/probe")" = full ]
  STAGE=$stage NDG_AA_LIGHT_LOGS=1 sh "$tmp/probe" | grep -q 'duplicate diagnostic skipped'
done
for stage in plug 76-phone-connected+20s; do
  [ "$(STAGE=$stage NDG_AA_LIGHT_LOGS=1 sh "$tmp/probe")" = full ]
done
echo "ok fast diagnostic scope"
