"""Bodies, bones and what holds them (plan item 94). The places and poses are the original's; the dead keep some rags here: the men torn
breeches, the women a short torn shift (the owner's word of 2026-12-23: not more than that)."""
import numpy as np

import kit
from heroes import TRUNK, Hero, ab, along, be, both
from kit import SIDES
from mob import blob
from objects_stone import BONE, skull
from sculpt import Fig, Part, euler, fbm, stain, step
from thing import Shape, Thing, worn

OBJECTS = {}
SKIN, SKIN2 = (.56, .47, .29), (.58, .47, .33)
LINEN, GREY, BROWN = (.34, .31, .24), (.17, .17, .175), (.22, .17, .11)
RED, POOL, FRESH = (.20, .018, .014), (.27, .014, .012), (.36, .016, .013)
FLESH, GUT = (.33, .035, .030), (.44, .15, .135)
RUST, IRON = (.25, .085, .050), (.30, .30, .33)


def thing(fn):
    def graded():
        T = fn()
        n = T.name.split('_')[0]
        T.grade = GRADE.get(T.name, GRADE.get(n, (1.0, 1.0)))
        return T
    OBJECTS[fn.__name__] = graded
    return graded


# saturation and gain, measured against the original's pictures
GRADE = {'impaled': (.80, 1.18), 'torn': (.86, 1.18), 'chained': (.80, 1.18), 'beheaded': (.80, 1.10), 'crucifix': (.55, 1.22), 'skull': (.75, .92), 'impaled_skeleton': (.8, 1.0)}


# ---- the dead ----------------------------------------------------------------------------------------------------------------
def joint(s, bone, rad, col):
    """Closes the ankles and wrists when they are bent far."""
    P = Part('joint', 'skin', .6, res=.8)
    for S, _ in SIDES:
        P.el(bone + S, s.r[bone + S], (rad, rad * 1.5, rad), col, .01)
    s.F.bake(P)


def victim(cloth=LINEN, legs=GREY, dress=False, hair='short', hair_col=(.10, .065, .035), skin=SKIN, wounds=(), hem=.54, soak=.66, lower=True, upper=True, head=True):
    """Somebody dead, in what is left of the clothes: torn breeches, or with `dress` a short torn shift off one shoulder.
    wounds: (x, y, z, radius) at rest, blood runs down from them; soak: how little of the rest is stained (0..1).
    lower=False or upper=False: torn in two at the waist."""
    s = Hero('victim', 'x', 6000, .0118, hip=.80, hw=.076, torso=.39, sh=.160, up=.215, fore=.210, spread=.40, aw=.090)
    s.neck = .043
    r = s.r
    kit.trunk(s.flesh, r, .112, .086, .142, .098, col=skin, muscle=.15 if dress else .55, neck=.043)
    kit.limbs(s.flesh, r, .043, .036, .074, .049, col=skin, muscle=.45)
    s.flesh.cut = lambda p, d: d
    W = np.array(wounds, float).reshape(-1, 4)
    half = not (lower and upper)

    def blood(v, n, c, a):
        c = stain(v, c, (.13, .095, .055), .54, .70, 7, 12, .45)                      # dirt
        c = stain(v, c, RED, soak, soak + .08, 9, 5, .85)
        if len(W):
            m = blob(v, wounds, .5)
            run = step(.50, .60, fbm(v * np.array([34, 3.2, 34.]) + 6)) * blob(v, [(x, y - .16, z, 1.9 * q) for x, y, z, q in wounds], .3)
            m = np.maximum(m, run * .9)[:, None]
            c = c * (1 - m) + np.array(FRESH) * (.60 + .8 * fbm(v * 26)[:, None]) * m
        if half:                                                                       # raw at the tear
            m = (step(.94, .86, v[:, 1] + .09 * (fbm(v * 14) - .5)) if upper else step(.90, .96, v[:, 1] + .09 * (fbm(v * 14) - .5)))[:, None]
            c = c * (1 - m) + np.array(FLESH) * (.45 + 1.1 * fbm(v * 32 + 3)[:, None]) * m
        return c
    torn = lambda p, y, k=.10: y + k * (fbm(p * np.array([16, 3, 16.]) + 3) - .5)
    if upper:
        s.layer('arms', 'skin', skin, .0, lambda p: np.minimum(*[np.maximum.reduce([-(p - r['upper_arm.' + S]) @ ((r['hand.' + S] - r['upper_arm.' + S]) / np.linalg.norm(r['hand.' + S] - r['upper_arm.' + S])) - .02, -g * p[..., 0]]) for S, g in SIDES]),
                tuple(b + S for b in ('upper_arm.', 'forearm.') for S in 'LR'), .6, paint=blood)
        s.hands(skin)
        joint(s, 'hand.', .026, skin)
        s.layer('torso', 'skin', skin, .0, lambda p: np.maximum(torn(p, .88, .16) - p[..., 1] if half else (1.02 if dress else .82) - p[..., 1], p[..., 1] - 1.262), TRUNK, .6, paint=blood)
        if dress:
            s.layer('shift', 'cloth', cloth, .014, lambda p: np.maximum.reduce([(torn(p, .95, .16) if half else .74) - p[..., 1], p[..., 1] - 1.155 - .42 * p[..., 0] - .02 * np.sin(p[..., 0] * 60)]), TRUNK, .9, folds=kit.folds(46, .006, 14), paint=blood)
    if lower and half:
        s.layer('waist', 'skin', skin, .0, lambda p: np.maximum(.82 - p[..., 1], p[..., 1] - torn(p, .98, .14)), TRUNK, .5, paint=blood)
    if lower:
        s.layer('legs', 'skin', skin, .0, both(be(hem + .20), ab(.055)), tuple(b + S for b in ('thigh.', 'shin.') for S in 'LR'), .6, paint=blood)
        for S, _ in SIDES:
            Q = Part('foot', 'skin', .6, res=.75)
            kit.foot(Q, r, S, .150, .038, skin)
            Q.cut = lambda p, d: np.maximum(d, .003 - p[..., 1])
            s.F.bake(Q)
        joint(s, 'foot.', .034, skin)
        if dress:
            s.F.bake(kit.skirt(r, 'skirt', 'cloth', cloth, .90, hem, .122, .165, .100, .135, ragged=.30, res=.95, paint=blood))
        else:
            s.layer('breeches', 'cloth', legs, .015, lambda p: np.maximum(torn(p, hem, .16) - p[..., 1], p[..., 1] - .885 - .02 * np.sin(p[..., 0] * 30)), ('hips', 'thigh.L', 'thigh.R', 'shin.L', 'shin.R'), .9, folds=kit.folds(52, .006), paint=blood)
    if head:
        s.head(1.0, hair='long' if hair == 'long' else 'short', hair_col=hair_col, skin=skin, stubble=.5 if hair == 'short' else .0, eye=(.30, .26, .16), white=(.34, .29, .18))
        if hair == 'long':
            o = r['head']
            H = Part('locks', 'hair', .55, res=.9)
            for x, z in ((-.07, .03), (-.03, .07), (.03, .07), (.07, .03)):
                H.rc('head', o + [x, .13, z], o + [x * 1.15, -.16, z + .02], .030, .012, hair_col, .02)
            s.F.bake(H)
    return s.F, r


