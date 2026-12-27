"""Hellfire's Crypt (levels 21-24), Na-Krul and the Satyr Lord, after the original's sprites."""
import numpy as np

import kit
from kit import SIDES, joints, lerp
from mob import Line, flap, gore, limb, lizard_head, mouth, ribs, rise, sleeve, standard
from monsters_cathedral import GOAT_FEET, bone_body, goat_body, goat_rig, skeleton_rig
from monsters_hive import cyc, flayed, rig
from pose import breathe, fall, put, table, walk
from sculpt import Fig, Part, fbm, stain, step

FIGURES = {}


def figure(fn):
    FIGURES[fn.__name__] = fn
    return fn


def digi(F, B, r, knee, hock, toe, thigh, calf, col, lit, claw, size=1.0, tint=0):
    """Legs that stand on their toes: knee forward, hock back. knee, hock = (out, height, back); toe = (out, back)."""
    for S, s in SIDES:
        r['shin.' + S][:] = (s * knee[0], knee[1], knee[2])
        r['foot.' + S][:] = (s * hock[0], hock[1], hock[2])
        a, b, c, h = r['thigh.' + S], r['shin.' + S], r['foot.' + S], np.array([s * toe[0], 0, toe[1]])
        F.hoof['foot.' + S] = h
        B.el('thigh.' + S, lerp(a, b, .38) + [0, 0, .02], (thigh * 1.02, np.linalg.norm(b - a) * .50, thigh * 1.15), col, .05, tint=tint).rc('thigh.' + S, a, b, thigh * .95, calf * 1.05, col, .05, tint=tint)
        B.rc('shin.' + S, b, c, calf, calf * .56, col, .03, tint=tint).el('shin.' + S, lerp(b, c, .32) + [0, 0, calf * .35], (calf * .85, calf * 1.5, calf * .85), col, .03, tint=tint).el('shin.' + S, b + [0, 0, -calf * .3], (calf * .8, calf * .9, calf * .7), lit, .02, tint=tint)
        k = .040 * size
        B.rc('foot.' + S, c, h + [0, k * 1.3, k * .6], calf * .56, k * 1.15, col, .02, tint=tint)
        for i in (-1, 0, 1):
            q = h + np.array([i * k * 1.5, k * .72, -k * (2.0 - .4 * abs(i))])
            B.rc('foot.' + S, h + [0, k * 1.2, k * .4], q, k * .95, k * .68, col, .012, tint=tint).rc('foot.' + S, q, q + [i * k * .45, -k * .45, -k * 1.7], k * .62, .002, claw, .004, tint=-1)
    return B


@figure
def satyr_lord():
    r, par = goat_rig(extra={'wing.L': ('chest', (-.09, 1.18, .10)), 'wing2.L': ('wing.L', (-.62, 1.84, .24))})
    F = Fig('satyr_lord', r, par, tris=10500, h=.0135)
    goat_body(F, r, ((.50, .235, .225), (.62, .39, .34), (.105, .105, .110), (.05, .05, .055), (.08, .075, .08)), patch=(.40, .10, .09), nose=(.14, .11, .11), horn=(.62, .44, .38))
    BG = Part('loin', 'metal', .42, .55, tint=2)
    BG.el('hips', (0, .755, -.110), (.075, .060, .030), (.50, .44, .26), .02).el('hips', (0, .690, -.112), (.040, .050, .024), (.46, .40, .24), .02)
    for s in (-1, 1):
        BG.chain('hips', [[0, .765, -.125, .022], [s * .10, .790, -.095, .020], [s * .152, .800, 0, .018], [s * .10, .790, .105, .018], [0, .780, .125, .018]], (.50, .44, .26), .01)
    F.bake(BG)
    for S, s in SIDES:
        a, b = r['forearm.' + S], r['hand.' + S]
        F.bake(Part('band', 'metal', .42, .55, tint=2, res=.8).rc('forearm.' + S, lerp(a, b, .62), lerp(a, b, .92), .058, .054, (.50, .44, .26), .004))
        kit.wing(F, S, ('wing.', 'wing2.'), {'root': (.09, 1.18, .10), 'elbow': (.32, 1.52, .20), 'wrist': (.62, 1.84, .24), 'tips': [(.93, 1.98, .36), (.92, 1.56, .42), (.62, 1.26, .40)], 'heel': (.10, .98, .18)},
                 (.075, .080, .115), thick=.007, tint=3, arm_col=(.13, .13, .15), arm_r=.024, sag=.10, cols=7)
    g = r['grip.R']
    F.bake(Part('pole', 'wood', .5, res=.75).rc('hand.R', g + [0, 0, .62], g + [0, 0, -.86], .0145, .0145, (.42, .30, .19), .004))
    E = Part('collar', 'metal', .35, .6, res=.7).rc('hand.R', g + [0, 0, -.80], g + [0, 0, -.90], .026, .022, (.30, .30, .33), .004)
    F.bake(E)
    ST = (.36, .37, .41)
    F.blade('hand.R', [(.86, .028, 1), (.95, .035, .8), (1.18, 0, 0), (.95, -.035, .8), (.86, -.028, 1)], g, (90, 0, 0), .010, ST)
    for m in (1, -1):
        F.blade('hand.R', [(.84, m * .010, 1), (.92, m * .010, 1), (.95, m * .13, .8), (.90, m * .25, .5), (.78, m * .36, 0), (.84, m * .24, 0), (.86, m * .13, .3)][::m], g, (90, 0, 0), .010, ST)
    F.scale(1.15, poses=True)
    F.grade = (1.0, .95)
    S = dict(at=(0, .715, .06), hips=(0, -2, 0), chest=(0, -4, 0), neck=(0, 6, 0), head=(0, 2, 0), rg=(.40, .80, -.20), rhp=(1, .1, .7), rhd=(.30, .80, -.62), lh=(-.40, .72, -.12), lhp=(-1, .1, .7), **GOAT_FEET)
    wind = put(S, at=(0, .72, .10), hips=(-6, 0, 0), chest=(-22, 4, 0), head=(20, 0, 0), rg=(.36, 1.24, -.02), rhp=(1, .1, .1), rhd=(.35, .93, .10), lh=(-.20, .98, -.36))
    strike = put(S, at=(0, .69, .0), hips=(6, -8, 0), chest=(22, -14, 0), head=(-24, 14, 0), rg=(.10, .86, -.50), rhp=(1, .1, .3), rhd=(.62, -.42, -.70), lh=(-.34, .86, -.30))
    hurt = put(S, at=(0, .72, .14), chest=(0, 16, 0), head=(0, 18, 0), rg=(.52, 1.10, -.10), rhd=(-.05, .98, .20), lh=(-.50, 1.06, -.06), lhp=(-.5, -.6, .8))
    W = dict(back=10, lean=0)
    table(F, 'STAND', [(0, flap(S, 0, 0, **W)), (.5, flap(put(S, at_=(0, -.012, 0), chest_=(0, 2, 0)), -6, 6, **W))], sub=4, loop=True, length=2.8)
    table(F, 'WALK', [(t, flap(p, -3 + 6 * np.sin(2 * np.pi * t), 4 + 6 * np.sin(2 * np.pi * t - .8), **W)) for t, p in walk(S, stride=.64, lift=.11, bob=.03, swing=.08, foot=0, wide=.16)], sub=1, loop=True)
    k = 7.5 / 14
    table(F, 'ATTACK', [(0, flap(S, 0, 0, **W)), (k * .55, flap(wind, -10, 8, back=16)), (k * .75, flap(wind, -12, 8, back=16)), (k, flap(strike, -4, 0, back=2)), (.72, flap(strike, -8, 0, back=2)), (1, flap(S, 0, 0, **W))], sub=2, action=k)
    table(F, 'GOTHIT', [(0, flap(S, 0, 0, **W)), (.4, flap(hurt, -30, 24, back=20)), (1, flap(S, 0, 0, **W))], sub=2)
    dead = fall({q: v for q, v in S.items()}, 'back', flat=.20, spread=.52, legs=.34)
    table(F, 'DEATH', [(t, flap(p, a, b, back=c)) for (t, p), (a, b, c) in zip(dead, [(0, 0, 10), (-20, 10, 10), (-40, 0, 0), (-58, -14, 0), (-58, -14, 0)])], sub=2)
    F.meta = {'raw': 'goatlord_goatl', 'frames': [13, 13, 14, 9, 16, 0], 'strike': 8, 'limit': 12500, 'ramps': [['beige'], ['gray'], ['yellow'], ['blue']]}
    return F


def imp_head(B, o, k, SK, LT, DK, eye=(.98, .80, .22), tint=0):
    """The head of the Fallen, k times theirs: flat and broad, a brow like a hat's brim, long ears, a snout full of teeth."""
    def q(x, y, z):
        return o + np.array([x, y, z]) * k
    B.el('head', q(0, .012, .010), np.array([.070, .062, .072]) * k, SK, .02 * k, tint=tint).el('head', q(0, .034, -.030), np.array([.082, .018, .042]) * k, LT, .018 * k, tint=tint)
    B.el('head', q(0, -.022, -.052), np.array([.044, .034, .046]) * k, SK, .02 * k, tint=tint).el('head', q(0, -.052, -.040), np.array([.040, .018, .044]) * k, SK, .012 * k, tint=tint)
    B.rc('head', q(0, .010, -.082), q(0, -.006, -.100), .012 * k, .015 * k, LT, .010 * k, tint=tint)
    for s in (-1, 1):
        B.chain('head', [[*q(s * .060, .018, .010), .026 * k], [*q(s * .115, .036, .022), .019 * k], [*q(s * .165, .062, .036), .003]], SK, .012 * k, tint=tint)
        B.el('head', q(s * .030, .008, -.072), np.array([.017, .010, .012]) * k, DK, .005 * k, op='-').el('head', q(s * .030, .008, -.062), np.array([.013, .009, .008]) * k, eye, .001, tint=-1)
    B.el('head', q(0, -.037, -.088), np.array([.034, .011, .022]) * k, (.14, .03, .02), .003 * k, op='-').el('head', q(0, -.037, -.066), np.array([.032, .010, .010]) * k, (.14, .03, .02), .002, tint=-1)
    for i in range(6):
        x = (i - 2.5) * .0105
        B.rc('head', q(x, -.028, -.092 + abs(x) * .7), q(x, -.045, -.095 + abs(x) * .7), .0044 * k, .001, (.82, .76, .58), .001, tint=-1)
    return B


