"""Chests, barrels, furniture, racks, levers, banners (plan item 94)."""
import numpy as np

from objects_stone import BONE, OBJECTS as _S, skull
from sculpt import Fig, Part, box, euler, fbm, stain, step
from thing import Shape, Thing, arc, cracks, worn

OBJECTS = {}
IRON, IRON_LIT = (.22, .22, .225), (.38, .38, .39)
MAHOG, MAHOG_D = (.17, .065, .055), (.075, .028, .024)
# saturation and gain, measured against the original's pictures
GRADE = {'chest_small': (.92, 1.08), 'chest_iron': (.5, 1.22), 'chest_large': (.72, 1.42), 'barrel': (1.0, 1.0), 'urn': (.6, 1.6), 'pod': (.75, 1.25), 'bookcase': (.95, 1.25), 'low_shelf': (.9, 1.12),
         'weapon_rack': (.85, 1.12), 'armor_stand': (.85, 1.35), 'lever': (.6, 1.05), 'skull_lever': (.72, 1.05), 'banner': (1.05, 1.15)}
SIZE = {'barrel': 1.27, 'urn': 1.36, 'pod': 1.42, 'bookcase': .92, 'weapon_rack': .93, 'crypt_lever': 1.38}


def thing(fn):
    def graded():
        T = fn()
        T.grade, T.size = GRADE.get(T.name, (1.0, 1.0)), SIZE.get(T.name, 1.0)
        return T
    OBJECTS[fn.__name__] = graded
    return graded


def planks(pitch, axis=1, col=(.03, .02, .015), w=.035, amount=.75):
    """Dark joints between boards across an axis of the object."""
    def paint(v, n, c, a):
        u = np.abs(np.mod(v[:, axis] / pitch + .5, 1) - .5)
        m = step(w, w * .4, u)[:, None] * amount
        k = np.floor(v[:, axis] / pitch + .5)
        c = c * (.86 + .28 * np.mod(np.sin(k * 12.9) * 43.7, 1))[:, None]
        return c * (1 - m) + np.array(col) * m
    return paint


# ---- chests ------------------------------------------------------------------------------------------------------------------
def chest(name, w, d, h, dome, wood, trim, raw, metal=.0, boards=.07, inside=(.05, .035, .025), band=(), back=68, kind='wood', lock=None, tris=2600):
    """w along the front, d deep, h the box; dome: the lid's rise. The front looks to the lower left (+z)."""
    T = Thing(name, 'left', .0088, tris)
    W, D = w / 2, d / 2
    e = .020
    B = Shape('box', kind, .7, metal)
    B.bx((0, h / 2, 0), (W, h / 2, D), wood, rnd=.006).bx((0, h * .56 + .02, 0), (W - .035, h * .52, D - .035), inside, op='-', rnd=.004)
    B.cut = worn(.004, 18)
    pl = planks(boards, 1)
    B.paint = pl
    T.bake(B)
    M = Shape('trim', 'metal', .5, .35)
    for x in (-W, W):
        for z in (-D, D):
            M.bx((x, h / 2, z), (e, h / 2, e), trim, rnd=.006)
    for y in (e * .9, h - e * .6):
        for s in (-1, 1):
            M.bx((0, y, s * D), (W, e * .8, e * .72), trim, rnd=.005).bx((s * W, y, 0), (e * .72, e * .8, D), trim, rnd=.005)
    for x in band:
        for s in (-1, 1):
            M.bx((x, h / 2, s * D), (e * .9, h / 2, e * .55), trim, rnd=.004)
    M.cut = worn(.003, 20, 2)
    T.bake(M)
    G = np.array(lock or trim) * 1.25
    for s in (-1, 1):                                                 # a plate with a ring at each end
        T.blade([(-.055, -.05, 1), (.055, -.05, 1), (.055, .05, 1), (-.055, .05, 1)], (s * (W + .012), h * .52, 0), (90, 0, 0), .010, tuple(np.array(trim) * .8), .5, .4)
        T.tube([(s * (W + .030), h * .54 + .030 * np.sin(t) - .02, .034 * np.cos(t)) for t in np.linspace(0, 2 * np.pi, 11)[:-1]], .008, tuple(G * .8), 'metal', .4, .5, 5, True)
    T.blade([(-.035, -.045, 1), (.035, -.045, 1), (.042, .03, 1), (-.042, .03, 1)], (0, h - .05, -(D + .020)), (0, 0, 0), .010, tuple(G), .4, .5)
    T.part('Lid', poses=[((0, 0, 0), (0, 0, 0)), ((0, 0, 0), (0, back, 0))], pivot=(0, h, D))
    L = Shape('lid', kind, .7, metal)
    A = [(z, y) for z, y in arc(0, 0, D, 0, 180, 15, dome)]
    I = [(z, y) for z, y in arc(0, -.004, D - .035, 0, 180, 15, max(dome - .035, .02))]
    L.prism(A, (0, h + .004, 0), W, wood, axis='x', rnd=.005).prism(I, (0, h - .008, 0), W - .035, inside, axis='x', op='-', rnd=0)
    L.cut = worn(.004, 18, 5)
    L.paint = planks(boards, 2) if dome < .12 else (lambda v, n, c, a: planks(.20, 1)(np.stack([v[:, 0], np.arctan2(v[:, 1] - h, v[:, 2]), v[:, 2]], 1), n, c, a))
    T.bake(L)
    N = Shape('ltrim', 'metal', .5, .35)
    for x in (-W, W) + tuple(band):
        o, r = [(z * 1.0, y) for z, y in arc(0, 0, D + e * .5, 0, 180, 15, dome + e * .5)], [(z, y) for z, y in arc(0, 0, D - e * .8, 180, 0, 15, max(dome - e * .8, .01))]
        N.prism(o + r, (x, h + .004, 0), e * .85, trim, axis='x', rnd=.003)
    for s in (-1, 1):
        N.bx((0, h + .016, s * D), (W, e * .7, e * .7), trim, rnd=.005)
    if dome < .12:
        N.bx((0, h + dome, 0), (W, e * .5, e * .8), trim, rnd=.004)
    N.cut = worn(.003, 20, 3)
    T.bake(N)
    T.blade([(-.030, -.055, 1), (.030, -.055, 1), (.036, .055, 1), (-.036, .055, 1)], (0, h + .035, -(D + .030)), (0, 0, 0), .009, tuple(G), .4, .5)
    T.tube([(.018 * np.cos(t), h - .035 + .022 * np.sin(t), -(D + .048)) for t in np.linspace(0, 2 * np.pi, 9)[:-1]], .007, tuple(G), 'metal', .4, .5, 5, True)
    T.raw = (raw, {'0/0': 1, '1/0': 3, '0/90': 4, '1/90': 6})
    return T


