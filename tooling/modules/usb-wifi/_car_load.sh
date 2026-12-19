# Source in a subshell. Use the same profile for detection, loading and the status card.
usb_wifi_present() {
    [ "$(uname -r)" = 4.1.27-abl ] && [ "$(uname -m)" = x86_64 ] || return 1
    read -r _id _mod _drv < "$1/etc/usb-wifi" || return 1
    [ "$_id $_mod $_drv" = "2357:012d 88x2bu rtl88x2bu" ] || return 1
    for _dev in /sys/bus/usb/devices/*; do
        [ -r "$_dev/idVendor" ] && [ -r "$_dev/idProduct" ] || continue
        read -r _v < "$_dev/idVendor" && read -r _p < "$_dev/idProduct" || continue
        [ "$_v:$_p" = "$_id" ] && return 0
    done
    return 1
}

usb_wifi_load() {
    usb_wifi_present "$1" || return 1
    . "$1/radio.sh" || return 1
    case "$2" in [A-Z][A-Z]) ;; *) return 1;; esac
    if [ ! -d /sys/class/net/wlan0 ]; then
        grep -q '^cfg80211 ' /proc/modules || modprobe cfg80211 2>/dev/null || :
        if ! grep -q "^$_mod " /proc/modules; then
            _digest=$(sha256sum "$1/drivers/$_mod.ko" | cut -c1-64)
            [ "$_digest" = "659d31b13b6484b4a50255d5eddbffa9f2ecf546abcc35e0550b76e76ffe44cb" ] || {
                echo "usb-wifi: unexpected driver digest"
                return 1
            }
            insmod "$1/drivers/$_mod.ko" "rtw_country_code=$2" || return 1
        fi
        _n=0
        while [ ! -d /sys/class/net/wlan0 ] && [ "$_n" -lt 15 ]; do
            sleep 1
            _n=$((_n + 1))
        done
    fi
    bound_radio /sys "$_id" "$_drv" || { echo "usb-wifi: wlan0 binding failed for $_id"; return 1; }
    echo "usb-wifi: loaded $_mod for $_id ($_drv, country=$2)"
}