def pool(T, spots, col=POOL, seed=0):
    """Blood on the floor: (x, z, half width, half depth)."""
    P = Shape('pool', 'liquid', .12, res=1.25)
    for x, z, a, b in spots:
        P.el((x, 0, z), (a, .012, b), col, .03)
    P.cut = lambda p, d: np.maximum(d + .06 * (fbm(p * np.array([8, 0, 8.]) + seed) - .5), -.004 - p[..., 1])
    P.paint = lambda v, n, c, a: np.array(col) * (.75 + .5 * fbm(v * np.array([10, 0, 10.]))[:, None])
    T.bake(P, ao=False)


def hook(T, y, x=0.0, z=0.0, up=.30):
    """What everything hangs from: an iron bracket out of the dark above, a chain down to y."""
    top = y + up
    T.links((x, top, z), (x, y, z), IRON, ln=.075, r=.010, w=.026)
    T.tube([(x - .10, top + .03, z), (x - .04, top + .055, z), (x + .04, top + .055, z), (x + .10, top + .03, z)], [.012, .024, .024, .012], IRON, 'metal', .5, .4)
    for s in (-1, 1):
        T.tube([(x + s * .10, top + .03, z), (x + s * .13, top + .0, z), (x + s * .12, top - .03, z)], [.012, .012, .004], IRON, 'metal', .5, .4, 5)


def pole(T, top=1.72, seed=0, x=0.0, z=0.0):
    P = Shape('pole', 'wood', .7)
    P.rc((x, -.01, z), (x, top, z), .034, .026, RUST, .004)
    P.cut = worn(.010, 16, seed)
    P.paint = lambda v, n, c, a: stain(v * np.array([1, .3, 1.]), stain(v * np.array([1, .3, 1.]), c, (.12, .07, .05), .50, .64, 12, 9, .8), RED, .48, .60, 10, seed, .8)
    T.bake(P)
    for i, y in enumerate((top - .12, top - .40)):                    # iron spikes in the wood
        a = 2.2 * i + seed
        T.tube([(x, y, z), (x + .07 * np.cos(a), y + .015, z + .07 * np.sin(a)), (x + .10 * np.cos(a), y + .05, z + .10 * np.sin(a))], [.012, .010, .003], IRON, 'metal', .5, .4, 5)
    T.links((x, top + .27, z), (x, top - .02, z), IRON, ln=.07, r=.009, w=.024)
    T.tube([(x + .055 * np.cos(t) + .02, top + .32 + .055 * np.sin(t), z) for t in np.linspace(-1.9, 2.6, 9)], np.linspace(.013, .006, 9), IRON, 'metal', .45, .5, 5)


