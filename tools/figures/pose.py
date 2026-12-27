"""Poses by measured points: hands and feet go to targets, elbows and knees follow, the rest is a few angles.

A pose is a dict. Points are (right, up, back) in cells, angles (yaw to the left, pitch up, roll right side up) in degrees.
  at        hips position                         hips, spine, chest, neck, head, jaw, ...  angles against the parent
  rh, lh    wrist targets                         rhp, lhp  where the elbow points (a direction)
  rg, lg    instead of them: where the fist's middle (a held weapon's grip) goes
  rhd, lhd  the hand's forward and up directions (6 numbers); a held weapon points forward. Missing: the forearm's
  rf, lf    ankle targets                         rfp, lfp  where the knee points; rfr, lfr  the foot's angles
  sd        the shield's outward and up directions (6 numbers)
  lie       angles of the whole body about the hips (falling)
A figure with F.hoof = {'foot.R': point, ...} (hocks high above the ground) turns its feet about those points.
Every value is mixed between two keys, then solved again, so feet stay planted and hands swing in arcs.
"""
import numpy as np
from scipy.spatial.transform import Rotation as Rot

from sculpt import euler, step

CELL = 45.254834          # original pixels per cell across the picture
RISE = 39.191836          # and per cell of height
LIMBS = {'rh': ('upper_arm.R', 'forearm.R', 'hand.R'), 'lh': ('upper_arm.L', 'forearm.L', 'hand.L'),
         'rf': ('thigh.R', 'shin.R', 'foot.R'), 'lf': ('thigh.L', 'shin.L', 'foot.L')}
POINTS = {'at', 'rg', 'lg', 'rh', 'lh', 'rf', 'lf', 'rhp', 'lhp', 'rfp', 'lfp', 'rhd', 'lhd', 'sd'}


def M(x0, y0, x2, y2):
    """A point measured on two original pictures, in pixels right of and above the feet's middle: direction 0 (facing us)
    and direction 2 (facing left)."""
    r, f = -x0 / CELL, -x2 / CELL
    h = ((y0 + 22.627 * f) / RISE + (y2 - 22.627 * r) / RISE) / 2
    return (round(r, 3), round(h, 3), round(-f, 3))


def _frame(u, p):
    u = u / np.linalg.norm(u)
    p = p - u * (p @ u)
    ln = np.linalg.norm(p)
    if ln < 1e-6:
        p = np.cross(u, [0.31, 0.2, 0.9])
        ln = np.linalg.norm(p)
    p = p / ln
    return np.stack([u, p, np.cross(u, p)], 1)


def _bent_back(a, b, c):
    """A beast's hind leg: its middle joint points backwards at rest."""
    return b[2] - (a[2] + (c[2] - a[2]) * (a[1] - b[1]) / max(a[1] - c[1], 1e-6)) > .03


def look(d, up=(0, 1, 0)):
    """The rotation that turns -z to d with y near up."""
    z = -np.array(d, float)
    z /= np.linalg.norm(z)
    x = np.cross(np.array(up, float), z)
    if np.linalg.norm(x) < 1e-4:
        x = np.cross([0.1, 0.2, 1.0], z)
    x /= np.linalg.norm(x)
    return np.stack([x, np.cross(z, x), z], 1)


