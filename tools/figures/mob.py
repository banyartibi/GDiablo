"""What the monsters share beyond kit.py: wounds, ribs, mouths, shields, and the usual set of movements."""
import numpy as np

from kit import SIDES, lerp
from pose import breathe, fall, hit, put, table, walk
from sculpt import Part, fbm, step


def standard(F, S, wind, strike, key=.62, after=None, wk=None, death='back', dead=None, hurt=None, sub=2, wb=None, stand=None, hold=.60):
    """The five tables most monsters need, from their measured poses. key: where in the attack the blow lands (the engine's
    strike frame); wb: the pose they walk in, when it is not the one they stand in; hold: when the wind-up is reached."""
    table(F, 'STAND', stand or breathe(S), sub=4, loop=True, length=3.0)
    table(F, 'WALK', walk(wb or S, **dict(dict(foot=1.4), **(wk or {}))), sub=1, loop=True)
    table(F, 'ATTACK', [(0, S), (key * hold, wind), (key * (hold + .14), wind), (key, strike), (min(key + .16, .9), after or strike), (1, S)], sub=sub, action=key)
    table(F, 'GOTHIT', hurt or hit(S), sub=2)
    table(F, 'DEATH', dead or fall(S, death), sub=2)


def rise(S, depth=1.0):
    """Out of the ground: buried, on all fours in the hole, up on the feet."""
    low = put(S, at=(S['at'][0], S['at'][1] * .30, S['at'][2] + .10), hips=(0, -30, 0), spine=(0, -18, 0), chest=(0, -24, 0), head=(0, 30, 0))
    for k, x in (('rh', 1), ('lh', -1), ('rg', 1), ('lg', -1)):
        if k in S:
            low[k] = (x * .30, .16, -.42)
            low.pop(k[0] + 'hd', None)
            low[k[0] + 'hd'] = (x * .3, .15, -1)
    under = {k: ((v[0], v[1] - depth, v[2]) if k in ('at', 'rh', 'lh', 'rg', 'lg', 'rf', 'lf') else v) for k, v in low.items()}
    crouch = put(S, at=(S['at'][0], S['at'][1] * .66, S['at'][2] + .06), chest_=(0, -26, 0), head_=(0, 18, 0))
    return [(0.0, under), (.32, low), (.62, crouch), (1.0, S)]


def blob(v, spots, noise=.35, f=9):
    """0..1: near one of the spots (x, y, z, radius), with a torn edge."""
    m = np.zeros(len(v))
    e = (fbm(v * f + 7) - .5) * noise
    for x, y, z, r in spots:
        d = np.linalg.norm(v - np.array([x, y, z]), axis=1) / r + e * 2
        m = np.maximum(m, step(1.1, .75, d))
    return m


def gore(P, spots, col=(.36, .05, .035), chan=None, dark=.55, f=9):
    """Raw flesh on a part at the given spots; chan: the recolour channel of the wounds."""
    old = P.paint

    def paint(v, n, c, a):
        if old:
            c = old(v, n, c, a)
        m = blob(v, spots, f=f)[:, None]
        k = np.array(col) * (.55 + .9 * fbm(v * 34 + 3)[:, None])
        k = k * (1 - dark * step(.46, .40, fbm(v * 19 + 11))[:, None])
        rim = step(.05, .5, m) * step(.95, .5, m)
        return (c * (1 - m) + k * m) * (1 - .35 * rim)
    P.paint = paint
    if chan is not None:
        def tm(v, t):
            m = blob(v, spots, f=f)
            t = t * (1 - m[:, None])
            t[:, chan] += m
            return t
        P.tintmap = tm
    return P


def claw_paint(col, y=.06):
    """Darker towards the ground: dirt on feet."""
    def paint(v, n, c, a):
        w = step(y * 2, 0, v[:, 1])[:, None] * .5
        return c * (1 - w) + np.array(col) * w
    return paint


