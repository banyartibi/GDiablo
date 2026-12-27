"""The Catacombs' monsters (levels 5-8), sculpted and posed after the original's sprites."""
import numpy as np

import kit
from kit import SIDES, joints, lerp
from mob import Cells, beast, blob, crust, disc, gore, mouth, ribs, roll_over, sleeve, spikes, standard, trot
from monsters_cathedral import brute_flesh, brute_horns, brute_rig
from pose import breathe, fall, hit, put, table, walk
from sculpt import Fig, Part, fbm, stain, step

FIGURES = {}


def figure(fn):
    FIGURES[fn.__name__] = fn
    return fn


@figure
def acid():
    r, par = beast(hips=(.56, .20), chest=(.63, -.10), neck=(.64, -.24), head=(.66, -.36), shoulder=(.115, .57, -.14), elbow=(.185, .33, -.06), wrist=(.180, .050, -.17), hip=(.090, .52, .20), hock=(.150, .26, .37),
                   ankle=(.150, .045, .25), tail=((.56, .30), (.45, .42), (.36, .52)))
    F = Fig('acid', r, par, tris=8500, h=.0098)
    RD, LT, TAN, TL, DK = (.40, .115, .105), (.52, .20, .17), (.46, .41, .27), (.58, .53, .36), (.16, .07, .05)
    B = Part('body', 'skin', .40, tint=0)
    B.el('chest', (0, .565, -.10), (.110, .120, .150), RD, .04).el('hips', (0, .57, .06), (.075, .075, .13), RD, .04).el('hips', (0, .545, .20), (.092, .090, .090), RD, .035)
    B.rc('chest', (0, .665, -.16), (0, .655, .04), .034, .030, LT, .03).rc('hips', (0, .655, .04), (0, .585, .27), .030, .024, LT, .03)
    for i in range(6):
        z = -.21 + .046 * i
        for s in (-1, 1):
            B.chain('chest' if i < 4 else 'hips', [[s * .022, .670, z, .011], [s * (.092 - .003 * i), .625, z - .004, .011], [s * (.106 - .005 * i), .550, z - .014, .010], [s * .055, .468 + .010 * i, z - .024, .007]], TL, .010, tint=1)
    B.rc('neck', (0, .625, -.20), (0, .665, -.35), .060, .046, RD, .03).rc('neck', (0, .665, -.22), (0, .705, -.34), .030, .026, LT, .02)
    o = np.array([0, .675, -.37])
    B.el('head', o + [0, .010, .0], (.058, .052, .074), TAN, .025, tint=1).rc('head', o + [0, .000, -.04], o + [0, -.020, -.150], .042, .032, TL, .018, tint=1).el('head', o + [0, .038, -.035], (.050, .014, .034), TL, .010, tint=1)
    B.rc('jaw', o + [0, -.038, -.01], o + [0, -.072, -.115], .030, .022, TAN, .010, tint=1)
    for s in (-1, 1):
        S = 'L' if s < 0 else 'R'
        B.el('head', o + [s * .038, .012, -.068], (.014, .011, .014), DK, .004, op='-').el('head', o + [s * .035, .012, -.063], (.011, .009, .010), (.92, .88, .20), .001, tint=-1)
        for i in range(5):
            z = o[2] - .062 - .022 * i
            B.rc('head', (s * (.030 - .003 * i), o[1] - .020 - .003 * i, z), (s * (.029 - .003 * i), o[1] - .052 - .003 * i - .008 * (i == 3), z - .004), .0054, .001, (.86, .80, .62), .001, tint=-1)
        for i in range(4):
            z = o[2] - .058 - .020 * i
            B.rc('jaw', (s * (.022 - .003 * i), o[1] - .050 - .009 * i, z), (s * (.023 - .003 * i), o[1] - .020 - .009 * i, z - .008), .0050, .001, (.86, .80, .62), .001, tint=-1)
        a, b, c = r['upper_arm.' + S], r['forearm.' + S], r['hand.' + S]
        B.el('upper_arm.' + S, lerp(a, b, .12) + [s * .01, 0, 0], (.044, .066, .054), LT, .025).rc('upper_arm.' + S, a, b, .038, .024, RD, .02).rc('upper_arm.' + S, lerp(a, b, .3) + [s * .018, 0, 0], b, .016, .018, TAN, .010, tint=1)
        B.rc('forearm.' + S, b, c, .025, .018, TAN, .012, tint=1).el('forearm.' + S, lerp(b, c, .28) + [0, 0, .012], (.023, .060, .025), TL, .012, tint=1)
        B.chain('upper_arm.' + S, [[s * .140, .610, -.13, .018], [s * .170, .660, -.11, .010], [s * .178, .705, -.085, .002]], (.72, .68, .56), .008, tint=1)
        a, b, c = r['thigh.' + S], r['shin.' + S], r['foot.' + S]
        B.el('thigh.' + S, lerp(a, b, .25) + [s * .01, .01, -.04], (.042, .105, .076), RD, .03).rc('thigh.' + S, lerp(a, b, .4) + [0, 0, -.02], b, .036, .022, TAN, .02, tint=1).rc('shin.' + S, b, c, .021, .016, TAN, .010, tint=1)
        for pw, bn in ((r['hand.' + S], 'hand.'), (r['foot.' + S], 'foot.')):
            B.el(bn + S, pw + [0, -.013, -.022], (.028, .021, .040), TAN, .012, tint=1)
            for i in (-1, 0, 1):
                q = pw + [i * .019, -.024, -.050]
                B.rc(bn + S, q + [0, .006, .015], q + [i * .008, -.004, -.024], .0115, .0095, TAN, .006, tint=1).rc(bn + S, q + [i * .008, -.004, -.024], q + [i * .014, -.016, -.060], .0085, .001, DK, .002, tint=-1)
    B.chain(['hips', 'tail1', 'tail2'], [[0, .565, .24, .026], [0, .56, .30, .018], [0, .45, .42, .012], [0, .36, .52, .008]], RD, .012).rc('tail3', (0, .36, .52), (0, .33, .64), .008, .002, RD, .006)
    line = [[0, .690, -.30], [0, .690, -.17], [0, .680, .0], [0, .640, .16], [0, .585, .30]]
    spikes(B, [(b, r[b]) for b in ('neck', 'chest', 'hips')], line, 11, .062, .012, (.66, .62, .52), lean=.65, tint=1)
    B.paint = lambda v, n, c, a: stain(v, c, (.13, .035, .03), .50, .68, 15, amount=.6)
    F.bake(B)
    F.grade = (.88, .90)
    F.scale(1.06, poses=True)
    S = dict(at=(0, .55, .20), chest=(0, 2, 0), neck=(0, 0, 0), head=(0, -8, 0), jaw=(0, -4, 0), rh=(.21, .050, -.12), lh=(-.21, .050, -.26), rhp=(.7, .2, 1), lhp=(-.7, .2, 1), rhd=(.1, 0, -1), lhd=(-.1, 0, -1),
             rf=(.17, .045, .30), lf=(-.16, .045, .14), rfp=(.2, .2, 1), lfp=(-.2, .2, 1))
    stand = [(0, S), (.25, put(S, at_=(0, -.010, 0), tail1=(-10, 4, 0), tail2=(-12, 0, 0), head=(8, -8, 0))), (.5, put(S, at_=(0, -.016, 0), jaw=(0, -12, 0), head=(0, -4, 4))), (.75, put(S, at_=(0, -.008, 0), tail1=(10, -4, 0), tail2=(14, 0, 0), head=(-8, -6, 0)))]
    wind = put(S, at=(0, .52, .24), hips=(0, -2, 0), head=(0, 10, 0), jaw=(0, -26, 0), rh=(.20, .66, -.46), rhp=(.8, -.2, .5), rhd=(0, .3, -1))
    strike = put(S, at=(0, .52, .10), hips=(0, -4, 0), chest=(6, 4, 0), neck=(0, 8, 0), head=(0, 4, 0), jaw=(0, -34, 0), rh=(.10, .28, -.62), rhp=(.8, .2, .6), rhd=(0, -.4, -1), lh=(-.22, .050, -.22))
    hurt = put(S, at=(0, .58, .26), hips=(0, 26, 0), chest=(8, 16, 0), head=(-14, 20, 0), jaw=(0, -34, 0), rh=(.28, .52, -.16), lh=(-.26, .34, -.30))
    sink = [(0, S), (.14, hurt), (.40, put(S, at=(0, .30, .20), hips=(0, -4, 8), chest=(0, -10, 6), head=(10, -20, 10), rh=(.36, .06, -.22), lh=(-.36, .06, -.34), rf=(.30, .05, .34), lf=(-.30, .05, .20))),
            (.62, put(S, at=(0, .13, .18), hips=(0, -2, 10), chest=(0, -8, 8), neck=(0, -16, 0), head=(20, -6, 14), rh=(.46, .03, -.24), lh=(-.44, .03, -.36), rf=(.36, .03, .36), lf=(-.36, .03, .24))),
            (1, put(S, at=(0, -.10, .18), hips=(0, -2, 12), chest=(0, -4, 8), neck=(0, -16, 0), head=(20, -2, 14), rh=(.46, -.12, -.24), lh=(-.44, -.12, -.36), rf=(.36, -.12, .36), lf=(-.36, -.12, .24)))]
    standard(F, S, wind, strike, key=7.5 / 12, stand=stand, hurt=[(0, S), (.4, hurt), (1, S)], dead=sink)
    table(F, 'WALK', trot(S, .46, .10, .025, tail=12), sub=1, loop=True)
    spit = put(S, at=(0, .52, .12), hips=(0, -4, 0), neck=(0, -8, 0), head=(0, 8, 0), jaw=(0, -48, 0))
    table(F, 'SPECIAL', [(0, S), (.35, put(S, at=(0, .55, .26), neck=(0, 26, 0), head=(0, 6, 0), jaw=(0, -10, 0))), (.62, spit), (.78, spit), (1, S)], sub=2, action=.62)
    F.meta = {'raw': 'acid_acid', 'frames': [13, 8, 12, 8, 24, 12], 'strike': 8, 'pool': [.58, .56, .05], 'ramps': [['beige', 'red'], ['yellow', 'gray']]}
    return F


