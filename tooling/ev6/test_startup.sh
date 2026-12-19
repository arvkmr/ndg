#!/bin/sh
set -eu
mods=$1
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
aa=$mods/android-auto
for f in "$mods/../payload.sh" "$mods/_common.sh" "$aa"/_aa_pid.sh "$aa/wireless.sh" "$aa/projection-ap.sh" "$aa/bridge-ensure.sh" "$mods/usb-wifi/_car_load.sh"; do sh -n "$f"; done
# Extract only the shell scheduling portions, never run a real vehicle operation.
sed -n '/^_candidates=/,/^for _cand in /{ /^for _cand in /!p; }' "$aa/bridge-ensure.sh" > "$tmp/order"
aa_pid_of(){ case " $alive " in *" $1 "*) return 0;; *) return 1;; esac; }
for alive in "vbtd-63" "vbtd-51" "vbtd-51 vbtd-63" ""; do
  . "$tmp/order"
  if [ "$alive" = vbtd-63 ]; then [ "$_candidates" = "vbtd-63 vbtd-51" ]; else [ "$_candidates" = "vbtd-51 vbtd-63" ]; fi
done
echo "ok Bluetooth variant selection and fallback"
sed -n '/^sec(){/,/sync 2>.*; }/p' "$mods/_common.sh" > "$tmp/sec"
. "$tmp/sec"
sync(){ echo sync >> "$tmp/flush"; }
ts(){ echo now; }
L=$tmp/log
sec manual
NDG_SECTION_SYNC_PID=$$
sec auto
NDG_SECTION_SYNC_PID=88888888
sec stopped
[ "$(wc -l < "$tmp/flush")" -eq 2 ]
echo "ok periodic and fallback flush"
sed -n '/^fifo_put(){/,/^# fast mode: lines/p' "$aa/wireless.sh" | sed "s@/tmp/\.ndg_aa_fput@$tmp/testflag@g" > "$tmp/fifo"
. "$tmp/fifo"
mkfifo "$tmp/in"
cat "$tmp/in" >"$tmp/read" & reader=$!
fifo_put "$tmp/in" probe
wait "$reader"
[ "$(cat "$tmp/read")" = probe ]
if fifo_put "$tmp/in" absent; then exit 1; fi
wait "$_fq" 2>/dev/null || :
echo "ok FIFO reader present and missing"
sed -n '/^live_owners(){/,/^}/p' "$aa/projection-ap.sh" | sed 's@/proc/@$tmp/proc/@g' > "$tmp/owners"
mkdir -p "$tmp/proc/$$"
. "$tmp/owners"
ROOT=$tmp/ap
mkdir -p "$ROOT/owners"
echo "$$" > "$ROOT/owners/aa"
echo 88888888 > "$ROOT/owners/carplay"
[ "$(live_owners)" = "$ROOT/owners/aa" ]
[ ! -f "$ROOT/owners/carplay" ]
echo "ok AP active and stale owners"
sed -n '/^    lock$/,/^    echo .*opid.*owners/p' "$aa/projection-ap.sh" | sed 's@/sys/class/net/@$tmp/dev/@g' > "$tmp/acquire"
lock(){ :; }
ap_up(){ return 1; }
ap_same(){ return 1; }
ap_down(){ touch "$tmp/down"; }
start_ap(){ touch "$tmp/started"; }
owner=aa; opid=$$; ssid=test; ch=36; psk=fixture; bb=none; hidden=0; WLAN=wlan0
if ( . "$tmp/acquire" ); then exit 1; fi
[ ! -e "$tmp/down" ] && [ ! -e "$tmp/started" ] || exit 1
ROOT=$tmp/new
. "$tmp/acquire"
[ ! -e "$tmp/down" ] && [ -f "$tmp/started" ] || exit 1
ROOT=$tmp/other
mkdir -p "$tmp/dev/wlan0"
. "$tmp/acquire"
[ -f "$tmp/down" ]
echo "ok AP fresh setup, existing client and conflicting owners"
. "$mods/usb-wifi/radio.sh"
sys=$tmp/sys
dev=$sys/usb/port/iface
mkdir -p "$dev" "$sys/class/net/wlan0/phy80211" "$sys/bus/usb/drivers/rtl88x2bu"
ln -s "$dev" "$sys/class/net/wlan0/device"
ln -s "$sys/bus/usb/drivers/rtl88x2bu" "$dev/driver"
for key in Class SubClass Protocol; do echo ff > "$dev/bInterface$key"; done
echo 2357 > "$dev/../idVendor"
echo 012d > "$dev/../idProduct"
bound_radio "$sys" 2357:012d rtl88x2bu
if bound_radio "$sys" 2357:012e rtl88x2bu; then exit 1; fi
if bound_radio "$sys" 2357:012d rtl8851bu; then exit 1; fi
echo "ok USB radio identity"
printf '0000:0000 other unused\n2357:012d 88x2bu rtl88x2bu\n' > "$tmp/profiles"
[ "$(identify_radio "$sys" "$tmp/profiles")" = "2357:012d rtl88x2bu" ]
echo 00 > "$dev/bInterfaceProtocol"
if identify_radio "$sys" "$tmp/profiles"; then exit 1; fi
echo "ok radio observer rejects incorrect interface"