HANG = dict(rfr=(0, -52, 0), lfr=(0, -48, 0), rfp=(.2, 0, -1), lfp=(-.2, 0, -1), rhp=(.5, 0, 1), lhp=(-.5, 0, 1))


def pose(**kw):
    p = dict(HANG)
    p.update(kw)
    return p


def impaled(name, frame, body, p, yaw, at=(0, 0, 0), tris=8000, k=1.06, spots=((0, 0, .26, .16), (.16, .06, .20, .09), (-.18, .05, .10, .06)), pole_at=(0, 0)):
    T = Thing(name, 'cam', .012, tris)
    pole(T, seed=len(name) + int(name[-1]), x=pole_at[0], z=pole_at[1])
    F, _ = body
    T.body(F, p, at=at, yaw=yaw, k=k)
    pool(T, spots, seed=int(name[-1]))
    return T


@thing
def impaled_1():
    """Head down in iron bands."""
    T = Thing('impaled_1', 'cam', .012, 8000)
    pole(T, 1.74, 3, z=.17)
    F, _ = victim(legs=BROWN)
    T.body(F, pose(at=(0, .93, 0), lie=(0, 0, 180), rh=(.135, .84, -.07), lh=(-.135, .84, -.07), rf=(.03, .19, .03), lf=(-.33, .72, -.04), lfp=(-.35, -1, -.5), lfr=(40, -10, 0), rfr=(0, -60, 0), head=(6, 10, 0)), k=1.04)
    for y, w in ((.40, .215), (.66, .235)):
        T.tube([(w * np.cos(t), y + .012 * np.sin(2 * t), .02 + .165 * np.sin(t)) for t in np.linspace(0, 2 * np.pi, 21)[:-1]], .014, IRON, 'metal', .5, .4, 5, True)
    for s in (-1, 1):
        T.tube([(s * .215, .38, .02), (s * .235, .66, .02), (s * .10, .95, .13), (0, 1.12, .17)], .012, IRON, 'metal', .5, .4, 5)
    T.links((-.02, 1.66, .12), (-.03, 1.58, .05), IRON, ln=.06, r=.008, w=.02)
    T.raw = ('tnudem', {'0': 1})
    return T


@thing
def impaled_2():
    b = victim(legs=BROWN, wounds=((-.07, 1.16, .0, .16), (.02, .72, .06, .16)))
    T = impaled('impaled_2', 2, b, pose(at=(.06, .925, -.02), hips=(0, -3, 0), chest=(0, -6, 0), neck=(0, -14, 0), head=(-16, -16, 8), rh=(.22, .80, -.06), lh=(-.13, .80, .0), rf=(.10, .19, .02), lf=(-.05, .21, .06)), 112)
    T.raw = ('tnudem', {'0': 2})
    return T


@thing
def impaled_3():
    b = victim(legs=BROWN, wounds=((0, .84, 0, .19),))
    T = impaled('impaled_3', 3, b, pose(at=(0, 1.10, .02), hips=(0, -90, 0), spine=(0, -14, 0), chest=(0, -30, 0), neck=(0, -4, 0), head=(0, 4, 0), rh=(.14, .20, -.34), lh=(-.13, .16, -.24), rf=(.07, .30, .12), lf=(-.12, .78, .68), lfp=(-.2, -1, -.2), lfr=(0, -80, 0)), 94,
                spots=((0, 0, .24, .15), (.22, .10, .22, .10), (.40, .30, .13, .06), (-.2, .02, .14, .08)))
    T.raw = ('tnudem', {'0': 3})
    return T


@thing
def impaled_4():
    b = victim(cloth=BROWN, legs=GREY, wounds=((0, .92, 0, .18),))
    T = impaled('impaled_4', 4, b, pose(at=(0, 1.02, .16), hips=(0, -66, 0), spine=(0, -8, 0), chest=(0, -4, 0), neck=(0, 6, 0), head=(6, 0, 0), rh=(.16, .56, -.40), lh=(-.15, .52, -.36), rf=(.08, .17, .14), lf=(-.10, .32, .42), lfr=(0, -30, 0), rfr=(0, -14, 0)), 92)
    T.raw = ('tnudem', {'0': 4})
    return T


@thing
def impaled_5():
    b = victim(cloth=LINEN, dress=True, hair='long', hair_col=(.15, .09, .05), wounds=((.05, 1.15, -.04, .15), (.0, .74, -.08, .13)))
    T = impaled('impaled_5', 5, b, pose(at=(-.05, .88, -.04), chest=(0, -3, 0), neck=(0, -10, 0), head=(-14, -18, 20), rh=(.20, .74, -.05), lh=(-.24, .74, -.04), rf=(.075, .16, .0), lf=(-.085, .17, .02)), 4, k=1.02)
    T.raw = ('tnudew', {'0': 1})
    return T


