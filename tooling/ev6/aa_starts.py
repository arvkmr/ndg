"""Read SD launch timings on a Mac. One row per full run, in seconds.
USB, Entry, NDG and BootFG are relative to head-unit boot. Start through FG
are relative to NDG session creation. USB is reported only for one unambiguous
storage detection in the available trace before NDG entered. A dash means unknown.

The auto column describes the plug session. A later manual retry in that session
is a separate row. Stage timings use uptime. FG estimates the time to the first
wireless foreground event from the head-unit clock (about 1 s resolution).
Neither hub insertion nor an interactive map is timestamped.
"""
import argparse
import re
from pathlib import Path


def read(path):
    return path.read_text(errors="replace") if path.is_file() else ""


def clock(value):
    h, m, s = value.split(":")
    return int(h) * 3600 + int(m) * 60 + float(s)


def foreground(log, markers, native):
    """Correlate the boot-wide native log with this run. Reject stale or incomplete traces."""
    origin = re.search(r"^NDG SESSION .*?start=(\d\d:\d\d:\d\d)\s+uptime=([\d.]+)s", log, re.M)
    if not origin:
        return "-"
    zero = clock(origin[1])
    stages = {msg.split()[1]: float(t) - float(origin[2]) for t, msg in markers
              if msg.startswith(("S6 native listening", "S9 PHONE_TCP_CONNECTED"))}
    if "native" not in stages or "PHONE_TCP_CONNECTED" not in stages:
        return "-"
    # Wall time can roll over at midnight. Require the wireless handshake in
    # the current S6-to-S9 window before accepting a foreground observation.
    state = None
    for stamp, msg in re.findall(r"^\[(\d\d:\d\d:\d\d\.\d+)\] (.*)$", native, re.M):
        elapsed = (clock(stamp) - zero) % 86400
        if msg.startswith("bridge: waiting for the SPP bridge"):
            state = "ready" if stages["native"] - 8 <= elapsed <= stages["native"] + 1 else None
        elif msg.startswith("PHONE_TCP_CONNECTED"):
            state = "tcp" if (state == "ready" and stages["native"] - 1 <= elapsed
                              <= stages["PHONE_TCP_CONNECTED"] + 1) else None
        elif state in ("tcp", "wireless") and msg.startswith("DeviceManager deviceType="):
            if msg.startswith("DeviceManager deviceType=1 "):
                if state == "tcp":
                    state = "wireless"
            else:
                state = None
        elif msg.startswith("bridge: closed"):
            state = None
        elif state == "wireless" and msg.startswith("aawatch:") and "AAinFG=1 AAenabled=1" in msg:
            if stages["native"] - 1 <= elapsed <= stages["PHONE_TCP_CONNECTED"] + 120:
                return f"{elapsed:.1f}"
    return "-"


def boot_times(log, trace, start):
    """Report only observations. The USB event is not a mount or an ignition time."""
    if start is None:
        return "-", "-", "-"
    session = float(start[1])
    entry = re.search(r"^@ (\d+(?:\.\d+)?) NDG entry ", log, re.M)
    entered = float(entry[1]) if entry and float(entry[1]) <= session else None
    disks = [float(t) for t in re.findall(r"^(\d+(?:\.\d+)?) usb-storage$", trace, re.M)
             if entered is not None and float(t) <= entered]
    return (f"{disks[0]:.1f}" if len(disks) == 1 else "-",
            f"{entered:.1f}" if entered is not None else "-", f"{session:.1f}")


def rows(session):
    log = read(session / "session.log")
    start = re.search(r"^NDG SESSION .*?uptime=([0-9.]+)s", log, re.M)
    auto = re.search(r"observer handoff .*?auto=(\w+)", log)
    mode = auto[1] if auto else "requested" if "AA_WIRELESS_AUTO=1" in log else "unknown"
    taps = bool(re.search(r"tap: android-auto\.(wireless-(start|restart)|restart-projection)",
                          read(session / "runner.log")))
    boot = boot_times(log, read(session / "usb-boot.log"), start)
    found = False
    for path in sorted(session.glob("android-auto.wireless-*/log.txt")):
        run = read(path)
        if "S0 guards (mode=full)" not in run:
            continue
        found = True
        # Restrict native log matching to milestones from this launch.
        markers = re.findall(r"^### up=([0-9.]+) (.*)$", run, re.M)
        stages = ("S0 starting", "S4 AP-ENABLED", "S8 ListenSPP accepted",
                  "S9 SPP_CONNECTED", "S9 PHONE_TCP_CONNECTED")
        times = []
        result = "incomplete"
        for stage, label in zip(stages, ("started", "AP", "listening", "SPP", "TCP")):
            t = next((float(t) for t, msg in markers if msg.startswith(stage)), None)
            if t is not None:
                result = label
            times.append(f"{t - float(start[1]):.1f}" if start and t is not None else "-")
        if result == "TCP" and "S9 NATIVE_CONNECTED_DEVICE=1" in run:
            result = "wireless"
        elif result != "TCP":
            if any(msg.startswith(("STOP:", "REFUSED", "S8 ListenSPP failed")) for _, msg in markers):
                result = "failed"
            elif "STOP requested" in run or "STOPPED during" in run:
                result = "stopped"
            elif "VERDICT: not connected" in run:
                result = "timeout"
        fg = foreground(log, markers, read(path.parent / "native.log")) if result in ("TCP", "wireless") else "-"
        boot_fg = f"{float(start[1]) + float(fg):.1f}" if start and fg != "-" else "-"
        yield (session.name, mode, "yes" if taps else "-", path.parent.name.split("-")[-1],
               *boot, *times, fg, boot_fg, result)
    if not found and mode not in ("unknown", "disabled"):
        yield (session.name, mode, "yes" if taps else "-", "-", *boot, *["-"] * 7, "no full run")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="?", type=Path, default=Path("/Volumes/SD SAMSUNG/logs"))
    root = parser.parse_args().logs
    if not root.is_dir():
        parser.error(f"Cannot read {root}")
    fmt = "{:16} {:16} {:5} {:6}" + " {:>7}" * 10 + "  {}"
    print("Seconds from head-unit boot for USB, Entry, NDG and BootFG. Start through FG are seconds from NDG.")
    print(fmt.format("Session", "Plug auto", "Tap", "Run", "USB", "Entry", "NDG",
                     "Start", "AP", "Listen", "SPP", "TCP", "FG~", "BootFG~", "Result"))
    for folder in sorted(root.iterdir()):
        if not (folder / "session.log").is_file():
            continue
        for row in rows(folder):
            print(fmt.format(*row))
