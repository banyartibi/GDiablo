"""What the pictures and the film share: smoke, rocks, embers, the traced layers and the words. Light is added up as it is and only toned at the end."""
import sys
from functools import lru_cache
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter, map_coordinates, zoom
sys.path.insert(0, "tools/hud")
from pictures import load, tone
RED, BLUE, GOLD = np.array([1., .20, .035]), np.array([.07, .30, 1.]), np.array([1., .62, .24])


def cloud(w, h, size, seed, octaves=6):
    """Smoke: noise of several sizes, bent by more of the same."""
    rng = np.random.default_rng(seed)
    def fbm(k):
        out = np.zeros((h, w), np.float32)
        for o in range(octaves):
            s = max(size / 2 ** o, 2); g = rng.standard_normal((int(h / s) + 5, int(w / s) + 5)).astype(np.float32)
            y, x = np.mgrid[0:h, 0:w].astype(np.float32); out += map_coordinates(g, [y / s + 1.5, x / s + 1.5], order=3, mode="nearest") * .56 ** o * (1 if o < k else 0)
        return out
    a, b, c = fbm(3), fbm(3), fbm(octaves)
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    return map_coordinates(c, [y + a * size * .35, x + b * size * .35], order=1, mode="reflect")


def ridge(w, base, high, seed, teeth=9):
    """The outline of broken rock: spires that lean, how high they stand at each place."""
    rng = np.random.default_rng(seed); x = np.linspace(0, 1, w); top = np.zeros(w)
    for k, (n, a) in enumerate(((teeth, 1.), (teeth * 3, .42), (teeth * 9, .16), (teeth * 30, .05))):
        at = np.sort(rng.random(n + 2) * 1.2 - .1); tall = rng.random(n + 2) ** 1.4; wide = (.45 + rng.random(n + 2)) * 1.1 / n; lean = rng.uniform(.35, .65, n + 2)
        one = np.max([t * np.clip(np.where(x < c, 1 - (c - x) / (l * d), 1 - (x - c) / ((1 - l) * d)), 0, 1) ** 1.25 for c, t, d, l in zip(at, tall, wide, lean)], 0); top += a * one
    return base - high * top


def layers(w, h, seed=3, ground=.80):
    """An empty place under a burning and a frozen sky: the smoke, then three rows of rock (colour times cover), far to near."""
    y, x = np.mgrid[0:h, 0:w].astype(np.float32); u, v = x / w, y / h
    s = np.clip(.5 + cloud(w, h, h * .55, seed) * .40, 0, 1.4)
    left, right = np.clip(1 - u / .60, 0, 1) ** 1.2, np.clip((u - .40) / .60, 0, 1) ** 1.2; low = np.exp(-((v - ground + .06) / .32) ** 2)
    sky = np.zeros((h, w, 3), np.float32) + np.array([.0045, .0040, .0055], np.float32)
    sky += (left * (s ** 2.4) * (.08 + .30 * low))[..., None] * RED + (right * (s ** 2.4) * (.07 + .24 * low))[..., None] * BLUE
    sky += (np.clip(s - .75, 0, 1) ** 2 * low * left)[..., None] * np.array([1., .45, .10]) * .7
    side = u[..., None]; haze = RED * np.clip(1 - 1.8 * side, 0, 1) + BLUE * np.clip(side * 1.8 - .8, 0, 1); out = [sky.astype(np.float32)]
    for i, (g, tall, k, teeth) in enumerate(((ground, .26, .070, 11), (ground + .08, .20, .024, 7), (ground + .16, .15, .0, 5))):
        top = ridge(w, g, tall, seed * 10 + i, teeth)[None, :]; inside = np.clip((v - top) * h, 0, 1)[..., None]; depth = np.clip((v - top) * 5, 0, 1)[..., None]
        rock = haze * k * (.30 + 1.1 * depth) + np.array([.0016, .0014, .0018]) + np.exp(-np.clip(v - top, 0, 1) * h / 2.)[..., None] * haze * (.05 + k)
        out.append(np.concatenate([rock * inside, inside], -1).astype(np.float32))
    return out


def land(w, h, seed=3, ground=.80):
    img, *rows = layers(w, h, seed, ground)
    for r in rows: img = img * (1 - r[..., 3:]) + r[..., :3]
    return img


