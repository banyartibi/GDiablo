"""Hell: Diablo himself and the Sorcerer's Golem. The other monsters of levels 13-16 are the Caves' and Catacombs' families."""
import numpy as np

import kit
import pose
from kit import SIDES, joints, lerp
from mob import lizard_head, standard
from pose import breathe, put, table, walk
from sculpt import Fig, Part, fbm, stain, step

FIGURES = {}


def figure(fn):
    FIGURES[fn.__name__] = fn
    return fn


@figure
def diablo():
    r, par = joints(hip=1.16, hw=.130, torso=.74, sh=.375, up=.43, fore=.41, knee=.64, kw=.185, ankle=.125, aw=.205, neck=.055, nz=-.200, spread=.36)
    F = Fig('diablo', r, par, tris=14000, h=.0165)
    RD, LT, BN, BL, DK, HN = (.46, .085, .080), (.60, .150, .135), (.46, .41, .27), (.60, .54, .38), (.15, .03, .03), (.72, .66, .54)
    B = Part('body', 'skin', .34, tint=0)
    kit.trunk(B, r, w=.165, d=.140, chest=.330, cd=.225, col=RD, lit=LT, muscle=1.0, neck=.120, traps=.6)
    B.el('chest', (0, 1.72, .13), (.29, .24, .17), RD, .08).rc('neck', (0, 1.86, .0), r['head'] + [0, .08, .04], .165, .115, RD, .07)
    kit.limbs(B, r, arm=.124, fore=.100, thigh=.160, calf=.108, col=RD, lit=LT, muscle=1.0, ankle=.066, wrist=.058)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.95, RD, 'claw', claw=.75, claw_col=(.56, .50, .36))
        kit.foot(B, r, S, .33, .092, RD, 'toes')
        f = r['foot.' + S]
        for i in range(5):
            u = (i / 4 - .5) * 2
            B.rc('foot.' + S, (f[0] + s * .01 + u * .092, .050, f[2] - .30 + .03 * abs(u)), (f[0] + s * .01 + u * .100, .022, f[2] - .375 + .03 * abs(u)), .026, .003, (.56, .50, .36), .004)
    o = r['head'] + [0, .090, -.03]
    lizard_head(B, o, 1.62, RD, LT, eye=(1.0, .78, .12), ln=.92, open_=.65, teeth=(.86, .82, .68))
    for i in range(6):                                             # the crest over the skull
        z = o[2] - .16 + .085 * i
        B.rc('head', (0, o[1] + .075 + .030 * np.sin(i * .55), z), (0, o[1] + .185 + .070 * np.sin(np.pi * (i + 1) / 7), z + .055), .036, .003, LT, .014)
    for s in (-1, 1):
        B.chain('head', [[s * .085, o[1] + .06, o[2] - .10, .030], [s * .125, o[1] + .10, o[2] - .02, .024], [s * .150, o[1] + .17, o[2] + .06, .004]], RD, .02)

    def front(p):
        """1 on the pale plated front: broad over the chest, down to a point between the legs."""
        w = np.interp(p[..., 1], [1.02, 1.12, 1.30, 1.46, 1.62, 1.86, 1.96], [.0, .075, .125, .165, .285, .345, .30])
        e = np.abs(p[..., 0]) - w
        return step(.012, -.012, e) * step(-.02, -.06, p[..., 2]) * step(1.03, 1.06, p[..., 1]) * (p[..., 1] < 1.93 - .25 * step(.10, 0, np.abs(p[..., 0])))

    def groove(p):
        x, y = np.abs(p[..., 0]), p[..., 1]
        chest = np.sin((y - .30 * x) * 78 + 1.2)
        belly = np.sin((y + .9 * x * x / .1) * 62)
        return np.where(y > 1.44, chest, belly)

    def relief(p, d):
        m = front(p)
        sc = step(1.40, 1.60, p[..., 1]) * (1 - m)
        return d - m * (.016 + .011 * groove(p)) - .012 * sc * step(.48, .62, fbm(p * 15 + 5)) + .010 * m * step(.012, .0, np.abs(p[..., 0]))
    B.cut = relief

    def hide(v, n, c, a):
        k = step(.030, 0, np.abs(fbm(v * 9 + 50) - .5))[:, None]
        sc = step(.56, .44, fbm(v * 15 + 5))[:, None] * step(1.40, 1.60, v[:, 1:2])
        m = front(v)[:, None]
        red = c * (1 - .30 * k) * (1 - .50 * sc) * (.70 + .40 * step(-.5, .7, n[:, 1:2]))
        pale = np.array(BL) * (.42 + .62 * step(-.9, .7, groove(v)))[:, None] * (.8 + .3 * fbm(v * 24)[:, None]) * (.45 + .55 * a)[:, None]
        return red * (1 - m) + pale * m
    B.paint = hide

    def chan(v, q):
        m = front(v)[:, None]
        q = q * (1 - m)
        q[:, 1] += m[:, 0]
        return q
    B.tintmap = chan
    F.bake(B, soft=.014)
    H = Part('horns', 'bone', .30, tint=2, res=.85)
    for S, s in SIDES:
        a, b, c = r['upper_arm.' + S], r['forearm.' + S], r['hand.' + S]
        H.chain('chest', [[s * .150, 1.92, .16, .088], [s * .205, 2.16, .22, .072], [s * .285, 2.46, .27, .052], [s * .325, 2.76, .27, .032], [s * .325, 3.06, .22, .003]], HN, .02)            # the great pair on the back
        H.chain('chest', [[s * .400, 1.93, .02, .074], [s * .560, 2.01, .04, .062], [s * .670, 2.18, .03, .048], [s * .705, 2.41, .0, .032], [s * .640, 2.68, -.04, .003]], HN, .02)
        H.chain('upper_arm.' + S, [[*(lerp(a, b, .32) + [s * .06, 0, -.01]), .034], [*(lerp(a, b, .32) + [s * .190, .040, -.03]), .022], [*(lerp(a, b, .32) + [s * .255, .115, -.04]), .002]], HN, .012)
        H.chain('forearm.' + S, [[*(b + [s * .02, .0, .05]), .036], [*(b + [s * .07, .02, .16]), .022], [*(b + [s * .09, .08, .25]), .002]], HN, .012)
        H.chain('head', [[s * .110, o[1] + .02, o[2] - .02, .034], [s * .195, o[1] + .055, o[2] - .02, .032], [s * .235, o[1] - .030, o[2] - .07, .027], [s * .185, o[1] - .115, o[2] - .13, .018], [s * .120, o[1] - .105, o[2] - .19, .003]], HN, .012)   # rams' horns by the cheeks
        for i, (y, ln) in enumerate(((1.80, .34), (1.62, .36), (1.45, .32), (1.28, .34), (1.13, .34))):
            z = .270 if i < 2 else .205 if i == 2 else .170
            bn = 'chest' if i < 2 else 'spine' if i < 4 else 'hips'
            x = .11 if i < 3 else .13
            H.chain(bn, [[s * x, y, z - .04, .044], [s * (x + .07), y - .02, z + ln * .5, .032], [s * (x + .10), y + .10, z + ln, .002]], HN, .012)
        H.chain('hips', [[s * .15, 1.12, .02, .034], [s * .235, 1.12, .07, .024], [s * .275, 1.19, .12, .002]], HN, .012)
        W = kit.sock(r, 'bracer', S, ('upper_arm.', 'forearm.', 'hand.'), 'bone', BN, [(1.45, .083), (1.70, .080), (1.96, .074)], rough=.4, tint=1)
        W.cut = lambda p, d, b=b, c=c: d - .008 * np.sin(((p - b) @ (c - b)) / np.linalg.norm(c - b) * 95)
        F.bake(W)
    H.paint = lambda v, n, c, a: c * (.55 + .55 * step(.35, .62, fbm(v * np.array([12, 5, 12.]))))[:, None]
    F.bake(H)
    F.scale(1.13, poses=True)
    S = dict(at=(0, 1.10, .04), hips=(8, 0, 0), spine=(-4, 2, 0), chest=(-6, 0, 0), neck=(0, 0, 0), head=(4, 0, 0), rh=(.50, 1.60, -.46), rhp=(1, -.8, .5), lh=(-.34, 1.46, -.58), lhp=(-1, -.8, .4),
             rf=(.26, .125, .26), rfr=(-40, 0, 0), rfp=(.5, 0, -1), lf=(-.24, .125, -.16), lfr=(12, 0, 0), lfp=(-.3, 0, -1))
    go = put(S, at=(0, 1.11, 0), hips=(0, -8, 0), spine=(0, -4, 0), chest=(0, -6, 0), head=(0, 12, 0), rh=(.62, .92, -.10), lh=(-.62, .92, -.10), rhp=(1, .1, .7), lhp=(-1, .1, .7))
    up = put(S, at=(0, 1.12, .06), hips=(0, 0, 0), chest=(0, 6, 0), head=(0, 2, 0), rh=(.62, 1.72, -.22), rhp=(1, -.7, .2), lh=(-.62, 1.78, -.22), lhp=(-1, -.7, .2))
    out = put(S, at=(0, 1.08, -.04), hips=(0, -8, 0), chest=(0, -14, 0), head=(0, 14, 0), rh=(.30, 1.62, -.72), rhp=(1, -.3, .4), lh=(-.30, 1.62, -.72), lhp=(-1, -.3, .4))
    hurt = put(S, at=(0, 1.13, .12), hips=(0, 4, 0), spine=(0, 8, 0), chest=(0, 10, 0), head=(0, 20, 0), rh=(.98, 1.62, -.14), rhp=(.3, -.6, 1), lh=(-.94, 1.50, -.16), lhp=(-.3, -.6, 1))
    table(F, 'STAND', breathe(S, 2.5, .012), sub=4, loop=True, length=3.2)
    table(F, 'WALK', walk(go, stride=.72, lift=.13, bob=.03, twist=9, swing=.16, foot=1.8, wide=.20), sub=1, loop=True)
    k = 7.5 / 16
    table(F, 'ATTACK', [(0, S), (k * .60, up), (k * .80, up), (k, out), (k + .16, out), (1, S)], sub=2, action=k)
    table(F, 'GOTHIT', [(0, S), (.4, hurt), (1, S)], sub=2)
    gone = put(hurt, at=(0, 1.13, .10), spine=(0, 14, 0), chest=(0, 16, 0), head=(0, 34, 0), rh=(1.02, 1.80, -.10), lh=(-1.02, 1.74, -.10))
    kneel = put(S, at=(0, .74, .02), hips=(0, -26, 0), spine=(0, -12, 0), chest=(0, -14, 0), head=(0, 38, 0), rh=(.64, .26, -.46), rhp=(1, .3, .6), lh=(-.60, .26, -.46), lhp=(-1, .3, .6), rf=(.26, .125, .44), rfr=(-20, -36, 0), lf=(-.26, .125, -.22))
    # His end (plan item 153): 140 frames, 7 s. As in the original he stands with his head thrown back, his right hand flies up
    # to it and down again, eight times in 1996, here slower and weaker each time; then, what 1996 never showed, his knees
    # give way and he falls.
    high = put(gone, chest_=(8, 0, -4), rh=(.60, 2.16, -.10), rhp=(1, -.5, .1), lh=(-.98, 1.52, -.16), lhp=(-.3, -.6, 1))
    low = put(gone, at_=(0, -.05, 0), chest_=(-8, -6, 4), head_=(-6, -8, 0), rh=(.92, 1.10, -.18), rhp=(.6, -.1, 1), lh=(-.92, 1.10, -.16), lhp=(-.6, -.1, 1))
    beats = [(0, S), (.02, hurt), (.05, gone)]
    t = .10
    for i, wait in enumerate((.055, .055, .06, .065, .07)):
        weak = i * .11
        beats += [(t, pose.mix(high, low, weak)), (t + wait, pose.mix(low, high, weak * .5))]
        t += 2 * wait
    down = put(kneel, at=(0, .60, .06), hips=(0, -10, 0), chest=(0, -10, 0), head=(6, 10, 0), rf=(.26, .10, .52), rfr=(-20, -60, 0), lf=(-.26, .10, .48), lfr=(20, -60, 0), rh=(.62, .60, -.18), lh=(-.60, .56, -.18))
    lies = put(S, at=(0, .235, -.10), lie=(12, -86, 0), hips=(0, 0, 0), spine=(0, 0, 0), chest=(0, 4, 0), head=(30, 28, 0), rh=(.66, .98, -.16), rhp=(1, 0, .2), lh=(-.74, .52, -.14), lhp=(-1, 0, .2),
               rf=(.24, -.72, -.20), rfr=(-20, -60, 0), lf=(-.30, -.66, -.22), lfr=(20, -60, 0))
    beats += [(.80, put(down, lie=(0, 0, 0))), (.845, put(down, head=(0, -14, 0), chest=(0, -16, 0), lie=(2, -8, 0))), (.905, lies), (.925, put(lies, at_=(0, .03, 0), chest_=(0, 4, 0))), (.945, lies), (1, lies)]
    table(F, 'DEATH', beats, sub=3, length=7.0)
    table(F, 'SPECIAL', [(0, S), (.30, put(up, rh=(.66, 1.95, -.10), lh=(-.66, 1.95, -.10))), (.62, kneel), (.80, kneel), (1, S)], sub=2, action=.62)
    F.meta = {'raw': 'diablo_diablo', 'frames': [16, 6, 16, 6, 16, 16], 'strike': 8, 'dying': 140, 'limit': 14500, 'ramps': [['red'], ['yellow'], ['beige', 'gray']]}
    return F


