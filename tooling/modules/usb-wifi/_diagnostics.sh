# Sourced once by the RAM runner. Only fixed labels and radio profile data enter
# this journal. Never copy free text from AA (can include credentials or names).
ev6_aa() {
    ev6_kind=unknown ev6_wireless=unknown ev6_step=none
    if read -r ev6_kind _ _ ev6_wireless _ < "$1/.ndg_aa_session"; then
        case "$ev6_kind" in wired|wireless|none) ;; *) ev6_kind=unknown ;; esac
        case "$ev6_wireless" in off|starting|waiting|connected|stopping|failed) ;; *) ev6_wireless=unknown ;; esac
    else ev6_kind=unknown ev6_wireless=unknown
    fi
    if read -r _ ev6_status < "$1/.ndg_aa_status"; then
        case "$ev6_status" in
            'REFUSED: no built-in Wi-Fi'*) ev6_step=blocked_hardware ;;
            'REFUSED: firmware'*) ev6_step=blocked_firmware ;;
            'REFUSED: AppProjection'*) ev6_step=no_receiver ;;
            REFUSED*) ev6_step=refused ;;
            'STOP: shared AP'*) ev6_step=ap_failed ;;
            'STOP: vbtd'*) ev6_step=bluetooth_failed ;;
            STOP:*) ev6_step=stopped ;;
            'S8 ListenSPP failed'*) ev6_step=listen_failed ;;
            'S8 ListenSPP accepted'*) ev6_step=listen_accepted ;;
            'VERDICT: not connected'*) ev6_step=timeout ;;
            S[0-9]' '*) ev6_step=${ev6_status%% *} ;;
            *) ev6_step=other ;;
        esac
    fi
    printf 'aa=%s wireless=%s last_status=%s' "$ev6_kind" "$ev6_wireless" "$ev6_step"
}

# Keep the journal outside both the replaced RAM tree and the late-mounted
# .ndg_nolog tmpfs. Never follow a pre-created directory owned by someone else.
ev6_init() {
    ev6_dir=$1 ev6_out=$2 ev6_last='' ev6_next=0 ev6_count=0
    ev6_ram="$ev6_dir/radio.log"
    if ! mkdir -m 700 "$ev6_dir" 2>/dev/null; then
        if [ -L "$ev6_dir" ] || [ ! -d "$ev6_dir" ] ||
           [ "$(stat -c '%u:%a' "$ev6_dir" 2>/dev/null)" != "$(id -u):700" ]; then
            lg "EV6 journal unavailable: unsafe RAM directory"
            ev6_ram=''
        fi
    fi
    if [ -n "$ev6_ram" ] && [ -s "$ev6_ram" ]; then
        if [ -n "$ev6_out" ] && cp "$ev6_ram" "$ev6_out/ev6-previous.log"; then
            lg "EV6 saved previous RAM journal to ev6-previous.log"
            : > "$ev6_ram"
        else
            lg "EV6 previous journal export failed, retaining in RAM"
            ev6_count=128
        fi
    fi
}

ev6_record() {
    # Monotonic seconds also work during clock sync. A heartbeat distinguishes
    # a stable state from a stalled runner. Bound churn even on a flapping link.
    ev6_now=${1%%.*}
    case "$ev6_now" in ''|*[!0-9]*) ev6_now=0 ;; esac
    if [ "$2" = "$ev6_last" ] && [ "$ev6_now" -lt "$ev6_next" ]; then return 0; fi
    ev6_last=$2 ev6_next=$((ev6_now + 60))
    ev6_line="up=$1 $2"
    if [ -n "$ev6_ram" ]; then
        if [ "$ev6_count" -ge 128 ]; then
            if tail -n 64 "$ev6_ram" > "$ev6_ram.new" && mv -f "$ev6_ram.new" "$ev6_ram"; then
                ev6_count=64
            else
                lg "EV6 RAM rotation failed"
                return 1
            fi
        fi
        if printf '%s\n' "$ev6_line" >> "$ev6_ram"; then
            ev6_count=$((ev6_count + 1))
        else lg "EV6 RAM write failed"
        fi
    fi
    if [ -n "$ev6_out" ]; then
        printf '%s\n' "$ev6_line" >> "$ev6_out/ev6-radio.log" || lg "EV6 stick write failed"
    fi
}

ev6_poll() {
    ev6_stick=present
    if [ -f "$2/.ndg_nousb" ] || [ "$NOUSB" = 1 ]; then
        ev6_stick=removed
        ev6_out=''
    fi
    ev6_rc=0
    if [ -r "$1/observe.sh" ]; then
        ev6_snapshot=$(sh "$1/observe.sh" "$1" 2>/dev/null) || ev6_rc=$?
    else
        ev6_snapshot=error=observer_missing ev6_rc=127
    fi
    read -r ev6_up _ < "$3/uptime" || ev6_up=0
    ev6_record "$ev6_up" "stick=$ev6_stick auto=${EV6_AUTO:-unknown} rc=$ev6_rc ${ev6_snapshot:-error=no_snapshot} $(ev6_aa "$2" 2>/dev/null)"
}
