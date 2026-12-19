#!/bin/sh
# Read shared projection AP identity from USB-only config without sourcing/evaluating it.
# Optional <stick>/ndg-projection.conf: SSID=InsterAA, CHANNEL=36, HIDDEN=0, NAME=<HU name>
PROJ_SSID=InsterAA; PROJ_NAME=
unset PROJ_CH PROJ_HIDDEN
while IFS='=' read -r _pk _pv || [ -n "$_pk" ]; do
  case "$_pk" in
    PROJ_AP_CH) PROJ_CH=${PROJ_CH-${_pv%%[!0-9]*}};;
    AA_AP_HIDDEN) PROJ_HIDDEN=${PROJ_HIDDEN-${_pv%%[!0-9]*}};;
  esac
done 2>/dev/null < /tmp/.ndg_settings.conf
PROJ_CH=${PROJ_CH:-}; PROJ_HIDDEN=${PROJ_HIDDEN:-}
_default_ch=149
# >>> mod:usb-wifi
_default_ch=36
# <<< mod:usb-wifi
[ -n "$PROJ_CH" ] || PROJ_CH=$_default_ch
[ -n "$PROJ_HIDDEN" ] || PROJ_HIDDEN=0
# Hotspot name from the car (gschuurman 72da4af / 244af59, Kia Ceed): <car>AA, e.g. CeedAA; InsterAA on the Inster and
# whenever the car is not known. Decided ONCE per boot and kept in /tmp/.ndg_aa_ssid, so Android Auto and CarPlay (both
# source this file, at different times) always ask for the same AP. Car from ndg_car.conf (payload.sh), else straight
# from the launcher's -pvv (the early wireless start runs before payload.sh's car detection). The phone receives the
# name over Bluetooth at every connection, so a new name is never typed. <stick>/ndg-projection.conf SSID= still wins.
proj_car_name(){ _ct=$(sed -n 's/^CARTYPE=\([A-Za-z0-9]*\)$/\1/p' /tmp/.ndg_car.conf 2>/dev/null | tail -n 1)
  if [ -z "$_ct" ]; then
    _pv=$(for _p in $(pidof AppHomeScreen 2>/dev/null); do { tr '\0' ' ' < "/proc/$_p/cmdline"; } 2>/dev/null; done | sed -n 's/.* -pvv:\(0x[0-9A-Fa-f]*\).*/\1/p' | head -n 1 | tr 'A-F' 'a-f')
    case "$_pv" in 0x55) _ct=AX;; 0x0a) _ct=CD;; 0x26) _ct=NE;; 0x37) _ct=CE;; 0x1d) _ct=CV;; 0x0d) _ct=OS;; 0x24) _ct=OSPE;;
      0x09) _ct=AEPE;; 0x1c) _ct=SG2;; 0x56) _ct=SG2MY25;; 0x40) _ct=SK3;; 0x30) _ct=DE;; esac
  fi
  case "$_ct" in AX) echo Inster;; CD) echo Ceed;; NE) echo Ioniq5;; CE) echo Ioniq6;; CV|CV1) echo EV6;; OS|OSPE) echo Kona;;
    AEPE) echo Ioniq;; SG2|SG2MY25) echo Niro;; SK3) echo Soul;; DE) echo eNiro;; *) echo Inster;; esac; }
_ps=""
if [ -s /tmp/.ndg_aa_ssid ]; then
  # The cache is written without a newline. Some BusyBox builds lack head -c.
  IFS= read -r _ps 2>/dev/null < /tmp/.ndg_aa_ssid || :
  case "$_ps" in *[!A-Za-z0-9]*) _ps=$(printf '%s' "$_ps" | tr -cd 'A-Za-z0-9');; esac
  [ "${#_ps}" -le 32 ] || _ps=$(printf '%s' "$_ps" | cut -c1-32)
fi
if [ -z "$_ps" ]; then _ps="$(proj_car_name)AA"; printf '%s' "$_ps" > /tmp/.ndg_aa_ssid 2>/dev/null; fi
PROJ_SSID=$_ps
# AP regulatory country (Oldcustard 48948ec): COUNTRY=<2 letters> in ndg-projection.conf, or AA_AP_COUNTRY in the
# environment; PT otherwise (as before). Choose a channel allowed there. projection-ap.sh reads the file.
PROJ_COUNTRY=${AA_AP_COUNTRY:-}
PROJ_FILE="${USB_ROOT:-}/ndg-projection.conf"
if [ -f "$PROJ_FILE" ]; then
  while IFS='=' read -r k v; do
    case "$k" in SSID) PROJ_SSID=$v;; CHANNEL) PROJ_CH=$v;; HIDDEN) PROJ_HIDDEN=$v;; NAME) PROJ_NAME=$v;; COUNTRY) [ -n "${AA_AP_COUNTRY:-}" ] || PROJ_COUNTRY=$v;; esac
  done < "$PROJ_FILE"
fi
case "$PROJ_COUNTRY" in
  '') PROJ_COUNTRY=PT;;
  [A-Z][A-Z]) ;;
  *) PROJ_COUNTRY=$(printf '%s' "$PROJ_COUNTRY" | tr -cd 'A-Za-z' | tr 'a-z' 'A-Z'); [ "${#PROJ_COUNTRY}" = 2 ] || PROJ_COUNTRY=PT;;
esac
printf '%s\n' "$PROJ_COUNTRY" > /tmp/.ndg_ap_country 2>/dev/null
case "$PROJ_SSID" in ''|*[!A-Za-z0-9._-]*) PROJ_SSID=InsterAA;; esac
[ "${#PROJ_SSID}" -le 32 ] || PROJ_SSID=InsterAA
case "$PROJ_CH" in 36|40|44|48|149|153|157|161) ;; *) PROJ_CH=$_default_ch;; esac
case "$PROJ_HIDDEN" in 1) ;; *) PROJ_HIDDEN=0;; esac
case "$PROJ_NAME" in *[!A-Za-z0-9._\ -]*|'') PROJ_NAME=;; esac
[ "${#PROJ_NAME}" -le 32 ] || PROJ_NAME=$(printf '%s' "$PROJ_NAME" | cut -c1-32)
# Validated vbtd-51 (260128, 260319) and vbtd-63 (260128) fingerprints.
# The shared bridge and the CarPlay worker both accept any of these and refuse anything else.
PROJ_VBT_HASHES=55e21d077082e97f56fb113a1d3b216c0f2e63aa02fc4cd754a6593bc6cec9e0,e3347501b573d90e533ee915268d9cbe0a00931d8063d082e427c2af3061a387,c56b68fdd35b16b95688ab54a48ffb9f18034d925c057e86f8b9fe304f8b26b9
