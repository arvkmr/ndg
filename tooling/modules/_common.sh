# NDG module common header — each module script (modules/<module>/<action>.sh) does:  . "$(dirname "$0")/../_common.sh"
# Provides: $OUT (per-run output dir on the USB), $L (log), sec/run/T helpers, session bus.
# All modules are READ-ONLY unless their name says otherwise. Results land in logs/ on the stick.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
set +e
NDG_DIR="${NDG_DIR:-$(cd "$(dirname "$0")" && pwd)}"      # this module's folder (modules/<module>/)
NDG_MODS="$(cd "$NDG_DIR/.." && pwd)"                    # modules/ : another module's script = "$NDG_MODS/<module>/<action>.sh"
NDG_CODE="$(cd "$NDG_MODS/.." && pwd)" # where scripts + binaries run from (RAM copy /tmp/.ndg_rt since)
# this build's folder ON THE STICK (settings, private config, results): payload.sh records it; else the code root (older layout)
if [ -z "${USB_ROOT:-}" ]; then IFS= read -r USB_ROOT 2>/dev/null < /tmp/.ndg_stick_dir || :; fi
[ -n "${USB_ROOT:-}" ] || USB_ROOT="$NDG_CODE"
USB_MNT=""
IFS= read -r USB_MNT 2>/dev/null < /tmp/.ndg_stick_mnt || :
[ -n "$USB_MNT" ] || USB_MNT=$(df -P "$USB_ROOT" 2>/dev/null | tail -n 1 | sed 's/.* //'); [ -n "$USB_MNT" ] || USB_MNT="$USB_ROOT"
# the stick pulled (no longer a kill switch): logs go to a 4 MB RAM folder instead; nothing else changes
ndg_stick_in(){ [ ! -f /tmp/.ndg_nousb ] && grep -q " $USB_MNT " /proc/mounts 2>/dev/null; }
LOGROOT="$USB_ROOT"
if ! ndg_stick_in; then mkdir -p /tmp/.ndg_nolog; grep -q " /tmp/.ndg_nolog " /proc/mounts 2>/dev/null || mount -t tmpfs -o size=4m,mode=0755 ndgnolog /tmp/.ndg_nolog 2>/dev/null
  LOGROOT=/tmp/.ndg_nolog; fi
