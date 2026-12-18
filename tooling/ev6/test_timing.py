"""Small synthetic fixtures for the EV6 run report."""
import unittest
from aa_starts import foreground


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
