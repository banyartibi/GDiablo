"""The Caves' monsters and the knights and winged demons below them (levels 9-16), after the original's sprites."""
import numpy as np

import kit
from heroes import Hero, along, band, be, both, ab, LEG, TRUNK
from kit import SIDES, joints, lerp
from mob import disc, flap, lizard_head, ribs, spikes, standard
from pose import breathe, fall, hit, put, table, walk
from sculpt import Fig, Part, fbm, stain, step

FIGURES = {}


def figure(fn):
    FIGURES[fn.__name__] = fn
    return fn


def cracks(v, c, f=13, amount=.30, w=.035):
    return c * (1 - amount * step(w, 0, np.abs(fbm(v * f + 50) - .5))[:, None])


@figure
def storm():
    r, par = joints(hip=.88, hw=.105, torso=.50, sh=.270, up=.34, fore=.33, knee=.47, kw=.175, ankle=.095, aw=.200, neck=.010, nz=-.135, spread=.42,
                    extra={'tail1': ('hips', (0, .90, .12)), 'tail2': ('tail1', (0, .92, .42)), 'tail3': ('tail2', (0, .96, .74))})
    F = Fig('storm', r, par, tris=9000, h=.0135)
    RD, LT, DK, HN = (.50, .115, .110), (.60, .185, .170), (.16, .04, .04), (.66, .62, .48)
    B = Part('body', 'skin', .34, tint=0)
    kit.trunk(B, r, w=.130, d=.100, chest=.205, cd=.150, col=RD, lit=LT, muscle=1.0, neck=.085, traps=1.4)
    B.rc('neck', (0, 1.36, .02), r['head'] + [0, .05, .03], .115, .082, RD, .05)
    ribs(B, r, .188, .142, LT, n=4, rad=.013, k=.018, y0=1.27, y1=1.07)
    kit.limbs(B, r, arm=.072, fore=.064, thigh=.105, calf=.072, col=RD, lit=LT, muscle=1.0, ankle=.044, wrist=.040)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.45, RD, 'claw', claw=1.25, claw_col=(.62, .58, .46))
        kit.foot(B, r, S, .23, .058, RD, 'claw', claw_col=(.62, .58, .46))
    o = r['head'] + [0, .055, -.02]
    lizard_head(B, o, 1.12, RD, LT, ln=.95, open_=.6)
    tail = [[0, .92, .06, .098], [0, .90, .12, .092], [0, .92, .42, .072], [0, .96, .74, .048], [0, 1.01, 1.14, .010]]
    B.chain(['hips', 'tail1', 'tail2', 'tail3'], tail, RD, .02)

    def rings(p, d):
        return d + .007 * np.abs(np.sin(p[..., 2] * 34)) * step(.14, .20, p[..., 2]) * (np.abs(p[..., 0]) < .12) * (p[..., 1] < 1.06)
    B.cut = rings
    B.paint = lambda v, n, c, a: stain(v, cracks(v, c, 13, .22), DK, .60, .74, 9, amount=.45)
    F.bake(B)
    H = Part('horns', 'bone', .35, res=.8)
    kit.horns(H, 'head', (.045, o[1] + .080, o[2] + .02), [(0, 0, 0), (.012, .085, .070), (.022, .165, .150), (.030, .235, .235)], HN, .026)
    for S, s in SIDES:
        a, b = r['upper_arm.' + S], r['forearm.' + S]
        H.chain('upper_arm.' + S, [[*(a + [s * .050, .055, .02]), .032], [*(a + [s * .100, .125, .055]), .018], [*(a + [s * .125, .200, .080]), .002]], HN, .012)
        H.chain('forearm.' + S, [[*(b + [s * .02, .0, .045]), .024], [*(b + [s * .055, .050, .115]), .002]], HN, .010)
        H.chain('chest', [[s * .07, 1.37, .13, .024], [s * .085, 1.44, .21, .014], [s * .090, 1.52, .27, .002]], HN, .010)
    F.bake(H)
    F.grade = (1.0, .96)
    F.scale(1.12, poses=True)
    S = dict(at=(0, .80, .06), hips=(0, -16, 0), spine=(0, -8, 0), chest=(0, -14, 0), neck=(0, 0, 0), head=(0, 26, 0), rh=(.62, .70, -.20), rhp=(1, .3, .6), lh=(-.70, .58, -.10), lhp=(-1, .3, .6),
             rf=(.27, .095, .14), rfr=(-24, 0, 0), rfp=(.6, 0, -1), lf=(-.27, .095, -.10), lfr=(24, 0, 0), lfp=(-.6, 0, -1), tail1=(0, 14, 0), tail2=(0, -2, 0), tail3=(0, -6, 0))
    stand = [(i / 4, put(S, at_=(0, -.010 * (i % 2), 0), tail1=(5 * np.sin(i * np.pi / 2), 14, 0), tail2=(9 * np.sin(i * np.pi / 2 - .8), -2, 0), tail3=(12 * np.sin(i * np.pi / 2 - 1.6), -6, 0))) for i in range(4)]
    wind = put(S, at=(0, .78, .09), hips=(-12, -14, 0), chest=(-26, -8, 0), head=(26, 18, 0), rh=(.62, 1.06, .22), rhp=(.8, -.2, 1), lh=(-.40, .82, -.48), tail1=(14, 14, 0), tail2=(16, 0, 0))
    strike = put(S, at=(0, .75, -.04), hips=(14, -22, 0), chest=(30, -20, 0), head=(-34, 36, 0), rh=(-.10, .56, -.72), rhp=(1, .3, .4), lh=(-.60, 1.00, .26), lhp=(-.5, -.2, 1), tail1=(-18, 16, 0), tail2=(-18, 0, 0), tail3=(-14, 0, 0))
    hurt = put(S, at=(0, .84, .12), hips=(0, 0, 0), spine=(0, 4, 0), chest=(6, 10, 0), head=(0, 14, 0), rh=(.66, .78, -.10), lh=(-.62, .80, -.16), tail1=(0, -8, 0), tail2=(0, -18, 0), tail3=(0, -22, 0))
    dead = [(0, hurt), (.25, put(S, at=(0, .62, .10), chest=(0, 10, 6), head=(0, 30, 10), rh=(.52, .84, .0), lh=(-.52, .80, .0))), (.52, put(S, at=(0, .34, .08), hips=(0, -30, 6), chest=(0, -34, 8), head=(14, 0, 14), rh=(.60, .16, -.40), lh=(-.60, .14, -.30), rf=(.32, .095, .10), lf=(-.32, .095, .16), tail1=(10, 10, 0)))]
    lie = put(S, at=(0, .15, .06), hips=(0, -62, 6), spine=(0, -16, 0), chest=(0, -8, 8), head=(30, 34, 14), rh=(.62, .06, -.52), lh=(-.56, .06, -.66), rf=(.34, .095, .44), lf=(-.34, .095, .50), rfr=(-40, -30, 0), lfr=(40, -30, 0), tail1=(14, 46, 0), tail2=(18, 8, 0), tail3=(20, 4, 0))
    standard(F, S, wind, strike, key=7.5 / 18, stand=stand, after=put(strike, rh=(-.34, .46, -.50), chest=(40, -22, 0)), wk=dict(stride=.56, lift=.10, bob=.03, twist=9, swing=.12, foot=1.3, wide=.22), hurt=[(0, S), (.4, hurt), (1, S)], dead=dead + [(.75, lie), (1, lie)])
    cast = put(S, at=(0, .82, .02), hips=(0, -8, 0), chest=(0, 2, 0), head=(0, 12, 0), rh=(.24, 1.10, -.62), lh=(-.24, 1.10, -.62), rhp=(1, -.2, .5), lhp=(-1, -.2, .5))
    table(F, 'SPECIAL', [(0, S), (.35, put(S, at=(0, .80, .10), chest=(0, 10, 0), rh=(.52, 1.10, .10), lh=(-.52, 1.10, .10))), (.60, cast), (.78, cast), (1, S)], sub=2, action=.60)
    F.meta = {'raw': 'thin_thin', 'frames': [8, 8, 18, 4, 17, 14], 'strike': 8, 'limit': 9500, 'ramps': [['blue']]}
    return F


