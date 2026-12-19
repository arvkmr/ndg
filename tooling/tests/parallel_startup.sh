#!/bin/sh
# Host and BusyBox fixtures. Exercise isolated scheduling and parsing with
# private directories. Do not start the head-unit payload or touch a radio.
set -eu
root=$(cd "$1" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd "$tmp" && pwd -P)
aa=$root/modules/android-auto
src=$root/payload.sh
sed -n '/^RT=\/tmp\/.ndg_rt;/,/^# ====/{ /^# ====/!p; }' "$src" |
  sed 's@/tmp/\.ndg_@$tmp/.ndg_@g' > "$tmp/copy"
grep -Fq 'RT=$tmp/.ndg_rt;' "$tmp/copy"
grep -q '^prepare_runtime()' "$tmp/copy"
SUBRUN=0; NDG_RT=0; NDG_NO_RT=0; NDG_PLUG_SAMPLE=ready
HERE="$tmp/stick"; L="$tmp/session"
mkdir -p "$HERE/modules" "$HERE/bin" "$HERE/homescreen-pages"
echo payload > "$HERE/payload.sh"
echo runner > "$HERE/ndg_runner.sh"
echo config > "$HERE/ndg-build.conf"
stamp(){ echo "$*" >> "$L"; }
killp_needed(){ return 1; }
setv(){ echo "$cp_auto"; }
du(){ echo "1 payload.sh"; }
df(){ echo "tmpfs 1 1 $free 1% /tmp"; }
cp_auto=0; free=9000
# Delay copying until the parent is able to do unrelated work.
cp(){
  if [ ! -e "$tmp/go" ]; then
    touch "$tmp/copy_started"
    i=0
    while [ ! -e "$tmp/go" ] && [ "$i" -lt 5 ]; do sleep 1; i=$((i+1)); done
    [ -e "$tmp/go" ] || return 1
  fi
  /bin/cp "$@" || return 1
  return 0
}
. "$tmp/copy"
[ -n "$RTCP" ]
i=0
while [ ! -e "$tmp/copy_started" ] && [ "$i" -lt 5 ]; do sleep 1; i=$((i+1)); done
[ -e "$tmp/copy_started" ] && [ ! -e "$RT.new/.complete" ] || exit 1
touch "$tmp/go"
wait "$RTCP"
[ -s "$RT.new/.complete" ]
[ "$(cat "$RT.new/ndg-build.conf")" = config ]
mv "$RT.new" "$RT"
. "$tmp/copy"
[ -z "$RTCP" ]
mv "$RT" "$tmp/prev"
cp_auto=1; . "$tmp/copy"; [ -z "$RTCP" ]
cp_auto=0; NDG_PLUG_SAMPLE=; . "$tmp/copy"; [ -z "$RTCP" ]
NDG_PLUG_SAMPLE=ready; NDG_NO_RT=1; . "$tmp/copy"; [ -z "$RTCP" ]
NDG_NO_RT=0; free=1; . "$tmp/copy"
if wait "$RTCP"; then exit 1; fi
[ ! -e "$RT.new/.complete" ]
free=9000; cp(){ return 1; }
. "$tmp/copy"
if wait "$RTCP"; then exit 1; fi
[ ! -e "$RT.new/.complete" ]
echo "ok parallel copy, replug, disabled, low memory and failed copy"
sed 's@/tmp/\.ndg_@$tmp/.ndg_@g' "$aa/projection-config.sh" > "$tmp/config"
USB_ROOT=$HERE
echo 'CARTYPE=CV' > "$tmp/.ndg_car.conf"
printf 'PROJ_AP_CH=36\nPROJ_AP_CH=149\nAA_AP_HIDDEN=1\n' > "$tmp/.ndg_settings.conf"
. "$tmp/config"
[ "$PROJ_SSID/$PROJ_CH/$PROJ_COUNTRY/$PROJ_HIDDEN" = EV6AA/36/PT/1 ]
printf 'CHANNEL=40\nHIDDEN=0\nCOUNTRY=pt\nSSID=demo\nNAME=Example HU\n' > "$HERE/ndg-projection.conf"
. "$tmp/config"
[ "$PROJ_SSID/$PROJ_CH/$PROJ_COUNTRY/$PROJ_HIDDEN/$PROJ_NAME" = "demo/40/PT/0/Example HU" ]
echo "ok EV6 projection defaults and overrides"
AA_SYSUSB=$tmp/usb
mkdir -p "$AA_SYSUSB/1"
. "$aa/_aa_state.sh"
echo 18d1 > "$AA_SYSUSB/1/idVendor"
echo 2d01 > "$AA_SYSUSB/1/idProduct"
aa_aoa_present
echo 1111 > "$AA_SYSUSB/1/idProduct"
if aa_aoa_present; then exit 1; fi
echo "ok wired accessory classification"
sed -n '/^aa_phase(){/,/^}/p' "$aa/wireless.sh" | sed 's@/proc/@$tmp/proc/@g' > "$tmp/phase"
mkdir "$tmp/proc"
echo 'cpu 1 2 3 4 5 6 7 8 9 10' > "$tmp/proc/stat"
echo '20.00 50.00' > "$tmp/proc/uptime"
. "$tmp/phase"
NDG_AA_TRACE=0; aa_phase disabled
NDG_AA_TRACE=1; aa_phase entry
[ "$_entry_row" = 'AA_PHASE 20.00 entry cpu=1,2,3,4,5,6,7,8' ]
aa_phase guards
[ "$(grep -c AA_PHASE "$L")" -eq 1 ]
echo "ok timing and CPU samples"