@figure
def overlord():
    r, par = brute_rig()
    F = Fig('overlord', r, par, tris=8500, h=.0145)
    B = brute_flesh((.44, .150, .145), (.58, .260, .205), (.50, .215, .205), (.22, .06, .055), eye=(1.0, .75, .2), tint=0)
    # folds of fat across the belly and the chest, lit on their upper edge
    for i in range(5):
        y = .66 + .068 * i
        w = .150 - .010 * abs(i - 2)
        B.chain('spine' if i > 1 else 'hips', [[w * np.sin(a), y - .020 * np.cos(a * 1.3) + .016, -.055 - (.238 - .010 * abs(i - 2)) * np.cos(a * .82), .020] for a in np.linspace(-.95, .95, 7)], (.60, .31, .20), .016)
    B.paint = lambda v, n, c, a: c * (1 - .26 * step(.035, 0, np.abs(fbm(v * 13 + 50) - .5))[:, None])
    F.bake(B, soft=.012).bake(brute_horns((.74, .69, .54)))
    F.grade = (.96, .90)
    F.scale(1.07)
    S = dict(at=(.0, .725, .02), hips=(-6, -2, 0), chest=(4, -4, 0), head=(4, 4, 0), rh=(.54, .78, -.08), rhp=(.7, .25, 1), lh=(-.56, .74, -.12), lhp=(-.7, .25, 1), rf=(.24, .107, .18), rfr=(-34, 0, 0), rfp=(.6, 0, -1), lf=(-.25, .107, -.16), lfr=(20, 0, 0), lfp=(-.5, 0, -1))
    wind = put(S, at=(.02, .74, .05), chest=(-14, 8, 8), spine=(-6, 2, 0), head=(12, 0, 0), rh=(.42, 1.66, .08), rhp=(1, .2, -.2), rhd=(-.2, .8, -.4), lh=(-.52, .80, -.20))
    strike = put(S, at=(-.02, .70, -.08), hips=(6, -14, 0), chest=(26, -12, 0), spine=(8, -6, 0), head=(-20, 16, 0), rh=(.06, .98, -.78), rhp=(.8, .2, .6), lh=(-.66, .98, .22), lhp=(-.4, .2, 1))
    hurt = put(S, at=(0, .73, .08), chest=(8, 14, 4), spine=(0, 6, 0), head=(-10, 20, 0), rh=(.70, .92, -.02), lh=(-.80, 1.14, -.08), lhp=(-.4, -.3, 1), jaw=(0, -18, 0))
    dead = fall(S, 'back', flat=.20, spread=.46, legs=.27)
    standard(F, S, put(wind, jaw=(0, -14, 0)), put(strike, jaw=(0, -22, 0)), key=7.5 / 15, after=put(strike, rh=(-.20, .76, -.66), chest=(34, -16, -2)), wk=dict(stride=.50, lift=.10, bob=.03, twist=8, swing=.10, wide=.20), hurt=[(0, S), (.4, hurt), (1, S)], dead=dead)
    back = put(S, chest=(20, 0, 0), spine=(8, 0, 0), head=(-22, 0, 0), rh=(.06, .92, -.52), rhp=(1, 0, .2))
    out = put(S, chest=(-24, 0, 0), spine=(-8, 0, 0), head=(26, 0, 0), rh=(.72, 1.20, -.20), rhp=(.3, -.6, 1), lh=(-.60, .92, -.30))
    table(F, 'SPECIAL', [(0, S), (.25, put(S, rh=(.82, .98, -.02), lh=(-.84, .96, -.04), rhp=(.2, -.5, 1), lhp=(-.2, -.5, 1))), (.48, back), (.70, out), (1, S)], sub=2, action=.62)
    F.meta = {'raw': 'fat_fat', 'frames': [8, 10, 15, 6, 16, 10], 'strike': 8, 'ramps': [['beige', 'red', 'orange']]}
    return F


