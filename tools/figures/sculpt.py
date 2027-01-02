"""Sculpts a figure from soft shapes (distance fields) into one skinned mesh (docs/superpowers/specs/2026-12-23-indie-figures-design.md).

Space: 1 unit = 1 cell, y up, the figure faces -Z, its right hand is at +X, it stands on y = 0. A Part is one soft body: its
shapes are joined with a smooth union in order, and each shape carries its bone and its paint. Fig collects the baked
parts, the skeleton and the animation tables and writes them for scripts/tools/pack_figures.gd. All of it is this
project's own art: nothing is read from the game's data.
"""
import json
import os

import numpy as np
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation as Rot

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'scratch', 'figures')
PATTERN = {'skin': 0, 'metal': 1, 'cloth': 2, 'leather': 3, 'mail': 4, 'hair': 5, 'bone': 6, 'fur': 7, 'scales': 8, 'rock': 9, 'wood': 10, 'plain': 11,
           'helm': 12, 'quiver': 13, 'scabbard': 14, 'hood': 15}     # the last four (and hair) can be switched off in the shader; objects have 15 for liquids


# ---- noise and small helpers ----------------------------------------------------------------------------------------
def _hash(i):
    i = i.astype(np.int64)
    n = (i[..., 0] * 73856093) ^ (i[..., 1] * 19349663) ^ (i[..., 2] * 83492791)
    n = (n ^ (n >> 13)) * 1274126177
    return ((n & 0x7fffffff) % 100003) / 100003.0


def vnoise(p):
    i = np.floor(p)
    f = p - i
    f = f * f * (3 - 2 * f)
    r = 0
    for d in np.ndindex(2, 2, 2):
        w = np.prod([f[..., a] if d[a] else 1 - f[..., a] for a in range(3)], axis=0)
        r = r + w * _hash(i + np.array(d))
    return r


def fbm(p, octaves=4):
    p = np.asarray(p, float)
    a, s, t = 0.5, 0, 0
    for _ in range(octaves):
        s = s + a * vnoise(p)
        t += a
        p = p * 2.03 + 17.1
        a *= 0.5
    return s / t


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def euler(e):
    """(yaw, pitch, roll) in degrees: yaw turns -z toward -x (left), pitch lifts -z, roll tips the right side up."""
    return Rot.from_euler('YXZ', e, degrees=True).as_matrix()


# ---- distance fields ------------------------------------------------------------------------------------------------
def rcone(p, a, b, ra, rb):
    a, b = np.asarray(a, float), np.asarray(b, float)
    ba = b - a
    h = np.clip(((p - a) @ ba) / max(ba @ ba, 1e-9), 0, 1)
    return np.linalg.norm(p - (a + h[..., None] * ba), axis=-1) - (ra + (rb - ra) * h)


def ellip(p, c, r, rot=None):
    q = p - np.asarray(c, float)
    r = np.asarray(r, float)
    if rot is not None:
        q = q @ rot
    k0 = np.linalg.norm(q / r, axis=-1)
    k1 = np.linalg.norm(q / (r * r), axis=-1)
    return np.where(k1 > 1e-9, k0 * (k0 - 1) / np.maximum(k1, 1e-9), -r.min())


def box(p, c, h, rot=None, rnd=0.0):
    q = p - np.asarray(c, float)
    if rot is not None:
        q = q @ rot
    q = np.abs(q) - (np.asarray(h, float) - rnd)
    return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - rnd