@thing
def impaled_6():
    b = victim(cloth=LINEN, dress=True, hair='long', hair_col=(.20, .085, .045), wounds=((0, .86, -.06, .17),))
    T = impaled('impaled_6', 6, b, pose(at=(0, 1.06, .02), hips=(0, 76, 0), spine=(0, 26, 0), chest=(0, 30, 0), neck=(0, 14, 0), head=(0, 26, 0), rh=(.20, .22, .50), lh=(-.18, .30, .40), rhp=(.4, 1, 0), lhp=(-.4, 1, 0),
                rf=(.16, .14, -.42), lf=(-.22, .32, -.60), rfp=(.2, 1, -.5), lfp=(-.2, 1, -.5), rfr=(-10, -20, 0), lfr=(14, -14, 0)), 78, spots=((0, 0, .26, .15), (.24, .04, .18, .09), (-.34, .03, .09, .04)))
    T.raw = ('tnudew', {'0': 2})
    return T


@thing
def impaled_7():
    b = victim(cloth=LINEN, dress=True, hair='long', hair_col=(.17, .09, .05), wounds=((0, .86, 0, .17), (0, 1.1, .08, .12)))
    T = impaled('impaled_7', 7, b, pose(at=(0, 1.02, .06), hips=(0, -72, 0), spine=(0, -14, 0), chest=(0, -34, 0), neck=(0, -8, 0), head=(0, -6, 0), rh=(.15, .22, -.24), lh=(-.14, .30, -.42), rf=(.08, .17, .20), lf=(-.10, .26, .32), rfr=(0, -20, 0), lfr=(0, -26, 0)), 90)
    T.raw = ('tnudew', {'0': 3})
    return T


def guts(T, a, b, n=3, seed=1, sway=.05, coil=0.0, r=.0155):
    """What hangs out of a torn body: loops from a down to b, with coil > 0 heaped on the floor round b."""
    R = np.random.RandomState(seed)
    a, b = np.array(a, float), np.array(b, float)
    for i in range(n):
        f, g, h = R.uniform(0, 6.28, 3)
        q1, q2 = R.uniform(3, 9, 2)
        e = b + np.array([R.uniform(-1, 1), 0, R.uniform(-1, 1)]) * (coil or sway) * .9
        o = a + np.array([R.uniform(-1, 1), 0, R.uniform(-1, 1)]) * .045
        pts = []
        for u in np.linspace(0, 1, 20):
            w = (.25 + 1.15 * u) * np.sin(np.pi * min(u * 1.02, 1)) ** .5
            back = .07 * w * np.sin(q2 * 2 * u + g)                        # it doubles back on itself here and there
            pts.append(o + (e - o) * u + np.array([sway * 1.5 * w * np.sin(q1 * u + f), back, sway * 1.2 * w * np.cos(q2 * u + h)]))
        if coil:
            c = b + np.array([R.uniform(-1, 1), 0, R.uniform(-1, 1)]) * coil * .7
            q = f
            for u in np.linspace(0, 1, 22)[1:]:
                q += R.uniform(.35, .85)
                k = coil * R.uniform(.45, .85)
                pts.append(np.array([c[0] + k * np.cos(q) + .5 * coil * np.sin(2 * u + g), .016 + .030 * R.rand(), c[2] + .8 * k * np.sin(q) + .5 * coil * np.cos(3 * u + h)]))
        P = np.array(pts)
        for _ in range(2):
            P[1:-1] = P[1:-1] * .5 + (P[:-2] + P[2:]) * .25
        P[:, 1] = np.maximum(P[:, 1], r * .8)
        rr = r * (.85 + .30 * np.sin(np.arange(len(P)) * 1.9 + g)) * R.uniform(.7, 1.2)
        c = np.array(GUT) * R.uniform(.70, 1.10) if i % 3 else np.array(FLESH) * R.uniform(.7, 1.0)
        T.tube(P, rr, tuple(c), 'plain', .22, 0, 5)


def shreds(T, x0, z0, y0, y1, n=9, w=.10, seed=1, col=RED):
    """Strips of torn cloth that hang down from a waist, stiff with blood."""
    R = np.random.RandomState(seed)
    for i in range(n):
        a = 2 * np.pi * (i + .5 * R.rand()) / n
        x, z = x0 + w * np.cos(a), z0 + w * .75 * np.sin(a)
        ln = (y0 - y1) * R.uniform(.45, 1.0)
        wd = R.uniform(.028, .050)
        t = np.array([-np.sin(a), 0, np.cos(a)])
        rows = []
        for u in np.linspace(0, 1, 8):
            m = np.array([x + .05 * u * np.cos(a) + .018 * np.sin(u * 7 + i), y0 - ln * u, z + .05 * u * np.sin(a) + .018 * np.cos(u * 6 + 2 * i)])
            k = wd * (1 - .75 * u ** 1.6)
            rows.append([m - t * k, m + [0, 0, .0], m + t * k])
        c = np.array(col) * R.uniform(.7, 1.3) if R.rand() > .25 else np.array(LINEN) * .7
        T.sheet(rows, .007, tuple(c), 'cloth', .75)


