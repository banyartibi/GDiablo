"""Stone things: sarcophagi, shrines, fountains, stands, lamps (plan item 94). Colours and sizes measured on the originals."""
import numpy as np

import heroes
import kit
from sculpt import PATTERN, fbm, stain, step
from thing import Shape, Thing, arc, cracks, worn

OBJECTS = {}
GREY, PALE, DARK = (.42, .42, .425), (.52, .52, .53), (.27, .27, .28)
CRYPT, CRYPT_LIT, CRYPT_DARK = (.29, .30, .255), (.40, .41, .35), (.12, .135, .12)
GOLD, OLIVE = (.52, .42, .17), (.40, .36, .20)
BLOOD, WET = (.26, .028, .024), (.34, .05, .045)
BONE = (.72, .66, .46)


def thing(fn):
    OBJECTS[fn.__name__] = fn
    return fn


def skull(P, c, k=1.0, yaw=0.0, pitch=0.0, col=BONE, dark=(.03, .022, .018), jaw=True):
    """A skull with its chin near c, k = 1: about .21 high; at yaw 0 it looks to -z."""
    from sculpt import euler
    R = euler((yaw, pitch, 0))
    c = np.array(c, float)

    def q(x, y, z):
        return c + R @ (np.array([x, y, z]) * k)
    e = (yaw, pitch, 0)
    P.el(q(0, .130, .015), np.array([.078, .078, .092]) * k, col, .02 * k, e)
    P.el(q(0, .062, -.045), np.array([.048, .044, .044]) * k, col, .02 * k, e)
    P.el(q(0, .114, -.068), np.array([.058, .012, .018]) * k, col, .010 * k, e)
    if jaw:
        P.el(q(0, .012, -.045), np.array([.042, .018, .038]) * k, col, .012 * k, e)
    for s in (-1, 1):
        P.el(q(s * .030, .094, -.080), np.array([.020, .019, .030]) * k, dark, .004 * k, e, op='-')
        P.el(q(s * .030, .094, -.062), np.array([.019, .018, .012]) * k, dark, .002 * k, e)
    P.el(q(0, .066, -.092), np.array([.009, .013, .015]) * k, dark, .003 * k, e, op='-')
    for i in range(5):
        P.rc(q((i - 2) * .014, .042, -.084 + abs(i - 2) * .006), q((i - 2) * .014, .024, -.082 + abs(i - 2) * .006), .0062 * k, .0056 * k, col, .002 * k)
    return P


def panel_wear(seed, amount=.35, col=(.10, .10, .10)):
    return lambda v, n, c, a: cracks(v, stain(v, c, col, .55, .75, 5, seed, .35), amount, 5.0, .022, col, seed)


# ---- sarcophagi -------------------------------------------------------------------------------------------------------------
def coffin(name, slab, inlay, sunk, K, belt, opens):
    T = Thing(name, 'none', .0125, 5200)
    z = -.44
    S = Shape('stone', 'stone', .8)
    S.bx((0, .055, z), (.47, .055, .92), GREY, rnd=.012).bx((0, .135, z), (.435, .035, .885), GREY, rnd=.014, k=.012)
    S.bx((0, .46, z), (.385, .32, .835), (.40, .40, .40), rnd=.006)
    S.bx((0, .775, z), (.43, .030, .88), GREY, rnd=.012, k=.010).bx((0, .850, z), (.47, .050, .92), PALE, rnd=.016, k=.006)
    for x in (-.385, .385):
        for dz in (-.845, 0, .845):
            S.bx((x, .46, z + dz), (.040, .30, .050), GREY, rnd=.008)
    for x in (-.35, .35):
        for dz in (-.845, .845):
            S.bx((x, .46, z + dz), (.060, .30, .030), GREY, rnd=.008)
    for dz in (-.42, .42):
        for y in (.20, .72):
            S.bx((.385, y, z + dz), (.022, .020, .40), GREY, rnd=.008).bx((-.385, y, z + dz), (.022, .020, .40), GREY, rnd=.008)
    S.bx((0, .72, z), (.335, .42, .785), (.30, .30, .30), op='-', rnd=.01, k=.008)
    S.cut = worn(.0035, 11)
    S.paint = panel_wear(4)
    T.bake(S)
    ring = lambda c, u: T.tube([np.array(c) + .060 * (np.array(u) * np.cos(q) + np.array([0, 1, 0]) * np.sin(q)) for q in np.linspace(0, 2 * np.pi, 13)[:-1]], .013, (.10, .10, .105), 'metal', .5, .35, 5, True)
    for zz in (z - .42, z + .42):
        for x in (-.402, .402):
            ring((x, .47, zz), (0, 0, 1))
            T.tube([(x * .95, .545, zz), (x * 1.04, .53, zz)], .020, (.10, .10, .105), 'metal', .5, .35, 5)
    ring((0, .47, z + .855), (1, 0, 0))
    T.tube([(0, .545, z + .82), (0, .53, z + .875)], .020, (.10, .10, .105), 'metal', .5, .35, 5)
    # the lid: a slab with a knight lying in relief
    if opens:
        T.part('Lid', poses=[((0, 0, 0), (0, 0, 0)), ((-.60, -.30, -.10), (0, 16, 74))], pivot=(0, .925, z))
    L = Shape('lid', 'metal', .5, .30) if opens else Shape('lid', 'stone', .62)
    L.bx((0, .925, z), (.365, .028, .815), slab, rnd=.010).bx((0, .955, z), (.335, .010, .785), inlay, rnd=.006)
    L.bx((0, .966, z), (.285, .012, .735), sunk, rnd=.004, op='-', k=.004)
    L.el((0, .955, z - .50), (.085, .050, .105), K, .02).el((0, .950, z - .22), (.165, .040, .20), K, .03).el((0, .945, z + .10), (.120, .036, .22), K, .03)
    for s in (-1, 1):
        L.rc((s * .055, .955, z + .20), (s * .065, .950, z + .60), .045, .032, K, .02).el((s * .07, .960, z + .66), (.035, .032, .05), K, .015)
        L.rc((s * .185, .955, z - .30), (s * .16, .955, z + .02), .035, .030, K, .02).rc((s * .16, .955, z + .02), (s * .02, .972, z - .06), .028, .022, K, .015)
    L.rc((0, .985, z - .08), (0, .975, z + .42), .016, .010, belt, .008).rc((-.07, .985, z - .02), (.07, .985, z - .02), .012, .012, belt, .006)
    dirt, blood = ((.10, .08, .05), .5) if opens else ((.12, .15, .22), 0)
    L.paint = lambda v, n, c, a: stain(v, stain(v, c, dirt, .50, .66, 9, 5, .6), (.40, .09, .06), .64, .74, 13, 21, blood)
    T.bake(L)
    return T


@thing
def sarcophagus():
    """The engine's object: gilded lid, thrown off when somebody opens it."""
    T = coffin('sarcophagus', OLIVE, (.46, .39, .20), (.28, .24, .12), (.50, .43, .22), (.58, .50, .28), True)
    T.raw = ('sarc', {'0': 1, '1': 5})
    return T


@thing
def sealed_sarcophagus():
    """The one in the level's own pieces (Cathedral megatile 131, the Skeleton King's lair): a blue stone lid, never opened."""
    return coffin('sealed_sarcophagus', (.29, .35, .47), (.34, .41, .54), (.17, .22, .32), (.36, .43, .56), (.42, .49, .62), False)


