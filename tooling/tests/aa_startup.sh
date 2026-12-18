#!/bin/sh
# Host / BusyBox test. Only source the read-only process helpers against a fixture.
set -eu
mods=${1:-"$(dirname "$0")/../modules"}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
AA_PROC=$tmp/proc
AA_FAST_START=1
AA_STABLE_CACHE=$tmp/cache
AA_FAST_MIN_UP=45
AA_BOOT_S=150
. "$mods/android-auto/_aa_pid.sh"
mkdir -p "$AA_PROC/42"
echo 'TracerPid: 0' > "$AA_PROC/42/status"
pidof(){ [ "$1" = AppProjection ] && echo 42; }
birth(){ echo "42 (app name) S 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 $1 23" > "$AA_PROC/42/stat"; }
up(){ echo "$1.99 23.00" > "$AA_PROC/uptime"; }
sleep(){ echo "$1" >> "$tmp/sleeps"; }
check(){
  rm -f "$AA_STABLE_CACHE.AppProjection"
  : > "$tmp/sleeps"
  got=$(aa_stable_pid AppProjection 8 10 "$tmp/log")
  [ "$got" = 42 ] && [ "$(wc -l < "$tmp/sleeps")" -eq "$1" ] ||
    { echo "unexpected wait in case $2"; cat "$tmp/log"; exit 1; }
  echo "ok $2 ($1 sleeps)"
}
birth 825
up 44
if aa_plug_sample; then exit 1; fi
up 60
AA_PLUG_SAMPLE=$(aa_plug_sample)
[ "$AA_PLUG_SAMPLE" = "42 825 60" ]
up 76
check 0 overlap
up 68
check 1 round-down
up 67
check 2 partial
up 76
birth 6900
check 8 reused-pid
birth 825
AA_PLUG_SAMPLE="43 825 60"
check 8 restart
AA_PLUG_SAMPLE="42 825 44"
check 8 early-boot
AA_PLUG_SAMPLE="42 825 60"
AA_FAST_START=0
check 8 disabled
AA_FAST_START=1
AA_PLUG_SAMPLE=
check 8 manual
up 160
check 0 warm
AA_PID_STOPF=$tmp/stop
touch "$AA_PID_STOPF"
rc=0
aa_stable_pid Missing 5 12 "$tmp/log" >/dev/null || rc=$?
[ "$rc" = 2 ]
echo "ok stop"