@figure
def kin_brute():
    r, par = joints(hip=.72, hw=.085, torso=.46, sh=.200, up=.32, fore=.31, knee=.38, kw=.115, ankle=.070, aw=.130, neck=.000, nz=-.150, spread=.40)
    F = Fig('kin_brute', r, par, tris=8500, h=.0115)
    RD, LT, DK, HN = (.42, .085, .060), (.52, .185, .070), (.11, .035, .035), (.24, .25, .29)
    B = Part('body', 'skin', .42, tint=0)
    kit.trunk(B, r, w=.105, d=.080, chest=.168, cd=.112, col=RD, lit=LT, muscle=1.0, neck=.062, traps=1.0)
    kit.limbs(B, r, arm=.056, fore=.048, thigh=.082, calf=.058, col=RD, lit=LT, muscle=1.0, ankle=.036, wrist=.032)
    ribs(B, r, .150, .104, LT, n=5, rad=.010, k=.014)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.30, (.17, .05, .045), 'fist' if S == 'L' else 'claw', claw=.55, claw_col=(.20, .18, .16))
        kit.foot(B, r, S, .22, .056, LT, 'claw', (.42, .36, .24))
    for i in range(7):
        B.el('chest' if i > 2 else 'spine', (0, .84 + .055 * i, .112), (.018, .020, .026), LT, .012)
    B.rc('neck', r['neck'] + [0, -.01, .01], r['head'] + [0, .05, .01], .072, .060, RD, .03)
    o = r['head'] + [0, .065, -.03]
    imp_head(B, o, 1.45, RD, LT, DK)

    def coat(v, n, c, a):
        c = c * (1 - .34 * step(.03, 0, np.abs(fbm(v * 14 + 50) - .5))[:, None])
        lo = step(.62, .25, v[:, 1:2]) * (np.abs(v[:, 0:1]) < .28)                         # the legs glow more orange
        arm = np.max([step(.35, .85, ((v - r['forearm.' + S]) @ (r['hand.' + S] - r['forearm.' + S])) / .096) * (np.linalg.norm(v - r['hand.' + S], axis=1) < .22) for S, _ in SIDES], 0)[:, None]
        c = c + (np.array([.50, .17, .055]) - c) * lo * .6 * fbm(v * 9 + 2)[:, None] * 1.6
        return c + (np.array(DK) - c) * arm * .8                                           # dark to the elbows
    B.paint = coat
    F.bake(B)
    H = Part('horns', 'bone', .4, tint=1, res=.75)
    kit.horns(H, 'head', (.072, o[1] + .055, o[2] + .01), [(0, 0, 0), (.055, .055, .010), (.080, .150, -.010), (.050, .235, -.050), (.020, .270, -.085)], HN, .021)
    F.bake(H)
    g = r['grip.L']
    C = Part('club', 'wood', .6, tint=2).chain('hand.L', [[*(g + [0, 0, .10]), .022], [*(g + [0, 0, -.15]), .026], [*(g + [0, 0, -.34]), .052], [*(g + [0, 0, -.47]), .072], [*(g + [0, 0, -.55]), .054]], (.36, .31, .19), .02)
    for i in range(9):
        a0, z = i * 2.4, -.32 - .022 * i
        C.rc('hand.L', g + [.05 * np.cos(a0), .05 * np.sin(a0), z], g + [.088 * np.cos(a0), .088 * np.sin(a0), z - .015], .018, .008, (.30, .26, .15), .008)
    F.bake(C)
    S = dict(at=(0, .66, .10), hips=(0, -18, 0), spine=(0, -22, 0), chest=(0, -24, 0), neck=(0, 10, 0), head=(0, 44, 0), rh=(.33, .44, -.24), rhp=(1, .2, .6), lg=(-.32, .36, -.32), lhp=(-1, .2, .6), lhd=(-.05, -.55, -1),
             rf=(.16, .070, .10), rfr=(-20, 0, 0), rfp=(.4, 0, -1), lf=(-.16, .070, -.06), lfr=(20, 0, 0), lfp=(-.4, 0, -1))
    wind = put(S, at=(0, .71, .08), hips=(0, 0, 0), spine=(0, 0, 0), chest=(16, 2, 0), neck=(0, 0, 0), head=(-14, 12, 0), lg=(-.26, 1.50, .06), lhd=(.35, .35, 1), lhp=(-1, -.2, .1), rh=(.36, .74, -.30))
    strike = put(S, at=(0, .62, .02), hips=(-6, -24, 0), chest=(-18, -30, 0), head=(18, 52, 0), lg=(-.10, .44, -.60), lhd=(.1, -.45, -1), rh=(.44, .54, .02))
    hurt = put(S, at=(0, .71, .14), hips=(0, -2, 0), spine=(0, 0, 0), chest=(0, 4, 0), neck=(0, 0, 0), head=(0, 18, 0), rh=(.44, .74, -.10), lg=(-.46, .62, -.16), lhd=(-.7, -.3, -.7))
    standard(F, S, wind, strike, key=7.5 / 11, wk=dict(stride=.52, lift=.09, bob=.03, twist=9, swing=.12, foot=1.3, wide=.15), hurt=[(0, S), (.4, hurt), (1, S)], dead=fall(S, 'front', flat=.15, spread=.44, legs=.32))
    F.grade = (1.0, .88)
    F.meta = {'raw': 'bigfall_fallg', 'frames': [10, 8, 11, 8, 17, 0], 'strike': 8, 'ramps': [['red', 'orange'], ['blue', 'gray'], ['yellow']]}
    return F


@figure
def gravedigger():
    r, par = joints(hip=.83, hw=.078, torso=.46, sh=.180, up=.27, fore=.26, knee=.44, kw=.095, ankle=.070, aw=.105, neck=.045, nz=-.035)
    F = Fig('gravedigger', r, par, tris=9000, h=.0120)
    SK, LT, DK, WD = (.52, .47, .30), (.62, .56, .37), (.33, .28, .17), (.42, .055, .045)
    B = Part('body', 'skin', .58, tint=0)
    kit.trunk(B, r, w=.112, d=.080, chest=.150, cd=.102, col=SK, lit=LT, muscle=.55, neck=.046, traps=.6)
    B.el('spine', lerp(r['hips'], r['chest'], .55) + [0, 0, -.105], (.09, .10, .045), WD, .03, op='-')
    ribs(B, r, .140, .100, LT, n=6, rad=.012, k=.010)
    for i in range(7):
        B.el('chest' if i > 2 else 'spine', (0, .93 + .055 * i, .094), (.014, .016, .020), LT, .012)
    kit.limbs(B, r, arm=.044, fore=.038, thigh=.070, calf=.046, col=SK, lit=LT, muscle=.6, ankle=.031, wrist=.024)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.10, SK, 'fist')
        kit.foot(B, r, S, .17, .042, SK, 'toes')
    kit.head(B, r, 1.0, SK, eye=(.45, .05, .03), jaw=.92, nose=.4, brow=1.3, age=1.0, lips=(.25, .10, .08), white=(.62, .58, .36))
    mouth(B, r, 1.0, w=.034, at=(0, -.066, -.082), open_=.013, n=6, fang=.6)
    gore(B, [(0, 1.02, -.08, .115), (.05, 1.12, -.08, .06), (.20, 1.02, 0, .06), (-.21, 1.10, .0, .06), (.33, .82, -.02, .05), (-.35, .80, -.02, .055), (.28, .66, -.04, .04), (.10, .22, -.03, .06), (-.10, .28, -.01, .06), (-.11, .10, -.06, .05),
             (.03, 1.42, -.08, .035), (.09, 1.2, .08, .09), (-.10, 1.05, .08, .06), (.17, 1.30, .02, .06), (-.19, 1.30, .0, .05)], WD, chan=1)
    F.bake(B)
    T = kit.over(B, 'trousers', 'cloth', (.17, .055, .030), .014, lambda p: np.maximum(p[..., 1] - .87, .245 + .10 * (fbm(p * np.array([13, 2, 13.]) + 3) - .5) - p[..., 1]), ('hips', 'thigh.L', 'thigh.R', 'shin.L', 'shin.R'), rough=.85, tint=2, folds=kit.folds(46, .006, 9),
                 paint=lambda v, n, c, a: c * (.55 + .9 * fbm(v * np.array([11, 4, 11.])))[:, None])
    F.bake(T)
    H = kit.hair(r, 1.0, (.20, .085, .045), 'short')
    F.bake(H)
    g = r['grip.L']
    F.bake(Part('shaft', 'wood', .6, res=.75).rc('hand.L', g + [0, 0, .60], g + [0, 0, -.34], .0135, .0135, (.36, .14, .08), .004))
    F.blade('hand.L', [(.32, .020, 1), (.36, .055, 1), (.38, .080, .7), (.55, .076, .4), (.64, .030, 0), (.66, 0, 0), (.64, -.030, 0), (.55, -.076, .4), (.38, -.080, .7), (.36, -.055, 1), (.32, -.020, 1)], g, (90, 25, 0), .010, (.44, .45, .48))
    d = np.array([-.86, .42, -.12]) / np.linalg.norm([-.86, .42, -.12])
    lg = np.array([-.16, .88, -.36])
    feet = dict(rf=(.10, .070, -.12), rfr=(-6, 0, 0), rfp=(.2, 0, -1), lf=(-.13, .070, .12), lfr=(14, 0, 0), lfp=(-.2, 0, -1))
    S = dict(at=(0, .795, .06), hips=(0, -6, 0), spine=(0, -30, 0), chest=(0, -44, 0), neck=(0, -26, 0), head=(0, 14, 0), lg=lg, lhd=d, lhp=(-1, .2, .6), rg=lg - d * .42, rhd=d, rhp=(1, .2, .6), **feet)
    dw = np.array([.10, .98, .20]) / np.linalg.norm([.10, .98, .20])
    lw = np.array([-.36, 1.16, -.18])
    wind = put(S, at=(0, .80, .08), chest=(16, -34, 0), head=(-10, 26, 0), lg=lw, lhd=dw, rg=lw - dw * .40, rhd=dw)
    ds = np.array([.72, -.40, -.56]) / np.linalg.norm([.72, -.40, -.56])
    ls = np.array([.10, .98, -.52])
    strike = put(S, at=(0, .78, .0), chest=(-30, -38, 0), head=(26, 24, 0), lg=ls, lhd=ds, rg=ls - ds * -.02 + [.05, .16, .10], rhd=ds, lf=(-.13, .070, .16))
    strike.pop('rg'), strike.pop('rhd')
    strike['rh'] = (.40, .78, -.12)
    hurt = put(S, at=(0, .81, .10), hips=(0, 4, 0), spine=(0, 6, 0), chest=(0, 6, 0), neck=(0, 6, 0), head=(0, 16, 0), lg=(-.50, .84, .0), lhd=(-.6, .1, -.8), rg=(.44, 1.36, -.06), rhd=(-.3, .9, -.2))
    b = {k: v for k, v in S.items() if k not in ('rg', 'rhd')}
    b['rh'] = (.26, .74, -.32)
    standard(F, S, wind, strike, key=7.5 / 12, wk=dict(stride=.34, lift=.05, bob=.018, twist=5, hold=True, foot=1.0), hurt=[(0, S), (.4, hurt), (1, S)], dead=fall(b, 'front', flat=.12, spread=.44, legs=.34))
    up = {k: v for k, v in rise(b)}
    table(F, 'SPECIAL', rise(b), sub=2)
    F.meta = {'raw': 'gravdg_gravdg', 'frames': [24, 24, 12, 6, 16, 16], 'strike': 8, 'limit': 11000, 'ramps': [['yellow'], ['beige', 'red'], ['orange', 'org8']]}
    return F


@figure
def tomb_rat():
    r, par = joints(hip=.50, hw=.090, torso=.42, sh=.190, up=.235, fore=.220, knee=.36, kw=.13, ankle=.15, aw=.16, neck=.000, nz=-.150, spread=.42,
                    extra={'tail1': ('hips', (0, .50, .12)), 'tail2': ('tail1', (0, .36, .28)), 'tail3': ('tail2', (0, .22, .42)), 'tail4': ('tail3', (0, .20, .56))})
    F = Fig('tomb_rat', r, par, tris=8000, h=.0110)
    FR, LT, DK, PK = (.38, .345, .215), (.50, .46, .29), (.16, .135, .08), (.56, .30, .31)
    B = Part('body', 'fur', .75, tint=0)
    kit.trunk(B, r, w=.125, d=.105, chest=.165, cd=.130, col=FR, lit=FR, muscle=.5, neck=.080, traps=1.2, back=.05)
    B.el('hips', r['hips'] + [0, .02, .02], (.140, .115, .130), FR, .05)
    kit.limbs(B, r, arm=.056, fore=.050, col=FR, lit=LT, muscle=.9, legs=False, wrist=.036)
    digi(F, B, r, (.150, .345, -.110), (.160, .165, .070), (.165, -.010), .092, .056, FR, LT, (.80, .77, .62), size=.95)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.35, LT, 'claw', claw=.6, claw_col=(.72, .68, .54))
    o = r['head'] + [0, .050, -.03]
    B.rc('neck', r['neck'] + [0, -.02, .02], o, .098, .078, FR, .04)
    B.el('head', o, (.082, .074, .095), FR, .03).rc('head', o + [0, -.004, -.05], o + [0, -.030, -.190], .062, .034, LT, .03).el('head', o + [0, -.026, -.212], (.020, .016, .014), PK, .006, tint=1)
    B.rc('head', o + [0, -.066, -.02], o + [0, -.092, -.130], .040, .024, FR, .012).el('head', o + [0, -.064, -.125], (.034, .014, .060), (.30, .07, .06), .004, op='-', tint=1)
    for s in (-1, 1):
        B.el('head', o + [s * .046, .024, -.090], (.016, .012, .014), DK, .004, op='-').el('head', o + [s * .043, .024, -.084], (.012, .010, .011), (.95, .25, .10), .001, tint=-1)
        B.el('head', o + [s * .078, .080, .025], (.040, .052, .014), FR, .010, (s * -30, 0, s * -28)).el('head', o + [s * .078, .080, .012], (.026, .036, .008), PK, .006, (s * -30, 0, s * -28), tint=1)
        B.rc('head', o + [s * .009, -.045, -.200], o + [s * .009, -.090, -.196], .0085, .004, (.84, .80, .62), .001, tint=-1)
        for i in range(3):
            B.rc('head', o + [s * .030, -.045, -.080 - .030 * i], o + [s * .030, -.064, -.082 - .030 * i], .006, .001, (.84, .80, .62), .001, tint=-1)
    B.el('chest', (0, .74, -.115), (.075, .10, .035), (.52, .38, .31), .03).el('spine', (0, .60, -.095), (.070, .08, .035), (.52, .36, .32), .03)
    B.cut = lambda p, d: d - .010 * (fbm(p * np.array([34, 11, 34.])) - .5) * (p[..., 1] > .12)
    B.paint = lambda v, n, c, a: stain(v, c * (.62 + .75 * fbm(v * np.array([30, 9, 30.]) + 4))[:, None], DK, .58, .74, 8, amount=.55)
    F.bake(B)
    T = Part('tail', 'skin', .4, tint=1)
    line = [[0, .52, .08, .050], [0, .49, .14, .042], [0, .36, .28, .034], [0, .22, .42, .026], [0, .20, .56, .018], [0, .25, .70, .004]]
    T.chain(['tail1', 'tail1', 'tail2', 'tail3', 'tail4'], line, PK, .008)
    L = Line(line)
    T.cut = lambda p, d: d + .003 * np.sin(L.along(p) * 170)
    F.bake(T)
    F.scale(1.10, poses=True)
    S = dict(at=(0, .44, .08), hips=(0, -10, 0), spine=(0, -14, 0), chest=(0, -12, 0), neck=(0, 8, 0), head=(0, 22, 0), rh=(.33, .42, -.14), rhp=(1, .2, .7), lh=(-.33, .42, -.10), lhp=(-1, .2, .7),
             rf=(.19, .165, .15), rfr=(-14, 0, 0), rfp=(.4, .1, -1), lf=(-.19, .165, .02), lfr=(14, 0, 0), lfp=(-.4, .1, -1), tail1=(0, 0, 0), tail2=(0, 0, 0), tail3=(0, 0, 0), tail4=(0, 0, 0))
    wind = put(S, at=(0, .42, .14), chest=(0, -14, 0), head=(0, 30, 0), rh=(.52, .62, .02), rhp=(.5, .5, 1), lh=(-.52, .60, .04), lhp=(-.5, .5, 1), tail1=(14, 0, 0), tail2=(10, 6, 0))
    strike = put(S, at=(0, .44, -.06), hips=(0, -22, 0), chest=(-10, -12, 0), head=(8, 36, 0), rh=(.14, .46, -.56), rhp=(1, .2, .3), lh=(-.36, .54, -.38), tail1=(-14, 14, 0), tail2=(-12, 10, 0))
    hurt = put(S, at=(0, .48, .16), hips=(8, 0, 0), chest=(10, 0, 0), head=(-16, 26, 0), rh=(.22, .74, -.34), lh=(-.30, .74, -.30), tail1=(20, 20, 0), tail2=(14, 14, 0), tail3=(10, 10, 0))
    dead = [(0, hurt), (.3, put(S, at=(0, .36, .10), chest=(0, -20, 10), head=(0, 10, 12))), (.6, put(S, at=(0, .15, .10), hips=(0, -50, 10), chest=(0, -20, 10), head=(20, 34, 14), rh=(.42, .06, -.44), lh=(-.40, .06, -.30), rf=(.30, .165, .26), lf=(-.32, .165, .16), tail1=(20, 50, 0), tail2=(24, -20, 0), tail3=(20, -30, 0)))]
    dead.append((1, dead[-1][1]))
    wk = [(t, put(p, tail1=(10 * np.sin(2 * np.pi * t), 4, 0), tail2=(12 * np.sin(2 * np.pi * t - .8), 0, 0), tail3=(14 * np.sin(2 * np.pi * t - 1.6), 0, 0))) for t, p in walk(S, stride=.44, lift=.09, bob=.02, twist=7, swing=.12, foot=1.4, wide=.17)]
    standard(F, S, wind, strike, key=7.5 / 12, hurt=[(0, S), (.4, hurt), (1, S)], dead=dead)
    table(F, 'WALK', wk, sub=1, loop=True)
    F.meta = {'raw': 'rat_rat', 'frames': [11, 8, 12, 6, 20, 0], 'strike': 8, 'ramps': [['yellow'], ['beige']]}
    return F