@thing
def torn_1():
    """Hanging by one wrist, the lower half lost in bloody rags."""
    T = Thing('torn_1', 'cam', .012, 8000)
    F, _ = victim(dress=True, hair='long', hair_col=(.17, .12, .07), lower=False, wounds=((0, .80, 0, .22), (.10, 1.0, -.08, .09)))
    P = pose(at=(.10, 1.02, 0), hips=(0, 0, -6), chest=(0, 4, -10), neck=(0, -8, -10), head=(-20, -16, -14), rh=(-.02, 1.97, .0), rhp=(1, .2, .5), lh=(.0, .92, -.10))
    P['rh'], P['lh'], P['rhp'], P['lhp'] = (.30, .98, -.06), (-.06, 1.96, 0), (.6, 0, 1), (-1, .2, .5)
    T.body(F, P, yaw=8, k=1.0)
    shreds(T, .10, .0, 1.02, .30, 9, .085, 3)
    guts(T, (.10, 1.02, 0), (.08, .10, .02), 6, 3, .055, .09)
    hook(T, 1.98, -.06, 0, .10)
    pool(T, ((0, .05, .16, .11), (.24, .0, .22, .06), (.12, .34, .22, .09), (.42, .16, .08, .03)), seed=2)
    T.raw = ('tsoul', {'0': 1})
    return T


@thing
def torn_2():
    """The lower half of one, hung by the ankle, torn at the waist."""
    T = Thing('torn_2', 'cam', .012, 8000)
    F, _ = victim(legs=BROWN, upper=False, head=False, hem=.50, wounds=((.08, .5, 0, .10),))
    T.body(F, pose(at=(.02, 1.02, 0), lie=(10, 0, 180), rf=(.02, .29, .0), lf=(-.40, .66, -.10), lfp=(-.2, -1, -.4), lfr=(50, 0, 0), rfr=(0, -60, 0)), yaw=10, k=1.0)
    guts(T, (.02, .86, .0), (.0, .06, .0), 7, 4, .055, .14)
    hook(T, 1.74, .0, .0, .40)
    pool(T, ((.0, .02, .24, .13), (-.24, .05, .14, .07), (.24, .02, .16, .08), (.05, .22, .16, .06)), seed=4)
    T.raw = ('tsoul', {'0': 2})
    return T


@thing
def torn_3():
    """The lower half of one on a hook."""
    T = Thing('torn_3', 'cam', .012, 7000)
    F, _ = victim(legs=GREY, upper=False, head=False, hem=.52, wounds=((-.08, .70, -.05, .10), (.09, .40, 0, .08)))
    T.body(F, pose(at=(0, 1.16, 0), rf=(.09, .42, .0), lf=(-.09, .40, .04), rfr=(-16, -52, 0), lfr=(16, -52, 0)), yaw=6, k=1.0)
    guts(T, (-.05, 1.30, -.02), (-.15, .92, -.09), 3, 8, .02)
    guts(T, (.02, 1.30, -.04), (.05, 1.02, -.11), 2, 9, .02)
    hook(T, 1.33, .12, 0, .62)
    pool(T, ((-.10, .16, .20, .08), (.22, .22, .14, .06)), seed=6)
    T.raw = ('tsoul', {'0': 3})
    return T


@thing
def torn_4():
    """One body torn in two: the legs hang from the chain, the upper half lies on the floor, the bowels still join them."""
    T = Thing('torn_4', 'cam', .012, 8000)
    F, _ = victim(legs=BROWN, upper=False, head=False, hem=.50, wounds=((-.08, .56, 0, .09),))
    T.body(F, pose(at=(-.02, 1.06, 0), lie=(-16, 0, 180), rf=(-.10, .36, -.03), lf=(-.56, 1.06, -.12), lfp=(-.2, -1, -.2), lfr=(40, -20, 0), rfr=(0, -60, 0)), yaw=-4, k=1.0)
    F, _ = victim(legs=GREY, lower=False, wounds=((.03, 1.12, -.09, .06),))
    T.body(F, dict(at=(-.12, .085, .10), lie=(84, 86, 0), hips=(0, 0, 0), chest=(0, 2, 0), head=(-34, 4, 6), rh=(.52, .32, .02), rhp=(.6, .4, -.8), lh=(-.27, .86, .03), lhp=(-1, .1, .1)), k=1.0)
    guts(T, (-.04, .90, .0), (-.02, .06, .06), 7, 9, .06, .13)
    guts(T, (.06, .09, .08), (-.16, .07, .09), 4, 12, .03)
    hook(T, 1.70, .10, 0, .42)
    pool(T, ((.05, .10, .34, .17), (-.30, .06, .20, .10), (.44, .10, .14, .06), (-.05, .32, .16, .07)), seed=9)
    T.raw = ('tsoul', {'0': 4})
    return T


@thing
def torn_5():
    """Hung up by the clothes, the head sunk on the chest."""
    T = Thing('torn_5', 'cam', .012, 8000)
    F, _ = victim(cloth=LINEN, dress=True, hair='long', hair_col=(.14, .10, .06), wounds=((0, 1.12, -.06, .11), (.09, .36, 0, .10)))
    T.body(F, pose(at=(.10, 1.20, 0), chest=(0, -10, 0), neck=(0, -26, 0), head=(0, -34, 0), rh=(.28, 1.06, -.05), lh=(-.09, 1.06, -.04), rf=(.19, .47, .02), lf=(.02, .44, .0)), yaw=10, k=1.0)
    hook(T, 1.50, -.02, .10, .55)
    pool(T, ((.02, .20, .16, .06), (.32, .06, .12, .06)), seed=11)
    T.raw = ('tsoul', {'0': 5})
    return T


