"""Books and the things of the quests (plan item 94)."""
import numpy as np

import kit
from heroes import TRUNK, Hero, ab, along, be, both
from kit import SIDES
from objects_bodies import RED, bone, pool, victim
from objects_stone import BONE, CRYPT, CRYPT_DARK, CRYPT_LIT, WET, skull
from sculpt import Fig, Part, euler, fbm, stain, step
from thing import Shape, Thing, arc, cracks, worn

OBJECTS = {}
GRADE = {'angel_statue': (1.0, 1.12), 'lazarus_stand': (.5, 1.1), 'book_hands': (.9, 1.12), 'book_crypt': (1.0, .90), 'book_bone': (.8, 1.05)}
SIZE = {'angel_statue': .90, 'book_bone': 1.14, 'book_hands': 1.12, 'book_crypt': 1.06}


def thing(fn):
    def graded():
        T = fn()
        T.grade, T.size = GRADE.get(T.name, (1.0, 1.0)), SIZE.get(T.name, 1.0)
        return T
    OBJECTS[fn.__name__] = graded
    return graded


# ---- books on stands -----------------------------------------------------------------------------------------------------------
BLUE, REDC, GREYC = (.17, .21, .38), (.36, .085, .030), (.24, .24, .245)
PAGE, INK = (.46, .41, .23), (.17, .13, .07)


def book(T, c, col, closed, opened, k=1.0, tilt=-15):
    """A book that lies on its stand, its lower edge to the front: shut in the states `closed`, open in `opened`."""
    c = np.array(c, float)
    rot = (0, tilt, 0)
    R = euler(rot)
    q = lambda x, y, z: c + R @ (np.array([-x, y, z]) * k)                       # the spine at the reader's left
    name = 'Book%d' % closed
    T.part(name, only=[closed])
    B = Shape('shut', 'leather', .5, res=.9)
    B.bx(q(0, .016, 0), np.array([.165, .012, .215]) * k, col, rot=rot, rnd=.005).bx(q(0, .098, 0), np.array([.165, .012, .215]) * k, col, rot=rot, rnd=.005).rc(q(-.160, .057, -.21), q(-.160, .057, .21), .045 * k, .045 * k, col, .004)
    lit = np.array(col) * 1.9
    for y in (-.13, .13):
        B.rc(q(-.185, .075, y), q(.150, .108, y), .010 * k, .010 * k, lit, .003)
    B.bx(q(0, .108, 0), np.array([.060, .006, .080]) * k, lit, rot=rot, rnd=.004)
    T.bake(B)
    P = Shape('pages', 'plain', .8, res=.9).bx(q(.002, .057, 0), np.array([.150, .036, .200]) * k, PAGE, rot=rot, rnd=.004)
    P.paint = lambda v, n, c_, a: c_ * (.72 + .5 * (np.mod(((v - c) @ R)[:, 1:2] * 160 / k, 1) > .4))
    T.bake(P)
    T.part(name + 'Open', only=[opened])
    A = Shape('open', 'leather', .5, res=.9)
    for s in (-1, 1):
        A.bx(q(s * .165, .030, 0), np.array([.170, .010, .225]) * k, col, rot=(0, tilt, -s * 7), rnd=.004)
    T.bake(A)
    for s in (-1, 1):
        rows = [[q(s * (.004 + .315 * u), .052 + .040 * np.sin(np.pi * min(u * 1.15, 1) ** .8) + .026 * u, -.205 + .41 * w) for w in np.linspace(0, 1, 7)] for u in np.linspace(0, 1, 9)]

        def script(v, n, c_, a, s=s):
            p = ((v - c) @ R) / k
            x, z = np.abs(p[:, 0]), p[:, 2]
            line = (np.mod(z * 26, 1) < .42) & (x > .045) & (x < .28 - .05 * np.mod(np.floor(z * 26) * .37, 1)) & (np.abs(z) < .165)
            m = (line * (fbm(np.stack([x * 60, np.floor(z * 26), z * 0], 1)) > .42))[:, None] * .75
            return np.array(PAGE) * (.85 + .3 * fbm(v * 9)[:, None]) * (1 - .35 * step(.05, .0, x))[:, None] * (1 - m) + np.array(INK) * m
        T.sheet(rows, .006, PAGE, 'plain', .85, script)
        T.tube([q(s * .30, .040, -.20), q(s * .325, .055, 0), q(s * .30, .040, .20)], .016 * k, tuple(np.array(PAGE) * .7), 'plain', .9, 0, 5)


