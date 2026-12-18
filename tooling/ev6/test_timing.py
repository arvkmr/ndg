"""Small synthetic fixtures for the EV6 run report."""
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from aa_starts import foreground, rows


class ForegroundTest(unittest.TestCase):
    def setUp(self):
        self.log = "NDG SESSION sample start=23:59:50  uptime=50.00s"
        self.markers = [("61.00", "S6 native listening"), ("68.00", "S9 PHONE_TCP_CONNECTED")]
        self.run = """[00:00:00.500] bridge: waiting for the SPP bridge
[00:00:00.550] DeviceManager deviceType=2 none
[00:00:07.250] PHONE_TCP_CONNECTED
[00:00:07.350] DeviceManager deviceType=1 wireless
[00:00:08.500] aawatch: AAinFG=1 AAenabled=1
"""

    def test_boot_timeline(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "session.log").write_text(self.log + "\n@ 48.51 NDG entry (before session setup)\n"
                                              "@ 60 observer handoff RAM=1 auto=launched\n")
            trace = root / "usb-boot.log"
            trace.write_text("21.10 usb-storage\n22.0 removable-disk\n69.01 usb-storage\n")
            empty, = rows(root)
            self.assertEqual(empty[4:7], ("21.1", "48.5", "50.0"))
            self.assertEqual(empty[-2:], ("-", "no full run"))
            run = root / "android-auto.wireless-235950"
            run.mkdir()
            (run / "native.log").write_text(self.run)
            (run / "log.txt").write_text("S0 guards (mode=full)\n" + "".join(
                f"### up={t} {msg}\n" for t, msg in self.markers))
            actual, = rows(root)
            self.assertEqual(len(actual), len(empty))
            self.assertEqual(actual[-3:], ("18.5", "68.5", "TCP"))
            trace.write_text("10.00 usb-storage\n20.00 usb-storage\n")
            self.assertEqual(next(rows(root))[4], "-")

    def test_midnight(self):
        self.assertEqual(foreground(self.log, self.markers, self.run), "18.5")

    def test_stale(self):
        stale = self.run.replace("00:00:", "23:55:")
        self.assertEqual(foreground(self.log, self.markers, stale), "-")
        self.assertEqual(foreground(self.log, self.markers, stale + self.run), "18.5")

    def test_incomplete(self):
        self.assertEqual(foreground(self.log, self.markers[:1], self.run), "-")
        for token in ("deviceType=1", "PHONE_TCP_CONNECTED", "AAinFG=1", "AAenabled=1", "bridge: waiting"):
            self.assertEqual(foreground(self.log, self.markers, self.run.replace(token, "?")), "-")


if __name__ == "__main__":
    unittest.main()
