"""Read the latest automatic AA run or a specified session directory, without modifying logs."""
import argparse
import re
from pathlib import Path


def phases(text):
    pattern = r"^AA_PHASE (\d+(?:\.\d+)?) ([a-z_]+) cpu=(\d+(?:,\d+){7})$"
    previous = None
    for stamp, name, ticks in re.findall(pattern, text, re.M):
        now = float(stamp)
        cpu = [int(x) for x in ticks.split(",")]
        if name == "entry":
            previous = (now, name, cpu)
            continue
        if previous is None:
            continue
        start, label, old = previous
        delta = [a - b for a, b in zip(cpu, old)]
        total = sum(delta)
        busy = wait = None
        if min(delta) >= 0 and total and now > start:
            busy = 100 * (total - delta[3] - delta[4]) / total
            wait = 100 * delta[4] / total
        if now >= start:
            yield label, name, now - start, busy, wait
        previous = None if name == "waiting" else (now, name, cpu)


def first(text, pattern):
    m = re.search(pattern, text, re.M)
    return float(m[1]) if m else None


def report(folder, path):
    session = (folder / "session.log").read_text(errors="replace")
    run = path.read_text(errors="replace")
    print(folder.name, path.parent.name)
    stages = [
        ("NDG entry", first(session, r"^@ ([\d.]+) NDG entry ")),
        ("AA dispatched", first(session, r"^@ ([\d.]+) wireless AA launched early")),
        ("Wireless checks", first(run, r"^### up=([\d.]+) S0 starting")),
        ("Hotspot ready", first(run, r"^### up=([\d.]+) S4 AP-ENABLED")),
        ("Listener ready", first(run, r"^### up=([\d.]+) S8 ListenSPP accepted")),
    ]
    last = None
    print("Milestone            Uptime     Step")
    for label, stamp in stages:
        step = f"{stamp - last:.2f}s" if stamp is not None and last is not None and stamp >= last else "-"
        show = "-" if stamp is None else f"{stamp:.2f}s"
        print(f"{label:19} {show:>7} {step:>8}")
        last = stamp
    if stages[0][1] is not None and last is not None and last >= stages[0][1]:
        print(f"NDG entry to Bluetooth listener: {last - stages[0][1]:.2f}s")
    samples = list(phases(run))
    if samples:
        print("\nMachine-wide CPU averages over the intervals below")
        print("Interval                            Time     Busy  I/O wait")
        for a, b, seconds, busy, wait in samples:
            load = "       -         -" if busy is None else f"{busy:8.1f}% {wait:8.1f}%"
            print(f"{a + ' -> ' + b:33} {seconds:5.2f}s{load}")
    else:
        print("No phase counters recorded on this run.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("session", nargs="?", type=Path)
    args = parser.parse_args()
    root = Path("/Volumes/SD SAMSUNG/logs")
    folders = [args.session] if args.session else sorted(root.glob("20*-*"), reverse=True)
    for folder in folders:
        log = folder / "session.log"
        if not log.is_file():
            continue
        session = log.read_text(errors="replace")
        if "wireless AA launched early" not in session:
            continue
        runs = [p for p in sorted(folder.glob("android-auto.wireless-*/log.txt"))
                if "S0 guards (mode=full)" in p.read_text(errors="replace")]
        if not runs:
            parser.error(f"{folder.name} launched AA but has no full run log")
        report(folder, runs[0])
        if len(runs) > 1:
            print("Multiple starts in this session. Showing the first full run only.")
        break
    else:
        parser.error("No automatic AA session found")