@thing
def book_bone():
    T = Thing('book_bone', 'right', .0085, 3600)
    C = (.50, .43, .25)
    S = Shape('stand', 'bone', .5)
    for i in range(12):
        S.el((0, .12 + .036 * i, .0), (.026, .015, .026), C, .008).el((0, .12 + .036 * i, .030), (.010, .008, .018), C, .004)
    T.bake(S)
    K = Shape('skulls', 'bone', .5, res=.95)
    for a in (-90, 30, 150):
        t = np.radians(a)
        skull(K, (.16 * np.cos(t), .0, .16 * np.sin(t)), 1.0, -90 - a, 6, C, jaw=False)
    skull(K, (0, .06, 0), .70, 0, 0, C, jaw=False)
    for x in (-.075, .075):
        skull(K, (x, .53, .0), .86, x * 300, 0, C, jaw=False)
    T.bake(K)
    book(T, (0, .675, 0), REDC, 0, 1, .80)
    T.nstates = 3
    T.raw = ('book2', {'0/0': 1, '1/0': 2, '2/0': 3, '0/-90': 4})
    return T


@thing
def book_hands():
    """Praying hands of stone and gold that carry a book: blue, red or grey, shut or open, or none (6)."""
    T = Thing('book_hands', 'right', .0085, 5200)
    G, O = (.25, .245, .235), (.42, .345, .16)
    S = Shape('foot', 'metal', .5, .25)
    S.lathe([(.205, 0), (.215, .02), (.21, .055), (.185, .07), (.18, .10), (.165, .12)], O, rnd=.004)
    S.el((0, .23, 0), (.165, .16, .165), G, .02)
    S.paint = lambda v, n, c, a: stain(v, c, O, .56, .66, 9, 5, .6)
    S.cut = worn(.004, 16)
    T.bake(S)
    H = Shape('hands', 'metal', .5, .25, res=.95)
    for s in (-1, 1):
        H.chain([[s * .05, .32, 0, .052], [s * .085, .44, .01, .038], [s * .095, .53, .0, .034]], G, .02)
        H.el((s * .105, .585, 0), (.024, .050, .046), O, .015)
        for i in range(4):
            H.chain([[s * .110, .61, -.036 + .024 * i, .014], [s * .125, .665, -.044 + .029 * i, .012], [s * .118, .705, -.046 + .030 * i, .009]], O, .005)
        H.chain([[s * .095, .575, -.040, .015], [s * .070, .63, -.062, .012]], O, .006)
    T.bake(H)
    for i, col in enumerate((BLUE, REDC, GREYC)):
        book(T, (0, .715, 0), col, 2 * i, 2 * i + 1, .92)
    T.nstates = 7
    T.raw = ('book1', {'0/0': 1, '1/0': 2, '6/0': 3, '0/-90': 4})
    return T


