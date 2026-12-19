#!/bin/sh
# Passive snapshot. The runner records stdout on change.
RADIO=${1:?missing module directory}
[ -r "$RADIO/radio.sh" ] || { echo "error=radio_helper_missing"; exit 1; }
. "$RADIO/radio.sh" || exit 1
fail() { echo "error=publish_failed"; exit 1; }

# Distinguish enumeration from driver registration and the actual wlan0 binding.
# Only report known IDs. Ignore hubs, unrelated USB devices, names and serials.
usb_snapshot() {
    profiles=$2
    select_radio "$1" "$profiles" || :
    registered=no
    if [ -n "$_uw_driver" ] && [ -d "$1/bus/usb/drivers/$_uw_driver" ]; then registered=yes; fi
    net="$1/class/net/wlan0"
    link=missing
    if [ -d "$net" ]; then
        read -r link < "$net/operstate" || link=unknown
        case "$link" in up|down|dormant|lowerlayerdown|testing|notpresent) ;; *) link=unknown ;; esac
    fi
    printf 'usb=%s module=%s registered=%s wlan0=%s ' "$_uw_id" "${_uw_module:-none}" "$registered" "$link"

    if [ ! -s "$profiles" ]; then
        printf 'reason=profiles_missing '
        publish failed "USB Wi-Fi profile table missing."
        return 1
    fi
    if [ "$_uw_id" = multiple ]; then
        printf 'reason=multiple '
        publish failed "Connect only one supported USB Wi-Fi adapter."
        return 1
    fi
    if identity=$(identify_radio "$1" "$profiles"); then
        printf 'reason=bound id=%s driver=%s ' "${identity% *}" "${identity#* }"
        publish bound "wlan0 uses $identity."
        return
    fi
    if [ ! -d "$net" ]; then reason=no_wlan0
    elif [ ! -d "$net/device" ]; then reason=no_device
    elif [ ! -d "$net/phy80211" ]; then reason=no_phy
    elif [ ! -d "$net/device/driver" ]; then reason=no_driver
    else
        dev=$(readlink -f "$net/device")
        reason=unsupported_parent
        if [ -n "$dev" ] && read -r vendor < "$dev/../idVendor" && read -r product < "$dev/../idProduct"; then
            while read -r id _ drv; do
                [ "$vendor:$product" = "$id" ] || continue
                reason=driver_mismatch
                [ "$(readlink -f "$dev/driver")" = "$1/bus/usb/drivers/$drv" ] && reason=interface_mismatch
                break
            done < "$profiles"
        fi
    fi
    printf 'reason=%s ' "$reason"
    if [ "$_uw_id" != none ]; then
        publish detected "$_uw_id uses $_uw_module. Waiting for wlan0."
    else
        publish absent "No supported USB driver binding on wlan0."
    fi
}
usb_snapshot /sys "$RADIO/etc/usb-wifi" 2>/dev/null