class Part:
    """kind: the paint and surface pattern; tint: which of the four recolour channels follows the monster variant."""

    def __init__(s, name, kind='skin', rough=0.6, metal=0.0, tint=None, res=1.0, glow=0.0):
        s.name, s.kind, s.rough, s.metal, s.tint, s.res, s.glow = name, kind, rough, metal, tint, res, glow
        s.sh = []        # (bone, distance function, colour, k, op, tint, centre, reach)
        s.cut = None     # (points, distance) -> distance: trims, folds, shells
        s.paint = None   # (v, n, colour, ao) -> colour, after the kind's own paint
        s.glowmap = None  # points -> how much they glow, when it is not the whole part
        s.stiff = None   # bone name: the whole part follows this bone
        s.tintmap = None  # (v, weights of the four channels) -> weights: painted wounds and patches with a channel of their own

    def add(s, bone, fn, col, k=0.03, op='+', tint=None, lo=None, hi=None):
        s.sh.append((bone, fn, np.array(col, float), k, op, s.tint if tint is None else tint, lo, hi))
        return s

    def rc(s, bone, a, b, ra, rb, col, k=0.03, op='+', tint=None):
        a, b = np.array(a, float), np.array(b, float)
        m = max(ra, rb) + k
        return s.add(bone, lambda p: rcone(p, a, b, ra, rb), col, k, op, tint, np.minimum(a, b) - m, np.maximum(a, b) + m)

    def el(s, bone, c, r, col, k=0.03, rot=None, op='+', tint=None):
        c = np.array(c, float)
        m = max(r) + k
        rm = euler(rot) if rot is not None else None
        return s.add(bone, lambda p: ellip(p, c, r, rm), col, k, op, tint, c - m, c + m)

    def bx(s, bone, c, h, col, k=0.004, rot=None, rnd=0.004, op='+', tint=None):
        c = np.array(c, float)
        m = float(np.linalg.norm(h)) + k
        rm = euler(rot) if rot is not None else None
        return s.add(bone, lambda p: box(p, c, h, rm, rnd), col, k, op, tint, c - m, c + m)

    def chain(s, bone, pts, col, k=0.02, tint=None):
        """pts: [x, y, z, r] along the chain; bone may be a list, one per segment."""
        for i, (u, v) in enumerate(zip(pts, pts[1:])):
            s.rc(bone[min(i, len(bone) - 1)] if isinstance(bone, list) else bone, u[:3], v[:3], u[3], v[3], col, k, tint=tint)
        return s

    def dist(s, p):
        d = None
        for _, fn, _, k, op, _, _, _ in s.sh:
            e = fn(p)
            if d is None:
                d = e
            elif op == '-':
                h = np.clip(0.5 - 0.5 * (d + e) / k, 0, 1)
                d = d * (1 - h) - e * h + k * h * (1 - h)
            else:
                h = np.clip(0.5 + 0.5 * (d - e) / k, 0, 1)
                d = d * (1 - h) + e * h - k * h * (1 - h)
        return s.cut(p, d) if s.cut else d

    def solid(s):
        return [x for x in s.sh if x[4] == '+']

    def blend(s, p, soft):
        d = np.stack([x[1](p) for x in s.solid()], -1)
        w = np.exp(-(d - d.min(-1, keepdims=True)) / soft)
        return w / w.sum(-1, keepdims=True)

    def box(s, pad=0.03):
        lo = np.min([x[6] for x in s.solid()], 0) - pad
        hi = np.max([x[7] for x in s.solid()], 0) + pad
        return lo, hi


def grad(f, p, e=0.004):
    g = np.stack([f(p + e * d) - f(p - e * d) for d in np.eye(3)], -1)
    return g / np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9)


