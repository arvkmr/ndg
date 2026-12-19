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
[ -s "$root/LICENSES/LICENCE.ralink-firmware.txt" ]
[ "$(wc -l < "$radio/etc/usb-wifi")" -eq 11 ]
(cd "$radio" && sha256sum -c etc/SHA256SUMS)
sed 's@/sys@$tmp/sys@g;s@/proc/modules@$tmp/modules@g' "$radio/_car_load.sh" > "$tmp/loader"
mv "$tmp/loader" "$radio/_car_load.sh"
sed 's@/tmp/\.ndg_@$tmp/.ndg_@g' "$radio/radio.sh" > "$tmp/radio"
mv "$tmp/radio" "$radio/radio.sh"
sed 's@usb_snapshot /sys@usb_snapshot "$tmp/sys"@' "$radio/observe.sh" > "$tmp/observe"
export tmp
. "$radio/_car_load.sh"
kernel=4.1.27-abl
arch=x86_64
uname(){ case "$1" in -r) echo "$kernel";; -m) echo "$arch";; *) return 1;; esac; }
modprobe(){ echo "$*" >> "$tmp/modprobe"; }
insmod(){
    echo "$*" >> "$tmp/insmod"
    [ "$1" = "$radio/drivers/$module.ko" ] || return 0
    mkdir -p "$net/phy80211"
    ln -s "$usb/iface" "$net/device"
}
sleep(){ :; }
reject(){ if usb_wifi_load "$radio" PT; then echo "unexpected load"; exit 1; fi; }
usb=$tmp/sys/bus/usb/devices/1-1
net=$tmp/sys/class/net/wlan0
drivers=$tmp/sys/bus/usb/drivers
fw=$tmp/sys/module/firmware_class/parameters/path
mkdir -p "$usb/iface" "$drivers" "${fw%/*}"
: > "$tmp/modules"
reject
echo 2357 > "$usb/idVendor"
echo ffff > "$usb/idProduct"
reject
echo 011f > "$usb/idProduct"
( kernel=4.1.28-abl; reject )
( arch=aarch64; reject )
second=$tmp/sys/bus/usb/devices/1-2
mkdir "$second"
echo 2357 > "$second/idVendor"
echo 012d > "$second/idProduct"
reject
if sh "$tmp/observe" "$radio" > "$tmp/status"; then exit 1; fi
grep -q 'reason=multiple' "$tmp/status"
echo 0000 > "$second/idProduct"
[ ! -e "$tmp/modprobe" ] && [ ! -e "$tmp/insmod" ] || exit 1

while read -r id module driver; do
    echo "${id%:*}" > "$usb/idVendor"
    echo "${id#*:}" > "$usb/idProduct"
    mkdir -p "$drivers/$driver"
    ln -s "$drivers/$driver" "$usb/iface/driver"
    case "$module" in
        *bu) cls=ff; suffix='FFiscFFipFF' ;;
        *) cls=00; suffix='*isc*ip*' ;;
    esac
    for key in Class SubClass Protocol; do echo "$cls" > "$usb/iface/bInterface$key"; done
    ko="$radio/drivers/$module.ko"
    vidpid=$(printf '%s' "$id" | tr 'a-f' 'A-F' | tr ':' p)
    LC_ALL=C grep -aqF "alias=usb:v${vidpid}d*dc*dsc*dp*ic${suffix}in*" "$ko"
    LC_ALL=C grep -aqF 'vermagic=4.1.27-abl SMP mod_unload' "$ko"
    : > "$tmp/insmod"
    sh "$tmp/observe" "$radio" | grep -q "usb=$id module=$module "
    usb_wifi_load "$radio" PT
    sh "$tmp/observe" "$radio" | grep -q "reason=bound id=$id driver=$driver"
    if [ "$module" = rt2800usb ]; then
        for dep in crc-ccitt mac80211 rt2x00lib rt2x00usb rt2800lib rt2800usb; do
            echo "$radio/drivers/$dep.ko"
        done > "$tmp/expected"
        echo '/original' > "$fw"
        ip(){ [ "$*" = "link set wlan0 up" ] && [ "$(cat "$fw")" = "$radio/firmware" ] && [ "$ip_ok" = 1 ]; }
        ip_ok=1
        usb_wifi_ralink_up "$radio"
        [ "$(cat "$fw")" = /original ]
        ip_ok=0
        if usb_wifi_ralink_up "$radio"; then exit 1; fi
        [ "$(cat "$fw")" = /original ]
    else
        echo "$ko rtw_country_code=PT" > "$tmp/expected"
    fi
    usb_wifi_load "$radio" PT
    cmp "$tmp/expected" "$tmp/insmod"
    if [ "$cls" = ff ]; then echo 00 > "$usb/iface/bInterfaceProtocol"; reject; fi
    rm "$usb/iface/driver"
    mv "$net" "$tmp/net-$id"
done < "$radio/etc/usb-wifi"

# Refuse a damaged dependency before inserting any part of the stack.
: > "$tmp/insmod"
printf 'corrupt' >> "$radio/drivers/rt2800lib.ko"
echo 148f > "$usb/idVendor"
echo 5572 > "$usb/idProduct"
reject
echo 2357 > "$usb/idVendor"
echo 011f > "$usb/idProduct"
cp "$radio/drivers/8821au.ko" "$tmp/clean.ko"
printf 'corrupt' >> "$radio/drivers/8821au.ko"
reject
[ ! -s "$tmp/insmod" ]
mv "$tmp/clean.ko" "$radio/drivers/8821au.ko"

# Late arrival must use the normal AA launcher once, respecting off and Stop.
mkdir "$tmp/android-auto"
printf 'aa_owner_pid(){ return 1; }\naa_aoa_present(){ return 1; }\n' > "$tmp/android-auto/_aa_state.sh"
echo 'echo "$AA_IF_RUNNING" >> "$tmp/starts"' > "$tmp/android-auto/wireless-start.sh"
. "$radio/_diagnostics.sh"
EV6_AUTO=blocked_hardware
late(){
    ev6_snapshot='usb=none module=none'; ev6_hotplug "$radio" "$tmp"
    ev6_snapshot='usb=2357:011f module=8821au'; ev6_hotplug "$radio" "$tmp"
    ev6_hotplug "$radio" "$tmp"
    wait
}
echo AA_WIRELESS_AUTO=0 > "$tmp/.ndg_settings.conf"
late
echo AA_WIRELESS_AUTO=1 > "$tmp/.ndg_settings.conf"
touch "$tmp/.ndg_aa_stop"
late
[ ! -e "$tmp/starts" ]
rm "$tmp/.ndg_aa_stop"
late
[ "$(cat "$tmp/starts")" = keep ]
echo "PASS all 11 USB IDs, dependency order, firmware path, binding, hotplug and digest rejection"