@thing
def chest_small():
    return chest('chest_small', .46, .34, .20, .07, (.24, .075, .035), (.36, .28, .15), 'chest1', boards=.10, inside=(.12, .05, .025))


@thing
def chest_iron():
    return chest('chest_iron', .52, .40, .24, .19, (.25, .25, .265), (.33, .33, .345), 'chest2', metal=.45, boards=.30, inside=(.07, .07, .08), kind='metal', lock=(.38, .32, .16))


@thing
def chest_large():
    return chest('chest_large', .74, .50, .31, .175, (.24, .185, .085), (.17, .13, .065), 'chest3', boards=.11, inside=(.095, .070, .040), band=(-.12, .12), lock=(.42, .35, .18), tris=3200)


# ---- barrels, pods, urns -------------------------------------------------------------------------------------------------------
@thing
def barrel():
    T = Thing('barrel', 'cam', .0105, 2500, spin=True)
    W, H = (.27, .085, .040), (.30, .23, .12)
    T.part('Whole', only=[0])
    S = Shape('staves', 'wood', .7)
    prof = [(.185, 0), (.205, .10), (.222, .24), (.226, .34), (.222, .46), (.205, .58), (.182, .68), (.165, .68), (.165, .655), (.05, .655)]
    S.lathe(prof, W, rnd=.004)

    def stave(v, n, c, a):
        t = np.arctan2(v[:, 2], v[:, 0]) / (2 * np.pi) * 16
        u = np.abs(np.mod(t + .5, 1) - .5)
        side = np.hypot(v[:, 0], v[:, 2]) > .160
        u = np.where(side, u, np.abs(np.mod(v[:, 0] / .085 + .5, 1) - .5))
        k = np.where(side, np.floor(t + .5), np.floor(v[:, 0] / .085 + .5) + 40)
        m = step(.07, .025, u)[:, None] * .8
        return c * (.80 + .42 * np.mod(np.sin(k * 12.9) * 43.7, 1))[:, None] * (1 - m) + np.array([.03, .012, .008]) * m
    S.paint = stave
    S.cut = worn(.003, 16)
    T.bake(S)
    B = Shape('hoops', 'metal', .55, .35)
    for y, r in ((.135, .226), (.525, .228), (.660, .198), (.024, .201)):
        B.lathe([(r - .02, y - .022), (r, y - .020), (r, y + .020), (r - .02, y + .022)], H, rnd=.002)
    B.cut = worn(.002, 20)
    T.bake(B)
    T.part('Broken', only=[1], scale=1.25)
    R = np.random.RandomState(12)
    for i in range(15):                                               # staves on the floor
        a, d = R.uniform(0, 2 * np.pi), R.uniform(.05, .40)
        ln, w = R.uniform(.10, .24), R.uniform(.026, .038)
        c = np.array([d * np.cos(a), .018 + .045 * R.rand() * (d < .22), d * np.sin(a)])
        T.blade([(-w, -ln, .8), (w * .3, -ln * R.uniform(.8, 1.1), .5), (w, -ln * .8, .8), (w, ln * .9, .8), (0, ln * R.uniform(.9, 1.15), .4), (-w, ln * .8, .8)], c, (np.degrees(R.uniform(0, 6)), 90 + R.uniform(-14, 14), 0), .012, tuple(np.array(W) * R.uniform(.7, 1.35)), .7, 0,
                paint=lambda v, c: c * (.55 + .9 * fbm(v * np.array([40, 40, 40.]))[:, None]))
    for x, z, r, a0, a1 in ((.12, -.06, .20, .3, 3.6), (-.16, .10, .20, 2.5, 6.3)):
        T.tube([(x + r * np.cos(t), .022 + .05 * np.sin(t * 1.5) ** 2, z + r * np.sin(t)) for t in np.linspace(a0, a1, 12)], .012, H, 'metal', .55, .35, 4)
    T.raw = ('barrel', {'0': 1, '1': 9})
    return T


@thing
def urn():
    T = Thing('urn', 'cam', .0095, 2500, spin=True)
    C, L = (.165, .185, .165), (.27, .29, .27)
    T.part('Whole', only=[0])
    S = Shape('urn', 'metal', .28, .28)
    S.lathe([(.115, 0), (.135, .02), (.12, .05), (.165, .13), (.198, .24), (.205, .32), (.185, .40), (.13, .45), (.105, .475), (.115, .50), (.135, .515), (.130, .56), (.10, .60), (.055, .625), (.03, .628)], C, rnd=.004, flute=(12, .012, .07, .24))
    for i in range(10):                                               # a band of leaves on the shoulder
        t = 2 * np.pi * i / 10
        S.rc((.200 * np.cos(t), .27, .200 * np.sin(t)), (.182 * np.cos(t + .12), .395, .182 * np.sin(t + .12)), .008, .018, L, .006)
    S.cut = worn(.003, 16)
    T.bake(S)
    T.part('Broken', only=[1], scale=1.55)
    R = np.random.RandomState(5)
    P = Shape('half', 'metal', .28, .28).el((.02, .115, .03), (.165, .175, .165), C, .01, (0, 60, 20)).el((.02, .13, .03), (.145, .155, .145), (.07, .08, .07), .01, (0, 60, 20), '-')
    P.cut = lambda p, d: np.maximum.reduce([d, .004 - p[..., 1], p[..., 1] - .14 - .09 * (fbm(p * 11 + 2) - .5) * 2 - .10 * p[..., 0]])
    T.bake(P)
    Q = Shape('shards', 'metal', .28, .28, res=.95)
    for i in range(13):
        a, d = R.uniform(0, 2 * np.pi), R.uniform(.20, .42)
        Q.el((d * np.cos(a), .022, d * np.sin(a)), (R.uniform(.03, .07), .012, R.uniform(.02, .05)), np.array(C) * R.uniform(.8, 1.6), .004, (R.uniform(0, 180), R.uniform(-26, 26), 0))
    T.bake(Q)
    T.raw = ('urn', {'0': 1, '1': 10})
    return T


