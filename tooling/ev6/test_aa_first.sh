#!/bin/sh
# Host and BusyBox fixtures. Only run the scheduling helpers in a private tree.
set -eu
root=$(cd "$1" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
src="$root/payload.sh"
aa="$root/modules/android-auto"
HERE=$tmp; CODE=$tmp; OUT=$tmp/session; STICK_MNT=$tmp
mkdir -p "$CODE/modules/android-auto"
sed 's@/tmp/\.ndg_@$tmp/.ndg_@g;s@/proc/uptime@$tmp/uptime@g' "$aa/_aa_first.sh" > "$tmp/profile"
. "$tmp/profile"
NDG_EV6_FRESH=$$; NDG_RT=1; SUBRUN=0; AAEARLY=1; _AA_LIGHT=1; CP_EARLY=0
_pcb0=12; _vbtd0=vbtd-63; _uw_early=1
state=$CODE/modules/android-auto/_aa_state.sh
: > "$state"
reject(){ if "$@"; then echo "unexpected success: $*"; exit 1; fi; }
reject ev6_requested
echo 'AA_FIRST=0' > "$HERE/ev6-startup.conf"
reject ev6_requested
echo 'AA_FIRST=1; echo bad' > "$HERE/ev6-startup.conf"
reject ev6_requested
cp "$root/ev6-startup.conf" "$HERE/"
ev6_requested
( NDG_EV6_FRESH=old; reject ev6_requested )
( NDG_RT=0; reject ev6_requested )
( CP_EARLY=1; reject ev6_requested )
( AAEARLY=0; reject ev6_requested )
( _pcb0=11; reject ev6_requested )
( _vbtd0=other; reject ev6_requested )
( _uw_early=0; reject ev6_requested )
( SUBRUN=1; reject ev6_requested )
( _AA_LIGHT=0; reject ev6_requested )
ev6_car CV1 0x1d
ev6_car CV ''
reject ev6_car AX 0x1d
reject ev6_car CV1 0x55
reject ev6_car '' ''
# A missing early PID sample should disable only parallel copying. Keep
# the AA profile on a cold boot even when the vendor app is still starting.
sed -n '/^if \[ ! -e "\$RT" \]/,/^fi$/p' "$src" |
  sed 's@/tmp/\.ndg_@$tmp/.ndg_@g' > "$tmp/fresh"
(
  RT=$tmp/ram; NDG_RT=0; NDG_PLUG_SAMPLE=
  killp_needed(){ return 1; }
  setv(){ echo 0; }
  start_copy(){ exit 1; }
  unset NDG_EV6_FRESH
  . "$tmp/fresh"
  [ "$NDG_EV6_FRESH" = "$$" ]
  mkdir "$RT"; unset NDG_EV6_FRESH
  . "$tmp/fresh"
  [ -z "${NDG_EV6_FRESH:-}" ]
)
echo "PASS EV6 selection, opt-out and replug exclusions"

# Use the actual TCP table parser. Simulate time and the owner separately.
sed -n '/^aa_sock_up()/p' "$aa/_aa_state.sh" | sed 's@/proc/net/tcp@"$tmp/tcp"@' > "$state"
AA_STOPF="$tmp/stop"
aa_owner_pid(){ [ "$owner" = 1 ]; }
is_mnt(){ [ "$1" = "$tmp" ] && [ "$mounted" = 1 ]; }
. "$state"
tick(){
  echo "$now.34 10.02" > "$tmp/uptime"
  echo "  0: 01000A0A:14A8 00000000:0000 0A 00000000:00000000" > "$tmp/tcp"
  if [ "$now" -ge "$ready" ]; then echo "  1: 01000A0A:14A8 02000A0A:EC35 01 00000000:00000000" >> "$tmp/tcp"; fi
}
sleep(){
  [ "$1" = 1 ] || exit 1
  now=$((now+1))
  [ "$now" -le 150 ] || exit 1
  if [ "$now" = "$pull" ]; then mounted=0; fi
  tick
}
echo "$OUT" > "$tmp/.ndg_session_dir"
now=109; ready=131; pull=999; owner=1; mounted=1
tick
ev6_wait 100 "$$"
[ "$EV6_RELEASE:$now" = connected:131 ]
( owner=0; ev6_wait 100 "$$"; [ "$EV6_RELEASE:$now" = timeout:145 ] )
( ready=999; tick; ev6_wait 100 "$$"; [ "$EV6_RELEASE:$now" = timeout:145 ] )
( ready=999; tick; touch "$AA_STOPF"; ev6_wait 100 "$$"; [ "$EV6_RELEASE" = stopped ]; rm "$AA_STOPF" )
( ready=999; tick; ev6_wait 100 99999999; [ "$EV6_RELEASE" = receiver_exit ] )
( ready=999; tick; ev6_wait '?' "$$"; [ "$EV6_RELEASE" = clock_unavailable ] )
( OUT=old; reject ev6_wait 100 "$$"; [ "$EV6_RELEASE" = detached ] )
echo "PASS live socket, stale owner, listener-only, timeout, stop, failure and superseded session"

# Execute just the release block with stand-ins for every deferred job.
sed -n '/^# The unplug watcher must be live/,/^fi$/p' "$src" > "$tmp/release"
grep -q '^  ev6_wait ' "$tmp/release"
EV6_FIRST=1; EV6_CAPTURE=1; EV6_DECODER_LATE=0; _ev6_launch=100; _ev6_receiver=$$
stamp(){ echo "$*" >> "$tmp/log"; }
start_decoder(){ echo decoder >> "$tmp/jobs"; }
enable_recording(){ echo record >> "$tmp/jobs"; }
start_build_info(){ echo build >> "$tmp/jobs"; }
start_hub(){ echo hub >> "$tmp/jobs"; }
start_extras(){ echo extras >> "$tmp/jobs"; }
start_capture(){ echo capture >> "$tmp/jobs"; }
now=109; tick
( pull=112; . "$tmp/release"; exit 1 )
[ ! -e "$tmp/jobs" ]
. "$tmp/release"
[ "$now" = 131 ]
grep -q 'release=connected' "$tmp/log"
[ "$(tr '\n' ' ' < "$tmp/jobs")" = 'record build hub extras capture ' ]
: > "$tmp/jobs"
EV6_CAPTURE=0; EV6_DECODER_LATE=1; ready=999; tick
. "$tmp/release"
[ "$now" = 145 ]
grep -q 'release=timeout' "$tmp/log"
[ "$(tr '\n' ' ' < "$tmp/jobs")" = 'decoder record build hub extras ' ]
echo "PASS unplug cancellation and single ordered release with optional capture and decoder"
