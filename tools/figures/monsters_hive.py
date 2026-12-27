"""Hellfire's Hive (levels 17-20) and the Hork Demon, after the original's sprites."""
import numpy as np

import kit
from kit import SIDES, joints, lerp
from mob import Line, beast, blob, gore, limb, mouth, ribs, spikes, standard, trot
from monsters_cathedral import sneak
from pose import breathe, fall, put, table, walk
from sculpt import Fig, Part, fbm, stain, step

FIGURES = {}


def figure(fn):
    FIGURES[fn.__name__] = fn
    return fn


def rig(points, limbs):
    """points: {bone: (parent, position)}; limbs: the same for one side, '.S' in the names stands for L and R."""
    r, par = {'root': np.zeros(3)}, {'root': None}
    for b, (q, p) in points.items():
        r[b], par[b] = np.array(p, float), q
    for S, s in SIDES:
        for b, (q, p) in limbs.items():
            r[b.replace('.S', '.' + S)] = np.array([s * p[0], p[1], p[2]], float)
            par[b.replace('.S', '.' + S)] = q.replace('.S', '.' + S)
    return r, par


def cyc(n=8):
    return [i / n for i in range(n)]


@figure
def felltwin():
    F, S = sneak('felltwin', True)
    F.meta = {'raw': 'tsneak_tsneak', 'frames': [13, 13, 15, 11, 16, 0], 'strike': 8, 'ramps': [['gray']]}
    up = put(S, at=(0, .74, .06), hips=(0, 0, 0), spine=(0, 4, 0), chest=(-16, 8, 0), neck=(0, 10, 0), head=(8, 4, 0), head2=(14, 8, 0), rh=(.52, 1.66, -.06), rhp=(1, .1, .3), rhd=(0, 0, -1), lh=(-.34, .80, -.40))
    down = put(S, at=(0, .71, -.04), chest=(22, -8, 0), neck=(0, 8, 0), head=(-18, 30, 0), head2=(-12, 32, 0), rh=(.04, .92, -.72), rhp=(1, .1, .3), lh=(-.56, .92, .06), lhp=(-.7, .3, .9))
    S2 = put(S, chest_=(0, 14, 0), neck=(0, 14, 0), head2=(-8, 6, 0), head=(8, 12, 0), rh_=(.10, .04, .02), lh_=(-.10, .04, .02))
    k = 7.5 / 15
    table(F, 'ATTACK', [(0, S2), (k * .6, up), (k * .8, up), (k, down), (k + .16, down), (1, S2)], sub=2, action=k)
    table(F, 'STAND', [(0, S2), (.25, put(S2, at_=(0, -.008, 0), head=(16, 8, 0))), (.5, put(S2, at_=(0, -.012, 0), head2=(-18, 10, 0))), (.75, put(S2, at_=(0, -.006, 0), head2=(4, 4, 0)))], sub=3, loop=True, length=3.4)
    F.anims.pop('SPECIAL', None)
    return F


@figure
def shredded():
    """Wound in rags that have come loose; between them one sees through to the glow in its chest."""
    r, par = joints(hip=.78, hw=.080, torso=.44, sh=.190, up=.255, fore=.245, knee=.42, kw=.095, ankle=.075, aw=.105, neck=.055, nz=-.015, spread=.34)
    F = Fig('shredded', r, par, tris=9000, h=.0105)
    RG, LT = (.31, .28, .175), (.40, .36, .24)
    B = Part('rags', 'cloth', .85, tint=0)
    kit.trunk(B, r, w=.108, d=.080, chest=.148, cd=.100, col=RG, lit=LT, muscle=.5, neck=.050, traps=.6)
    kit.limbs(B, r, arm=.044, fore=.038, thigh=.068, calf=.048, col=RG, lit=LT, muscle=.5, ankle=.034, wrist=.028)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.0, RG, 'open')
        kit.foot(B, r, S, .165, .038, RG)
    o = r['head'] + [0, .100, 0]
    B.el('head', o, (.076, .098, .090), RG, .03).el('head', o + [0, -.050, -.035], (.056, .044, .052), RG, .02)
    for s in (-1, 1):
        B.el('head', o + [s * .030, .004, -.082], (.021, .014, .028), (.05, .03, .02), .004, op='-')

    def band(p):
        q = p[..., 1] * 15 + p[..., 0] * 3.2 + p[..., 2] * 1.6 + 1.7 * (fbm(p * 3.6 + 3) - .5) + .9 * (fbm(p * 11 + 8) - .5)
        return q % 1.0, np.floor(q)

    def cut(p, d):
        u, i = band(p)
        w = .50 + .26 * np.sin(i * 2.4) * np.cos(i * 1.1)        # every strip has its own width
        gap = step(w - .04, w + .02, u) * step(1.0, .95, u)
        torn = step(.60, .66, fbm(p * 8.5 + 17))
        shell = np.maximum(d - .014 * step(.0, .25, u) * step(1.0, .3, u), -(d + .012))
        return np.maximum(shell, np.maximum(gap, torn * .9) * .034 - .012)
    B.cut = cut
    B.paint = lambda v, n, c, a: c * (.55 + .75 * fbm(v * np.array([12, 80, 12.]))[:, None]) * (.62 + .5 * step(.0, .5, band(v)[0]))[:, None]
    F.bake(B)
    G = Part('ember', 'plain', .6, tint=1, glow=1.0, res=1.1)
    G.el('chest', (0, 1.06, -.010), (.048, .070, .040), (.85, .20, .05), .02).el('spine', (0, .94, -.010), (.030, .040, .026), (.80, .16, .05), .02)
    for s in (-1, 1):
        G.el('head', o + [s * .030, .004, -.070], (.015, .010, .010), (1.0, .32, .10), .002)
    G.cut = lambda p, d: d + .030 * (fbm(p * 15) - .45)
    F.bake(G, ao=False)
    F.scale(1.06, poses=True)
    S = dict(at=(0, .765, .02), hips=(0, -3, 0), spine=(0, -4, 0), chest=(0, -4, 0), head=(0, 10, 0), rh=(.29, .72, -.08), rhp=(1, .1, .9), lh=(-.30, .70, -.04), lhp=(-1, .1, .9), rf=(.10, .075, .05), rfr=(-10, 0, 0), lf=(-.10, .075, -.03), lfr=(10, 0, 0))
    wind = put(S, at=(0, .77, .04), chest=(-18, 6, 0), head=(18, 2, 0), rh=(.30, 1.42, .06), rhp=(1, .1, 0), rhd=(0, 0, -1), lh=(-.26, .84, -.26))
    strike = put(S, at=(0, .74, -.05), hips=(6, -8, 0), chest=(20, -18, 0), head=(-20, 20, 0), rh=(.06, .98, -.56), rhp=(1, .1, .3), lh=(-.36, .86, .10))
    fly = put(S, at=(0, .80, .02), hips=(0, -16, 0), chest=(0, -4, 0), head=(0, 20, 0), rh=(.30, .80, -.12), lh=(-.30, .80, -.12), rf=(.09, .16, .34), rfr=(0, -52, 0), lf=(-.09, .13, .40), lfr=(0, -56, 0))
    crumple = put(S, at=(0, .34, .04), hips=(0, -18, 6), spine=(0, -14, 0), chest=(0, -26, 8), head=(10, -10, 12), rh=(.34, .14, -.24), lh=(-.34, .12, -.18), rf=(.20, .075, .16), lf=(-.20, .075, .12))
    heap = put(crumple, at=(0, .10, .04), hips=(0, -34, 10), chest=(0, -40, 14), head=(26, -20, 20), rh=(.40, .04, -.30), lh=(-.40, .04, -.22))
    standard(F, S, wind, strike, key=7.5 / 12, dead=[(0, S), (.3, put(S, at=(0, .70, .06), chest=(0, 10, 0), rh=(.40, 1.0, .0), lh=(-.40, 1.0, .0))), (.62, crumple), (1, heap)])
    table(F, 'WALK', [(t, put(fly, at_=(0, .02 * np.sin(2 * np.pi * t), 0), hips_=(5 * np.sin(2 * np.pi * t), 0, 0), chest_=(-6 * np.sin(2 * np.pi * t), 0, 0), rf_=(0, 0, .03 * np.cos(2 * np.pi * t)))) for t in cyc()], sub=1, loop=True)
    F.anims['WALK']['hover'] = True
    F.meta = {'raw': 'unrav_unrav', 'frames': [10, 10, 12, 5, 16, 0], 'strike': 7, 'limit': 11000, 'hover': 0.0, 'ramps': [['yellow', 'gray'], ['beige']]}
    F.meta.pop('hover')
    return F


