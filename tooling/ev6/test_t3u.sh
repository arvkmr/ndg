#!/bin/sh
# Exercise the assembled driver and loader. Never touch the host's radio.
set -eu
root=$(cd "$1" && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tmp=$(cd "$tmp" && pwd -P)
radio="$tmp/usb-wifi"
cp -R "$root/modules/usb-wifi" "$radio"
grep -q '^NDG_FEATURES=.* usb-wifi' "$root/ndg-build.conf"
grep -q '^PROJ_AP_CH=36 ' "$root/ndg-settings.default.conf"
grep -q 'NdgUsbWifi.qml' "$root/homescreen-pages/ndg_nav.json"
grep -q 'usb_wifi_load' "$root/modules/android-auto/projection-ap.sh"
grep -q 'usb_wifi_present' "$root/payload.sh"
grep -q 'ev6_poll' "$root/ndg_runner.sh"
[ "$(cat "$radio/etc/usb-wifi")" = '2357:012d 88x2bu rtl88x2bu' ]
ko=$radio/drivers/88x2bu.ko
LC_ALL=C grep -aqF 'alias=usb:v2357p012D' "$ko"
LC_ALL=C grep -aqF 'vermagic=4.1.27-abl SMP mod_unload' "$ko"
sed 's@/sys@$tmp/sys@g;s@/proc/modules@$tmp/modules@g' "$radio/_car_load.sh" > "$tmp/loader"
. "$tmp/loader"
kernel=4.1.27-abl
arch=x86_64
uname(){ case "$1" in -r) echo "$kernel";; -m) echo "$arch";; *) return 1;; esac; }
modprobe(){ echo "$*" >> "$tmp/modprobe"; }
insmod(){
    echo "$*" >> "$tmp/insmod"
    mkdir -p "$net/phy80211"
    ln -s "$usb/iface" "$net/device"
}
sleep(){ :; }
reject(){ if usb_wifi_load "$radio" PT; then echo "unexpected load"; exit 1; fi; }
usb=$tmp/sys/bus/usb/devices/1-1
net=$tmp/sys/class/net/wlan0
driver=$tmp/sys/bus/usb/drivers/rtl88x2bu
mkdir -p "$usb/iface" "$driver"
ln -s "$driver" "$usb/iface/driver"
for key in Class SubClass Protocol; do echo ff > "$usb/iface/bInterface$key"; done
: > "$tmp/modules"
reject
echo 2357 > "$usb/idVendor"
echo 012e > "$usb/idProduct"
reject
echo 012d > "$usb/idProduct"
( kernel=4.1.28-abl; reject )
( arch=aarch64; reject )
[ ! -e "$tmp/modprobe" ] && [ ! -e "$tmp/insmod" ] || exit 1
usb_wifi_load "$radio" PT
[ "$(cat "$tmp/modprobe")" = cfg80211 ]
[ "$(cat "$tmp/insmod")" = "$ko rtw_country_code=PT" ]
usb_wifi_load "$radio" PT
[ "$(wc -l < "$tmp/insmod")" -eq 1 ]
echo 00 > "$usb/iface/bInterfaceProtocol"
reject
mv "$net" "$tmp/old_net"
printf 'corrupt' >> "$ko"
reject
[ "$(wc -l < "$tmp/insmod")" -eq 1 ]
echo "PASS packaged T3U, kernel and USB guards, binding, repeat load and digest rejection"