@figure
def magma():
    r, par = joints(hip=.76, hw=.115, torso=.50, sh=.245, up=.30, fore=.29, knee=.42, kw=.14, ankle=.085, aw=.15, neck=.020, nz=-.065, spread=.42)
    F = Fig('magma', r, par, tris=9000, h=.0130)
    ROCK, LAVA, HOT = (.150, .140, .140), (.30, .040, .015), (.70, .19, .03)
    B = Part('lava', 'plain', .7, tint=1, glow=.5)
    kit.trunk(B, r, w=.150, d=.110, chest=.200, cd=.140, col=LAVA, lit=LAVA, muscle=.9, neck=.080, traps=1.0)
    kit.limbs(B, r, arm=.068, fore=.066, thigh=.098, calf=.074, col=LAVA, lit=LAVA, muscle=.8, ankle=.060, wrist=.054)
    for S, s in SIDES:
        g = r['grip.' + S]
        B.el('hand.' + S, lerp(r['hand.' + S], g, .75), (.052, .066, .062), LAVA, .03)
        f = r['foot.' + S]
        B.rc('foot.' + S, (f[0], .070, f[2] + .03), (f[0] * 1.03, .050, f[2] - .13), .064, .056, LAVA, .03)
    o = r['head'] + [0, .100, -.01]
    B.el('head', o, (.098, .110, .108), LAVA, .03).el('head', o + [0, -.060, -.050], (.066, .045, .062), LAVA, .03)
    B.paint = lambda v, n, c, a: c * (.55 + .8 * fbm(v * 9 + 4)[:, None]) + (np.array(HOT) - c) * step(.50, .68, fbm(v * 7 + 31))[:, None] * .8
    B.glowmap = lambda v: .10 + .60 * step(.52, .72, fbm(v * 7 + 31))
    F.bake(B)
    net = Cells([-.75, -.05, -.45], [.75, 1.75, .45], 560)
    K = crust(B, net, .026, ROCK, crack=.0062, tint=0, paint=lambda v, n, c, a: c * (.55 + .9 * step(-.2, .9, n[:, 1:2])))
    old = K.cut

    def cut(p, d):
        q = p - o                                    # two glowing slits and a mouth in the stone face
        face = q[..., 2] < -.04
        slit = np.maximum(np.abs(q[..., 1] - .012 - .25 * np.abs(q[..., 0])) - .012, np.abs(np.abs(q[..., 0]) - .040) - .026)
        m = np.maximum(np.abs(q[..., 1] + .060) - .010, np.abs(q[..., 0]) - .040)
        return np.maximum(old(p, d), np.where(face, -np.minimum(slit, m), -1.))
    K.cut = cut
    F.bake(K, soft=.012)
    S = dict(at=(0, .745, .02), hips=(0, -4, 0), spine=(0, -6, 0), chest=(0, -8, 0), neck=(0, -4, 0), head=(0, 6, 0), rh=(.52, .68, -.08), rhp=(1, .1, .8), lh=(-.54, .72, -.04), lhp=(-1, .1, .8),
             rf=(.18, .085, .06), rfr=(-20, 0, 0), rfp=(.4, 0, -1), lf=(-.18, .085, -.04), lfr=(20, 0, 0), lfp=(-.4, 0, -1))
    wind = put(S, at=(0, .73, .05), hips=(-6, -4, 0), chest=(-24, -4, 0), head=(26, 4, 0), rh=(.46, .72, .34), rhp=(.7, .3, 1), lh=(-.34, .82, -.40))
    strike = put(S, at=(0, .70, -.06), hips=(10, -16, 0), spine=(8, -10, 0), chest=(30, -8, 0), head=(-34, 22, 0), rh=(-.02, 1.02, -.80), rhp=(1, .1, .3), lh=(-.56, .96, .28), lhp=(-.5, .2, 1))
    hurt = put(S, at=(0, .74, .10), spine=(0, 8, 0), chest=(4, 14, 0), head=(-4, 18, 0), rh=(.60, 1.18, -.12), rhp=(.4, -1, .3), lh=(-.52, 1.32, -.10), lhp=(-.6, -1, .3))
    standard(F, S, wind, strike, key=3.5 / 14, hold=.5, after=put(strike, rh=(-.16, .72, -.66)), wk=dict(stride=.44, lift=.07, bob=.02, twist=8, swing=.09, foot=1.3, wide=.17), hurt=[(0, S), (.4, hurt), (1, S)],
             dead=[(0, hurt), (.22, put(S, at=(0, .60, .06), chest=(0, 20, 0))), (.5, put(S, at=(0, .26, .10), hips=(0, 20, 0), chest=(0, -30, 10), head=(20, -20, 0), rh=(.60, .10, -.20), lh=(-.60, .10, -.10), rf=(.26, .085, -.26), lf=(-.28, .085, -.24)))]
             + [(t, put(S, at=(0, .15, .10), hips=(0, -10, 0), spine=(0, -30, 0), chest=(0, -44, 6), head=(30, -14, 10), rh=(.52, .07, -.52), lh=(-.58, .07, -.34), rf=(.34, .085, -.20), lf=(-.36, .085, -.16))) for t in (.72, 1)])
    throw0 = put(S, at=(0, .75, .08), chest=(-26, 12, 0), head=(26, -4, 0), rh=(.44, 1.46, .26), rhp=(1, .1, 0), rhd=(0, 1, .2), lh=(-.40, .96, -.44))
    throw1 = put(S, at=(0, .72, -.06), hips=(8, -8, 0), chest=(26, -8, 0), head=(-26, 12, 0), rh=(.18, 1.44, -.56), rhp=(1, .1, .2), rhd=(0, .5, -1), lh=(-.56, .86, .22))
    table(F, 'SPECIAL', [(0, S), (.18, put(S, rh=(.50, 1.22, -.20), rhp=(1, -.6, .4), rhd=(0, 1, 0))), (.40, throw0), (.55, throw0), (.70, throw1), (.82, put(strike, rh=(-.10, .66, -.62))), (1, S)], sub=2, action=.70)
    F.meta = {'raw': 'magma_magma', 'frames': [8, 10, 14, 7, 18, 18], 'strike': 4, 'ramps': [['gray'], ['red', 'orange', 'beige']]}
    return F


