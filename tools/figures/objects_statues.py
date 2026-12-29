"""The Crypt's statues (plan item 151): a horned lord on his throne and a winged demoness on a block, both of dark polished stone.
Their bodies are figures as the monsters are, frozen in a pose and turned to stone."""
import numpy as np

import kit
from kit import SIDES, joints
from mob import ribs
from objects_stone import VAULT, VAULT_DARK
from pose import POINTS
from sculpt import PATTERN, Fig, Part, fbm, stain, step
from thing import Shape, Thing, worn

OBJECTS = {}
STONE = (.430, .420, .452)
ROUGH, METAL = .40, .28            # it shines a little, as the original's stone does


def thing(fn):
    OBJECTS[fn.__name__] = fn
    return fn


def petrify(T, F, P, at, k, col=STONE):
    """The figure F in the pose P becomes part of T, of one stone: its colours are only light and dark now."""
    G = T.cur['fig']
    first = len(G.C)
    T.body(F, P, at=at, k=k)
    lum = [c @ [.3, .59, .11] for c in G.C[first:]]
    mid = np.median(np.concatenate(lum))
    for i, q in enumerate(lum):
        light = np.clip((q / mid) ** .75, .38, 1.40)
        G.C[first + i] = np.clip(np.array(col) * light[:, None], 0, 1)
        m = G.M[first + i].copy()
        m[:] = ROUGH, METAL, 0, PATTERN['stone'] / 16.0
        G.M[first + i] = m
    return T


def weathered(seed):
    """Dark in its hollows, with veins; the edges are worn bright."""
    def paint(v, n, c, a):
        vein = step(.020, 0, np.abs(fbm(v * 5.0 + seed) - .5))[:, None]
        return stain(v, c * (.55 + .50 * np.clip(a, 0, 1)[:, None]) * (1 - .30 * vein), (.13, .125, .14), .56, .74, 6, seed, .45)
    return paint


def on_the_arm(P, r, S, k, col, nail):
    """A big hand that lies flat, its fingers bent down over an edge: along -y at rest, the palm to the body's side."""
    s = -1 if S == 'L' else 1
    b, w = 'hand.' + S, r['hand.' + S]
    q = lambda x, y, z: w + np.array([s * x, y, z]) * k
    P.el(b, q(0, -.040, 0), np.array([.022, .050, .046]) * k, col, .018 * k).rc(b, q(0, .02, 0), q(0, -.03, 0), .026 * k, .028 * k, col, .018 * k)
    for i in range(4):
        z, ln = -.042 + .028 * i, (.92, 1.0, .96, .82)[i]
        a, m, e, t = q(.004, -.072, z), q(.008, -.072 - .046 * ln, z * 1.12), q(-.014, -.072 - .078 * ln, z * 1.16), q(-.050, -.072 - .084 * ln, z * 1.16)
        P.el(b, a, (.0145 * k,) * 3, col, .006 * k).rc(b, a, m, .0125 * k, .0118 * k, col, .005 * k).el(b, m, (.0135 * k,) * 3, col, .004 * k)
        P.rc(b, m, e, .0118 * k, .0108 * k, col, .004 * k).rc(b, e, t, .0108 * k, .0088 * k, col, .004 * k).rc(b, t, q(-.078, -.072 - .074 * ln, z * 1.16), .0078 * k, .0014, nail, .003)
    P.rc(b, q(-.002, -.018, -.040), q(-.008, -.052, -.070), .0160 * k, .0140 * k, col, .010 * k).rc(b, q(-.008, -.052, -.070), q(-.024, -.082, -.076), .0132 * k, .0100 * k, col, .005 * k)
    P.rc(b, q(-.024, -.082, -.076), q(-.044, -.098, -.076), .0088 * k, .0014, nail, .003)
    return P