def solve(fig, s):
    """Global rotation and position of every bone."""
    G = {}
    lie = euler(s.get('lie', (0, 0, 0)))
    s = dict(s)
    size = getattr(fig, 'size', 1.0)         # Fig.scale(k, poses=True): the poses were measured on the smaller figure
    if size != 1.0:
        s.update({k: tuple(size * i for i in s[k]) for k in ('at', 'rg', 'lg', 'rh', 'lh', 'rf', 'lf') if k in s})
    grips = {}
    for k in ('rh', 'lh'):
        if k[0] + 'g' in s:
            grips[k] = np.array(s[k[0] + 'g'], float)
            s[k] = s[k[0] + 'g']
    ends = {b for k, l in LIMBS.items() if k in s and l[2] in fig.rest for b in l}
    hips = np.array(s['at'], float)
    body = fig.bones[1]      # the first bone after root carries the body
    for b in fig.bones:
        p = fig.par[b]
        if p is None:
            G[b] = (np.eye(3), fig.rest[b])
        elif b == body:
            G[b] = (euler(s.get(b, (0, 0, 0))), hips)
        elif b not in ends:
            if p not in G:                   # it hangs from a limb: below
                continue
            Rp, tp = G[p]
            G[b] = (Rp @ euler(s.get(b, (0, 0, 0))), Rp @ (fig.rest[b] - fig.rest[p]) + tp)
    for k, (a, b, c) in LIMBS.items():
        if a not in ends:
            continue
        Rp, tp = G[fig.par[a]]
        A = Rp @ (fig.rest[a] - fig.rest[fig.par[a]]) + tp
        T = np.array(s[k], float)
        arm = k[1] == 'h'
        if not arm and c in getattr(fig, 'hoof', {}):   # a hoofed or clawed leg turns about its toes, not about the hock
            toe = fig.hoof[c] - fig.rest[c]
            T = T + toe - euler(s.get(k + 'r', (0, 0, 0))) @ toe
        turned = None
        if k in grips:                                  # the wrist that puts the fist's middle there
            off = fig.rest['grip.' + c[-1]] - fig.rest[c]
            away = (A - T) / max(np.linalg.norm(A - T), 1e-6)
            if k + 'd' in s:
                d6 = s[k + 'd']
                turned = look(d6[:3], d6[3:] if len(d6) > 3 and any(d6[3:]) else away)
                T = T - turned @ off
            else:
                T = T + away * np.linalg.norm(off) * .9
        pole = np.array(s.get(k + 'p', (0, -.6, 1) if arm else (0, 0, -1)), float)
        l1, l2 = np.linalg.norm(fig.rest[b] - fig.rest[a]), np.linalg.norm(fig.rest[c] - fig.rest[b])
        d = T - A
        L = np.clip(np.linalg.norm(d), abs(l1 - l2) * 1.03 + 1e-4, (l1 + l2) * .996)
        u = d / max(np.linalg.norm(d), 1e-6)
        T = A + u * L
        x = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
        h = np.sqrt(max(l1 * l1 - x * x, 0))
        q = _frame(u, pole)[:, 1]
        E = A + u * x + q * h
        r0 = np.array([0, -.15, 1.]) if arm else np.array([0, 0, 1. if _bent_back(fig.rest[a], fig.rest[b], fig.rest[c]) else -1.])
        G[a] = (_frame(E - A, q) @ _frame(fig.rest[b] - fig.rest[a], r0).T, A)
        G[b] = (_frame(T - E, q) @ _frame(fig.rest[c] - fig.rest[b], r0).T, E)
        if arm:
            G[c] = (turned if turned is not None else G[b][0] if k + 'd' not in s else look(s[k + 'd'][:3], s[k + 'd'][3:] or (0, 1, 0)), T)
        else:
            G[c] = (euler(s.get(k + 'r', (0, 0, 0))), T)
    for b in fig.bones:      # what hangs from a limb: grips, toes, the shield
        if b not in G:
            Rp, tp = G[fig.par[b]]
            R = Rp @ euler(s.get(b, (0, 0, 0)))
            if b == 'shield' and 'sd' in s:
                R = look(s['sd'][:3], s['sd'][3:] or (0, 1, 0))
            G[b] = (R, Rp @ (fig.rest[b] - fig.rest[fig.par[b]]) + tp)
    if 'lie' in s:
        G = {b: ((lie @ R, lie @ (t - hips) + hips) if fig.par[b] else (R, t)) for b, (R, t) in G.items()}
    return G


def skin(fig, G):
    V, N, W = np.concatenate(fig.V), np.concatenate(fig.N), np.concatenate(fig.W)
    v, n = np.zeros_like(V), np.zeros_like(N)
    W = W / W.sum(1, keepdims=True)
    for i, b in enumerate(fig.bones):
        w = W[:, i:i + 1]
        R, t = G[b]
        v += w * ((V - fig.rest[b]) @ R.T + t)
        n += w * (N @ R.T)
    return v, n