@figure
def horned():
    r, par = joints(hip=.78, hw=.135, torso=.58, sh=.290, up=.34, fore=.32, knee=.50, kw=.175, ankle=.240, aw=.180, neck=-.020, nz=-.22, spread=.40)
    for S, s in SIDES:
        r['shin.' + S] = np.array([s * .175, .490, -.10])
        r['foot.' + S] = np.array([s * .185, .230, .115])
    F = Fig('horned', r, par, tris=9000, h=.0150)
    RD, LT, GR, DK = (.36, .135, .130), (.45, .20, .18), (.34, .32, .20), (.16, .06, .05)
    B = Part('body', 'skin', .55, tint=0)
    kit.trunk(B, r, w=.190, d=.150, chest=.255, cd=.195, col=RD, lit=LT, muscle=1.0, neck=.110, traps=1.2, belly=.02)
    B.el('chest', (0, 1.34, .08), (.24, .13, .13), RD, .08).rc('neck', (0, 1.30, -.06), r['head'] + [0, .05, .02], .135, .100, RD, .06)
    kit.limbs(B, r, arm=.092, fore=.082, thigh=.130, calf=.090, col=RD, lit=LT, muscle=1.0, ankle=.074, wrist=.060)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.85, (.42, .34, .22), 'fist')
        h = np.array([s * .185, .0, .045])
        F.hoof['foot.' + S] = h
        c = r['foot.' + S]
        B.rc('foot.' + S, c, h + [0, .075, .010], .072, .070, RD, .03).el('foot.' + S, h + [0, .060, -.010], (.070, .044, .070), RD, .02)
        a, b = r['thigh.' + S], r['shin.' + S]
        B.el('thigh.' + S, lerp(a, b, .4) + [s * .02, 0, -.02], (.125, .17, .130), LT, .05).el('shin.' + S, c + [0, .02, .030], (.052, .065, .050), RD, .03)
    o = r['head'] + [0, .060, -.03]
    B.el('head', o, (.098, .100, .118), GR, .04).rc('head', o + [0, -.015, -.06], o + [0, -.050, -.150], .076, .058, GR, .03).el('head', o + [0, .042, -.075], (.080, .020, .036), LT, .016)
    B.rc('head', o + [0, -.080, -.02], o + [0, -.105, -.130], .052, .040, GR, .014).el('head', o + [0, -.082, -.140], (.056, .012, .052), (.16, .03, .03), .005, op='-')
    for s in (-1, 1):
        B.el('head', o + [s * .056, .014, -.108], (.018, .012, .016), DK, .005, op='-').el('head', o + [s * .053, .014, -.100], (.014, .010, .011), (1.0, .35, .10), .001, tint=-1)
        B.el('head', o + [s * .024, -.040, -.205], (.010, .008, .010), DK, .003, op='-').chain('head', [[s * .090, o[1] + .02, o[2] + .02, .026], [s * .135, o[1] + .035, o[2] + .05, .017], [s * .165, o[1] + .060, o[2] + .08, .003]], RD, .012)
        for i in range(4):
            z = o[2] - .100 - .024 * i
            B.rc('head', (s * (.050 - .006 * i), o[1] - .072, z), (s * (.050 - .006 * i), o[1] - .098, z - .004), .008, .002, (.84, .80, .66), .001, tint=-1)

    def hide(v, n, c, a):
        # warts and green mould on red hide
        m = step(.50, .60, fbm(v * 5.5 + 13))[:, None]
        w = step(.60, .74, fbm(v * 27 + 2))[:, None]
        c = c * (1 - m * .85) + np.array(GR) * (.55 + .8 * fbm(v * 22)[:, None]) * m * .85
        return c * (1 - .45 * step(.04, 0, np.abs(fbm(v * 11 + 50) - .5))[:, None]) * (1 + .5 * w)
    B.paint = hide

    def lumps(p, d):
        return d - .016 * step(.52, .75, fbm(p * 15 + 3)) + .006
    B.cut = lumps
    F.bake(B, soft=.012)
    H = Part('horn', 'bone', .30, res=.8)
    H.chain('head', [[0, o[1] + .055, o[2] - .120, .048], [0, o[1] + .100, o[2] - .230, .040], [0, o[1] + .185, o[2] - .330, .029], [0, o[1] + .300, o[2] - .400, .017], [0, o[1] + .400, o[2] - .440, .003]], (.80, .75, .66), .012)
    for S, s in SIDES:
        h = F.hoof['foot.' + S]
        for x in (-.034, .034):
            H.rc('foot.' + S, h + [x, .055, -.035], h + [x * 1.15, .022, -.085], .036, .030, (.66, .60, .46), .004)
    H.paint = lambda v, n, c, a: c * (1 - .5 * step(o[2] - .24, o[2] - .12, v[:, 2:3]) * (v[:, 1:2] > .8) * (.5 + .5 * np.sin(v[:, 2:3] * 260)))
    F.bake(H)
    F.scale(1.13, poses=True)
    S = dict(at=(0, .72, .05), hips=(0, -4, 0), spine=(0, -2, 0), chest=(0, -4, 0), neck=(0, 0, 0), head=(0, 0, 0), rh=(.56, .64, -.04), rhp=(1, .1, .7), lh=(-.56, .64, -.04), lhp=(-1, .1, .7),
             rf=(.23, .230, .19), rfr=(-12, 0, 0), rfp=(.3, .1, -1), lf=(-.23, .230, .06), lfr=(12, 0, 0), lfp=(-.3, .1, -1))
    wind = put(S, at=(0, .66, .10), hips=(0, -14, 0), spine=(0, -10, 0), chest=(0, -6, 0), head=(0, 26, 0), rh=(.66, .76, .06), lh=(-.66, .76, .06), rf=(.23, .230, -.06), lf=(-.23, .230, .24))
    strike = put(S, at=(0, .60, -.26), hips=(0, -44, 0), spine=(0, -14, 0), chest=(0, -10, 0), head=(0, 44, 0), rh=(.52, .44, -.40), lh=(-.52, .44, -.40), rf=(.23, .230, -.14), lf=(-.23, .230, .36), lfr=(12, -30, 0))
    hurt = put(S, at=(0, .76, .10), hips=(0, 4, 0), spine=(0, 8, 0), chest=(6, 12, 0), head=(0, 36, 0), rh=(.70, 1.16, .06), rhp=(.3, -1, .5), lh=(-.64, 1.56, -.06), lhp=(-.6, -1, .1))
    standard(F, S, wind, strike, key=6.5 / 14, after=put(strike, head=(0, 70, 0), chest=(0, 4, 0)), wk=dict(stride=.50, lift=.10, bob=.03, twist=9, swing=.12, foot=0, wide=.21), hurt=[(0, S), (.4, hurt), (1, S)], dead=fall(S, 'back', flat=.24, spread=.56, legs=.24))
    run = put(S, at=(0, .66, .0), hips=(0, -26, 0), spine=(0, -14, 0), chest=(0, -10, 0), head=(0, 16, 0), rh=(.50, .60, -.30), lh=(-.50, .60, -.30))
    table(F, 'CHARGE', walk(run, stride=.95, lift=.20, bob=.05, twist=12, swing=.20, foot=0, wide=.20), sub=1, loop=True)
    F.meta = {'raw': 'rhino_rhino', 'frames': [8, 8, 14, 6, 16, 6], 'strike': 7, 'limit': 9500, 'ramps': [['beige', 'yellow']]}
    return F