def mirrored(P):
    """The same pose with left and right changed over."""
    flip = {'r': 'l', 'l': 'r'}
    out = {}
    for k, v in P.items():
        n = k[:-1] + {'R': 'L', 'L': 'R'}[k[-1]] if k[-2:] in ('.R', '.L') else flip[k[0]] + k[1:] if k[:2] in ('rh', 'lh', 'rf', 'lf', 'rg', 'lg') else k
        out[n] = tuple(-x if i % 3 == 0 else x for i, x in enumerate(v)) if k in POINTS else (-v[0], v[1], -v[2])
    return out


def lord():
    r, par = joints(hip=.80, hw=.115, torso=.50, sh=.255, up=.285, fore=.270, knee=.44, kw=.130, ankle=.085, aw=.135, neck=.010, nz=-.055, spread=.40)
    F = Fig('stone_lord', r, par, tris=9000, h=.0115)
    C, L, D = (.40, .40, .40), (.50, .50, .50), (.10, .10, .10)
    B = Part('body', 'skin', .5)
    kit.trunk(B, r, w=.150, d=.125, chest=.215, cd=.155, col=C, lit=L, muscle=1.0, neck=.095, traps=1.35, belly=.015)
    ribs(B, r, .198, .150, L, n=4, rad=.011, k=.016)
    kit.limbs(B, r, arm=.082, fore=.066, thigh=.112, calf=.076, col=C, lit=L, muscle=1.0, wrist=.046, ankle=.050)
    for S, s in SIDES:
        on_the_arm(B, r, S, 1.42, C, L)
        kit.foot(B, r, S, .22, .062, C, 'claw', L)
        B.rc('shin.' + S, r['shin.' + S] + [0, .0, -.055], r['shin.' + S] + [0, .055, -.105], .030, .004, L, .012)      # a spur on each knee
    o = r['head'] + [0, .085, -.030]                       # a bull's broad muzzle, a lizard's brow
    B.el('head', o, (.098, .100, .115), C, .03).rc('head', o + [0, -.020, -.06], o + [0, -.055, -.185], .076, .056, C, .03)
    B.el('head', o + [0, -.030, -.215], (.062, .040, .034), L, .016).el('head', o + [0, .045, -.085], (.092, .022, .050), L, .016)
    B.rc('head', o + [0, -.095, -.03], o + [0, -.105, -.165], .058, .036, C, .018).el('head', o + [0, -.083, -.165], (.060, .008, .075), D, .004, op='-')
    B.rc('head', o + [0, -.130, -.15], o + [0, -.215, -.165], .024, .004, L, .014)                                            # its beard
    for s in (-1, 1):
        B.el('head', o + [s * .056, .012, -.110], (.024, .014, .024), D, .005, op='-').el('head', o + [s * .052, .012, -.102], (.016, .012, .012), L, .002)
        B.el('head', o + [s * .024, -.024, -.246], (.011, .010, .014), D, .003, op='-')
        B.chain('head', [[s * .070, o[1] + .062, o[2] + .010, .040], [s * .150, o[1] + .115, o[2] + .025, .036], [s * .215, o[1] + .170, o[2] - .010, .027], [s * .225, o[1] + .250, o[2] - .065, .016], [s * .200, o[1] + .305, o[2] - .100, .004]], L, .014)
        B.rc('head', o + [s * .095, .010, .015], o + [s * .175, -.020, .045], .026, .006, C, .012)                       # an ear
        for i in range(3):
            z = o[2] - .105 - .040 * i
            B.rc('head', (s * .046, o[1] - .068, z), (s * .046, o[1] - .100, z - .002), .0085, .002, L, .002)
    for i in range(6):                                         # a crest from the brow to the neck
        t = i / 5
        q = o + np.array([0, .098 - .030 * t * t, -.055 + .145 * t])
        B.rc('head', q, q + [0, .034, .024], .017, .003, L, .010)
    B.paint = weathered(23)
    F.bake(B, soft=.012)
    flat = (-1, 0, 0, 0, 0, 1)                              # the palm down, the fingers forward
    P = dict(at=(0, .665, .13), hips=(0, 9, 0), spine=(0, 2, 0), chest=(0, 0, 0), neck=(0, 6, 0), head=(0, -4, 0),
             rh=(.395, .808, -.292), rhp=(1, -.1, .5), rhd=flat, lh=(-.395, .808, -.292), lhp=(-1, -.1, .5), lhd=(1,) + flat[1:],
             rf=(.180, .280, -.420), rfp=(.25, .6, -1), rfr=(-9, 0, 0), lf=(-.180, .280, -.420), lfp=(-.25, .6, -1), lfr=(9, 0, 0))
    return F, P