TS=$(date +%Y%m%d-%H%M%S 2>/dev/null); case "$TS" in 19700101*|"") TS="up$(cut -d. -f1 /proc/uptime 2>/dev/null)s";; esac
_ndg_action=${0##*/}; _ndg_dir=${NDG_DIR%/}
MOD="${_ndg_dir##*/}.${_ndg_action%.sh}"   # e.g. precond.start (the folder name says which module)
# output: inside this plug's folder logs/<plug ts>/<module>-<hhmmss>/; no plug session -> logs/<ts>-<module>/
OUT=""; _ss=""
IFS= read -r _ss 2>/dev/null < /tmp/.ndg_session_dir || :
case "$_ss" in "$LOGROOT"/logs/*) [ -d "$_ss" ] && OUT="$_ss/$MOD-$(date +%H%M%S 2>/dev/null || cut -d. -f1 /proc/uptime)";; esac
[ -n "${OUT:-}" ] || OUT="$LOGROOT/logs/$TS-$MOD"
mkdir -p "$OUT" 2>/dev/null; L="$OUT/log.txt"
# privacy filter (ndg_scrub / ndg_scrub_cp / ndg_hash / ndg_raw): anything that can carry an identifier goes through it
. "$NDG_MODS/_privacy.sh" 2>/dev/null || { ndg_raw(){ return 1; }; ndg_scrub(){ cat >/dev/null; echo "(not logged: privacy filter missing)"; }; ndg_scrub_cp(){ return 1; }; ndg_scrub_tree(){ return 0; }; ndg_hash(){ echo "id#?"; }; }
ts(){ date +%H:%M:%S 2>/dev/null || cut -d. -f1 /proc/uptime; }
# car busybox has NO `timeout` applet -> shell-watchdog fallback so T actually caps (a no-op would let a
# blocking call hang the whole module/payload). See payload.sh for the rationale.
if command -v timeout >/dev/null 2>&1; then T(){ _t=$1; shift; timeout "$_t" "$@"; }
else T(){ _t=$1; shift; "$@" & _tp=$!; ( sleep "$_t"; kill -9 "$_tp" 2>/dev/null ) >/dev/null 2>&1 & _tw=$!; wait "$_tp" 2>/dev/null; _tr=$?; { kill "$_tw"; wait "$_tw"; } >/dev/null 2>&1; return "$_tr"; }; fi   # reap the killed watchdog under a redirect: no "Terminated (sleep ...; kill -9 ...)" job notice in the logs
sec(){ echo "===== $* [$(ts)] =====" >>"$L"
  # During automatic AA bring-up the payload already flushes the stick every 5 s.
  [ -n "${NDG_SECTION_SYNC_PID:-}" ] && kill -0 "$NDG_SECTION_SYNC_PID" 2>/dev/null || sync 2>/dev/null; }
run(){ _t=$1; shift; echo "+ $*" >>"$L"; T "$_t" "$@" >>"$L" 2>&1; _rr=$?; echo "  rc=$_rr [$(ts)]" >>"$L"; return "$_rr"; }   # returns the command's rc (was always 0: `run ... || STOP` never fired)
# app/session bus (appphev, vbtd and other vendor services live here, NOT --system). /tmp/session_appmgr* is
# often absent in our context -> fall back to a running session-bus app's /proc environ.
# Pick a session-bus address that ACTUALLY CONNECTS. /tmp/session_appmgr can be STALE (address is set
# but connect() fails), which silently kills appphev/EV-live-data. Verify with ListNames
# and fall through to a live session-bus app's environ. (See payload.sh find_sbus for the note.)
# NDG_NO_SBUS=1: modules that never touch the session bus skip its discovery (each probe can wait 4 s; tap 62 took 6-18 s)
if [ -z "${NDG_NO_SBUS:-}" ]; then
_sbus_ok(){ T 4 dbus-send --session --print-reply --reply-timeout=2000 --dest=org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus.ListNames >/dev/null 2>&1; }
# Try candidates in order and stop as soon as one answers. In particular,
# a working preset needs no per-application discovery or scratch file.
_ndg_try_bus(){
  [ -n "$1" ] || return 1
  export DBUS_SESSION_BUS_ADDRESS="$1"
  _sbus_ok
}
_ndg_find_bus(){
  _ndg_try_bus "${DBUS_SESSION_BUS_ADDRESS:-}" && return 0
  if [ -f /tmp/session_appmgr.env ]; then
    _a=$(. /tmp/session_appmgr.env 2>/dev/null; printf '%s' "$DBUS_SESSION_BUS_ADDRESS")
    _ndg_try_bus "$_a" && return 0
  fi
  if [ -f /tmp/session_appmgr ]; then
    _a=$(cat /tmp/session_appmgr 2>/dev/null)
    _ndg_try_bus "$_a" && return 0
  fi
  for _pn in AppHomeScreen AppSetup ApplicationManager AppLauncher mediamanager AppProjection appphev; do
    for _pid in $(pidof "$_pn" 2>/dev/null); do
      _a=$(tr '\0' '\n' < "/proc/$_pid/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -1)
      _ndg_try_bus "$_a" && return 0
    done
  done
  return 1
}
_ndg_find_bus || :
fi
echo "== module $MOD  start=$(ts)  uid=$(id -u) ==" > "$L"
# connman persists to /var/lib/connman == /rw_data/var/lib/connman (PERSISTENT p11). A `connmanctl
# tether wifi on` would save the SoftAP SSID/passphrase AND set Tethering=true (auto-starts the hotspot
# on EVERY future boot). Any module that touches connman tether/profiles MUST call this FIRST: it shadows
# connman's storage with tmpfs (copy of current state) so all connman writes are RAM-only -> reboot wipes
# them, /rw_data stays pristine. Idempotent.
connman_shadow(){
  _cd=/var/lib/connman
  [ -d "$_cd" ] || return 0
  grep -q " $_cd " /proc/mounts 2>/dev/null && return 0
  rm -rf /tmp/.ndg_connman; mkdir -p /tmp/.ndg_connman; cp -a "$_cd"/. /tmp/.ndg_connman/ 2>/dev/null
  mount --bind /tmp/.ndg_connman "$_cd" 2>/dev/null && echo "[ndg] connman storage shadowed (tmpfs) — tether/profiles non-persistent, /rw_data untouched" >>"${L:-/dev/null}"
}
finish(){ echo "== module $MOD done rc=${1:-0} $(ts) -> $OUT ==" >>"$L"; sync 2>/dev/null; exit "${1:-0}"; }