def drake(name, RD, LT, WG, BN, eye, spines):
    """A small winged thing: mostly wings, with great fangs, long horns and a curled tail."""
    H = .98
    r, par = rig({'hips': ('root', (0, H, .06)), 'chest': ('hips', (0, H + .05, -.06)), 'neck': ('chest', (0, H + .06, -.16)), 'head': ('neck', (0, H + .04, -.22)), 'jaw': ('head', (0, H - .01, -.24)),
                  'tail1': ('hips', (0, H + .02, .16)), 'tail2': ('tail1', (0, H + .02, .36)), 'tail3': ('tail2', (0, H + .16, .52))}, {'wing.S': ('chest', (.07, H + .09, -.02)), 'wing2.S': ('wing.S', (.46, H + .19, .02))})
    F = Fig(name, r, par, tris=6500, h=.0085)
    B = Part('body', 'skin', .42, tint=0)
    B.el('chest', (0, H + .05, -.05), (.115, .110, .145), RD, .04).el('hips', (0, H + .015, .08), (.070, .072, .130), RD, .04).rc('neck', (0, H + .06, -.12), (0, H + .05, -.20), .068, .060, RD, .03)
    for i in range(5):
        B.el('chest' if i < 3 else 'hips', (0, H - .035 + .004 * i, -.13 + .055 * i), (.052, .022, .026), LT, .012)
    B.chain(['hips', 'tail1', 'tail2', 'tail3'], [[0, H + .02, .14, .050], [0, H + .01, .24, .042], [0, H + .02, .36, .032], [0, H + .16, .52, .022], [0, H + .30, .46, .004]], RD, .015)
    o = np.array([0, H + .055, -.255])
    B.el('head', o, (.088, .076, .092), RD, .025).rc('head', o + [0, -.012, -.04], o + [0, -.034, -.115], .048, .034, RD, .02).el('head', o + [0, .030, -.045], (.060, .014, .030), LT, .012)
    B.rc('jaw', o + [0, -.066, .0], o + [0, -.088, -.085], .034, .022, RD, .012).el('head', o + [0, -.056, -.085], (.036, .014, .045), (.12, .02, .015), .004, op='-', tint=-1)
    for i in range(4):
        x = (i - 1.5) * .014
        B.rc('jaw', o + [x, -.074, -.098 + abs(x)], o + [x, -.050, -.102 + abs(x)], .006, .001, (.84, .78, .60), .001, tint=-1)
    for s in (-1, 1):
        B.el('head', o + [s * .040, .006, -.070], (.015, .009, .012), (.10, .02, .02), .003, op='-').el('head', o + [s * .037, .006, -.064], (.012, .008, .009), eye, .001, tint=-1)
    B.paint = lambda v, n, c, a: stain(v, c * (1 - .3 * step(.03, 0, np.abs(fbm(v * 18 + 50) - .5))[:, None]), np.array(RD) * .35, .55, .70, 14, amount=.6)
    F.bake(B)
    K = Part('horns', 'bone', .35, tint=2, res=.8)
    for s in (-1, 1):
        K.chain('head', [[s * .056, o[1] - .010, o[2] - .055, .034], [s * .120, o[1] - .085, o[2] - .085, .035], [s * .135, o[1] - .190, o[2] - .080, .027], [s * .100, o[1] - .310, o[2] - .055, .003]], BN, .010)   # the great fangs
        K.chain('head', [[s * .040, o[1] + .040, o[2] + .02, .029], [s * .075, o[1] + .160, o[2] + .08, .024], [s * .150, o[1] + .260, o[2] + .12, .016], [s * .275, o[1] + .310, o[2] + .13, .003]], BN, .008)
        K.chain('head', [[s * .020, o[1] + .050, o[2] + .04, .014], [s * .030, o[1] + .170, o[2] + .13, .010], [s * .060, o[1] + .270, o[2] + .20, .002]], BN, .006)
    for i in range(spines):
        t = i / max(spines - 1, 1)
        z = -.06 + .50 * t
        y = H + .13 - .10 * min(t * 2.2, 1) + .11 * max(t - .72, 0) / .28
        K.rc('chest' if t < .25 else 'hips' if t < .45 else 'tail1' if t < .75 else 'tail2', (0, y - .02, z), (0, y + .065, z + .045), .013, .001, BN, .004)
    F.bake(K)
    for S, s in SIDES:
        kit.wing(F, S, ('wing.', 'wing2.'), {'root': (.07, H + .09, -.02), 'elbow': (.26, H + .20, .00), 'wrist': (.46, H + .19, .02), 'tips': [(.80, H + .06, .16), (.74, H - .12, .34), (.50, H - .18, .46)], 'heel': (.07, H - .02, .22)},
                 WG, thick=.006, tint=1, arm_col=RD, arm_r=.022, sag=.06, cols=8, finger=.75)
        # the pale fingers stand out of the skin
        M = Part('fingers', 'bone', .4, tint=2, res=.8)
        w = np.array([s * .46, H + .19, .02])
        for q in ((.80, .06, .16), (.74, -.12, .34), (.50, -.18, .46)):
            q = np.array([s * q[0], H + q[1], q[2]])
            m = lerp(w, q, .5) + [0, .040, 0]
            M.rc('wing2.' + S, lerp(w, m, .15) + [0, .010, 0], m + [0, .010, 0], .019, .016, BN, .005).rc('wing2.' + S, m + [0, .010, 0], q + [0, .008, 0], .016, .003, BN, .004)
        for i in (-1, 0, 1):
            M.rc('wing2.' + S, w, w + [s * .030 + s * .02 * abs(i), .030 + .035 * i, -.060], .013, .002, BN, .005)
        F.bake(M)
    F.scale(1.24, poses=True)
    S = {'at': (0, H, .06), 'hips': (0, 0, 0), 'chest': (0, 0, 0), 'neck': (0, 0, 0), 'head': (0, 0, 0), 'jaw': (0, 0, 0), 'tail1': (0, 0, 0), 'tail2': (0, 0, 0), 'tail3': (0, 0, 0)}

    def fl(p, a, b, dy=0.0, back=0.0):
        return put(p, at_=(0, dy, 0), **{'wing__R': (-back, 0, a), 'wing__L': (back, 0, -a), 'wing2__R': (-back * .4, 0, b), 'wing2__L': (back * .4, 0, -b)})
    beat = [(0, -16, -46, -.03), (.17, 14, -24, -.045), (.33, 34, 8, -.02), (.5, 30, 26, .02), (.67, 4, 18, .045), (.83, -18, -14, .02)]
    table(F, 'STAND', [(t, fl(put(S, tail1=(0, 4 * np.sin(6.28 * t), 0), tail2=(8 * np.sin(6.28 * t), 0, 0)), a, b, y)) for t, a, b, y in beat], sub=2, loop=True, length=.9)
    fly = put(S, hips=(0, -14, 0), head=(0, 12, 0))
    table(F, 'WALK', [(t, fl(put(fly, tail2=(10 * np.sin(6.28 * t), 0, 0)), a * 1.15, b, y)) for t, a, b, y in beat], sub=2, loop=True)
    wind = put(S, at=(0, H + .06, .16), hips=(0, 16, 0), head=(0, 10, 0), jaw=(0, -10, 0))
    bite = put(S, at=(0, H - .04, -.20), hips=(0, -20, 0), chest=(0, -6, 0), head=(0, 20, 0), jaw=(0, -28, 0), tail1=(0, -16, 0), tail2=(0, -18, 0))
    hurt = put(S, at=(0, H + .04, .22), hips=(0, 26, 0), chest=(0, 10, 0), head=(0, 18, 0), jaw=(0, -20, 0), tail1=(0, 20, 0))
    k = 7.5 / 14
    table(F, 'ATTACK', [(0, fl(S, -16, -46)), (k * .5, fl(wind, 46, 10)), (k * .75, fl(wind, 50, 14)), (k, fl(bite, -4, -8)), (k + .14, fl(bite, -20, -20)), (1, fl(S, -16, -46))], sub=2, action=k)
    table(F, 'GOTHIT', [(0, fl(S, -16, -46)), (.4, fl(hurt, -40, -10, back=30)), (1, fl(S, -16, -46))], sub=2)
    lie = put(S, at=(0, .085, .06), hips=(10, 0, 8), chest=(6, -4, 0), neck=(0, -14, 0), head=(16, 10, 10), tail1=(16, 0, 0), tail2=(20, -6, 0), tail3=(20, -40, 0))
    table(F, 'DEATH', [(0, fl(hurt, -30, -20, back=20)), (.2, fl(put(hurt, at=(0, H * .85, .14)), 50, 30)), (.45, fl(put(S, at=(0, .50, .08), hips=(20, -20, 24)), 60, 30)), (.62, fl(lie, -4, -14)), (.72, fl(put(lie, at=(0, .12, .06)), 8, -6)), (1, fl(lie, -6, -16))], sub=2)
    breath = put(S, at=(0, H, -.06), hips=(0, 4, 0), head=(0, -8, 0), jaw=(0, -34, 0))
    table(F, 'SPECIAL', [(0, fl(S, -16, -46)), (.35, fl(wind, 40, 10)), (.62, fl(breath, 10, 0)), (.8, fl(breath, 0, -6)), (1, fl(S, -16, -46))], sub=2, action=.62)
    return F


@figure
def firebat():
    F = drake('firebat', (.56, .100, .095), (.66, .24, .20), (.47, .080, .080), (.66, .44, .38), (1.0, .82, .25), 0)
    F.meta = {'raw': 'hellbat_helbat', 'frames': [18, 16, 14, 6, 18, 11], 'strike': 8, 'hover': .3, 'limit': 9500, 'ramps': [['red'], ['red'], ['beige', 'orange']]}
    return F