@figure
def hellboar():
    r, par = joints(hip=.62, hw=.125, torso=.62, sh=.320, up=.52, fore=.50, knee=.345, kw=.205, ankle=.085, aw=.225, neck=-.020, nz=-.180, spread=.44,
                    extra={'tail1': ('hips', (0, .62, .14)), 'tail2': ('tail1', (0, .58, .38)), 'tail3': ('tail2', (0, .54, .62))})
    F = Fig('hellboar', r, par, tris=9000, h=.0140)
    FUR, LT, BN, WH, DK = (.33, .125, .065), (.43, .19, .105), (.74, .70, .58), (.80, .80, .78), (.15, .05, .03)
    B = Part('body', 'fur', .62, tint=0)
    kit.trunk(B, r, w=.180, d=.150, chest=.255, cd=.200, col=FUR, lit=LT, muscle=1.0, neck=.130, traps=1.2)
    B.rc('neck', (0, 1.22, -.02), r['head'] + [0, .02, -.02], .165, .125, FUR, .06)
    kit.limbs(B, r, arm=.086, fore=.080, thigh=.128, calf=.086, col=FUR, lit=LT, muscle=1.0, ankle=.062, wrist=.056)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.75, LT, 'claw', claw=.55, claw_col=BN)
        kit.foot(B, r, S, .25, .072, FUR, 'claw', claw_col=BN)
    o = r['head'] + [0, .030, -.06]
    B.el('head', o, (.115, .100, .130), FUR, .04).rc('head', o + [0, -.02, -.06], o + [0, -.055, -.180], .078, .056, LT, .03).el('head', o + [0, .042, -.090], (.090, .024, .040), DK, .016)
    B.el('head', o + [0, -.050, -.238], (.046, .036, .018), (.46, .24, .20), .010, tint=-1)
    for s in (-1, 1):
        B.el('head', o + [s * .018, -.048, -.256], (.010, .010, .010), DK, .003, op='-').el('head', o + [s * .056, .012, -.108], (.018, .012, .016), DK, .004, op='-').el('head', o + [s * .053, .012, -.101], (.013, .010, .011), (1.0, .75, .18), .001, tint=-1)
        B.chain('head', [[s * .095, o[1] + .05, o[2] + .05, .030], [s * .150, o[1] + .075, o[2] + .09, .018], [s * .185, o[1] + .070, o[2] + .14, .003]], FUR, .012)
    B.rc('head', o + [0, -.098, -.02], o + [0, -.128, -.145], .050, .036, FUR, .014).el('head', o + [0, -.098, -.150], (.048, .014, .050), (.30, .07, .05), .004, op='-')
    for i in range(6):
        x = (i - 2.5) * .014
        B.rc('head', o + [x, -.082, -.196 + abs(x) * .6], o + [x, -.110, -.200 + abs(x) * .6], .0075, .0055, WH, .001, tint=-1)
    B.chain(['hips', 'tail1', 'tail2'], [[0, .64, .08, .095], [0, .62, .14, .085], [0, .58, .38, .066], [0, .54, .62, .046]], FUR, .02).rc('tail3', (0, .54, .62), (0, .55, .84), .046, .034, FUR, .012)
    B.el('tail3', (0, .555, .90), (.080, .020, .055), LT, .012).rc('tail3', (0, .555, .90), (0, .56, 1.02), .036, .003, LT, .02)
    B.cut = lambda p, d: d - .012 * fbm(p * np.array([26, 8, 26.])) + .006
    B.paint = lambda v, n, c, a: c * (.55 + .85 * fbm(v * np.array([34, 9, 34.]) + 4))[:, None]
    F.bake(B, soft=.012)
    H = Part('tusks', 'bone', .32, tint=1, res=.85)
    for s in (-1, 1):
        H.chain('head', [[s * .080, o[1] - .060, o[2] - .10, .042], [s * .215, o[1] - .040, o[2] - .15, .050], [s * .320, o[1] - .130, o[2] - .19, .046], [s * .325, o[1] - .270, o[2] - .24, .034], [s * .235, o[1] - .360, o[2] - .30, .004]], BN, .014)
        H.chain('chest', [[s * .13, 1.24, .02, .034], [s * .165, 1.34, .02, .020], [s * .160, 1.42, -.03, .003]], BN, .012)
    for i in range(9):                         # the bone comb along the spine
        t = i / 8
        q = np.array([0, 1.30 - .66 * t, .10 + .13 * np.sin(np.pi * (.15 + .7 * t))])
        ln = .24 * np.sin(np.pi * (.18 + .72 * t)) + .04
        bn = 'chest' if t < .5 else 'spine' if t < .8 else 'hips'
        H.chain(bn, [[*q, .052], [*(q + np.array([0, .45 * ln, .55 * ln])), .044], [*(q + np.array([0, .30 * ln, 1.05 * ln])), .010]], WH, .012)
    F.bake(H)
    F.scale(1.06, poses=True)
    S = dict(at=(0, .55, .16), hips=(0, -34, 0), spine=(0, -14, 0), chest=(0, -8, 0), neck=(0, 6, 0), head=(0, 24, 0), rh=(.86, .30, -.16), rhp=(1, .5, .4), lh=(-.86, .28, -.08), lhp=(-1, .5, .4),
             rf=(.27, .085, .10), rfr=(-24, 0, 0), rfp=(.6, 0, -1), lf=(-.27, .085, -.08), lfr=(24, 0, 0), lfp=(-.6, 0, -1), tail1=(0, 30, 0), tail2=(0, 10, 0), tail3=(0, -6, 0))
    wind = put(S, at=(0, .56, .20), chest=(-26, -4, 0), head=(26, 20, 0), rh=(.74, .92, .02), rhp=(.7, .4, 1), lh=(-.50, .26, -.40), tail1=(18, 30, 0))
    strike = put(S, at=(0, .56, .02), hips=(6, -30, 0), chest=(26, -6, 0), head=(-26, 44, 0), rh=(.02, .50, -.86), rhp=(1, .3, .2), lh=(-.70, .46, .10), tail1=(-18, 30, 0), tail2=(-14, 10, 0))
    hurt = put(S, at=(0, .60, .22), hips=(0, -14, 0), chest=(0, 2, 0), head=(0, 30, 0), rh=(.72, .62, -.10), lh=(-.72, .62, -.10))
    dead = [(0, hurt), (.30, put(S, at=(0, .66, .10), hips=(0, 2, 0), spine=(0, 6, 0), chest=(0, 8, 0), head=(0, 26, 0), rh=(.64, .90, -.20), lh=(-.60, .80, -.24)))]
    lie = put(S, at=(0, .19, .10), hips=(0, -72, 4), spine=(0, -10, 0), chest=(0, 0, 6), head=(26, 40, 12), rh=(.72, .08, -.62), lh=(-.70, .08, -.50), rf=(.42, .085, .52), lf=(-.42, .085, .58), rfr=(-50, -40, 0), lfr=(50, -40, 0), tail1=(20, 74, 0), tail2=(10, 6, 0))
    standard(F, S, wind, strike, key=8.5 / 15, wk=dict(stride=.50, lift=.10, bob=.03, twist=9, swing=.16, foot=1.5, wide=.24), hurt=[(0, S), (.4, hurt), (1, S)], dead=dead + [(.55, put(S, at=(0, .40, .10), hips=(0, -44, 6), rh=(.66, .16, -.50), lh=(-.66, .16, -.40))), (.76, lie), (1, lie)])
    F.meta = {'raw': 'fork_fork', 'frames': [10, 10, 15, 6, 16, 0], 'strike': 9, 'limit': 10000, 'ramps': [['orange', 'beige'], ['gray', 'yellow']]}
    return F