def mix(a, b, w):
    out = {}
    for k in set(a) | set(b):
        x = a.get(k, b.get(k) if k in POINTS else (0, 0, 0))
        y = b.get(k, a.get(k) if k in POINTS else (0, 0, 0))
        n = max(len(x), len(y))
        if len(x) < n:
            x = tuple(x) + (0, 0, 0)
        if len(y) < n:
            y = tuple(y) + (0, 0, 0)
        out[k] = tuple(float(i + (j - i) * w) for i, j in zip(x, y))
    return out


def put(s, **kw):
    """A copy of a pose with some values replaced; a name ending in _ adds to the value instead."""
    o = dict(s)
    for k, v in kw.items():
        if k.endswith('_'):
            k = k[:-1]
            v = tuple(i + j for i, j in zip(o.get(k, (0,) * len(v)), v))
        o[k.replace('__', '.')] = v
    return o


def table(fig, name, keys, sub=2, loop=False, action=-1.0, length=None, ease=True):
    """keys: [(t, pose)], t 0..1. Bakes `sub` steps between two keys and files the table under `name`."""
    out = []
    ks = list(keys)
    if loop:
        ks.append((1.0 + ks[0][0], ks[0][1]))
    for (t0, a), (t1, b) in zip(ks, ks[1:]):
        for i in range(sub):
            w = i / sub
            out.append((t0 + (t1 - t0) * w, mix(a, b, step(0, 1, w) if ease else w)))
    if not loop:
        out.append(ks[-1])
    root = fig.rest[fig.bones[0]]
    body = fig.bones[1]
    rows = []
    for t, s in out:
        G = solve(fig, s)
        q = {}
        for b in fig.bones[1:]:
            R = G[fig.par[b]][0].T @ G[b][0]
            x = Rot.from_matrix(R).as_quat()
            if abs(x[3]) < .99999:
                q[b] = [round(float(i), 4) for i in x]
        rows.append([round(float(t % 1.0 if loop else t), 4), (G[body][1] - fig.rest[body] - root).round(4).tolist(), q])
    if loop:
        rows.sort(key=lambda r: r[0])
    e = {'action_key': action, 'loop': loop, 'keys': rows}
    if length:
        e['length_key'] = length
    fig.anims[name] = e
    fig.__dict__.setdefault('poses', {})[name] = out
    return e


def travel(fig, name):
    """How far the figure goes in one round of a walk so that the foot on the floor stays where it is; 1 (one round per
    cell, as the original's sprites) for what floats, hops or crawls on its belly."""
    e = fig.poses[name]
    G = [solve(fig, s) for _, s in e]
    t = np.array([a for a, _ in e])
    out = []
    for b in fig.bones[1:]:
        if b.split('.')[0] in ('hand', 'grip') or b.startswith(('wing', 'tail')):
            continue
        p = np.array([g[b][1] for g in G])
        v = np.diff(p[:, 2]) / np.diff(t)
        if p[:, 1].min() < .45 and np.ptp(p[:, 2]) > .12 and (v > 0).any():
            out.append((p[:, 1].min(), float(np.median(v[v > 0]))))
    low = min(out)[0] + .05 if out else 0
    return round(float(np.median([v for y, v in out if y < low])), 2) if out else 1.0


# ---- movements every two-legged figure shares ---------------------------------------------------------------------
HANDS = (('rh', 1), ('lh', -1), ('rg', 1), ('lg', -1))


def breathe(s, d=1.5, bob=.008):
    o = put(s, at_=(0, -bob, 0), chest_=(0, d, 0), head_=(0, -d * .6, 0))
    for k, _ in HANDS:
        if k in s:
            o[k] = (s[k][0], s[k][1] - bob * .5, s[k][2])
    return [(0.0, s), (0.5, o)]