@thing
def pod():
    T = Thing('pod', 'cam', .0105, 2500, spin=True)
    C, L = (.24, .18, .085), (.42, .34, .17)
    T.part('Whole', only=[0])
    S = Shape('pod', 'plain', .30)
    S.el((0, .24, 0), (.19, .205, .19), (.10, .075, .035), .01)
    n = 34
    for i in range(n):                                                # bumps all over
        y = 1 - 2 * (i + .5) / n
        t = i * 2.39996
        q = np.array([np.sqrt(1 - y * y) * np.cos(t), y, np.sqrt(1 - y * y) * np.sin(t)])
        if y > -.8:
            S.el(np.array([0, .24, 0]) + q * [.178, .19, .178], (.052, .052, .052), C if i % 3 else L, .006)
    for i in range(8):                                                # roots that hold it
        a = 2 * np.pi * i / 8 + .2
        S.chain([[.10 * np.cos(a), .06, .10 * np.sin(a), .034], [.20 * np.cos(a + .2), .03, .20 * np.sin(a + .2), .028], [.28 * np.cos(a), .012, .28 * np.sin(a), .010]], (.30, .25, .13), .015)
    T.bake(S)
    T.part('Broken', only=[1], scale=1.55)
    F = (.50, .20, .19)
    B = Shape('skin', 'skin', .28)
    B.el((0, .07, 0), (.21, .13, .21), F, .02).el((0, .10, 0), (.16, .13, .16), (.09, .02, .02), .02, op='-')
    for i in range(11):
        a = 2 * np.pi * i / 11
        k = .28 + .12 * ((i * 7) % 5) / 5
        B.chain([[.16 * np.cos(a), .10, .16 * np.sin(a), .040], [.24 * np.cos(a + .1), .05, .24 * np.sin(a + .1), .032], [k * np.cos(a), .010, k * np.sin(a), .010]], F, .02)
    B.cut = lambda p, d: np.maximum(d + .05 * (fbm(p * 12 + 4) - .5), .002 - p[..., 1])
    B.paint = lambda v, n, c, a: stain(v, stain(v, c, (.46, .42, .05), .54, .64, 13, 3, .85), (.12, .02, .02), .58, .68, 10, 9, .8)
    T.bake(B)
    R = np.random.RandomState(3)
    for i in range(26):                                               # what it spat out
        a, d = R.uniform(0, 2 * np.pi), R.uniform(.26, .56)
        ln, w = R.uniform(.02, .07), R.uniform(.010, .024)
        T.blade([(-ln, 0, .2), (-ln * .3, -w, .4), (ln * .6, -w * .8, .4), (ln, 0, .2), (ln * .5, w, .4), (-ln * .4, w * .8, .4)], (d * np.cos(a), .012, d * np.sin(a)), (-np.degrees(a), 90, 0), .010, tuple(np.array((.50, .44, .13)) * R.uniform(.7, 1.2)), .25, 0)
    T.raw = ('l6pod1', {'0': 1, '1': 9})
    return T