@thing
def torn_6():
    """Both wrists chained, seen from behind, in shreds from the waist down."""
    T = Thing('torn_6', 'cam', .012, 8000)
    F, _ = victim(hair='long', hair_col=(.10, .07, .035), lower=False, wounds=((0, .82, 0, .22),))
    D = .40                                                           # it hangs low: the shreds reach the floor
    T.body(F, pose(at=(0, 1.00 - D, 0), chest=(0, -6, 0), neck=(0, -20, 0), head=(0, -20, 0), rh=(.22, 1.82 - D, .04), lh=(-.24, 1.78 - D, .04), rhp=(1, -.2, -.3), lhp=(-1, -.2, -.3)), yaw=176, k=1.0)
    shreds(T, 0, 0, 1.00 - D, .10, 8, .085, 5)
    guts(T, (0, 1.02 - D, 0), (.02, .05, .02), 7, 6, .050)
    for S in 'RL':
        x, y, z = T.joint['hand.' + S]
        T.tube([(x + .038 * np.cos(t), y - .005, z + .038 * np.sin(t)) for t in np.linspace(0, 2 * np.pi, 11)[:-1]], .013, IRON, 'metal', .5, .4, 5, True)
        T.links((x, y + .02, z), (x * .5, 2.10 - D, .02), IRON, ln=.07, r=.009, w=.024)
    T.tube([(-.20, 2.10 - D, .02), (-.08, 2.125 - D, .02), (.08, 2.125 - D, .02), (.20, 2.10 - D, .02)], [.012, .022, .022, .012], IRON, 'metal', .5, .4)
    pool(T, ((.02, .10, .16, .08), (-.24, .02, .09, .05), (.26, .12, .08, .04)), seed=13)
    T.raw = ('tsoul', {'0': 6})
    return T


@thing
def chained_body():
    T = Thing('chained_body', 'cam', .012, 8000)
    F, _ = victim(cloth=LINEN, dress=True, hair='long', hair_col=(.13, .065, .035), wounds=((-.02, 1.05, -.09, .07),))
    T.body(F, pose(at=(0, .92, 0), hips=(0, 0, 4), chest=(0, 2, -5), neck=(0, -12, 8), head=(14, -18, 10), rh=(.25, 1.73, .0), lh=(-.19, 1.75, .0), rhp=(1, -.3, -.2), lhp=(-1, -.3, -.2), rf=(.06, .20, .0), lf=(-.07, .21, .02)), yaw=10, k=1.0)
    for S in 'RL':
        x, y, z = T.joint['hand.' + S]
        T.links((x, y + .02, z), (x * .55, 2.12, .0), IRON, ln=.07, r=.009, w=.024)
        T.tube([(x + .038 * np.cos(t), y - .005, z + .038 * np.sin(t)) for t in np.linspace(0, 2 * np.pi, 11)[:-1]], .013, IRON, 'metal', .5, .4, 5, True)
    T.tube([(-.20, 2.12, 0), (-.08, 2.145, 0), (.08, 2.145, 0), (.20, 2.12, 0)], [.012, .022, .022, .012], IRON, 'metal', .5, .4)
    T.raw = ('nude2', {'0': 1})
    return T


@thing
def beheaded_body():
    T = Thing('beheaded_body', 'cam', .0125, 7000)
    s = Hero('dead', 'x', 6000, .0118, hip=.80, hw=.080, torso=.40, sh=.180, up=.215, fore=.210, spread=.40, aw=.095)
    s.neck = .048
    r, SK = s.r, (.60, .50, .32)
    kit.trunk(s.flesh, r, .125, .092, .158, .105, col=SK, muscle=.5, neck=.048)
    kit.limbs(s.flesh, r, .050, .041, .080, .054, col=SK, muscle=.5)
    s.flesh.cut = lambda p, d: d
    neck = lambda v, n, c, a: (lambda m: c * (1 - m) + np.array(RED) * m)(np.maximum(step(1.22, 1.27, v[:, 1]), step(.60, .70, fbm(v * 9 + 4)) * .8)[:, None])
    s.layer('body', 'skin', SK, .0, lambda p: np.maximum(p[..., 1] - 1.275, .80 - p[..., 1]), TRUNK + ('neck', 'upper_arm.L', 'upper_arm.R', 'forearm.L', 'forearm.R'), .6, paint=neck)
    s.layer('arms', 'skin', SK, .0, lambda p: np.minimum(*[np.maximum(-g * p[..., 0] + .15, p[..., 1] - 1.26) for S, g in SIDES]), tuple(b + S for b in ('upper_arm.', 'forearm.') for S in 'LR'), .6)
    s.hands(SK)
    wet = lambda v, n, c, a: stain(v, c, (.24, .02, .018), .60, .70, 8, 3, .8)
    s.layer('trousers', 'cloth', (.20, .20, .205), .015, both(be(.90), ab(.20)), ('hips', 'thigh.L', 'thigh.R', 'shin.L', 'shin.R'), .9, folds=kit.folds(52, .006), paint=wet)
    s.boots((.20, .065, .045), .27, .013, wd=.043, ln=.165)
    T.body(s.F, dict(at=(0, .10, -.05), lie=(0, 88, 0), chest=(0, 2, 0), rh=(.44, .02, .02), rhp=(1, 0, .4), lh=(-.30, .26, -.06), lhp=(-1, .3, .3), rf=(.22, -.42, -.02), lf=(-.18, -.52, -.03), rfp=(1, .2, -.6), lfp=(-.6, .1, -1), rfr=(-40, -20, 0), lfr=(30, -20, 0)))
    pool(T, ((.0, .66, .20, .16), (.10, .78, .12, .10), (-.12, .72, .12, .09), (.04, .50, .12, .08)), (.24, .014, .012), 3)
    T.raw = ('decap', {'0/0': 1, '0/-90': 3, '0/180': 5, '0/45': 8})
    return T


