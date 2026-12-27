#!/usr/bin/env python3
"""The app's icon, drawn by code: a horned devil's head of burnt stone, embers in its cracks, lit by a fire below it. The project's own
sculpture, made of simple bodies and traced ray by ray; no picture of anybody else's is read (Rule #12).

    .venv/bin/python tools/make_app_icon.py [folder]     # default: assets/icons

Writes app_icon.png (whole), app_icon_front.png and app_icon_back.png (Android's two layers), 432 x 432 each.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 432
OVER = 2                 # drawn so much larger, then made smaller
WHOLE, SAFE = 0.90, 0.555 # of the picture; Android may cut the front layer to a circle, and the head stays inside it
MIDDLE = 0.17            # the height of the head that stands in the middle of the picture
GROUND = np.array([0.026, 0.012, 0.014])
SKIN, HORN, TOOTH, EYE, THROAT = range(5)


def noise3(p, cells, seed):
    """Smooth noise 0..1 in space, `cells` cells to a unit."""
    table = np.random.default_rng(seed).random((32, 32, 32))
    q = p * cells + 500.0
    i = np.floor(q).astype(int)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = 0.0
    for c in range(8):
        o = [(c >> k) & 1 for k in range(3)]
        w = np.prod([f[..., k] if o[k] else 1 - f[..., k] for k in range(3)], axis=0)
        out = out + w * table[(i[..., 0] + o[0]) % 32, (i[..., 1] + o[1]) % 32, (i[..., 2] + o[2]) % 32]
    return out


def clouds(p, cells, seed):
    return sum(noise3(p, cells * 2 ** k, seed + k) / 2 ** (k + 1) for k in range(3)) / 0.875


def smooth(t, a, b):
    t = np.clip((t - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ball(p, at, r):
    """An egg; the distance is near enough to walk by."""
    r = np.array(r, float) * np.ones(3)
    q = (p - np.array(at)) / r
    n = np.linalg.norm(q, axis=-1)
    return (n - 1.0) * r.min()


def limb(p, a, b, ra, rb):
    """A rounded cone from a to b."""
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    t = np.clip(((p - a) @ d) / (d @ d), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * d, axis=-1) - (ra + (rb - ra) * t)


def bow(a, b, c, d, n):
    t = np.linspace(0, 1, n)[:, None]
    a, b, c, d = map(np.array, (a, b, c, d))
    return (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d


def join(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def cut(a, b, k):
    return -join(-a, b, k)


HORNS = bow((0.20, 0.46, 0.10), (0.66, 0.50, 0.02), (0.92, 0.92, 0.10), (0.50, 1.16, 0.34), 15)
HORN_WIDE = 0.150 * (1 - np.linspace(0, 1, 15) ** 1.35) + 0.006
LIP = bow((0.0, -0.265, 0.50), (0.13, -0.275, 0.47), (0.25, -0.20, 0.36), (0.31, -0.085, 0.22), 7)


def bodies(p):
    """Distance to each kind of body, for the right half (x >= 0) of a head that is the same on both sides."""
    head = ball(p, (0, 0.14, 0.0), (0.40, 0.46, 0.40))
    head = join(head, ball(p, (0.0, -0.26, 0.16), (0.27, 0.27, 0.27)), 0.12)                    # jaw
    head = join(head, ball(p, (0.27, -0.01, 0.20), (0.13, 0.10, 0.15)), 0.07)                   # cheekbone
    head = join(head, limb(p, (0.035, 0.115, 0.43), (0.35, 0.300, 0.25), 0.070, 0.055), 0.035)  # brow, drawn down in the middle
    head = join(head, limb(p, (0.0, 0.40, 0.36), (0.0, 0.14, 0.45), 0.030, 0.040), 0.05)        # the furrow above the nose
    head = join(head, limb(p, (0.0, 0.10, 0.43), (0.0, -0.075, 0.545), 0.034, 0.062), 0.045)    # nose
    head = join(head, limb(p, (0.055, -0.085, 0.505), (0.085, -0.075, 0.475), 0.036, 0.022), 0.02)
    head = join(head, limb(p, (0.10, -0.10, 0.46), (0.27, -0.09, 0.30), 0.040, 0.030), 0.05)    # the fold beside it
    head = join(head, limb(p, (0.0, -0.44, 0.30), (0.0, -0.74, 0.46), 0.085, 0.006), 0.07)      # the chin runs out in a point
    for y, out, thick in ((-0.06, 0.62, 0.060), (-0.22, 0.52, 0.052), (-0.36, 0.40, 0.045)):    # spikes down the jaw
        head = join(head, limb(p, (out * 0.52, y, 0.06), (out, y - 0.15, 0.02), thick, 0.004), 0.035)
    head = join(head, limb(p, (0.36, 0.16, -0.02), (0.74, 0.30, -0.10), 0.090, 0.004), 0.05)    # ear
    head = cut(head, limb(p, (0.10, 0.045, 0.50), (0.25, 0.105, 0.42), 0.050, 0.055), 0.04)     # sockets
    head = cut(head, ball(p, (0.036, -0.115, 0.575), (0.022, 0.018, 0.04)), 0.01)               # nostrils
    mouth = np.min([limb(p, a, b, 0.070 - 0.009 * i, 0.070 - 0.009 * (i + 1)) for i, (a, b) in enumerate(zip(LIP, LIP[1:]))], axis=0)
    skin = cut(head, mouth, 0.03)
    throat = join(ball(p, (0, 0.14, 0.0), (0.38, 0.44, 0.37)), ball(p, (0.0, -0.26, 0.14), (0.26, 0.25, 0.25)), 0.1) + 0.012

    horn = np.min([limb(p, a, b, wa, wb) for a, b, wa, wb in zip(HORNS, HORNS[1:], HORN_WIDE, HORN_WIDE[1:])], axis=0)
    horn = horn + 0.007 * np.sin(np.linalg.norm(p - np.array([0.10, 0.62, 0.1]), axis=-1) * 64)
    horn = np.minimum(horn, limb(p, (0.075, 0.47, 0.30), (0.115, 0.72, 0.42), 0.046, 0.003))     # two small ones on the brow

    up = [((0.040, 0.075), 0.017), ((0.150, 0.165), 0.032), ((0.215, 0.085), 0.018), ((0.265, 0.065), 0.014)]
    low = [((0.022, 0.060), 0.014), ((0.095, 0.115), 0.022), ((0.185, 0.080), 0.016), ((0.240, 0.060), 0.013)]
    teeth = []
    for rows, way in ((up, -1), (low, 1)):
        for (x, long), thick in rows:
            k = int(np.argmin(np.abs(LIP[:, 0] - x)))
            y, z = np.interp(x, LIP[:, 0], LIP[:, 1]), np.interp(x, LIP[:, 0], LIP[:, 2])
            foot = (x, y - way * 0.062, z - 0.022)
            teeth.append(limb(p, foot, (x * 1.02, foot[1] + way * long, z + 0.012), thick, 0.002))
    eye = ball(p, (0.172, 0.072, 0.352), (0.064, 0.040, 0.050))
    return np.stack([skin, horn, np.min(teeth, axis=0), eye, throat])


def half(p):
    return np.concatenate([np.abs(p[..., :1]), p[..., 1:]], -1)


def nearest(p):
    return bodies(half(p)).min(0)


def trace(scale):
    """The head seen from the front: what each point of the picture hits, where, and which way it faces."""
    n = SIZE * OVER
    line = (np.arange(n) + 0.5) / n * 2 - 1
    x, y = np.meshgrid(line[n // 2:] / scale, -line / scale + MIDDLE)       # the right half; the left is its mirror
    origin = np.stack([x, y, np.full(x.shape, 1.0)], -1).reshape(-1, 3)
    at = np.zeros(len(origin))
    open_ = np.arange(len(origin))[(np.abs(origin[:, 0]) < 0.98) & (np.abs(origin[:, 1] - 0.21) < 1.02)]
    hit = np.zeros(len(origin), bool)
    near = np.full(len(origin), 9.0)
    for _ in range(64):
        p = origin[open_] - at[open_, None] * np.array([0, 0, 1.0])
        d = nearest(p)
        near[open_] = np.minimum(near[open_], d)
        at[open_] += np.clip(d * 0.85, 0.0015, None)
        done = d < 0.0015
        hit[open_[done]] = True
        open_ = open_[~done & (at[open_] < 1.6)]
        if len(open_) == 0:
            break
    p = origin - at[:, None] * np.array([0, 0, 1.0])
    kind, normal, dark = np.zeros(len(p), int), np.zeros_like(p), np.ones(len(p))
    q = p[hit]
    kind[hit] = bodies(half(q)).argmin(0)
    e = 0.0025
    g = np.stack([nearest(q + e * a) - nearest(q - e * a) for a in np.eye(3)], -1)
    g /= np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9)
    normal[hit] = g
    for step in (0.03, 0.08, 0.17):                                         # what stands round it keeps the light away
        dark[hit] *= np.clip(0.30 + 0.70 * nearest(q + g * step) / step, 0, 1)
    shape = (n, n // 2)

    def both(a, turn=False):
        a = a.reshape(shape + a.shape[1:])
        m = a[:, ::-1].copy()
        if turn:
            m[..., 0] *= -1
        return np.concatenate([m, a], 1)

    return both(hit), both(kind), both(p, True), both(normal, True), both(dark), both(near)


def lit(normal, towards, colour, wrap=0.0):
    towards = np.array(towards, float)
    towards /= np.linalg.norm(towards)
    return np.clip((normal @ towards + wrap) / (1 + wrap), 0, 1)[..., None] * np.array(colour)


def shine(normal, towards, sharp):
    half_way = np.array(towards, float) / np.linalg.norm(towards) + np.array([0, 0, 1.0])
    half_way /= np.linalg.norm(half_way)
    return np.clip(normal @ half_way, 0, 1)[..., None] ** sharp


def soften(a, radius):
    """A glow: the picture spread out, several times a running mean."""
    r = max(int(radius), 1)
    for _ in range(3):
        for axis in (0, 1):
            pad = [(r + 1, r) if k == axis else (0, 0) for k in range(a.ndim)]
            s = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis)
            a = (np.take(s, range(2 * r + 1, s.shape[axis]), axis) - np.take(s, range(0, s.shape[axis] - 2 * r - 1), axis)) / (2 * r + 1)
    return a


def head(scale):
    """Colour and cover of the head, with the light it gives off."""
    hit, kind, p, normal, dark, near = trace(scale)
    paint = np.zeros(p.shape)
    grain = np.zeros(hit.shape)
    grain[hit] = clouds(p[hit], 9.0, 3)
    # rough stone: the light sees the grain's slopes
    e, solid = 0.006, p[hit]
    slope = np.stack([clouds(solid + e * a, 15.0, 29) - clouds(solid - e * a, 15.0, 29) for a in np.eye(3)], -1) / (2 * e)
    soft = np.where(kind[hit] == SKIN, 0.060, np.where(kind[hit] == HORN, 0.022, 0.0))
    bent = normal[hit] - slope * soft[:, None]
    normal = normal.copy()
    normal[hit] = bent / np.linalg.norm(bent, axis=-1, keepdims=True)
    skin = np.array([0.150, 0.118, 0.122]) * (0.45 + 1.1 * grain)[..., None]
    horn = np.array([0.40, 0.34, 0.27]) * (0.6 + 0.8 * grain)[..., None] * (0.55 + 1.0 * smooth(p[..., 1], 0.45, 1.1))[..., None]
    paint = np.where((kind == SKIN)[..., None], skin, paint)
    paint = np.where((kind == HORN)[..., None], horn, paint)
    paint = np.where((kind == TOOTH)[..., None], np.array([0.86, 0.72, 0.50]), paint)

    fire, side = (0.0, -0.80, 0.75), (-0.75, 0.55, 0.35)
    fall = (0.40 + 0.75 * smooth(-p[..., 1], -1.1, 0.5))[..., None]
    light = lit(normal, fire, (4.6, 1.75, 0.50), 0.10) * fall + lit(normal, side, (1.10, 1.00, 1.15)) + lit(normal, (0.9, 0.35, -0.10), (2.6, 0.75, 0.20))
    colour = paint * (light + np.array([0.12, 0.09, 0.11])) * dark[..., None]
    wet = np.where(kind == HORN, 0.35, np.where(kind == TOOTH, 0.8, 0.55))[..., None] * dark[..., None]
    colour += wet * (shine(normal, fire, 26) * np.array([1.0, 0.45, 0.14]) * 0.50 + shine(normal, side, 34) * np.array([0.80, 0.80, 1.0]) * 0.22)

    # what burns by itself: the eyes, the throat, and cracks in the skin
    vein = np.zeros(hit.shape)
    vein[hit] = 1 - np.abs(clouds(p[hit] + 7.0, 4.2, 17) * 2 - 1) * 7.5
    crack = np.clip(vein, 0, 1) * (kind == SKIN) * hit * (0.35 + 0.65 * smooth(np.abs(p[..., 0]) + 0.35 * p[..., 1], 0.10, 0.34))
    own = crack[..., None] ** 1.5 * np.array([1.0, 0.27, 0.03]) * 1.5
    ax, ay = np.abs(p[..., 0]) - 0.165, p[..., 1] - 0.066
    slit = np.exp(-(ax / 0.011) ** 2 - (ay / 0.050) ** 2)
    iris = np.exp(-(ax / 0.060) ** 2 - (ay / 0.045) ** 2)
    eye = np.array([1.0, 0.42, 0.06]) * (0.8 + 2.2 * iris)[..., None] * (1 - 0.92 * slit)[..., None]
    own = np.where((kind == EYE)[..., None], eye, own)
    deep = np.exp(-(p[..., 0] / 0.20) ** 2) * (0.55 + 0.8 * grain)
    own = np.where((kind == THROAT)[..., None], deep[..., None] * np.array([1.0, 0.30, 0.04]), own)
    colour = np.where(((kind == EYE) | (kind == THROAT))[..., None], own, colour + own)
    colour = np.where(hit[..., None], colour, 0.0)
    own = np.where(hit[..., None], own, 0.0)

    wide = SIZE * OVER * scale
    glow = soften(own, wide * 0.012) * 0.7 + soften(own, wide * 0.045) * 0.9
    rim = np.exp(-np.clip(near, 0, None) * 11.0) * ~hit
    air = rim[..., None] * np.array([0.42, 0.10, 0.02]) * 0.5
    colour = 1 - np.exp(-1.45 * (colour + glow + air))                      # bright places run into yellow, not into white
    cover = np.where(hit, 1.0, np.clip(rim * 0.55 + glow.max(-1), 0, 1))
    return np.clip(colour ** (1 / 1.22), 0, 1), cover


def ground():
    line = (np.arange(SIZE * OVER) + 0.5) / (SIZE * OVER) * 2 - 1
    x, y = np.meshgrid(line, line)
    smoke = clouds(np.stack([x, y, 0 * x], -1), 1.6, 5)
    glow = np.exp(-(x * 0.9) ** 2 - ((y - 1.0) * 1.1) ** 2) * (0.35 + 1.1 * smoke)
    return np.clip(GROUND + glow[..., None] * np.array([0.46, 0.125, 0.025]), 0, 1)


def picture(rgb, cover=None):
    if cover is None:
        return Image.fromarray((rgb * 255 + 0.5).astype(np.uint8), "RGB").resize((SIZE, SIZE), Image.LANCZOS)
    # made smaller with the colour weighted by the cover, else the edges take on the colour of nothing
    parts = np.concatenate([rgb * cover[..., None], cover[..., None]], -1).reshape(SIZE, OVER, SIZE, OVER, 4).mean((1, 3))
    rgb = parts[..., :3] / np.maximum(parts[..., 3:], 1e-4)
    return Image.fromarray((np.concatenate([np.clip(rgb, 0, 1), parts[..., 3:]], -1) * 255 + 0.5).astype(np.uint8), "RGBA")


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "assets/icons"
    back = ground()
    rgb, cover = head(WHOLE)
    picture(back + (rgb - back) * cover[..., None]).save(out / "app_icon.png", optimize=True)
    picture(*head(SAFE)).save(out / "app_icon_front.png", optimize=True)
    picture(back).save(out / "app_icon_back.png", optimize=True)


if __name__ == "__main__":
    main()
