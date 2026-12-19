# EV6 wireless startup

The general changes live on the local branch `perf/aa-startup`, based on upstream
`9500d5d`. The scripts match the v2026.12.18 release at `36ea73a` before edits.
The local `ev6/usb-wifi-startup` branch adds this deployment patch and tests.
Use the general branch for review of changes shared with standard NDG.

## Applying the EV6 changes

`auto-start.patch` is the complete seven-script delta from the working EV6
v2026.12.18 package with USB Wi-Fi and vbtd-63 already enabled. It includes
the shared optimizations. Apply once to an unmodified copy of that EV6
package, from its root, with `git apply --check /path/to/auto-start.patch`
followed by `git apply /path/to/auto-start.patch`. The prepared SD copy already
has these changes. The patch excludes personal settings, binary files and logs.
For an existing deployment, restore the saved pre-change files together to
roll back the runtime, documentation and checksum manifest.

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
python3 -B tooling/ev6/test_timing.py
python3 -B tooling/ev6/aa_starts.py "$EV6/logs"
```

The shell fixtures isolate process, ownership, USB identity and FIFO behavior.
A missing FIFO reader deliberately times out and may print a shell job exit.
The timing report reads logs only. It shows approximate foreground time from
NDG session start in seconds. Use a stopwatch while parked for hub insertion
to a responsive map. A cold boot can still encounter the restart guard.

## USB launch timing and second optimization pass

Apply `usb-startup.patch` once **after** `auto-start.patch` on an EV6 release
copy. The SD deployment already contains both. The second patch also updates
the notice diagnostics helper. Its common changes are in `a5e09eb`.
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

The third patch is `parallel-startup.patch`. Apply once after
`usb-startup.patch` to an EV6 package. The prepared card includes it.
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

Apply `aa-first.patch` after `parallel-startup.patch` to the EV6 package.
Copy `_aa_first.sh` to `modules/android-auto/` and `ev6-startup.conf` to
the package root. The prepared card includes all three. Test with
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
