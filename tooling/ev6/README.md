# EV6 wireless startup

## Build a stick from this branch

Use the **ndg** build from this fork’s `main`. It includes the drivers,
USB profiles, status card and EV6 startup changes. No earlier EV6 package,
local lab folders or manual patches are needed.

## Supported USB IDs

Connect one adapter. NDG selects by the USB vendor and product ID, which
can vary between revisions sold under the same name.

| Adapter | USB ID | Driver module |
|---|---|---|
| Archer T2U Nano | `2357:011e` | `8821au` |
| Archer T2U (Realtek) | `2357:011f` | `8821au` |
| Archer T2U Plus | `2357:0120` | `8821au` |
| Archer T3U v1 | `2357:012d` | `88x2bu` |
| Archer T3U Nano | `2357:012e` | `88x2bu` |
| Archer T3U Plus v1 | `2357:0138` | `88x2bu` |
| Archer T4U v3 | `2357:0115` | `88x2bu` |
| Archer TX10UB Nano | `3625:010b` | `8851bu` |
| Realtek RTL8831BU / RTL8851BU | `0bda:b831`, `0bda:b851` | `8851bu` |
| Ralink RT5572 | `148f:5572` | `rt2800usb` |

Only the T3U v1 has been verified on the reference car. The other IDs
match the module USB aliases and have simulated selection tests. Actual
5 GHz AP capability and Bluetooth coexistence still need hardware tests.
The Realtek BU profiles require the Wi-Fi interface `ff/ff/ff` on binding.

## Setup

Download the **ndg-stick** artifact from a successful build of this branch,
or build from the repository root on x86-64 Linux with Docker, Git, GCC,
libc development headers, BusyBox and Python 3.

```sh
sh third_party/build-all.sh
python3 -I tooling/builds/ndgbuild.py assemble ndg out/ndg
sh tooling/ev6/test_usb_wifi.sh out/ndg
```

1. Use a compatible Gen5W head unit already set up to launch NDG. The reference
   car is an EV6 EU 260128, PCB 12, x86-64 kernel `4.1.27-abl` with stock
   `cfg80211`. Matching the adapter alone does not establish compatibility.
2. Copy the contents of the artifact or `out/ndg/` to the FAT32 drive root
   with `payload.sh` at the top level. Keep the existing launcher. Use a
   powered hub for the drive and adapter together.
3. Pair the phone with the factory Bluetooth system and enable phone Wi-Fi.
   For an existing stick check `AA_WIRELESS_AUTO=1` and `PROJ_AP_CH=36` in
   `ndg-settings.conf`. A `CHANNEL` in `ndg-projection.conf` overrides that
   setting. Set `COUNTRY` there to your two-letter country code (default PT)
   and select a locally permitted channel.
4. Test while parked. The driver loads when the hotspot starts and `wlan0`
   is absent. With auto-start enabled, the RAM runner can also start
   wireless Android Auto if the adapter arrives after the drive. With
   auto-start disabled, tap **Start** after inserting the adapter. Stop
   an existing session before switching adapters. Check the Android Auto
   page or look for a binding like
   `reason=bound id=2357:012d driver=rtl88x2bu` in
   `logs/<session>/ev6-radio.log`. This confirms the radio binding.
   Check the phone connection separately.

The [driver recipe](../../third_party/usb-wifi/README.md) records the source,
licenses and checksums. The Ceed build excludes USB Wi-Fi. The `.patch` files here are historical deltas for older
v2026.12.18 EV6 packages. Do not apply them to branch builds.

## Startup behavior

The EV6 package selects the running Bluetooth variant first, still checking
the firmware fingerprints. Its adapter check uses the USB ID and driver
selected during setup. Automatic startup observes AppProjection during the
RAM copy, with the original 45-second boot guard. A fresh AP on a system
without a network interface or previous AP state skips redundant cleanup.
The first-use diagnostic can finish in the background. Automatic startup
uses the existing five-second log flush while it is running and explicitly
flushes at the phone wait. A sudden unplug can lose recent log lines.

## Testing