def mesh(part, h):
    """Surface nets on a grid of step h; blocks far from the surface are not evaluated."""
    lo, hi = part.box()
    B = 8
    n = (np.ceil(np.ceil((hi - lo) / h) / B).astype(int) * B) + 1
    ax = [lo[a] + h * np.arange(n[a]) for a in range(3)]
    V = np.full(n, 1.0)
    nb = (n - 1) // B
    cs = np.stack(np.meshgrid(*[lo[a] + h * (np.arange(nb[a]) * B + B / 2) for a in range(3)], indexing='ij'), -1)
    dc = part.dist(cs.reshape(-1, 3)).reshape(nb)
    near = np.argwhere(np.abs(dc) < h * B * 1.6)
    V[...] = 1.0
    for i, j, k in np.argwhere(dc <= -h * B * 1.6):
        V[i * B:i * B + B + 1, j * B:j * B + B + 1, k * B:k * B + B + 1] = -1.0
    o = np.stack(np.meshgrid(*[np.arange(B + 1)] * 3, indexing='ij'), -1).reshape(-1, 3)
    for c0 in range(0, len(near), 64):
        ids = near[c0:c0 + 64, None, :] * B + o[None]
        d = part.dist(lo + ids.reshape(-1, 3) * h)
        ii = ids.reshape(-1, 3)
        V[ii[:, 0], ii[:, 1], ii[:, 2]] = d
    S = V < 0
    idx = -np.ones(n - 1, int)
    acc = np.zeros(tuple(n - 1) + (3,))
    cnt = np.zeros(n - 1)
    ec = []
    for a in range(3):
        s0 = [slice(None)] * 3
        s1 = [slice(None)] * 3
        s0[a], s1[a] = slice(0, -1), slice(1, None)
        A, Bv = V[tuple(s0)], V[tuple(s1)]
        c = (A < 0) != (Bv < 0)
        ec.append(c)
        w = np.argwhere(c)
        va, vb = A[c], Bv[c]
        P = lo + w * h
        P[:, a] += h * va / (va - vb)
        others = [b for b in range(3) if b != a]
        for du in (0, 1):
            for dv in (0, 1):
                q = w.copy()
                q[:, others[0]] -= du
                q[:, others[1]] -= dv
                ok = (q[:, others[0]] >= 0) & (q[:, others[1]] >= 0) & np.all(q < n - 1, axis=1)
                q = q[ok]
                np.add.at(acc, (q[:, 0], q[:, 1], q[:, 2]), P[ok])
                np.add.at(cnt, (q[:, 0], q[:, 1], q[:, 2]), 1)
    act = cnt > 0
    idx[act] = np.arange(act.sum())
    v = acc[act] / cnt[act][:, None]
    F = []
    for a in range(3):
        o1, o2 = (a + 1) % 3, (a + 2) % 3
        I = np.argwhere(ec[a])
        I = I[(I[:, o1] > 0) & (I[:, o2] > 0) & (I[:, o1] < n[o1] - 1) & (I[:, o2] < n[o2] - 1)]

        def at(u, w):
            J = I.copy()
            J[:, o1] -= u
            J[:, o2] -= w
            return idx[J[:, 0], J[:, 1], J[:, 2]]
        q = np.stack([at(1, 1), at(0, 1), at(0, 0), at(1, 0)], -1)
        ins = S[I[:, 0], I[:, 1], I[:, 2]]
        F.append(np.where(ins[:, None], q, q[:, ::-1]))
    q = np.concatenate(F)
    for _ in range(3):
        d = part.dist(v)
        v = v - np.clip(d, -h, h)[:, None] * grad(part.dist, v)
    return v, np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])


# ---- paint ----------------------------------------------------------------------------------------------------------
def paint_kind(kind, v, n, c, a):
    """The grain of a material on top of the shapes' colours: large patches, fine grain, light from above, dark creases."""
    a = a[:, None]
    big, fine = fbm(v * 7 + 3)[:, None], fbm(v * 26 + 9)[:, None]
    up = np.clip(n[:, 1:2] * .5 + .5, 0, 1)
    if kind == 'skin':
        c = c * (.46 + 1.04 * big) * (.62 + .76 * fine) * (.80 + .32 * up)
    elif kind in ('cloth', 'plain', 'hood'):
        c = c * (.58 + .82 * big) * (.70 + .60 * fine) * (.82 + .28 * up)
    elif kind in ('leather', 'quiver', 'scabbard'):
        c = c * (.60 + .74 * big) * (.70 + .60 * fbm(v * 34 + 5)[:, None])
    elif kind in ('metal', 'helm'):
        c = c * (.62 + .62 * big) * (.82 + .36 * fine) * (.80 + .30 * up)
    elif kind == 'mail':
        k = np.sin(v[:, 1:2] * 430) * np.sin((v[:, 0:1] + v[:, 2:3]) * 430)
        c = c * (.72 + .5 * big) * np.where(k > 0, 1.25, .55)
    elif kind == 'hair':
        c = c * (.45 + 1.1 * fbm(v * np.array([70, 9, 70.]))[:, None])
    elif kind == 'bone':
        c = c * (.66 + .56 * fbm(v * 40)[:, None]) * (.84 + .22 * up)
    elif kind == 'fur':
        c = c * (.40 + 1.2 * fbm(v * np.array([60, 14, 60.]))[:, None]) * (.80 + .34 * up)
    elif kind == 'scales':
        c = c * (.62 + .70 * big) * (.84 + .30 * up)
    elif kind == 'rock':
        c = c * (.45 + 1.0 * fbm(v * 12)[:, None]) * (.70 + .60 * fine)
    elif kind == 'stone':                   # cut stone of the level objects: calmer than rock
        c = c * (.74 + .52 * big) * (.84 + .32 * fine) * (.86 + .20 * up)
    elif kind == 'wood':
        c = c * (.55 + .9 * fbm(v * np.array([50, 7, 50.]))[:, None])
    return c * (a ** 1.35 * .86 + .14)


