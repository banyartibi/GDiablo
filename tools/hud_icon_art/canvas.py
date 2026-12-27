"""Tiny supersampled vector canvas. Coordinates are in 'units': 100 units = one cell / one tile width."""
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 3  # supersample factor
OUTLINE = (22, 15, 13, 255)


def rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def shade(c, f):
    """f>0 lighten toward white, f<0 darken toward black."""
    if f >= 0:
        return tuple(int(c[i] + (255 - c[i]) * f) for i in range(3)) + (c[3] if len(c) > 3 else 255,)
    return tuple(int(c[i] * (1 + f)) for i in range(3)) + (c[3] if len(c) > 3 else 255,)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(4))


def catmull(pts, closed=True, n=10):
    """Smooth curve through points."""
    out = []
    P = list(pts)
    m = len(P)
    rng = range(m) if closed else range(m - 1)
    for i in rng:
        p0 = P[(i - 1) % m] if closed or i > 0 else P[i]
        p1 = P[i]
        p2 = P[(i + 1) % m]
        p3 = P[(i + 2) % m] if closed or i + 2 < m else P[(i + 1) % m]
        for j in range(n):
            t = j / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t +
                                    (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 +
                                    (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in (0, 1)))
    if not closed:
        out.append(P[-1])
    return out


def arc_pts(cx, cy, rx, ry, a0, a1, n=24):
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def ellipse_pts(cx, cy, rx, ry, n=40):
    return arc_pts(cx, cy, rx, ry, 0, 360, n)[:-1]


def rot(pts, cx, cy, deg):
    a = math.radians(deg)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca) for x, y in pts]