@thing
def throne_demon():
    """A horned lord of stone on his throne, his hands flat on its arms, the fingers over their ends, his feet on its base."""
    T = Thing('throne_demon', 'left', .0135, 11000)
    T.size = .94
    S = Shape('throne', 'stone', ROUGH, METAL)
    S.bx((0, .070, -.08), (.520, .070, .640), VAULT, rnd=.014).bx((0, .165, -.08), (.480, .030, .605), VAULT, rnd=.012)
    S.bx((0, .37, .12), (.40, .20, .36), VAULT, rnd=.012)
    for s in (-1, 1):
        S.bx((s * .400, .455, .03), (.095, .270, .430), VAULT, rnd=.014).bx((s * .400, .735, .02), (.112, .032, .455), VAULT, rnd=.014)       # the arms: two solid cheeks
        S.bx((s * .400, .44, -.405), (.055, .190, .020), VAULT_DARK, rnd=.006, op='-').rc((s * .400, .30, -.395), (s * .400, .58, -.395), .022, .022, VAULT, .006)
        for i in range(4):
            S.bx((s * .505, .45, -.26 + i * .19), (.020, .185, .058), VAULT_DARK, rnd=.008, op='-')
            S.el((s * .492, .45, -.26 + i * .19), (.020, .120, .030), VAULT, .006)
    # its back: a fan of ribs in a round frame
    top = np.array([0, 1.24, .46])
    S.prism([(-.44, .20), (.44, .20)] + [(.47 * np.cos(t), 1.24 + .52 * np.sin(t)) for t in np.linspace(0, np.pi, 17)], (0, 0, .47), .075, VAULT, rnd=.014)
    S.prism([(-.35, .60), (.35, .60)] + [(.375 * np.cos(t), 1.24 + .425 * np.sin(t)) for t in np.linspace(0, np.pi, 17)], (0, 0, .385), .035, VAULT_DARK, rnd=.008, op='-')
    for i in range(9):
        t = np.pi * (i + .5) / 9
        S.rc(top + [.10 * np.cos(t), .06 * np.sin(t), -.050], top + [.340 * np.cos(t), .390 * np.sin(t), -.050], .018, .046, VAULT, .010)
    for i in range(5):
        S.rc((-.26 + i * .13, .62, .41), (-.26 + i * .13, 1.18, .41), .038, .038, VAULT, .010)
    S.cut = worn(.005, 12, 6)
    S.paint = weathered(17)
    T.bake(S)
    F, P = lord()
    petrify(T, F, P, (0, 0, 0), 1.0)
    # the cloth over his lap falls between his knees
    W = Shape('cloth', 'stone', ROUGH, METAL)
    W.bx((0, .690, -.13), (.085, .040, .190), VAULT, rnd=.030, k=.03).bx((0, .455, -.315), (.092, .250, .024), VAULT, rnd=.018, k=.05)
    W.cut = lambda p, d: d + .009 * np.sin(p[..., 0] * 88) + .05 * np.clip(.34 - p[..., 1] + .35 * np.abs(p[..., 0]), 0, 1)
    W.paint = weathered(9)
    T.bake(W)
    return T


