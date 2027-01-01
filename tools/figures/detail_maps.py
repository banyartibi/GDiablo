"""Tileable micro-surface detail atlas for the Definitive figures (item 65, texture phase): one 512px tile per surface
pattern of sculpt.PATTERN (tile id = pattern id), packed R=height, G=roughness variation, B=albedo micro (128 neutral),
A=cavity (255 open). Everything is synthesized here from seeded noise, so it is the project's own art (Rule #12) and
bit-deterministic. All features use integer counts per tile, so every tile wraps seamlessly.

  .venv/bin/python tools/figures/detail_maps.py [out.png]     # default: godot_d1_3d/assets/figures/detail_atlas.png
"""
import os
import sys

import numpy as np
from PIL import Image

TILE, GRID = 512, 4
NAMES = ['skin', 'metal', 'cloth', 'leather', 'mail', 'hair', 'bone', 'fur', 'scales', 'rock', 'wood', 'plain',
         'helm', 'quiver', 'scabbard', 'hood']


def lattice(seed, px, cells):
    """Tileable value noise in 0..1: random lattice of `cells` per tile, smooth-interpolated."""
    rng = np.random.default_rng(seed)
    g = rng.random((cells, cells))
    ax = np.arange(px) / px * cells
    i0, fx = ax.astype(int) % cells, ax % 1
    fx = fx * fx * (3 - 2 * fx)
    return (g[i0][:, i0] * np.outer(1 - fx, 1 - fx) + g[(i0 + 1) % cells][:, i0] * np.outer(fx, 1 - fx)
            + g[i0][:, (i0 + 1) % cells] * np.outer(1 - fx, fx) + g[(i0 + 1) % cells][:, (i0 + 1) % cells] * np.outer(fx, fx))


def fbm(seed, px, base=4, octaves=5):
    a, amp, total = np.zeros((px, px)), .5, 0.0
    for o in range(octaves):
        a += lattice(seed + o * 131, px, base * 2 ** o) * amp
        total += amp
        amp *= .5
    return a / total


def grain(seed, px, sx, sy):
    """Directional streaks: stretched lattice, tileable when sx/sy are integers."""
    rng = np.random.default_rng(seed)
    gx, gy = max(int(sx), 1), max(int(sy), 1)
    g = rng.random((gy + 1, gx + 1))
    g[-1, :] = g[0, :]
    g[:, -1] = g[:, 0]
    yy, xx = np.linspace(0, gy, px), np.linspace(0, gx, px)
    i0, fx = xx.astype(int) % gx, xx % 1
    j0, fy = yy.astype(int) % gy, yy % 1
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    return (g[j0][:, i0] * np.outer(1 - fy, 1 - fx) + g[j0][:, i0 + 1] * np.outer(1 - fy, fx)
            + g[j0 + 1][:, i0] * np.outer(fy, 1 - fx) + g[j0 + 1][:, i0 + 1] * np.outer(fy, fx))