# ---- bones -------------------------------------------------------------------------------------------------------------------
def rig(col=(.60, .54, .36), h=.0118):
    r, par = kit.joints(hip=.82, hw=.070, torso=.40, sh=.160, up=.26, fore=.235, knee=.43, kw=.085, ankle=.060, aw=.095, neck=.070, nz=-.01)
    F = Fig('bones', r, par, h=h)
    F.bake(kit.bones(Part('bones', 'bone', .5), r, 1.18, col, w=.108), soft=.006)
    F.bake(kit.skull(Part('skull', 'bone', .45, res=.8), r, 1.02, col), soft=.004)
    return F, r


def lying_skeleton():
    """On its back, the head to -z (the far end), hands on the belly; `at` puts its middle on the floor of a coffin."""
    F, _ = rig((.64, .62, .54), .011)
    P = dict(at=(0, .06, .05), lie=(180, 90, 0), hips=(0, 0, 0), chest=(0, 0, 0), head=(18, -8, 0), rh=(.10, .10, -.12), lh=(-.12, .02, -.12), rhp=(1, 0, .2), lhp=(-1, 0, .2),
             rf=(.12, -.70, -.02), lf=(-.10, -.72, -.02), rfp=(.4, 0, -1), lfp=(-.3, 0, -1), rfr=(-20, 0, 0), lfr=(20, 0, 0))
    return F, P


def bone(P, a, b, r=.014, col=BONE, k=.006):
    """A long bone with knobs."""
    a, b = np.array(a, float), np.array(b, float)
    P.rc(a, b, r, r * .85, col, k)
    d = (b - a) / np.linalg.norm(b - a)
    u = np.cross(d, [.2, 1, .1])
    u /= np.linalg.norm(u)
    for e in (a, b):
        for s in (-1, 1):
            P.el(e + u * s * r * .9, (r * 1.25,) * 3, col, k)


def cage(P, c, yaw, k=1.0, col=BONE):
    """A rib cage lying on the floor."""
    R = euler((yaw, 0, 0))
    q = lambda x, y, z: np.array(c) + R @ (np.array([x, y, z]) * k)
    for i in range(6):
        z = -.13 + .052 * i
        w = .105 * (.72 + .5 * np.sin(np.pi * (.2 + .13 * i)))
        P.chain([[*q(w * np.sin(t), .10 + w * .92 * np.cos(t), z + .02 * np.abs(np.sin(t))), .0095 * k] for t in np.linspace(.35, 2 * np.pi - .35, 11)], col, .004)
    P.rc(q(0, .012, -.16), q(0, .012, .17), .016 * k, .016 * k, col, .008).rc(q(0, .195, -.12), q(0, .20, .02), .013 * k, .010 * k, col, .006)


@thing
def skull_pile():
    T = Thing('skull_pile', 'cam', .0115, 4600, spin=True)
    C = (.56, .50, .33)
    rows = ((0, .0, [(a, .225) for a in range(0, 360, 45)]), (1, .135, [(a, .115) for a in (20, 95, 165, 240, 310)]), (2, .265, [(200, .022)]))
    for lv, y, ring in rows:
        P = Shape('skulls%d' % lv, 'bone', .5, res=.85)
        for i, (a, d) in enumerate(ring):
            t = np.radians(a)
            skull(P, (d * np.cos(t), y, d * np.sin(t)), .98 if lv < 2 else 1.05, yaw=-90 - a + (i * 37 % 40 - 20), pitch=(i * 23 % 24) - 8, col=np.array(C) * (1 + .12 * ((i * 7) % 3 - 1)), jaw=(i % 3 == 0))
        P.cut = lambda p, d: np.maximum(d, -.01 - p[..., 1])
        T.bake(P)
    P = Shape('core', 'bone', .6).el((0, .12, 0), (.17, .12, .17), (.17, .14, .09), .02)
    T.bake(P)
    T.raw = ('skulpile', {'0': 1})
    return T


