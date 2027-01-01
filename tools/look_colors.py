#!/usr/bin/env python3
"""Colours of the same places in the Legacy and the Definitive look (plan item 92).

scripts/look_pairs.sh shoots every place in both looks and writes the screen points of its floor, walls and liquid.
This prints, per place and surface, the median colour of both looks as hue (degrees), saturation (0..1) and
brightness (0..255), and whether Definitive is within the targets of the design:

  hue within 15 degrees (only where Legacy's saturation is above 0.15), saturation within 0.10, brightness within 25 %

  look_colors.py <dir with *_legacy.png, *_definitive.png, *.json>
"""
import colorsys
import json
import pathlib
import sys

import numpy as np
from PIL import Image

PATCH = 4  # half the side of the square read round a point, in pixels
HUE_MAX = 15.0
HUE_FROM_SAT = 0.15
SAT_MAX = 0.10
LUM_MAX = 0.25


def sample(img: np.ndarray, points: list) -> np.ndarray | None:
    """The median over the points of the mean colour round each; points off the picture do not count."""
    h, w = img.shape[:2]
    means = []
    for x, y in points:
        x, y = int(round(x)), int(round(y))
        if x < PATCH or y < PATCH or x >= w - PATCH or y >= h - PATCH:
            continue
        means.append(img[y - PATCH:y + PATCH + 1, x - PATCH:x + PATCH + 1, :3].reshape(-1, 3).mean(axis=0))
    return np.median(np.array(means), axis=0) if means else None


def drawn(legacy: np.ndarray, points: list) -> list:
    """The points where Legacy has a picture: it draws only what is near the hero, the rest is pure black."""
    return [p for p in points if (c := sample(legacy, [p])) is not None and c.max() > 1.0]


def describe(rgb: np.ndarray) -> tuple[float, float, float]:
    r, g, b = (float(c) for c in rgb)
    hue, sat, _ = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
    return hue * 360.0, sat, 0.2126 * r + 0.7152 * g + 0.0722 * b


def judge(legacy: tuple, definitive: tuple) -> list[str]:
    """What is outside the targets: any of "hue", "sat", "lum"."""
    out = []
    turn = abs(legacy[0] - definitive[0]) % 360.0
    if legacy[1] > HUE_FROM_SAT and min(turn, 360.0 - turn) > HUE_MAX:
        out.append("hue")
    if abs(legacy[1] - definitive[1]) > SAT_MAX:
        out.append("sat")
    if abs(legacy[2] - definitive[2]) > LUM_MAX * max(legacy[2], 1.0):
        out.append("lum")
    return out


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    folder = pathlib.Path(sys.argv[1])
    print(f"{'place':<11}{'surface':<9}{'n':>4}  {'legacy rgb':<13}{'hue':>4}{'sat':>6}{'lum':>5}   "
          f"{'definitive rgb':<13}{'hue':>4}{'sat':>6}{'lum':>5}  outside")
    for meta in sorted(folder.glob("*.json")):
        place = meta.stem
        info = json.loads(meta.read_text())
        pics = {}
        for look in ("legacy", "definitive"):
            with Image.open(folder / f"{place}_{look}.png") as im:
                pics[look] = np.asarray(im.convert("RGB"), dtype=np.float64)
        for surface, points in info["surfaces"].items():
            points = drawn(pics["legacy"], points)
            a, b = sample(pics["legacy"], points), sample(pics["definitive"], points)
            if a is None or b is None:
                print(f"{place:<11}{surface:<9}   0")
                continue
            la, lb = describe(a), describe(b)
            cells = [f"{'%d,%d,%d' % tuple(c):<13}{d[0]:>4.0f}{d[1]:>6.2f}{d[2]:>5.0f}" for c, d in ((a, la), (b, lb))]
            print(f"{place:<11}{surface:<9}{len(points):>4}  {cells[0]}   {cells[1]}  {' '.join(judge(la, lb)) or 'ok'}")
        print(f"{place:<11}gpu ms    {info.get('gpu_ms', 0):.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