def ribs(P, r, w, d, col, n=5, y0=None, y1=None, rad=.010, k=.014, z=.0, bone='chest'):
    """Ribs that show through the skin."""
    top = r['upper_arm.R'][1]
    y0 = y0 if y0 is not None else top - .10
    y1 = y1 if y1 is not None else lerp(r['hips'], r['chest'], .75)[1]
    for i in range(n):
        y = y0 + (y1 - y0) * i / max(n - 1, 1)
        for S, s in SIDES:
            pts = []
            for a in np.linspace(.12, .92, 6):
                th = np.pi * a
                pts.append([s * w * np.sin(th), y - .05 * a, z + d * np.cos(th), rad])
            P.chain(bone, pts, col, k)
    return P


def mouth(P, r, size=1.0, w=.045, at=(0, -.060, -.085), open_=.018, bone='head', teeth=(.80, .74, .56), n=5, gum=(.16, .03, .025), up=True, low=True, fang=1.0):
    """An open mouth with pointed teeth, cut into a head made by kit.head (same origin)."""
    k = size
    o = r[bone] + np.array([0, .105 * k, 0]) + np.array(at) * k
    P.el(bone, o + np.array([0, 0, .004]) * k, np.array([w, open_, .034]) * k, gum, .004 * k, op='-')
    P.el(bone, o + np.array([0, 0, .030]) * k, np.array([w * .9, open_ * .9, .016]) * k, gum, .002 * k)
    for i in range(n):
        x = (i - (n - 1) / 2) / max((n - 1) / 2, 1) * w * .74
        z = .016 * (abs(x) / w) ** 2 * 1.6 - .012
        big = (1.45 if i in (0, n - 1) else 1.0) * fang
        if up:
            P.rc(bone, o + np.array([x, open_ * .95, z]) * k, o + np.array([x, open_ * .95 - .017 * big, z - .002]) * k, .0060 * k, .0014 * k, teeth, .001)
        if low:
            P.rc(bone, o + np.array([x * .92, -open_ * .95, z]) * k, o + np.array([x * .92, -open_ * .95 + .015 * big, z - .002]) * k, .0054 * k, .0013 * k, teeth, .001)
    return P


def disc(F, bone, at, rad, col, rim, boss=None, rings=(), tall=1.0, bulge=.05, kind='wood', paint=None, rough=.6, thick=.016, tint=None, point=0.0):
    """A shield facing -z at `at`: round, or oval when tall > 1, pointed at the bottom when point > 0."""
    at = np.array(at, float)

    def shape(p, rr):
        q = p - at
        x, y = q[..., 0], q[..., 1] / tall
        sq = 1 + point * step(0, -rr, y) * .8
        d = np.sqrt((x * sq) ** 2 + y ** 2)
        z = q[..., 2] + bulge * (1 - (d / rr) ** 2)
        return d, z
    P = Part('shield', kind, rough, 0, tint)
    ext = np.array([rad, rad * tall, bulge + .05])
    P.add(bone, lambda p: (lambda dz: np.maximum(dz[0] - rad, np.abs(dz[1]) - thick))(shape(p, rad)), col, .004, lo=at - ext - .02, hi=at + ext + .02)
    P.paint = paint
    F.bake(P)
    R = Part('rim', 'metal', .45, .55, res=.9)
    R.add(bone, lambda p: (lambda dz: np.maximum(np.abs(dz[0] - rad) - .014, np.abs(dz[1]) - thick * 1.35))(shape(p, rad)), rim, .004, lo=at - ext - .02, hi=at + ext + .02)
    for q in rings:
        R.add(bone, lambda p, q=q: (lambda dz: np.maximum(np.abs(dz[0] - rad * q) - .008, np.abs(dz[1] + thick * .8) - thick * .7))(shape(p, rad)), rim, .004, lo=at - ext - .02, hi=at + ext + .02)
    if boss:
        R.el(bone, at + [0, 0, -bulge - thick * .5], (rad * .20, rad * .20, .032), boss, .008)
    F.bake(R)
    return F