@figure
def hellbat():
    F = drake('hellbat', (.21, .050, .045), (.34, .12, .10), (.19, .045, .045), (.60, .53, .32), (1.0, .18, .12), 9)
    F.meta = {'raw': 'hellbat2_bhelbt', 'frames': [18, 16, 14, 6, 18, 11], 'strike': 8, 'hover': .3, 'limit': 10000, 'ramps': [['red', 'orange', 'beige'], ['red'], ['yellow']]}
    return F


def winged_bones(name, BN, RD, raw):
    r, par = skeleton_rig(hip=.95, torso=.42, sh=.165, up=.31, fore=.29, knee=.50, kw=.095, ankle=.065, aw=.105, neck=.060, nz=-.035,
                          extra={'wing.L': ('chest', (-.07, 1.32, .09)), 'wing2.L': ('wing.L', (-.30, 1.90, .18)), 'tail1': ('hips', (0, .92, .07)), 'tail2': ('tail1', (0, .66, .26)), 'tail3': ('tail2', (0, .40, .46))})
    F = Fig(name, r, par, tris=10500, h=.0098)
    bone_body(F, r, k=1.50, col=BN)
    o = r['head'] + [0, .097, 0]
    C = Part('crest', 'bone', .4, tint=1, res=.8)            # red plates and horns that sweep back from the skull
    C.el('head', o + [0, .050, .035], (.074, .062, .080), RD, .015)
    for s in (-1, 1):
        C.chain('head', [[s * .060, o[1] + .055, o[2] + .01, .024], [s * .100, o[1] + .110, o[2] + .06, .017], [s * .105, o[1] + .190, o[2] + .09, .002]], RD, .010)
        C.el('head', o + [s * .072, .000, .040], (.016, .050, .050), RD, .012)
    F.bake(C)
    W = Part('wings', 'bone', .45, tint=0, res=.85)
    line = [[0, .95, .04, .030], [0, .92, .08, .028], [0, .66, .26, .023], [0, .40, .46, .017], [0, .17, .74, .005]]
    W.chain(['hips', 'tail1', 'tail2', 'tail3'], line, BN, .006)
    L = Line(line)
    for S, s in SIDES:
        p = {k: np.array([s * x, y, z]) for k, (x, y, z) in dict(a=(.07, 1.32, .09), b=(.17, 1.60, .18), c=(.30, 1.90, .18)).items()}
        W.rc('wing.' + S, p['a'], p['b'], .023, .019, BN, .006).rc('wing.' + S, p['b'], p['c'], .020, .017, BN, .006)
        for q in (p['a'], p['b'], p['c']):
            W.el('wing.' + S if q is not p['c'] else 'wing2.' + S, q, (.030, .030, .030), BN, .006)
        W.rc('wing2.' + S, p['c'], p['c'] + [s * .01, .07, -.03], .012, .002, BN, .004)
        for x, y, z in ((.60, 1.58, .40), (.56, 1.34, .52), (.44, 1.16, .54), (.27, 1.08, .44)):
            q = np.array([s * x, y, z])
            m = lerp(p['c'], q, .48) + [0, .045, 0]
            W.rc('wing2.' + S, p['c'], m, .0145, .0120, BN, .004).el('wing2.' + S, m, (.0170, .0170, .0170), BN, .004).rc('wing2.' + S, m, q, .0120, .002, BN, .003)
    W.cut = lambda p, d: d + .0035 * np.sin(L.along(p) * 150) * (np.abs(p[..., 0]) < .03) * (p[..., 1] < .96)
    F.bake(W)
    S = dict(at=(0, .91, .04), hips=(0, -10, 0), spine=(0, -8, 0), chest=(0, -10, 0), head=(0, 16, 0), rh=(.34, .84, -.30), rhp=(1, .1, .7), lh=(-.34, .80, -.34), lhp=(-1, .1, .7),
             rf=(.13, .065, .20), rfr=(-14, 0, 0), rfp=(.25, 0, -1), lf=(-.13, .065, -.18), lfr=(10, 0, 0), lfp=(-.25, 0, -1), tail1=(0, 0, 0), tail2=(0, 0, 0), tail3=(0, 0, 0))

    def tl(p, y, z=0.0):
        return put(p, tail1=(y, z, 0), tail2=(y * 1.2, z, 0), tail3=(y * 1.4, z, 0))
    wind = tl(put(S, at=(0, .92, .06), chest=(-22, -2, 0), spine=(-6, -4, 0), head=(24, 10, 0), rh=(.52, 1.12, -.04), rhp=(.6, -.3, 1), lh=(-.30, .98, -.44)), 12)
    strike = tl(put(S, at=(0, .87, -.06), hips=(6, -16, 0), chest=(26, -16, 0), head=(-26, 24, 0), rh=(.02, 1.04, -.74), rhp=(1, .1, .3), lh=(-.50, .98, .08), lhp=(-.7, .1, 1)), -14, 10)
    hurt = tl(put(S, at=(0, .92, .10), chest=(6, 12, 0), head=(-4, 16, 0), rh=(.50, 1.10, -.10), lh=(-.48, 1.08, -.12)), 10, 10)
    table(F, 'STAND', [(t, flap(tl(p, 5 * np.sin(2 * np.pi * t)), 3 * np.sin(2 * np.pi * t), 5 * np.sin(2 * np.pi * t - .7))) for t, p in [(i / 8, put(S, at_=(0, -.010 * (1 - np.cos(2 * np.pi * i / 8)) / 2, 0))) for i in range(8)]], sub=1, loop=True, length=2.8)
    table(F, 'WALK', [(t, flap(tl(p, 9 * np.sin(2 * np.pi * t)), -6 + 8 * np.sin(2 * np.pi * t), 8 * np.sin(2 * np.pi * t - .8))) for t, p in walk(S, stride=.66, lift=.10, bob=.025, swing=.12, foot=1.1)], sub=1, loop=True)
    k = 7.5 / 20
    table(F, 'ATTACK', [(0, flap(S, 0, 0)), (k * .55, flap(wind, -16, 10)), (k * .75, flap(wind, -18, 12)), (k, flap(strike, -30, 24)), (k + .16, flap(strike, -34, 24)), (.75, flap(S, -6, 6)), (1, flap(S, 0, 0))], sub=2, action=k)
    table(F, 'GOTHIT', [(0, flap(S, 0, 0)), (.4, flap(hurt, -14, 20)), (1, flap(S, 0, 0))], sub=2)
    dead = fall(S, 'back', flat=.09, spread=.38, legs=.32)
    table(F, 'DEATH', [(t, flap(p, a, b)) for (t, p), (a, b) in zip(dead, [(0, 0), (-20, 14), (-46, 10), (-74, -10), (-74, -10)])], sub=2)
    table(F, 'SPECIAL', rise(S), sub=2)
    F.meta = {'raw': raw, 'frames': [10, 8, 20, 6, 24, 16], 'strike': 8, 'limit': 12500, 'ramps': [['beige'], ['red']]}
    return F


@figure
def skullwing():
    return winged_bones('skullwing', (.66, .60, .40), (.42, .37, .22), 'demskel_demskl')


@figure
def bone_demon():
    F = winged_bones('bone_demon', (.68, .36, .355), (.47, .130, .130), 'demskel_demskl')
    F.scale(1.03)
    return F