@thing
def king_tomb():
    """The Skeleton King's tomb (Cathedral megatiles 71 and 72): a stone house with a scaled roof and walls full of carved leaves,
    in a sunken frame between four twisted columns. Origin: the cell (0, 0) of megatile 71; the tomb's middle is its back corner."""
    T = Thing('king_tomb', 'none', .0135, 7900)
    X, Z = .5, -.5
    PINK, HOUSE, SUNK, FLOOR = (.50, .44, .44), (.50, .50, .515), (.20, .20, .21), (.33, .33, .34)
    # the frame: a kerb, a step inside it, the sunken floor
    for g in (-1, 1):
        T.block((X + g * .92, .075, Z), (.08, .075, 1.50), PALE).block((X, .075, Z + g * 1.42), (.84, .075, .08), PALE)
        T.block((X + g * .78, .045, Z), (.06, .045, 1.34), GREY).block((X, .045, Z + g * 1.28), (.72, .045, .06), GREY)
    T.block((X, .010, Z), (.72, .010, 1.22), FLOOR)
    # the house on its three steps: corner posts and rails round sunken walls, a gable at each end
    for y, h, a, b in ((.07, .07, .53, .97), (.18, .045, .475, .915), (.26, .040, .435, .875)):
        T.block((X, y, Z), (a, h, b), HOUSE)
    T.block((X, .65, Z), (.350, .36, .785), SUNK)
    T.slab([(-.385, .98), (.385, .98), (.385, 1.02), (0, 1.40), (-.385, 1.02)], (X, 0, Z), .82, HOUSE)
    for sx in (-1, 1):
        for sz in (-1, 1):
            T.block((X + sx * .355, .65, Z + sz * .790), (.035, .36, .035), HOUSE)
        T.block((X + sx * .362, .325, Z), (.025, .035, .76), HOUSE)
        T.block((X, .325, Z + sx * .797), (.32, .035, .025), HOUSE)
    # the roof: each side in five courses, one over the other
    for s in (-1, 1):
        n = np.array([s * .697, .717])
        for i in range(5):
            top, eave = (np.array([s * .50 * u, 1.445 - .485 * u]) for u in (i / 5, (i + 1) / 5))
            T.slab([top, eave + n * .026, eave - n * .035, top - n * .035], (X, 0, Z), .90 - .003 * (i % 2), HOUSE, rough=.72)

    # carved work: scrolls of leaves on the two walls one sees, crockets, a horseshoe on each gable
    def ball(c, r, col):
        t = np.array([-.9, -.3, .45, .96])
        T.turn([(r * np.sqrt(1 - y * y), y * r * 1.25) for y in t], c, col, sides=6)

    def scroll(at, w, h, flip):
        """at(u, v) -> a point on the wall; one S of a stem that rolls up at both ends, with three leaves."""
        t = np.linspace(-1, 1, 11)
        a = np.pi * (.5 + 1.35 * np.maximum(np.abs(t) - .25, 0) / .75)
        r = .27 - .13 * np.maximum(np.abs(t) - .25, 0) / .75
        u, v = np.sign(t) * (.27 - r * np.sin(a)) * flip, np.sign(t) * (.22 + r * np.cos(a) * 1.0)
        T.tube([at(x * w, y * h) for x, y in zip(u, v)], .024 - .010 * np.abs(t), HOUSE, 'stone', .7, 0, 4)
        for x, y, dx, dy in ((-.30, .34, -.12, .16), (.30, -.34, .12, -.16), (.0, .30, .20, .20), (.0, -.30, -.20, -.20)):
            T.tube([at(flip * x * w, y * h), at(flip * (x + dx * .5) * w, (y + dy * .5) * h), at(flip * (x + dx) * w, (y + dy) * h)], [.010, .036, .006],
                   HOUSE, 'stone', .7, 0, 3)
    for j, y in enumerate((.50, .81)):
        for i in range(6):
            zz = Z + (i - 2.5) * .250
            scroll(lambda u, v: (X + .358, y + v, zz + u), .30, .31, 1 if (i + j) % 2 else -1)
        for i in range(3):
            xx = X + (i - 1) * .212
            scroll(lambda u, v: (xx + u, y + v, Z + .793), .26, .31, 1 if (i + j) % 2 else -1)
    for i in range(5):
        ball((X + .50, 1.000, Z + (i - 2) * .40), .046, PINK)
    for g in (-1, 1):
        for s in (-1, 1):
            for t in (.36, .72):
                ball((X + s * .50 * t, 1.500 - .485 * t, Z + g * .87), .040, PINK)
        T.tube([(X + .085 * np.cos(q), 1.50 + .105 * np.sin(q), Z + g * .86) for q in np.radians(np.linspace(-50, 230, 10))], .032, HOUSE, 'stone', .7, 0, 5)

    # four twisted columns, each opening into a stone flower
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = np.array([X + sx * .91, 0, Z + sz * 1.37])
            T.turn([(.170, .10), (.175, .19), (.140, .235), (.168, .29), (.138, .345), (.108, .375), (.130, .415), (.080, .46)], c, PINK)
            for q in (0, np.pi):
                T.tube([c + [.040 * np.cos(q + y * 15), y, .040 * np.sin(q + y * 15)] for y in np.linspace(.42, 2.00, 23)], .056, PINK, 'stone', .75, 0, 4)
            T.turn([(.080, 1.93), (.145, 1.97), (.160, 2.02), (.140, 2.06), (.100, 2.09), (.112, 2.28), (.146, 2.48), (.205, 2.65)], c, PINK)
            T.turn([(.205, 2.65), (.165, 2.665), (.120, 2.61), (.02, 2.59)], c, (.32, .28, .28), sides=8)
            for q in np.radians(np.arange(8) * 45 + 22.5):                 # its petals
                d = np.array([np.cos(q), 0, np.sin(q)])
                T.tube([c + d * .108 + [0, 2.12, 0], c + d * .150 + [0, 2.46, 0], c + d * .200 + [0, 2.63, 0]], [.018, .040, .066], PINK, 'stone', .75, 0, 4)
    return T


