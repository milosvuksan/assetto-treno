import math
import struct
import unittest

from tools.route_audit import audit, read_line


class RouteAuditTests(unittest.TestCase):
    def test_payloads_are_indexed(self):
        data = struct.pack("<4i", 7, 3, 0, 0)
        for i in range(3):
            data += struct.pack("<4fi", i, 0, 0, i, 2 - i)
        data += struct.pack("<i", 3)
        for width in (1, 2, 3):
            data += struct.pack("<20xff44x", width, 5)
        points, widths = read_line(data)
        self.assertEqual(points[-1], (2, 0, 0))
        self.assertEqual(widths, [3, 2, 1])
        with self.assertRaises(ValueError):
            read_line(data[:-1])

    def test_empty_legacy_line(self):
        with self.assertRaises(ValueError):
            read_line(struct.pack("<3i", 3, 0, 0))

    def test_ramp(self):
        points = [(x, x / 10, 0) for x in range(101)]
        loop, length, bend, grade, narrow, unknown = audit(points, [0, 1] + [2] * 99)
        self.assertFalse(loop)
        self.assertAlmostEqual(length, math.hypot(100, 10))
        self.assertAlmostEqual(grade, 0.1)
        self.assertEqual((bend, narrow, unknown), (0, 1, 1))

    def test_circle_including_seam(self):
        angles = [math.tau * i / 2048 for i in range(2048)]
        points = [(50 * math.cos(a), 0, 50 * math.sin(a)) for a in angles]
        loop, length, bend, *_ = audit(points, [3] * len(points))
        self.assertTrue(loop)
        self.assertAlmostEqual(length, 50 * math.tau, places=3)
        self.assertAlmostEqual(bend, 50 * (1 - math.cos(8 / 50)), places=3)