def lich_king(name, RB, RL, ST, GD, raw):
    """A skull with wild white hair in a robe that frays away behind it."""
    r, par = joints(hip=1.12, hw=.060, torso=.44, sh=.155, up=.245, fore=.235, knee=.62, kw=.070, ankle=.085, aw=.075, neck=.045, nz=-.030, spread=.38)
    F = Fig(name, r, par, tris=9500, h=.0115)
    BN = (.70, .70, .69)
    K = Part('skull', 'bone', .45, tint=2, res=.85)
    kit.skull(K, r, 1.42, BN, glow=(.45, .60, .75))
    K.rc('neck', r['neck'] + [0, -.02, .01], r['head'] + [0, .06, .01], .026, .026, BN, .01)
    F.bake(K, soft=.005)
    HR = Part('hair', 'hair', .75, tint=2, res=.9)
    o = r['head'] + [0, .15, 0]
    rng = np.random.default_rng(11)
    for i in range(56):
        a, e = rng.uniform(.25 * np.pi, 1.75 * np.pi), rng.uniform(-.35, .85)
        d = np.array([-np.sin(a) * np.cos(e), np.sin(e), -np.cos(a) * np.cos(e)])           # nothing over the face
        q = o + d * [.105, .110, .120]
        ln = rng.uniform(.10, .23)
        HR.chain('head', [[*q, .030], [*(q + d * ln * .5 + [0, .01, .01]), .019], [*(q + d * ln * .9 + [0, -.05 - .06 * rng.random(), .03]), .002]], (.66, .66, .66), .010)
    F.bake(HR)
    A = Part('hands', 'bone', .5, tint=2, res=.9)
    for S, s in SIDES:
        A.rc('forearm.' + S, lerp(r['forearm.' + S], r['hand.' + S], .5), r['hand.' + S], .015, .014, BN, .006)
        kit.hand(A, r, S, 1.25, BN, 'open')
    F.bake(A)

    def stole(v, n, c, a):
        """Two bands of red and gold down the front, the dark lining between them."""
        x = np.abs(v[:, 0])
        front = (v[:, 2] < .30 * step(1.1, .2, v[:, 1]) - .02) & (n[:, 2] < .1)
        w = .040 + .020 * step(1.0, .1, v[:, 1])
        band = front & (x > w) & (x < w + .040)
        edge = front & ((np.abs(x - w) < .009) | (np.abs(x - w - .042) < .008))
        c = c * (.55 + .75 * fbm(v * np.array([16, 3, 16.])))[:, None]
        c = np.where((front & (x <= w))[:, None], np.array([.045, .045, .060]), c)
        c = np.where(band[:, None], np.array(ST) * (.7 + .5 * fbm(v * 24))[:, None], c)
        return np.where(edge[:, None], np.array(GD), c) * (.45 + .55 * step(.0, .30, v[:, 1]))[:, None]
    T = Part('robe', 'cloth', .72, tint=0)
    kit.trunk(T, r, w=.112, d=.088, chest=.150, cd=.100, col=RB, lit=RB, muscle=0, neck=.055, traps=.7)
    T.cut = lambda p, d: np.maximum.reduce([d - .014 + .005 * np.sin(p[..., 1] * 48 + 9 * p[..., 0]), p[..., 1] - 1.60, 1.06 - p[..., 1], -np.maximum(np.abs(p[..., 0]) - .30 * np.maximum(p[..., 1] - 1.42, 0), p[..., 2])])
    T.paint = stole
    F.bake(T)
    F.bake(kit.skirt(r, 'skirt', 'cloth', RB, 1.16, .015, .118, .185, .094, .165, z=.0, z1=.30, thick=.022, tint=0, ragged=.26, fold=kit.pleats(15, .010, 1.1, .4, wave=.4), rough=.72, paint=stole))
    for S, s in SIDES:
        L = sleeve(r, S, RB, .060, .100, 1.62, tint=0, rough=.72, drop=.10)
        L.paint = lambda v, n, c, a: c * (.55 + .75 * fbm(v * np.array([16, 4, 16.])))[:, None]
        F.bake(L)
        F.bake(Part('lapel', 'cloth', .6, tint=1, res=.85).chain('chest', [[s * .035, 1.34, -.115, .020], [s * .075, 1.50, -.105, .026], [s * .100, 1.60, -.045, .028], [s * .075, 1.63, .050, .026]], ST, .010))
    R = Part('tatters', 'cloth', .8, tint=0, res=.85)               # shreds that trail off behind
    for i in range(24):
        t = rng.random()
        a = rng.uniform(-1.1, 1.1)
        y = 1.50 - 1.42 * t
        w = .10 + .08 * t
        z0 = .30 * step(1.12, .02, y) * (1.0)
        q = np.array([w * np.sin(a), y, z0 + w * .85 * np.cos(a)])
        ln = rng.uniform(.10, .26) * (.6 + .6 * t)
        R.chain('chest' if y > 1.3 else 'spine' if y > 1.05 else 'hips' if y > .8 else ('thigh.' if y > .55 else 'shin.') + ('R' if q[0] > 0 else 'L'),
                [[*(q - [0, 0, .02]), .020], [*(q + [q[0] * .3, -ln * .35, ln * .55]), .014], [*(q + [q[0] * .5, max(-ln * .6, .02 - y), ln]), .002]], RL, .008)
    R.paint = lambda v, n, c, a: c * (.40 + .85 * fbm(v * 18))[:, None]
    F.bake(R)
    S = dict(at=(0, 1.075, -.02), hips=(0, 0, 0), chest=(0, 0, 0), head=(0, 0, 0), rh=(.26, 1.40, -.40), rhp=(1, -.3, .5), rhd=(.1, .3, -1), lh=(-.27, 1.20, -.40), lhp=(-1, -.2, .6), lhd=(-.1, 0, -1),
             rf=(.070, .085, .24), lf=(-.070, .085, .24), rfr=(0, -20, 0), lfr=(0, -20, 0), rfp=(.1, 0, -1), lfp=(-.1, 0, -1))
    fl = [(t, put(S, at_=(0, .016 * np.sin(2 * np.pi * t), 0), rh_=(0, .03 * np.sin(2 * np.pi * t - .6), 0), lh_=(0, .03 * np.sin(2 * np.pi * t - 1.4), 0), head_=(3 * np.sin(2 * np.pi * t), 0, 0), hips_=(0, 1.5 * np.sin(2 * np.pi * t - .8), 0))) for t in cyc()]
    table(F, 'STAND', fl, sub=1, loop=True, length=3.0)
    table(F, 'WALK', [(t, put(p, hips_=(0, -9, 0), chest_=(0, 4, 0), head_=(0, 5, 0), rf_=(0, .02, .08), lf_=(0, .02, .08))) for t, p in fl], sub=1, loop=True)
    wind = put(S, at=(0, 1.13, 0), chest=(0, 6, 0), head=(0, 4, 0), rh=(.40, 1.50, -.18), rhp=(1, -.8, .2), rhd=(.1, 1, -.1), lh=(-.40, 1.50, -.18), lhp=(-1, -.8, .2), lhd=(-.1, 1, -.1))
    if name == 'lich':
        cast = put(wind, at=(0, 1.15, -.02), chest=(0, -4, 0), head=(0, -2, 0), rh=(.30, 1.98, -.10), lh=(-.30, 1.98, -.10))
    else:
        wind = put(wind, rh=(.32, 1.84, -.10), lh=(-.32, 1.84, -.10))
        cast = put(S, at=(0, 1.06, -.08), hips=(0, -8, 0), chest=(0, -12, 0), head=(0, 12, 0), rh=(.16, 1.34, -.62), rhd=(0, .1, -1), lh=(-.16, 1.26, -.62), lhd=(0, .1, -1))
    hurt = put(S, at=(0, 1.11, .08), chest=(6, 12, 0), head=(-8, 14, 0), rh=(.24, 1.66, -.20), rhp=(1, -.5, .3), rhd=(-.2, 1, -.1), lh=(-.36, 1.22, -.24))
    k = 7.5 / 10
    table(F, 'ATTACK', [(0, S), (k * .5, wind), (k * .7, wind), (k, cast), (.88, cast), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    sink = put(S, at=(0, .55, .0), hips=(0, -4, 0), chest=(0, -10, 6), head=(0, -6, 0), rh=(.36, .74, -.30), lh=(-.36, .70, -.30), rf=(.070, -.48, .24), lf=(-.070, -.48, .24))
    gone = put(S, at=(0, -.60, .02), hips=(0, 0, 0), chest=(0, -6, 8), head=(14, 16, 10), rh=(.40, .06, -.26), rhd=(.2, -.2, -1), rhp=(.6, 1, .2), lh=(-.40, .06, -.30), lhd=(-.2, -.2, -1), lhp=(-.6, 1, .2), rf=(.070, -1.60, .24), lf=(-.070, -1.60, .24))
    table(F, 'DEATH', [(0, hurt), (.25, put(hurt, at=(0, 1.06, .06))), (.55, sink), (.82, gone), (1, gone)], sub=2)
    F.meta = {'raw': raw, 'frames': [12, 10, 10, 7, 21, 0], 'strike': 8, 'limit': 12500}
    return F


@figure
def lich():
    F = lich_king('lich', (.215, .240, .345), (.19, .215, .315), (.40, .105, .085), (.46, .37, .16), 'lich_lich')
    F.meta['ramps'] = [['blue'], ['beige'], ['gray']]
    return F


@figure
def arch_lich():
    F = lich_king('arch_lich', (.355, .155, .150), (.32, .135, .130), (.44, .20, .12), (.44, .39, .20), 'lich2_lich2')
    F.meta['ramps'] = [['beige'], ['beige'], ['gray']]
    return F


@figure
def crypt_demon():
    r, par = joints(hip=.90, hw=.125, torso=.60, sh=.290, up=.37, fore=.35, knee=.60, kw=.17, ankle=.28, aw=.19, neck=.020, nz=-.130, spread=.40,
                    extra={'tail1': ('hips', (0, .90, .16)), 'tail2': ('tail1', (0, .68, .40)), 'tail3': ('tail2', (0, .38, .60))})
    F = Fig('crypt_demon', r, par, tris=9000, h=.0140)
    GR, LT, CL = (.265, .270, .292), (.36, .37, .40), (.12, .12, .13)
    B = Part('body', 'metal', .27, .35, tint=0)
    kit.trunk(B, r, w=.160, d=.125, chest=.245, cd=.170, col=GR, lit=LT, muscle=1.0, neck=.115, traps=1.4)
    kit.limbs(B, r, arm=.094, fore=.078, col=GR, lit=LT, muscle=1.0, legs=False, wrist=.050)
    digi(F, B, r, (.165, .590, -.130), (.180, .270, .110), (.185, -.020), .138, .086, GR, LT, CL, size=1.55)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.70, GR, 'claw', claw=.45, claw_col=CL)
    o = r['head'] + [0, .105, -.04]
    B.rc('neck', r['neck'] + [0, -.04, .03], o + [0, 0, .02], .125, .090, GR, .05)
    lizard_head(B, o, 1.32, GR, LT, eye=(1.0, .10, .06), ln=.78, open_=.35, teeth=(.70, .70, .70), dark=(.05, .05, .06))
    for s in (-1, 1):
        B.chain('head', [[s * .070, o[1] + .070, o[2] + .02, .032], [s * .096, o[1] + .150, o[2] + .05, .024], [s * .098, o[1] + .240, o[2] + .07, .003]], GR, .014)
        B.chain('head', [[s * .092, o[1] + .035, o[2] + .04, .022], [s * .150, o[1] + .070, o[2] + .09, .003]], GR, .012)
    for i in range(9):                                          # low spines down the back
        t = i / 8
        q = np.array([0, 1.56 - .66 * t, .150 + .03 * np.sin(np.pi * t)])
        B.rc('neck' if t < .1 else 'chest' if t < .55 else 'spine' if t < .85 else 'hips', q, q + [0, .030, .055], .024, .004, LT, .012)
    line = [[0, .92, .10, .090], [0, .90, .16, .078], [0, .68, .40, .056], [0, .38, .60, .038], [0, .12, .80, .020]]
    B.chain(['hips', 'tail1', 'tail2', 'tail3'], line, GR, .03).rc('tail3', (0, .12, .80), (0, .08, .92), .034, .002, LT, .012)
    B.paint = lambda v, n, c, a: c * (.80 + .35 * fbm(v * 6)[:, None]) * (1 - .22 * step(.02, 0, np.abs(fbm(v * 10 + 50) - .5))[:, None])
    F.bake(B, soft=.014)
    F.scale(1.02, poses=True)
    S = dict(at=(0, .85, .06), hips=(0, -4, 0), spine=(0, -4, 0), chest=(0, -6, 0), neck=(0, 4, 0), head=(0, 6, 0), rh=(.52, .76, -.10), rhp=(1, .2, .7), lh=(-.52, .74, -.08), lhp=(-1, .2, .7),
             rf=(.20, .27, .22), rfr=(-14, 0, 0), rfp=(.35, .1, -1), lf=(-.20, .27, .06), lfr=(14, 0, 0), lfp=(-.35, .1, -1), tail1=(0, 0, 0), tail2=(0, 0, 0), tail3=(0, 0, 0))
    strike = put(S, at=(0, .88, -.02), hips=(0, 2, 0), chest=(0, 0, 0), head=(0, 4, 0), rh=(.72, 1.76, -.12), rhp=(.6, -.6, .5), rhd=(.1, 1, -.1), lh=(-.72, 1.76, -.12), lhp=(-.6, -.6, .5), lhd=(-.1, 1, -.1), tail1=(14, 0, 0), tail2=(16, 6, 0))
    wind = put(S, at=(0, .82, .10), hips=(0, -8, 0), chest=(0, -10, 0), head=(0, 16, 0), rh=(.84, .98, -.10), rhp=(.4, -.1, 1), lh=(-.84, .96, -.10), lhp=(-.4, -.1, 1), tail1=(-10, 8, 0), tail2=(-14, 8, 0))
    after = put(S, at=(0, .81, -.10), hips=(0, -14, 0), chest=(6, -16, 0), head=(-6, 22, 0), rh=(.18, 1.06, -.80), rhp=(1, .1, .3), lh=(-.18, .98, -.78), lhp=(-1, .1, .3), tail1=(-10, 14, 0), tail2=(-16, 12, 0))
    hurt = put(S, at=(0, .88, .16), hips=(14, 8, 0), chest=(16, 14, 0), head=(0, 22, 0), rh=(.40, 1.80, -.12), rhp=(1, -.4, .3), rhd=(.1, 1, 0), lh=(-.62, 1.40, -.30), lhd=(-.5, .4, -.8), tail1=(0, 14, 0), tail2=(0, 20, 0))
    wk = [(t, put(p, tail1=(8 * np.sin(2 * np.pi * t), 0, 0), tail2=(12 * np.sin(2 * np.pi * t - .8), 4, 0), tail3=(14 * np.sin(2 * np.pi * t - 1.6), 6, 0))) for t, p in walk(S, stride=.62, lift=.12, bob=.03, twist=8, swing=.12, foot=1.8, wide=.19)]
    sag = put(S, at=(0, .44, .08), hips=(0, -20, 6), spine=(0, -24, 0), chest=(0, -30, 6), head=(10, -10, 10), rh=(.60, .20, -.40), lh=(-.60, .18, -.36), rf=(.32, .27, .20), lf=(-.32, .27, .10), tail1=(14, 30, 0), tail2=(16, 6, 0))
    melt = put(sag, at=(0, -.02, .08), hips=(0, -60, 8), chest=(0, -20, 6), head=(20, 10, 14), rh=(.74, .04, -.50), lh=(-.72, .04, -.46), rf=(.44, .10, .26), lf=(-.44, .10, .20), tail1=(24, 70, 0), tail2=(20, -20, 0))
    standard(F, S, wind, strike, key=7.5 / 12, after=after, hurt=[(0, S), (.4, hurt), (1, S)], dead=[(0, hurt), (.25, S), (.55, sag), (.80, melt), (1, melt)])
    table(F, 'WALK', wk, sub=1, loop=True)
    F.meta = {'raw': 'bubba_bubba', 'frames': [8, 18, 12, 8, 21, 0], 'strike': 8, 'limit': 11000, 'ramps': [['gray', 'blue']]}
    return F


@figure
def biclops():
    r, par = joints(hip=.52, hw=.130, torso=.62, sh=.330, up=.36, fore=.34, knee=.30, kw=.155, ankle=.090, aw=.165, neck=.000, nz=-.115, spread=.34, extra={'head2': ('neck', (-.150, 1.24, -.125))})
    r['head'] = np.array([.165, 1.17, -.160])
    F = Fig('biclops', r, par, tris=10000, h=.0135)
    SK, LT, DK, HR = (.305, .275, .170), (.40, .36, .23), (.16, .13, .07), (.040, .034, .032)
    B = Part('body', 'skin', .48, tint=0)
    kit.trunk(B, r, w=.215, d=.180, chest=.270, cd=.190, belly=.13, col=SK, lit=LT, muscle=.7, neck=.130, traps=.7)
    B.el('spine', (0, .72, -.09), (.225, .165, .165), SK, .06)
    kit.limbs(B, r, arm=.112, fore=.092, thigh=.128, calf=.092, col=SK, lit=LT, muscle=1.0, ankle=.068, wrist=.060)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.75, SK, 'fist')
        kit.foot(B, r, S, .27, .088, SK, 'toes')
    for hb in ('head', 'head2'):
        h = r[hb]
        o = h + [0, .125, -.010]
        B.rc('neck', [h[0] * .8, 1.05, -.03], h + [0, .06, 0], .115, .095, SK, .05)
        B.el(hb, o, (.112, .118, .114), SK, .03).el(hb, o + [0, .034, -.075], (.088, .022, .036), LT, .016).el(hb, o + [0, -.062, -.050], (.078, .048, .066), SK, .025).el(hb, o + [0, -.092, -.090], (.042, .024, .028), LT, .016)
        B.el(hb, o + [0, -.022, -.112], (.028, .026, .030), LT, .012)
        B.el(hb, o + [0, .006, -.104], (.072, .020, .026), DK, .006, op='-').el(hb, o + [0, .006, -.092], (.062, .019, .016), (1.0, .12, .06), .002, tint=-1)
        B.el(hb, o + [0, -.062, -.118], (.044, .009, .022), DK, .003, op='-', tint=-1)
        for s in (-1, 1):
            B.rc(hb, o + [s * .024, -.070, -.112], o + [s * .026, -.038, -.120], .0085, .002, (.80, .76, .58), .001, tint=-1)
            B.el(hb, o + [s * .100, -.010, .010], (.018, .034, .022), SK, .010)
    B.paint = lambda v, n, c, a: stain(v, c * (1 - .28 * step(.03, 0, np.abs(fbm(v * 13 + 50) - .5))[:, None]), DK, .56, .72, 6, amount=.5)
    F.bake(B, soft=.014)
    H = Part('hair', 'hair', .8, tint=1)
    rng = np.random.default_rng(4)
    for hb in ('head', 'head2'):
        o = r[hb] + [0, .125, -.010]
        H.el(hb, o + [0, .036, .026], (.120, .104, .114), HR, .02)
        for i in range(13):
            a = (i / 12 - .5) * 3.5
            d = np.array([np.sin(a), 0, np.cos(a)])
            ln = rng.uniform(.34, .52)
            H.chain(hb, [[*(o + d * .085 + [0, .050, 0]), .042], [*(o + d * .150 + [0, -.060, .02]), .044], [*(o + d * .150 + [0, -ln * .62, .05]), .028], [*(o + d * .150 + [0, -ln, .05]), .006]], HR, .020)
    H.paint = lambda v, n, c, a: c * (.5 + 1.1 * fbm(v * np.array([40, 4, 40.])))[:, None]
    F.bake(H)
    F.bake(kit.skirt(r, 'loin', 'leather', (.23, .060, .045), .60, .28, .225, .240, .190, .205, z=-.015, thick=.014, tint=2, ragged=.08, fold=kit.pleats(8, .010, .56, .30), rough=.55))
    F.bake(kit.belt(r, .615, .235, .200, (.30, .11, .08), .026, (.40, .30, .18)))
    g = r['grip.L']
    F.bake(Part('haft', 'wood', .55, res=.8).rc('hand.L', g + [0, 0, .74], g + [0, 0, -.34], .021, .023, (.29, .12, .08), .005))
    F.blade('hand.L', [(.10, .024, 1), (.34, .024, 1), (.40, .10, .8), (.50, .22, .2), (.56, .30, 0), (.40, .36, 0), (.22, .37, 0), (.04, .33, 0), (-.04, .27, 0), (.06, .20, .3), (.11, .10, .8)], g, (90, 0, 0), .016, (.33, .34, .36))
    F.blade('hand.L', [(.12, -.022, 1), (.11, -.07, .8), (.16, -.17, 0), (.24, -.12, 0), (.34, -.16, 0), (.32, -.07, .8), (.32, -.022, 1)], g, (90, 0, 0), .015, (.31, .32, .34))
    d = np.array([-.97, -.06, -.22]) / np.linalg.norm([-.97, -.06, -.22])
    lg = np.array([-.28, .47, -.36])
    S = dict(at=(0, .49, .04), hips=(0, 0, 0), chest=(0, -2, 0), neck=(0, 0, 0), head=(4, 2, 0), head2=(-4, 4, 0), lg=lg, lhd=d, lhp=(-1, .3, .6), rg=lg - d * .60, rhd=d, rhp=(1, .3, .6),
             rf=(.19, .090, .06), rfr=(-20, 0, 0), rfp=(.4, 0, -1), lf=(-.18, .090, -.08), lfr=(16, 0, 0), lfp=(-.4, 0, -1))
    dw = np.array([-.70, .66, .20]) / np.linalg.norm([-.70, .66, .20])
    lw = np.array([-.42, 1.02, -.24])
    wind = put(S, at=(0, .50, .08), hips=(8, 0, 0), chest=(22, 2, 0), head=(-14, 4, 0), head2=(-20, 4, 0), lg=lw, lhd=dw, rg=lw - dw * .52, rhd=dw)
    ds = np.array([-.30, -.02, -.95]) / np.linalg.norm([-.30, -.02, -.95])
    ls = np.array([-.10, .86, -.58])
    strike = put(S, at=(0, .46, -.04), hips=(-8, -4, 0), chest=(-16, -12, 0), head=(14, 12, 0), head2=(10, 14, 0), lg=ls, lhd=ds, lhp=(-1, .2, .3), rg=ls - ds * .36, rhd=ds)
    b = {k: v for k, v in S.items() if k not in ('rg', 'rhd')}
    b['rh'] = (.42, .60, -.24)
    hurt = dict(put(b, at=(0, .52, .12), hips=(0, 6, 0), chest=(0, 10, 0), head=(0, 14, 0), head2=(0, 16, 0), rh=(.72, .92, -.06), lg=(-.58, .86, -.12), lhd=(-.05, 1, .10)))
    standard(F, S, wind, strike, key=7.5 / 16, wk=dict(stride=.40, lift=.08, bob=.02, twist=10, hold=True, foot=1.6, wide=.17), dead=fall(b, 'back', flat=.24, spread=.62, legs=.24))
    table(F, 'GOTHIT', [(0, b), (.4, hurt), (1, b)], sub=2)
    F.meta = {'raw': 'byclps_byclps', 'frames': [10, 11, 16, 6, 16, 0], 'strike': 8, 'limit': 12000, 'ramps': [['yellow'], ['gray'], ['beige', 'red']]}
    return F