def scorpion(name, raw, col, lit, stripe, sting, size):
    r, par = beast(hips=(.300, .13), chest=(.310, -.08), neck=(.315, -.19), head=(.320, -.26), shoulder=(.055, .300, -.11), elbow=(.330, .440, -.13), wrist=(.360, .040, -.17), hip=(.055, .295, .14), hock=(.330, .440, .17),
                   ankle=(.360, .040, .20), tail=((.310, .22), (.330, .38), (.455, .47), (.580, .40), (.620, .25)))
    F = Fig(name, r, par, tris=7000, h=.0078)
    B = Part('shell', 'skin', .45, tint=0)
    segs = [('chest', -.17, .076), ('chest', -.10, .088), ('chest', -.03, .092), ('hips', .04, .090), ('hips', .11, .082), ('hips', .18, .068)]
    for b, z, rad in segs:
        B.el(b, (0, .305, z), (rad, rad * .82, .050), col, .012)
        B.el(b, (0, .305 + rad * .78, z + .012), (.022, .016, .020), stripe, .008, tint=1)
    B.rc('neck', (0, .312, -.18), (0, .320, -.25), .050, .044, col, .02).el('head', (0, .322, -.285), (.068, .052, .074), lit, .015)
    for s in (-1, 1):
        B.el('head', (s * .034, .345, -.315), (.012, .010, .010), (.10, .04, .03), .002, tint=-1)
        B.chain('head', [[s * .030, .312, -.330, .016], [s * .058, .306, -.375, .012], [s * .030, .300, -.415, .002]], lit, .006)
        S = 'L' if s < 0 else 'R'
        for a, b, c in (('upper_arm.', 'forearm.', 'hand.'), ('thigh.', 'shin.', 'foot.')):
            A, E, W = r[a + S], r[b + S], r[c + S]
            limb(B, [a + S, b + S], [[*A, .040], [*lerp(A, E, .55), .036], [*E, .034], [*lerp(E, W, .5), .030], [*W, .022]], col, 1.35)
            for i in (-1, 0, 1):
                q = W + [s * (.055 + .02 * (i == 0)), -.022, i * .055 + (-.02 if a[0] == 'u' else .02)]
                B.rc(c + S, W, q, .021, .014, col, .008).rc(c + S, q, q + [s * .020, -.010, i * .018], .012, .002, lit, .003)
    T = [[0, .305, .19, .062], [0, .310, .24, .058], [0, .330, .38, .050], [0, .455, .47, .044], [0, .580, .40, .038], [0, .620, .25, .034]]
    B.chain(['hips', 'tail1', 'tail2', 'tail3', 'tail4'], T, col, .010)
    L = Line(T)
    for i in range(9):
        u = L.seg[-1] * (i + .5) / 9
        q = np.array([np.interp(u, L.seg, L.L[:, k]) for k in range(4)])
        out = np.array([0, q[1] - .46, q[2] - .24])
        out /= np.linalg.norm(out)
        bn = 'tail%d' % min(1 + int(u / L.seg[-1] * 4.4), 5)
        B.el(bn, q[:3] + out * q[3] * .75, (.030, .018, .020), stripe, .008, (0, np.degrees(np.arctan2(out[2], out[1])), 0), tint=1)
    B.cut = lambda p, d: d + .006 * np.abs(np.sin(L.along(p) * 34)) * (p[..., 2] > .2)
    B.paint = lambda v, n, c, a: stain(v, c, np.array(col) * .45, .56, .72, 22, amount=.6)
    F.bake(B)
    Q = Part('sting', 'bone', .3, tint=2, res=.8).el('tail5', (0, .620, .225), (.038, .036, .046), sting, .010).chain('tail5', [[0, .620, .195, .024], [0, .605, .140, .015], [0, .555, .105, .002]], sting, .008)
    F.bake(Q)
    F.scale(size, poses=True)
    S = dict(at=(0, .23, .13), chest=(0, 0, 0), neck=(0, -4, 0), head=(0, -8, 0), rh=(.385, .040, -.14), lh=(-.385, .040, -.20), rhp=(.5, 1, 0), lhp=(-.5, 1, 0), rf=(.385, .040, .24), lf=(-.385, .040, .18), rfp=(.5, 1, 0), lfp=(-.5, 1, 0))
    T0 = {'tail%d' % i: (0, 0, 0) for i in range(1, 6)}
    S.update(T0)

    def tl(p, *x):
        return put(p, **{'tail%d' % (i + 1): (0, v, 0) for i, v in enumerate(x)})
    table(F, 'STAND', [(0, S), (.25, put(tl(S, 2, 3, 4, 4, 6), at_=(0, -.008, 0), head=(6, -6, 0))), (.5, put(tl(S, 4, 5, 6, 4, 8), at_=(0, -.014, 0))), (.75, put(tl(S, 2, 3, 4, 2, 4), at_=(0, -.008, 0), head=(-6, -6, 0)))], sub=3, loop=True, length=2.4)
    table(F, 'WALK', trot(S, .24, .07, .012, sway=5, tail=8), sub=1, loop=True)
    wind = put(tl(S, -8, -16, -20, -16, -10), at=(0, .26, .17), chest=(0, 8, 0), head=(0, 6, 0))
    strike = put(tl(S, 14, 40, 36, -6, -34), at=(0, .34, .08), hips=(0, -20, 0), chest=(0, 4, 0), neck=(0, 10, 0), head=(0, 10, 0))
    hurt = put(tl(S, -10, -18, -16, -10, -6), at=(0, .36, .18), hips=(0, 12, 0), chest=(8, 8, 0), head=(0, 14, 0))
    flat = put(tl(S, -10, -46, -52, -40, -30), at=(0, .10, .12), hips=(0, 0, 8), chest=(0, -4, 10), neck=(0, -10, 0), head=(16, -8, 14), rh=(.52, .040, -.20), lh=(-.48, .040, -.40), rf=(.50, .040, .40), lf=(-.52, .040, .24), tail1=(26, -10, 0), tail2=(24, -40, 0))
    k = 8.5 / 12
    table(F, 'ATTACK', [(0, S), (k * .55, wind), (k * .75, wind), (k, strike), (k + .10, strike), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    table(F, 'DEATH', [(0, hurt), (.30, put(hurt, at=(0, .34, .14), chest=(0, 4, 0))), (.62, flat), (1, flat)], sub=2)
    return F


@figure
def stinger():
    F = scorpion('stinger', 'scorp_scorp', (.39, .345, .22), (.47, .42, .28), (.34, .29, .16), (.86, .84, .78), .98)
    F.meta = {'raw': 'scorp_scorp', 'frames': [10, 10, 12, 6, 15, 0], 'strike': 9, 'ramps': [['yellow'], ['yellow'], ['gray']]}
    return F


@figure
def venomtail():
    F = scorpion('venomtail', 'wscorp_wscorp', (.62, .62, .61), (.74, .74, .73), (.40, .35, .19), (.80, .79, .74), 1.17)
    F.meta = {'raw': 'wscorp_wscorp', 'frames': [10, 10, 12, 6, 15, 0], 'strike': 9, 'ramps': [['gray'], ['yellow'], ['gray']]}
    return F


def orb(name, SK, TIP, PLATE, GUT, eye):
    """A floating body with one eye, six tentacles and what hangs out of it."""
    H = 1.60
    lines = {'a': [(.20, -.04, -.20), (.42, -.16, -.38), (.44, -.66, -.42), (.34, -1.10, -.40)],
             'b': [(.31, .07, .02), (.66, .17, .06), (.94, -.06, .06), (1.00, -.44, .00)],
             'c': [(.16, -.04, .24), (.30, -.14, .48), (.26, -.70, .58), (.14, -1.22, .66)],
             'd': [(.27, -.06, .12), (.52, -.14, .22), (.56, -.62, .24), (.50, -1.06, .16)]}
    pts, lim = {'hips': ('root', (0, H, 0)), 'lid': ('hips', (0, H + .02, -.22)), 'gut': ('hips', (0, H - .20, .04))}, {}
    for k, l in lines.items():
        q = 'hips'
        for i in range(3):
            lim['%s%d.S' % (k, i + 1)] = (q, (l[i][0], H + l[i][1], l[i][2]))
            q = '%s%d.S' % (k, i + 1)
    r, par = rig(pts, lim)
    F = Fig(name, r, par, tris=9000, h=.0135)
    B = Part('body', 'skin', .42, tint=0)
    B.el('hips', (0, H, 0), (.33, .165, .31), SK, .05).el('hips', (0, H + .045, .02), (.27, .175, .26), PLATE, .04, tint=1).el('hips', (0, H - .085, -.08), (.24, .11, .22), SK, .05)
    B.el('hips', (0, H - .025, -.310), (.185, .084, .095), (.10, .02, .02), .02, op='-')
    B.el('lid', (0, H + .058, -.262), (.195, .038, .070), SK, .02)
    B.el('hips', (0, H - .105, -.262), (.185, .032, .062), SK, .02)
    TT = {}
    for S, s in SIDES:
        for k, l in lines.items():
            P = [[s * x, H + y, z, w] for (x, y, z), w in zip(l, (.074, .056, .036, .008))]
            m1, m2, m3 = ([*lerp(P[i][:3], P[i + 1][:3], .5), (P[i][3] + P[i + 1][3]) / 2] for i in range(3))
            out = np.array([s * .05, .05 if k == 'b' else .02, 0])
            m1[:3] = np.array(m1[:3]) + out
            m2[:3] = np.array(m2[:3]) + out * .8
            c1, c2, c3 = ('%s%d.%s' % (k, i, S) for i in (1, 2, 3))
            u = [[s * l[0][0] * .55, H + l[0][1] * .5, l[0][2] * .5, .09], P[0], m1, P[1], m2, P[2], m3, P[3]]
            B.chain(['hips', c1, c1, c2, c2, c3, c3], u, SK, .02)
            TT[k + S] = Line(u)

    def cut(p, d):
        # rings on the tentacles
        rr = np.hypot(p[..., 0] / .35, p[..., 2] / .33)
        out = step(1.0, 1.25, rr + np.abs(p[..., 1] - H) * .8)
        w = np.full(p.shape[:-1], 0.0)
        for q in TT.values():
            m = np.min([np.linalg.norm(p - x[:3], axis=-1) for x in q.L[1:]], axis=0) < .28
            if m.any():
                w[m] = q.along(p[m])
        return d + .008 * out * np.abs(np.sin(w * 42))
    B.cut = cut

    def paint(v, n, c, a):
        t = step(H - .35, H - .95, v[:, 1])
        t = np.maximum(t, step(.74, .98, np.abs(v[:, 0])))[:, None]
        c = c * (1 - t) + np.array(TIP) * (.75 + .4 * fbm(v * 20)[:, None]) * t
        warts = step(.10, .32, np.sin(v[:, 0:1] * 46) * np.sin(v[:, 2:3] * 46) * np.sin(v[:, 1:2] * 40 + 1)) * step(H + .00, H + .07, v[:, 1:2]) * (np.hypot(v[:, 0:1], v[:, 2:3]) < .30)
        return c * (1 - warts * .8) + np.array([.62, .50, .16]) * warts * .8
    B.paint = paint
    F.bake(B, soft=.012)
    E = Part('eye', 'plain', .15, tint=2, glow=eye[2], res=.8).el('hips', (0, H - .025, -.195), (.172, .088, .112), eye[0], .004)
    E.paint = lambda v, n, c, a: np.where((np.hypot(v[:, 0:1], (v[:, 1:2] - H + .025) * .8) < .050), np.array(eye[1]), c * (.6 + .5 * step(.19, .02, np.abs(v[:, 0:1]))))
    F.bake(E, ao=False)
    G = Part('guts', 'plain', .25, tint=3)
    rng = np.random.default_rng(5)
    for i in range(9):
        a0 = rng.uniform(0, 6.28)
        x, z = .11 * np.cos(a0), .02 + .13 * np.sin(a0)
        ln = rng.uniform(.30, .62)
        G.chain('gut', [[x * .6, H - .16, z, .046], [x, H - .16 - ln * .5, z * 1.15 + .02, .036], [x * 1.25, H - .16 - ln, z * 1.2 - .02, .010]], GUT, .015)
    F.bake(G)
    keys = [k + str(i) + '.' + S for k in 'abcd' for i in (1, 2, 3) for S in 'LR']
    S = {'at': (0, H, 0), 'hips': (0, 0, 0), 'lid': (0, 0, 0)}

    def swim(p, ph, amp=1.0, dy=.03):
        o = put(p, at_=(0, dy * np.sin(ph), 0), gut=(4 * np.sin(ph), 6 * np.sin(ph - .6), 0))
        for b in keys:
            k, i, s = b[0], int(b[1]), 1 if b[-1] == 'R' else -1
            f = ph - .8 * i + 'abcd'.index(k) * 1.1 + (0 if s > 0 else .7)
            e = o.get(b, (0, 0, 0))
            o[b] = (e[0], e[1] + amp * 5 * i * np.sin(f + 1), e[2] + s * amp * 6 * i * np.sin(f))
        return o

    def arms(p, **kw):
        """kw: a, b, c = (yaw, pitch, roll) of the first joint and what each next one adds, right side."""
        o = dict(p)
        for k, (v, w) in kw.items():
            for i in (1, 2, 3):
                x = np.array(v if i == 1 else w, float)
                o['%s%d.R' % (k, i)] = tuple(x)
                o['%s%d.L' % (k, i)] = (-x[0], x[1], -x[2])
        return o
    table(F, 'STAND', [(t, swim(S, 2 * np.pi * t)) for t in cyc()], sub=1, loop=True, length=3.2)
    trail = arms(put(S, hips=(0, -10, 0)), a=((0, -14, 0), (0, -8, 0)), c=((0, -12, 0), (0, -8, 0)), d=((0, -14, 0), (0, -8, 0)))
    table(F, 'WALK', [(t, swim(trail, 2 * np.pi * t, 1.4, .04)) for t in cyc()], sub=1, loop=True)
    wind = arms(put(S, at=(0, H + .06, .08), hips=(0, 10, 0), lid=(0, 10, 0)), a=((0, -8, -6), (0, -6, 0)), b=((0, 0, 24), (0, 0, 24)))
    shot = arms(put(S, at=(0, H + .02, -.06), hips=(0, -8, 0), lid=(0, 24, 0)), a=((10, 34, 6), (0, 22, 0)), b=((30, 0, 26), (16, 0, 26)))
    hurt = arms(put(S, at=(0, H + .08, .16), hips=(0, 28, 0), lid=(0, -14, 0)), a=((0, 26, 0), (0, 16, 0)), b=((0, 0, 20), (0, 0, 10)), c=((0, 26, 0), (0, 14, 0)), d=((0, 26, 0), (0, 14, 0)))
    k = 8.5 / 13
    table(F, 'ATTACK', [(0, S), (k * .6, wind), (k * .8, wind), (k, shot), (k + .15, shot), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    curl = arms(put(S, at=(0, .30, .02), hips=(10, -22, 6), lid=(0, -16, 0), gut=(0, 60, 0)), a=((-6, 4, 44), (0, -20, 34)), b=((0, 0, 30), (0, 0, -64)), c=((8, -4, 44), (0, 24, 34)), d=((0, 0, 50), (0, 0, -40)))
    table(F, 'DEATH', [(0, hurt), (.25, put(hurt, at=(0, H * .72, .10))), (.50, put(curl, at=(0, .42, .04))), (.62, put(curl, at=(0, .28, .02))), (.72, put(curl, at=(0, .33, .02))), (.84, curl), (1, curl)], sub=2)
    return F


@figure
def psychorb():
    F = orb('psychorb', (.42, .36, .235), (.72, .56, .55), (.26, .28, .37), (.62, .075, .045), ((1.0, .88, .08), (.72, .04, .03), .8))
    F.meta = {'raw': 'eye_eye', 'frames': [12, 13, 13, 7, 21, 0], 'strike': 9, 'hover': .3, 'limit': 11000, 'ramps': [['yellow'], ['blue', 'gray'], ['yel8'], ['red']]}
    return F


@figure
def necromorb():
    F = orb('necromorb', (.52, .455, .25), (.56, .20, .185), (.50, .34, .19), (.62, .13, .06), ((.80, .16, .12), (.30, .02, .02), .5))
    F.meta = {'raw': 'eye2_eye2', 'frames': [12, 13, 13, 7, 21, 0], 'strike': 9, 'hover': .3, 'limit': 11000, 'ramps': [['yellow'], ['orange'], ['red'], ['red']]}
    return F


def spider(name, LEG, LL, BODY, BL, ABD, ABS, EYE, FANG, hairy):
    """It stands on its two hind legs, the abdomen behind it, and reaches out with three pairs of arms."""
    r, par = rig({'hips': ('root', (0, .56, .08)), 'chest': ('hips', (0, .84, -.06)), 'neck': ('chest', (0, 1.06, -.15)), 'head': ('neck', (0, 1.17, -.21)), 'abd': ('hips', (0, .60, .16))},
                 {'thigh.S': ('hips', (.10, .54, .04)), 'shin.S': ('thigh.S', (.34, .54, -.16)), 'foot.S': ('shin.S', (.32, .09, -.02)),
                  'upper_arm.S': ('chest', (.10, 1.04, -.10)), 'forearm.S': ('upper_arm.S', (.42, 1.28, -.16)), 'hand.S': ('forearm.S', (.80, 1.20, -.34)), 'grip.S': ('hand.S', (.86, 1.17, -.37)),
                  'mid.S': ('chest', (.11, .94, -.08)), 'midb.S': ('mid.S', (.50, 1.06, -.16)), 'low.S': ('chest', (.11, .84, -.06)), 'lowb.S': ('low.S', (.46, .84, -.14))})
    F = Fig(name, r, par, tris=9500, h=.0115)
    B = Part('legs', 'skin', .48, tint=0)
    for S, s in SIDES:
        for names, P, end in ((('thigh.', 'shin.', 'foot.'), [(.10, .54, .04, .074), (.24, .60, -.06, .068), (.34, .54, -.16, .060), (.33, .30, -.09, .048), (.32, .09, -.02, .038)], 'foot.'),
                              (('upper_arm.', 'forearm.', 'hand.'), [(.10, 1.04, -.10, .038), (.27, 1.20, -.13, .033), (.42, 1.28, -.16, .030), (.62, 1.27, -.25, .025), (.80, 1.20, -.34, .019)], 'hand.'),
                              (('mid.', 'midb.', 'midb.'), [(.11, .94, -.08, .036), (.31, 1.05, -.12, .031), (.50, 1.06, -.16, .029), (.70, .98, -.24, .023), (.88, .86, -.32, .018)], 'midb.'),
                              (('low.', 'lowb.', 'lowb.'), [(.11, .84, -.06, .036), (.29, .90, -.10, .031), (.46, .84, -.14, .029), (.62, .70, -.20, .023), (.76, .54, -.26, .018)], 'lowb.')):
            Q = [[s * x, y, z, w] for x, y, z, w in P]
            limb(B, [names[0] + S, names[0] + S, names[1] + S, names[1] + S], Q, LEG, 1.35)
            e = np.array(Q[-1][:3])
            d = e - np.array(Q[-2][:3])
            d /= np.linalg.norm(d)
            if end == 'foot.':
                for i in (-1, 0, 1):
                    q = e + [s * .02 + i * .055, -.058, -.110 + .025 * abs(i)]
                    B.rc('foot.' + S, e, q, .028, .018, LEG, .010).rc('foot.' + S, q, q + [i * .02, -.014, -.070], .016, .002, LL, .004)
            else:
                for i in (-1, 1):
                    q = e + d * .07 + np.array([0, .030 * i, -.02])
                    B.rc(end + S, e, q, .016, .011, LEG, .006).rc(end + S, q, q + d * .055 + [0, -.022 * i, 0], .010, .001, LL, .003)
    B.paint = lambda v, n, c, a: stain(v, c, np.array(LEG) * .42, .54, .70, 17, amount=.7)
    F.bake(B)
    T = Part('trunk', 'skin', .38, tint=1)
    T.el('hips', (0, .58, .08), (.125, .120, .120), BODY, .05).el('chest', (0, .80, -.02), (.130, .160, .110), BODY, .05).el('chest', (0, .98, -.10), (.120, .115, .100), BODY, .05).rc('neck', (0, 1.04, -.13), (0, 1.16, -.20), .070, .062, BODY, .03)
    for i in range(5):
        y = .60 + .085 * i
        T.el('chest' if i > 1 else 'hips', (0, y, -.055 - .032 * i), (.082 - .006 * i, .036, .060), BL, .018)
    o = r['head'] + [0, .045, -.025]
    T.el('head', o + [0, .025, .02], (.092, .085, .108), BODY, .025).el('head', o + [0, -.030, -.060], (.068, .058, .062), BL, .02)
    for s in (-1, 1):
        for x, y, z, w in ((.040, .030, -.082, .018), (.068, .052, -.048, .013), (.020, .062, -.074, .012)):
            T.el('head', o + [s * x, y, z], (w, w, w * .8), EYE, .002, tint=-1)
        T.chain('head', [[s * .036, o[1] - .035, o[2] - .100, .026], [s * .052, o[1] - .080, o[2] - .150, .019], [s * .040, o[1] - .150, o[2] - .150, .012], [s * .026, o[1] - .195, o[2] - .125, .002]], FANG, .006, tint=-1)
        T.rc('head', o + [s * .060, -.050, -.040], o + [s * .085, -.105, -.110], .016, .010, LEG, .008, tint=0)
    T.el('head', o + [0, -.066, -.108], (.024, .020, .016), (.16, .02, .02), .004, tint=-1)
    T.paint = lambda v, n, c, a: stain(v, c, np.array(BODY) * .40, .52, .68, 13, amount=.65)
    F.bake(T)
    A = Part('abdomen', 'skin', .22, tint=2)
    c0, ax = np.array([0, .455, .405]), np.array([0, -.64, .77])
    A.el('abd', c0, (.285, .280, .370), ABD, .03, (0, -40, 0)).rc('abd', (0, .60, .15), (0, .58, .24), .085, .150, BODY, .06).rc('abd', c0 + ax * .33, c0 + ax * .40, .070, .030, ABD, .04)

    def veins(v, n, c, a):
        q = v - c0
        u, th = q @ ax, np.arctan2(q[:, 0], q[:, 1] * .91 + q[:, 2] * .42)
        m = (step(.55, .95, np.sin(th * 7 + 3.5 * np.sin(u * 5) + 2 * fbm(v * 6))) * step(.36, .22, np.abs(u)))[:, None]
        return c * (1 - m) + np.array(ABS) * (.7 + .5 * fbm(v * 20)[:, None]) * m
    A.paint = veins
    F.bake(A)
    if hairy:
        K = Part('hair', 'bone', .7, tint=1, res=.8)
        rng = np.random.default_rng(3)
        for i in range(34):
            th, y = rng.uniform(-2.2, 2.2), rng.uniform(0, 1)
            q = np.array([.115 * np.sin(th), .60 + .42 * y, .05 - .13 * y + .10 * np.cos(th)])
            d = np.array([np.sin(th), .4, np.cos(th)])
            K.rc('chest' if y > .4 else 'hips', q, q + d * rng.uniform(.06, .13), .012, .001, BL, .002)
        F.bake(K, ao=False)
    F.scale(1.04, poses=True)
    S = dict(at=(0, .54, .06), hips=(0, 0, 0), chest=(0, 0, 0), neck=(0, 0, 0), head=(0, 4, 0), abd=(0, 0, 0), rh=(.62, 1.34, -.50), rhp=(1, 1, 0), lh=(-.70, 1.30, -.42), lhp=(-1, 1, 0), rf=(.44, .09, .02), rfp=(1, .5, -1), lf=(-.44, .09, -.10), lfp=(-1, .5, -1))

    def side(p, m, mb, l, lb):
        """Yaw forward and roll of the lower two pairs, right side."""
        o = dict(p)
        for k, v in (('mid', m), ('midb', mb), ('low', l), ('lowb', lb)):
            o[k + '.R'], o[k + '.L'] = (v[0], 0, v[1]), (-v[0], 0, -v[1])
        return o
    S = side(S, (24, 0), (34, 0), (30, -6), (36, 0))

    def wave(p, ph, a=1.0):
        o = dict(p)
        for j, k in enumerate(('mid', 'midb', 'low', 'lowb')):
            for S_, s in SIDES:
                e, f = o[k + '.' + S_], np.sin(ph - j * .9 + (0 if s > 0 else 1.8))
                o[k + '.' + S_] = (e[0] + s * 7 * a * f, 0, e[2] + s * 8 * a * np.cos(ph - j * .7))
        for k, x in (('rh', 0), ('lh', 2.0)):
            o[k] = (o[k][0], o[k][1] + .05 * a * np.sin(ph + x), o[k][2] + .04 * a * np.cos(ph + x))
        o['abd'] = (o['abd'][0] + 3 * a * np.sin(ph), o['abd'][1] + 3 * a * np.cos(ph), 0)
        return o
    table(F, 'STAND', [(t, wave(put(S, at_=(0, -.010 * (1 - np.cos(2 * np.pi * t)) * .5, 0)), 2 * np.pi * t)) for t in cyc()], sub=1, loop=True, length=2.6)
    table(F, 'WALK', [(t, wave(put(p, rfp=(1, .5, -1), lfp=(-1, .5, -1)), 2 * np.pi * t, 2.0)) for t, p in walk(S, stride=.36, lift=.09, bob=.03, twist=7, swing=.06, foot=.8, wide=.34)], sub=1, loop=True)
    wind = side(put(S, at=(0, .42, .12), hips=(0, -56, 0), chest=(0, -14, 0), neck=(0, 14, 0), head=(0, 26, 0), abd=(0, 34, 0), rh=(.56, .62, -.86), lh=(-.60, .56, -.78), rf=(.40, .09, .20), lf=(-.40, .09, .02)), (44, -10), (30, -20), (40, -26), (30, -20))
    strike = side(put(S, at=(0, .62, -.04), hips=(0, 8, 0), chest=(0, 4, 0), head=(0, 10, 0), abd=(0, -8, 0), rh=(.58, 1.62, -.34), lh=(-.58, 1.62, -.34)), (4, 8), (10, 10), (6, 4), (12, 0))
    bite = side(put(strike, at=(0, .56, -.16), hips=(0, -26, 0), chest=(0, -10, 0), head=(0, 26, 0), rh=(.30, 1.00, -.92), lh=(-.30, 1.00, -.92)), (52, 0), (40, 0), (54, -6), (40, 0))
    hurt = side(put(S, at=(0, .64, .14), hips=(-10, 14, 0), chest=(-10, 8, 0), head=(0, 16, 0), rh=(.80, 1.36, -.20), lh=(-.80, 1.34, -.20)), (0, 14), (10, 10), (0, 10), (10, 10))
    k = 8.5 / 15
    table(F, 'ATTACK', [(0, S), (k * .5, wind), (k * .72, wind), (k * .88, bite), (k, strike), (k + .14, strike), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    dead = side(put(S, at=(0, .17, .04), hips=(8, -34, 10), chest=(0, -46, 8), neck=(0, -10, 0), head=(20, 10, 16), abd=(0, 44, 0), rh=(.34, .14, -.50), lh=(-.30, .12, -.62), rf=(.44, .09, -.10), lf=(-.42, .09, .20)), (30, -30), (60, 10), (20, 10), (80, 0))
    table(F, 'DEATH', [(0, hurt), (.30, put(hurt, at=(0, .58, .10), hips=(0, 4, 6))), (.60, put(dead, at=(0, .26, .05))), (.72, dead), (1, dead)], sub=2)
    if name == 'spider_lord':
        spit = side(put(S, at=(0, .56, -.02), hips=(0, -10, 0), chest=(0, -6, 0), head=(0, 2, 0), rh=(.78, 1.40, -.20), lh=(-.78, 1.40, -.20)), (6, 10), (16, 10), (10, 6), (20, 0))
        table(F, 'SPECIAL', [(0, S), (.35, hurt), (.62, spit), (.80, spit), (1, S)], sub=2, action=.62)
    return F


@figure
def arachnon():
    F = spider('arachnon', (.29, .25, .145), (.42, .37, .23), (.38, .165, .150), (.46, .27, .22), (.32, .115, .105), (.52, .40, .30), (.95, .60, .12), (.86, .84, .76), False)
    F.meta = {'raw': 'spider_spider', 'frames': [12, 10, 15, 6, 20, 0], 'strike': 9, 'limit': 11000, 'ramps': [['yellow'], ['beige'], ['beige']]}
    return F


@figure
def spider_lord():
    F = spider('spider_lord', (.085, .085, .095), (.30, .30, .31), (.085, .075, .080), (.46, .40, .20), (.065, .065, .075), (.15, .15, .17), (.90, .10, .06), (.84, .82, .74), True)
    F.meta = {'raw': 'bspidr_bspidr', 'frames': [12, 10, 15, 6, 20, 10], 'strike': 9, 'limit': 11500, 'ramps': [['gray'], ['yellow'], ['gray']]}
    return F


@figure
def hork_spawn():
    """A ball of raw flesh, mostly mouth, on two clawed feet."""
    r, par = rig({'hips': ('root', (0, .36, .05)), 'jaw': ('hips', (0, .34, .06))}, {'thigh.S': ('hips', (.14, .24, .06)), 'shin.S': ('thigh.S', (.22, .19, .14)), 'foot.S': ('shin.S', (.17, .065, -.08))})
    F = Fig('hork_spawn', r, par, tris=6500, h=.0098)
    PK, LT, DK, YL = (.52, .215, .21), (.68, .38, .36), (.25, .06, .06), (.50, .455, .28)
    B = Part('ball', 'skin', .32, tint=0)
    B.el('hips', (0, .40, .06), (.295, .265, .270), PK, .03).el('jaw', (0, .29, .03), (.255, .165, .235), PK, .03)

    def lips(p):
        """The mouth: a wide bow across the front."""
        return p[..., 1] - (.355 + 1.15 * p[..., 0] ** 2)

    def cut(p, d):
        w = np.abs(fbm(p * 7.5 + 2) - .5)
        d = d - .020 * step(.075, .0, w)                        # the folds of a brain
        m = np.maximum(np.maximum(np.abs(lips(p)) - .040, np.abs(p[..., 0]) - .235), p[..., 2] + .02)
        return np.maximum(d, -np.maximum(m, -(d + .085)))
    B.cut = cut
    B.paint = lambda v, n, c, a: np.where((np.abs(lips(v)) < .040)[:, None] & (v[:, 2:3] < .0) & (np.abs(v[:, 0:1]) < .24), np.array([.10, .01, .01]), c + (np.array(LT) - c) * step(.06, .0, np.abs(fbm(v * 7.5 + 2) - .5))[:, None] - .5 * c * step(.12, .22, np.abs(fbm(v * 7.5 + 2) - .5))[:, None])
    F.bake(B)
    T = Part('teeth', 'bone', .35, tint=1, res=.75)
    for i in range(12):
        x = (i - 5.5) * .036
        y = .355 + 1.15 * x * x
        z = .055 - .262 * np.sqrt(max(1 - (x / .295) ** 2 - ((y - .38) / .27) ** 2, .05))
        T.rc('hips', (x, y + .040, z - .004), (x * 1.02, y - .026, z - .026), .0185, .003, (.78, .72, .50), .002)
        x += .018
        y = .355 + 1.15 * x * x
        if abs(x) < .2:
            T.rc('jaw', (x, y - .042, z + .000), (x * 1.02, y + .022, z - .022), .0165, .003, (.78, .72, .50), .002)
    for s in (-1, 1):
        T.el('hips', (s * .100, .510, -.172), (.052, .040, .036), (.90, .84, .44), .004, tint=-1).el('hips', (s * .094, .506, -.205), (.016, .020, .010), (.12, .03, .02), .002, tint=-1)
        S = 'L' if s < 0 else 'R'
        L = Part('foot', 'skin', .4, tint=0)
        L.rc('thigh.' + S, r['thigh.' + S], r['shin.' + S], .080, .066, PK, .03).rc('shin.' + S, r['shin.' + S], r['foot.' + S], .062, .052, PK, .03).el('foot.' + S, r['foot.' + S] + [s * .01, -.012, -.05], (.098, .056, .095), LT, .03)
        for i in range(4):
            u = (i - 1.5) * .046
            q = r['foot.' + S] + [s * .01 + u, -.022, -.115 + .5 * abs(u) ** 1.0 * .35]
            L.rc('foot.' + S, q + [-u * .3, .016, .05], q, 
                 .034, .029, LT, .012).rc('foot.' + S, q, q + [u * .25, -.030, -.100], .030, .003, YL, .005, tint=1)
        F.bake(L)
    F.bake(T, ao=False)
    F.scale(1.03, poses=True)
    S = dict(at=(0, .36, .05), hips=(0, 0, 0), jaw=(0, 0, 0), rf=(.17, .065, -.16), lf=(-.17, .065, -.16), rfr=(-14, 0, 0), lfr=(14, 0, 0), rfp=(1, .1, .4), lfp=(-1, .1, .4))

    def up(p, y, tuck=1.0, **kw):
        return put(p, at_=(0, y, 0), rf_=(0, y * tuck, .02 * y), lf_=(0, y * tuck, .02 * y), **kw)
    squat = put(S, at=(0, .30, .07), hips=(0, -10, 0))
    table(F, 'STAND', [(0, S), (.25, put(S, at_=(0, -.018, 0), jaw=(0, -6, 0))), (.5, put(S, at_=(0, -.026, 0), hips=(4, -3, 0))), (.75, put(S, at_=(0, -.012, 0), hips=(-3, 0, 0), jaw=(0, -3, 0)))], sub=3, loop=True, length=2.0)
    table(F, 'WALK', [(0, S), (.14, squat), (.32, up(S, .20, 1.0, hips=(0, 10, 0), jaw=(0, -8, 0))), (.50, up(S, .32, 1.05, hips=(0, 4, 0), jaw=(0, -14, 0))), (.68, up(S, .20, 1.0, hips=(0, -8, 0), jaw=(0, -8, 0))), (.86, squat)], sub=2, loop=True)
    wind = put(S, at=(0, .33, .10), hips=(0, 24, 0), jaw=(0, -34, 0))
    bite = up(S, .22, .9, at=(0, .46, -.10), hips=(0, -16, 0), jaw=(0, -6, 0))
    hurt = up(S, .10, 1.0, hips=(20, 40, 14), jaw=(0, -26, 0))
    k = 8.5 / 14
    table(F, 'ATTACK', [(0, S), (k * .45, wind), (k * .70, up(wind, .10, 1.0)), (k, bite), (k + .16, squat), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    flat = put(S, at=(0, .20, .06), hips=(8, -30, 10), jaw=(0, 14, 0), rf=(.30, .055, -.06), lf=(-.30, .055, -.04), rfr=(-40, 0, 0), lfr=(40, 0, 0))
    table(F, 'DEATH', [(0, hurt), (.3, put(S, at=(0, .40, .08), hips=(0, 16, 0), jaw=(0, -30, 0))), (.6, flat), (.8, put(flat, at=(0, .15, .06))), (1, put(flat, at=(0, .15, .06)))], sub=2)
    F.meta = {'raw': 'spawn_spawn', 'frames': [15, 12, 14, 11, 14, 0], 'strike': 9, 'hop': .3, 'ramps': [['beige', 'red'], ['yellow']]}
    return F


@figure
def lashworm():
    """Four folded legs, a low head, and over it a long tail that ends in a pair of pincers."""
    r, par = beast(hips=(.40, .10), chest=(.40, -.06), neck=(.40, -.17), head=(.38, -.24), shoulder=(.080, .38, -.08), elbow=(.400, .400, -.13), wrist=(.330, .045, -.24), hip=(.080, .38, .10), hock=(.390, .390, .14),
                   ankle=(.300, .045, .20), tail=((.44, .20), (.66, .30), (.90, .22), (1.10, .12), (1.26, .16)), extra={'claw.L': ('tail5', (-.055, 1.34, .18))})
    F = Fig('lashworm', r, par, tris=8500, h=.0092)
    TN, LT, RD, PK = (.50, .45, .285), (.64, .59, .41), (.40, .165, .155), (.64, .36, .36)
    B = Part('body', 'skin', .45, tint=0)
    B.el('chest', (0, .40, -.06), (.100, .090, .115), TN, .03).el('hips', (0, .41, .08), (.105, .095, .125), RD, .03, tint=1)
    for i in range(4):
        B.el('chest' if i < 2 else 'hips', (0, .325 + .008 * i, -.12 + .075 * i), (.070, .026, .034), LT, .010)
    B.rc('neck', (0, .40, -.14), (0, .385, -.24), .070, .062, TN, .02).el('head', (0, .390, -.285), (.098, .090, .098), LT, .02).rc('head', (0, .365, -.33), (0, .335, -.385), .046, .030, TN, .02)
    for s in (-1, 1):
        S = 'L' if s < 0 else 'R'
        B.el('head', (s * .058, .418, -.350), (.032, .034, .026), (.10, .03, .02), .004, op='-', tint=-1).el('head', (s * .055, .418, -.340), (.027, .028, .018), (.78, .10, .07), .002, tint=-1)
        B.chain('head', [[s * .038, .345, -.375, .015], [s * .050, .318, -.430, .010], [s * .022, .300, -.455, .002]], LT, .006)
        for a, b, c, col in (('upper_arm.', 'forearm.', 'hand.', RD), ('thigh.', 'shin.', 'foot.', RD)):
            A, E, W = r[a + S], r[b + S], r[c + S]
            limb(B, [a + S, a + S, b + S, b + S], [[*A, .052], [*lerp(A, E, .5), .054], [*E, .042]], col, 1.15, tint=1)
            limb(B, [b + S], [[*E, .042], [*lerp(E, W, .5), .038], [*W, .028]], TN, 1.25, tint=0)
            B.el(b + S, E, (.044, .044, .044), LT, .010, tint=0).el(c + S, W, (.030, .028, .032), TN, .010, tint=0)
            for i in (-1, 0, 1):
                q = W + [s * .012 + i * .038, -.022, -.062]
                B.rc(c + S, W, q, .019, .013, TN, .008, tint=0).rc(c + S, q, q + [i * .008, -.014, -.034], .011, .002, LT, .003, tint=0)
    T = [[0, .43, .12, .082], [0, .47, .22, .076], [0, .66, .30, .064], [0, .90, .22, .056], [0, 1.10, .12, .050], [0, 1.26, .16, .056]]
    B.chain(['hips', 'tail1', 'tail2', 'tail3', 'tail4'], T, RD, .012, tint=1)
    B.el('tail5', (0, 1.30, .17), (.070, .062, .060), PK, .02, tint=1)
    L = Line(T)

    def cut(p, d):
        tail = step(.44, .52, p[..., 1]) * (p[..., 2] > -.06)
        return d + .010 * tail * np.abs(np.sin(L.along(p) * 30))
    B.cut = cut

    def bone(v, n, c, a):
        c = stain(v, c, np.array(RD) * .45, .55, .70, 19, amount=.6)
        # the pale plates along the inner side of the tail
        q = np.array([[0, .80, -.10]]) - v
        inner = step(.35, .75, (n * q).sum(1) / np.maximum(np.linalg.norm(q, axis=1), 1e-6)) * (v[:, 1] > .46) * (v[:, 1] < 1.25) * (np.abs(v[:, 0]) < .1)
        return c + (np.array(LT) * .95 - c) * (inner * .8)[:, None]
    B.paint = bone
    F.bake(B)
    for S, s in SIDES:
        K = Part('pincer', 'bone', .4, tint=0, res=.85)
        K.chain('claw.' + S, [[s * .050, 1.325, .18, .046], [s * .140, 1.41, .26, .046], [s * .165, 1.53, .38, .037], [s * .125, 1.64, .50, .021], [s * .080, 1.69, .57, .003]], (.44, .39, .24), .010)
        for i in range(3):
            y = 1.47 + .075 * i
            K.rc('claw.' + S, (s * (.150 - .010 * i), y, .31 + .062 * i), (s * (.092 - .010 * i), y + .016, .32 + .062 * i), .011, .002, LT, .003)
        F.bake(K)
    F.scale(1.05, poses=True)
    S = dict(at=(0, .40, .10), chest=(0, 0, 0), neck=(0, 0, 0), head=(0, 0, 0), rh=(.33, .045, -.22), lh=(-.33, .045, -.26), rhp=(1, .8, 0), lhp=(-1, .8, 0), rf=(.31, .045, .22), lf=(-.31, .045, .16), rfp=(1, .8, 0), lfp=(-1, .8, 0))

    def tl(p, x, open_=0, yaw=0):
        o = dict(p)
        for i, v in enumerate(x):
            o['tail%d' % (i + 1)] = (yaw * .3, v, 0)
        o['claw.R'], o['claw.L'] = (0, 0, open_), (0, 0, -open_)
        return o
    S = tl(put(S, rh_=(.08, 0, 0), lh_=(-.08, 0, 0), rf_=(.08, 0, 0), lf_=(-.08, 0, 0)), (0, 0, 0, 0, 0))
    table(F, 'STAND', [(t, tl(S, tuple(3.5 * np.sin(2 * np.pi * t - i * .8) for i in range(5)), -4 + 5 * np.sin(4 * np.pi * t), 7 * np.sin(2 * np.pi * t))) for t in cyc()], sub=1, loop=True, length=2.8)
    table(F, 'WALK', [(t, tl(p, tuple(5 * np.sin(2 * np.pi * t - i * .8) - 2 for i in range(5)), -3 + 7 * np.sin(4 * np.pi * t), 14 * np.sin(2 * np.pi * t))) for t, p in trot(S, .24, .07, .015, sway=4)], sub=1, loop=True)
    wind = tl(put(S, at=(0, .42, .14), chest=(0, 4, 0)), (14, 14, 10, 10, 10), 14)
    strike = tl(put(S, at=(0, .46, .06), hips=(0, -10, 0), head=(0, 12, 0)), (-22, -36, -44, -38, -14), -14)
    hurt = tl(put(S, at=(0, .46, .16), hips=(6, 10, 0), head=(0, 18, 0)), (-4, 8, 14, 30, 34), 14)
    flat = tl(put(S, at=(0, .13, .10), hips=(0, 0, 10), chest=(0, -6, 8), head=(20, -8, 12), rh=(.36, .045, -.30), lh=(-.34, .045, -.34), rf=(.36, .045, .26), lf=(-.36, .045, .10)), (-30, -46, -46, -34, -6), 6, 40)
    k = 8.5 / 15
    table(F, 'ATTACK', [(0, S), (k * .55, wind), (k * .75, wind), (k, strike), (k + .14, strike), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    table(F, 'DEATH', [(0, hurt), (.32, tl(put(S, at=(0, .38, .10)), (8, 12, 14, 10, 8), 14)), (.62, put(flat, at=(0, .22, .10))), (.76, flat), (1, flat)], sub=2)
    F.meta = {'raw': 'clasp_clasp', 'frames': [10, 12, 15, 6, 16, 0], 'strike': 9, 'ramps': [['yellow'], ['beige']]}
    return F


@figure
def torchant():
    """The front half of an ant on the body of a worm, with a lantern at the end of its tail."""
    r, par = rig({'hips': ('root', (0, .150, .10)), 'spine': ('hips', (0, .36, -.06)), 'chest': ('spine', (0, .66, -.14)), 'neck': ('chest', (0, .98, -.24)), 'head': ('neck', (0, 1.08, -.34)),
                  'tail1': ('hips', (0, .130, .32)), 'tail2': ('tail1', (0, .150, .58)), 'tail3': ('tail2', (0, .300, .78))},
                 {'upper_arm.S': ('chest', (.095, .92, -.22)), 'forearm.S': ('upper_arm.S', (.330, 1.04, -.20)), 'hand.S': ('forearm.S', (.500, .88, -.32)), 'grip.S': ('hand.S', (.520, .82, -.34)),
                  'low.S': ('chest', (.095, .66, -.15)), 'lowb.S': ('low.S', (.350, .72, -.14))})
    F = Fig('torchant', r, par, tris=8500, h=.0112)
    RD, LT, OR, OL, EY, HN = (.47, .125, .115), (.60, .235, .21), (.58, .195, .060), (.70, .30, .10), (.13, .13, .075), (.72, .66, .42)
    line = [[0, 1.02, -.27, .070], [0, .92, -.215, .092], [0, .78, -.165, .092], [0, .64, -.135, .094], [0, .48, -.095, .102], [0, .32, -.045, .112], [0, .19, .04, .122], [0, .135, .16, .126], [0, .125, .32, .120], [0, .130, .46, .108],
            [0, .165, .60, .094], [0, .260, .73, .078], [0, .400, .81, .064], [0, .540, .82, .060]]
    B = Part('worm', 'skin', .34, tint=0)
    for i, (u, v) in enumerate(zip(line, line[1:])):
        bn = ('neck', 'chest', 'chest', 'chest', 'spine', 'spine', 'hips', 'hips', 'tail1', 'tail1', 'tail2', 'tail3', 'tail3')[i]
        w = np.clip((i - 3) / 4, 0, 1)
        B.rc(bn, u[:3], v[:3], u[3], v[3], np.array(RD) * (1 - w) + np.array(OR) * w, .02, tint=0 if i < 5 else 1)
    L = Line(line)
    B.cut = lambda p, d: np.maximum(d - .014 * np.abs(np.sin(L.along(p) * 27)) ** .6 + .008, .004 - p[..., 1])

    def paint(v, n, c, a):
        u = L.along(v)
        g = np.abs(np.sin(u * 27))
        belly = step(.35, .8, -(n[:, 2] * .95 - n[:, 1] * .2)) * (v[:, 2] < .0) * (v[:, 1] > .14)
        c = c * (.5 + .6 * step(.0, .5, g))[:, None]
        c = c + (np.array([.62, .36, .22]) * (.5 + .6 * g)[:, None] - c) * (belly * .75)[:, None]
        hot = step(.4, 1.3, u) * step(.45, .65, fbm(v * 9))
        return c + (np.array(OL) - c) * (hot * .5)[:, None]
    B.paint = paint
    F.bake(B)
    A = Part('arms', 'skin', .4, tint=0)
    for S, s in SIDES:
        a, b, c = r['upper_arm.' + S], r['forearm.' + S], r['hand.' + S]
        limb(A, ['upper_arm.' + S, 'forearm.' + S], [[*a, .042], [*b, .032], [*c, .022]], RD, 1.2)
        kit.hand(A, r, S, .95, RD, 'claw', claw=.6, claw_col=(.30, .08, .06))
        a, b = r['low.' + S], r['lowb.' + S]
        e = np.array([s * .500, .52, -.26])
        limb(A, ['low.' + S, 'lowb.' + S], [[*a, .040], [*b, .031], [*e, .021]], RD, 1.2)
        for i in (-1, 0, 1):
            m = e + [i * .026 + s * .012, -.050, -.030]
            A.rc('lowb.' + S, e, m, .014, .011, RD, .006).rc('lowb.' + S, m, m + [i * .010 - s * .012, -.050, -.014], .010, .002, LT, .003)
    A.paint = lambda v, n, c, a: c * (1 - .3 * step(.04, 0, np.abs(fbm(v * 15 + 50) - .5))[:, None])
    F.bake(A)
    H = Part('head', 'skin', .32, tint=0, res=.85)
    o = r['head'] + [0, .045, -.05]
    H.el('head', o, (.105, .105, .125), RD, .02).rc('head', o + [0, -.03, -.06], o + [0, -.065, -.150], .056, .036, LT, .025).el('head', o + [0, .070, .0], (.050, .034, .080), LT, .02)
    H.rc('neck', (0, 1.02, -.27), o + [0, -.01, .05], .070, .062, RD, .02)
    for s in (-1, 1):
        H.el('head', o + [s * .092, .010, -.030], (.062, .078, .082), EY, .006, tint=2)
        H.chain('head', [[s * .030, o[1] - .085, o[2] - .150, .020], [s * .064, o[1] - .110, o[2] - .195, .015], [s * .024, o[1] - .125, o[2] - .240, .003]], (.78, .74, .60), .008, tint=-1)
    H.paint = lambda v, n, c, a: np.where(((np.abs(v[:, 0:1]) > .086) & (np.linalg.norm((v - o) * [0, 1, 1] - [0, .010, -.030], axis=1)[:, None] < .090)), c * (.5 + 1.3 * step(.45, .60, fbm(v * 60)))[:, None], c)
    F.bake(H)
    K = Part('horns', 'bone', .35, tint=3, res=.8)
    kit.horns(K, 'head', (.036, o[1] + .085, o[2] + .0), [(0, 0, 0), (.026, .070, .035), (.030, .140, .090), (.006, .205, .110)], HN, .026)
    F.bake(K)
    Q = Part('lantern', 'skin', .3, tint=1).el('tail3', (0, .560, .82), (.108, .038, .108), OR, .02)
    Q.el('tail3', (0, .600, .82), (.082, .066, .082), EY, .006, tint=2)
    Q.paint = lambda v, n, c, a: np.where(v[:, 1:2] > .588, c * (.5 + 1.3 * step(.45, .60, fbm(v * 50)))[:, None], c)
    F.bake(Q)
    F.scale(1.08, poses=True)
    S = dict(at=(0, .150, .10), hips=(0, 0, 0), spine=(0, 0, 0), chest=(0, 0, 0), neck=(0, 0, 0), head=(0, 0, 0), rh=(.46, .92, -.38), rhp=(1, 1, .2), lh=(-.46, .92, -.34), lhp=(-1, 1, .2))

    def low(p, a, b):
        return put(p, **{'low__R': a, 'low__L': (-a[0], a[1], -a[2]), 'lowb__R': b, 'lowb__L': (-b[0], b[1], -b[2])})
    S = low(S, (14, 0, 0), (10, 0, 0))

    def sway(p, ph, a=8, h=0.0):
        s1 = np.sin(ph)
        q = put(p, at_=(-.025 * s1 * a / 8, 0, 0), spine_=(0, -h, a * .5 * s1), chest_=(0, h * .6, -a * .7 * s1), head_=(0, h * .4, a * .4 * s1), tail1_=(a * 1.2 * s1, 0, 0), tail2_=(a * 1.5 * np.sin(ph - 1.2), 0, 0), tail3_=(a * np.sin(ph - 2), a * .5 * np.cos(ph), 0))
        for k in ('low.R', 'low.L'):
            q[k] = (q[k][0] + a * np.sin(ph + (1.5 if k[-1] == 'L' else 0)), 0, q[k][2])
        return q
    table(F, 'STAND', [(t, sway(S, 2 * np.pi * t, 5, 2 * np.sin(4 * np.pi * t))) for t in cyc()], sub=1, loop=True, length=2.8)
    crawl = put(S, spine=(0, -24, 0), chest=(0, -2, 0), head=(0, 22, 0), rh=(.34, .40, -.72), lh=(-.34, .40, -.72))
    rows = []
    for t in cyc():
        c = np.cos(2 * np.pi * t)
        rows.append((t, sway(put(crawl, rh_=(0, .12 * max(np.sin(2 * np.pi * t), 0), -.16 * c), lh_=(0, .12 * max(-np.sin(2 * np.pi * t), 0), .16 * c)), 2 * np.pi * t, 13, 4 * np.cos(4 * np.pi * t))))
    table(F, 'WALK', rows, sub=1, loop=True)
    wind = low(put(S, spine=(0, 14, 0), chest=(0, 14, 0), head=(0, -4, 0), rh=(.52, 1.22, -.14), lh=(-.52, 1.22, -.14), tail1=(12, 0, 0)), (-6, 0, 10), (0, 0, 10))
    strike = low(put(S, spine=(0, -4, 0), chest=(0, -4, 0), neck=(0, -4, 0), head=(0, 10, 0), rh=(.34, .96, -.70), lh=(-.34, .94, -.68), tail1=(-10, 0, 0)), (44, 0, 0), (30, 0, 0))
    hurt = low(put(S, spine=(0, 20, 0), chest=(0, 22, 0), neck=(0, 12, 0), head=(0, 16, 0), rh=(.56, 1.10, -.02), lh=(-.56, 1.08, -.02)), (-10, 0, 12), (0, 0, 0))
    d2 = low(put(S, spine=(0, -40, 26), chest=(0, -26, 20), head=(10, 10, 14), rh=(.60, .16, -.60), lh=(-.20, .34, -.80), tail1=(36, 0, 0), tail2=(46, 0, 0), tail3=(20, -30, 0)), (30, 0, -20), (30, 0, 0))
    d3 = low(put(S, spine=(0, -58, 34), chest=(12, -14, 14), neck=(0, 6, 0), head=(26, 22, 16), rh=(.72, .05, -.52), lh=(.02, .05, -.90), rhp=(.4, 1, 0), lhp=(-.4, 1, 0), tail1=(48, 0, 0), tail2=(62, 0, 0), tail3=(40, -50, 0)), (40, 0, -30), (40, 0, 0))
    k = 8.5 / 12
    table(F, 'ATTACK', [(0, S), (k * .55, wind), (k * .75, wind), (k, strike), (k + .12, strike), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    table(F, 'DEATH', [(0, hurt), (.25, put(hurt, spine=(0, 8, 16))), (.5, d2), (.72, d3), (1, d3)], sub=2)
    F.meta = {'raw': 'antworm_worm', 'frames': [14, 12, 12, 6, 20, 0], 'strike': 9, 'ramps': [['beige', 'red'], ['orange'], ['yellow'], ['yellow']]}
    return F


def flayed(P, col, lit, dk, f=30):
    """Paint and relief of bare muscle: cords that run along the limbs."""
    def cords(p):
        w = 2.4 * (fbm(p * 4.5 + 8) - .5)
        return np.sin((p[..., 0] * 1.4 + p[..., 2] * 1.4 + .55 * p[..., 1]) * f + 7 * w)

    old = P.cut
    P.cut = lambda p, d: (old(p, d) if old else d) - .013 * np.abs(cords(p)) ** .7 + .005

    def paint(v, n, c, a):
        g = np.abs(cords(v))[:, None]
        m = step(.0, .34, g)
        c = np.array(dk) * (1 - m) * .75 + c * (.25 + .75 * m)
        return c + (np.array(lit) - c) * step(.60, 1.0, g) * (.45 + .8 * fbm(v * 11)[:, None])
    P.paint = paint
    return P


@figure
def hork_demon():
    r, par = joints(hip=1.04, hw=.135, torso=.68, sh=.310, up=.45, fore=.43, knee=.57, kw=.190, ankle=.110, aw=.215, neck=.020, nz=-.290, spread=.42)
    F = Fig('hork_demon', r, par, tris=10500, h=.0142)
    PK, LT, DK, WH = (.46, .195, .185), (.66, .39, .38), (.19, .045, .045), (.78, .77, .74)
    B = Part('muscle', 'plain', .36, tint=0)
    kit.trunk(B, r, w=.120, d=.095, chest=.285, cd=.205, col=PK, lit=PK, muscle=.8, neck=.150, traps=1.3)
    B.rc('neck', (0, 1.68, -.02), r['head'] + [0, .03, -.02], .190, .140, PK, .06).el('chest', (0, 1.66, .06), (.27, .17, .19), PK, .06)
    B.el('chest', (0, 1.34, -.14), (.250, .190, .200), DK, .02, op='-')                       # the belly is gone, the ribs stand in the open
    kit.limbs(B, r, arm=.092, fore=.082, thigh=.146, calf=.098, col=PK, lit=PK, muscle=1.0, ankle=.066, wrist=.054)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.85, PK, 'claw', claw=.6, claw_col=(.46, .42, .26))
        kit.foot(B, r, S, .28, .088, PK, 'claw', claw_col=(.46, .42, .26))
    o = r['head'] + [0, .020, -.06]
    B.el('head', o, (.115, .105, .125), PK, .04).rc('head', o + [0, -.03, -.05], o + [0, -.060, -.140], .080, .060, PK, .03).el('head', o + [0, .045, -.090], (.090, .022, .040), LT, .014)
    B.el('head', o + [0, -.076, -.165], (.060, .026, .056), DK, .006, op='-').rc('head', o + [0, -.120, -.03], o + [0, -.140, -.140], .050, .036, PK, .014)
    for s in (-1, 1):
        B.el('head', o + [s * .050, .012, -.112], (.022, .015, .020), DK, .005, op='-', tint=-1).el('head', o + [s * .047, .012, -.104], (.016, .012, .013), (1.0, .78, .30), .001, tint=-1)
        for i in range(4):
            x, z = s * (.050 - .013 * i), -.176 - .012 * i
            B.rc('head', o + [x, -.056, z], o + [x, -.092, z - .004], .010, .002, (.80, .74, .56), .001, tint=-1)
    flayed(B, PK, LT, DK, 17)
    F.bake(B, soft=.014)
    R = Part('ribs', 'bone', .35, tint=1)
    for i in range(4):
        y = 1.475 - .078 * i
        w = .238 - .016 * i
        for s in (-1, 1):
            R.chain('chest' if i < 3 else 'spine', [[s * .05, y + .05, .10, .030], [s * w, y + .03, .03, .032], [s * w * .98, y, -.09, .032], [s * w * .62, y - .022, -.190, .030], [s * .045, y - .026, -.225, .018]], WH, .006)
    for i in range(6):
        R.el('spine' if i < 4 else 'chest', (0, 1.08 + .066 * i, .055), (.040, .028, .042), WH, .010)
    F.bake(R)
    F.scale(1.08, poses=True)
    S = dict(at=(0, .97, .06), hips=(0, 0, 0), spine=(0, 3, 0), chest=(0, 2, 0), neck=(0, 0, 0), head=(0, 6, 0), rh=(.76, .92, -.14), rhp=(.7, .3, 1), lh=(-.66, .84, -.10), lhp=(-.7, .3, 1),
             rf=(.30, .110, .06), rfr=(-14, 0, 0), rfp=(.4, 0, -1), lf=(-.30, .110, -.04), lfr=(14, 0, 0), lfp=(-.4, 0, -1))
    wind = put(S, at=(0, .98, .13), chest=(18, 0, 0), head=(-16, 12, 0), lh=(-.94, 1.62, -.10), lhp=(-.3, .4, 1), rh=(.62, .92, -.24))
    strike = put(S, at=(0, .92, .02), hips=(0, -12, 0), chest=(-18, -14, 0), head=(16, 24, 0), lh=(-.02, 1.06, -.92), lhp=(-1, .1, .3), rh=(.88, 1.20, .02))
    hurt = put(S, at=(0, .99, .20), hips=(0, 6, 0), spine=(0, 10, 0), chest=(0, 14, 0), head=(0, 22, 0), rh=(.86, 1.42, -.06), rhp=(.3, -.4, 1), lh=(-.86, 1.40, -.06), lhp=(-.3, -.4, 1))
    crouch = put(S, at=(0, .52, .10), hips=(0, -24, 0), chest=(0, -20, 6), head=(0, -6, 8), rh=(.62, .22, -.44), lh=(-.62, .20, -.36), rf=(.36, .110, .06), lf=(-.36, .110, -.04))
    lie = put(S, at=(0, .26, .08), hips=(0, -44, 6), spine=(0, -28, 0), chest=(0, -24, 8), neck=(0, -10, 0), head=(20, -4, 14), rh=(.64, .07, -.56), lh=(-.60, .07, -.62), rf=(.46, .110, .00), lf=(-.46, .110, .04))
    standard(F, S, wind, strike, key=8.5 / 16, wk=dict(stride=.62, lift=.12, bob=.03, twist=9, swing=.14, foot=1.7, wide=.25), hurt=[(0, S), (.4, hurt), (1, S)], dead=[(0, hurt), (.30, S), (.55, crouch), (.78, lie), (1, lie)])
    spew = put(S, at=(0, .94, .0), hips=(0, -14, 0), spine=(0, -14, 0), chest=(0, -10, 0), head=(0, 26, 0), rh=(.74, 1.10, .06), lh=(-.74, 1.08, .06))
    table(F, 'SPECIAL', [(0, S), (.35, hurt), (.62, spew), (.82, spew), (1, S)], sub=2, action=.62)
    F.meta = {'raw': 'horkd_horkd', 'frames': [15, 8, 16, 6, 16, 9], 'strike': 9, 'limit': 12000, 'ramps': [['beige'], ['gray']]}
    return F


@figure
def defiler():
    """The hive's queen: an upright insect with two scythes, three pairs of small arms and a long tail."""
    r, par = rig({'hips': ('root', (0, .88, .16)), 'spine': ('hips', (0, 1.16, -.02)), 'chest': ('spine', (0, 1.52, -.14)), 'neck': ('chest', (0, 1.92, -.04)), 'head': ('neck', (0, 2.08, -.12)),
                  'tail1': ('hips', (0, .82, .36)), 'tail2': ('tail1', (0, .62, .74)), 'tail3': ('tail2', (0, .66, 1.02))},
                 {'thigh.S': ('hips', (.13, .86, .16)), 'shin.S': ('thigh.S', (.24, .58, -.18)), 'foot.S': ('shin.S', (.25, .260, .16)),
                  'upper_arm.S': ('chest', (.17, 1.80, -.06)), 'forearm.S': ('upper_arm.S', (.66, 1.86, .02)), 'hand.S': ('forearm.S', (1.00, 1.80, -.16)), 'grip.S': ('hand.S', (1.08, 1.78, -.20)),
                  'a.S': ('chest', (.16, 1.62, -.12)), 'b.S': ('spine', (.15, 1.42, -.10)), 'c.S': ('spine', (.14, 1.22, -.04)), 'fan.S': ('head', (.08, 2.20, -.06))})
    F = Fig('defiler', r, par, tris=12000, h=.0150)
    SH, LT, DK, BL, RD, BY = (.31, .27, .155), (.43, .38, .23), (.11, .10, .09), (.17, .205, .345), (.34, .10, .085), (.56, .46, .27)
    B = Part('shell', 'skin', .40, tint=0)
    line = [[0, 1.96, -.05, .120], [0, 1.80, -.09, .170], [0, 1.60, -.13, .195], [0, 1.38, -.10, .195], [0, 1.16, -.02, .185], [0, .98, .09, .175], [0, .86, .24, .155], [0, .74, .46, .125], [0, .63, .72, .098], [0, .62, .94, .076], [0, .76, 1.10, .054], [0, .96, 1.15, .030], [0, 1.14, 1.10, .004]]
    names = ['neck', 'chest', 'chest', 'spine', 'spine', 'hips', 'tail1', 'tail1', 'tail2', 'tail2', 'tail3', 'tail3']
    for i, (u, v) in enumerate(zip(line, line[1:])):
        B.rc(names[i], u[:3], v[:3], u[3], v[3], RD if i > 5 else DK, .03, tint=1 if i > 5 else 0)
    L = Line(line)
    B.cut = lambda p, d: d - .022 * ((L.along(p) / .115) % 1.0) ** .8 + .010

    def paint(v, n, c, a):
        u = (L.along(v) / .115) % 1.0
        front = step(.50, .80, -(n[:, 2] * .97 + n[:, 1] * .05)) * (v[:, 2] < .06) * (v[:, 1] > .95) * (np.abs(v[:, 0]) < .125)
        side = step(.35, .8, np.abs(n[:, 0])) * (v[:, 1] > .6)
        c = c * (.5 + .8 * step(0, .7, u))[:, None]
        c = c + (np.array(BL) * (.6 + .7 * fbm(v * 15)[:, None]) - c) * (side * .75)[:, None]
        plate = np.array(BY) * (.45 + .75 * step(.05, .6, u))[:, None]
        rib = step(.006, .0, np.abs(np.abs(v[:, 0]) - .055))[:, None] * .6
        plate = plate * (1 - rib) + np.array(RD) * step(.10, .125, np.abs(v[:, 0:1])) * .0
        return c * (1 - front[:, None]) + plate * front[:, None]
    B.paint = paint
    F.bake(B, soft=.014)
    G = Part('limbs', 'skin', .42, tint=0)
    for S, s in SIDES:
        a, b, c = r['thigh.' + S], r['shin.' + S], r['foot.' + S]
        G.el('thigh.' + S, lerp(a, b, .35) + [s * .03, .02, 0], (.092, .17, .125), SH, .05, (0, 46, 0)).rc('thigh.' + S, a, b, .088, .056, SH, .04).rc('shin.' + S, b, c, .066, .048, SH, .02).el('shin.' + S, b, (.070, .066, .070), LT, .02)
        h = np.array([s * .27, .0, -.02])
        F.hoof['foot.' + S] = h
        G.rc('foot.' + S, c, h + [0, .045, .02], .046, .040, SH, .02)
        for i in (-1, 0, 1):
            q = h + [i * .085, .034, -.150 + .03 * abs(i)]
            G.rc('foot.' + S, h + [0, .045, .02], q, .036, .026, SH, .015).rc('foot.' + S, q, q + [i * .020, -.018, -.120], .024, .002, LT, .006)
        G.rc('foot.' + S, h + [0, .040, .02], h + [0, .024, .130], .028, .003, LT, .01)
        a, b, c = r['upper_arm.' + S], r['forearm.' + S], r['hand.' + S]
        limb(G, ['upper_arm.' + S], [[*a, .078], [*lerp(a, b, .5), .072], [*b, .056]], SH, 1.1)
        G.rc('forearm.' + S, b, c, .062, .044, SH, .02).el('forearm.' + S, b, (.070, .062, .066), LT, .02)
        for i in range(4):                                          # thorns along the back of the arm
            q = lerp(a, b, .3 + .2 * i)
            G.rc('upper_arm.' + S, q, q + [s * .02, .105, .03], .022, .002, LT, .008)
        for k, (n0, y1, x1, x2, y2) in enumerate((('a.', 1.58, .44, .72, 1.44), ('b.', 1.34, .42, .68, 1.18), ('c.', 1.10, .36, .56, .94))):
            q = r[n0 + S]
            limb(G, [n0 + S], [[*q, .040], [s * x1, y1 + .07, q[2] - .07, .032], [s * x2, y2 + .02, q[2] - .20, .021], [s * (x2 + .10), y2 - .06, q[2] - .27, .002]], SH, 1.15)
    G.paint = lambda v, n, c, a: stain(v, c, DK, .52, .68, 11, amount=.75)
    F.bake(G, soft=.014)
    K = Part('scythes', 'bone', .34, tint=0, res=.85)
    for S, s in SIDES:
        c = r['hand.' + S]
        K.chain('hand.' + S, [[*c, .050], [s * 1.18, 1.79, -.27, .044], [s * 1.38, 1.80, -.36, .032], [s * 1.58, 1.86, -.41, .016], [s * 1.72, 1.94, -.42, .002]], LT, .012)
        K.cut = lambda p, d: d + .55 * np.maximum(np.abs(p[..., 2] + .22 + .35 * (np.abs(p[..., 0]) - 1.0)) - .02, 0)
    F.bake(K)
    H = Part('head', 'skin', .38, tint=0, res=.85)
    o = r['head'] + [0, .055, -.05]
    H.el('head', o, (.115, .105, .150), DK, .03).rc('head', o + [0, -.01, -.10], o + [0, -.055, -.245], .080, .046, RD, .03, tint=1).rc('head', o + [0, -.075, -.04], o + [0, -.120, -.200], .050, .026, DK, .015).el('head', o + [0, .070, -.040], (.070, .040, .120), RD, .02, tint=1)
    for s in (-1, 1):
        S = 'L' if s < 0 else 'R'
        H.el('head', o + [s * .075, .022, -.115], (.024, .018, .024), (.95, .66, .16), .004, tint=-1)
        for i in range(4):
            H.rc('head', o + [s * (.050 - .006 * i), -.060 - .006 * i, -.130 - .032 * i], o + [s * (.050 - .006 * i), -.100 - .006 * i, -.136 - .032 * i], .010, .001, (.80, .74, .52), .001, tint=-1)
        H.chain('fan.' + S, [[s * .085, o[1] + .055, o[2] - .02, .034], [s * .215, o[1] + .100, o[2] - .06, .024], [s * .330, o[1] + .085, o[2] - .14, .014], [s * .400, o[1] + .120, o[2] - .20, .002]], SH, .012)
        for i in range(4):
            x = .020 + .036 * i
            H.chain('fan.' + S, [[s * x, o[1] + .085 - .012 * i, o[2] + .02 + .02 * i, .026], [s * (x * 1.7), o[1] + .190 - .030 * i, o[2] + .07 + .02 * i, .015], [s * (x * 2.2), o[1] + .290 - .055 * i, o[2] + .06, .002]], RD if i % 2 else SH, .010, tint=1 if i % 2 else 0)
    H.paint = lambda v, n, c, a: stain(v, c, DK, .52, .68, 15, amount=.6)
    F.bake(H)
    S = dict(at=(0, .84, .16), hips=(0, 0, 0), spine=(0, 0, 0), chest=(0, 0, 0), neck=(0, 0, 0), head=(0, 0, 0), rh=(.98, 1.76, -.22), rhp=(0, 1, .4), lh=(-.98, 1.76, -.18), lhp=(0, 1, .4), rf=(.29, .260, .10), lf=(-.27, .260, .30), rfp=(.4, .3, -1), lfp=(-.4, .3, -1))

    def alive(p, ph, a=1.0):
        o = dict(p)
        for j, k in enumerate('abc'):
            for S_, s in SIDES:
                e = o.get('%s.%s' % (k, S_), (0, 0, 0))
                f = ph - j * .9 + (0 if s > 0 else 1.4)
                o['%s.%s' % (k, S_)] = (e[0] + s * 9 * a * np.sin(f), e[1], e[2] + s * 7 * a * np.cos(f))
        for i in (1, 2, 3):
            e = o.get('tail%d' % i, (0, 0, 0))
            o['tail%d' % i] = (e[0] + 7 * a * np.sin(ph - i * .8), e[1] + 2 * a * np.cos(ph - i), 0)
        return o
    table(F, 'STAND', [(t, alive(put(S, at_=(0, -.012 * (1 - np.cos(2 * np.pi * t)) / 2, 0), chest_=(0, 1.5 * np.sin(2 * np.pi * t), 0)), 2 * np.pi * t)) for t in cyc()], sub=1, loop=True, length=3.0)
    table(F, 'WALK', [(t, alive(put(p, rfp=(.4, .3, -1), lfp=(-.4, .3, -1)), 2 * np.pi * t, 1.6)) for t, p in walk(put(S, hips=(0, -4, 0)), stride=.52, lift=.13, bob=.04, twist=6, swing=.08, foot=2.6, wide=.27)], sub=1, loop=True)
    wind = put(S, at=(0, .92, .22), hips=(0, 6, 0), spine=(0, 6, 0), chest=(-12, 4, 0), head=(8, -4, 0), rh=(.92, 2.26, .06), rhp=(1, .4, .3), lh=(-.94, 2.04, -.06))
    strike = put(S, at=(0, .82, .02), hips=(0, -10, 0), spine=(0, -8, 0), chest=(12, -8, 0), neck=(0, 6, 0), head=(-8, 16, 0), rh=(.24, 1.16, -.96), rhp=(1, .6, .2), lh=(-.92, 1.80, -.30), tail1=(0, 8, 0))
    hurt = put(S, at=(0, .92, .26), hips=(0, 8, 0), spine=(0, 12, 0), chest=(0, 14, 0), head=(0, 16, 0), rh=(1.00, 1.96, .04), lh=(-1.00, 1.96, .04), tail1=(0, -20, 0), tail2=(0, 24, 0))
    k = 8.5 / 14
    table(F, 'ATTACK', [(0, S), (k * .55, wind), (k * .75, wind), (k, strike), (k + .14, strike), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    fold = put(S, at=(0, .30, .20), hips=(0, -40, 10), spine=(0, -36, 6), chest=(0, -20, 6), neck=(0, 4, 0), head=(16, 10, 12), rh=(.86, .12, -.60), lh=(-.80, .12, -.76), rf=(.46, .260, -.10), lf=(-.46, .260, .30), tail1=(20, 34, 0), tail2=(24, 6, 0), **{'a__R': (30, 0, -20), 'a__L': (-30, 0, 20), 'b__R': (40, 0, -10), 'b__L': (-40, 0, 10)})
    table(F, 'DEATH', [(0, hurt), (.28, put(hurt, at=(0, .84, .22), spine=(0, 4, 8))), (.58, put(fold, at=(0, .46, .20))), (.76, fold), (1, fold)], sub=2)
    spit = put(S, at=(0, .84, .06), hips=(0, -10, 0), spine=(0, -8, 0), neck=(0, -6, 0), head=(0, 4, 0), rh=(1.0, 1.60, .06), lh=(-1.0, 1.60, .06))
    table(F, 'SPECIAL', [(0, S), (.35, hurt), (.62, spit), (.80, spit), (1, S)], sub=2, action=.62)
    F.meta = {'raw': 'hellbug_hellbg', 'frames': [8, 8, 14, 6, 14, 12], 'strike': 9, 'limit': 13000, 'ramps': [['yellow', 'gray'], ['beige']]}
    return F
