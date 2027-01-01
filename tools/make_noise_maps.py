#!/usr/bin/env python3
"""The noise of the Definitive materials, worked out once and kept as pictures (plan item 88).

On a phone the materials read their value noise, fbm and Voronoi cells from these pictures instead of working them out
in every pixel (shaders/remake/remake_noise.gdshaderinc, Mobile renderer only). Same formulas as there, other random
numbers; every picture repeats without a seam. Run with the repo venv; the result is in git.

  value.png  256 x 256    grey   one random number per texel (the corners vnoise() mixes)
  field.png  1024 x 1024  R fbm (4 octaves), G the tilt of a cell's stone (0.5 = flat)      32 units
  cells.png  1024 x 1024  R distance to the nearest site / 1.2, G to the cell's edge, B the cell's hash   32 units
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

UNITS = 32
SIZE = 1024
OUT = Path(__file__).resolve().parent.parent / "assets" / "textures" / "remake"


def octave(rng, period, xs, ys):
    grid = rng.random((period, period))
    xi, yi = np.floor(xs).astype(int), np.floor(ys).astype(int)
    fx, fy = xs - xi, ys - yi
    ux, uy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    at = lambda dx, dy: grid[(yi + dy) % period, (xi + dx) % period]
    return (at(0, 0) * (1 - ux) + at(1, 0) * ux) * (1 - uy) + (at(0, 1) * (1 - ux) + at(1, 1) * ux) * uy


def main():
    rng = np.random.default_rng(1996)
    c = (np.arange(SIZE) + 0.5) * UNITS / SIZE
    x, y = np.meshgrid(c, c)
    fbm = sum(0.5 ** (k + 1) * octave(rng, UNITS * 2**k, x * 2**k, y * 2**k) for k in range(4))

    sites = 0.15 + 0.7 * rng.random((UNITS, UNITS, 2))
    ident = rng.random((UNITS, UNITS))
    tilt = rng.random((UNITS, UNITS, 2)) - 0.5
    n_x, n_y = np.floor(x).astype(int), np.floor(y).astype(int)
    d1 = np.full(x.shape, 8.0)
    d2 = np.full(x.shape, 8.0)
    near_id = np.zeros(x.shape)
    lean = np.zeros(x.shape)
    for j in (-1, 0, 1):
        for i in (-1, 0, 1):
            cy, cx = (n_y + j) % UNITS, (n_x + i) % UNITS
            rx = n_x + i + sites[cy, cx, 0] - x
            ry = n_y + j + sites[cy, cx, 1] - y
            d = np.hypot(rx, ry)
            first = d < d1
            d2 = np.where(first, d1, np.minimum(d2, d))
            near_id = np.where(first, ident[cy, cx], near_id)
            lean = np.where(first, rx * tilt[cy, cx, 0] + ry * tilt[cy, cx, 1], lean)
            d1 = np.where(first, d, d1)

    byte = lambda v: np.rint(np.clip(v, 0, 1) * 255).astype(np.uint8)
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(byte(rng.random((256, 256)))).save(OUT / "value.png", optimize=True)
    Image.fromarray(np.dstack([byte(fbm), byte(lean + 0.5), byte(fbm * 0)])).save(OUT / "field.png", optimize=True)
    Image.fromarray(np.dstack([byte(d1 / 1.2), byte(d2 - d1), byte(near_id)])).save(OUT / "cells.png", optimize=True)
    print(f"fbm {fbm.min():.3f}..{fbm.max():.3f} mean {fbm.mean():.3f}, d1 max {d1.max():.3f}, edge max {(d2 - d1).max():.3f}, lean {lean.min():.3f}..{lean.max():.3f}")


if __name__ == "__main__":
    sys.exit(main())