class Cv:
    def __init__(self, w=1.0, h=1.0, cell=112):
        self.cell = cell
        self.k = cell * S / 100.0
        self.size = (int(round(w * cell * S)), int(round(h * cell * S)))
        self.im = Image.new('RGBA', self.size, (0, 0, 0, 0))
        self.out_size = (int(round(w * cell)), int(round(h * cell)))
        self.tilt = 0.0  # degrees; >0 turns the drawing clockwise about the canvas centre (unique weapons lie diagonal)
        self.scale = 1.0  # shrinks the drawing about the canvas centre (used with tilt)

    def px(self, p):
        x, y = p
        if self.tilt or self.scale != 1.0:
            cx, cy = self.size[0] / self.k / 2, self.size[1] / self.k / 2
            a = math.radians(self.tilt)
            dx, dy = (x - cx) * self.scale, (y - cy) * self.scale
            x, y = cx + dx * math.cos(a) - dy * math.sin(a), cy + dx * math.sin(a) + dy * math.cos(a)
        return (x * self.k, y * self.k)

    # ---- fills
    def _grad(self, bbox, c1, c2, ang):
        x0, y0, x1, y1 = [int(v) for v in bbox]
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1 + 1, self.size[0]), min(y1 + 1, self.size[1])
        w, h = max(x1 - x0, 1), max(y1 - y0, 1)
        yy, xx = np.mgrid[0:h, 0:w]
        a = math.radians(ang)
        dx, dy = math.cos(a), math.sin(a)
        t = (xx * dx + yy * dy)
        t = (t - t.min()) / max(t.max() - t.min(), 1e-6)
        arr = np.zeros((h, w, 4), np.float32)
        for i in range(4):
            arr[..., i] = c1[i] + (c2[i] - c1[i]) * t
        return Image.fromarray(arr.astype(np.uint8), 'RGBA'), (x0, y0)

    def poly(self, pts, c1, c2=None, ol=OUTLINE, olw=2.4, ang=90):
        P = [self.px(p) for p in pts]
        if c2 is None:
            c2 = c1
        mask = Image.new('L', self.size, 0)
        ImageDraw.Draw(mask).polygon(P, fill=255)
        xs = [p[0] for p in P]
        ys = [p[1] for p in P]
        g, org = self._grad((min(xs), min(ys), max(xs), max(ys)), c1, c2, ang)
        layer = Image.new('RGBA', self.size, (0, 0, 0, 0))
        layer.paste(g, org)
        layer.putalpha(Image.composite(layer.split()[3], Image.new('L', self.size, 0), mask))
        self.im.alpha_composite(layer)
        if ol:
            ImageDraw.Draw(self.im).line(P + [P[0]], fill=ol, width=max(int(olw * self.k), 1), joint='curve')
        return self

    def ellipse(self, cx, cy, rx, ry, c1, c2=None, ol=OUTLINE, olw=2.4, ang=90):
        return self.poly(ellipse_pts(cx, cy, rx, ry, 48), c1, c2, ol, olw, ang)

    def rect(self, x0, y0, x1, y1, c1, c2=None, ol=OUTLINE, olw=2.4, ang=90):
        return self.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], c1, c2, ol, olw, ang)

    def line(self, pts, color, w=3.0):
        P = [self.px(p) for p in pts]
        d = ImageDraw.Draw(self.im)
        d.line(P, fill=color, width=max(int(w * self.k), 1), joint='curve')
        r = w * self.k / 2
        for p in (P[0], P[-1]):
            d.ellipse((p[0] - r, p[1] - r, p[0] + r, p[1] + r), fill=color)
        return self

    def stroke(self, pts, color, w=3.0, ol=OUTLINE, olw=1.6):
        """Outlined polyline."""
        if ol:
            self.line(pts, ol, w + 2 * olw)
        return self.line(pts, color, w)

    def glow(self, cx, cy, r, color, a=0.8, power=2.0):
        """Additive-ish radial glow."""
        (cx, cy), r = [v / self.k for v in self.px((cx, cy))], r * self.scale
        x0, y0 = int((cx - r) * self.k), int((cy - r) * self.k)
        x1, y1 = int((cx + r) * self.k), int((cy + r) * self.k)
        x0c, y0c = max(x0, 0), max(y0, 0)
        x1c, y1c = min(x1, self.size[0]), min(y1, self.size[1])
        if x1c <= x0c or y1c <= y0c:
            return self
        yy, xx = np.mgrid[y0c:y1c, x0c:x1c]
        d = np.sqrt((xx - cx * self.k) ** 2 + (yy - cy * self.k) ** 2) / (r * self.k)
        al = np.clip(1 - d, 0, 1) ** power * a
        arr = np.zeros((y1c - y0c, x1c - x0c, 4), np.float32)
        arr[..., 0], arr[..., 1], arr[..., 2] = color[0], color[1], color[2]
        arr[..., 3] = al * 255
        self.im.alpha_composite(Image.fromarray(arr.astype(np.uint8), 'RGBA'), (x0c, y0c))
        return self

    def dot(self, cx, cy, r, color, ol=None):
        d = ImageDraw.Draw(self.im)
        k = self.k
        (cx, cy), r = [v / k for v in self.px((cx, cy))], r * self.scale
        d.ellipse(((cx - r) * k, (cy - r) * k, (cx + r) * k, (cy + r) * k), fill=color, outline=ol,
                  width=max(int(1.6 * k), 1) if ol else 0)
        return self

    # ---- finish
    def finish(self, shadow=0.45, rim=None, aura=None):
        im = self.im
        a = im.split()[3]
        if aura is not None:
            # unique items: a soft coloured aura around the silhouette, under everything else
            halo = a.filter(ImageFilter.MaxFilter(int(self.k * 7) | 1)).filter(ImageFilter.GaussianBlur(5 * self.k))
            au = Image.new('RGBA', im.size, aura[:3] + (255,))
            au.putalpha(halo.point(lambda v: int(min(v * 1.25, 255) * 0.8)))
            au.alpha_composite(im)
            im = au
        if shadow > 0:
            sh = Image.new('RGBA', im.size, (0, 0, 0, 0))
            blk = Image.new('RGBA', im.size, (0, 0, 0, 255))
            m = a.filter(ImageFilter.GaussianBlur(2.2 * self.k)).point(lambda v: int(v * shadow))
            sh.paste(blk, (int(1.6 * self.k), int(2.6 * self.k)), m)
            sh.alpha_composite(im)
            im = sh
        if rim is not None:
            ring = a.filter(ImageFilter.MaxFilter(int(self.k * 2.5) | 1)).filter(ImageFilter.GaussianBlur(2 * self.k))
            g = Image.new('RGBA', im.size, rim)
            g.putalpha(ring.point(lambda v: int(v * 0.85)))
            g.alpha_composite(im)
            im = g
        return im.resize(self.out_size, Image.LANCZOS)