@figure
def golem():
    r, par = joints(hip=.66, hw=.085, torso=.40, sh=.195, up=.225, fore=.215, knee=.375, kw=.100, ankle=.080, aw=.115, neck=.045, nz=-.055, spread=.38)
    F = Fig('golem', r, par, tris=7500, h=.0115)
    GR, LT = (.29, .29, .31), (.37, .37, .39)
    B = Part('stone', 'rock', .85, tint=0)
    kit.trunk(B, r, w=.120, d=.092, chest=.165, cd=.115, col=GR, lit=LT, muscle=1.0, neck=.066, traps=.6)
    kit.limbs(B, r, arm=.056, fore=.054, thigh=.082, calf=.066, col=GR, lit=LT, muscle=1.0, ankle=.050, wrist=.044)
    for S, s in SIDES:
        g = r['grip.' + S]
        B.el('hand.' + S, lerp(r['hand.' + S], g, .7), (.044, .056, .052), GR, .02)
        f = r['foot.' + S]
        B.rc('foot.' + S, (f[0], .055, f[2] + .02), (f[0] * 1.05, .042, f[2] - .115), .052, .046, GR, .02)
        B.el('upper_arm.' + S, r['upper_arm.' + S] + [s * .02, .012, 0], (.078, .066, .080), LT, .02)
    o = r['head'] + [0, .090, -.01]
    B.el('head', o + [0, .012, 0], (.096, .100, .106), GR, .03).el('head', o + [0, .012, -.072], (.066, .016, .030), LT, .012).el('head', o + [0, -.050, -.055], (.050, .034, .042), GR, .02)
    for s in (-1, 1):
        B.el('head', o + [s * .032, -.010, -.090], (.018, .010, .018), (.08, .08, .10), .004, op='-')

    def cut(p, d):
        # worn joints between the blocks, and flakes gone from the edges
        q = np.abs(fbm(p * 5.5 + 9) - .5)
        return d + .006 * step(.030, .0, q) + .010 * (fbm(p * 16) - .5)
    B.cut = cut
    B.paint = lambda v, n, c, a: c * (.55 + .75 * step(-.4, .9, n[:, 1:2])) * (1 - .30 * step(.030, 0, np.abs(fbm(v * 5.5 + 9) - .5))[:, None])
    F.bake(B)
    F.grade = (1.0, 1.18)
    F.scale(1.18, poses=True)
    S = dict(at=(0, .645, .02), hips=(0, -4, 0), spine=(0, -8, 0), chest=(0, -12, 0), neck=(0, -6, 0), head=(0, 10, 0), rh=(.33, .56, -.12), rhp=(1, .1, .8), lh=(-.34, .54, -.06), lhp=(-1, .1, .8),
             rf=(.14, .080, .06), rfr=(-14, 0, 0), rfp=(.2, 0, -1), lf=(-.14, .080, -.04), lfr=(14, 0, 0), lfp=(-.2, 0, -1))
    wind = put(S, at=(0, .65, .05), hips=(-6, 0, 0), spine=(0, 0, 0), chest=(-24, 2, 0), head=(24, 2, 0), rh=(.36, 1.06, .20), rhp=(1, -.3, .2), lh=(-.30, .74, -.28))
    strike = put(S, at=(0, .62, -.05), hips=(8, -10, 0), chest=(26, -20, 0), head=(-24, 24, 0), rh=(.04, .78, -.56), rhp=(1, .1, .3), lh=(-.42, .84, .14), lhp=(-.6, -.2, 1))
    broken = put(S, at=(0, .30, .06), hips=(0, -20, 8), chest=(0, -34, 10), head=(10, -10, 14), rh=(.40, .08, -.20), lh=(-.42, .08, -.12), rf=(.24, .080, .10), lf=(-.24, .080, .06))
    heap = put(S, at=(0, .06, .04), hips=(0, -30, 14), spine=(0, -20, 0), chest=(0, -40, 14), head=(30, -30, 24), rh=(.50, .05, -.16), lh=(-.46, .05, -.30), rf=(.30, .080, -.10), lf=(-.28, .080, .10))
    standard(F, S, wind, strike, key=7.5 / 12, wk=dict(stride=.46, lift=.07, bob=.02, twist=8, swing=.10, foot=1.1), dead=[(0, S), (.25, broken), (.55, heap), (1, put(heap, at=(0, -.22, .04), rh=(.50, -.20, -.16), lh=(-.46, -.20, -.30), rf=(.30, -.20, -.10), lf=(-.28, -.20, .10)))])
    table(F, 'SPECIAL', [(0, put(heap, at=(0, -.22, .04))), (.35, heap), (.7, broken), (1, S)], sub=2)
    F.meta = {'raw': 'golem_golem', 'frames': [0, 16, 12, 0, 12, 20], 'strike': 7, 'ramps': [['gray']]}
    return F
