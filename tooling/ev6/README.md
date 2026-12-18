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