# ---- on four legs -----------------------------------------------------------------------------------------------------
def beast(hips=(.46, .22), chest=(.50, -.12), neck=(.46, -.26), head=(.42, -.38), shoulder=(.085, .44, -.15), elbow=(.12, .25, -.08), wrist=(.12, .055, -.17), hip=(.075, .42, .24), hock=(.11, .20, .36),
          ankle=(.11, .045, .27), tail=(), extra=None):
    """Rest positions of a beast: (height, back) for the body, (out, height, back) for the legs; tail: points (height, back)."""
    r = {'root': (0, 0, 0), 'hips': (0, *hips), 'chest': (0, *chest), 'neck': (0, *neck), 'head': (0, *head), 'jaw': (0, head[0] - .02, head[1] - .01)}
    par = {'root': None, 'hips': 'root', 'chest': 'hips', 'neck': 'chest', 'head': 'neck', 'jaw': 'head'}
    for S, s in SIDES:
        for b, p, q in (('upper_arm.', shoulder, 'chest'), ('forearm.', elbow, 'upper_arm.' + S), ('hand.', wrist, 'forearm.' + S), ('thigh.', hip, 'hips'), ('shin.', hock, 'thigh.' + S), ('foot.', ankle, 'shin.' + S)):
            r[b + S], par[b + S] = (s * p[0], p[1], p[2]), q
    last = 'hips'
    for i, p in enumerate(tail):
        b = 'tail%d' % (i + 1)
        r[b], par[b], last = (0, *p), last, b
    for b, (q, p) in (extra or {}).items():
        r[b], par[b] = tuple(p), q
        if b.endswith('.L'):
            q2 = q[:-1] + 'R' if q.endswith('.L') else q
            r[b[:-1] + 'R'], par[b[:-1] + 'R'] = (-p[0], p[1], p[2]), q2
    return {b: np.array(p, float) for b, p in r.items()}, par


def trot(S, stride=.36, lift=.08, bob=.02, sway=5, lag=.06, tail=0, nod=4):
    """Four legs, the diagonal pairs together."""
    keys = []
    for i in range(8):
        ph = i / 8
        o = dict(S)
        for k, off in (('lh', 0.0), ('rf', lag), ('rh', .5), ('lf', .5 + lag)):
            u = (ph + off) % 1.0
            if u < .5:
                z, y = stride * (-.5 + 2 * u), 0.0
            else:
                w = (u - .5) * 2
                z, y = stride * (.5 - w), lift * np.sin(np.pi * w)
            o[k] = (S[k][0], S[k][1] + y, S[k][2] + z)
            if k in ('rf', 'lf'):
                o[k + 'r'] = (S.get(k + 'r', (0, 0, 0))[0], -25 * np.sin(np.pi * max(0, (u - .4) / .6)) if u > .4 else 0, 0)
        c, s2 = np.cos(2 * np.pi * ph), np.cos(4 * np.pi * ph)
        o['at'] = (S['at'][0], S['at'][1] - bob * (1 + s2) * .5, S['at'][2])
        o = put(o, hips_=(sway * c, 0, 0), chest_=(-sway * 1.6 * c, 0, 0), head_=(sway * .6 * c, nod * s2, 0))
        for j in range(1, 4):
            if tail:
                o = put(o, **{'tail%d_' % j: (tail * np.sin(2 * np.pi * (ph - j * .16)), 0, 0)})
        keys.append((ph, o))
    return keys


def roll_over(S, flat=.16, side=1, legs=1.0, tail=None):
    """A beast's death: the legs give way, it rolls on its back and its legs stay in the air."""
    H = S['at'][1]
    blow = put(S, at_=(0, .03, .10), chest_=(0, 14, 0), head_=(0, 20, 10))
    down = put(S, at=(0, H * .55, S['at'][2] + .04), hips=(0, 0, 30 * side), chest_=(0, -6, 10), head_=(0, -10, 14))
    lie = dict(S)
    lie.update(at=(S['at'][0], flat, S['at'][2]), lie=(8, 0, 168 * side), hips=(0, 4, 0), chest=(0, 8, 0), head=(16, 34, 10))
    y0 = flat
    for k, x in (('rh', 1), ('lh', -1), ('rf', 1), ('lf', -1)):
        dx = .05 if k in ('rh', 'lf') else -.02
        lie[k] = (S[k][0] * 1.25 + dx * x, y0 - (H - S[k][1]) * .86 * legs - .03 * (k in ('rh', 'rf')), S[k][2] * .85 + (.05 if k == 'lh' else 0))
        lie[k + 'r'] = (0, -40, 0)
    if tail:
        lie.update(tail)
    half = put(down, at=(0, H * .48, S['at'][2]), lie=(4, 0, 84 * side))
    down['lie'] = (0, 0, 8 * side)
    return [(0, put(S, lie=(0, 0, 0))), (.12, put(blow, lie=(0, 0, 0))), (.34, down), (.55, half), (.78, lie), (1, lie)]