def dots(seed, px, n, r0, r1):
    """Soft dots on a wrapped grid: n cells per tile, radius r0..r1 px."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:px, 0:px]
    out = np.zeros((px, px))
    cell = px / n
    for i in range(n):
        for j in range(n):
            cx, cy = (i + .5 + (rng.random() - .5) * .8) * cell, (j + .5 + (rng.random() - .5) * .8) * cell
            r = r0 + rng.random() * (r1 - r0)
            dx = np.minimum(np.abs(xx - cx), px - np.abs(xx - cx))
            dy = np.minimum(np.abs(yy - cy), px - np.abs(yy - cy))
            d = np.sqrt(dx * dx + dy * dy) / r
            out = np.maximum(out, np.clip(1 - d, 0, 1) ** 2)
    return out


def finish(h, rough, alb, cav):
    h = np.clip(h, 0, 1)

    def b(x):
        x = np.asarray(x, float)
        return np.full_like(h, x.item()) if x.ndim == 0 else np.clip(x, 0, 1)

    return (np.stack([h, b(rough), b(alb), b(cav)], -1) * 255).astype(np.uint8)


def t_skin(s):
    pores = dots(s, TILE, 90, 1.5, 3.0)
    blotch = fbm(s + 7, TILE, 4, 4)
    h = .55 + (blotch - .5) * .25 - pores * .30
    return finish(h, .55 + (blotch - .5) * .2 + pores * .1, .5 + (blotch - .5) * .10, 1 - pores * .45)


def t_metal(s):
    brush = grain(s, TILE, 6, 220)
    dents = fbm(s + 3, TILE, 6, 4)
    h = .55 + (dents - .5) * .35 + (brush - .5) * .18
    return finish(h, .38 + (dents - .5) * .25 + (brush - .5) * .12, .5 + (dents - .5) * .06, .85 + dents * .15)


def t_cloth(s):
    yy, xx = np.mgrid[0:TILE, 0:TILE] / TILE * 2 * np.pi
    weave = np.sin(xx * 64) * np.sin(yy * 64) * .5 + .5
    wrinkle = fbm(s + 5, TILE, 5, 4)
    fray = grain(s + 9, TILE, 160, 12) * grain(s + 10, TILE, 12, 160)
    h = weave * .45 + wrinkle * .45 + fray * .10
    return finish(h, .85 + (wrinkle - .5) * .15, .5 + (wrinkle - .5) * .08, .6 + weave * .25 + wrinkle * .15)


def t_leather(s):
    crease = 1 - np.abs(fbm(s + 2, TILE, 8, 4) * 2 - 1)
    pores = dots(s + 4, TILE, 110, 1.0, 2.2)
    base = fbm(s + 6, TILE, 4, 4)
    h = .55 + (base - .5) * .3 - crease * .18 - pores * .12
    return finish(h, .70 + crease * .15 + (base - .5) * .15, .5 + (base - .5) * .09, .8 - crease * .2)


def t_mail(s):
    yy, xx = np.mgrid[0:TILE, 0:TILE].astype(float)
    n, cell = 16, TILE / 16
    rings = np.zeros((TILE, TILE))
    for i in range(n):
        for j in range(n):
            cx = (i + .5 + (.5 if j % 2 else 0)) % n * cell
            cy = (j + .5) * cell
            dx = np.minimum(np.abs(xx - cx), TILE - np.abs(xx - cx))
            dy = np.minimum(np.abs(yy - cy), TILE - np.abs(yy - cy))
            rings = np.maximum(rings, np.clip(1 - np.abs(np.sqrt(dx * dx + dy * dy) - cell * .30) / (cell * .14), 0, 1))
    shade = fbm(s + 1, TILE, 8, 3)
    h = .35 + rings * .5 + (shade - .5) * .15
    return finish(h, .45 - rings * .12 + (shade - .5) * .1, .5 + (rings - .5) * .08, .55 + rings * .35)


def t_hair(s):
    flow = grain(s, TILE, 10, 200)
    clump = fbm(s + 4, TILE, 6, 3)
    h = .5 + (flow - .5) * .35 + (clump - .5) * .25
    return finish(h, .60 + (flow - .5) * .15, .5 + (flow - .5) * .12, .75 + clump * .2)


def t_bone(s):
    pits = dots(s + 2, TILE, 40, 2.0, 5.0)
    lines = grain(s + 5, TILE, 4, 90)
    base = fbm(s, TILE, 4, 3)
    h = .60 + (base - .5) * .18 + (lines - .5) * .08 - pits * .25
    return finish(h, .50 + pits * .15, .5 + (base - .5) * .06, .85 - pits * .3)


def t_fur(s):
    streak = grain(s, TILE, 14, 260)
    clump = fbm(s + 3, TILE, 7, 4)
    h = .5 + (streak - .5) * .4 + (clump - .5) * .3
    return finish(h, .90, .5 + (streak - .5) * .16 + (clump - .5) * .08, .55 + clump * .3)


def t_scales(s):
    yy, xx = np.mgrid[0:TILE, 0:TILE].astype(float)
    n, cell = 16, TILE / 16
    sc = np.zeros((TILE, TILE))
    for j in range(n):
        cy = (j + .5) * cell
        for i in range(n):
            cx = (i + .5 + (.5 if j % 2 else 0)) % n * cell
            dx = np.minimum(np.abs(xx - cx), TILE - np.abs(xx - cx))
            dys = yy - cy
            dys = np.where(dys > TILE / 2, dys - TILE, np.where(dys < -TILE / 2, dys + TILE, dys))
            arc = np.clip(1 - np.abs(np.sqrt(dx * dx + dys * dys) - cell * .34) / (cell * .20), 0, 1)
            sc = np.maximum(sc, arc * np.clip(.5 - dys / cell, .15, 1))
    h = .4 + sc * .5
    return finish(h, .55 - sc * .1, .5 + (sc - .5) * .07, .5 + sc * .4)


def t_rock(s):
    rugged = fbm(s, TILE, 5, 5)
    crack = 1 - np.abs(fbm(s + 8, TILE, 6, 4) * 2 - 1)
    h = rugged * .8 - crack * .25 + .1
    return finish(h, .95, .5 + (rugged - .5) * .14, .5 + rugged * .35 - crack * .2)


def t_wood(s):
    grainy = grain(s, TILE, 5, 110)
    bands = np.sin(np.mgrid[0:TILE, 0:TILE][1] / TILE * 2 * np.pi * 9 + grainy * 4) * .5 + .5
    h = .55 + (grainy - .5) * .3 + (bands - .5) * .12
    return finish(h, .80 + (bands - .5) * .1, .5 + (grainy - .5) * .10, .7 + bands * .2)


def t_plain(s):
    return finish(np.full((TILE, TILE), .5), np.full((TILE, TILE), .5), np.full((TILE, TILE), .5), np.ones((TILE, TILE)))


def t_helm(s):
    brush = grain(s + 40, TILE, 200, 8)
    dents = fbm(s + 43, TILE, 6, 4)
    yy = np.mgrid[0:TILE, 0:TILE][0] / TILE * 2 * np.pi
    engrave = np.clip(np.sin(yy * 24) * 2, 0, 1) * np.clip(np.sin(yy * 6 + 1) * 2, 0, 1)
    h = .55 + (dents - .5) * .3 + (brush - .5) * .12 - engrave * .15
    return finish(h, .30 + (dents - .5) * .2 + engrave * .2, .5 + (dents - .5) * .05, .85 + dents * .15 - engrave * .2)


def t_quiver(s):
    base = t_leather(s + 60).astype(float) / 255
    yy = np.mgrid[0:TILE, 0:TILE][0] / TILE * 2 * np.pi
    stitch = (np.sin(yy * 48) > .55).astype(float) * (np.sin(yy * 4) > -.2).astype(float)
    base[..., 0] = np.clip(base[..., 0] - stitch * .2, 0, 1)
    base[..., 3] = np.clip(base[..., 3] - stitch * .3, 0, 1)
    return (base * 255).astype(np.uint8)


def t_scabbard(s):
    base = t_leather(s + 80).astype(float) / 255
    yy = np.mgrid[0:TILE, 0:TILE][0] / TILE * 2 * np.pi
    bands = (np.sin(yy * 6) > .6).astype(float)
    base[..., 0] = np.clip(base[..., 0] + bands * .15, 0, 1)
    base[..., 1] = np.clip(base[..., 1] - bands * .3, 0, 1)
    return (base * 255).astype(np.uint8)


def t_hood(s):
    yy, xx = np.mgrid[0:TILE, 0:TILE] / TILE * 2 * np.pi
    weave = np.sin(xx * 48) * np.sin(yy * 48) * .5 + .5
    wrinkle = fbm(s + 12, TILE, 5, 4)
    h = weave * .4 + wrinkle * .5 + .05
    return finish(h, .88 + (wrinkle - .5) * .12, .5 + (wrinkle - .5) * .07, .6 + weave * .2 + wrinkle * .2)


TILES = [t_skin, t_metal, t_cloth, t_leather, t_mail, t_hair, t_bone, t_fur, t_scales, t_rock, t_wood, t_plain,
         t_helm, t_quiver, t_scabbard, t_hood]


def main():
    repo = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(repo, 'godot_d1_3d', 'assets', 'figures', 'detail_atlas.png')
    atlas = np.zeros((TILE * GRID, TILE * GRID, 4), np.uint8)
    for i, (fn, name) in enumerate(zip(TILES, NAMES)):
        t = fn(1000 + i * 77).astype(float) / 255
        if i != 11:   # plain stays neutral; the rest gets presence
            t[..., 0] = .5 + (t[..., 0] - .5) * 1.6
            t[..., 2] = .5 + (t[..., 2] - .5) * 2.0
            t[..., 3] = 1 - (1 - t[..., 3]) * 1.4
        t = (np.clip(t, 0, 1) * 255).astype(np.uint8)
        r, c = i // GRID, i % GRID
        atlas[r * TILE:(r + 1) * TILE, c * TILE:(c + 1) * TILE] = t
        ti = t.astype(int)
        seam = max(np.abs(ti[:, 0] - ti[:, -1]).max(), np.abs(ti[0, :] - ti[-1, :]).max())
        inner = max(np.abs(ti[:, 100] - ti[:, 101]).max(), np.abs(ti[100, :] - ti[101, :]).max())
        print('%-8s seam %3d vs interior %3d %s' % (name, seam, inner, 'SEAM!' if seam > inner * 2 + 8 else 'ok'))
    os.makedirs(os.path.dirname(out), exist_ok=True)
    Image.fromarray(atlas).save(out)
    print(out)


if __name__ == '__main__':
    main()

