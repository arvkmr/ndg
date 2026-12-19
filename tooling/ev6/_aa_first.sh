# EV6 cold-start scheduling only. Sourced by the RAM payload.
# The config is data. Never source the stick's config as shell code.
ev6_requested(){
  [ "${NDG_EV6_FRESH:-}" = "$$" ] && [ "${NDG_RT:-0}" = 1 ] &&
    [ "$SUBRUN:$AAEARLY:$_AA_LIGHT:$CP_EARLY" = 0:1:1:0 ] &&
    [ "${_pcb0:-}:${_vbtd0:-}:${_uw_early:-}" = 12:vbtd-63:1 ] &&
    [ -r "$CODE/modules/android-auto/_aa_state.sh" ] &&
    [ -f "$HERE/ev6-startup.conf" ] &&
    [ "$(cat "$HERE/ev6-startup.conf" 2>/dev/null)" = AA_FIRST=1 ]
}

ev6_car(){
  case "$1:$2" in CV:0x1d|CV1:0x1d|CV:|CV1:) return 0;; *) return 1;; esac
}

ev6_attached(){
  [ ! -e /tmp/.ndg_nousb ] && is_mnt "$STICK_MNT" &&
    read -r _ev6_session 2>/dev/null < /tmp/.ndg_session_dir &&
    [ "$_ev6_session" = "$OUT" ]
}

ev6_clock(){
  read -r _ev6_now _idle 2>/dev/null < /proc/uptime || return 1
  _ev6_now=${_ev6_now%%.*}
  case "$_ev6_now" in ''|*[!0-9]*) return 1;; esac
}

# Poll only the live transport, never an old log or a cached device type.
# The deadline includes all work since dispatch, including service setup.
ev6_wait(){
  EV6_RELEASE=clock_unavailable
  case "$1" in ''|*[!0-9]*) return 0;; esac
  _ev6_until=$(($1 + 45))
  while :; do
    ev6_attached || { EV6_RELEASE=detached; return 1; }
    if aa_sock_up && aa_owner_pid >/dev/null; then EV6_RELEASE=connected; return 0; fi
    if [ -e "$AA_STOPF" ]; then EV6_RELEASE=stopped; return 0; fi
    if ! kill -0 "$2" 2>/dev/null; then EV6_RELEASE=receiver_exit; return 0; fi
    ev6_clock || return 0
    [ "$_ev6_now" -lt "$_ev6_until" ] || { EV6_RELEASE=timeout; return 0; }
    sleep 1 || return 0
  done
}
