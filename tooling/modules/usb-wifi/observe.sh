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
    usb=none
    registered=no
    [ -d "$1/bus/usb/drivers/rtl88x2bu" ] && registered=yes
    [ -d "$1/bus/usb/devices" ] || usb=unavailable
    for device in "$1"/bus/usb/devices/*; do
        [ -r "$device/idVendor" ] && [ -r "$device/idProduct" ] || continue
        read -r vendor < "$device/idVendor" && read -r product < "$device/idProduct" || continue
        case "$vendor:$product" in
            2357:012d) usb=2357:012d; break ;;
            2357:*|0bda:*|3625:*|148f:*) usb=other_candidate ;;
        esac
    done
    net="$1/class/net/wlan0"
    link=missing
    if [ -d "$net" ]; then
        read -r link < "$net/operstate" || link=unknown
        case "$link" in up|down|dormant|lowerlayerdown|testing|notpresent) ;; *) link=unknown ;; esac
    fi
    printf 'usb=%s rtl88x2bu_registered=%s wlan0=%s ' "$usb" "$registered" "$link"

    if [ ! -s "$profiles" ]; then
        printf 'reason=profiles_missing '
        publish failed "USB Wi-Fi profile table missing."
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
    publish absent "No supported USB driver binding on wlan0."
}
usb_snapshot /sys "$RADIO/etc/usb-wifi" 2>/dev/null