@thing
def book_crypt():
    T = Thing('book_crypt', 'right', .0095, 5200)
    S = Shape('pillar', 'stone', .7)
    S.prism([(-.225, 0), (.225, 0), (.165, .62), (-.165, .62)], (0, 0, 0), .19, CRYPT, rnd=.005)
    w = lambda y: .225 - .06 * y / .62
    S.cut = lambda p, d: np.maximum(d, np.abs(p[..., 2]) - (w(p[..., 1]) - .015)) + .003 * (fbm(p * 13) - .46)
    S.bx((0, .635, 0), (.195, .022, .185), CRYPT_LIT, rnd=.006)

    def carved(v, n, c, a):                                            # rows of knots cut into the four sides
        side = np.abs(n[:, 0]) > np.abs(n[:, 2])
        u = np.where(side, v[:, 2], v[:, 0])
        q = np.hypot((np.mod(u / .125 + .5, 1) - .5) * 1.15, np.mod(v[:, 1] / .14, 1) - .5)
        m = (step(.10, .05, np.abs(q - .30)) + step(.11, .06, q) + step(.05, .02, np.abs(np.mod(v[:, 1] / .14, 1) - .02)))[:, None] * (v[:, 1:2] < .60) * (np.abs(n[:, 1:2]) < .6)
        c = stain(v, c * 1.12, (.07, .068, .075), .52, .72, 8, 6, .5)
        return c * (1 - .72 * np.clip(m, 0, 1))
    S.paint = carved
    T.bake(S)
    for i, col in enumerate((BLUE, REDC, GREYC)):
        book(T, (0, .690, 0), col, 2 * i, 2 * i + 1, .96, -13)
    T.raw = ('l5books', {'0': 1, '1': 2, '2': 3, '3': 4, '4': 5, '5': 6})
    return T


# ---- the quests' things -----------------------------------------------------------------------------------------------------------
@thing
def cauldron():
    T = Thing('cauldron', 'cam', .0135, 2600, spin=True)
    S = Shape('pot', 'metal', .55, .3)
    S.lathe([(.26, .03), (.40, .10), (.53, .24), (.575, .38), (.55, .50), (.50, .585), (.495, .62), (.535, .65), (.53, .675), (.485, .675), (.455, .64), (.46, .58), (.50, .48), (.50, .36), (.42, .20), (.20, .11)], (.075, .075, .078), rnd=.006)
    for i in range(3):
        a = 2 * np.pi * i / 3 + .5
        S.rc((.36 * np.cos(a), .14, .36 * np.sin(a)), (.40 * np.cos(a), .0, .40 * np.sin(a)), .050, .034, (.07, .07, .072), .02)
    for a in (.0, np.pi):
        S.torus((.555 * np.cos(a), .50, .555 * np.sin(a)), .070, .018, (.11, .11, .115), (0, 90, 0))
    S.cut = worn(.006, 10)
    S.paint = lambda v, n, c, a: stain(v, c, (.12, .065, .04), .58, .72, 8, 3, .5)
    T.bake(S)
    T.part('Brew', only=[0])
    W = Shape('brew', 'liquid', .10).lathe([(.480, .50), (.480, .555)], (.075, .085, .165))
    R = np.random.RandomState(2)
    for i in range(9):
        a, d = R.uniform(0, 6.28), R.uniform(.05, .40)
        W.el((d * np.cos(a), .555, d * np.sin(a)), (R.uniform(.015, .04),) * 3, (.12, .14, .24), .004)
    T.bake(W, ao=False)
    T.raw = ('cauldren', {'0': 1, '1': 3})
    return T


@thing
def mushroom_patch():
    T = Thing('mushroom_patch', 'cam', .0115, 6000)
    R = np.random.RandomState(21)
    P = Shape('small', 'plain', .6, res=.9)
    C, L = (.115, .12, .185), (.22, .225, .27)
    spots = []
    while len(spots) < 44:
        x, z = R.uniform(-1.05, 1.05), R.uniform(-1.05, 1.05)
        if x * x + z * z < 1.05 and x * x + z * z > .05 and all((x - a) ** 2 + (z - b) ** 2 > .018 for a, b in spots):
            spots.append((x, z))
    for i, (x, z) in enumerate(spots):
        k = R.uniform(.7, 1.45)
        dx = R.uniform(-.015, .015)
        P.rc((x, 0, z), (x + dx, .060 * k, z), .014 * k, .011 * k, (.10, .10, .13), .004)
        P.el((x + dx, .070 * k, z), (.044 * k, .026 * k, .044 * k), C if i % 3 else L, .006)
    P.paint = lambda v, n, c, a: c * (.75 + .5 * (n[:, 1:2] > .3))
    T.bake(P)
    T.part('Big', only=[0])
    B = Shape('big', 'plain', .5, glow=.10).rc((0, 0, 0), (0, .13, 0), .040, .030, (.34, .33, .31), .01).el((0, .15, 0), (.115, .070, .115), (.46, .46, .47), .01)
    B.paint = lambda v, n, c, a: stain(v, c, (.30, .22, .24), .56, .64, 24, 4, .7)
    T.bake(B)
    T.raw = ('mushptch', {'0': 1, '1': 2})
    return T