def stain(v, c, col, lo, hi, f=11, seed=31, amount=.8):
    b = step(lo, hi, fbm(v * f + seed))[:, None] * amount
    return c * (1 - b) + np.array(col) * b


def uncovered(V, N, F, ids, pat, deep=.034, over=.012):
    """Drops what lies right under a later layer, or pokes a little out of it: it would only cost triangles and show through
    in motion. Hair, helmets, quivers and scabbards can be hidden, so they never count as a cover."""
    hides = np.isin(np.round(pat * 16).astype(int), (PATTERN['hair'], PATTERN['helm'], PATTERN['quiver'], PATTERN['scabbard'], PATTERN['hood']))
    sel = np.flatnonzero(~hides)
    tree = cKDTree(V[sel])
    cov = np.zeros(len(V), bool)
    for t in np.arange(-over, deep, .006):
        q = tree.query_ball_point(V + N * t, .0075, workers=4)
        ln = np.array([len(x) for x in q])
        a, b = np.repeat(np.arange(len(V)), ln), sel[np.concatenate([np.array(x, int) for x in q])]
        ok = (ids[b] > ids[a]) & ((N[a] * N[b]).sum(1) > (.35 if t > 0 else .75))
        cov[a[ok]] = True
    for _ in range(2):                      # keep a rim, so that no gap opens at the edge of the cover
        out = np.zeros(len(V), bool)
        out[F[~cov[F].all(1)].reshape(-1)] = True
        cov &= ~out
    return F[~cov[F].any(1)]