def spikes(P, bones, pts, n, ln, rad, col, tint=None, lean=.4, k=.006, width=1):
    """A row of spikes along a line of points [x, y, z] (a spine), each on the nearest bone given as (bone, rest)."""
    pts = np.array(pts, float)
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    for i in range(n):
        u = d[-1] * i / max(n - 1, 1)
        q = np.array([np.interp(u, d, pts[:, a]) for a in range(3)])
        b = min(bones, key=lambda x: np.linalg.norm(x[1] - q))[0]
        sz = .55 + .45 * np.sin(np.pi * (i + .6) / n)
        P.rc(b, q - [0, .010, 0], q + np.array([0, ln, ln * lean]) * sz, rad * sz * width, .0015, col, k, tint=tint)
    return P


# ---- stone and robes --------------------------------------------------------------------------------------------------
class Cells:
    """A net of cracks in space: how far a point is from the nearest one (Voronoi cells round fixed random points)."""

    def __init__(s, lo, hi, n, seed=3):
        from scipy.spatial import cKDTree
        s.tree = cKDTree(np.random.default_rng(seed).uniform(lo, hi, (n, 3)))

    def __call__(s, p):
        d, _ = s.tree.query(p.reshape(-1, 3), k=2)
        return ((d[:, 1] - d[:, 0]) * .5).reshape(p.shape[:-1])


def crust(base, cells, thick, col, crack=.010, kind='rock', rough=.85, tint=None, res=1.0, paint=None):
    """Plates over a body with open cracks between them."""
    from kit import over
    P = over(base, 'crust', kind, col, thick, lambda p: np.full(p.shape[:-1], -1.0), rough=rough, tint=tint, res=res, paint=paint)

    def cut(p, d):
        c = cells(p)
        d = d - thick + .5 * thick * step(.035, crack, c)
        return np.maximum(d, (crack + .006 * (fbm(p * 23) - .5) - c))
    P.cut = cut
    return P


def sleeve(r, S, col, r0=.050, r1=.085, to=1.93, kind='cloth', drop=.05, tint=None, rough=.75, thick=.010):
    """A wide sleeve, open at the wrist."""
    s = -1 if S == 'L' else 1
    a, b, c = r['upper_arm.' + S], r['forearm.' + S], r['hand.' + S]
    e = lerp(b, c, to - 1)
    P = Part('sleeve', kind, rough, 0, tint)
    P.rc('upper_arm.' + S, a + [-s * .02, 0, 0], b, r0 * 1.15, r0, col, .02).rc('forearm.' + S, b, e, r0, r1, col, .02)
    P.rc('forearm.' + S, lerp(b, e, .5), e + np.array([0, -drop * .35, drop]), r0 * .8, r1 * .72, col, .03)
    u = (e - b) / np.linalg.norm(e - b)

    def cut(p, d):
        d = d + .004 * np.sin((p @ np.array([31., 9, 53])) + 3 * np.sin(p[..., 1] * 20))
        along = (p - e) @ u
        return np.maximum(np.maximum(d, along), -(np.maximum(d + thick, -along - .10)))
    P.cut = cut
    return P


# ---- wings ------------------------------------------------------------------------------------------------------------
def flap(p, up, tip, dy=0.0, back=0, lean=0):
    """Both wings of a pose: up = how far the arm of the wing is raised, tip = the hand after it, back = swept back,
    lean = tipped back against a body that leans forward. dy lifts the whole figure."""
    return put(p, at_=(0, dy, 0), **{'wing__R': (-back, lean, up), 'wing__L': (back, lean, -up), 'wing2__R': (0, 0, tip), 'wing2__L': (0, 0, -tip)})


def edged(col, w=.012, trim=None):
    """Paint: a bright rim along the cut edge given by trim (points -> distance, 0 at the edge)."""
    def paint(v, n, c, a):
        m = step(-w * 1.25, -w * .8, trim(v))[:, None]
        return c * (1 - m) + np.array(col) * (.75 + .5 * fbm(v * 40)[:, None]) * m
    return paint