@thing
def lazarus_stand():
    T = Thing('lazarus_stand', 'right', .0105, 4400)
    C, K = (.62, .56, .50), .021
    S = Shape('rack', 'bone', .5)
    J = {'a': (-.33, .02, -.18), 'b': (.33, .02, -.18), 'c': (-.33, .02, .20), 'd': (.33, .02, .20), 'e': (-.33, .74, .14), 'f': (.33, .74, .14), 'g': (-.33, .40, -.02), 'h': (.33, .40, -.02)}
    for a, b in (('a', 'e'), ('b', 'f'), ('a', 'c'), ('b', 'd'), ('a', 'b'), ('c', 'd'), ('g', 'h'), ('e', 'f'), ('c', 'g'), ('d', 'h')):
        bone(S, J[a], J[b], K * 1.15, C, .008)
    for x in (-.33, .33):
        S.chain([[x, .74, .14, .020], [x * 1.05, .86, .10, .015], [x * 1.0, .93, .15, .004]], C, .008).chain([[x, .74, .14, .018], [x, .80, .22, .012], [x, .88, .23, .003]], C, .006)
    T.bake(S)
    T.part('Staff', only=[0])
    T.tube([(.56, .82, .15), (0, .85, .15), (-.56, .88, .15)], .016, (.30, .30, .31), 'metal', .45, .4, 7)
    G = Shape('head', 'metal', .4, .4, res=.9)
    G.el((-.60, .882, .15), (.050, .035, .035), (.46, .38, .18), .006)
    for i in range(5):
        a = 2 * np.pi * i / 5
        G.chain([[-.60, .885, .15, .018], [-.69, .885 + .085 * np.cos(a), .15 + .085 * np.sin(a), .013], [-.80, .895 + .070 * np.cos(a), .15 + .070 * np.sin(a), .004]], (.46, .38, .18), .006)
    T.bake(G)
    T.bake(Shape('stone', 'plain', .15, glow=.4, res=.9).el((-.735, .892, .15), (.060, .058, .058), (.62, .05, .05), .002))
    T.raw = ('lzstand', {'0': 1, '1': 2})
    return T