def demoness():
    """A tall winged woman in a pleated tunic, horned, her hair in heavy curls."""
    r, par = joints(hip=.86, hw=.070, torso=.360, sh=.150, up=.215, fore=.205, knee=.475, kw=.082, ankle=.080, aw=.095, neck=.056, nz=-.005, spread=.36,
                    extra={'wing.L': ('chest', (-.055, 1.165, .075)), 'wing2.L': ('wing.L', (-.36, 1.55, .13))})
    F = Fig('stone_demoness', r, par, tris=9000, h=.0098)
    C, L, D, K = (.40, .40, .40), (.50, .50, .50), (.14, .14, .14), (.36, .36, .36)
    B = Part('skin', 'skin', .5)
    kit.trunk(B, r, w=.102, d=.080, chest=.120, cd=.088, col=C, muscle=0, neck=.038, traps=.2)
    kit.limbs(B, r, arm=.040, fore=.035, thigh=.078, calf=.052, col=C, lit=L, muscle=.55, ankle=.034, wrist=.026)
    kit.head(B, r, 1.02, C, eye=D, jaw=.85, nose=1.1, brow=1.2, lips=L, white=(.44, .44, .44))
    kit.hand(B, r, 'R', 1.12, C, 'fist')
    kit.hand(B, r, 'L', 1.12, C, 'open', claw=.6, claw_col=L)
    for S, _ in SIDES:
        kit.foot(B, r, S, .175, .038, C, 'toes')
    B.paint = weathered(31)
    F.bake(B, soft=.006)
    J = kit.over(B, 'tunic', 'cloth', L, .013, lambda p: np.maximum.reduce([.90 - p[..., 1], p[..., 1] - 1.185 - .12 * np.abs(p[..., 0]), np.abs(p[..., 0]) - .170]), ('hips', 'spine', 'chest'), folds=kit.folds(52, .0025, 8))
    for s in (-1, 1):
        J.el('chest', (s * .052, 1.108, -.082), (.050, .050, .046), L, .012)
        J.rc('chest', (s * .060, 1.150, -.075), (s * .105, 1.235, -.010), .016, .014, L, .012)          # the straps over her shoulders
    J.paint = weathered(12)
    F.bake(J)
    F.bake(kit.skirt(r, 'skirt', 'cloth', L, .955, .455, .112, .178, z1=.02, thick=.020, fold=kit.pleats(15, .008, .93, .50), paint=weathered(3)))
    F.bake(kit.belt(r, .950, .122, .100, K, .020, L))
    H = kit.hair(r, 1.02, K, 'long')
    old, face = H.cut, r['head'] + [0, .105, 0]
    # in curls, and combed back from her face
    H.cut = lambda p, d: np.maximum(old(p, d) + .005 * np.sin(p[..., 0] * 105) * np.sin(p[..., 1] * 95) * np.sin(p[..., 2] * 100 + 1), np.minimum(face[1] + .062 - p[..., 1], face[2] - .022 - p[..., 2]))
    F.bake(H)
    N = Part('horns', 'bone', .4, res=.75)
    o = r['head'] + [0, .105, 0]
    for s in (-1, 1):
        N.chain('head', [[s * .056, o[1] + .080, o[2] - .02, .022], [s * .095, o[1] + .125, o[2] + .005, .018], [s * .118, o[1] + .180, o[2] - .010, .011], [s * .108, o[1] + .235, o[2] - .040, .003]], L, .010)
    F.bake(N)
    for S, _ in SIDES:                                         # spread to both sides, flat before the wall
        kit.wing(F, S, ('wing.', 'wing2.'), {'root': (.055, 1.165, .075), 'elbow': (.19, 1.37, .11), 'wrist': (.36, 1.55, .13), 'tips': [(.80, 1.47, .15), (.76, 1.13, .17), (.58, .86, .17), (.36, .72, .15)], 'heel': (.07, .92, .10)},
                 C, thick=.009, arm_col=L, arm_r=.021, sag=.09, cols=7)
    P = dict(at=(0, .848, .01), hips=(4, 0, 2), spine=(0, 0, -1), chest=(-3, 2, -2), neck=(0, 0, 0), head=(6, 2, 2),
             rg=(.335, 1.560, -.075), rhp=(1, .2, .5), rhd=(.04, 1, -.06, -.25, 0, 1), lh=(-.485, 1.120, -.055), lhp=(-.2, -.6, 1), lhd=(0, 0, -1, 1, .16, 0),
             rf=(.085, .080, .030), rfr=(-14, 0, 0), rfp=(.15, 0, -1), lf=(-.095, .080, -.065), lfr=(14, 0, 0), lfp=(-.15, 0, -1))
    return F, P