@figure
def slayer():
    r, par = joints(hip=.98, hw=.120, torso=.56, sh=.285, up=.37, fore=.35, knee=.54, kw=.165, ankle=.105, aw=.185, neck=.035, nz=-.060, spread=.36,
                    extra={'wing.L': ('chest', (-.10, 1.50, .16)), 'wing2.L': ('wing.L', (-.66, 1.86, .24))})
    F = Fig('slayer', r, par, tris=9500, h=.0148)
    RD, LT, WG, DK, HN = (.54, .160, .165), (.66, .245, .245), (.36, .075, .080), (.17, .05, .05), (.74, .70, .56)
    B = Part('body', 'skin', .42, tint=0)
    kit.trunk(B, r, w=.160, d=.122, chest=.235, cd=.165, col=RD, lit=LT, muscle=1.0, neck=.100, traps=1.1)
    kit.limbs(B, r, arm=.092, fore=.078, thigh=.128, calf=.088, col=RD, lit=LT, muscle=1.0, ankle=.062, wrist=.052)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.55, RD, 'fist')
        kit.foot(B, r, S, .24, .074, (.40, .13, .11), 'claw', claw_col=(.14, .10, .08))
    k = 1.22
    o = r['head'] + [0, .105 * k, 0]
    kit.head(B, r, k, RD, eye=(1.0, .75, .2), jaw=1.25, nose=1.1, brow=1.7, age=1.0, lips=(.30, .06, .06), white=(.95, .60, .12))
    B.rc('head', o + [0, -.10, -.075], o + [0, -.165, -.095], .030, .008, (.20, .05, .05), .02)
    from mob import mouth
    mouth(B, r, k, w=.044, at=(0, -.066, -.088), open_=.015, fang=1.3)
    B.paint = lambda v, n, c, a: cracks(v, c, 12, .24)
    F.bake(B, soft=.012)
    H = Part('horns', 'bone', .32, res=.8)
    kit.horns(H, 'head', (.082, o[1] + .050, o[2] + .005), [(0, 0, 0), (.105, .020, .0), (.205, .070, -.015), (.265, .165, -.035)], HN, .036)
    H.paint = lambda v, n, c, a: c * (.45 + .6 * step(.10, .26, np.abs(v[:, 0:1])))
    F.bake(H)
    for S, s in SIDES:
        kit.wing(F, S, ('wing.', 'wing2.'), {'root': (.10, 1.50, .16), 'elbow': (.36, 1.66, .23), 'wrist': (.66, 1.86, .24), 'tips': [(1.72, 1.78, .34), (1.50, 1.26, .38), (1.10, 1.02, .36)], 'heel': (.12, 1.06, .20)},
                 WG, thick=.008, tint=0, arm_col=RD, arm_r=.030, sag=.05, cols=7)
    g = r['grip.R']
    F.bake(Part('hilt', 'leather', .5, res=.7).rc('hand.R', g + [0, 0, .11], g + [0, 0, -.075], .018, .018, (.26, .18, .11), .004).el('hand.R', g + [0, 0, .125], (.028, .028, .022), (.58, .48, .28), .004).rc('hand.R', g + [0, .10, -.085], g + [0, -.10, -.085], .018, .014, (.58, .48, .28), .004))
    F.blade('hand.R', [(0, .030, 1), (.16, .042, 1), (.30, .078, 1), (.44, .150, .8), (.50, .215, 0), (.545, .120, 0), (.52, .010, 0), (.42, -.070, 0), (.36, -.052, 0), (.26, -.090, 0), (.20, -.060, 0), (.10, -.066, 0), (0, -.030, 1)], g + [0, 0, -.09], (90, 0, 0), .010, (.27, .28, .31))
    F.scale(1.04, poses=True)
    S = dict(at=(0, .93, .02), hips=(0, -2, 0), chest=(0, -4, 0), head=(0, 4, 0), rg=(.52, .86, -.18), rhp=(1, .1, .7), rhd=(.35, .20, -1), lh=(-.52, .76, -.10), lhp=(-1, .1, .7),
             rf=(.24, .105, .10), rfr=(-20, 0, 0), rfp=(.4, 0, -1), lf=(-.24, .105, -.06), lfr=(20, 0, 0), lfp=(-.4, 0, -1))
    W0 = dict(back=16)
    stand = [(0, flap(S, 4, 6, **W0)), (.5, flap(put(S, at_=(0, -.012, 0), chest_=(0, 2, 0)), 14, 12, **W0))]
    walkk = [(t, flap(p, 8 + 14 * np.sin(2 * np.pi * t), 6 + 8 * np.sin(2 * np.pi * t - .8), **W0)) for t, p in walk(S, stride=.66, lift=.12, bob=.03, twist=9, swing=.12, foot=1.4, wide=.19)]
    wind = put(S, at=(0, .94, .06), hips=(-6, 0, 0), chest=(-20, 8, 0), head=(20, 0, 0), rg=(.44, 1.72, .06), rhp=(1, .1, -.1), rhd=(.05, 1, .20), lh=(-.62, 1.10, -.36))
    strike = put(S, at=(0, .88, -.06), hips=(8, -10, 0), chest=(24, -14, 0), head=(-26, 16, 0), rg=(.02, .92, -.74), rhp=(1, .1, .3), rhd=(-.45, -.35, -1), lh=(-.66, 1.10, .16), lhp=(-.6, -.2, 1))
    hurt = put(S, at=(0, .92, .12), chest=(4, 16, 0), head=(0, 18, 0), rg=(.66, 1.02, -.06), rhd=(.6, .5, -.6), lh=(-.70, 1.16, -.10), lhp=(-.6, -.6, .8))
    table(F, 'STAND', stand, sub=4, loop=True, length=2.6)
    table(F, 'WALK', walkk, sub=1, loop=True)
    kk = 8.5 / 14
    table(F, 'ATTACK', [(0, flap(S, 4, 6, **W0)), (kk * .55, flap(wind, 40, 20, back=10)), (kk * .75, flap(wind, 44, 22, back=10)), (kk, flap(strike, 6, 10, back=26)), (.78, flap(put(strike, rg=(-.24, .70, -.56)), 0, 6, back=26)), (1, flap(S, 4, 6, **W0))], sub=2, action=kk)
    table(F, 'GOTHIT', [(0, flap(S, 4, 6, **W0)), (.4, flap(hurt, 26, 18, back=6)), (1, flap(S, 4, 6, **W0))], sub=2)
    dead = fall(S, 'back', flat=.20, spread=.62, legs=.38)
    ws = [(26, 18, 6), (12, 4, 20), (6, 0, 6), (-22, -8, 0), (-22, -8, 0)]
    table(F, 'DEATH', [(t, flap(p, a, b, back=c)) for (t, p), (a, b, c) in zip(dead, ws)], sub=2)
    breath = put(S, at=(0, .92, -.02), chest=(0, -12, 0), head=(0, 6, 0), rg=(.62, .96, .10), lh=(-.64, .92, .10))
    table(F, 'SPECIAL', [(0, flap(S, 4, 6, **W0)), (.35, flap(put(S, at=(0, .94, .08), chest=(0, 12, 0), head=(0, 20, 0)), 26, 16, back=6)), (.60, flap(breath, 4, 4, **W0)), (.80, flap(breath, 4, 4, **W0)), (1, flap(S, 4, 6, **W0))], sub=2, action=.60)
    F.meta = {'raw': 'mega_mega', 'frames': [6, 7, 14, 1, 24, 5], 'strike': 9, 'limit': 11500, 'ramps': [['red', 'beige']]}
    return F