@figure
def gargoyle():
    r, par = joints(hip=1.00, hw=.080, torso=.42, sh=.185, up=.24, fore=.23, knee=.68, kw=.11, ankle=.36, aw=.115, neck=.020, nz=-.085, spread=.45,
                    extra={'wing.L': ('chest', (-.075, 1.40, .105)), 'wing2.L': ('wing.L', (-.43, 1.72, .19)), 'tail1': ('hips', (0, .97, .10)), 'tail2': ('tail1', (0, .70, .28)), 'tail3': ('tail2', (0, .56, .50))})
    F = Fig('gargoyle', r, par, tris=9000, h=.0115)
    BD, LT, WG, DK = (.44, .165, .075), (.56, .25, .13), (.36, .125, .055), (.18, .06, .03)
    B = Part('body', 'skin', .5, tint=0)
    kit.trunk(B, r, w=.105, d=.080, chest=.155, cd=.110, col=BD, lit=LT, muscle=1.0, neck=.055, traps=1.0)
    ribs(B, r, .146, .106, LT, n=5, rad=.010, k=.014)
    kit.limbs(B, r, arm=.050, fore=.042, thigh=.078, calf=.050, col=BD, lit=LT, muscle=1.0, ankle=.032, wrist=.028)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.25, BD, 'claw', claw=.8, claw_col=(.16, .12, .10))
        f = r['foot.' + S]
        B.rc('foot.' + S, f, f + [0, -.060, -.045], .034, .034, BD, .02)
        for i in (-1, 0, 1):
            q = f + [i * .024, -.070, -.060]
            B.rc('foot.' + S, q + [0, .01, .015], q + [i * .014, -.040, -.050], .017, .013, BD, .008).rc('foot.' + S, q + [i * .014, -.040, -.050], q + [i * .018, -.085, -.060], .012, .001, (.16, .12, .10), .002, tint=-1)
        B.rc('foot.' + S, f + [0, -.03, .01], f + [0, -.065, .060], .018, .003, BD, .008)
    o = r['head'] + [0, .060, -.015]
    B.el('head', o, (.066, .066, .086), BD, .025).rc('head', o + [0, -.010, -.05], o + [0, -.040, -.120], .046, .032, BD, .02).el('head', o + [0, .026, -.060], (.056, .014, .028), LT, .012)
    B.el('head', o + [0, -.046, -.104], (.032, .010, .040), (.14, .02, .015), .003, op='-').rc('head', o + [0, -.060, -.04], o + [0, -.076, -.100], .030, .022, BD, .010)
    for s in (-1, 1):
        B.el('head', o + [s * .036, .004, -.080], (.013, .008, .011), DK, .004, op='-').el('head', o + [s * .034, .004, -.075], (.010, .0070, .008), (1.0, .78, .22), .001, tint=-1)
        B.chain('head', [[s * .050, o[1] + .03, o[2] + .02, .020], [s * .078, o[1] + .080, o[2] + .055, .013], [s * .090, o[1] + .130, o[2] + .10, .002]], LT, .010)
        for i in range(3):
            z = o[2] - .085 - .020 * i
            B.rc('head', (s * (.026 - .004 * i), o[1] - .036, z), (s * (.026 - .004 * i), o[1] - .058, z), .0050, .001, (.84, .78, .62), .001, tint=-1)
    B.chain(['hips', 'tail1', 'tail2'], [[0, 1.00, .06, .050], [0, .97, .10, .040], [0, .70, .28, .026], [0, .56, .50, .018]], BD, .02).rc('tail3', (0, .56, .50), (0, .66, .74), .018, .008, BD, .01)
    B.rc('tail3', (0, .66, .74), (0, .74, .80), .020, .002, LT, .008)
    B.paint = lambda v, n, c, a: stain(v, c * (1 - .30 * step(.03, 0, np.abs(fbm(v * 17 + 50) - .5))[:, None]), (.15, .05, .03), .54, .70, 10, amount=.5)
    F.bake(B)
    for S, s in SIDES:
        kit.wing(F, S, ('wing.', 'wing2.'), {'root': (.075, 1.40, .105), 'elbow': (.25, 1.60, .16), 'wrist': (.43, 1.76, .19), 'tips': [(1.08, 1.50, .28), (.98, 1.14, .31), (.74, .92, .29)], 'heel': (.10, 1.06, .14)},
                 WG, thick=.007, tint=0, arm_col=LT, arm_r=.019, sag=.055, cols=7)
    S = dict(at=(0, .95, .02), hips=(0, -34, 0), chest=(0, 6, 0), neck=(0, 10, 0), head=(0, 18, 0), rh=(.33, 1.00, -.30), lh=(-.33, 1.00, -.30), rhp=(1, -.1, .6), lhp=(-1, -.1, .6),
             rf=(.12, .52, .22), lf=(-.13, .42, .08), rfp=(.4, 0, -1), lfp=(-.4, 0, -1), rfr=(0, -34, 0), lfr=(0, -30, 0), tail1=(0, 10, 0), tail2=(0, 24, 0), tail3=(0, 20, 0))

    def flap(p, a, b, dy=0.0):
        y = 42 * step(10, 40, a)                 # held up, they are swept back and seen edge-on from the front
        return put(p, at_=(0, dy, 0), **{'wing__R': (-.7 * y, .9 * y, a), 'wing__L': (.7 * y, .9 * y, -a), 'wing2__R': (0, 0, b), 'wing2__L': (0, 0, -b)})
    beat = [(0, 34, 8, -.03), (.17, 40, 12, -.055), (.33, 22, 30, -.03), (.5, -22, 26, .05), (.67, -50, 2, .07), (.83, -12, -22, .02)]
    table(F, 'STAND', [(t, flap(S, a, b, y)) for t, a, b, y in beat], sub=2, loop=True, length=.95)
    fly = put(S, hips=(0, -56, 0), head=(0, 36, 0), rf=(.12, .62, .36), lf=(-.13, .58, .30), tail1=(0, -6, 0))
    table(F, 'WALK', [(t, flap(fly, a, b, y)) for t, a, b, y in beat], sub=2, loop=True)
    wind = put(S, at=(0, 1.02, .10), hips=(0, -24, 0), chest=(-20, 10, 0), head=(20, 16, 0), rh=(.52, 1.46, -.04), rhp=(1, -.2, .5), lh=(-.30, 1.0, -.42))
    strike = put(S, at=(0, .62, -.34), hips=(0, -62, 0), chest=(16, -4, 0), neck=(0, 24, 0), head=(-10, 30, 0), rh=(.10, .56, -.92), rhp=(1, .1, .2), lh=(-.24, .54, -.86), lhp=(-1, .1, .2), rf=(.14, .44, .10), lf=(-.14, .42, .06), tail1=(0, -20, 0), tail2=(0, 10, 0))
    hurt = put(S, at=(0, .98, .14), hips=(0, -4, 0), chest=(0, 16, 0), head=(0, 28, 0), rh=(.44, 1.26, -.10), lh=(-.44, 1.24, -.10))
    table(F, 'ATTACK', [(0, flap(S, 34, 8)), (.24, flap(wind, 44, 20)), (.36, flap(wind, 46, 24)), (6.5 / 14, flap(strike, 4, 10)), (.66, flap(strike, -20, 6)), (.84, flap(put(S, at=(0, .86, -.08)), 30, 20)), (1, flap(S, 34, 8))], sub=2, action=6.5 / 14)
    table(F, 'GOTHIT', [(0, flap(S, 34, 8)), (.4, flap(hurt, 52, 28)), (1, flap(S, 34, 8))], sub=2)
    lie = put(S, at=(0, .14, .04), lie=(16, 80, 10), hips=(0, 0, 0), chest=(0, 4, 0), head=(20, 6, 0), rh=(.42, .34, .06), lh=(-.40, .20, .06), rf=(.18, -.42, .02), lf=(-.12, -.40, .02), tail1=(20, 60, 0), tail2=(20, 10, 0), tail3=(20, 0, 0))
    table(F, 'DEATH', [(0, flap(put(S, lie=(0, 0, 0)), 34, 8)), (.14, flap(put(hurt, lie=(0, 0, 0)), 52, 28)), (.38, flap(put(S, at=(0, .62, .06), lie=(8, 44, 8)), 60, 30)), (.58, flap(lie, 6, -6)), (.68, flap(put(lie, at=(0, .18, .04)), 16, 4)), (.8, flap(lie, -4, -8)), (1, flap(lie, -4, -8))], sub=2)
    crouch = put(S, at=(0, .36, .10), hips=(0, -16, 0), chest=(0, -4, 0), neck=(0, 6, 0), head=(0, 16, 0), rh=(.20, .16, -.36), lh=(-.20, .16, -.36), rhp=(1, .3, .3), lhp=(-1, .3, .3), rf=(.20, .16, .10), lf=(-.20, .16, .10), rfp=(.6, .2, -1), lfp=(-.6, .2, -1),
                 rfr=(-20, 6, 0), lfr=(20, 6, 0), tail1=(0, 34, 0), tail2=(24, 26, 0), tail3=(30, 0, 0))
    up = put(S, at=(0, .80, .06), hips=(0, -10, 0), rf=(.17, .16, .08), lf=(-.17, .16, -.04), rfr=(-16, 0, 0), lfr=(16, 0, 0), rh=(.34, .84, -.10), lh=(-.34, .84, -.10))
    table(F, 'SPECIAL', [(0, flap(crouch, 32, 16)), (.25, flap(put(crouch, at=(0, .56, .08)), 50, 14)), (.45, flap(up, 56, 10)), (.62, flap(up, 40, 16)), (.8, flap(put(S, at=(0, .92, .04)), 30, 10)), (1, flap(S, 34, 8))], sub=2)
    F.grade = (1.0, .86)
    F.meta = {'raw': 'gargoyle_gargo', 'frames': [14, 14, 14, 10, 18, 14], 'strike': 7, 'hover': .3, 'limit': 11000, 'ramps': [['orange', 'beige', 'red']]}
    return F