@thing
def altar_boy():
    """The altar in Lazarus' halls: a body on the slab, blood in the basin."""
    T = Thing('altar_boy', 'none', .0125, 8000)
    G = (.36, .36, .365)
    S = Shape('altar', 'stone', .7)
    S.bx((0, .30, 0), (.30, .31, .74), G, rnd=.008).bx((0, .66, 0), (.44, .040, .96), (.44, .44, .445), rnd=.012).bx((0, .605, 0), (.38, .025, .88), G, rnd=.010, k=.012)
    for z in (-.70, .70):
        S.bx((.30, .30, z), (.030, .31, .050), G, rnd=.008)
    S.cut = worn(.004, 11)
    S.paint = lambda v, n, c, a: cracks(v, stain(v, c, RED, .60, .70, 6, 4, .5 * 1.0), .35, 5, .02, (.10, .10, .10), 7)
    T.bake(S)
    K = Shape('reliefs', 'stone', .6, res=.9)
    for z in (.42, -.52):
        skull(K, (.300, .24, z), 1.0, -90, 0, (.48, .48, .47), jaw=False)
    skull(K, (.0, .26, .745), 1.0, 180, 0, (.42, .42, .42), jaw=False)
    T.bake(K)
    B = Shape('basin', 'stone', .55)                                      # a half bowl on the front that takes the blood
    B.lathe([(.05, .08), (.14, .12), (.20, .22), (.215, .30), (.20, .325), (.175, .30), (.15, .24)], (.36, .36, .365), (.38, 0, -.10), rnd=.005)
    T.bake(B)
    W = Shape('blood', 'liquid', .1).lathe([(.19, .24), (.19, .292)], WET, (.38, 0, -.10))
    W.rc((.445, .70, -.10), (.445, .60, -.10), .022, .014, WET, .01).rc((.445, .60, -.10), (.43, .28, -.10), .014, .018, WET, .01)
    T.bake(W, ao=False)
    P = Shape('pool', 'liquid', .1)
    for x, z, a, b in ((.05, .10, .22, .40), (.10, -.42, .20, .24), (.26, -.10, .18, .09), (.0, .52, .13, .18)):
        P.el((x, .700, z), (a, .010, b), WET, .02)
    P.cut = lambda p, d: np.maximum(np.maximum(d + .06 * (fbm(p * np.array([8, 0, 8.])) - .5), .692 - p[..., 1]), np.abs(p[..., 0]) - .43)
    T.bake(P, ao=False)
    F, _ = victim(legs=(.36, .33, .28), hair='short', hair_col=(.10, .07, .05), skin=(.62, .55, .44), wounds=((0, 1.02, -.09, .13),), hem=.62)
    T.body(F, dict(at=(0, .775, .02), lie=(180, 88, 0), hips=(0, 0, 0), chest=(0, 2, 0), head=(26, -4, 0), rh=(.20, .70, -.07), rhp=(1, 0, .3), lh=(-.22, .72, -.06), lhp=(-1, 0, .3), rf=(.10, .06, -.02), lf=(-.09, .05, -.02), rfp=(.3, 0, -1), lfp=(-.3, 0, -1), rfr=(-20, -10, 0), lfr=(20, -10, 0)), k=.98)
    T.raw = ('altboy', {'0': 1})
    return T