# ---- the figure -----------------------------------------------------------------------------------------------------
class Fig:
    def __init__(s, name, rest, parents, tris=8000, h=0.012):
        # FIG_DETAIL=8: eight times the triangles on a grid as fine as that needs, for a picture (render_remake_loading_screens.sh)
        more = float(os.environ.get('FIG_DETAIL', 1))
        s.name, s.tris, s.h = name, int(tris * more), h / min(more, 5.0) ** (1 / 3)
        s.rest = {k: np.array(v, float) for k, v in rest.items()}
        s.par = parents
        s.bones = list(rest)
        s.V, s.N, s.C, s.W, s.F, s.T, s.M = [], [], [], [], [], [], []
        s.U = []               # uv per piece (len(v) x 2), or None when the piece has none
        s.n = 0
        s.fine = []               # which of the pushed pieces are few triangles already: the packer keeps them as they are, in every level of detail
        s.anims = {}
        s.meta = {}
        s.hoof = {}               # the ground point of a foot whose joint sits high (pose.solve)
        s.grade = (1.0, 1.0)      # saturation and gain of all the paint, set once against the original

    def _push(s, v, n, c, w, f, t, m, fine=False, uv=None):
        s.fine.append(fine)
        s.U.append(None if uv is None else np.asarray(uv, float))
        for lst, x in ((s.V, v), (s.N, n), (s.C, c), (s.W, w), (s.F, f + s.n), (s.T, t), (s.M, np.tile(np.array(m, float), (len(v), 1)))):
            lst.append(x)
        s.n += len(v)

    def bake(s, part, occl=(), ao=True, soft=0.010, wsoft=0.032):
        v, f = mesh(part, s.h * part.res)
        n = grad(part.dist, v)
        solid = part.solid()
        b = part.blend(v, soft)
        c = b @ np.stack([x[2] for x in solid])
        t = np.zeros((len(v), 4))
        for i, x in enumerate(solid):
            if x[5] is not None and x[5] >= 0:       # -1: no channel, whatever the part says
                t[:, x[5]] += b[:, i]
        if part.tintmap:
            t = part.tintmap(v, t)
        w = np.zeros((len(v), len(s.bones)))
        if part.stiff:
            w[:, s.bones.index(part.stiff)] = 1
        else:
            b = part.blend(v, wsoft)
            for i, x in enumerate(solid):
                w[:, s.bones.index(x[0])] += b[:, i]
        a = np.ones(len(v))
        if ao:
            for q in [part] + list(occl):
                o = sum(np.clip(1 - q.dist(v + n * r) / r, 0, 1.2) for r in (0.03, 0.07, 0.13))
                a *= np.clip(1 - 0.30 * o, 0.25, 1)
        c = paint_kind(part.kind, v, n, c, a)
        if part.paint:
            c = part.paint(v, n, c, a)
        s._push(v, n, np.clip(c, 0, 1), w, f, t, [part.rough, part.metal, part.glow, PATTERN[part.kind] / 16.0])
        if part.glowmap:
            s.M[-1][:, 2] = part.glowmap(v)
        return s

    def sheet(s, bone_of, grid, thick, col, rough=.75, kind='skin', tint=None, paint=None):
        """A thin skin (wing, cloak): grid[i][j] = points; bone_of(i, j) -> {bone: weight}. Two sides and a rim."""
        G = np.array(grid, float)
        R, C = G.shape[:2]
        du, dv = np.gradient(G, axis=1), np.gradient(G, axis=0)
        nn = np.cross(du, dv)
        nn /= np.maximum(np.linalg.norm(nn, axis=-1, keepdims=True), 1e-9)
        w1 = np.zeros((R, C, len(s.bones)))
        for i in range(R):
            for j in range(C):
                for b, x in bone_of(i, j).items():
                    w1[i, j, s.bones.index(b)] = x
        q = np.array([[i * C + j, i * C + j + 1, (i + 1) * C + j + 1, (i + 1) * C + j] for i in range(R - 1) for j in range(C - 1)])
        for sg in (1, -1):
            v = (G + nn * sg * thick * .5).reshape(-1, 3)
            n = (nn * sg).reshape(-1, 3)
            quad = q if sg > 0 else q[:, ::-1]
            c = paint_kind(kind, v, n, np.tile(np.array(col, float), (len(v), 1)), np.ones(len(v)))
            if paint:
                c = paint(v, n, c, np.ones(len(v)))
            t = np.zeros((len(v), 4))
            if tint is not None:
                t[:, tint] = 1
            s._push(v, n, np.clip(c, 0, 1), w1.reshape(-1, len(s.bones)), np.concatenate([quad[:, [0, 1, 2]], quad[:, [0, 2, 3]]]), t,
                    [rough, 0, 0, PATTERN[kind] / 16.0])
        return s

    def blade(s, bone, poly, at, rot, thick, col, rough=.34, metal=.45, paint=None, tint=None):
        """A flat blade: outline points (x, y, edge) with edge 0 = sharp .. 1 = full thickness, extruded along its z."""
        P = np.array(poly, float)
        R = euler(rot)
        N = len(P)
        c0 = P[:, :2].mean(0)
        inner = c0 + (P[:, :2] - c0) * .84
        v, f = [], []

        def tri(*t):
            f.append([len(v), len(v) + 1, len(v) + 2])
            v.extend(t)
        for sg in (1, -1):
            for i in range(N):
                j = (i + 1) % N
                a, b = np.r_[P[i, :2], sg * thick * P[i, 2]], np.r_[P[j, :2], sg * thick * P[j, 2]]
                ci, cj, m = np.r_[inner[i], sg * thick], np.r_[inner[j], sg * thick], np.r_[c0, sg * thick]
                for t in ((a, b, cj), (a, cj, ci), (ci, cj, m)):
                    tri(*(t if sg > 0 else t[::-1]))
        for i in range(N):
            j = (i + 1) % N
            if P[i, 2] > 0 or P[j, 2] > 0:
                a, b = np.r_[P[i, :2], thick * P[i, 2]], np.r_[P[j, :2], thick * P[j, 2]]
                tri(a, a * [1, 1, -1], b * [1, 1, -1])
                tri(a, b * [1, 1, -1], b)
        v, f = np.array(v), np.array(f)
        a, b = P[:, :2] - c0, np.roll(P[:, :2], -1, 0) - c0
        area = (a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]).sum()
        if area < 0:
            f = f[:, ::-1]
        fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-9)
        n = np.zeros_like(v)
        n[f.reshape(-1)] = np.repeat(fn, 3, 0)
        c = np.tile(np.array(col, float), (len(v), 1))
        c = paint(v, c) if paint else c * (.7 + .5 * fbm(v * 22)[:, None])
        w = np.zeros((len(v), len(s.bones)))
        w[:, s.bones.index(bone)] = 1
        t = np.zeros((len(v), 4))
        if tint is not None:
            t[:, tint] = 1
        s._push(v @ R.T + np.array(at, float), n @ R.T, np.clip(c, 0, 1), w, f, t, [rough, metal, 0, PATTERN['metal'] / 16.0])
        return s

    def _bones_at(s, part, p, soft=.032):
        """The weights of points on a part's surface, as bake() gives them."""
        w = np.zeros((len(p), len(s.bones)))
        b = part.blend(p, soft)
        for i, x in enumerate(part.solid()):
            w[:, s.bones.index(x[0])] += b[:, i]
        return w

    def strokes(s, part, lines, width, col, glow=0.0, lift=.006, sink=.004, every=.018, rough=.5, taper=.4):
        """Fine lines on the surface of a part: a low ridge along each polyline of points near it. They keep their triangles."""
        V, N, F = [], [], []
        n0 = 0
        for ln in lines:
            ln = np.array(ln, float)
            d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(ln, axis=0), axis=1))])
            k = max(int(np.ceil(d[-1] / every)), 1) + 1
            at = np.linspace(0, d[-1], k)
            p = np.stack([np.interp(at, d, ln[:, a]) for a in range(3)], 1)
            for _ in range(5):
                p = p - part.dist(p)[:, None] * grad(part.dist, p)
            n = grad(part.dist, p)
            t = np.gradient(p, axis=0)
            side = np.cross(n, t)
            side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
            w = width * .5 * (1 - (1 - taper) * np.abs(np.linspace(-1, 1, k)) ** 3)[:, None]
            V += [p - side * w - n * sink, p + n * lift, p + side * w - n * sink]
            N += [n - side, n, n + side]
            for i in range(k - 1):
                for a, b in ((0, k), (k, 2 * k)):
                    q = [n0 + a + i, n0 + a + i + 1, n0 + b + i + 1, n0 + b + i]
                    F += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
            n0 += 3 * k
        v, n, f = np.concatenate(V), np.concatenate(N), np.array(F)
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        out = (np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]) * n[f].mean(1)).sum(1) < 0
        f[out] = f[out][:, ::-1]
        c = np.tile(np.array(col, float), (len(v), 1)) * (.8 + .4 * fbm(v * 40)[:, None])
        s._push(v, n, np.clip(c, 0, 1), s._bones_at(part, v), f, np.zeros((len(v), 4)), [rough, 0, glow, PATTERN['plain'] / 16.0], True)
        return s

    def gems(s, bone, at, axes, col, glow=0.0, rough=.35, metal=0.0, kind='metal'):
        """Small eight-sided stones (eyes, the links of a chain): at = middles, axes = three half axes for each. They keep their triangles."""
        at, axes = np.array(at, float).reshape(-1, 3), np.array(axes, float).reshape(-1, 3, 3)
        d = np.concatenate([np.eye(3), -np.eye(3)])
        f8 = np.array([[0, 1, 2], [1, 3, 2], [3, 4, 2], [4, 0, 2], [1, 0, 5], [3, 1, 5], [4, 3, 5], [0, 4, 5]])
        v = (at[:, None, :] + np.einsum('kj,ijl->ikl', d, axes)).reshape(-1, 3)
        n = v - np.repeat(at, 6, 0)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        f = (f8[None] + 6 * np.arange(len(at))[:, None, None]).reshape(-1, 3)
        out = (np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]) * n[f].mean(1)).sum(1) < 0
        f[out] = f[out][:, ::-1]
        w = np.zeros((len(v), len(s.bones)))
        for i, b in enumerate(bone if isinstance(bone, list) else [bone] * len(at)):
            w[i * 6:i * 6 + 6, s.bones.index(b)] = 1
        c = np.tile(np.array(col, float), (len(v), 1)) if np.ndim(col) == 1 else np.repeat(np.array(col, float), 6, 0)
        s._push(v, n, np.clip(c, 0, 1), w, f, np.zeros((len(v), 4)), [rough, metal, glow, PATTERN[kind] / 16.0], True)
        return s

    def horn(s, bone, pts, col, tip, sides=7, rings=11, rough=.42, metal=0.0, kind='bone', bands=.18):
        """A horn or a spike along points [x, y, z, radius], smooth and pointed. It keeps its triangles."""
        from scipy.interpolate import CubicSpline
        P = np.array(pts, float)
        d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P[:, :3], axis=0), axis=1))])
        at = np.linspace(0, d[-1], rings)
        c = CubicSpline(d, P[:, :3])(at) if len(P) > 2 else np.stack([np.interp(at, d, P[:, a]) for a in range(3)], 1)
        rad = np.interp(at, d, P[:, 3])
        t = np.gradient(c, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        x = np.cross(t, [.31, .17, 1.0])
        x /= np.linalg.norm(x, axis=1, keepdims=True)
        y = np.cross(t, x)
        a = np.arange(sides) / sides * 2 * np.pi
        n = (x[:, None] * np.cos(a)[None, :, None] + y[:, None] * np.sin(a)[None, :, None])
        v = (c[:, None] + n * rad[:, None, None]).reshape(-1, 3)
        n = n.reshape(-1, 3)
        i, j = np.meshgrid(np.arange(rings - 1), np.arange(sides), indexing='ij')
        q = np.stack([i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j], -1).reshape(-1, 4)
        f = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        out = (np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]) * n[f].mean(1)).sum(1) < 0
        f[out] = f[out][:, ::-1]
        u = np.repeat(at / d[-1], sides)[:, None]
        cc = np.array(col, float) * (1 - u ** 1.3) + np.array(tip, float) * u ** 1.3
        cc = cc * (1 - bands * (np.repeat(np.arange(rings) % 2, sides)[:, None])) * (.85 + .3 * fbm(v * 30)[:, None])
        w = np.zeros((len(v), len(s.bones)))
        w[:, s.bones.index(bone)] = 1
        s._push(v, n, np.clip(cc, 0, 1), w, f, np.zeros((len(v), 4)), [rough, metal, 0, PATTERN[kind] / 16.0], True)
        return s

    def blend(s, model, only=None, at=(0, 0, 0), rot=(0, 0, 0), k=1.0, keep=False, paint=None):
        """A model made in Blender (blend.py). at, rot, k: where it goes, how it is turned and how large; keep: it keeps its triangles."""
        import blend
        R = euler(rot)
        for p in blend.pick(model, only):
            if p['kind'] not in PATTERN:
                raise SystemExit('%s: no surface pattern "%s" (sculpt.PATTERN)' % (model, p['kind']))
            v, n = p['v'] @ R.T * k + np.array(at, float), p['n'] @ R.T
            w = np.zeros((len(v), len(s.bones)))
            for i, g in enumerate(p['groups']):
                if g in s.bones:
                    w[:, s.bones.index(g)] = p['w'][:, i]
            if p['bone'] or len(s.bones) == 1:
                w[:] = 0
                w[:, s.bones.index(p['bone']) if p['bone'] else 0] = 1
            if w.sum(1).min() <= 0:
                raise SystemExit('%s: %s has points that follow no bone' % (model, p['name']))
            w /= w.sum(1, keepdims=True)
            t = np.zeros((len(v), 4))
            if p['tint'] >= 0:
                t[:, p['tint']] = 1
            c = paint_kind(p['kind'], v, n, p['c'], p['a'])
            c = paint(v, n, c, p['a']) if paint else c
            s._push(v, n, np.clip(c, 0, 1), w, p['f'], t, [p['rough'], p['metal'], p['glow'], PATTERN[p['kind']] / 16.0], keep, p.get('uv'))
        return s

    def scale(s, k, poses=False):
        """The whole figure k times as large (after every part, before the animations); poses: their points grow with it."""
        s.size = k if poses else 1.0
        s.V = [v * k for v in s.V]
        s.rest = {b: p * k for b, p in s.rest.items()}
        s.hoof = {b: p * k for b, p in s.hoof.items()}
        return s

    def save(s):
        os.makedirs(OUT, exist_ok=True)
        first = sorted(range(len(s.V)), key=lambda i: s.fine[i])           # the fine pieces last
        start = np.cumsum([0] + [len(v) for v in s.V])
        new = np.cumsum([0] + [len(s.V[i]) for i in first])
        has_uv = any(u is not None for u in s.U)
        # pieces without UVs get (-1, -1): the shader's "no map here" sentinel (scratch/pbr/pipeline/contract.md §3);
        # (0, 0) stays a usable corner of a real island
        U = np.concatenate([s.U[i] if s.U[i] is not None else np.full((len(s.V[i]), 2), -1.0) for i in first]) if has_uv else None
        V, N, C, W, T, M = (np.concatenate([x[i] for i in first]) for x in (s.V, s.N, s.C, s.W, s.T, s.M))
        FF = [s.F[i] - start[i] + new[k] for k, i in enumerate(first)]
        solid = len(s.V) - sum(s.fine)
        nv = new[solid]
        # a figure of kept pieces only (a Blender model with keep=True) has no solid piece to uncover
        F = uncovered(V[:nv], N[:nv], np.concatenate(FF[:solid]), np.repeat(np.arange(solid), np.diff(new)[:solid]), M[:nv, 3]) if solid else np.empty((0, 3), int)
        fine = sum(len(f) for f in FF[solid:])
        F = np.concatenate([F] + FF[solid:])
        used = np.unique(F)
        V, N, C, W, T, M = (x[used] for x in (V, N, C, W, T, M))
        if has_uv:
            U = U[used]
        F = np.searchsorted(used, F)
        g = (C @ [.3, .59, .11])[:, None]
        C = np.clip((g + (C - g) * s.grade[0]) * s.grade[1], 0, 1)
        o = np.argsort(-W, 1)[:, :4]
        w = np.take_along_axis(W, o, 1)
        w = np.where(w < .03, 0, w)
        w /= w.sum(1, keepdims=True)
        head = {'name': s.name, 'verts': len(V), 'faces': len(F), 'fine': fine, 'tris': s.tris, 'bones': s.bones,
                'parents': [s.par[b] or '' for b in s.bones], 'rest': [s.rest[b].round(5).tolist() for b in s.bones],
                'anims': s.anims, 'meta': s.meta}
        if has_uv:
            head['uv'] = True                     # without it the .json and the .bin are exactly as before
        with open(os.path.join(OUT, s.name + '.json'), 'w') as f:
            json.dump(head, f)
        blob = (V, N, C, T, M) + ((U,) if has_uv else ()) + (w,)
        with open(os.path.join(OUT, s.name + '.bin'), 'wb') as f:
            for x in blob:
                x.astype(np.float32).tofile(f)
            o.astype(np.int32).tofile(f)
            F[:, [0, 2, 1]].astype(np.int32).tofile(f)    # Godot's front faces are clockwise
        print('%-22s %6d triangles baked, %d bones, %d tables' % (s.name, len(F), len(s.bones), len(s.anims)), flush=True)
