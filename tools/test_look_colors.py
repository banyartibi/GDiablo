#!/usr/bin/env python3
"""python3 tools/test_look_colors.py - checks tools/look_colors.py on pictures with known colours."""
import pathlib
import sys
import unittest

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import look_colors as lc


def flat(rgb, size=40):
    return np.full((size, size, 3), rgb, dtype=np.float64)


class LookColors(unittest.TestCase):
    def test_colour_of_a_point(self):
        img = flat((10, 20, 30))
        img[:, 20:] = (200, 100, 0)
        self.assertEqual(lc.sample(img, [[30, 10]]).tolist(), [200, 100, 0])

    def test_points_off_the_picture_do_not_count(self):
        img = flat((10, 20, 30))
        self.assertEqual(lc.sample(img, [[-5, 10], [10, 10], [39, 39], [500, 10]]).tolist(), [10, 20, 30])
        self.assertIsNone(lc.sample(img, [[-5, 10]]))

    def test_one_odd_point_does_not_move_the_median(self):
        img = flat((50, 50, 50), 100)
        img[:20, :20] = (255, 0, 0)
        self.assertEqual(lc.sample(img, [[10, 10], [50, 50], [70, 70]]).tolist(), [50, 50, 50])

    def test_places_the_original_did_not_draw_do_not_count(self):
        legacy, definitive = flat((0, 0, 0)), flat((90, 80, 70))
        legacy[:, 20:] = (40, 30, 20)
        self.assertEqual(lc.drawn(legacy, [[10, 10], [30, 10]]), [[30, 10]])
        self.assertEqual(lc.drawn(legacy, [[10, 10]]), [])

    def test_describe(self):
        hue, sat, lum = lc.describe(np.array([200, 100, 0]))
        self.assertAlmostEqual(hue, 30.0)
        self.assertAlmostEqual(sat, 1.0)
        self.assertAlmostEqual(lum, 114.04, places=2)

    def test_judge(self):
        self.assertEqual(lc.judge((355.0, 0.5, 100.0), (8.0, 0.45, 110.0)), [])   # hue turns over 360
        self.assertEqual(lc.judge((30.0, 0.5, 100.0), (60.0, 0.2, 160.0)), ["hue", "sat", "lum"])
        self.assertEqual(lc.judge((30.0, 0.1, 100.0), (200.0, 0.1, 100.0)), [])   # a grey has no hue to miss


if __name__ == "__main__":
    unittest.main()