@figure
def counselor():
    r, par = joints(hip=.88, hw=.070, torso=.44, sh=.150, up=.235, fore=.22, knee=.48, kw=.080, ankle=.075, aw=.085, neck=.050, nz=-.02, spread=.35)
    F = Fig('counselor', r, par, tris=9000, h=.0110)
    RB, RL, GD, GL, SK = (.52, .085, .085), (.62, .13, .12), (.55, .47, .27), (.72, .64, .42), (.66, .50, .44)
    B = Part('head', 'skin', .5, tint=2)
    kit.head(B, r, .98, SK, eye=(.95, .75, .45), jaw=.86, nose=1.15, brow=1.35, age=1.0, lips=(.40, .22, .20), white=(.30, .10, .06))
    B.rc('neck', r['neck'] + [0, -.04, .01], r['head'] + [0, .03, .0], .046, .040, SK, .02)
    o = r['head'] + [0, .103, 0]
    B.paint = kit.face_paint(r, .98, (.30, .26, .24), stubble=.25)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.0, SK, 'fist' if S == 'R' else 'open')
    F.bake(B)
    T = Part('robe', 'cloth', .62, tint=0)
    kit.trunk(T, r, w=.118, d=.086, chest=.140, cd=.098, col=RB, lit=RB, muscle=0, neck=.055, traps=.6)
    T.cut = lambda p, d: np.maximum.reduce([d - .012 + .004 * np.sin(p[..., 1] * 60 + 7 * p[..., 0]), p[..., 1] - 1.40, .84 - p[..., 1]])
    F.bake(T)
    pl = kit.pleats(21, .0045, 1.0, .5, wave=.25)
    K = kit.skirt(r, 'skirt', 'cloth', RB, .92, .015, .118, .160, .090, .130, z=.0, thick=.024, tint=0, fold=pl, rough=.62)
    F.bake(K)
    for S, s in SIDES:
        F.bake(sleeve(r, S, RB, .058, .088, 1.90, tint=0, rough=.62, drop=.09))
    F.bake(kit.belt(r, .925, .132, .100, (.12, .08, .07), .024, GL))
    C = Part('collar', 'metal', .36, .55, tint=1)          # the gilded yoke with its spikes
    C.el('chest', (0, 1.335, .005), (.150, .060, .110), GD, .02).el('chest', (0, 1.27, -.085), (.075, .085, .035), GD, .02).el('chest', (0, 1.28, -.120), (.030, .034, .014), (.60, .10, .08), .004, tint=-1)
    for s in (-1, 1):
        for i, (x, y, z, dx, dy, dz) in enumerate(((.115, 1.355, -.045, .115, .035, -.050), (.135, 1.360, .005, .145, .070, .0), (.110, 1.370, .060, .110, .110, .040), (.070, 1.365, .095, .055, .130, .060))):
            C.chain('chest', [[s * x, y, z, .026], [s * (x + dx * .6), y + dy * .35, z + dz * .6, .017], [s * (x + dx), y + dy, z + dz, .002]], GL, .010)
    for i in range(5):
        C.rc('chest', ((i - 2) * .034, 1.20 - .018 * (2 - abs(i - 2)), -.108), ((i - 2) * .040, 1.13 - .03 * (2 - abs(i - 2)), -.112), .011, .002, GL, .006)
    F.bake(C)
    H = Part('crest', 'bone', .4, tint=3)                   # two pale flares, like flames, behind the bald head
    for s in (-1, 1):
        for x, y, ln, ou, rad in ((.066, -.02, .190, .120, .034), (.060, .04, .220, .075, .032), (.030, .08, .170, .025, .024)):
            H.chain('head', [[s * x, o[1] + y, o[2] + .045, rad], [s * (x + ou * .8), o[1] + y + ln * .5, o[2] + .060, rad * .8], [s * (x + ou * .75), o[1] + y + ln, o[2] + .045, .002]], (.70, .50, .46), .012)
    H.el('head', o + [0, .0, .062], (.074, .085, .040), (.62, .42, .36), .02)
    F.bake(H)
    g = r['grip.R']
    F.bake(Part('staff', 'wood', .45, res=.75).rc('hand.R', g + [0, 0, .86], g + [0, 0, -.72], .0125, .014, (.20, .17, .15), .004))
    top = g + np.array([0, 0, -.88])
    P = Part('claw', 'metal', .35, .6, res=.7)
    P.rc('hand.R', g + [0, 0, -.70], g + [0, 0, -.78], .018, .026, GD, .008)
    for i in range(4):
        q = np.array([np.cos(i * np.pi / 2 + .78), np.sin(i * np.pi / 2 + .78), 0])
        P.chain('hand.R', [[*(g + [0, 0, -.76] + q * .015), .013], [*(g + [0, 0, -.83] + q * .088), .013], [*(top + q * .078 + [0, 0, -.035]), .003]], GL, .006)
        P.chain('hand.R', [[*(g + [0, 0, -.72] + q * .015), .010], [*(g + [0, 0, -.69] + q * .062), .009], [*(g + [0, 0, -.73] + q * .085), .002]], GL, .006)
    F.bake(P)
    F.bake(Part('orb', 'plain', .15, glow=1.4, res=.7).el('hand.R', top, (.062, .062, .062), (1.0, .26, .22), .002), ao=False)
    F.grade = (1.02, .95)
    up = (.04, 1, -.02)
    S = dict(at=(0, .884, 0), hips=(0, 0, 0), chest=(0, 0, 0), head=(0, 0, 0), rg=(.22, .87, -.30), rhp=(1, -.2, .6), rhd=up, lh=(-.22, .74, -.10), lhp=(-1, 0, .9), rf=(.085, .075, .03), lf=(-.085, .075, -.02), rfr=(-10, 0, 0), lfr=(10, 0, 0))
    wind = put(S, chest=(-10, 4, 0), head=(12, 0, 0), rg=(.24, 1.02, -.18), rhd=(-.62, .72, .22), lh=(-.34, .86, -.22))
    strike = put(S, at=(0, .855, -.03), chest=(14, -6, 0), head=(-14, 4, 0), rg=(.10, 1.02, -.36), rhd=(-.22, -.05, -1), rhp=(1, 0, .6), lh=(-.30, 1.04, -.20))
    hurt = put(S, at=(0, .86, .06), chest=(6, 10, 0), head=(-6, 14, 0), rg=(.26, .96, -.22), rhd=(.10, 1, .22), lh=(-.46, 1.02, -.12), lhp=(-.5, -.6, .8))
    glide = [(i / 4, put(S, at_=(0, .008 * (i % 2), 0), hips=(0, -4, 0), rhd=(.04, 1, .06))) for i in range(4)]
    down = put(S, at=(0, .62, .04), hips=(0, -6, 0), chest=(0, -16, 6), head=(0, -10, 0), rg=(.26, .70, -.24), rhd=(.4, .9, -.1), lh=(-.30, .40, -.16), rf=(.09, .075, .12), lf=(-.09, .075, .10))
    lie = put(S, at=(.02, .10, -.10), lie=(14, -84, 0), hips=(0, 0, 0), chest=(0, -6, 4), head=(24, 6, 0), rg=(.30, .30, -.02), rhd=(.5, .85, .1), lh=(-.34, .42, .0), rf=(.10, -.68, .02), lf=(-.08, -.70, .02))
    table(F, 'STAND', breathe(S), sub=4, loop=True, length=3.2)
    table(F, 'WALK', glide, sub=2, loop=True)
    k = 7.5 / 20
    table(F, 'ATTACK', [(0, S), (k * .55, wind), (k * .75, wind), (k, strike), (.62, strike), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    table(F, 'DEATH', [(0, hurt), (.30, down), (.55, put(down, at=(0, .36, -.02), lie=(6, -46, 0))), (.78, lie), (1, lie)], sub=2)
    F.meta = {'raw': 'mage_mage', 'frames': [12, 1, 20, 8, 28, 20], 'strike': 8, 'ramps': [['red'], ['yellow', 'orange'], ['beige'], ['beige']]}
    return F