def walk(s, stride=.55, lift=.10, bob=.025, lean=0, twist=8, swing=.10, wide=None, ankle=None, sway=0.0, hold=False, foot=1.0):
    """A cycle of two steps from a neutral pose; forward is -z. swing: how far the hands swing; hold: they stay as they are;
    foot: its size against a man's."""
    keys = []
    ax = {k: (s[k][0] if wide is None else (wide if k == 'rf' else -wide)) for k in ('rf', 'lf')}
    ay = ankle if ankle is not None else min(s['rf'][1], s['lf'][1])
    hx = s['at'][0]
    for i in range(8):
        ph = i / 8.0
        o = dict(s)
        for k, off in (('lf', 0.0), ('rf', 0.5)):
            u = (ph + off) % 1.0
            if u < .5:                                  # on the floor, moving back under the body
                z, y, pitch = stride * (-.5 + 2 * u), 0.0, (10 if u < .06 else (-22 * step(.34, .5, u)))
            else:                                       # swinging forward
                w = (u - .5) * 2
                z, y, pitch = stride * (.5 - w), lift * np.sin(np.pi * w) * (1.25 - .5 * w), -34 * (1 - w) ** 1.5 + 12 * w * w
            o[k] = (ax[k], ay + y + (max(0, -pitch) * .0017 + max(0, pitch) * .0010) * foot, s['at'][2] * .3 + z)
            o[k + 'r'] = (s.get(k + 'r', (0, 0, 0))[0] * .3, pitch, 0)
            o[k + 'p'] = (.12 if k == 'rf' else -.12, 0, -1)
        c = np.cos(2 * np.pi * ph)                      # +1: the left foot in front
        o['at'] = (hx + sway * np.sin(2 * np.pi * ph) * -1, s['at'][1] - bob * (1 + np.cos(4 * np.pi * ph)) * .5, s['at'][2])
        o = put(o, hips_=(-twist * .6 * c, 0, 0), chest_=(twist * 1.2 * c, -lean, 0), head_=(-twist * .6 * c, lean, 0))
        if not hold:
            for k, x in HANDS:
                if k in o:
                    o[k] = (o[k][0], o[k][1] + swing * .12 * abs(c), o[k][2] - x * swing * c)
        keys.append((ph, o))
    return keys


def hit(s, back=.09, d=16):
    """Knocked back at once, then back into the stance."""
    h = put(s, at_=(0, -.04, back), chest_=(6, d, 0), spine_=(0, d * .5, 0), head_=(-6, d * .8, 0))
    for k, x in HANDS:
        if k in h:
            h[k] = (h[k][0] + x * .08, h[k][1] + .06, h[k][2] + back + .05)
    return [(0.0, put(h, at_=(0, .02, -back * .5))), (0.35, h), (1.0, s)]


def fall(s, way='back', flat=.12, spread=.32, legs=.30):
    """Death: a blow, the knees give, the body falls on its back or its face and lies still."""
    sg = 1 if way == 'back' else -1
    H = s['at'][1]
    blow = hit(s)[1][1]
    buckle = put(s, at=(s['at'][0], H * .68, s['at'][2] + .06 * sg), chest_=(8, 14 * sg, 6), head_=(0, 22 * sg, 8))
    for k, x in HANDS:
        if k in s:
            buckle[k] = (x * .34, H * .9, .05 * sg)
            buckle[k[0] + 'hp'] = (x, .2, 1)
    lie = dict(at=(s['at'][0] + .02, flat, s['at'][2] + .10 * sg), lie=(12, 84 * sg, 0), hips=(0, 0, 0), spine=(0, 3 * sg, 2), chest=(0, 4 * sg, 4),
               neck=(0, 0, 0), head=(24, -4 * sg, 10))
    y0 = lie['at'][1]
    # targets are given before the body is laid down: up is along the body
    for k, x in HANDS:
        if k in s:
            lie[k], lie[k[0] + 'hp'] = ((spread + .10, y0 + .42, .05 * sg) if x > 0 else (-spread - .04, y0 + .10, .06 * sg)), (x, -.4, .1 * sg)
    for k, x, y in (('rf', .20, y0 - legs * 2), ('lf', -.15, y0 - legs * 2.1)):
        if k in s:
            lie[k], lie[k + 'p'], lie[k + 'r'] = (x, y, .02), (np.sign(x) * .8, 0, -1), (np.sign(x) * -30, 0, 0)
    half = mix(buckle, lie, .5)
    half['at'] = (half['at'][0], H * .42, half['at'][2])
    return [(0.0, blow), (0.28, buckle), (0.58, half), (0.80, lie), (1.0, lie)]