@figure
def flesh_thing():
    """Limbs and a head grown together wrongly; one leg stands in a bound block, a sting rises from the shoulder."""
    r, par = joints(hip=.66, hw=.120, torso=.44, sh=.200, up=.36, fore=.36, knee=.36, kw=.150, ankle=.090, aw=.150, neck=.02, nz=-.10, spread=.55,
                    extra={'t1': ('chest', (.10, 1.16, .06)), 't2': ('t1', (.32, 1.62, .06)), 't3': ('t2', (.28, 2.08, .02)), 't4': ('t3', (.04, 2.34, -.04)), 'xa': ('chest', (-.16, 1.02, -.08)), 'xb': ('xa', (-.44, .98, -.22)), 'ya': ('spine', (-.14, .82, -.06)), 'yb': ('ya', (-.40, .74, -.18))})
    r['neck'], r['head'] = np.array([-.16, 1.18, -.08]), np.array([-.40, 1.28, -.16])
    F = Fig('flesh_thing', r, par, tris=11000, h=.0135)
    PK, LT, DK, WH = (.56, .30, .30), (.76, .58, .57), (.26, .085, .090), (.80, .80, .79)
    B = Part('flesh', 'plain', .38, tint=0)
    B.el('chest', (.02, 1.02, .0), (.205, .200, .165), PK, .07).el('spine', (0, .82, .06), (.155, .165, .150), PK, .07).el('hips', (0, .64, .16), (.185, .160, .200), PK, .07)
    B.chain(['chest', 'neck', 'head'], [[-.04, 1.12, -.03, .125], [-.18, 1.19, -.09, .095], [-.32, 1.27, -.14, .080], [-.42, 1.34, -.17, .070]], PK, .04)
    o = np.array([-.47, 1.42, -.20])
    B.el('head', o, (.135, .150, .145), PK, .03).el('head', o + [0, -.085, -.075], (.080, .060, .070), PK, .03)
    kit.limbs(B, r, arm=.074, fore=.060, thigh=.100, calf=.070, col=PK, lit=PK, muscle=.9, ankle=.048, wrist=.042)
    kit.hand(B, r, 'R', 1.80, PK, 'claw', claw=.3, claw_col=(.62, .55, .44))
    kit.hand(B, r, 'L', 1.60, PK, 'claw', claw=.3, claw_col=(.62, .55, .44))
    kit.foot(B, r, 'R', .22, .062, PK, 'toes')
    f = r['foot.L']
    B.rc('shin.L', lerp(r['shin.L'], f, .3), f + [0, .02, 0], .085, .080, PK, .02)
    for a, b, e, w in (('xa', 'xb', (-.70, 1.04, -.36), .066), ('ya', 'yb', (-.62, .80, -.32), .048)):
        e = np.array(e)
        limb(B, [a, b], [[*r[a], w], [*r[b], w * .78], [*e, w * .60]], PK, 1.2, k=.02)
        for i in range(4):
            q = e + [-.055 - .02 * (i % 2), .05 - .034 * i, -.050]
            B.rc(b, e, q, w * .42, w * .30, PK, .010).rc(b, q, q + [-.045, -.012, -.030], w * .28, w * .10, LT, .005)
    T = [[.06, 1.08, .04, .150], [.10, 1.16, .06, .135], [.24, 1.36, .07, .110], [.32, 1.62, .06, .094], [.33, 1.86, .05, .082], [.28, 2.08, .02, .074], [.17, 2.26, -.01, .070], [.04, 2.34, -.04, .078], [-.03, 2.34, -.06, .070]]
    B.chain(['chest', 't1', 't1', 't2', 't2', 't3', 't3', 't4'], T, PK, .02)
    L = Line(T)

    ways = [L] + [Line([[*q, 0] for q in w]) for w in (
        [r['upper_arm.R'], r['forearm.R'], r['hand.R']], [r['upper_arm.L'], r['forearm.L'], r['hand.L']], [r['xa'], r['xb'], (-.70, 1.04, -.36)], [r['ya'], r['yb'], (-.62, .80, -.32)],
        [r['thigh.R'], r['shin.R'], r['foot.R']], [r['thigh.L'], r['shin.L'], r['foot.L']], [(0, 1.10, 0), (0, .85, .04), (0, .62, .17)], [(-.04, 1.12, -.03), (-.30, 1.26, -.13), (-.46, 1.38, -.18), (-.58, 1.62, -.30)])]

    def coil(p):
        """Folds like intestines: they ring whichever limb is nearest."""
        at, far = None, None
        for w in ways:
            a = w.along(p)
            at, far = (a, w.far) if at is None else (np.where(w.far < far, a, at), np.minimum(w.far, far))
        return np.sin(at * 33 + 3.4 * (fbm(p * 5 + 8) - .5))

    B.cut = lambda p, d: d - .018 * np.abs(coil(p)) ** .6 + .007

    def paint(v, n, c, a):
        g = np.abs(coil(v))[:, None]
        m = step(.0, .30, g)
        c = (np.array(DK) * .35 + np.array(PK) * .65) * (1 - m) + c * m
        c = c + (np.array(LT) - c) * step(.66, 1.0, g) * step(.30, .62, fbm(v * 8))[:, None] * .95
        w = step(.085, .055, np.linalg.norm((v - [.08, 1.10, -.12]) * [1.5, .55, 1], axis=1))[:, None]          # a wound that never closed
        return c * (1 - w) + np.array([.40, .03, .03]) * w
    B.paint = paint
    F.bake(B, soft=.012)
    K = Part('sting', 'bone', .25, tint=1).chain('t4', [[-.02, 2.34, -.06, .062], [-.14, 2.32, -.08, .056], [-.29, 2.24, -.11, .036], [-.42, 2.08, -.14, .003]], WH, .015)
    F.bake(K)
    E = Part('eye', 'plain', .2, tint=-1, res=.8).el('spine', (-.03, .84, -.105), (.036, .034, .026), (.55, .58, .62), .003).el('spine', (-.03, .84, -.128), (.016, .016, .010), (.10, .10, .22), .002).el('head', o + [-.02, .02, -.140], (.026, .015, .012), (.70, .62, .50), .002)
    F.bake(E, ao=False)
    V = Part('block', 'wood', .6, tint=2)
    V.add('foot.L', lambda p: np.maximum.reduce([np.abs(p[..., 0] - f[0]) - .098, np.abs(p[..., 1] - .072) - .072, np.abs(p[..., 2] - f[2] + .02) - .105]), (.38, .10, .06), .0, tint=2, lo=np.array([f[0] - .13, -.02, f[2] - .15]), hi=np.array([f[0] + .13, .17, f[2] + .12]))
    V.paint = lambda v, n, c, a: np.where((np.abs(v[:, 1:2] - .072) > .052) | (np.abs(np.abs(v[:, 0:1] - f[0]) - .088) < .012), np.array([.50, .33, .22]), c * (.6 + .7 * fbm(v * np.array([6, 30, 6.])))[:, None])
    F.bake(V)
    S = dict(at=(0, .63, .06), hips=(0, -6, 0), spine=(0, 0, 0), chest=(0, 0, 0), neck=(0, 0, 0), head=(0, 4, 0), rh=(.62, .62, -.22), rhp=(.7, .4, .7), lh=(-.50, .56, -.36), lhp=(-1, .2, .6), rf=(.17, .090, -.06), rfp=(.4, 0, -1), lf=(-.15, .090, .06), lfp=(-.4, 0, -1),
             t1=(0, 0, 0), t2=(0, 0, 0), t3=(0, 0, 0), t4=(0, 0, 0), xa=(0, 0, 0), xb=(0, 0, 0), ya=(0, 0, 0), yb=(0, 0, 0))

    def squirm(p, ph, a=1.0):
        s1 = np.sin
        return put(p, t1_=(0, 3 * a * s1(ph), 2 * a * s1(ph + .5)), t2_=(0, 5 * a * s1(ph - .7), 4 * a * s1(ph)), t3_=(0, 6 * a * s1(ph - 1.4), 5 * a * s1(ph - .8)), t4_=(8 * a * s1(ph), 8 * a * s1(ph - 2), 0), xa_=(0, 0, 7 * a * s1(ph)), xb_=(10 * a * s1(ph - .8), 0, 8 * a * s1(ph - .5)),
                   ya_=(0, 0, 8 * a * s1(ph + 2)), yb_=(12 * a * s1(ph + 1), 0, 9 * a * s1(ph + 1.5)), head_=(4 * a * s1(ph), 3 * a * s1(ph + 1), 4 * a * s1(ph)), rh_=(0, .03 * a * s1(ph), .03 * a * np.cos(ph)))
    table(F, 'STAND', [(t, squirm(S, 2 * np.pi * t)) for t in cyc()], sub=1, loop=True, length=3.0)
    table(F, 'WALK', [(t, squirm(p, 2 * np.pi * t, 1.4)) for t, p in walk(S, stride=.36, lift=.07, bob=.03, twist=9, swing=.06, foot=1.0, wide=.16)], sub=1, loop=True)
    wind = put(S, at=(0, .64, .12), hips=(0, 4, 0), chest=(0, 8, 0), t1=(0, 12, 0), t2=(0, 20, 0), t3=(0, 26, 0), t4=(0, 20, 0), rh=(.66, .84, .0), xa=(-20, 0, -20), ya=(-20, 0, -20))
    strike = put(S, at=(0, .62, -.02), hips=(0, -10, 0), chest=(0, -10, 0), head=(0, 12, 0), t1=(0, -26, 0), t2=(0, -44, 0), t3=(0, -46, 0), t4=(0, -30, 0), rh=(.40, .74, -.56), xa=(30, 0, 10), xb=(20, 0, 0), ya=(30, 0, 0))
    hurt = put(S, at=(0, .65, .14), hips=(0, 6, 0), chest=(8, 10, 0), head=(0, 16, 0), t1=(0, -14, -10), t2=(0, -34, -14), t3=(0, -46, 0), t4=(0, -50, 0), rh=(.66, .86, -.10))
    k = 7.5 / 15
    table(F, 'ATTACK', [(0, S), (k * .55, wind), (k * .78, wind), (k, strike), (k + .14, strike), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    heap = put(S, at=(0, .16, .06), hips=(0, -20, 6), spine=(0, -30, 0), chest=(0, -44, 8), neck=(0, -16, 0), head=(10, 14, 0), rh=(.62, .06, -.52), lh=(-.50, .06, -.62), rf=(.30, .090, -.04), lf=(-.28, .090, .06), t1=(0, -16, -30), t2=(0, -10, -44), t3=(0, 0, -50), t4=(0, 0, -30), xa=(20, 0, 18), ya=(20, 0, 24))
    table(F, 'DEATH', [(0, hurt), (.3, put(S, at=(0, .50, .10), chest=(0, -14, 6), t1=(0, 0, -20))), (.62, heap), (.8, put(heap, at=(0, .12, .06))), (1, put(heap, at=(0, .12, .06)))], sub=2)
    F.meta = {'raw': 'flesh_flesh', 'frames': [15, 24, 15, 6, 16, 0], 'strike': 8, 'limit': 13500, 'ramps': [['beige'], ['gray']]}
    return F


@figure
def reaper():
    r, par = joints(hip=.80, hw=.105, torso=.50, sh=.245, up=.31, fore=.29, knee=.44, kw=.130, ankle=.085, aw=.145, neck=.030, nz=-.040, spread=.36,
                    extra={'wing.L': ('chest', (-.09, 1.22, .13)), 'wing2.L': ('wing.L', (-.40, 1.86, .24)), 'tail1': ('hips', (0, .78, .12)), 'tail2': ('tail1', (0, .54, .30)), 'tail3': ('tail2', (0, .22, .44))})
    F = Fig('reaper', r, par, tris=10500, h=.0130)
    RD, LT, WG, DK = (.56, .105, .100), (.70, .24, .22), (.46, .080, .080), (.16, .03, .03)
    B = Part('body', 'skin', .38, tint=0)
    kit.trunk(B, r, w=.140, d=.105, chest=.215, cd=.145, col=RD, lit=LT, muscle=1.0, neck=.085, traps=1.0)
    kit.limbs(B, r, arm=.080, fore=.068, thigh=.112, calf=.078, col=RD, lit=LT, muscle=1.0, ankle=.052, wrist=.044)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.35, RD, 'fist')
        kit.foot(B, r, S, .23, .070, RD, 'claw', claw_col=(.62, .56, .44))
    o = r['head'] + [0, .090, -.01]
    B.el('head', o, (.088, .090, .098), RD, .03).el('head', o + [0, -.030, -.068], (.060, .044, .050), LT, .02).el('head', o + [0, .030, -.062], (.074, .018, .034), LT, .014).el('head', o + [0, -.066, -.045], (.050, .028, .044), RD, .016)
    B.el('head', o + [0, -.046, -.108], (.040, .013, .030), DK, .004, op='-', tint=-1).el('head', o + [0, -.012, -.116], (.018, .012, .012), DK, .006)
    for s in (-1, 1):
        B.el('head', o + [s * .038, .006, -.088], (.018, .010, .014), DK, .004, op='-').el('head', o + [s * .036, .006, -.081], (.014, .009, .010), (1.0, .82, .20), .001, tint=-1)
        B.chain('head', [[s * .070, o[1] + .045, o[2] + .02, .028], [s * .098, o[1] + .100, o[2] + .03, .018], [s * .108, o[1] + .155, o[2] + .03, .002]], RD, .012)   # ears
        for i in range(3):
            x = s * (.010 + .011 * i)
            B.rc('head', o + [x, -.036, -.108 + abs(x) * .5], o + [x, -.056, -.110 + abs(x) * .5], .0055, .001, (.86, .82, .66), .001, tint=-1)
    B.chain(['hips', 'tail1', 'tail2'], [[0, .80, .06, .052], [0, .78, .12, .044], [0, .54, .30, .032], [0, .22, .44, .022]], RD, .02).rc('tail3', (0, .22, .44), (0, .14, .62), .021, .014, RD, .008).el('tail3', (0, .145, .66), (.042, .014, .040), LT, .010)
    B.paint = lambda v, n, c, a: c * (1 - .36 * step(.03, 0, np.abs(fbm(v * 14 + 50) - .5))[:, None]) * (.80 + .3 * step(-.4, .8, n[:, 1:2]))
    F.bake(B, soft=.012)
    H = Part('horns', 'bone', .35, tint=1, res=.75)
    kit.horns(H, 'head', (.034, o[1] + .070, o[2] - .03), [(0, 0, 0), (.012, .055, -.010), (.026, .115, .010), (.024, .165, .045)], (.55, .47, .26), .016)
    F.bake(H)
    for S, s in SIDES:
        kit.wing(F, S, ('wing.', 'wing2.'), {'root': (.09, 1.22, .13), 'elbow': (.24, 1.54, .22), 'wrist': (.40, 1.86, .24), 'tips': [(.78, 1.12, .56), (.70, .62, .84), (.44, .40, .80)], 'heel': (.10, .90, .18)},
                 WG, thick=.007, tint=0, arm_col=LT, arm_r=.027, sag=.05, cols=8)
    g = r['grip.R']
    SH = [[0, 0, .90], [0, .030, .62], [0, .040, .30], [0, 0, 0], [0, -.050, -.30], [0, -.060, -.52]]
    F.bake(Part('snath', 'wood', .55, tint=1, res=.8).chain('hand.R', [[*(g + q), .017] for q in SH], (.35, .30, .17), .006))
    F.bake(Part('ring', 'metal', .4, .6, res=.7).rc('hand.R', g + [0, -.056, -.44], g + [0, -.060, -.55], .027, .027, (.36, .20, .16), .004))
    F.blade('hand.R', [(.46, -.02, 1), (.55, -.02, 1), (.60, .12, .8), (.615, .32, .6), (.57, .56, .4), (.44, .82, 0), (.470, .54, 0), (.470, .32, 0), (.44, .12, 0)], g + [0, -.058, 0], (90, -90, 0), .011, (.50, .51, .54), tint=2)
    F.scale(1.03, poses=True)
    d = np.array([.97, .20, -.10]) / np.linalg.norm([.97, .20, -.10])
    rg = np.array([.36, .74, -.24])
    S = dict(at=(0, .775, .02), hips=(0, 0, 0), chest=(0, 0, 0), head=(0, 2, 0), rg=rg, rhd=d, rhp=(1, .1, .7), lg=rg - d * .72, lhd=d, lhp=(-1, .1, .7), rf=(.15, .085, .06), rfr=(-14, 0, 0), rfp=(.3, 0, -1), lf=(-.15, .085, -.04), lfr=(14, 0, 0), lfp=(-.3, 0, -1),
             tail1=(0, 0, 0), tail2=(0, 0, 0), tail3=(0, 0, 0))
    W = dict(back=0, lean=0)
    dw = np.array([.30, .92, .25]) / np.linalg.norm([.30, .92, .25])
    rw = np.array([.44, 1.24, -.06])
    wind = put(S, at=(0, .78, .06), hips=(-8, 0, 0), chest=(-26, 4, 0), head=(26, 0, 0), rg=rw, rhd=dw, rhp=(1, .2, .1), lg=rw - dw * .54, lhd=dw, lhp=(-1, .1, .3), tail1=(10, 10, 0))
    ds = np.array([-.18, -.70, -.68]) / np.linalg.norm([-.18, -.70, -.68])
    rs = np.array([-.02, .74, -.50])
    strike = put(S, at=(0, .73, -.04), hips=(8, -12, 0), chest=(20, -22, 0), head=(-22, 26, 0), rg=rs, rhd=ds, rhp=(1, .1, .3), lg=rs - ds * .46, lhd=ds, lhp=(-1, .2, .2), tail1=(-10, 20, 0), tail2=(0, 26, 0))
    b = {k: v for k, v in S.items() if k not in ('lg', 'lhd')}
    b['lh'] = (-.38, .72, -.18)
    hurt = put(b, at=(0, .79, .12), chest=(0, 14, 0), head=(0, 18, 0), rg=(.58, 1.10, -.10), rhd=(.95, .10, .10), lh=(-.60, 1.08, -.10), tail1=(0, 10, 0))
    table(F, 'STAND', [(0, flap(S, 0, 0, **W)), (.5, flap(put(S, at_=(0, -.010, 0), chest_=(0, 2, 0), tail1=(8, 0, 0), tail2=(12, 0, 0)), 5, 5, **W))], sub=4, loop=True, length=2.8)
    table(F, 'WALK', [(t, flap(put(p, tail1=(8 * np.sin(2 * np.pi * t), 0, 0), tail2=(12 * np.sin(2 * np.pi * t - .8), 0, 0)), 3 + 5 * np.sin(2 * np.pi * t), 5 * np.sin(2 * np.pi * t - .8), **W)) for t, p in walk(S, stride=.52, lift=.09, bob=.025, twist=6, hold=True, foot=1.3, wide=.145)], sub=1, loop=True)
    k = 7.5 / 14
    table(F, 'ATTACK', [(0, flap(S, 0, 0)), (k * .55, flap(wind, 6, 10, back=-10)), (k * .75, flap(wind, 8, 12, back=-10)), (k, flap(strike, 24, 16, back=-4)), (k + .16, flap(strike, 18, 12, back=-4)), (1, flap(S, 0, 0))], sub=2, action=k)
    table(F, 'GOTHIT', [(0, flap(b, 0, 0)), (.4, flap(hurt, -14, 30, back=-24)), (1, flap(b, 0, 0))], sub=2)
    dead = fall(b, 'front', flat=.16, spread=.46, legs=.24)
    table(F, 'DEATH', [(t, flap(p, a, c)) for (t, p), (a, c) in zip(dead, [(0, 0), (-10, 20), (-20, 10), (-34, -10), (-34, -10)])], sub=2)
    F.meta = {'raw': 'reaper_reap', 'frames': [12, 10, 14, 6, 16, 0], 'strike': 8, 'limit': 12500, 'ramps': [['red', 'beige'], ['yellow'], ['gray']]}
    return F


@figure
def nakrul():
    ex = {'t1.L': ('chest', (-.19, 2.02, .26)), 't2.L': ('t1.L', (-.33, 2.42, .62)), 't3.L': ('t2.L', (-.36, 2.92, .74)), 't4.L': ('t3.L', (-.28, 3.14, .30)), 'w1.L': ('forearm.L', (-.70, 1.40, .0)), 'w2.L': ('w1.L', (-.86, 1.10, -.06))}
    r, par = joints(hip=1.18, hw=.165, torso=.88, sh=.400, up=.49, fore=.46, knee=.78, kw=.22, ankle=.36, aw=.24, neck=.120, nz=-.260, spread=.62, extra=ex)
    for S, s in SIDES:
        r['w1.' + S] = lerp(r['forearm.' + S], r['hand.' + S], .75) + [s * .04, 0, .02]
        r['w1.' + S] += [s * .05, .0, .0]
        r['w2.' + S] = r['w1.' + S] + [s * .20, -.40, .02]
    F = Fig('nakrul', r, par, tris=14500, h=.0175)
    RD, LT, FL, DK, TN = (.47, .095, .090), (.58, .19, .165), (.68, .43, .33), (.15, .04, .04), (.175, .070, .068)
    B = Part('body', 'skin', .36, tint=0)
    kit.trunk(B, r, w=.270, d=.205, chest=.350, cd=.235, col=RD, lit=LT, muscle=.45, neck=.165, traps=1.4)
    B.el('spine', (0, 1.42, .0), (.255, .26, .195), RD, .08)
    B.el('chest', (0, 1.94, .12), (.32, .22, .20), RD, .08)
    kit.limbs(B, r, arm=.136, fore=.116, col=RD, lit=LT, muscle=1.0, legs=False, wrist=.076)
    digi(F, B, r, (.215, .780, -.160), (.230, .340, .130), (.240, -.020), .200, .132, RD, LT, (.40, .39, .38), size=2.25)
    for S, s in SIDES:
        kit.hand(B, r, S, 2.35, RD, 'claw', claw=.45, claw_col=(.46, .42, .36))
        a, b = r['forearm.' + S], r['hand.' + S]
        for i in range(3):                                          # plates at shoulder, elbow and knee
            B.el('upper_arm.' + S, r['upper_arm.' + S] + [s * (.055 + .022 * i), .045 - .085 * i, 0], (.150 - .012 * i, .070, .165 - .010 * i), LT, .018)
        B.rc('forearm.' + S, a + [s * .02, -.01, .05], a + [s * .10, .07, .19], .046, .004, (.44, .38, .24), .015, tint=2)
        B.el('shin.' + S, r['shin.' + S] + [0, .01, -.09], (.075, .095, .045), LT, .02)
    o = r['head'] + [0, .130, -.05]
    B.rc('neck', r['neck'] + [0, -.04, .06], o, .185, .130, RD, .06).el('head', o, (.170, .155, .185), RD, .04).el('head', o + [0, .045, -.105], (.148, .036, .060), LT, .02).el('head', o + [0, -.055, -.105], (.112, .078, .095), RD, .03)
    B.el('head', o + [0, -.066, -.185], (.078, .030, .044), DK, .006, op='-', tint=-1)
    for s in (-1, 1):
        B.el('head', o + [s * .078, .004, -.168], (.036, .020, .026), DK, .006, op='-').el('head', o + [s * .074, .004, -.157], (.028, .017, .018), (1.0, .78, .20), .002, tint=-1)
        for i in range(3):
            B.rc('head', o + [s * (.012 + .016 * i), -.046, -.206], o + [s * (.012 + .016 * i), -.088, -.210], .011, .002, (.84, .80, .64), .001, tint=-1)

    def hide(v, n, c, a):
        c = c * (1 - .55 * step(.035, 0, np.abs(fbm(v * 8 + 50) - .5))[:, None])
        # raw, pale flesh over the breast, the shoulders and the hips
        m = step(.44, .62, fbm(v * 4.6 + 21)) * np.maximum(step(1.90, 2.02, v[:, 1]) * step(.10, .20, np.abs(v[:, 0])) * (np.abs(v[:, 0]) < .50), step(1.04, 1.12, v[:, 1]) * step(1.32, 1.24, v[:, 1]) * step(.10, .16, np.abs(v[:, 0])))
        belly = step(.25, .15, np.abs(v[:, 0])) * step(1.12, 1.24, v[:, 1]) * step(1.92, 1.74, v[:, 1]) * (n[:, 2] < -.2)
        c = c + (np.array(FL) - c) * m[:, None] * .85
        return c + (np.array([.34, .12, .11]) * (.6 + .8 * np.abs(np.sin(v[:, 1:2] * 42 + 6 * np.abs(v[:, 0:1])))) - c) * belly[:, None] * .8
    B.paint = hide
    F.bake(B, soft=.016)
    T = Part('tentacles', 'skin', .34, tint=3)
    lines = []
    for S, s in SIDES:
        q = [[s * .16, 1.94, .18, .105], [s * .19, 2.02, .26, .088], [s * .29, 2.20, .48, .076], [s * .33, 2.42, .62, .069], [s * .36, 2.68, .73, .063], [s * .36, 2.92, .74, .058], [s * .33, 3.10, .56, .052], [s * .28, 3.14, .30, .047], [s * .24, 3.10, .10, .043]]
        T.chain(['chest', 't1.' + S, 't1.' + S, 't2.' + S, 't2.' + S, 't3.' + S, 't3.' + S, 't4.' + S], q, TN, .012)
        lines.append(Line(q))
        a, b = r['w1.' + S], r['w2.' + S]
        q = [[*lerp(r['forearm.' + S], a, .6), .056], [*a, .050], [*(lerp(a, b, .5) + [s * .05, 0, 0]), .046], [*b, .040], [*(b + [s * .05, -.26, .0]), .031], [*(b + [-s * .02, -.52, -.04]), .005]]
        T.chain(['forearm.' + S, 'w1.' + S, 'w1.' + S, 'w2.' + S, 'w2.' + S], q, TN, .010)
        lines.append(Line(q))
    for i, (x, dx) in enumerate(((-.075, -.10), (-.045, -.03), (-.015, -.05), (.015, .04), (.045, .02), (.075, .11))):       # a beard of feelers
        T.chain('head', [[x, o[1] - .100, o[2] - .165, .030], [x + dx * .7, o[1] - .200, o[2] - .260, .025], [x + dx * 1.4, o[1] - .320 - .03 * (i % 2), o[2] - .250, .018], [x + dx * 2.0, o[1] - .420 - .04 * (i % 3), o[2] - .310, .003]], TN, .008)

    def ringed(p, d):
        w = np.min([q.along(p) + 1e3 * (np.sign(q.L[0, 0]) * p[..., 0] < 0) for q in lines[::2]], axis=0) if p[..., 1].max() > 1.9 else np.min([q.along(p) + 1e3 * (np.sign(q.L[0, 0]) * p[..., 0] < 0) for q in lines[1::2]], axis=0)
        return d + .010 * np.abs(np.sin(np.minimum(w, 50) * 32))
    T.cut = ringed
    T.paint = lambda v, n, c, a: c * (.55 + .75 * a)[:, None]
    F.bake(T)
    for S, s in SIDES:
        at = np.array([s * .24, 3.10, .10])
        F.bake(Part('socket', 'metal', .4, .6, tint=2, res=.8).rc('t4.' + S, at + [0, .01, .05], at + [0, -.01, -.06], .055, .044, (.38, .37, .33), .006))
        F.blade('t4.' + S, [(.03, .050, 1), (.20, .070, .8), (.40, .030, .5), (.58, -.070, .2), (.72, -.200, 0), (.55, -.140, 0), (.38, -.060, 0), (.20, -.030, 0), (.10, -.060, 0), (.03, -.040, 1)], at, (90, 0, 0), .017, (.42, .43, .46), tint=2)
    F.scale(1.02, poses=True)
    S = dict(at=(0, 1.10, .06), hips=(0, -4, 0), spine=(0, -4, 0), chest=(0, -4, 0), neck=(0, 2, 0), head=(0, 4, 0), rh=(.80, 1.34, -.26), rhp=(1, .1, .8), lh=(-.80, 1.34, -.22), lhp=(-1, .1, .8),
             rf=(.26, .34, .28), rfr=(-14, 0, 0), rfp=(.35, .1, -1), lf=(-.26, .34, .06), lfr=(12, 0, 0), lfp=(-.35, .1, -1))
    TT = ['%s.%s' % (k, q) for k in ('t1', 't2', 't3', 't4', 'w1', 'w2') for q in 'LR']
    S.update({k: (0, 0, 0) for k in TT})
    S.update({'t1.R': (0, 6, 0), 't2.R': (0, 10, 0), 't3.R': (0, 8, 0), 't1.L': (0, -10, 0), 't2.L': (0, -16, -8), 't3.L': (0, -10, 0), 'head': (0, 14, 0), 'neck': (0, 8, 0)})

    def lash(p, right=(0, 0, 0, 0), left=(0, 0, 0, 0), wr=(0, 0), wl=(0, 0)):
        """How far each stretch of the two great tentacles and of the two whips is bent, + = up and back."""
        o = dict(p)
        for q, v, w in (('R', right, wr), ('L', left, wl)):
            for i, x in enumerate(v):
                o['t%d.%s' % (i + 1, q)] = (0, x, 0)
            for i, x in enumerate(w):
                o['w%d.%s' % (i + 1, q)] = (0, x, 0)
        return o

    def sway(p, ph, a=1.0):
        o = dict(p)
        for k in TT:
            i, s = int(k[1]), 1 if k[-1] == 'R' else -1
            e, f = o[k], ph - i * .8 + (0 if s > 0 else 1.6)
            m = (3.5 if k[0] == 't' else 9) * a
            o[k] = (e[0] + m * np.sin(f), e[1] + m * np.cos(f), e[2])
        return o
    table(F, 'STAND', [(t, sway(put(S, at_=(0, -.014 * (1 - np.cos(2 * np.pi * t)) / 2, 0), chest_=(0, 1.5 * np.sin(2 * np.pi * t), 0)), 2 * np.pi * t)) for t in cyc()], sub=1, loop=True, length=3.2)
    table(F, 'WALK', [(t, sway(p, 2 * np.pi * t, 1.6)) for t, p in walk(S, stride=.74, lift=.15, bob=.04, twist=8, swing=.16, foot=2.6, wide=.25)], sub=1, loop=True)
    wind = lash(put(S, at=(0, 1.13, .12), hips=(0, 2, 0), chest=(-16, 6, 0), head=(12, 6, 0), rh=(.92, 1.72, .10), lh=(-.70, 1.40, -.44)), (14, 16, 10, 10), (4, 6, 0, 0), (30, 20), (0, 0))
    strike = lash(put(S, at=(0, 1.05, -.06), hips=(0, -12, 0), chest=(20, -12, 0), head=(-18, 18, 0), rh=(.16, 1.60, -.98), rhp=(1, .1, .3), lh=(-.92, 1.44, .12)), (-18, -26, -30, -14), (-10, -14, -16, -8), (-70, -20), (20, 10))
    hurt = lash(put(S, at=(0, 1.14, .18), hips=(0, 6, 0), chest=(0, 14, 0), head=(0, 22, 0), rh=(.96, 1.68, -.18), lh=(-.96, 1.70, -.24)), (12, 14, 14, 10), (10, 10, 16, 14), (-20, -10), (-40, -10))
    k = 7.5 / 16
    table(F, 'ATTACK', [(0, S), (k * .55, wind), (k * .76, wind), (k, strike), (k + .15, strike), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    kneel = lash(put(S, at=(0, .62, .10), hips=(0, -16, 6), spine=(0, -18, 0), chest=(0, -22, 6), head=(0, -4, 8), rh=(.80, .40, -.50), lh=(-.76, .36, -.50), rf=(.40, .34, .24), lf=(-.40, .34, .10)), (10, 20, 20, 20), (-6, -10, -20, -20), (-30, -20), (-30, -20))
    melt = lash(put(kneel, at=(0, .10, .10), hips=(0, -60, 8), spine=(0, -14, 0), chest=(0, -8, 6), head=(16, 16, 12), rh=(.92, .08, -.60), lh=(-.88, .08, -.62), rf=(.56, .20, .30), lf=(-.56, .20, .24)), (30, 34, 20, 10), (40, 40, 10, 0), (-60, -10), (-60, -10))
    table(F, 'DEATH', [(0, hurt), (.25, put(hurt, at=(0, 1.08, .14))), (.52, kneel), (.80, melt), (1, melt)], sub=2)
    roar = lash(put(S, at=(0, 1.08, -.02), chest=(0, -2, 0), head=(0, 24, 0), rh=(1.02, 1.60, -.10), lh=(-1.02, 1.60, -.10)), (6, 10, 10, 10), (6, 10, 10, 10), (-20, -20), (-20, -20))
    table(F, 'SPECIAL', [(0, S), (.35, hurt), (.62, roar), (.80, roar), (1, S)], sub=2, action=.62)
    F.meta = {'raw': 'nkr_nkr', 'frames': [2, 6, 16, 3, 16, 16], 'strike': 8, 'limit': 17000, 'ramps': [['red'], ['orange', 'beige'], ['gray', 'yellow'], ['beige']]}
    return F