def winged(name, left):
    T = Thing(name, 'left', .0130, 7600)
    S = Shape('block', 'stone', ROUGH, METAL)
    S.bx((0, .050, 0), (.330, .050, .310), VAULT, rnd=.012).bx((0, .180, 0), (.280, .110, .260), VAULT, rnd=.010).bx((0, .315, 0), (.315, .035, .295), VAULT, rnd=.014)
    for i in range(4):
        x = -.186 + i * .124
        for s in (-1, 1):
            S.bx((x, .180, s * .266), (.030, .068, .020), VAULT_DARK, rnd=.012, op='-').bx((s * .286, .180, x * .92), (.020, .068, .030), VAULT_DARK, rnd=.012, op='-')
    S.cut = worn(.005, 11, 4)
    S.paint = weathered(5)
    T.bake(S)
    F, P = demoness()
    petrify(T, F, mirrored(P) if left else P, (0, .345, .02), .90)
    x, y, z = T.joint['grip.L' if left else 'grip.R']                # a short sword, held up
    L = Shape('sword', 'metal', .34, .55)
    L.rc((x, y - .075, z), (x, y + .060, z), .013, .013, STONE, .004).el((x, y - .085, z), (.022, .020, .022), STONE, .006).bx((x, y + .066, z), (.066, .011, .016), STONE, rnd=.005)
    L.prism([(-.026, 0), (-.020, .33), (0, .42), (.020, .33), (.026, 0)], (x, y + .072, z), .009, STONE, rnd=.004)
    T.bake(L)
    return T


@thing
def winged_demon():
    """A winged demoness on a block, wings and arms spread to both sides, a short sword held up in her right hand."""
    return winged('winged_demon', False)


@thing
def winged_demon_left():
    """The same with the sword in her left hand: the original has both, always with the raised arm at the pier."""
    return winged('winged_demon_left', True)


@thing
def crypt_door_head():
    """What hangs on the Crypt's stone doors: a long-snouted demon's head with tall horns, a ring of glowing bronze in its jaws."""
    T = Thing('crypt_door_head', 'left', .0065, 1500)
    C, L, D = (.50, .49, .53), (.62, .61, .65), (.10, .095, .11)
    S = Shape('head', 'stone', ROUGH, METAL)
    S.el((0, .015, -.030), (.080, .078, .062), C, .02).rc((0, -.02, -.055), (0, -.215, -.085), .056, .034, C, .022).el((0, -.235, -.090), (.040, .026, .030), L, .012)
    S.rc((0, .05, -.060), (0, -.17, -.108), .016, .012, L, .014)                       # the ridge of its nose
    for s in (-1, 1):
        S.rc((s * .018, .030, -.082), (s * .078, .058, -.062), .017, .012, L, .010)       # brows
        S.el((s * .046, .014, -.082), (.021, .012, .018), D, .005, op='-').el((s * .020, -.225, -.116), (.008, .010, .012), D, .003, op='-')
        S.chain([[s * .040, .070, -.035, .026], [s * .072, .160, -.052, .022], [s * .080, .270, -.046, .016], [s * .060, .370, -.030, .010], [s * .036, .440, -.020, .003]], L, .012)
        S.chain([[s * .072, .030, -.028, .024], [s * .140, .062, -.034, .020], [s * .205, .040, -.024, .005]], C, .012)
        S.rc((s * .055, -.055, -.050), (s * .062, -.150, -.030), .022, .006, C, .014)       # cheeks
    S.cut = worn(.003, 26, 5)
    S.paint = weathered(41)
    T.bake(S)
    E = Shape('eyes', 'plain', .4, glow=1.0)
    for s in (-1, 1):
        E.el((s * .045, .013, -.074), (.013, .008, .010), (1.0, .34, .05), .002)
    T.bake(E)
    R = Shape('ring', 'metal', .34, .8, glow=.22)
    R.torus((0, -.315, -.092), .072, .0125, (.72, .27, .07), rot=(0, 90, 0))
    T.bake(R)
    return T