@thing
def crypt_sarcophagus():
    T = Thing('crypt_sarcophagus', 'none', .0125, 6000)
    z = -.46
    S = Shape('stone', 'stone', .7)
    S.prism([(-.52, 0), (.52, 0), (.46, .19), (-.46, .19)], (0, 0, z), .98, CRYPT, rnd=.006)
    for i in range(12):                                                # the foot is cut into teeth
        zz = z - .90 + i * 1.80 / 11
        for x in (-.53, .53):
            S.bx((x, .055, zz), (.05, .055, .036), CRYPT_DARK, op='-', rnd=.006)
    for i in range(6):
        for s in (-1, 1):
            S.bx((-.42 + i * .84 / 5, .055, z + s * .99), (.038, .055, .05), CRYPT_DARK, op='-', rnd=.006)
    S.bx((0, .225, z), (.50, .028, 1.0), CRYPT_LIT, rnd=.010).bx((0, .46, z), (.415, .225, .915), CRYPT, rnd=.006).bx((0, .665, z), (.445, .022, .945), CRYPT_LIT, rnd=.008)
    S.bx((0, .62, z), (.36, .34, .86), CRYPT_DARK, op='-', rnd=.006)
    for dz in (-.90, -.45, 0, .45, .90):
        for x in (-.415, .415):
            S.bx((x, .45, z + dz), (.026, .20, .030), CRYPT_LIT, rnd=.006)
    for x in (-.40, .40):
        for s in (-1, 1):
            S.bx((x, .45, z + s * .915), (.030, .20, .026), CRYPT_LIT, rnd=.006)
    for dz in (-.675, -.225, .225, .675):                              # each field: a palm of ribs
        for x in (-.418, .418):
            for i in range(5):
                a = np.radians(30 + 30 * i)
                S.rc((x, .32, z + dz + .035 * np.cos(a)), (x, .32 + .24 * np.sin(a), z + dz + .17 * np.cos(a)), .010, .020, CRYPT_LIT, .004)
    for dx in (-.2, .2):
        for s in (-1, 1):
            for i in range(5):
                a = np.radians(30 + 30 * i)
                S.rc((dx + .035 * np.cos(a), .32, z + s * .918), (dx + .16 * np.cos(a), .32 + .24 * np.sin(a), z + s * .918), .010, .020, CRYPT_LIT, .004)
    S.cut = worn(.004, 10, 3)
    S.paint = lambda v, n, c, a: stain(v, c, (.06, .11, .10), .52, .72, 6, 8, .55)
    T.bake(S)
    # who lies in it: bones in old blood
    B = Shape('blood', 'plain', .14).bx((0, .315, z), (.33, .012, .80), BLOOD, rnd=.004)
    B.cut = lambda p, d: d + .35 * np.maximum(fbm(p * np.array([5, 0, 5.]) + 4) - .46, 0) - .006
    T.bake(B, ao=False)
    import objects_bodies
    F, P = objects_bodies.lying_skeleton()
    T.body(F, P, at=(0, .40, z), k=.98)
    T.part('Lid', poses=[((0, 0, 0), (0, 0, 0)), ((-.62, -.20, .0), (0, 0, 80))], pivot=(0, .70, z))
    L = Shape('lid', 'stone', .7)
    lo, hi = np.array([-.53, .68, z - 1.02]), np.array([.53, .92, z + 1.02])

    def hip(p):
        x, zz = np.abs(p[..., 0]), np.abs(p[..., 2] - z)
        return np.maximum.reduce([(p[..., 1] - .735 - .155 * (1 - x / .50)) * .95, (p[..., 1] - .735 - .30 * (1 - zz / 1.0)) * .95, .695 - p[..., 1], x - .50, zz - 1.0]) - .004
    L.fn(hip, CRYPT, lo, hi)
    for a in (-1, 1):
        for b in (-1, 1):
            L.el((a * .475, .765, z + b * .975), (.050, .058, .050), CRYPT_LIT, .012).el((a * .475, .815, z + b * .975), (.024, .026, .024), CRYPT_LIT, .010)
            L.rc((a * .45, .755, z + b * .94), (a * .05, .885, z + b * .30), .028, .034, CRYPT_LIT, .012)
        L.rc((a * .46, .755, z), (a * .05, .880, z), .026, .032, CRYPT_LIT, .012)
    L.el((0, .885, z), (.13, .035, .30), CRYPT_LIT, .02)
    for i in range(9):
        L.el(((i % 3 - 1) * .055, .915, z + (i // 3 - 1) * .13), (.020, .014, .035), CRYPT_LIT, .004)
    L.cut = worn(.0035, 10, 5)
    L.paint = lambda v, n, c, a: stain(v, c, (.07, .12, .11), .54, .74, 6, 9, .5)
    T.bake(L)
    T.raw = ('l5sarco', {'0': 1, '1': 5})
    return T


# ---- shrines ------------------------------------------------------------------------------------------------------------------
@thing
def shrine():
    T = Thing('shrine', 'right', .0115, 6000)
    S = Shape('slab', 'stone', .8)
    S.bx((0, .72, .16), (.36, .66, .050), (.29, .29, .30), rnd=.006)
    S.lathe([(.47, 0), (.47, .055), (.42, .075), (.42, .115), (.38, .13)], (.36, .36, .37), (0, 0, .10), squash=(1, 1.12))
    S.bx((0, .5, .71), (1, 1, .5), GREY, op='-', rnd=0)
    S.bx((0, .035, .16), (.50, .035, .075), (.36, .36, .37), rnd=.006)
    A = [(x, y) for x, y in arc(0, 0, .46, 0, 180, 15, .40)]
    S.prism(A + [(x, y) for x, y in arc(0, 0, .29, 180, 0, 13, .25)], (0, 1.36, .045), .165, (.40, .40, .41), rnd=.010)
    S.prism([(x, y) for x, y in arc(0, 0, .36, 0, 180, 13, .30)] + [(-.36, -.10), (.36, -.10)], (0, 1.38, .18), .035, (.24, .24, .25))
    for s in (-1, 1):
        S.bx((s * .42, 1.315, .035), (.155, .045, .20), (.42, .42, .43), rnd=.012).bx((s * .50, 1.30, .035), (.10, .030, .17), (.42, .42, .43), rnd=.010, k=.02)
    S.cut = worn(.003, 14)
    S.paint = lambda v, n, c, a: c * (1 - .28 * (np.abs(fbm(v * np.array([13, 3, 13.])) - .5) < .035)[:, None])
    T.bake(S)
    B = Shape('blocks', 'stone', .7)
    C = (.25, .27, .36)
    for s in (-1, 1):
        for y, h in ((.15, .085), (1.165, .10)):
            B.bx((s * .405, y, -.045), (.072, h, .072), C, rnd=.008)
        B.bx((s * .405, .245, -.045), (.082, .016, .082), C, rnd=.006).bx((s * .405, 1.055, -.045), (.082, .016, .082), C, rnd=.006)
    T.bake(B)
    for s in (-1, 1):
        P = Shape('column', 'stone', .55, res=.85)

        def twist(p, s=s):
            x, zz, y = p[..., 0] - s * .405, p[..., 2] + .045, p[..., 1]
            r = np.hypot(x, zz)
            d = r - .043 + .016 * np.cos(np.arctan2(zz, x) * 2 + s * y * 34)
            return np.maximum(d * .75, np.abs(y - .65) - .40)
        P.fn(twist, (.66, .66, .68), (s * .405 - .07, .24, -.12), (s * .405 + .07, 1.06, .03))
        T.bake(P)
    X = (.86, .86, .88)
    T.part('Cross', only=[0])
    T.bake(Shape('cross', 'plain', .35, glow=.35, res=.7).bx((0, .92, .0), (.024, .235, .020), X, rnd=.006).bx((0, 1.02, .0), (.125, .024, .020), X, rnd=.006))
    # used up, it can turn on you: the cross lies on the floor, a horned head has broken through the slab
    T.part('Demon', only=[1])
    T.bake(Shape('fallen', 'plain', .35, glow=.15, res=.7).bx((-.40, .022, -.62), (.022, .018, .20), X, rot=(38, 0, 0), rnd=.006).bx((-.45, .022, -.69), (.105, .018, .022), X, rot=(38, 0, 0), rnd=.006))
    D = Shape('head', 'skin', .6)
    H, HL = (.30, .30, .31), (.38, .38, .40)
    D.el((0, 1.02, .02), (.135, .125, .15), H, .03).el((0, .955, -.13), (.080, .070, .13), H, .04).el((0, .935, -.25), (.055, .045, .06), HL, .03).el((0, .885, -.16), (.055, .028, .10), H, .02)
    D.el((0, 1.035, -.115), (.105, .022, .04), HL, .015)
    for s in (-1, 1):
        D.el((s * .065, .995, -.155), (.026, .018, .022), (.02, .02, .02), .004, op='-').el((s * .065, .995, -.142), (.018, .013, .012), (.80, .30, .06), .002)
        D.el((s * .028, .930, -.300), (.012, .014, .014), (.03, .03, .03), .004, op='-')
        for i in range(3):
            D.rc((s * (.03 + .022 * i), .915, -.27 + .035 * i), (s * (.032 + .022 * i), .885, -.275 + .035 * i), .009, .002, (.75, .72, .62), .002)
        D.chain([[s * .10, 1.08, .02, .045], [s * .22, 1.16, .04, .042], [s * .31, 1.10, .0, .036], [s * .33, .98, -.05, .028], [s * .27, .92, -.10, .018], [s * .21, .955, -.12, .005]], (.33, .32, .30), .012)
        D.chain([[s * .05, 1.12, .02, .028], [s * .09, 1.25, .03, .018], [s * .07, 1.36, .0, .004]], (.33, .32, .30), .01)
        D.rc((s * .11, .97, -.02), (s * .20, .93, .02), .022, .005, H, .01)
    D.rc((0, 1.13, .0), (0, 1.33, .02), .026, .004, (.33, .32, .30), .01)
    for _, i in ((0, 0),):                                                  # larger, and out through the arch
        k, o = 1.25, np.array([0, 1.0, .06])
        D.sh = [(b, (lambda f: lambda p: f((p - o - [0, 0, -.20]) / k + o) * k)(f), c, kk, op, tint, None if lo is None else (lo - o) * k + o + [0, 0, -.20], None if hi is None else (hi - o) * k + o + [0, 0, -.20]) for b, f, c, kk, op, tint, lo, hi in D.sh]
    T.bake(D)
    T.raw = ('lshrineg', {'0': 1, '1': 22})
    return T


@thing
def goat_shrine():
    T = Thing('goat_shrine', 'cam', .012, 3600)
    S = Shape('bowl', 'stone', .45, .22)
    S.lathe([(.50, 0), (.57, .05), (.625, .16), (.635, .22), (.60, .25), (.545, .25), (.51, .225), (.49, .14), (.05, .13)], (.41, .355, .18), rnd=.006)
    S.lathe([(.638, .165), (.655, .185), (.638, .205)], (.58, .51, .27), rnd=.003)
    S.cut = worn(.004, 13)
    T.bake(S)
    for s in (-1, 1):
        H = Shape('horn', 'bone', .5)
        H.chain([[s * .50, .22, .28, .070], [s * .565, .36, .30, .066], [s * .59, .50, .30, .058], [s * .57, .64, .29, .048], [s * .50, .76, .27, .036], [s * .44, .83, .25, .014]], (.42, .365, .18), .01)
        H.cut = lambda p, d: d + .012 * np.sin(p[..., 1] * 58) * step(.26, .34, p[..., 1])
        T.bake(H)

    def swirl(v, n, c, a):
        r, t = np.hypot(v[:, 0], v[:, 2]), np.arctan2(v[:, 2], v[:, 0])
        w = np.cos(t * 2 - r * 17 + .7 * fbm(v * 5) * 3)
        m = step(.55, .98, w)[:, None] * step(.06, .12, r)[:, None] * step(.47, .30, r)[:, None]
        return np.array([.022, .020, .030]) * (1 - m) + np.array([.62, .52, .24]) * m
    L = Shape('swirl', 'liquid', .12).lathe([(.52, .10), (.52, .205)], (.02, .02, .03))
    L.paint = swirl
    T.bake(L, ao=False)
    T.raw = ('goatshrn', {'0': 1})
    return T


# ---- fountains ----------------------------------------------------------------------------------------------------------------
def tiles(size, line, col):
    def paint(v, n, c, a):
        u = np.minimum(np.abs(np.mod(v[:, 0] / size + .5, 1) - .5), np.abs(np.mod(v[:, 2] / size + .5, 1) - .5))
        m = step(line, line * .4, u)[:, None] * .55
        c = c * (.70 + .62 * fbm(v * 5 + 2)[:, None])
        return c * (1 - m) + np.array(col) * m
    return paint


@thing
def pure_fountain():
    T = Thing('pure_fountain', 'none', .0145, 4200)
    c = (-.5, 0, -.5)

    def plan(p, g):
        """A long basin with round ends and a notch where the ends begin."""
        x, z = p[..., 0] - c[0], p[..., 2] - c[2]
        q = np.stack([np.abs(x) - .63, np.abs(z) - .68], -1)
        side = np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0)
        end = np.hypot(x, np.maximum(np.abs(z) - .60, 0)) - .58
        return np.minimum(side, end) - g
    S = Shape('basin', 'stone', .5)
    lo, hi = np.array([-1.2, -.02, -1.95]), np.array([.2, .30, .95])
    S.fn(lambda p: np.maximum(plan(p, .0), np.abs(p[..., 1] - .05) - .05) - .008, (.44, .44, .45), lo, hi)
    S.fn(lambda p: np.maximum(plan(p, -.045), np.abs(p[..., 1] - .13) - .05) - .008, (.40, .40, .41), lo, hi, k=.012)
    S.fn(lambda p: np.hypot(np.minimum(np.abs(plan(p, -.055)), 1), p[..., 1] - .205) - .055, (.52, .52, .53), lo, hi, k=.010)
    S.fn(lambda p: np.maximum(plan(p, -.115), .10 - p[..., 1]), (.40, .40, .44), lo, hi, op='-', k=.008)
    S.cut = worn(.003, 10)
    S.paint = lambda v, n, col, a: cracks(v, col, .30, 5, .02, (.30, .30, .32), 6)
    T.bake(S)
    W = Shape('water', 'liquid', .10).fn(lambda p: np.maximum(plan(p, -.10), np.abs(p[..., 1] - .14) - .03), (.35, .36, .40), lo, hi)
    W.paint = lambda v, n, c, a: stain(v, tiles(.42, .035, (.18, .20, .36))(v, n, c, a), (.27, .30, .45), .46, .62, 6, 3, .65)
    T.bake(W, ao=False)
    T.raw = ('pfountn', {'0': 1})
    return T


@thing
def murky_fountain():
    T = Thing('murky_fountain', 'none', .0145, 4200)
    c = (-.5, 0, -.5)
    S = Shape('basin', 'stone', .55)
    S.lathe([(1.06, 0), (1.07, .06), (1.045, .09), (1.00, .10), (1.00, .15), (1.04, .165), (1.07, .20), (1.06, .245), (1.02, .26), (.965, .245), (.94, .20), (.93, .10)], (.46, .46, .465), c, rnd=.006)
    S.cut = worn(.004, 9, 2)
    S.paint = lambda v, n, col, a: stain(v, cracks(v, col, .30, 5, .02, (.30, .30, .30), 7), (.30, .32, .27), .56, .72, 5, 4, .5)
    T.bake(S)
    W = Shape('water', 'liquid', .16).lathe([(.95, .08), (.95, .155)], (.33, .33, .34), c)
    W.paint = lambda v, n, col, a: col * (.55 + .85 * fbm(np.stack([np.hypot(v[:, 0] - c[0], v[:, 2] - c[2]) * 7, v[:, 1] * 0, np.arctan2(v[:, 2] - c[2], v[:, 0] - c[0]) * 1.2], 1) + fbm(v * 4)[:, None] * 1.5)[:, None])
    T.bake(W, ao=False)
    T.raw = ('mfountn', {'0': 1})
    return T


@thing
def tear_fountain():
    T = Thing('tear_fountain', 'none', .0125, 5200)
    D = Shape('drum', 'stone', .6).lathe([(.49, 0), (.50, .03), (.47, .06), (.47, .36), (.52, .40), (.50, .42)], (.46, .46, .465))

    def ashlar(v, n, c, a):
        row = np.floor(v[:, 1] / .072)
        u = np.mod(np.arctan2(v[:, 2], v[:, 0]) / (2 * np.pi) * 22 + .5 * np.mod(row, 2), 1)
        m = np.maximum(step(.06, .02, np.minimum(u, 1 - u)), step(.12, .04, np.mod(v[:, 1] / .072, 1)))[:, None] * (v[:, 1:2] < .38) * .5
        return c * (1 - m)
    D.paint = ashlar
    B = Shape('bowl', 'stone', .5).lathe([(.52, .38), (.60, .43), (.68, .52), (.715, .60), (.70, .645), (.655, .645), (.625, .60), (.56, .53), (.40, .50)], (.50, .50, .51), rnd=.006)
    B.cut = worn(.003, 10)
    C = Shape('column', 'stone', .5).lathe([(.16, .50), (.15, .58), (.095, .62), (.085, .78), (.105, .90), (.15, .95), (.155, 1.01), (.11, 1.07), (.05, 1.10)], (.50, .50, .505), rnd=.006)
    T.bake(D, B, C, occl=[B])
    W = Shape('water', 'liquid', .10).lathe([(.62, .52), (.62, .575)], (.35, .38, .52))
    T.bake(W, ao=False)
    # the water falls all round from the head of the column, but for a gap to the viewer (+x +z) where the column shows
    F = Shape('falls', 'liquid', .12, res=1.1)

    def dome(p):
        r, a = np.hypot(p[..., 0], p[..., 2]), np.arctan2(p[..., 2], p[..., 0]) - np.pi / 4
        a = np.abs((a + np.pi) % (2 * np.pi) - np.pi)
        t = np.clip((r - .05) / .47, 0, 1)
        d = np.abs(p[..., 1] - (1.09 + .20 * t - .72 * t * t)) * (.75 - .45 * t) - .022 - .016 * fbm(np.stack([np.cos(a) * 7, r * 2, np.sin(a) * 7], -1))
        return np.maximum.reduce([d, r - .56, .04 - r, (.62 - .25 * t - a) * r + .03 * np.sin(p[..., 1] * 23)])
    F.fn(dome, (.38, .41, .56), (-.58, .50, -.58), (.58, 1.20, .58))

    def foam(v, n, c, a):
        t = np.arctan2(v[:, 2], v[:, 0])
        m = np.clip(step(.50, .72, fbm(np.stack([np.cos(t) * 9, v[:, 1] * 1.6, np.sin(t) * 9], 1))) + .8 * step(.3, .9, (v[:, 2] - v[:, 0]) * 1.4), 0, 1)[:, None]
        return c * (.75 + .5 * fbm(v * 6)[:, None]) * (1 - m) + np.array([.60, .58, .66]) * m
    F.paint = foam
    T.bake(F, ao=False)
    T.raw = ('tfountn', {'0': 1})
    return T


@thing
def blood_fountain():
    T = Thing('blood_fountain', 'none', .012, 6000)
    G = (.33, .33, .335)
    S = Shape('basin', 'stone', .7)
    S.lathe([(.66, 0), (.69, .04), (.66, .08), (.63, .10), (.66, .15), (.72, .20), (.725, .245), (.69, .265), (.63, .25), (.60, .20), (.59, .08)], G, rnd=.006)
    S.cut = worn(.006, 13, 3)
    T.bake(S)
    W = Shape('blood', 'liquid', .10).lathe([(.62, .10), (.62, .205)], WET)
    T.bake(W, ao=False)
    K = Shape('skulls', 'stone', .75, res=.8)
    for a, k in ((100, .62), (118, .70), (150, .72), (166, .60)):           # skulls worked into the rim at the lower left
        t = np.radians(a)
        skull(K, (.665 * np.cos(t), .175, .665 * np.sin(t)), k, yaw=-90 - a, col=(.42, .42, .42), jaw=False)
    T.bake(K)
    # the winged thing that spits: it crouches on the far rim
    o = np.array([.16, .25, -.66])
    D = Shape('imp', 'skin', .6, res=.85)
    C, L = (.27, .27, .28), (.36, .36, .37)
    D.el(o + [0, .20, 0], (.085, .125, .080), C, .03, (0, 24, 0)).el(o + [0, .28, .06], (.095, .070, .070), L, .03).el(o + [0, .37, .13], (.052, .052, .064), L, .02).el(o + [0, .35, .19], (.030, .024, .034), L, .015)
    for s in (-1, 1):
        D.rc(o + [s * .05, .10, .0], o + [s * .13, .14, .10], .050, .034, C, .02).rc(o + [s * .13, .14, .10], o + [s * .10, .02, .06], .032, .024, C, .015).el(o + [s * .10, .005, .095], (.030, .016, .050), C, .01)
        D.rc(o + [s * .08, .29, .05], o + [s * .16, .18, .12], .030, .022, C, .015).rc(o + [s * .16, .18, .12], o + [s * .11, .04, .15], .022, .016, C, .01)
        D.rc(o + [s * .032, .405, .12], o + [s * .075, .48, .09], .016, .003, L, .006)
        D.el(o + [s * .022, .378, .185], (.011, .009, .010), (.70, .10, .04), .002)
    D.chain([[o[0], o[1] + .10, o[2] - .06, .028], [o[0] + .10, o[1] + .10, o[2] - .14, .020], [o[0] + .24, o[1] + .16, o[2] - .10, .014], [o[0] + .28, o[1] + .26, o[2] - .06, .010]], C, .008)
    T.bake(D)
    for s, tip, mid in ((-1, (-.30, 1.10, -.10), (-.17, .60, -.10)), (1, (.40, .78, -.20), (.18, .56, -.08))):
        a = o + np.array([s * .05, .30, -.02])
        b, t = o + np.array(mid), o + np.array(tip)
        low = o + np.array([s * .16, .20, -.10])
        rows = []
        for u in np.linspace(0, 1, 9):
            top = (1 - u) ** 2 * a + 2 * u * (1 - u) * b + u * u * t
            rows.append([top + (low + (t - low) * u * .9 - top) * w * (1 - .75 * u) + np.array([0, 0, .03 * np.sin(np.pi * w)]) for w in np.linspace(0, 1, 6)])
        T.sheet(rows, .010, (.24, .24, .26), 'skin', .7)
        T.tube([r[0] for r in rows], np.linspace(.020, .006, 9), L, 'skin', .6, 0)
    m = o + np.array([0, .345, .215])
    T.tube([m + np.array([-.02 * t, .05 * t * 2 - .42 * t * t, .34 * t]) for t in np.linspace(0, 1, 9)], np.linspace(.012, .020, 9), (.38, .05, .045), 'liquid', .12, 0)
    T.raw = ('bloodfnt', {'0': 1})
    return T


# ---- in the Cathedral's wall niches (plan item 111) ------------------------------------------------------------------------------
NICHE = (.415, .395, .385)       # a warmer stone than the walls, as in the original


@thing
def stone_cross():
    """A cross with flared, lobed arms on a round foot."""
    T = Thing('stone_cross', 'left', .0115, 2600)
    S = Shape('foot', 'stone', .75)
    S.lathe([(.255, 0), (.262, .02), (.255, .062), (.225, .075), (.215, .105), (.165, .118), (.150, .150)], NICHE, rnd=.006)
    S.cut = worn(.005, 12, 2)
    S.paint = panel_wear(5, .3)
    T.bake(S)
    C = Shape('cross', 'stone', .75)
    y = .90
    C.prism([(-.098, .13), (.098, .13), (.082, .24), (.056, y), (-.056, y), (-.082, .24)], (0, 0, 0), .058, NICHE, k=.006, rnd=.010)
    for ax, ay, ln in ((1, 0, .33), (-1, 0, .33), (0, 1, .235)):
        def at(u, w, ax=ax, ay=ay):
            return (ax * u - ay * w, y + ay * u + ax * w)
        C.prism([at(0, -.054), at(ln * .45, -.060), at(ln, -.098), at(ln, .098), at(ln * .45, .060), at(0, .054)], (0, 0, 0), .050, NICHE, k=.008, rnd=.010)
        for u, w, r in ((ln + .015, .072, .062), (ln + .015, -.072, .062), (ln + .060, 0, .070)):
            q = at(u, w)
            C.el((q[0], q[1], 0), (r, r, .062), NICHE, .020)
    C.el((0, y, -.050), (.050, .050, .026), NICHE, .012)
    C.cut = worn(.005, 13, 7)
    C.paint = panel_wear(8, .35)
    T.bake(C)
    return T


@thing
def stone_knight():
    """A knight in plate, his hands on the hilt of the sword that stands before him, on a round foot."""
    T = Thing('stone_knight', 'left', .012, 8000)
    B = Shape('foot', 'stone', .75)
    B.lathe([(.275, 0), (.282, .02), (.275, .055), (.245, .066), (.240, .092), (.205, .104), (.200, .135)], NICHE, rnd=.006)
    B.cut = worn(.005, 12, 4)
    B.paint = panel_wear(6, .3)
    T.bake(B)
    K, top = .80, .138
    h = heroes.man(heroes.Hero('stone_knight', 'x', 6000, .0134, **heroes.WJ))
    r, F = h.r, h.F
    heroes.visor_helm(h, NICHE, NICHE, 1.0, crest=.7)
    for S_, s_ in heroes.SIDES:
        t = heroes.both(heroes.along(r, 'thigh.' + S_, 'shin.' + S_, .10, .84), lambda p: p[..., 2] - .035)
        h.layer('cuisse', 'stone', NICHE, .026, t, ('thigh.' + S_,))
        P = heroes.Part('knee', 'stone', .7, res=.7).el('shin.' + S_, r['shin.' + S_] + [0, .005, -.045], (.056, .062, .050), NICHE, .01)
        F.bake(P, ao=False)
        h.layer('sleeve', 'stone', NICHE, .016, heroes.both(heroes.along(r, 'upper_arm.' + S_, 'forearm.' + S_, -.6, 1.9), lambda p, s=s_: .10 - s * p[..., 0]), ('chest', 'upper_arm.' + S_, 'forearm.' + S_))
        h.pauldron(S_, NICHE, .118, 3, edge=NICHE, kind='stone', rough=.7, metal=0)
    t = heroes.both(heroes.ab(.86), lambda p: p[..., 1] - 1.225 - .25 * np.abs(p[..., 0]), lambda p: np.abs(p[..., 0]) - .20)
    h.layer('breastplate', 'stone', NICHE, .030, t, heroes.TRUNK, lines=(.93, .99))
    F.bake(heroes.skirt(r, 'coat', 'stone', NICHE, .885, .48, .168, .200, .150, .180, rough=.7, fold=kit.pleats(12, .012, .85, .5)))
    F.bake(kit.belt(r, .880, .180, .148, NICHE, .020, NICHE))
    h.gloves(NICHE, .10, .018, 1.14, 'stone', .7, 0)
    h.boots(NICHE, .40, .020, 'stone', .7, 0, wd=.050)
    grip = (.0, .80, -.27)
    F.meta = {}
    T.body(F, dict(at=(0, .795, 0), hips=(0, 0, 0), chest=(0, -3, 0), neck=(0, 0, 0), head=(0, -7, 0), rg=(grip[0] + .012, grip[1] + .085, grip[2]), rhp=(1, -.5, .5), rhd=(-.55, -.75, -.1),
                   lg=(grip[0] - .012, grip[1] + .020, grip[2]), lhp=(-1, -.5, .5), lhd=(.55, -.75, -.1), rf=(.105, .083, -.02), rfp=(.25, 0, -1), rfr=(-16, 0, 0), lf=(-.105, .083, -.02), lfp=(-.25, 0, -1), lfr=(16, 0, 0)),
           at=(0, top, .03), k=K)
    g = T.cur['fig']
    for i, m in enumerate(g.M):                                        # hair, skin and steel: all of one stone
        l = np.clip((g.C[i] @ [.3, .59, .11]) / .46, .62, 1.08)[:, None]
        g.C[i] = np.array(NICHE) * (.35 + .65 * l) if i else g.C[i]
        g.M[i] = np.tile([.75, 0, 0, PATTERN['stone'] / 16.0], (len(m), 1))
    x, y, z = grip[0] * K, grip[1] * K + top, grip[2] * K + .03
    W = Shape('sword', 'stone', .7)
    W.prism([(-.030, y - .05), (.030, y - .05), (.024, top + .05), (0, top - .015), (-.024, top + .05)], (x, 0, z), .010, NICHE, k=.003, rnd=.004)
    W.bx((x, y - .045, z), (.105, .016, .018), NICHE, rnd=.006).rc((x, y - .05, z), (x, y + .125, z), .017, .015, NICHE).el((x, y + .135, z), (.030, .030, .022), NICHE, .006)
    T.bake(W)
    return T


@thing
def burial_slabs():
    """Two graves in the wall, one over the other: each a framed slab with its plate and an iron ring."""
    T = Thing('burial_slabs', 'left', .0105, 3000)
    for i, (y, x) in enumerate(((.53, .0), (1.33, .0))):
        S = Shape('slab', 'stone', .75)
        S.bx((x, y, -.020), (.365, .325, .045), NICHE, rnd=.012).bx((x, y - .010, -.062), (.300, .270, .022), tuple(np.array(NICHE) * 1.06), rnd=.008)
        S.bx((x, y + .315, -.040), (.385, .030, .062), NICHE, rnd=.010, k=.008)
        S.bx((x, y + .115, -.095), (.215, .070, .026), (.13, .12, .115), rnd=.005, op='-')
        S.cut = worn(.006, 11, 3 + i)
        S.paint = panel_wear(11 + 4 * i, .45)
        T.bake(S)
        T.block((x, y + .115, -.071), (.212, .067, .004), (.15, .145, .14), rough=.6)
        for j in range(3):                                             # what is left of the name
            T.block((x + (.02, -.03, .01)[j], y + .152 - j * .036, -.0765), ((.150, .120, .135)[j], .0055, .0025), (.30, .28, .27))
        c = np.array([x + .02, y - .105, -.094])
        T.tube([c + [.070 * np.cos(a), .070 * np.sin(a), -.012 * np.sin(a)] for a in np.linspace(0, 2 * np.pi, 15)[:-1]], .0125, (.12, .115, .11), 'metal', .55, .35, 6, True)
        T.block(c + [0, .072, .004], (.022, .020, .022), (.14, .13, .125), kind='metal', rough=.55, metal=.35)
    return T


# ---- stands, lamps, holes --------------------------------------------------------------------------------------------------------
@thing
def stone_stand():
    T = Thing('stone_stand', 'cam', .011, 2600)
    S = Shape('stand', 'stone', .6)
    S.lathe([(.20, 0), (.215, .025), (.19, .06), (.155, .07), (.15, .10), (.10, .125), (.055, .16), (.040, .22), (.038, .58), (.055, .63), (.10, .665), (.30, .69), (.355, .705), (.36, .735), (.34, .755), (.30, .745)], (.32, .32, .33), rnd=.005)
    S.cut = worn(.003, 14)

    def gilt(v, n, c, a):
        g = np.maximum(step(.70, .72, v[:, 1]), step(.07, .05, v[:, 1]))[:, None] * step(.38, .52, fbm(v * 9 + 4))[:, None]
        return c * (1 - g) + np.array([.31, .27, .13]) * (.6 + .7 * fbm(v * 22)[:, None]) * g
    S.paint = gilt
    T.bake(S)
    T.raw = ('rockstan', {'0': 1})
    return T


@thing
def pedestal():
    T = Thing('pedestal', 'cam', .0105, 4200)
    K, KL = (.135, .135, .145), (.20, .20, .215)
    S = Shape('foot', 'stone', .55)
    S.lathe([(.155, 0), (.165, .04), (.13, .09), (.115, .14), (.15, .20), (.165, .27), (.14, .33), (.115, .37), (.15, .44), (.24, .52), (.30, .565), (.315, .61), (.285, .65), (.225, .66), (.20, .625), (.05, .615)], K, rnd=.005, flute=(8, .018, .08, .50))
    for a in (90, 210, 330):
        t = np.radians(a)
        x, z = np.cos(t), np.sin(t)
        S.rc((.27 * x, .62, .27 * z), (.29 * x, .71, .29 * z), .042, .026, KL, .02)
    S.cut = worn(.010, 17, 2)
    T.bake(S)
    H = Shape('horns', 'bone', .35, .2, res=.8)
    for a, y in ((20, .40), (160, .40), (270, .36), (60, .20), (200, .18), (320, .20)):
        t = np.radians(a)
        x, z, k = np.cos(t), np.sin(t), 1.0 if y > .3 else .75
        H.chain([[.10 * x, y - .04, .10 * z, .020], [.22 * x * k, y - .07, .22 * z * k, .017], [.31 * x * k, y - .02, .31 * z * k, .012], [.33 * x * k, y + .07 * k, .33 * z * k, .003]], (.62, .62, .66), .005)
    T.bake(H)
    T.part('Blood', only=[1, 2, 3]).bake(Shape('blood', 'liquid', .10).lathe([(.215, .60), (.215, .642)], WET), ao=False)
    for i, a in enumerate((90, 210, 330)):
        t = np.radians(a)
        G = Shape('stone', 'plain', .18, .0, glow=.25, res=.8).el((.292 * np.cos(t), .765, .292 * np.sin(t)), (.042, .062, .042), (.50, .05, .05), .004)
        T.part('Stone%d' % (i + 1), only=list(range(i + 1, 4))).bake(G)
    T.raw = ('pedistl', {'0': 1, '1': 2, '2': 3, '3': 4})
    return T


@thing
def crypt_lamp():
    T = Thing('crypt_lamp', 'none', .0115, 4600)
    T.grade = (.85, .74)
    S = Shape('lamp', 'stone', .7)
    S.prism([(-.27, 0), (.27, 0), (.225, .21), (-.225, .21)], (0, 0, 0), .245, CRYPT, rnd=.006)
    for x in (-.14, 0, .14):
        for s in (-1, 1):
            S.bx((x, .07, s * .262), (.028, .075, .03), CRYPT_DARK, op='-', rnd=.005).bx((s * .262, .07, x), (.03, .075, .028), CRYPT_DARK, op='-', rnd=.005)
    S.bx((0, .24, 0), (.235, .028, .235), CRYPT_LIT, rnd=.008).bx((0, .65, 0), (.175, .40, .175), CRYPT, rnd=.006).bx((0, .97, 0), (.245, .030, .245), CRYPT_LIT, rnd=.008)
    S.bx((0, 1.12, 0), (.195, .13, .195), CRYPT, rnd=.006).bx((0, 1.29, 0), (.245, .045, .245), CRYPT_LIT, rnd=.010).bx((0, 1.33, 0), (.175, .07, .175), CRYPT_DARK, op='-', rnd=.01)
    for s in (-1, 1):
        for y, r in ((.42, .060), (.62, .060), (.82, .060), (1.12, .075)):
            w = .176 if y < 1 else .196
            S.torus((s * w, y, 0), r, .016, CRYPT_LIT, (0, 0, 90)).torus((0, y, s * w), r, .016, CRYPT_LIT, (0, 90, 0))
        for t in (-1, 1):
            S.bx((s * .165, .62, t * .165), (.022, .36, .022), CRYPT_LIT, rnd=.006)
    S.cut = worn(.003, 12, 6)
    S.paint = lambda v, n, c, a: stain(v, c, (.06, .11, .10), .54, .74, 7, 3, .5)
    T.bake(S)
    E = Shape('embers', 'stone', .8, glow=1.0, res=.9)
    r = np.random.RandomState(4)
    for i in range(12):
        x, z = r.uniform(-.13, .13, 2)
        E.el((x, 1.275 + r.uniform(0, .012), z), (.038, .026, .034), (.10, .10, .12), .006, (r.uniform(0, 180), 0, 0))
    hot = lambda v: step(.52, .72, fbm(v * 16 + 2) + .5 * step(.10, .17, np.maximum(np.abs(v[:, 0]), np.abs(v[:, 2]))))
    E.paint = lambda v, n, c, a: c * (1 - hot(v)[:, None]) + np.array([.95, .20, .06]) * hot(v)[:, None]
    E.glowmap = lambda v: hot(v) * .9
    T.bake(E, ao=False)
    T.flame((0, 1.27, 0), .26, .20, .55)
    T.raw = ('l5light', {'0': 1})
    return T


@thing
def flame_hole():
    T = Thing('flame_hole', 'none', .010, 900)
    T.bake(Shape('ring', 'stone', .7).lathe([(.185, -.02), (.19, .012), (.165, .024), (.135, .012), (.13, -.02)], (.34, .33, .33), rnd=.004))
    T.bake(Shape('dark', 'plain', .9).lathe([(.14, -.02), (.14, -.004)], (.012, .010, .010)), ao=False)
    T.flame((0, .0, 0), .52, 1.10, 1.1, only=[1])
    T.raw = ('flame1', {'0': 1, '1': 11})
    return T


@thing
def trap_hole():
    """On the room face of a wall on the cell's far right edge (kit WALL_THICKNESS)."""
    T = Thing('trap_hole', 'none', .008, 700)
    z = -.5 + .32 + .012
    T.bake(Shape('rim', 'stone', .7).torus((0, .86, z), .108, .022, (.26, .26, .26), (0, 90, 0), squash=(1, 1.30)))
    T.bake(Shape('dark', 'plain', .95).el((0, .86, z - .004), (.104, .136, .010), (.008, .008, .008), .002), ao=False)
    T.raw = ('traphole', {'0': 2})
    return T


@thing
def water_pool():
    T = Thing('water_pool', 'none', .012, 300)
    W = Shape('water', 'liquid', .08).bx((0, .004, 0), (.49, .008, .49), (.20, .24, .46), rnd=.004)
    T.bake(W, ao=False)
    T.raw = ('miniwatr', {'0': 1})
    return T


# ---- the magic circles -----------------------------------------------------------------------------------------------------------
def circle(name, lines, pictures):
    """The lines shine and light the stone beside them: gold while the circle waits (the lock of Lazarus' quest has to be found),
    red under the hero, as the original's."""
    T = Thing(name, 'none', .0125, 5200)
    R0 = .88
    for st in (0, 1):
        T.part('Cold' if st == 0 else 'Lit', only=[st])
        P = Shape('disc', 'stone', .7 if st == 0 else .6, glow=1.0)
        shine = np.array([(.98, .74, .30), (.72, .10, .07)][st])
        P.fn(lambda p: np.maximum(np.maximum(np.hypot(p[..., 0], p[..., 2]) - R0, np.abs(p[..., 1] - .006) - .012),
                                  p[..., 1] - .018 + .012 * step(.017, .009, lines(p[..., 0], p[..., 2]))), (.26, .26, .265), (-R0, -.01, -R0), (R0, .03, R0), .001)
        m = lambda v: step(.022, .012, lines(v[:, 0], v[:, 2])) * (.55 + .6 * fbm(v * 15))
        halo = lambda v: .34 * step(.085, .012, lines(v[:, 0], v[:, 2])) ** 1.5
        full = lambda v: np.clip(np.maximum(m(v), halo(v)), 0, 1)
        P.paint = lambda v, n, c, a, shine=shine: c * (1 - full(v))[:, None] + shine * full(v)[:, None]
        P.glowmap = lambda v: full(v) * .62
        T.bake(P, ao=False)
    T.raw = ('mcirl', pictures)
    return T


def seg(x, z, a, b):
    d = np.array(b) - np.array(a)
    t = np.clip(((x - a[0]) * d[0] + (z - a[1]) * d[1]) / (d @ d), 0, 1)
    return np.hypot(x - a[0] - t * d[0], z - a[1] - t * d[1])


def rune(x, z, cx, cz, k, i):
    """A small sign: a hook, a bar and a dot, different at each place."""
    a = i * 2.4
    q = lambda u, w: (cx + k * (u * np.cos(a) - w * np.sin(a)), cz + k * (u * np.sin(a) + w * np.cos(a)))
    d = np.minimum(seg(x, z, q(-.6, -1), q(.2 * (i % 3), .9)), seg(x, z, q(-.7, .3 * (i % 2)), q(.8, -.4)))
    return np.minimum.reduce([d, seg(x, z, q(.8, -.4), q(.5, .8)), np.abs(np.hypot(x - q(-.7, .7)[0], z - q(-.7, .7)[1]) - .16 * k)])


@thing
def circle_star():
    def lines(x, z):
        r = np.hypot(x, z)
        d = np.minimum(np.abs(r - .855), np.abs(r - .70))
        p = [(.70 * np.cos(np.radians(45 + 72 * i)), .70 * np.sin(np.radians(45 + 72 * i))) for i in range(5)]
        for i in range(5):
            d = np.minimum(d, seg(x, z, p[i], p[(i + 2) % 5]))
        for i in range(10):
            t = np.radians(63 + 36 * i)
            d = np.minimum(d, rune(x, z, .775 * np.cos(t), .775 * np.sin(t), .052, i))
        for i in range(5):
            t = np.radians(81 + 72 * i)
            d = np.minimum(d, rune(x, z, .46 * np.cos(t), .46 * np.sin(t), .070, i + 3))
        return d
    return circle('circle_star', lines, {'0': 1, '1': 2})


@thing
def circle_rings():
    def lines(x, z):
        r = np.hypot(x, z)
        d = np.minimum.reduce([np.abs(r - .855), np.abs(r - .60), np.abs(r - .35), np.abs(r - .33)])
        for i in range(9):
            t = np.radians(45 + 40 * i)
            d = np.minimum(d, rune(x, z, .74 * np.cos(t), .74 * np.sin(t), .080, i))
        for i in range(6):
            t = np.radians(20 + 60 * i)
            d = np.minimum(d, rune(x, z, .475 * np.cos(t), .475 * np.sin(t), .060, i + 5))
        return np.minimum(d, rune(x, z, 0, 0, .10, 2))
    return circle('circle_rings', lines, {'0': 3, '1': 4})


# ---- broken walls, the Crypt's stones and its lava (plan item 114) ------------------------------------------------------------------
VAULT, VAULT_DARK = (.270, .260, .282), (.122, .114, .127)        # the Crypt's walls and what lies in their shadow
LAVA = (1.0, .40, .06)


def block_heap(T, blocks, col, seed=0, cut=.012):
    """blocks: (x, y, z, half sizes, (yaw, pitch, roll)): broken ashlar, no two alike."""
    for i, (x, y, z, h, rot) in enumerate(blocks):
        P = Shape('block', 'stone', .82, res=1.25).bx((x, y, z), h, tuple(np.array(col) * (.88 + .24 * ((i * 7 + seed) % 5) / 4)), rot=rot, rnd=min(h) * .14)
        P.cut = worn(cut, 8, seed + i)
        T.bake(P)


@thing
def wall_breach():
    """Stones have fallen out of a wall's face: a dark ragged hole and the loose ones on its rim. The wall's face is z = 0."""
    T = Thing('wall_breach', 'left', .012, 1500)
    H = Shape('hole', 'stone', .95).prism([(-.30, .40), (-.12, .33), (.10, .37), (.27, .34), (.31, .52), (.20, .60), (.24, .76), (.05, .80), (-.02, .93), (-.19, .88), (-.17, .70), (-.33, .62)], (0, 0, .002), .010, (.045, .042, .044), rnd=.004)
    T.bake(H)
    block_heap(T, [(-.33, .46, -.030, (.085, .058, .050), (14, 4, 7)), (.32, .45, -.022, (.080, .062, .045), (-10, 3, -6)), (.24, .69, -.026, (.075, .055, .045), (8, -6, 11)),
                   (-.23, .79, -.024, (.080, .052, .044), (-12, 5, -9)), (-.02, .375, -.040, (.095, .050, .060), (22, -8, 4)), (.07, .86, -.018, (.090, .050, .040), (5, 6, -14))], (.235, .230, .240), 3, .009)
    return T


@thing
def crypt_rocks():
    """A piece of the vault that came down: great carved blocks across each other."""
    T = Thing('crypt_rocks', 'none', .0145, 2600)
    block_heap(T, [(-.18, .270, -.06, (.34, .20, .24), (24, 16, 9)), (.30, .235, .16, (.24, .19, .21), (-38, -14, 18)), (.06, .470, -.10, (.25, .13, .17), (52, 24, -20)), (-.38, .105, .34, (.17, .10, .13), (70, 6, -8)),
                   (.18, .085, .47, (.12, .085, .10), (15, -9, 12)), (.52, .085, -.24, (.14, .085, .10), (-20, 8, 10)), (-.52, .055, -.02, (.08, .055, .065), (33, 5, 0)), (-.06, .045, .52, (.06, .045, .055), (61, 0, 8))], VAULT, 1, .016)
    B = Shape('band', 'stone', .8)                                   # the carved band that ran round the vault
    B.bx((-.20, .30, .155), (.30, .030, .020), tuple(np.array(VAULT) * 1.15), rot=(24, 16, 9), rnd=.008)
    B.cut = worn(.006, 12, 5)
    T.bake(B)
    return T


@thing
def throne_demon():
    """A horned lord of stone on his throne, hands on its arms, his feet on a step."""
    T = Thing('throne_demon', 'left', .0135, 7600)
    S = Shape('throne', 'stone', .78)
    S.bx((0, .065, -.02), (.50, .065, .58), VAULT, rnd=.012).bx((0, .33, .10), (.40, .24, .36), VAULT, rnd=.012)
    S.prism([(-.40, .10), (.40, .10), (.40, 1.30), (.27, 1.56), (0, 1.70), (-.27, 1.56), (-.40, 1.30)], (0, 0, .42), .070, VAULT, rnd=.012)
    for s in (-1, 1):
        S.bx((s * .385, .72, .06), (.065, .050, .36), VAULT, rnd=.014, k=.010).bx((s * .385, .44, -.26), (.055, .26, .050), VAULT, rnd=.012)
        S.el((s * .385, .745, -.32), (.078, .066, .066), VAULT, .02)
        S.rc((s * .345, 1.30, .40), (s * .400, 1.62, .40), .050, .008, VAULT, .02)
    S.bx((0, .125, -.70), (.30, .125, .19), VAULT, rnd=.014).bx((0, .16, -.892), (.20, .055, .010), VAULT_DARK, rnd=.004, op='-')
    S.cut = worn(.006, 12, 6)
    S.paint = panel_wear(17, .4)
    T.bake(S)
    D = Shape('lord', 'stone', .74)
    C = tuple(np.array(VAULT) * 1.10)
    D.el((0, .70, .10), (.235, .150, .190), C, .06).el((0, .93, .13), (.200, .200, .150), C, .07).el((0, 1.13, .11), (.270, .165, .165), C, .07)
    for s in (-1, 1):
        D.el((s * .105, 1.16, -.015), (.125, .085, .055), C, .035)                                       # the chest
        D.el((s * .285, 1.20, .10), (.105, .100, .105), C, .04)
        D.rc((s * .305, 1.17, .09), (s * .375, .90, .03), .078, .062, C, .035).rc((s * .375, .90, .03), (s * .378, .800, -.24), .062, .046, C, .025)
        D.el((s * .378, .800, -.30), (.055, .035, .070), C, .02)
        D.rc((s * .125, .68, .02), (s * .185, .67, -.42), .118, .092, C, .04).el((s * .188, .665, -.45), (.090, .088, .085), C, .03)
        D.rc((s * .188, .62, -.46), (s * .170, .30, -.60), .082, .052, C, .03).el((s * .172, .285, -.70), (.070, .042, .120), C, .025)
        D.chain([[s * .070, 1.500, .03, .046], [s * .165, 1.585, .06, .042], [s * .245, 1.545, .05, .034], [s * .270, 1.440, .00, .024], [s * .235, 1.360, -.06, .010]], C, .015)
        D.el((s * .042, 1.440, -.118), (.020, .013, .030), VAULT_DARK, .004, op='-')
    D.rc((0, 1.22, .08), (0, 1.36, .03), .085, .075, C, .04).el((0, 1.430, .00), (.098, .110, .108), C, .03).el((0, 1.375, -.085), (.056, .060, .072), C, .03)
    D.el((0, 1.470, -.075), (.078, .018, .035), C, .015).rc((0, 1.33, -.120), (0, 1.235, -.115), .026, .006, C, .015)      # brow and beard
    D.el((0, .60, -.13), (.120, .090, .180), C, .05)                                                                     # the cloth over his lap
    D.cut = worn(.004, 15, 9)
    D.paint = panel_wear(23, .3)
    T.bake(D)
    return T


def pillar_foot(S, top, tilt=0):
    S.bx((0, .15, 0), (.31, .15, .31), VAULT, rnd=.014).bx((0, top / 2, 0), (.24, top / 2, .24), VAULT, rnd=.012)
    for y in (.36, .74):
        S.bx((0, y, 0), (.265, .030, .265), VAULT, rnd=.008)
    for x, z, r, d in ((.17, .10, .17, .16), (-.14, .19, .15, .10), (.02, -.19, .14, .22)):                 # its broken top
        S.el((x, top + .02, z), (r, d, r), VAULT_DARK, .015, op='-')
    S.cut = worn(.010, 11, 3)
    S.paint = panel_wear(31, .4)
    return S


def molten(v):
    """How hot: veins of light in a dark crust."""
    return np.clip(1.35 - 2.2 * np.abs(fbm(v * 6.5 + 2.0) - .5) * 2, .12, 1.0)


def lava(S):
    S.paint = lambda v, n, c, a: np.array([.10, .030, .020]) * (1 - molten(v)[:, None]) + np.array(LAVA) * molten(v)[:, None]
    S.glowmap = lambda v: molten(v) ** 1.5
    return S


def pool(S, pts):
    for x, z, r in pts:
        S.el((x, .004, z), (r, .022, r * .86), LAVA, .03)
    return S


@thing
def lava_stump():
    """What is left of a pillar; lava wells out of it and runs down its corner."""
    T = Thing('lava_stump', 'none', .013, 3600)
    T.bake(pillar_foot(Shape('stump', 'stone', .8), 1.12))
    L = Shape('lava', 'rock', .55, glow=1.0)
    L.el((.02, 1.03, .02), (.200, .060, .200), LAVA, .02)
    L.chain([[.17, 1.04, .17, .075], [.255, .92, .255, .070], [.268, .50, .268, .058], [.325, .24, .325, .070], [.345, .03, .345, .090]], LAVA, .03)
    T.bake(lava(pool(L, [(.40, .40, .24), (.24, .52, .16), (.55, .26, .17)])))
    block_heap(T, [(.54, .055, -.30, (.11, .055, .08), (30, 6, 9)), (-.40, .045, .42, (.08, .045, .07), (-20, 0, 12))], VAULT, 2)
    return T


@thing
def pillar_stump():
    """A pillar that broke; its upper half leans on it."""
    T = Thing('pillar_stump', 'none', .0135, 2400)
    T.bake(pillar_foot(Shape('stump', 'stone', .8), .98))
    F = Shape('fallen', 'stone', .8).bx((.35, .44, .04), (.17, .49, .17), VAULT, rot=(8, 0, 36), rnd=.014).bx((.29, .53, .04), (.193, .030, .193), VAULT, rot=(8, 0, 36), rnd=.008)
    F.cut = worn(.012, 10, 8)
    F.paint = panel_wear(37, .4)
    T.bake(F)
    block_heap(T, [(.62, .07, .10, (.12, .07, .09), (40, 8, 5)), (.08, .06, .64, (.10, .06, .08), (-15, 4, 10)), (-.42, .045, .26, (.07, .045, .06), (22, 0, 0))], VAULT, 4)
    return T


@thing
def lava_pour():
    """Lava down one face of a standing pillar and round its foot; the pillar's own middle is x = z = 0."""
    T = Thing('lava_pour', 'none', .013, 2600)
    L = Shape('lava', 'rock', .55, glow=1.0)
    L.chain([[.255, 1.92, .06, .020], [.262, 1.55, .09, .046], [.262, 1.10, .04, .052], [.268, .62, .08, .056], [.320, .26, .05, .066], [.360, .03, .06, .080]], LAVA, .03)
    L.chain([[.262, 1.62, .09, .030], [.258, 1.18, .17, .026], [.262, .80, .15, .010]], LAVA, .03)
    T.bake(lava(pool(L, [(.50, .08, .26), (.42, .36, .20), (.16, .46, .20), (.70, -.06, .16), (-.12, .48, .13)])))
    return T