@figure
def snake():
    """An upright serpent in rings, with four arms and two curved blades."""
    r = {'root': (0, 0, 0), 'hips': (0, .19, .06), 'spine': (0, .42, -.07), 'chest': (0, .74, -.12), 'neck': (0, .98, -.18), 'head': (0, 1.06, -.26),
         'tail1': (0, .16, .30), 'tail2': (0, .13, .56), 'tail3': (0, .10, .80)}
    par = {'root': None, 'hips': 'root', 'spine': 'hips', 'chest': 'spine', 'neck': 'chest', 'head': 'neck', 'tail1': 'hips', 'tail2': 'tail1', 'tail3': 'tail2'}
    for S, s in SIDES:
        for b, p, q in (('upper_arm.', (.125, .92, -.15), 'chest'), ('forearm.', (.330, .80, -.13), 'upper_arm.' + S), ('hand.', (.480, .62, -.17), 'forearm.' + S), ('grip.', (.500, .55, -.185), 'hand.' + S),
                        ('low_arm.', (.120, .74, -.14), 'chest'), ('low_fore.', (.270, .56, -.13), 'low_arm.' + S)):
            r[b + S], par[b + S] = (s * p[0], p[1], p[2]), q
    r = {b: np.array(p, float) for b, p in r.items()}
    F = Fig('snake', r, par, tris=9000, h=.0118)
    BR, LT, DK, HN, MW = (.36, .125, .055), (.47, .19, .095), (.11, .045, .03), (.68, .62, .42), (.62, .40, .34)
    B = Part('body', 'scales', .36, tint=0)
    line = [[0, .98, -.18, .088], [0, .86, -.145, .122], [0, .74, -.12, .128], [0, .58, -.085, .124], [0, .42, -.055, .128], [0, .28, -.01, .132], [0, .175, .08, .132], [0, .128, .20, .122], [0, .112, .32, .108],
            [0, .092, .45, .090], [0, .076, .58, .074], [0, .062, .70, .060], [0, .050, .82, .048], [0, .040, .93, .034]]
    B.chain(['neck', 'chest', 'chest', 'spine', 'spine', 'hips', 'hips', 'hips', 'tail1', 'tail1', 'tail2', 'tail2', 'tail3'], line, BR, .02)
    L = np.array(line)
    seg = np.r_[0, np.cumsum(np.linalg.norm(np.diff(L[:, :3], axis=0), axis=1))]

    def along_line(p):
        """How far along the body's middle line the nearest point lies."""
        q = p.reshape(-1, 3)
        best, at = np.full(len(q), 1e9), np.zeros(len(q))
        for i in range(len(L) - 1):
            a, d = L[i, :3], L[i + 1, :3] - L[i, :3]
            t = np.clip(((q - a) @ d) / (d @ d), 0, 1)
            e = np.linalg.norm(q - a - t[:, None] * d, axis=1)
            m = e < best
            best[m], at[m] = e[m], (seg[i] + t * (seg[i + 1] - seg[i]))[m]
        return at.reshape(p.shape[:-1])
    ring = .094

    def rings(p, d):
        u = (along_line(p) / ring) % 1.0
        return np.maximum(d - .030 * u ** .8 + .012, .004 - p[..., 1])
    B.cut = rings

    def plates(v, n, c, a):
        u = (along_line(v) / ring) % 1.0
        c = c * (.55 + .75 * step(.05, .80, u))[:, None]
        belly = step(.35, .75, -(n[:, 2] * .9 - n[:, 1] * .25)) * (v[:, 2] < .05) * (v[:, 1] > .10)
        return c + (np.array(LT) * 1.1 - c) * .55 * belly[:, None]
    B.paint = plates
    F.bake(B)
    A = Part('arms', 'skin', .45, tint=0)
    for S, s in SIDES:
        a, b, c = r['upper_arm.' + S], r['forearm.' + S], r['hand.' + S]
        A.el('upper_arm.' + S, lerp(a, b, .10), (.062, .060, .062), BR, .03).rc('upper_arm.' + S, a, b, .046, .030, BR, .02).el('upper_arm.' + S, lerp(a, b, .5) + [0, .008, -.01], (.075, .042, .042), LT, .02, (0, 0, s * -30))
        A.rc('forearm.' + S, b, c, .036, .022, BR, .02).el('forearm.' + S, lerp(b, c, .3), (.044, .062, .040), LT, .02, (0, 0, s * 40))
        kit.hand(A, r, S, 1.0, BR, 'fist')
        a, b = r['low_arm.' + S], r['low_fore.' + S]
        e = np.array([s * .330, .36, -.24])
        A.rc('low_arm.' + S, a, b, .038, .024, BR, .02).rc('low_fore.' + S, b, e, .027, .018, BR, .015).el('low_fore.' + S, lerp(b, e, .3), (.030, .055, .032), LT, .015, (0, 0, s * 20))
        for i in (-1, 0, 1):
            m = e + [i * .020 + s * .008, -.045, -.030]
            A.rc('low_fore.' + S, e, m, .012, .009, BR, .006).rc('low_fore.' + S, m, m + [i * .008 - s * .012, -.050, -.012], .008, .001, HN, .002, tint=-1)
    A.paint = lambda v, n, c, a: cracks(v, c, 17, .3)
    F.bake(A)
    H = Part('head', 'skin', .42, tint=0, res=.8)
    o = r['head'] + [0, .055, -.045]
    lizard_head(H, o, 1.42, BR, LT, eye=(1.0, .55, .12), ln=1.0, open_=1.25, teeth=(.88, .84, .72), dark=(.30, .06, .05))
    H.rc('neck', r['neck'] + [0, -.02, 0], o + [0, -.01, .03], .088, .074, BR, .03)
    H.el('head', o + [0, -.028, -.105], (.034, .010, .060), MW, .006, tint=-1)
    for s in (-1, 1):
        H.chain('head', [[s * .070, o[1] + .01, o[2] + .04, .026], [s * .120, o[1] + .035, o[2] + .10, .015], [s * .150, o[1] + .075, o[2] + .15, .002]], LT, .012)
    H.paint = lambda v, n, c, a: cracks(v, c, 21, .3)
    F.bake(H)
    K = Part('horns', 'bone', .35, res=.8)
    kit.horns(K, 'head', (.060, o[1] + .090, o[2] + .02), [(0, 0, 0), (.020, .090, .055), (.020, .180, .130), (.055, .270, .195)], HN, .030)
    K.chain('tail3', [[0, .040, .92, .030], [0, .046, .99, .016], [0, .060, 1.06, .002]], (.72, .62, .50), .008)
    K.paint = lambda v, n, c, a: c * (.8 + .25 * np.sin(v[:, 1:2] * 190 + v[:, 2:3] * 150))
    F.bake(K)
    for S, s in SIDES:
        g = r['grip.' + S]
        F.bake(Part('hilt', 'leather', .5, res=.7).rc('hand.' + S, g + [0, 0, .07], g + [0, 0, -.055], .013, .013, (.22, .13, .08), .004).rc('hand.' + S, g + [0, .05, -.06], g + [0, -.05, -.06], .012, .010, (.62, .50, .28), .004))
        F.blade('hand.' + S, [(0, .018, 1), (.14, .012, 1), (.28, .026, .9), (.42, .070, .7), (.56, .150, 0), (.44, .030, 0), (.30, -.022, 0), (.14, -.032, 0), (0, -.020, 1)], g + [0, 0, -.065], (90, 0, 0), .006, (.60, .63, .70))
    F.scale(1.14, poses=True)
    S = dict(at=(0, .19, .08), hips=(0, 0, 0), spine=(0, 0, 0), chest=(0, 0, 0), neck=(0, 0, 0), head=(0, 0, 0), rg=(.46, .62, -.24), rhp=(.6, 1, .3), rhd=(-.20, -.45, -1), lg=(-.46, .62, -.24), lhp=(-.6, 1, .3), lhd=(.20, -.45, -1))

    def sway(p, ph, a=9, h=0.0):
        s1, s2 = np.sin(ph), np.sin(ph - 1.2)
        return put(p, at_=(-.030 * s1, 0, 0), spine_=(0, -h, a * .55 * s1), chest_=(0, h * .6, -a * .8 * s1), head_=(0, h * .4, a * .4 * s1), tail1_=(a * 1.5 * s1, 0, 0), tail2_=(a * 2.0 * s2, 0, 0), tail3_=(a * 2.2 * np.sin(ph - 2.2), 0, 0))
    cyc = [i / 8 for i in range(8)]
    table(F, 'STAND', [(t, sway(S, 2 * np.pi * t, 5, 1.5 * np.sin(4 * np.pi * t))) for t in cyc], sub=1, loop=True, length=3.0)
    crawl = put(S, spine=(0, -10, 0), chest=(0, 2, 0), head=(0, 6, 0), rg=(.42, .46, -.34), lg=(-.42, .46, -.34))
    table(F, 'WALK', [(t, sway(crawl, 2 * np.pi * t, 15, 5 * np.cos(4 * np.pi * t))) for t in cyc], sub=1, loop=True)
    wind = put(S, spine=(0, 20, 0), chest=(-10, 14, 0), head=(8, -22, 0), rg=(.44, 1.26, .02), rhp=(1, .2, .4), rhd=(.1, .9, .3), lg=(-.50, .92, -.18), lhd=(.1, .3, -1), tail1=(16, 0, 0), tail2=(24, 0, 0), tail3=(24, 14, 0))
    strike = put(S, spine=(0, -12, 0), chest=(16, -14, 0), head=(-10, 18, 0), rg=(.04, .72, -.74), rhp=(1, .4, .2), rhd=(-.5, -.35, -1), lg=(-.52, .96, .02), lhp=(-.4, 1, .6), lhd=(-.3, .4, -.6), tail1=(-14, 0, 0), tail2=(-20, 0, 0))
    hurt = put(S, spine=(0, 26, 0), chest=(8, 18, 0), neck=(0, 10, 0), head=(0, -8, 10), rg=(.52, 1.16, -.02), rhp=(.4, -.4, 1), rhd=(.4, .8, -.2), lg=(-.56, .90, -.10), tail1=(12, 0, 0), tail2=(26, 0, 0))
    k = 7.5 / 13
    table(F, 'ATTACK', [(0, S), (k * .55, wind), (k * .74, wind), (k, strike), (k + .15, put(strike, rg=(-.18, .50, -.56))), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    d1 = put(hurt, spine=(0, 14, 16), chest=(0, 16, 14))
    d2 = put(S, spine=(0, -24, 34), chest=(0, -20, 24), head=(10, -10, 14), rg=(.62, .24, -.30), lg=(-.10, .50, -.42), rhp=(.4, 1, 0), tail1=(34, 0, 0), tail2=(40, 0, 0), tail3=(40, 0, 0))
    d3 = put(S, spine=(0, -46, 44), chest=(10, -18, 14), neck=(0, 10, 0), head=(26, 20, 16), rg=(.72, .05, -.42), rhd=(.6, 0, -1), lg=(.02, .05, -.72), lhd=(.8, 0, -1), rhp=(.4, 1, 0), lhp=(-.4, 1, 0), tail1=(44, 0, 0), tail2=(56, 0, 0), tail3=(56, 0, 0))
    table(F, 'DEATH', [(0, hurt), (.25, d1), (.50, d2), (.75, d3), (1, d3)], sub=2)
    dash = put(S, spine=(0, -44, 0), chest=(0, 4, 0), neck=(0, 14, 0), head=(0, 26, 0), rg=(.44, .30, -.20), lg=(-.44, .30, -.20), rhp=(1, .6, .6), lhp=(-1, .6, .6))
    table(F, 'CHARGE', [(t, sway(dash, 2 * np.pi * t, 17)) for t in cyc], sub=1, loop=True)
    F.meta = {'raw': 'snake_snake', 'frames': [12, 11, 13, 5, 18, 13], 'strike': 8, 'limit': 9500, 'ramps': [['orange', 'beige']]}
    return F


@figure
def black_knight():
    h = Hero('black', 'l', tris=10500, h=.0128, hip=.92, hw=.095, torso=.47, sh=.215, up=.265, fore=.255, knee=.51, kw=.125, ankle=.085, aw=.135, neck=.060, nz=-.02, spread=.40)
    r, F = h.r, h.F
    F.name = 'black_knight'
    IR, IL, GD, RD = (.135, .135, .145), (.30, .30, .33), (.56, .49, .26), (.52, .10, .08)
    h.neck = .055
    kit.trunk(h.flesh, r, .142, .108, .180, .126, col=IR, muscle=.5, neck=.055, traps=.7)
    kit.limbs(h.flesh, r, .062, .052, .092, .064, col=IR, muscle=.5)
    h.flesh.kind, h.flesh.metal, h.flesh.rough, h.flesh.tint = 'mail', .4, .45, 0
    F.bake(h.flesh)
    m = dict(rough=.26, metal=.5)
    for S, s in SIDES:
        t = both(along(r, 'thigh.' + S, 'shin.' + S, .06, .84), lambda p: p[..., 2] - .035)
        h.layer('cuisse', 'metal', IR, .026, t, ('thigh.' + S,), edge=GD, **m)
        K = Part('knee', 'metal', .3, .5, res=.8).el('shin.' + S, r['shin.' + S] + [0, .005, -.050], (.060, .066, .050), IL, .01)
        K.rc('shin.' + S, r['shin.' + S] + [0, .01, -.08], r['shin.' + S] + [s * .02, .055, -.145], .022, .003, GD, .008)
        F.bake(K, ao=False)
        h.layer('greave', 'metal', IR, .024, both(along(r, 'shin.' + S, 'foot.' + S, .10, .95)), ('shin.' + S,), edge=GD, **m)
        Q = Part('shoe', 'metal', .3, .5, res=.8)
        kit.foot(Q, r, S, .21, .054, IL)
        Q.rc('foot.' + S, r['foot.' + S] + [0, -.045, -.17], r['foot.' + S] + [0, -.050, -.255], .030, .004, IL, .01)
        F.bake(Q)
        h.layer('armplate', 'metal', IR, .018, along(r, 'upper_arm.' + S, 'forearm.' + S, .25, .84), ('upper_arm.' + S,), edge=GD, **m)
        h.layer('bracer', 'metal', IR, .022, along(r, 'forearm.' + S, 'hand.' + S, .08, 1.0), ('forearm.' + S,), edge=GD, **m)
        E = Part('elbow', 'metal', .3, .5, res=.8).el('forearm.' + S, r['forearm.' + S] + [s * .01, 0, .025], (.056, .056, .056), IL, .01).rc('forearm.' + S, r['forearm.' + S] + [s * .03, .01, .05], r['forearm.' + S] + [s * .085, .045, .115], .022, .002, GD, .008)
        F.bake(E, ao=False)
        h.pauldron(S, IR, .135, 3, lift=.010, edge=GD, **m)
        a = r['upper_arm.' + S]
        P = Part('fins', 'metal', .3, .5, res=.8)
        for z, ln, up in ((-.06, .15, .075), (.02, .19, .120), (.09, .15, .085)):
            P.rc('upper_arm.' + S, a + [s * .07, .075, z], a + [s * (.07 + ln), .075 + up, z * 1.3], .034, .003, IR, .010).rc('upper_arm.' + S, a + [s * (.07 + ln * .55), .075 + up * .62, z * 1.2], a + [s * (.07 + ln * 1.04), .075 + up * 1.05, z * 1.32], .017, .002, GD, .004)
        F.bake(P, ao=False)
    h.hands(IL, 'metal', 1.30, rough=.3)
    t = both(ab(1.02), lambda p: p[..., 1] - 1.425 - .25 * np.abs(p[..., 0]), lambda p: np.abs(p[..., 0]) - .23)
    h.layer('breastplate', 'metal', IR, .032, t, TRUNK, edge=GD, lines=(1.09, 1.155), **m)
    X = Part('sun', 'metal', .3, .5, res=.8).el('chest', (0, 1.30, -.165), (.050, .060, .018), GD, .008)
    for i in range(5):
        th = np.pi * (i - 2) / 5
        X.rc('chest', (0, 1.30, -.165), (.125 * np.sin(th), 1.30 + .120 * np.cos(th), -.150 + .02 * abs(i - 2)), .012, .003, GD, .004)
    F.bake(X, ao=False)
    T = kit.skirt(r, 'tassets', 'metal', IR, 1.04, .70, .170, .225, .140, .180, rough=.3, fold=lambda p: .010 * np.abs(np.sin(np.arctan2(p[..., 0], -p[..., 2]) * 7)) - .004 * np.sin(p[..., 1] * 74), metal=.5, tint=0)
    T.paint = lambda v, n, c, a: np.where(np.sin(v[:, 1:2] * 74) > .72, np.array(GD) * (.6 + .5 * fbm(v * 40)[:, None]), c)
    F.bake(T)
    F.bake(kit.belt(r, 1.035, .180, .148, IL, .020, GD))
    # a closed helm with a red glow behind the slit, and a crown of pale antlers
    k = 1.16
    o = r['head'] + [0, .105 * k, 0]
    from heroes import visor_helm
    visor_helm(h, IR, GD, k)
    G = Part('glow', 'plain', .5, glow=1.2, res=.7)
    for s in (-1, 1):
        G.el('head', o + [s * .034 * k, .004, -.088 * k], (.024, .009, .012), (1.0, .16, .06), .002)
    F.bake(G, ao=False)
    A = Part('antlers', 'bone', .32, res=.8)
    for s in (-1, 1):
        A.chain('head', [[s * .085, o[1] + .06, o[2] + .01, .030], [s * .195, o[1] + .105, o[2] + .02, .028], [s * .275, o[1] + .220, o[2] + .015, .022], [s * .250, o[1] + .350, o[2] + .0, .013], [s * .290, o[1] + .430, o[2] - .01, .002]], (.72, .62, .56), .010)
        A.chain('head', [[s * .165, o[1] + .092, o[2] + .02, .018], [s * .305, o[1] + .105, o[2] + .0, .015], [s * .385, o[1] + .170, o[2] - .02, .002]], (.72, .62, .56), .008)
        A.chain('head', [[s * .045, o[1] + .105, o[2] + .0, .022], [s * .085, o[1] + .230, o[2] - .02, .016], [s * .065, o[1] + .345, o[2] - .04, .002]], (.72, .62, .56), .008)
    F.bake(A)
    # sword and shield
    g = r['grip.R']
    F.bake(Part('hilt', 'leather', .5, res=.7).rc('hand.R', g + [0, 0, .14], g + [0, 0, -.075], .016, .016, RD, .004).el('hand.R', g + [0, 0, .155], (.026, .026, .022), GD, .004).chain('hand.R', [[*(g + [0, .13, -.115]), .008], [*(g + [0, .06, -.085]), .017], [*(g + [0, -.06, -.085]), .017], [*(g + [0, -.13, -.115]), .008]], RD, .004))
    F.blade('hand.R', [(0, .030, 0), (.10, .024, 0), (.16, .046, 0), (.72, .036, 0), (.90, 0, 0), (.72, -.036, 0), (.16, -.046, 0), (.10, -.024, 0), (0, -.030, 0), (0, 0, 1)], g + [0, 0, -.09], (90, 0, 0), .009, (.62, .64, .69))
    q = r['shield']

    def boss(v, n, c, a):
        d = np.hypot((v[:, 0] - q[0]), (v[:, 1] - q[1]) / 1.45)
        return c * (1 - step(.12, .10, d)[:, None]) + np.array(GD) * .9 * step(.12, .10, d)[:, None]
    disc(F, 'shield', q + [0, 0, -.075], .215, IR, GD, boss=GD, rings=(.52,), tall=1.45, bulge=.085, kind='metal', paint=boss, rough=.3, point=.55, tint=0)
    F.grade = (.9, 1.15)
    F.scale(1.05, poses=True)
    for c, w in zip(F.C, F.T):                      # every gilt edge takes the variant's colour
        w[(c[:, 1] > .7 * c[:, 0]) & (c[:, 2] < .72 * c[:, 0]), 0] = 1
    F.meta = {}
    S = dict(at=(0, .86, .03), hips=(-14, -4, 0), chest=(-12, -4, 0), head=(26, 4, 0), rg=(.42, 1.40, -.10), rhp=(1, -.3, .4), rhd=(.18, 1, .06), lg=(-.30, 1.00, -.42), lhp=(-1, -.3, .3), lhd=(0, 0, -1), sd=(-.35, .05, -1),
             rf=(.20, .085, .22), rfr=(-30, 0, 0), rfp=(.4, 0, -1), lf=(-.17, .085, -.20), lfr=(10, 0, 0), lfp=(-.3, 0, -1))
    go = put(S, at=(0, .89, .0), hips=(0, -4, 0), chest=(-4, -4, 0), head=(4, 4, 0), rg=(.40, 1.00, -.24), rhd=(.10, .95, -.25), lg=(-.42, .98, -.28), sd=(-.75, .05, -.8))
    wind = put(S, at=(0, .86, .07), chest=(-26, 6, 0), head=(36, 0, 0), rg=(.30, 1.70, .12), rhp=(1, .1, -.2), rhd=(.30, .55, .80))
    strike = put(S, at=(0, .82, -.06), hips=(4, -10, 0), chest=(20, -16, 0), head=(-18, 14, 0), rg=(.02, .98, -.68), rhp=(1, .2, .3), rhd=(-.35, -.10, -1), lg=(-.44, 1.04, -.10), sd=(-.9, .05, -.5))
    hurt = put(S, at=(0, .86, .12), chest=(0, 14, 0), head=(12, 12, 0), rg=(.52, 1.32, .02), rhd=(.35, .9, .2), lg=(-.34, 1.12, -.40))
    standard(F, S, wind, strike, key=8.5 / 16, after=put(strike, rg=(-.22, .72, -.54), rhd=(-.8, -.45, -.5)), wb=go, wk=dict(stride=.62, lift=.10, bob=.03, twist=7, swing=.06, foot=1.1), hurt=[(0, S), (.4, hurt), (1, S)], dead=fall({k: v for k, v in S.items() if k != 'sd'}, 'back', flat=.18, spread=.42, legs=.34))
    F.meta = {'raw': 'black_black', 'frames': [8, 8, 16, 4, 24, 5], 'strike': 9, 'limit': 12500, 'ramps': [['gray', 'blue', 'yellow']]}
    return F


@figure
def succubus():
    """The winged sorceress, in a laced leather suit of one piece, cut like a bathing suit, long gloves and boots over the knee."""
    r, par = joints(hip=.86, hw=.066, torso=.355, sh=.142, up=.210, fore=.205, knee=.475, kw=.078, ankle=.080, aw=.085, neck=.058, nz=-.005, spread=.36,
                    extra={'wing.L': ('chest', (-.055, 1.155, .085)), 'wing2.L': ('wing.L', (-.25, 1.47, .17))})
    F = Fig('succubus', r, par, tris=9000, h=.0098)
    SK, BL, JR, HR, RD = (.66, .47, .42), (.105, .105, .115), (.34, .115, .105), (.040, .045, .070), (.46, .11, .09)
    B = Part('skin', 'skin', .5, tint=1)
    kit.trunk(B, r, w=.096, d=.076, chest=.114, cd=.084, col=SK, muscle=0, neck=.036, traps=.15)
    kit.limbs(B, r, arm=.036, fore=.031, thigh=.072, calf=.046, col=SK, muscle=.35, ankle=.032, wrist=.024)
    for S, s in SIDES:
        B.el('hips', r['hips'] + [s * .055, -.035, .030], (.066, .080, .068), SK, .035)
    kit.head(B, r, .96, SK, eye=(.30, .05, .04), jaw=.82, nose=.8, brow=.7, lips=(.56, .10, .10))
    B.paint = kit.face_paint(r, .96, HR, stubble=0)
    F.bake(B, soft=.006)
    J = kit.over(B, 'suit', 'leather', JR, .013, lambda p: np.maximum.reduce([.765 + .62 * np.maximum(np.abs(p[..., 0]) - .030, 0) - p[..., 1], p[..., 1] - 1.185 - .10 * np.abs(p[..., 0]), np.abs(p[..., 0]) - .165]),
                 ('hips', 'spine', 'chest', 'thigh.L', 'thigh.R'), rough=.42, tint=2)
    J.el('chest', (0, 1.115, -.062), (.092, .052, .046), JR, .03, tint=2)

    def lacing(v, n, c, a):
        x, y, z = v[:, 0:1], v[:, 1:2], v[:, 2:3]
        lace = (np.abs(x) < .022) & (z < 0) & (y > .90) & (y < 1.14) & (np.abs((y * 28 + np.sign(np.sin(y * 88)) * x * 12) % 1.0 - .5) < .14)
        seam = (np.abs(np.abs(x) - .060 - .05 * (y - 1.0)) < .003) & (y > .87) | (y < .777 + .62 * np.maximum(np.abs(x) - .030, 0)) | (y > 1.175)
        return np.where(lace, np.array([.70, .62, .46]), np.where(seam, c * .45, c))
    J.paint = lacing
    F.bake(J)
    F.bake(kit.belt(r, .872, .121, .100, (.09, .06, .05), .017, (.66, .56, .30)))
    for S, s in SIDES:
        F.bake(kit.over(B, 'glove', 'leather', BL, .009, lambda p, S=S: -(((p - r['upper_arm.' + S]) @ (r['forearm.' + S] - r['upper_arm.' + S])) / .210 - .100), ('upper_arm.' + S, 'forearm.' + S), rough=.36, tint=0, res=.8))
        P = Part('hand', 'leather', .36, tint=0, res=.7)
        kit.hand(P, r, S, .92, BL, 'open', claw=.7, claw_col=(.36, .07, .06))
        F.bake(P)
        C = kit.over(B, 'boot', 'leather', BL, .018, lambda p: p[..., 1] - .600 - .10 * np.maximum(-p[..., 2], 0), ('thigh.' + S, 'shin.' + S), rough=.30, tint=0, res=.8)
        F.bake(C)
        Q = Part('shoe', 'leather', .30, tint=0, res=.8)
        kit.foot(Q, r, S, .165, .036, BL)
        Q.rc('foot.' + S, r['foot.' + S] + [0, -.03, .025], r['foot.' + S] + [0, -.075, .040], .020, .012, BL, .008)
        F.bake(Q)
    F.bake(_long_hair(r, HR))
    H = Part('horns', 'bone', .35, tint=2, res=.75)
    o = r['head'] + [0, .100, 0]
    kit.horns(H, 'head', (.052, o[1] + .080, o[2] - .02), [(0, 0, 0), (.022, .045, -.012), (.018, .090, -.004)], RD, .016)
    F.bake(H)
    for S, s in SIDES:
        kit.wing(F, S, ('wing.', 'wing2.'), {'root': (.055, 1.155, .085), 'elbow': (.135, 1.31, .14), 'wrist': (.25, 1.47, .17), 'tips': [(.98, 1.80, .27), (.86, 1.38, .32), (.66, 1.12, .32), (.42, .97, .27)], 'heel': (.07, .92, .13)},
                 (.075, .070, .080), thick=.005, tint=0, arm_col=(.12, .12, .13), arm_r=.014, sag=.13, cols=7, claw=(.085, RD, 2), torn=.09)
    F.scale(1.04, poses=True)
    # as in the original: upright, the feet under her, the arms hanging; to cast she goes down on one knee
    S = dict(at=(0, .848, .01), hips=(3, 0, 0), chest=(-3, 1, 0), head=(0, 2, 0), rh=(.205, .835, .01), rhp=(.5, 0, 1), lh=(-.205, .835, -.03), lhp=(-.5, 0, 1), rf=(.075, .080, .055), rfr=(-12, 0, 0), rfp=(.15, 0, -1), lf=(-.075, .080, -.055), lfr=(8, 0, 0), lfp=(-.12, 0, -1))
    w = dict(back=12, lean=10)
    table(F, 'STAND', [(0, flap(S, 12, 4, **w)), (.5, flap(put(S, at_=(0, -.006, 0)), 6, 0, **w))], sub=4, loop=True, length=2.6)
    table(F, 'WALK', [(t, flap(p, 10 + 8 * np.sin(4 * np.pi * t), 3 + 5 * np.sin(4 * np.pi * t - .8), **w)) for t, p in walk(put(S, at=(0, .838, 0)), stride=.52, lift=.07, bob=.018, twist=7, swing=.09, wide=.038)], sub=1, loop=True)
    knee = dict(rf=(.085, .130, .42), rfr=(-6, -62, 0), rfp=(.12, -.3, -1), lf=(-.095, .080, -.27), lfr=(6, 0, 0), lfp=(-.12, 0, -1))
    wind = put(S, at=(0, .68, .05), hips=(0, -3, 0), chest=(-6, 4, 0), head=(4, 0, 0), rh=(.23, .80, .06), lh=(-.23, .80, .02), **{**knee, 'rf': (.085, .115, .30), 'rfr': (-6, -40, 0), 'lf': (-.095, .080, -.20)})
    strike = put(S, at=(0, .535, .06), hips=(0, -4, 0), chest=(0, -8, 0), head=(0, 6, 0), rh=(.045, .845, -.33), rhp=(1, -.3, .3), rhd=(0, .1, -1), lh=(-.045, .825, -.33), lhp=(-1, -.3, .3), lhd=(0, .1, -1), **knee)
    hurt = put(S, at=(0, .825, .07), hips=(0, 4, 0), chest=(5, 14, 0), head=(-4, 14, 0), rh=(.27, .92, -.02), lh=(-.28, .96, -.04), lhp=(-.6, 0, 1), rf=(.080, .080, .15))
    k = 8.5 / 16
    a = flap(S, 12, 4, **w)
    table(F, 'ATTACK', [(0, a), (k * .55, flap(wind, 18, 6, **w)), (k * .85, flap(strike, 22, 8, back=18, lean=12)), (k, flap(put(strike, chest_=(0, -4, 0)), 26, 10, back=20, lean=12)), (k + .18, flap(strike, 22, 8, back=18, lean=12)), (1, a)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, a), (.4, flap(hurt, 30, 12, back=14)), (1, a)], sub=2)
    dead = fall(S, 'front', flat=.10, spread=.34, legs=.38)
    table(F, 'DEATH', [(t, flap(p, x, y, back=b)) for (t, p), (x, y, b) in zip(dead, ((50, 18, 20), (24, 8, 10), (4, 0, 0), (-14, -6, 0), (-14, -6, 0)))], sub=2)
    F.meta = {'raw': 'succ_scbs', 'frames': [14, 8, 16, 7, 24, 5], 'strike': 9, 'limit': 11000, 'ramps': [['gray', 'blue'], ['beige'], ['red']]}
    return F


def _long_hair(r, col):
    H = kit.hair(r, .96, col, 'long')
    H.tint = 0
    H.sh = [x[:5] + (0,) + x[6:] for x in H.sh]
    return H