# ---- shelves -------------------------------------------------------------------------------------------------------------------
def books(T, x0, x1, y, z, h, R, fill=.92, skulls=True):
    """A row of books (and now and then a skull) on a shelf from x0 to x1, their backs to -z."""
    cols = ((.30, .055, .035), (.22, .085, .035), (.36, .25, .10), (.16, .035, .030), (.42, .05, .04), (.25, .20, .13), (.10, .075, .06))
    x = x0
    V, N, C, F = [], [], [], []
    K = Shape('shelfskull', 'bone', .5, res=.9)
    while x < x1 - .02:
        if skulls and R.rand() < .05 and x < x1 - .10:
            skull(K, (x + .05, y, z + .04), .62, 0, 0, (.62, .60, .54), jaw=False)
            x += .105
            continue
        w = R.uniform(.022, .046)
        if R.rand() > fill:
            x += w
            continue
        hh, dd = h * R.uniform(.66, .92), R.uniform(.10, .13)
        c = np.array(cols[R.randint(len(cols))]) * R.uniform(.75, 1.25)
        lean = R.uniform(-.02, .02)
        lo, hi = np.array([x + .001, y, z + R.uniform(0, .02)]), np.array([min(x + w, x1), y + hh, z + dd])
        q = [np.array([(lo, hi)[i][0] + lean * j, (lo, hi)[j][1], (lo, hi)[k][2]]) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
        for f, n in (((0, 2, 6, 4), (0, 0, -1)), ((2, 3, 7, 6), (0, 1, 0)), ((0, 1, 3, 2), (-1, 0, 0)), ((4, 6, 7, 5), (1, 0, 0))):
            b = len(V)
            V += [q[i] for i in f]
            N += [n] * 4
            C += [c * (1.0 if n[2] else .65) * (1.0 if q[i][1] > y + .02 else .55) for i in f]
            F += [[b, b + 1, b + 2], [b, b + 2, b + 3]]
        x += w
    if K.sh:
        T.bake(K, ao=False)
    f = T.cur['fig']
    T._low()
    F = np.array(F)
    V, N = np.array(V), np.array(N, float)
    g = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    flip = (g * N[F[:, 0]]).sum(1) < 0
    F[flip] = F[flip][:, ::-1]
    f._push(V, N, np.clip(np.array(C), 0, 1), np.ones((len(V), 1)), F, np.zeros((len(V), 4)), [.7, 0, 0, 3 / 16.0])


@thing
def bookcase():
    T = Thing('bookcase', 'right', .0125, 5200)
    S = Shape('case', 'wood', .6)
    z0, z1 = -.10, .20                                                # front and back
    zc, zd = (z0 + z1) / 2, (z1 - z0) / 2
    for s in (-1, 1):
        S.bx((s * .46, .68, zc), (.035, .68, zd), MAHOG, rnd=.006).bx((s * .46, .03, zc - .01), (.048, .03, zd + .02), MAHOG, rnd=.006)
    S.bx((0, .70, z1 - .015), (.46, .68, .015), MAHOG_D, rnd=.003)
    for y in (.06, .30, .54, .78, 1.02):
        S.bx((0, y, zc), (.44, .016, zd - .01), MAHOG, rnd=.004)
    S.bx((0, 1.26, zc), (.44, .02, zd - .01), MAHOG, rnd=.004)
    S.bx((0, 1.375, zc), (.535, .032, zd + .035), (.21, .08, .068), rnd=.010).prism(arc(0, 0, .42, 0, 180, 15, .20), (0, 1.39, zc), zd, (.20, .075, .062), rnd=.008)
    S.cut = worn(.003, 15)
    T.bake(S)
    T.part('Books', only=[0])
    R = np.random.RandomState(9)
    for y in (.078, .318, .558, .798, 1.038):
        books(T, -.42, .42, y, z0 + .02, .22, R)
    T.raw = ('bcase', {'0/0': 3, '1/0': 1, '0/-90': 4, '1/-90': 2})
    return T


@thing
def low_shelf():
    T = Thing('low_shelf', 'right', .011, 4600)
    S = Shape('shelf', 'wood', .6)
    for x in (-.55, .55):
        for z in (-.13, .13):
            S.rc((x, 0, z), (x, .66, z), .026, .026, MAHOG, .004).el((x, .69, z), (.032, .030, .032), MAHOG, .006)
    for y in (.10, .32, .54):
        S.bx((0, y, 0), (.55, .014, .13), MAHOG, rnd=.004)
    S.cut = worn(.003, 15)
    T.bake(S)
    T.part('Books', only=[0])
    R = np.random.RandomState(4)
    for y in (.115, .335, .555):
        books(T, -.50, .50, y, -.11, .19, R, .75)
    T.raw = ('bcase', {'0/0': 7, '1/0': 5, '0/-90': 8, '1/-90': 6})
    return T


# ---- racks -------------------------------------------------------------------------------------------------------------------------
@thing
def weapon_rack():
    T = Thing('weapon_rack', 'right', .0125, 4600)
    W = (.16, .062, .035)
    S = Shape('rack', 'wood', .7)
    for x in (-.62, .62):                                             # a crossed pair of beams at each end
        S.bx((x, .480, -.16), (.058, .66, .044), W, rot=(0, 41, 0), rnd=.006).bx((x + .06, .385, .30), (.052, .56, .042), W, rot=(0, -47, 0), rnd=.006)
    S.rc((-.72, .66, 0), (.74, .66, 0), .040, .038, W, .006)
    S.cut = worn(.006, 14)
    S.paint = lambda v, n, c, a: c * (.75 + .5 * fbm(v * np.array([12, 12, 12.]))[:, None])
    T.bake(S)
    T.part('Weapons', only=[0])
    ST, SH = (.52, .52, .54), (.34, .10, .04)
    for x, dx, top in ((-.28, .05, 1.42), (-.12, -.04, 1.55), (.02, .10, 1.36)):       # spears lean on the bar
        a, b = np.array([x - dx, .02, -.34]), np.array([x + dx, top, .26])
        T.tube([a, (a + b) / 2, b], .013, SH, 'wood', .6, 0, 6)
        d = (b - a) / np.linalg.norm(b - a)
        T.tube([b, b + d * .03, b + d * .07, b + d * .17], [.014, .030, .026, .002], ST, 'metal', .3, .6, 4)
    for i, x in enumerate((.14, .25, .36)):                            # swords hang from the bar, the points down
        T.blade([(.034, 0, .5), (-.034, 0, .5), (-.028, -.60, .5), (0, -.70, 0), (.028, -.60, .5)], (x, .62, -.05), (0, 41, 3 * i - 3), .009, (.46, .46, .48), .35, .35)
        o = np.array([x, .63, -.04])
        T.tube([o + [-.065, 0, 0], o + [.065, 0, 0]], .012, (.34, .28, .14), 'metal', .4, .5, 5)
        T.tube([o, o + [0, .09, .08]], .013, (.16, .09, .05), 'leather', .7, 0, 5)
    T.blade([(-.02, -.05, 1), (.02, -.05, 1), (.09, -.13, 0), (.15, 0, 0), (.09, .13, 0), (.02, .05, 1), (-.02, .05, 1), (-.09, .10, 0), (-.12, 0, 0), (-.09, -.10, 0)], (.46, .74, -.02), (0, -14, 8), .012, ST, .3, .6)
    T.tube([(.48, .02, -.24), (.46, .84, .0)], .013, SH, 'wood', .6, 0, 6)
    T.links((.30, .60, -.05), (.20, .03, -.30), (.42, .42, .44), ln=.06, r=.007, w=.02)
    H = Shape('mace', 'metal', .35, .5, res=.8).el((-.44, .42, -.12), (.055, .055, .055), ST, .004)
    for i in range(12):
        y = 1 - 2 * (i + .5) / 12
        q = np.array([np.sqrt(1 - y * y) * np.cos(i * 2.4), y, np.sqrt(1 - y * y) * np.sin(i * 2.4)])
        H.rc(np.array([-.44, .42, -.12]) + q * .045, np.array([-.44, .42, -.12]) + q * .085, .012, .002, ST, .003)
    T.bake(H)
    T.tube([(-.44, .42, -.12), (-.46, .02, -.26)], .012, SH, 'wood', .6, 0, 6)
    T.raw = ('weapstnd', {'0/0': 1, '1/0': 2, '0/-90': 3, '1/-90': 4})
    return T


@thing
def armor_stand():
    T = Thing('armor_stand', 'right', .0105, 4800)
    W = (.34, .13, .115)
    S = Shape('stand', 'wood', .6)
    S.rc((0, .05, 0), (0, 1.30, 0), .030, .026, W, .004).rc((-.27, 1.06, 0), (.27, 1.06, 0), .022, .022, W, .006)
    for i in range(4):
        a = np.pi / 4 + i * np.pi / 2
        S.rc((.03 * np.cos(a), .20, .03 * np.sin(a)), (.20 * np.cos(a), .02, .20 * np.sin(a)), .034, .026, W, .015)
    S.cut = worn(.003, 16)
    T.bake(S)
    T.part('Armour', only=[0])
    M, L = (.34, .34, .355), (.55, .55, .57)
    P = Shape('cuirass', 'metal', .28, .55)
    P.el((0, .92, 0), (.175, .185, .125), M, .02).el((0, .74, 0), (.130, .10, .098), M, .04)
    for s in (-1, 1):
        P.el((s * .075, .95, -.065), (.085, .10, .070), L, .03).el((s * .21, 1.05, 0), (.095, .080, .095), L, .008).el((s * .235, .985, 0), (.080, .045, .085), M, .004)
        P.bx((s * .070, .605, -.02), (.062, .055, .090), M, rot=(0, 0, -s * 10), rnd=.012, k=.004)
    P.el((0, 1.13, 0), (.075, .05, .07), (.03, .03, .03), .01, op='-')
    P.cut = lambda p, d: np.maximum(d + .004 * np.sin(p[..., 1] * 80) * step(.84, .78, p[..., 1]), .54 - p[..., 1])
    T.bake(P)
    T.raw = ('armstand', {'0': 1, '1': 2})
    return T


# ---- levers -----------------------------------------------------------------------------------------------------------------------------
@thing
def lever():
    T = Thing('lever', 'left', .0085, 2200)
    S = Shape('base', 'metal', .6, .25)
    S.prism([(-.24, -.115), (.24, -.115), (.27, 0), (.24, .115), (-.24, .115), (-.27, 0)], (0, .022, 0), .022, (.27, .27, .275), axis='y', rnd=.006)
    S.prism(arc(0, 0, .165, 0, 180, 13, .125), (0, .035, 0), .055, (.36, .33, .22), axis='z', rnd=.006).bx((0, .12, 0), (.125, .09, .016), (.03, .03, .03), op='-', rnd=.003)
    for x in (-.21, .21):
        for z in (-.07, .07):
            S.el((x * .95, .046, z), (.016, .012, .016), (.40, .40, .41), .003)
    S.cut = worn(.004, 20)
    T.bake(S)
    T.part('Handle', poses=[((0, 0, 0), (0, 0, -30)), ((0, 0, 0), (0, 0, 30))], pivot=(0, .06, 0))
    T.tube([(0, .04, 0), (0, .30, 0), (0, .70, 0)], [.017, .014, .013], (.33, .33, .35), 'metal', .45, .4)
    T.tube([(0, .68, 0), (0, .70, 0), (0, .82, 0), (0, .845, 0)], [.014, .022, .024, .014], (.34, .20, .10), 'wood', .6, 0, 8)
    T.raw = ('lever', {'0': 1, '1': 2})
    return T


@thing
def skull_lever():
    T = Thing('skull_lever', 'left', .0085, 3400)
    C = (.54, .47, .27)
    S = Shape('bones', 'bone', .5)
    skull(S, (-.20, .0, .02), .95, 60, 6, C, jaw=False)
    skull(S, (.20, .0, -.06), .95, -30, 6, C, jaw=False)
    for i in range(6):                                                 # ribs stand up like a comb
        x = -.10 + .055 * i
        S.chain([[x, .02, .12, .010], [x + .02, .14, .15, .010], [x + .05, .27, .13, .008], [x + .08, .36, .09, .003]], C, .004)
    S.rc((-.16, .025, .12), (.24, .025, .12), .020, .016, C, .008)
    for i in range(7):
        S.el((-.12 + .045 * i, .03, -.02 + .02 * (i % 2)), (.026, .020, .022), np.array(C) * .85, .006)
    T.bake(S)
    T.part('Handle', poses=[((0, 0, 0), (0, 0, -18)), ((0, 0, 0), (0, 0, 26))], pivot=(.02, .04, .0))
    H = Shape('spine', 'bone', .5, res=.9)
    for i in range(13):
        H.el((.02, .05 + .042 * i, 0), (.021, .017, .021), C, .006)
    skull(H, (.02, .565, .0), .85, 20, 0, C)
    T.bake(H)
    T.raw = ('switch4', {'0': 1, '1': 2})
    return T


@thing
def crypt_lever():
    T = Thing('crypt_lever', 'left', .0090, 3400)
    R, G = (.34, .030, .025), (.16, .24, .23)
    S = Shape('base', 'skin', .35)
    S.lathe([(.27, 0), (.285, .02), (.27, .045), (.22, .05), (.10, .04)], R, rnd=.004)
    rr = np.random.RandomState(8)
    for i in range(16):                                                # a wreath of flesh and verdigris
        a = 2 * np.pi * i / 16
        b = a + rr.uniform(.25, .7)
        S.chain([[.25 * np.cos(a), .04, .25 * np.sin(a), .022], [.20 * np.cos((a + b) / 2), .075, .20 * np.sin((a + b) / 2), .018], [.26 * np.cos(b), .05, .26 * np.sin(b), .016]], R if i % 3 else G, .006)
    for i in range(3):
        a = 2 * np.pi * i / 3 + .4
        S.rc((.22 * np.cos(a), .05, .22 * np.sin(a)), (.04 * np.cos(a), .11, .04 * np.sin(a)), .016, .022, G, .008)
    S.el((0, .10, 0), (.055, .045, .055), R, .01)
    T.bake(S)
    T.part('Handle', poses=[((0, 0, 0), (0, 0, -14)), ((0, 0, 0), (0, 0, 16))], pivot=(0, .09, 0))
    H = Shape('handle', 'skin', .35)
    H.chain([[0, .08, 0, .028], [.008, .22, 0, .020], [-.006, .36, 0, .021], [0, .46, 0, .018]], R, .01).el((0, .49, 0), (.042, .042, .042), (.42, .05, .04), .01)
    H.paint = lambda v, n, c, a: stain(v, c, G, .55, .65, 16, 3, .8)
    T.bake(H)
    T.raw = ('l5lever', {'0': 1, '1': 2})
    return T


# ---- banners -----------------------------------------------------------------------------------------------------------------------------------
def cloth(T, x0, x1, y0, y1, z, seed, col=(.36, .022, .024), rune=True):
    """A hanging strip: torn at the foot, dark signs down its middle."""
    R = np.random.RandomState(seed)
    n = 9
    w = (x1 - x0)
    rows = []
    for i in range(n):
        u = i / (n - 1)
        row = []
        for j in range(6):
            s = j / 5
            ragged = (.10 + .12 * R.rand()) * (u ** 6) * (y0 - y1)
            row.append([x0 + w * s + .012 * np.sin(u * 6 + seed), y0 + (y1 - y0) * u + (ragged if i == n - 1 else 0), z + .020 * np.sin(s * 9 + seed + u * 2) * (.3 + u)])
        rows.append(row)

    def paint(v, n, c, a):
        s, y = (v[:, 0] - x0) / w, v[:, 1] * 9
        m = (np.abs(s - .5) < .30) & (np.mod(np.floor(s * 7) * 3 + np.floor(y * 2.2) * 5 + np.floor(s * 7) * np.floor(y * 2.2), 7) < 3)
        c = np.array(col) * (.65 + .7 * fbm(v * 9)[:, None])
        c = np.where(m[:, None] & rune, c * .28, c)
        edge = (s < .10) | (s > .90)
        return np.where(edge[:, None], np.array([.055, .055, .14]) * (.7 + .6 * fbm(v * 14)[:, None]), c)
    T.sheet(rows, .006, col, 'leather', .9, paint)


@thing
def banner():
    T = Thing('banner', 'cam', .0095, 4200)
    M = (.42, .42, .46)
    S = Shape('stand', 'bone', .4, .25)
    S.rc((0, 0, 0), (0, 1.36, 0), .017, .014, M, .004)
    for i in range(15):                                                  # a pole of vertebrae and thorns
        y = .16 + .078 * i
        S.el((0, y, 0), (.026, .014, .026), M, .006)
        a = 2.4 * i
        S.rc((.018 * np.cos(a), y, .018 * np.sin(a)), (.060 * np.cos(a), y + .035, .060 * np.sin(a)), .008, .002, M, .004)
    S.rc((-.44, 1.10, 0), (.44, 1.10, 0), .015, .015, (.44, .40, .30), .004)
    for s in (-1, 1):
        S.chain([[s * .42, 1.10, 0, .016], [s * .49, 1.12, 0, .014], [s * .51, 1.06, 0, .009], [s * .47, 1.02, 0, .003]], M, .004)
        S.chain([[0, 1.30, 0, .012], [s * .05, 1.36, 0, .010], [s * .055, 1.44, 0, .003]], M, .004)
    S.rc((0, 1.34, 0), (0, 1.52, 0), .013, .002, M, .004)
    for a in range(0, 360, 90):
        t = np.radians(a + 45)
        S.rc((0, .05, 0), (.17 * np.cos(t), .012, .17 * np.sin(t)), .018, .012, M, .008)
    T.bake(S)
    K = Shape('skulls', 'bone', .5, res=.95)
    for x, z, k in ((-.15, -.16, .95), (.17, -.14, .95), (.02, -.26, .85)):
        skull(K, (x, 0, z), k, x * 60, 6, (.54, .48, .30), jaw=False)
    T.bake(K)
    cloth(T, .20, .42, 1.09, .17, -.02, 3)
    cloth(T, .075, .14, 1.09, .42, -.02, 5, rune=False)
    cloth(T, -.14, -.075, 1.09, .34, -.02, 7, rune=False)
    cloth(T, -.42, -.20, 1.09, .40, -.02, 9)
    T.raw = ('banner', {'0/0': 1, '0/-45': 2, '0/45': 3})
    return T


@thing
def wall_banner():
    """For the set pieces: the same cloth on the room face of a wall (the cell's far right edge)."""
    T = Thing('wall_banner', 'none', .0095, 1500)
    z = -.5 + .32
    M = (.42, .42, .46)
    T.tube([(-.36, 1.60, z + .05), (.36, 1.60, z + .05)], .014, (.40, .36, .26), 'bone', .5, .1, 7)
    for s in (-1, 1):
        T.tube([(s * .30, 1.62, z + .001), (s * .30, 1.64, z + .04), (s * .30, 1.60, z + .06)], .011, M, 'metal', .5, .4, 5)
        T.tube([(s * .36, 1.60, z + .05), (s * .41, 1.62, z + .05), (s * .42, 1.57, z + .05)], [.014, .012, .003], M, 'metal', .5, .4, 5)
    cloth(T, -.27, .27, 1.59, .62, z + .055, 4)
    return T


# ---- the Catacombs' scaffolds (plan item 112) ----------------------------------------------------------------------------------------
# +x along the wall, +z into the room, as they stand; four legs in the cells before the wall, 2.5 long and 1.1 deep.
OAK = (.250, .208, .165)


def beam(S, a, b, w, t, tone=1.0, up=(0, 1, 0)):
    """A squared timber from a to b, w wide and t thick; up: which way its thickness looks."""
    a, b = np.array(a, float), np.array(b, float)
    d = (b - a) / np.linalg.norm(b - a)
    side = np.cross(np.array(up, float) if abs(np.dot(d, up)) < .95 else np.array([0, 0, 1.]), d)
    side /= np.linalg.norm(side)
    M, h = np.stack([side, np.cross(d, side), d], 1), (w / 2, t / 2, np.linalg.norm(b - a) / 2)
    m = w + t
    return S.fn(lambda p: box(p, (a + b) / 2, h, M, .006), tuple(np.array(OAK) * tone), np.minimum(a, b) - m, np.maximum(a, b) + m, .004)


def old_wood(v, n, c, a):
    """Grey, dirty towards the floor."""
    return c * (.72 + .56 * fbm(v * 9.0)[:, None]) * (.62 + .38 * step(.0, .45, v[:, 1]))[:, None]


def rubble(T, stones):
    for i, (x, z, r) in enumerate(stones):
        P = Shape('stone', 'stone', .85, res=1.3).bx((x, r * .55, z), (r, r * .62, r * .8), (.33, .31, .30), rot=(37 * i, 12 - 9 * i, 21 * i), rnd=r * .22)
        P.cut = worn(.012, 9, i)
        T.bake(P)


@thing
def scaffold():
    """A platform of loose boards on four legs, tied by rails and one long brace."""
    T = Thing('scaffold', 'none', .0135, 4200)
    S = Shape('frame', 'wood', .8)
    X, Z, H = 1.14, .47, 1.44
    for x in (-X, X):
        for z in (-Z, Z):
            beam(S, (x * 1.02, 0, z * 1.05), (x, H + (.10 if (x, z) == (X, -Z) else .0), z), .092, .085, .92 + .10 * (x > 0), (0, 0, 1))
        beam(S, (x, H - .055, -Z - .12), (x, H - .055, Z + .12), .070, .095, .86)
        beam(S, (x + .05, .62, -Z - .07), (x + .05, .55, Z + .09), .045, .080, .95)
    beam(S, (-X - .08, H - .15, Z + .055), (X + .10, H - .16, Z + .055), .045, .090, .90)
    beam(S, (-X - .10, H - .15, -Z - .05), (X + .08, H - .14, -Z - .05), .045, .090, .82)
    beam(S, (-X - .05, .86, Z + .095), (X + .13, .17, Z + .085), .040, .095, 1.08)                       # the brace on the front
    beam(S, (-X + .1, .20, -Z + .05), (X - .1, 1.05, -Z + .04), .040, .085, .80)
    beam(S, (-.10, 0, Z - .10), (-.16, .52, Z - .02), .065, .060, .88, (0, 0, 1))                        # a stump
    S.cut, S.paint = worn(.010, 11), old_wood
    T.bake(S)
    B = Shape('boards', 'wood', .8)
    for i, (z, x0, x1, dy, tone) in enumerate(((-.50, -1.22, 1.30, 0, 1.02), (-.315, -1.36, 1.20, .006, .90), (-.13, -1.25, 1.34, -.003, 1.10), (.055, -1.31, 1.17, .008, .96), (.24, -1.18, 1.31, 0, 1.06), (.43, -1.38, 1.26, .010, .92))):
        beam(B, (x0, H + .018 + dy, z), (x1, H + .018 - dy, z + (.012, -.02, .01, .015, -.01, .02)[i]), .158, .038, tone)
    B.cut, B.paint = worn(.007, 13, 3), old_wood
    T.bake(B)
    rubble(T, ((-.55, .10, .11), (.32, -.18, .085), (.62, .22, .06)))
    return T


@thing
def broken_scaffold():
    """Its twin has come down: the legs stand, the boards lie across the frame."""
    T = Thing('broken_scaffold', 'none', .0135, 4200)
    S = Shape('frame', 'wood', .8)
    X, Z = 1.14, .47
    beam(S, (-X, 0, -Z), (-X + .03, 1.46, -Z - .02), .092, .085, .95, (0, 0, 1))
    beam(S, (X, 0, -Z), (X - .02, 1.36, -Z), .092, .085, .88, (0, 0, 1))
    beam(S, (-X, 0, Z), (-X - .05, 1.12, Z + .03), .092, .085, 1.04, (0, 0, 1))
    beam(S, (X, 0, Z), (X + .10, .66, Z + .06), .092, .085, .96, (0, 0, 1))
    beam(S, (-X - .10, 1.36, -Z + .05), (X + .06, 1.24, -Z + .05), .045, .092, .86)                      # the back rail still holds
    beam(S, (-X - .02, 1.02, -Z - .10), (-X - .02, .98, Z + .14), .045, .085, .92)
    beam(S, (X + .04, .58, -Z - .08), (X + .06, .50, Z + .15), .045, .085, .90)
    beam(S, (-X - .12, .74, Z + .10), (X + .16, .30, Z + .12), .042, .092, 1.05)
    beam(S, (-.42, 0, -.12), (-.30, .98, -.26), .070, .062, .84, (0, 0, 1))
    beam(S, (.34, 0, -.02), (.20, .80, -.20), .070, .062, .90, (0, 0, 1))
    S.cut, S.paint = worn(.010, 11, 5), old_wood
    T.bake(S)
    B = Shape('boards', 'wood', .8)
    for a, b, w, tone, up in (((-1.12, 1.40, -.36), (.72, .30, .40), .155, 1.06, (.2, 1, .35)), ((-.86, 1.33, -.40), (1.02, .56, .10), .150, .93, (.2, 1, .2)),
                              ((-.98, .10, .62), (-.52, 1.24, -.30), .145, 1.10, (0, .3, 1)), ((-.70, .05, .55), (-.18, 1.16, -.34), .140, .96, (0, .3, 1)),
                              ((.18, .04, .74), (1.34, .22, .44), .150, 1.00, (0, 1, .1)), ((-.45, .035, .30), (.86, .06, .66), .150, .88, (0, 1, 0)),
                              ((.52, .03, .70), (1.06, 1.12, -.30), .140, 1.04, (0, .3, 1))):
        beam(B, a, b, w, .036, tone, up)
    B.cut, B.paint = worn(.007, 13, 8), old_wood
    T.bake(B)
    rubble(T, ((-.10, .28, .13), (.42, .06, .10), (-.72, .22, .075), (.76, .34, .065)))
    return T


# ---- what hangs on the Cathedral's walls and holds them up (plan item 114) -------------------------------------------------------------
# x along the wall, 0 where the two cells of the wall meet; the wall's face is z = 0 and the room lies at -z.
@thing
def tapestry():
    """An old hanging: a horned moon over a row of hooded people, torn off at the foot."""
    T = Thing('tapestry', 'left', .0115, 5200)
    R = np.random.RandomState(4)
    X, TOP, FOOT, nx, ny = .62, 1.94, .42, 40, 44
    ragged = np.convolve(R.rand(nx + 4), [.25, .5, .25], 'same')[2:nx + 2]
    rows = []
    for i in range(ny):
        u = i / (ny - 1)
        rows.append([[-X + 2 * X * j / (nx - 1), TOP + (FOOT + .34 * ragged[j] ** 2 - TOP) * u, -.050 - .016 * np.sin(j * .62) * (.25 + .75 * u) - .010 * u] for j in range(nx)])

    def paint(v, n, c, a):
        x, y = v[:, 0], v[:, 1]
        c = np.array([.115, .150, .150]) * (.70 + .60 * fbm(v * 7.0)[:, None])
        pale, rust = np.array([.52, .46, .35]), np.array([.30, .070, .055])
        for i in range(6):                                              # the people, each a cloak and a hood
            px, top = -.475 + .19 * i, 1.02 + .055 * np.sin(i * 2.3)
            w = .030 + .040 * np.clip((top - .10 - y) / .30, 0, 1)
            body = (np.abs(x - px) < w) & (y < top - .06) & (y > .60)
            hood = ((x - px) / .042) ** 2 + ((y - top + .035) / .058) ** 2 < 1
            face = ((x - px) / .020) ** 2 + ((y - top + .030) / .026) ** 2 < 1
            c = np.where((body | hood)[:, None], pale * (.62 + .10 * (i % 3)), c)
            c = np.where(face[:, None], c * .22, c)
        r1, r2 = np.hypot(x, y - 1.47), np.hypot(x, y - 1.56)           # the moon that is a pair of horns
        c = np.where(((r1 < .205) & (r2 > .165))[:, None], pale * 1.02, c)
        c = np.where(((np.abs(x) < .012) & (y > 1.12) & (y < 1.27))[:, None], pale * .85, c)
        c = np.where(((np.abs(x) > X - .075) | (y > TOP - .085))[:, None], rust * (.75 + .5 * fbm(v * 12.0)[:, None]), c)
        c = np.where(((np.abs(np.abs(x) - X + .082) < .010) & (y < TOP - .08))[:, None], pale * .70, c)
        return c * 1.15 * (.58 + .42 * step(.40, 1.25, y))[:, None] * (.74 + .44 * fbm(v * 3.1 + 5.0))[:, None]
    T.sheet(rows, .006, (.12, .15, .15), 'cloth', .92, paint)
    T.tube([(-X - .07, TOP + .010, -.050), (0, TOP + .004, -.052), (X + .07, TOP + .010, -.050)], .017, (.19, .155, .125), 'wood', .8, 0, 6)
    for s in (-1, 1):
        T.block((s * (X - .06), TOP + .015, -.035), (.016, .030, .035), (.13, .125, .12), kind='metal', rough=.6, metal=.35)
    return T


@thing
def dead_torch():
    """An iron ring on the wall and the burnt-out torch that hangs askew in it."""
    T = Thing('dead_torch', 'left', .0095, 1500)
    I = (.135, .128, .125)
    T.block((0, 1.06, -.012), (.050, .100, .014), I, kind='metal', rough=.6, metal=.35)
    T.tube([(0, 1.08, -.02), (0, 1.09, -.10), (0, 1.07, -.15)], .014, I, 'metal', .6, .35, 6)
    c = np.array([.0, 1.07, -.17])
    T.tube([c + [.052 * np.cos(a), .010 * np.sin(a * 2), .052 * np.sin(a)] for a in np.linspace(0, 2 * np.pi, 13)[:-1]], .011, I, 'metal', .6, .35, 6, True)
    S = Shape('stick', 'wood', .85)
    S.rc((-.17, .74, -.15), (.13, 1.33, -.19), .021, .030, tuple(np.array(OAK) * .72))
    S.el((.15, 1.375, -.193), (.062, .085, .062), (.075, .060, .055), .02, rot=(0, 0, -27)).el((.185, 1.455, -.198), (.034, .050, .034), (.050, .040, .038), .02)
    S.cut = worn(.012, 16, 4)
    T.bake(S)
    for x, y, ln in ((.105, 1.31, .15), (.165, 1.33, .10), (.205, 1.38, .13)):       # charred rag
        T.tube([(x, y, -.225), (x + .012, y - ln * .6, -.232), (x + .004, y - ln, -.226)], [.013, .010, .003], (.20, .070, .055), 'cloth', .9, 0, 5)
    return T


@thing
def shoring():
    """Two timbers and a head piece that keep a cracked arch from coming down."""
    T = Thing('shoring', 'left', .0135, 1600)
    S = Shape('frame', 'wood', .8)
    beam(S, (-.27, 0, -.62), (-.17, 1.72, -.10), .115, .100, .96, (0, 0, 1))
    beam(S, (.22, 0, -.66), (.17, 1.72, -.10), .115, .100, 1.05, (0, 0, 1))
    beam(S, (-.36, 1.755, -.085), (.37, 1.775, -.085), .130, .100, .88)
    beam(S, (-.26, .60, -.50), (.23, .74, -.44), .040, .085, .92)
    beam(S, (-.40, .030, -.70), (.36, .030, -.72), .120, .060, .80)
    S.cut, S.paint = worn(.010, 11, 2), old_wood
    T.bake(S)
    return T