class Scaled:
    """Draws into a shape `k` times as large about the origin, and `up` higher."""

    def __init__(s, S, k, up=0.0):
        s.S, s.k, s.up = S, k, up

    def at(s, p):
        return [p[0] * s.k, p[1] * s.k + s.up, p[2] * s.k]

    def rc(s, a, b, ra, rb, col, k=.008, op='+'):
        s.S.rc(s.at(a), s.at(b), ra * s.k, rb * s.k, col, k, op)
        return s

    def el(s, c, r, col, k=.01, rot=None, op='+'):
        s.S.el(s.at(c), [v * s.k for v in r], col, k, rot, op)
        return s

    def chain(s, pts, col, k=.01):
        s.S.chain([s.at(p) + [p[3] * s.k] for p in pts], col, k)
        return s


@thing
def crypt_mask():
    """The demon's mask in the middle of the Crypt's bays, on a shield that begins under the cap and breaks the frieze's lower edge; y 0 is near its middle.
    Low only in its middle: a hero walks half a cell beside it."""
    T = Thing('crypt_mask', 'left', .0085, 2200)
    C, L, D = (.47, .455, .49), (.56, .545, .585), (.085, .08, .09)
    S = Shape('mask', 'stone', .78, 0)
    S.prism([(-.66, .15), (.66, .15), (.66, -.05), (.36, -.05), (.15, -.31), (-.15, -.31), (-.36, -.05), (-.66, -.05)], (0, 0, .045), .075, (.40, .39, .42))
    S.chain([[-.66, -.050, -.035, .026], [-.37, -.050, -.040, .028], [-.15, -.315, -.045, .032], [.15, -.315, -.045, .032], [.37, -.050, -.040, .028], [.66, -.050, -.035, .026]], L, .004)
    S.rc((-.66, .150, -.035), (.66, .150, -.035), .024, .024, L, .004)
    for s in (-1, 1):       # leaves to its sides, as in the frieze
        S.chain([[s * .26, -.13, -.040, .022], [s * .34, -.02, -.055, .022], [s * .47, .02, -.050, .018], [s * .55, .08, -.040, .008]], L, .006)
        S.torus((s * .45, .075, -.045), .042, .015, L, rot=(90, 0, 0))
    H = Scaled(S, 1.35, -.065)     # the head, large enough to be read from the game's height
    H.el((0, .015, -.060), (.115, .120, .085), C, .02).el((0, -.120, -.075), (.075, .060, .062), C, .03)      # skull and jaw
    H.rc((0, .055, -.140), (0, -.045, -.165), .017, .026, L, .014)                                            # nose
    for s in (-1, 1):
        H.rc((s * .014, .040, -.150), (s * .105, .088, -.105), .020, .014, L, .010)                            # angry brows
        H.el((s * .052, .016, -.138), (.028, .017, .024), D, .004, op='-')
        H.el((s * .080, -.045, -.110), (.034, .030, .030), L, .018)                                          # cheeks
        H.chain([[s * .070, .095, -.060, .030], [s * .150, .155, -.070, .025], [s * .225, .135, -.080, .017], [s * .255, .070, -.085, .005]], L, .010)   # horns
        H.chain([[s * .105, .000, -.050, .026], [s * .185, .030, -.050, .016], [s * .230, .000, -.050, .004]], C, .010)    # ears
    H.el((0, -.098, -.140), (.062, .026, .040), D, .006, op='-')                                             # the open mouth
    for s in (-1, 1):
        H.rc((s * .036, -.078, -.132), (s * .034, -.118, -.138), .010, .003, L, .002).rc((s * .018, -.125, -.130), (s * .018, -.098, -.134), .007, .003, L, .002)
    H.rc((0, -.165, -.115), (0, -.215, -.085), .026, .008, L, .012)                                           # a beard's tip
    S.cut = worn(.003, 24, 9)
    S.paint = weathered(47)
    T.bake(S)
    return T