def spark(img, x, y, r, col, dx=0., dy=0.):
    """A glowing grain at x, y, drawn out along its way."""
    n = max(int(np.hypot(dx, dy) / max(r, .5)), 1); R = int(r * 3.5) + 2; h, w = img.shape[:2]
    for i in range(n):
        cx, cy = x - dx * i / n, y - dy * i / n; x0, x1, y0, y1 = int(cx) - R, int(cx) + R + 1, int(cy) - R, int(cy) + R + 1
        if x1 <= 0 or y1 <= 0 or x0 >= w or y0 >= h: continue
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w), min(y1, h); gy, gx = np.mgrid[y0:y1, x0:x1]
        img[y0:y1, x0:x1] += (np.exp(-((gx - cx) ** 2 + (gy - cy) ** 2) / (2 * r * r)) * (1 - i / n) / n ** .5)[..., None] * col


def embers(img, n, seed, big=1.):
    """Embers on the burning side, pale flakes on the other."""
    rng = np.random.default_rng(seed); h, w = img.shape[:2]
    for _ in range(n):
        u, v = rng.random() ** 1.0, rng.random(); r = big * (.6 + 2.2 * rng.random() ** 5); hot = u < .5 + .10 * rng.standard_normal(); far = abs(u - .5) * 2
        c = (np.array([5., 1.3, .16]) if hot else np.array([.55, 1.15, 2.6])) * (.10 + .75 * rng.random() ** 2) * (.25 + .75 * far)
        spark(img, u * w, v * h, r, c, *(rng.uniform(-2, 5) * big, -rng.uniform(1, 8) * big))


def bloom(c, k, much=.10):
    c = np.minimum(np.maximum(c, 0), 6); small = c[::4, ::4]; out = np.zeros_like(small)
    for s, f in ((2, .45), (7, .35), (22, .20)):
        out += np.stack([gaussian_filter(small[..., i], s * k / 4 * 2) for i in range(3)], -1) * f
    big = np.stack([zoom(out[..., i], (c.shape[0] / out.shape[0], c.shape[1] / out.shape[1]), order=1) for i in range(3)], -1)
    return c + big * much


def put(img, layer, cx, cy, scale=1., light=1.):
    """A traced layer (colour times cover) with its middle at cx, cy; scaled down smoothly."""
    if abs(scale - 1) > 1e-3:
        w, h = max(int(round(layer.shape[1] * scale)), 1), max(int(round(layer.shape[0] * scale)), 1)
        layer = np.stack([np.asarray(Image.fromarray(layer[..., i]).resize((w, h), Image.LANCZOS)) for i in range(4)], -1)
    h, w = layer.shape[:2]; x0, y0 = int(round(cx - w / 2)), int(round(cy - h / 2)); H, W = img.shape[:2]
    a0, b0, a1, b1 = max(x0, 0), max(y0, 0), min(x0 + w, W), min(y0 + h, H)
    if a1 <= a0 or b1 <= b0: return
    l = layer[b0 - y0:b1 - y0, a0 - x0:a1 - x0]; img[b0:b1, a0:a1] = img[b0:b1, a0:a1] * (1 - np.clip(l[..., 3:], 0, 1)) + np.maximum(l[..., :3], 0) * light


def words(text, size, weight=600, space=0.):
    """A line of words as cover, 0..1, with some air round it."""
    f = ImageFont.truetype("godot_d1_3d/assets/fonts/Cinzel.ttf", size * 3); f.set_variation_by_axes([weight]); sp = space * size * 3
    wide = sum(f.getlength(c) + sp for c in text) - sp; im = Image.new("L", (int(wide) + 36 * 3, size * 6)); d = ImageDraw.Draw(im); x = 18 * 3
    for c in text: d.text((x, size * 4), c, 255, font=f, anchor="ls"); x += f.getlength(c) + sp
    return np.asarray(im.resize((im.width // 3, im.height // 3), Image.LANCZOS)).astype(np.float32) / 255


def line(img, text, cx, cy, size, color, weight=600, space=0., light=1., shade=.75):
    m = words(text, size, weight, space); h, w = m.shape; cy = cy - size * .33 * 0
    sh = np.clip(gaussian_filter(m, size * .16) * 1.6, 0, 1) * shade * min(light, 1); lay = np.zeros((h, w, 4), np.float32); a = m * min(light, 1)
    lay[..., :3] = np.asarray(color, np.float32) * m[..., None] * light; lay[..., 3] = 1 - (1 - a) * (1 - sh); put(img, lay, cx, cy - size * .02)


def finish(img, seed=0, grain=.010):
    c = tone(np.maximum(img, 0)); rng = np.random.default_rng(seed); g = rng.standard_normal(img.shape[:2]).astype(np.float32)[..., None]
    return (np.clip(c + g * grain * (.35 + c), 0, 1) * 255 + .5).astype(np.uint8)