@thing
def bones():
    """What lies about in the graves and corners."""
    T = Thing('bones', 'cam', .0115, 3600, spin=True)
    P = Shape('bones', 'bone', .55)
    cage(P, (-.12, 0, .06), 35)
    T.bake(P)
    Q = Shape('rest', 'bone', .5, res=.9)
    skull(Q, (.22, .0, -.14), 1.0, 150, 8, jaw=False)
    for a, b in (((.02, .015, -.32), (.30, .015, -.36)), ((.10, .015, .30), (.36, .018, .20)), ((.22, .016, .12), (.34, .016, -.02)), ((-.36, .014, -.12), (-.22, .016, -.30)), ((-.10, .014, .36), (-.32, .016, .30))):
        bone(Q, a, b)
    Q.el((.02, .035, .02), (.075, .035, .045), BONE, .01, (30, 0, 0)).el((.02, .055, .02), (.035, .035, .03), BONE, .01, op='-')
    T.bake(Q)
    return T


@thing
def impaled_skeleton():
    """OBJ_SKSTICK has no picture of its own: a skull on a stake."""
    T = Thing('impaled_skeleton', 'cam', .011, 2400)
    S = Shape('stake', 'wood', .8).rc((0, 0, 0), (.02, 1.02, 0), .034, .018, (.24, .17, .11), .004)
    S.cut = worn(.012, 16)
    T.bake(S)
    K = Shape('skull', 'bone', .5, res=.8)
    skull(K, (.02, .92, -.02), 1.1, 10, -8)
    T.bake(K)
    T.tube([(.036 * np.cos(t), .80 + .012 * t, .036 * np.sin(t)) for t in np.linspace(0, 12, 22)], .008, (.36, .30, .20), 'cloth', .9, 0, 4)
    return T


@thing
def crucifix():
    T = Thing('crucifix', 'cam', .012, 8000)
    W, WD = (.29, .235, .105), (.14, .10, .05)
    S = Shape('cross', 'wood', .8)
    S.rc((0, -.01, .02), (.0, 2.02, .02), .046, .040, W, .004).rc((-.64, 1.56, .0), (.64, 1.58, .0), .036, .034, W, .006)
    S.cut = worn(.016, 13, 4)
    S.paint = lambda v, n, c, a: stain(v * np.array([1, .4, 1.]), c, WD, .50, .62, 11, 6, .7)
    T.bake(S)
    for x in (0,):
        T.tube([(.055 * np.cos(t) * (1 + .15 * np.sin(5 * t)), 1.57 + .05 * np.sin(t * 1.0 + .8), .015 + .055 * np.sin(t)) for t in np.linspace(0, 19, 40)], .008, (.33, .29, .20), 'cloth', .9, 0, 4)
    R = np.random.RandomState(6)
    for x in (-.56, -.50, -.40, .33, .43, .55):                         # ends of rope and cobweb
        T.tube([(x, 1.55, -.03), (x + R.uniform(-.02, .02), 1.48, -.04), (x + R.uniform(-.04, .04), 1.40 - R.uniform(0, .10), -.03)], [.007, .006, .002], (.33, .33, .36), 'cloth', .9, 0, 4)
    T.part('Hanging', only=[0])
    F, _ = rig((.52, .45, .27))
    T.body(F, dict(at=(.02, 1.04, -.09), hips=(8, 0, 3), chest=(0, -4, -3), neck=(0, -14, -6), head=(18, -22, -10), rh=(.60, 1.55, -.05), lh=(-.57, 1.55, -.05), rhp=(.2, -1, .1), lhp=(-.2, -1, .1),
                   rf=(.05, .34, -.07), lf=(-.05, .32, -.07), rfp=(.4, 0, -1), lfp=(-.4, 0, -1), rfr=(-10, -50, 0), lfr=(10, -50, 0)), k=.96)
    T.part('Fallen', only=[1])
    C = (.52, .45, .27)
    P = Shape('cage', 'bone', .5)
    cage(P, (.30, 0, -.04), -20, 1.05, C)
    T.bake(P)
    Q = Shape('fallen', 'bone', .5, res=.9)
    skull(Q, (.60, .0, .20), 1.0, -40, 10, C)
    for a, b in (((-.08, .015, -.34), (-.34, .015, -.46)), ((-.36, .015, -.08), (-.58, .02, .10)), ((.40, .015, -.38), (.16, .015, -.46)), ((-.02, .015, -.52), (-.20, .015, -.64)), ((.62, .015, -.10), (.52, .015, -.32))):
        bone(Q, a, b, .014, C)
    Q.el((-.22, .045, -.24), (.085, .045, .055), C, .01, (30, 0, 0)).el((-.22, .07, -.24), (.04, .045, .035), C, .01, op='-')
    T.bake(Q)
    T.raw = ('cruxsk1', {'0': 1, '1': 15})
    return T
