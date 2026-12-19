# Sourced by the EV6 USB Wi-Fi module under NDG's RAM tree.
# Both state arguments are internal literals. Never use strings from USB descriptors.
publish() {
    printf '{"phase":"%s","detail":"%s"}\n' "$1" "$2" >/tmp/.ndg_usb_wifi.new &&
        mv /tmp/.ndg_usb_wifi.new /tmp/.ndg_usb_wifi.json || fail state
    echo "NDG RADIO $1"
}

# Require the actual wlan0 USB interface and its parent. A loaded module alone
# says nothing about which radio, if any, is behind wlan0.
bound_radio() {
    dev=$(readlink -f "$1/class/net/wlan0/device") || return 1
    test -d "$1/class/net/wlan0/phy80211" || return 1
    test "$(cat "$dev/../idVendor"):$(cat "$dev/../idProduct")" = "$2" || return 1
    test "$(readlink -f "$dev/driver")" = "$1/bus/usb/drivers/$3" || return 1
    case "$3" in
        rtl*bu) test "$(cat "$dev/bInterfaceClass")/$(cat "$dev/bInterfaceSubClass")/$(cat "$dev/bInterfaceProtocol")" = ff/ff/ff || return 1 ;;
    esac
}

# Read-only path for NDG's regular status loop. No probing or driver loading.
# Empty output means an unrecognised, incompletely bound or removed adapter.
identify_radio() {
    test -d "$1/class/net/wlan0/device" || return 1
    # The observer polls every second. Resolve the parent once per tick,
    # then perform the complete binding check only on matching profiles.
    _parent=$(readlink -f "$1/class/net/wlan0/device") || return 1
    read -r _vid < "$_parent/../idVendor" || return 1
    read -r _pid_usb < "$_parent/../idProduct" || return 1
    while read -r usb_id module driver; do
        [ "$usb_id" = "$_vid:$_pid_usb" ] || continue
        if bound_radio "$1" "$usb_id" "$driver"; then
            printf '%s %s\n' "$usb_id" "$driver"
            return 0
        fi
    done < "$2"
    return 1
}

# Return exactly one known radio. Never use a USB name, serial, or descriptor
# as a filename, module parameter, or status string.
select_radio() {
    _uw_id=none _uw_module= _uw_driver=
    [ -s "$2" ] || return 1
    for _dev in "$1"/bus/usb/devices/*; do
        [ -r "$_dev/idVendor" ] && [ -r "$_dev/idProduct" ] || continue
        read -r _v < "$_dev/idVendor" && read -r _p < "$_dev/idProduct" || continue
        while read -r _id _module _driver; do
            [ "$_id" = "$_v:$_p" ] || continue
            case "$_module:$_driver" in
                8821au:rtl8821au|88x2bu:rtl88x2bu|8851bu:rtl8851bu|rt2800usb:rt2800usb) ;;
                *) return 1 ;;
            esac
            if [ "$_uw_id" != none ]; then
                _uw_id=multiple _uw_module= _uw_driver=
                return 2
            fi
            _uw_id=$_id _uw_module=$_module _uw_driver=$_driver
            break
        done < "$2"
    done
    [ "$_uw_id" != none ]
}