def lizard_head(P, o, k, col, lit, eye=(1.0, .70, .15), ln=1.0, open_=.5, teeth=(.84, .80, .64), dark=(.12, .03, .025), bone='head', tint=None, te=-1):
    """A long-jawed demon's head round the point o, looking at -z; k = its size, ln = the length of the snout, open_ = the
    mouth. The lower jaw hangs on the same bone."""
    def q(x, y, z):
        return o + np.array([x, y, z * (ln if z < 0 else 1)]) * k
    e = open_
    P.el(bone, q(0, .02, .0), np.array([.078, .078, .095]) * k, col, .03 * k, tint=tint)
    P.rc(bone, q(0, .010, -.05), q(0, -.012, -.170), .056 * k, .036 * k, col, .025 * k, tint=tint)
    P.el(bone, q(0, .052, -.068), np.array([.066, .016, .042]) * k, lit, .014 * k, tint=tint)
    P.rc(bone, q(0, -.052, .0), q(0, -.060 - .060 * e, -.140), .046 * k, .026 * k, col, .012 * k, tint=tint)
    P.el(bone, q(0, -.040 - .020 * e, -.120), np.array([.042, .008 + .024 * e, .066]) * k, dark, .004 * k, op='-', tint=te)
    for s in (-1, 1):
        P.el(bone, q(s * .044, .024, -.092), np.array([.017, .011, .015]) * k, dark, .004 * k, op='-', tint=te)
        P.el(bone, q(s * .041, .024, -.086), np.array([.013, .010, .011]) * k, eye, .001 * k, tint=te)
        P.el(bone, q(s * .018, .010, -.200), np.array([.008, .007, .010]) * k, dark, .002 * k, op='-', tint=te)
        P.el(bone, q(s * .060, -.030, -.010), np.array([.024, .040, .040]) * k, col, .02 * k, tint=tint)
        for i in range(5):
            x, z = s * (.034 - .0035 * i), -.070 - .026 * i
            big = 1.5 if i in (1, 4) else 1.0
            P.rc(bone, q(x, -.026, z), q(x, -.026 - .024 * big, z - .003), .0075 * k, .0012, teeth, .001, tint=te)
            if i < 4:
                P.rc(bone, q(x * .92, -.064 - .045 * e * (i / 4 + .5), z), q(x * .92, -.040 - .045 * e * (i / 4 + .5), z - .003), .0068 * k, .0012, teeth, .001, tint=te)
    return P


# ---- long bodies ------------------------------------------------------------------------------------------------------
class Line:
    """The middle line of a worm or a tail: points [x, y, z, r]; along(p) = how far along it the nearest place lies."""

    def __init__(s, pts):
        s.L = np.array(pts, float)
        s.seg = np.r_[0, np.cumsum(np.linalg.norm(np.diff(s.L[:, :3], axis=0), axis=1))]

    def along(s, p):
        q = p.reshape(-1, 3)
        best, at = np.full(len(q), 1e9), np.zeros(len(q))
        for i in range(len(s.L) - 1):
            a, d = s.L[i, :3], s.L[i + 1, :3] - s.L[i, :3]
            t = np.clip(((q - a) @ d) / (d @ d), 0, 1)
            e = np.linalg.norm(q - a - t[:, None] * d, axis=1)
            m = e < best
            best[m], at[m] = e[m], (s.seg[i] + t * (s.seg[i + 1] - s.seg[i]))[m]
        s.far = best.reshape(p.shape[:-1])       # how far off the line the last asked places lie
        return at.reshape(p.shape[:-1])


def limb(P, names, pts, col, knob=1.25, tint=None, k=.012):
    """A jointed insect's leg: pts [x, y, z, r] with a knob at every joint; names = the bone of each segment."""
    for i, (u, v) in enumerate(zip(pts, pts[1:])):
        b = names[min(i, len(names) - 1)]
        P.rc(b, u[:3], v[:3], u[3], (u[3] + v[3]) * .5 if i < len(pts) - 2 else v[3], col, k, tint=tint)
        if knob and i:
            r = u[3] * knob
            P.el(b, u[:3], (r, r, r), col, k, tint=tint)
    return P