@thing
def angel_statue():
    T = Thing('angel_statue', 'cam', .0125, 8000)
    M, D = (.50, .50, .505), (.36, .36, .37)
    B = Shape('plinth', 'stone', .6)
    R = euler((45, 0, 0))
    for y, h, w in ((.06, .06, .42), (.27, .16, .385), (.455, .035, .42), (.56, .075, .31), (.655, .025, .335)):
        B.bx((0, y, 0), (w, h, w), M, rot=(45, 0, 0), rnd=.008, k=.003)
    for a in (45, -45, 135, -135):
        n = euler((a, 0, 0)) @ np.array([0, 0, -1.])
        B.bx(np.array([0, .27, 0]) + n * .39, (.27, .10, .012), D, rot=(a, 0, 0), op='-', rnd=.004)
    B.cut = worn(.004, 12)
    B.paint = lambda v, n, c, a: cracks(v, c, .4, 5, .02, (.20, .20, .20), 9)
    T.bake(B)
    s = Hero('angel', 'x', 6000, .0118, hip=.80, hw=.080, torso=.40, sh=.175, up=.215, fore=.210, spread=.40, aw=.095)
    s.neck = .048
    r = s.r
    kit.trunk(s.flesh, r, .118, .090, .150, .102, col=M, muscle=.6, neck=.048)
    kit.limbs(s.flesh, r, .048, .040, .080, .054, col=M, muscle=.6)
    s.flesh.cut = lambda p, d: d
    s.layer('arms', 'stone', M, .0, lambda p: np.minimum(*[np.maximum(-g * p[..., 0] + .15, p[..., 1] - 1.26) for S, g in SIDES]), tuple(b + S for b in ('upper_arm.', 'forearm.') for S in 'LR'), .6)
    s.layer('legs', 'stone', M, .0, both(be(.70), ab(.05)), tuple(b + S for b in ('thigh.', 'shin.') for S in 'LR'), .6)
    s.layer('mail', 'stone', M, .012, both(be(1.25), ab(.76)), TRUNK, .6, folds=lambda p: .006 * np.sin(p[..., 1] * 95) * (p[..., 1] < 1.02))
    s.F.bake(kit.skirt(r, 'skirt', 'stone', M, .86, .55, .125, .175, .10, .14, fold=kit.pleats(16, .012, .86, .55), ragged=.05))
    for S, _ in SIDES:
        Q = Part('foot', 'stone', .6, res=.8)
        kit.foot(Q, r, S, .165, .042, M)
        s.F.bake(Q)
        Q = Part('hand', 'stone', .6, res=.75)
        kit.hand(Q, r, S, 1.0, M)
        s.F.bake(Q, soft=.004)
    H = Part('head', 'stone', .6, res=.75).rc('neck', r['neck'] + [0, -.03, 0], r['head'] + [0, .03, 0], .047, .046, M, .02)
    kit.head(H, r, 1.0, M, eye=tuple(D), lips=tuple(np.array(M) * .85), white=M)
    s.F.bake(H, soft=.004)
    s.F.bake(kit.hair(r, 1.0, tuple(np.array(M) * .9), 'short'))
    g = r['grip.R']
    s.F.blade('hand.R', [(-.018, .05, .6), (.018, .05, .6), (.015, .62, .5), (0, .70, 0), (-.015, .62, .5)], g, (90, 0, 0), .009, M, .5, .0)
    s.F.blade('hand.R', [(-.08, .030, 1), (.08, .030, 1), (.08, .055, 1), (-.08, .055, 1)], g, (90, 0, 0), .014, M, .5, .0)
    y = .68
    A = dict(at=(0, y + .74, .0), hips=(0, -8, 0), chest=(-10, -6, 0), neck=(0, 0, 0), head=(22, -6, 0), rg=(.52, y + .82, -.28), rhp=(1, -.6, .4), rhd=(.72, .62, -.30), lh=(-.24, y + .86, .10), lhp=(-1, 0, .5),
             rf=(.10, y + .085, -.20), rfp=(.2, 0, -1), rfr=(-14, 0, 0), lf=(-.12, y + .10, .22), lfp=(-.2, 0, -1), lfr=(16, -26, 0))
    T.body(s.F, A)
    o = np.array([0, y + 1.10, .10])

    def wing(tip, low, n=9, m=8, w0=.09):
        """Rows of feathers from the shoulder to the tip."""
        tip, low = np.array(tip), np.array(low)
        rows = []
        for u in np.linspace(0, 1, n):
            lead = o + tip * u + np.array([0, .10 * np.sin(np.pi * u), 0])
            wid = low * (w0 / np.linalg.norm(low) + (1 - .30 * u) * np.sin(np.pi * min(.18 + u * .72, 1)))
            rows.append([lead + wid * t + np.array([0, 0, .03 * np.sin(np.pi * t)]) for t in np.linspace(0, 1, m)])

        def feathers(v, n_, c, a):
            q = (v - o) @ (tip / (tip @ tip))
            p = (v - o - np.outer(q, tip)) @ (low / (low @ low))
            f = np.abs(np.mod(q * 11 + .5 * np.mod(np.floor(p * 4), 2), 1) - .5) * 2
            e = np.mod(p * 4, 1)
            return np.array(M) * (.40 + .66 * step(.05, .55, f) + .26 * e)[:, None] * (.85 + .3 * fbm(v * 9))[:, None]
        T.sheet(rows, .022, M, 'stone', .6, feathers)
        T.tube([r_[0] for r_ in rows], np.linspace(.045, .022, n), M, 'stone', .6, 0, 7)
    wing((.10, 1.05, .16), (-.34, -.10, .06))
    wing((-.86, .42, .22), (.10, -.46, .02))
    T.raw = ('angel', {'0': 1})
    return T