From this repository, with the EV6 package path in `$EV6`, run

```sh
sh tooling/tests/aa_startup.sh "$EV6/modules"
sh tooling/ev6/test_startup.sh "$EV6/modules"
sh tooling/ev6/test_usb_wifi.sh "$EV6"
python3 -B tooling/ev6/test_timing.py
python3 -B tooling/ev6/aa_starts.py "$EV6/logs"
```

The shell fixtures isolate process, ownership, USB identity and FIFO behavior.
A missing FIFO reader deliberately times out and may print a shell job exit.
The timing report reads logs only. It shows approximate foreground time from
NDG session start in seconds. Use a stopwatch while parked for hub insertion
to a responsive map. A cold boot can still encounter the restart guard.

## USB launch timing and second optimization pass

The second optimization pass also updates the notice diagnostics helper.
Its common changes are in `a5e09eb`.
Run `sh tooling/tests/usb_startup.sh "$EV6"` to check the release copy.

With system capture enabled, `usb-boot.log` records only kernel timestamps
and event types. Storage detection, disk attachment and FAT messages are
separate. A FAT message is not proof of mount completion. Multiple disks
or truncated history can make the USB time ambiguous. The report omits
it when there is no unique detection in the trace before entry.

`Entry` is the first line timed inside NDG. `NDG` is creation of the normal
session log. `BootFG~` estimates foreground time from Linux boot by combining
NDG uptime with the native log clock. Allow about one second of uncertainty
and check for clock corrections. The physical ignition and interactive map
events are not visible in these logs.

The initial kernel and OEM startup happen before the NDG entry point. The
existing boot guard remains in effect. This package makes no change to the
vehicle's boot files or USB bootstrap. The [SBRIGATI project](https://github.com/LocalPaperAI/SBRIGATI)
describes VM experiments that change installed head-unit files. Those
changes are outside this RAM-only deployment.

## Parallel RAM staging and phase measurements

Only a fresh fast automatic start with a valid plug sample and no competing
CarPlay auto-start is eligible for the early copy. Previous RAM directories
and active sessions use the existing teardown order. A copy failure keeps
the USB fallback. The stock readiness checks are unchanged.

Run `sh tooling/tests/parallel_startup.sh "$EV6"` against the extracted
package. Use `python3 -B tooling/ev6/aa_phases.py` to inspect the last
automatic start on the SD card. The phase intervals run concurrently with
some background tasks. The CPU counters in the wireless log are system-wide,
so high CPU use or I/O wait is a clue, not attribution to a process.
The three companion modules can share the five-second log flush while it is
alive. Removing the card during startup can lose recent log lines.

## EV6 Android Auto first

The build ships `modules/android-auto/_aa_first.sh` and `ev6-startup.conf`. Test with
`sh tooling/ev6/test_aa_first.sh "$EV6"`. To use the previous scheduling,
set the single line in `ev6-startup.conf` to `AA_FIRST=0` or remove that file.

The profile targets a fresh fast wireless AA auto-start in RAM with USB
Wi-Fi, PCB 12, vbtd-63, and CV or CV1 identity. An available vehicle code
must match 0x1d. The early stability sample still controls RAM copy timing.
Manual starts, repeat plugs, CarPlay auto-start and USB-only fallback
continue with standard scheduling.

The existing wireless startup, first-use notice checks, support checks,
unplug handler and first-connection services stay early. Live battery
decoding runs early when requested and supported. Recording waits.
Settings pages, the runner and USB polling, navigation mute, optional
sound, full diagnostics and the remaining work follow the connection.
The Settings tile may require reopening Settings after connection.

Look for `EV6 AA-first release=connected` in session.log. This requires
an established AA TCP connection and live receiver. It does not measure
the first visible frame. The other release reasons are timeout (45 s
from dispatch), receiver_exit, stopped and clock_unavailable. Phone
discovery can continue after timeout. Removal during the wait cancels
the deferred jobs for that session. CAN recordings and full system
captures do not include the wait. USB and AA timing remain available
with SYSLOG_CAPTURE enabled.
