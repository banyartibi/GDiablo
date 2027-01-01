"""Level objects (docs/superpowers/specs/2026-12-23-indie-level-objects-design.md) sculpted with the figures' tool.

Space: 1 unit = 1 cell, the origin is the middle of the cell on the floor, y up. An object is modelled with its front to -z and its
right side at +x, as the figures are; `face` turns it the way the original's first picture looks: 'cam' to the viewer, 'left' to the
lower left of the picture (+z in the world), 'right' to the lower right (+x). On the picture one cell across is 45.25 original pixels and
one cell of height 39.2; a cell of depth is 22.6.

A Thing has parts: a part is one mesh with the states it shows in and, when it moves, one pose per state.
"""
import json
import os

import numpy as np

import pose
from sculpt import OUT, Fig, Part, euler, fbm, paint_kind, step, PATTERN

FACE = {'cam': -135.0, 'left': 180.0, 'right': -90.0, 'none': 0.0}
DIR = os.path.join(OUT, 'objects')
PATTERN.setdefault('stone', 14)
PATTERN.setdefault('liquid', 15)                # water, blood: the object shader moves its surface


# ---- distance fields for turned and cut shapes ------------------------------------------------------------------------------
def poly_sd(x, y, P):
    """Signed distance to a closed polygon."""
    P = np.asarray(P, float)
    d = np.full(x.shape, 1e9)
    s = np.ones(x.shape)
    for (ax, ay), (bx, by) in zip(P, np.roll(P, 1, 0)):
        ex, ey, wx, wy = bx - ax, by - ay, x - ax, y - ay
        t = np.clip((wx * ex + wy * ey) / max(ex * ex + ey * ey, 1e-12), 0, 1)
        d = np.minimum(d, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
        c1, c2, c3 = y >= ay, y < by, ex * wy > ey * wx
        s = np.where((c1 & c2 & c3) | (~c1 & ~c2 & ~c3), -s, s)
    return s * np.sqrt(d)


class Shape(Part):
    """A Part without bones, with shapes for furniture and stone."""

    def rc(s, a, b, ra, rb, col, k=.008, op='+', tint=None):
        return Part.rc(s, 'o', a, b, ra, rb, col, k, op, tint)

    def el(s, c, r, col, k=.01, rot=None, op='+', tint=None):
        return Part.el(s, 'o', c, r, col, k, rot, op, tint)

    def bx(s, c, h, col, k=.004, rot=None, rnd=.008, op='+', tint=None):
        return Part.bx(s, 'o', c, h, col, k, rot, rnd, op, tint)

    def chain(s, pts, col, k=.01, tint=None):
        for u, v in zip(pts, pts[1:]):
            s.rc(u[:3], v[:3], u[3], v[3], col, k, tint=tint)
        return s

    def fn(s, f, col, lo, hi, k=.004, op='+', tint=None):
        return Part.add(s, 'o', f, col, k, op, tint, np.array(lo, float), np.array(hi, float))

    def lathe(s, prof, col, c=(0, 0, 0), k=.004, rnd=.004, op='+', squash=(1, 1), flute=None, rot=None):
        """prof: [(radius, y), ...] closed against the axis, turned about y; flute: (count, depth, y0, y1)."""
        c = np.array(c, float)
        P = [(0, prof[0][1])] + list(prof) + [(0, prof[-1][1])]
        m = max(p[0] for p in prof) * max(squash) + k
        R = euler(rot) if rot is not None else None

        def f(p):
            q = p - c
            if R is not None:
                q = q @ R
            x, z = q[..., 0] / squash[0], q[..., 2] / squash[1]
            r = np.hypot(x, z)
            if flute:
                n, dp, y0, y1 = flute
                r = r + dp * (.5 - .5 * np.cos(np.arctan2(z, x) * n)) * step(y0 - .02, y0, q[..., 1]) * step(y1 + .02, y1, q[..., 1])
            return poly_sd(r, q[..., 1], P) - rnd
        ys = [p[1] for p in prof]
        e = np.array([m, max(abs(min(ys)), abs(max(ys))), m]) if R is not None else None
        lo, hi = (c - np.linalg.norm(e), c + np.linalg.norm(e)) if R is not None else (c + [-m, min(ys) - k, -m], c + [m, max(ys) + k, m])
        return s.fn(f, col, lo, hi, k, op)

    def prism(s, poly, c, half, col, axis='z', k=.004, rnd=.004, rot=None, op='+'):
        """A polygon pushed along an axis: 'z' (points are x, y), 'x' (points are z, y), 'y' (points are x, z)."""
        c, R = np.array(c, float), euler(rot) if rot is not None else None
        P = np.asarray(poly, float)

        def f(p):
            q = p - c
            if R is not None:
                q = q @ R
            a, b, w = {'z': (0, 1, 2), 'x': (2, 1, 0), 'y': (0, 2, 1)}[axis]
            d2, dz = poly_sd(q[..., a], q[..., b], P), np.abs(q[..., w]) - half
            return np.minimum(np.maximum(d2, dz), 0) + np.hypot(np.maximum(d2, 0), np.maximum(dz, 0)) - rnd
        m = float(np.hypot(np.abs(P).max(0).max() * 1.42, half)) + k
        return s.fn(f, col, c - m, c + m, k, op)

    def torus(s, c, R0, r, col, rot=None, k=.004, op='+', squash=(1, 1), half=False):
        c, M = np.array(c, float), euler(rot) if rot is not None else np.eye(3)

        def f(p):
            q = (p - c) @ M
            u = np.hypot(q[..., 0] / squash[0], q[..., 2] / squash[1]) - R0
            d = np.hypot(u, q[..., 1]) - r
            return np.maximum(d, q[..., 0] * 1.0) if half else d
        m = R0 * max(squash) + r + k
        return s.fn(f, col, c - m, c + m, k, op)


def arc(cx, cy, r, a0, a1, n=12, ry=None):
    t = np.radians(np.linspace(a0, a1, n))
    return [(cx + r * np.cos(u), cy + (ry or r) * np.sin(u)) for u in t]


def worn(amp=.004, f=14, seed=0):
    """A cut that wears stone and wood: small dents, softer edges."""
    return lambda p, d: d + amp * (fbm(p * f + seed) - .46)


def cracks(v, c, amount=.6, f=6.0, w=.035, col=(.05, .05, .05), seed=3):
    """Dark hairlines as in weathered marble."""
    n = np.abs(fbm(v * f + seed) - .5)
    m = step(w, w * .25, n)[:, None] * amount
    return c * (1 - m) + np.array(col) * m


# ---- the object -------------------------------------------------------------------------------------------------------------
class Thing:
    def __init__(s, name, face='cam', h=.012, tris=3000, spin=False):
        s.name, s.face, s.h, s.tris, s.spin = name, FACE.get(face, face), h, tris, spin
        s.parts, s.flames, s.nstates = [], [], 1
        s.grade, s.size = (1.0, 1.0), 1.0
        s.cur = None
        s.raw = None                              # (sprite folder, {state: frame}) for the comparison sheet
        s.part('Body')

    def part(s, name, only=(), poses=None, pivot=(0, 0, 0), scale=1.0):
        """Starts a new mesh. only: the states it shows in; poses: per state (offset, (yaw, pitch, roll)) about the pivot;
        scale: this part alone."""
        s.cur = dict(scale=scale, name=name, only=list(only), poses=poses, pivot=np.array(pivot, float), fig=Fig(name, {'o': (0, 0, 0)}, {'o': None}, h=s.h))
        s.parts.append(s.cur)
        s.nstates = max([s.nstates] + [o + 1 for o in only] + ([len(poses)] if poses else []))
        return s

    def bake(s, *shapes, occl=(), **kw):
        for p in shapes:
            p.stiff = 'o'
            s.cur['fig'].bake(p, occl, **kw)
        return s

    def _low(s):
        s.cur.setdefault('low', set()).add(len(s.cur['fig'].V))        # few triangles already: the packer keeps them all

    def blade(s, poly, at, rot, thick, col, rough=.34, metal=.45, **kw):
        s._low()
        s.cur['fig'].blade('o', poly, at, rot, thick, col, rough, metal, **kw)
        return s

    def sheet(s, grid, thick, col, kind='cloth', rough=.85, paint=None):
        s._low()
        s.cur['fig'].sheet(lambda i, j: {'o': 1}, grid, thick, col, rough, kind, None, paint)
        return s

    def tube(s, pts, r, col, kind='metal', rough=.5, metal=.4, sides=6, closed=False, paint=True):
        """A round rod along points, without sculpting: chains, ropes, thin bars. r: one radius or one per point."""
        P = np.array(pts, float)
        n = len(P)
        rr = np.broadcast_to(np.array(r, float), (n,))
        nx, pv = np.roll(P, -1, 0), np.roll(P, 1, 0)
        if not closed:
            nx[-1], pv[0] = P[-1], P[0]
        t = nx - pv
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        u = np.cross(t[0], [.13, .97, .2] if abs(t[0][1]) < .9 else [1, .1, .1])
        v, N, F = [], [], []
        for i in range(n):
            u = u - t[i] * (u @ t[i])
            u /= max(np.linalg.norm(u), 1e-9)
            w = np.cross(t[i], u)
            for j in range(sides):
                a = 2 * np.pi * j / sides
                d = u * np.cos(a) + w * np.sin(a)
                v.append(P[i] + d * rr[i])
                N.append(d)
        for i in range(n if closed else n - 1):
            for j in range(sides):
                a, b = i * sides + j, i * sides + (j + 1) % sides
                c, d = ((i + 1) % n) * sides + j, ((i + 1) % n) * sides + (j + 1) % sides
                F += [[a, b, d], [a, d, c]]
        if not closed:
            for i, sg in ((0, -1), (n - 1, 1)):
                m = len(v)
                v.append(P[i] + t[i] * sg * rr[i] * .5)
                N.append(t[i] * sg)
                for j in range(sides):
                    a, b = i * sides + j, i * sides + (j + 1) % sides
                    F.append([m, a, b] if sg > 0 else [m, b, a])
        v, N, F = np.array(v), np.array(N), np.array(F)
        c = np.tile(np.array(col, float), (len(v), 1))
        c = paint_kind(kind, v, N, c, np.ones(len(v))) if paint else c
        s._low()
        f = s.cur['fig']
        f._push(v, N, np.clip(c, 0, 1), np.ones((len(v), 1)), F, np.zeros((len(v), 4)), [rough, metal, 0, PATTERN[kind] / 16.0])
        return s

    def _faces(s, v, N, F, col, kind, rough, metal):
        """Few triangles as they are; every one is turned to the side its normals look to."""
        v, N, F = np.array(v, float), np.array(N, float), np.array(F)
        n = np.cross(v[F[:, 1]] - v[F[:, 0]], v[F[:, 2]] - v[F[:, 0]])
        back = (n * N[F].sum(1)).sum(1) < 0
        F[back] = F[back][:, [0, 2, 1]]
        c = paint_kind(kind, v, N, np.tile(np.array(col, float), (len(v), 1)), np.ones(len(v)))
        s._low()
        s.cur['fig']._push(v, N, np.clip(c, 0, 1), np.ones((len(v), 1)), F, np.zeros((len(v), 4)), [rough, metal, 0, PATTERN[kind] / 16.0])
        return s

    def turn(s, prof, c, col, kind='stone', rough=.75, metal=0, sides=10):
        """Turned about the y axis without sculpting: prof = [(radius, y), ...] from the foot up, over a rim and down inside too."""
        P = np.array(prof, float)
        d = np.gradient(P, axis=0)
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
        v, N, F = [], [], []
        for (r, y), (dr, dy) in zip(P, d):
            for a in 2 * np.pi * np.arange(sides) / sides:
                v.append([c[0] + r * np.cos(a), c[1] + y, c[2] + r * np.sin(a)])
                N.append([dy * np.cos(a), -dr, dy * np.sin(a)])
        for i in range(len(P) - 1):
            for j in range(sides):
                k = (j + 1) % sides
                F += [[i * sides + j, i * sides + k, (i + 1) * sides + k], [i * sides + j, (i + 1) * sides + k, (i + 1) * sides + j]]
        return s._faces(v, N, F, col, kind, rough, metal)

    def slab(s, poly, c, half, col, axis='z', kind='stone', rough=.75, metal=0):
        """A convex polygon pushed along an axis without sculpting, flat faces and sharp edges: 'z' (points are x, y), 'x' (z, y),
        'y' (x, z)."""
        ix = {'z': (0, 1, 2), 'x': (2, 1, 0), 'y': (0, 2, 1)}[axis]
        P = np.array(poly, float)
        v, N, F = [], [], []

        def face(pts, n):
            o = len(v)
            for q in pts:
                w = np.zeros(3)
                w[list(ix)] = q
                v.append(w + c)
                N.append(n)
            F.extend([o, o + i, o + i + 1] for i in range(1, len(pts) - 1))
        for g in (-1, 1):
            n = np.zeros(3)
            n[ix[2]] = g
            face([(a, b, g * half) for a, b in P], n)
        mid = P.mean(0)
        for a, b in zip(P, np.roll(P, -1, 0)):
            e = np.array([b[1] - a[1], a[0] - b[0]]) / max(np.linalg.norm(b - a), 1e-9)
            e = e if e @ (a - mid) > 0 else -e
            n = np.zeros(3)
            n[[ix[0], ix[1]]] = e
            face([(*a, -half), (*b, -half), (*b, half), (*a, half)], n)
        return s._faces(v, N, F, col, kind, rough, metal)

    def block(s, c, h, col, **kw):
        """A box, as few triangles as it has."""
        return s.slab([(-h[0], -h[1]), (h[0], -h[1]), (h[0], h[1]), (-h[0], h[1])], c, h[2], col, **kw)

    def links(s, a, b, col=(.36, .36, .40), ln=.055, r=.0065, sag=0.0, w=.018, rough=.45, metal=.6):
        """A chain from a to b, every second link turned by a quarter."""
        a, b = np.array(a, float), np.array(b, float)
        n = max(int(round(np.linalg.norm(b - a) / (ln * .78))), 1)
        P = [a + (b - a) * i / n - np.array([0, sag * 4 * (i / n) * (1 - i / n), 0]) for i in range(n + 1)]
        for i, (p, q) in enumerate(zip(P, P[1:])):
            d = (q - p) / max(np.linalg.norm(q - p), 1e-9)
            u = np.cross(d, [.3, .1, .95] if abs(d[2]) < .8 else [1, .2, 0])
            u /= np.linalg.norm(u)
            if i % 2:
                u = np.cross(d, u)
            m, L = (p + q) / 2, ln * .5
            s.tube([m + d * L * np.cos(t) + u * w * np.sin(t) for t in np.linspace(0, 2 * np.pi, 11)[:-1]], r, col, 'metal', rough, metal, 5, True)
        return s

    def blend(s, model, only=None, keep=False, **kw):
        """A model made in Blender (blend.py, sculpt.Fig.blend). keep: it has few triangles already and keeps them all."""
        f = s.cur['fig']
        n = len(f.V)
        f.blend(model, only, **kw)
        if keep:
            s.cur.setdefault('low', set()).update(range(n, len(f.V)))
        return s

    def body(s, fig, p, at=(0, 0, 0), yaw=0.0, k=1.0):
        """A figure frozen in a pose (pose.py) becomes part of this mesh."""
        G = pose.solve(fig, p)
        V, N = pose.skin(fig, G)
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        R = euler((yaw, 0, 0))
        s.joint = {b: R @ x[1] * k + np.array(at, float) for b, x in G.items()}       # where its joints came to be: for chains
        i = 0
        g = s.cur['fig']
        for v0, c, f, t, m, u in zip(fig.V, fig.C, fig.F, fig.T, fig.M, fig.U):
            n = len(v0)
            o = g.n
            g.V.append(V[i:i + n] @ R.T * k + np.array(at, float))
            g.N.append(N[i:i + n] @ R.T)
            g.C.append(c)
            g.W.append(np.ones((n, 1)))
            g.F.append(f - i + o)
            g.T.append(t * 0)
            g.M.append(m)
            g.U.append(u)
            g.n += n
            i += n
        return s

    def flame(s, at, w=.30, h=.60, light=1.0, only=(), wind=0.0, heat=1.0):
        """A fire with its foot at `at`; wind: how far its tip is blown to the picture's right; heat: under 1 redder, without the yellow heart."""
        s.flames.append(dict(at=np.array(at, float), size=[w, h], light=light, only=list(only), wind=wind, heat=heat))
        s.nstates = max([s.nstates] + [o + 1 for o in only])
        return s

    def save(s):
        os.makedirs(DIR, exist_ok=True)
        R = euler((s.face, 0, 0))
        out, blob = [], []
        total = sum(sum(len(f) for f in p['fig'].F) for p in s.parts)
        lows = sum(len(p['fig'].F[i]) for p in s.parts for i in p.get('low', ()))
        for p in s.parts:
            f = p['fig']
            if not f.n:
                continue
            ids = np.repeat(np.arange(len(f.V)), [len(v) for v in f.V])
            has_uv = any(u is not None for u in f.U)
            U = np.concatenate([u if u is not None else np.zeros((len(v), 2)) for u, v in zip(f.U, f.V)]) if has_uv else None
            V, N, C, F, M = (np.concatenate(x) for x in (f.V, f.N, f.C, f.F, f.M))
            low = np.isin(ids, list(p.get('low', ())))[F[:, 0]]
            F = np.concatenate([F[~low], F[low]])                     # the sculpted first, then what has few triangles already
            thin = int(low.sum())
            used = np.unique(F)
            V, N, C, M = (x[used] for x in (V, N, C, M))
            if has_uv:
                U = U[used]
            F = np.searchsorted(used, F)
            g = (C @ [.3, .59, .11])[:, None]
            C = np.clip((g + (C - g) * s.grade[0]) * s.grade[1], 0, 1)
            V = (V - p['pivot']) @ R.T * s.size * p['scale']
            N = N @ R.T
            poses = []
            for off, rot in (p['poses'] or ([((0, 0, 0), (0, 0, 0))] if np.any(p['pivot']) else [])):
                B = R @ euler(rot) @ R.T
                poses.append([B.round(5).tolist(), (R @ (p['pivot'] + np.array(off, float)) * s.size).round(5).tolist()])
            limit = max(int((s.tris - lows) * (len(F) - thin) / max(total - lows, 1)), 60)
            part = dict(name=p['name'], only=p['only'], poses=poses, verts=len(V), faces=len(F), thin=thin, tris=limit)
            if has_uv:
                part['uv'] = True
            out.append(part)
            blob += [V.astype(np.float32), N.astype(np.float32), C.astype(np.float32), M.astype(np.float32)] + ([U.astype(np.float32)] if has_uv else []) + [F[:, [0, 2, 1]].astype(np.int32)]
        if s.nstates == 1 and any(p['only'] for p in out):
            s.nstates = 2                                                  # a part that only state 0 shows: taken, emptied, thrown over in state 1
        head = dict(name=s.name, parts=out, states=s.nstates, tris=s.tris, meta=dict(spin=s.spin, raw=s.raw),
                    flames=[dict(at=(R @ f['at'] * s.size).round(5).tolist(), size=[x * s.size for x in f['size']], light=f['light'], only=f['only'], wind=f['wind'] * s.size, heat=f['heat']) for f in s.flames])
        with open(os.path.join(DIR, s.name + '.json'), 'w') as f:
            json.dump(head, f)
        with open(os.path.join(DIR, s.name + '.bin'), 'wb') as f:
            for x in blob:
                x.tofile(f)
        print('%-22s %6d triangles baked, %d parts, %d states' % (s.name, sum(p['faces'] for p in out), len(out), s.nstates), flush=True)
