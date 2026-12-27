"""The Cathedral's monsters (levels 1-4), sculpted and posed after the original's sprites."""
import numpy as np

import kit
from kit import SIDES, joints, lerp
from mob import beast, blob, claw_paint, disc, gore, mouth, rise, ribs, roll_over, spikes, standard, trot
from pose import fall, hit, put, table
from sculpt import Fig, Part, fbm, stain, step

FIGURES = {}


def figure(fn):
    FIGURES[fn.__name__] = fn
    return fn


def brute_rig():
    r = {'root': (0, 0, 0), 'hips': (0, .70, 0), 'spine': (0, .82, .01), 'chest': (0, 1.0, .03), 'neck': (0, 1.20, -.03), 'head': (0, 1.25, -.09), 'jaw': (0, 1.24, -.15)}
    par = {'root': None, 'hips': 'root', 'spine': 'hips', 'chest': 'spine', 'neck': 'chest', 'head': 'neck', 'jaw': 'head'}
    for S, s in SIDES:
        for b, p, q in (('upper_arm.', (.30, 1.17, .02), 'chest'), ('forearm.', (.49, .93, .05), 'upper_arm.' + S), ('hand.', (.58, .66, -.03), 'forearm.' + S),
                        ('thigh.', (.14, .64, 0), 'hips'), ('shin.', (.21, .37, -.03), 'thigh.' + S), ('foot.', (.24, .10, .03), 'shin.' + S)):
            r[b + S], par[b + S] = (s * p[0], p[1], p[2]), q
    return r, par


def brute_flesh(RED, LIT, PINK, DRK, eye=(.95, .72, .10), tint=None):
    """The fat demon under the Butcher's apron; the Overlords wear nothing."""
    B = Part('body', 'skin', rough=.42, tint=tint)
    B.el('hips', (0, .68, .03), (.225, .16, .19), RED, .05).el('spine', (0, .80, -.055), (.265, .20, .235), RED, .06).el('chest', (0, 1.03, .03), (.27, .20, .19), RED, .07)
    B.rc('neck', (0, 1.15, .02), (0, 1.24, -.06), .13, .12, RED, .06)
    for S, s in SIDES:
        def q(x, y, z):
            return (s * x, y, z)
        B.el('chest', q(.115, 1.075, -.115), (.135, .085, .075), LIT, .03, (0, s * -14, s * 10)).el('chest', q(.15, 1.03, .14), (.12, .17, .075), LIT, .035, (0, 0, s * -12))
        B.rc('chest', q(.05, 1.23, .05), q(.24, 1.20, .04), .085, .095, RED, .05).el('hips', q(.105, .66, .13), (.115, .12, .105), PINK, .03)
        B.el('upper_arm.' + S, q(.335, 1.145, .02), (.125, .135, .125), RED, .04, (0, 0, s * 28)).rc('upper_arm.' + S, q(.36, 1.10, .0), q(.465, .96, .02), .098, .082, LIT, .03)
        B.rc('upper_arm.' + S, q(.37, 1.08, .075), q(.48, .95, .085), .080, .060, RED, .03)
        B.el('forearm.' + S, q(.515, .86, .03), (.092, .125, .095), RED, .035, (12, 0, s * 18)).rc('forearm.' + S, q(.53, .86, .01), q(.575, .68, -.03), .078, .055, LIT, .03)
        B.el('hand.' + S, q(.585, .61, -.045), (.052, .075, .066), RED, .025)
        for i in range(4):
            z = -.092 + .030 * i
            B.rc('hand.' + S, q(.60, .585, z), q(.60, .535, z - .004), .021, .020, RED, .010).rc('hand.' + S, q(.60, .535, z - .004), q(.562, .520, z - .006), .020, .017, DRK, .008)
        B.rc('hand.' + S, q(.565, .625, -.10), q(.545, .555, -.115), .023, .018, RED, .012)
        B.rc('thigh.' + S, q(.135, .62, .01), q(.20, .40, -.02), .135, .095, RED, .05).el('thigh.' + S, q(.165, .52, -.06), (.095, .13, .07), LIT, .03)
        B.el('shin.' + S, q(.212, .375, -.055), (.068, .062, .055), PINK, .025)
        B.el('shin.' + S, q(.222, .27, .035), (.080, .12, .080), RED, .03).rc('shin.' + S, q(.215, .33, -.02), q(.24, .12, .015), .075, .058, LIT, .03)
        B.rc('foot.' + S, q(.24, .075, .055), q(.25, .052, -.12), .066, .058, PINK, .035).el('foot.' + S, q(.255, .045, -.14), (.085, .040, .075), PINK, .03)
        for i in range(5):
            x, z, rr = .192 + .031 * i, -.205 + .012 * abs(i - 1) * 1.2, .024 - .0022 * i
            B.rc('foot.' + S, q(x, .032, z + .05), q(x, .026, z), rr, rr, LIT, .010)
    B.el('head', (0, 1.345, -.095), (.140, .140, .150), PINK, .04).el('head', (0, 1.375, -.195), (.118, .040, .050), LIT, .022)
    B.el('jaw', (0, 1.225, -.180), (.118, .068, .095), RED, .03).el('head', (0, 1.300, -.245), (.050, .042, .045), LIT, .018)
    for s in (-1, 1):
        B.el('head', (s * .082, 1.292, -.198), (.050, .042, .048), PINK, .02).el('head', (s * .022, 1.290, -.283), (.017, .013, .014), DRK, .006, op='-')
        B.el('head', (s * .052, 1.338, -.232), (.031, .019, .030), DRK, .010, op='-').el('head', (s * .052, 1.336, -.212), (.022, .017, .018), eye, .003, tint=-1)
        B.el('head', (s * .150, 1.325, -.06), (.026, .050, .034), RED, .012, (0, s * 30, s * -22))
    B.el('jaw', (0, 1.252, -.262), (.078, .013, .045), DRK, .008, op='-')
    return B


def brute_horns(BONE):
    HN = Part('horn', 'bone', rough=.4, res=.65)
    for S, s in SIDES:
        HN.chain('head', [[s * .115, 1.410, -.10, .028], [s * .165, 1.425, -.105, .023], [s * .205, 1.440, -.115, .016], [s * .228, 1.470, -.125, .008], [s * .230, 1.495, -.13, .003]], BONE, .012)
        HN.chain('forearm.' + S, [[s * .50, .94, .10, .022], [s * .535, .965, .145, .014], [s * .555, 1.00, .180, .003]], BONE, .01)
        for x, z, ln in ((.030, -.262, .030), (.062, -.238, .036)):
            HN.rc('jaw', (s * x, 1.245, z), (s * x * 1.05, 1.245 + ln, z - .006), .010, .003, BONE, .004)
    return HN


@figure
def butcher():
    r, par = brute_rig()
    F = Fig('butcher', r, par, tris=9000, h=.0145)
    RED, LIT, PINK, DRK = (.40, .070, .060), (.53, .17, .14), (.52, .235, .205), (.22, .03, .03)
    BONE = (.80, .74, .58)
    B = brute_flesh(RED, LIT, PINK, DRK)
    B.paint = lambda v, n, c, a: stain(v, c * (1 - .18 * step(.035, 0, np.abs(fbm(v * 13 + 50) - .5))[:, None]), (.20, .012, .010), .56, .66, amount=.55)
    AP = Part('apron', 'plain', rough=.72)
    AP.el('spine', (0, .80, -.062), (.285, .215, .250), (1, 1, 1), .05).rc('hips', (0, .72, -.05), (0, .50, -.085), .255, .245, (1, 1, 1), .05)

    def cut(p, d):
        ang = np.arctan2(np.abs(p[..., 0]), -(p[..., 2] - .02))
        hem = .475 + .022 * np.sin(p[..., 0] * 31 + 1) + .03 * (fbm(p * np.array([9, 2, 9.]) + 4) - .5)
        top = .955 - .10 * step(.1, .28, np.abs(p[..., 0]))
        return np.maximum.reduce([np.abs(d + .004 + .010 * np.sin(ang * 14 + 2) * step(.75, .5, p[..., 1])) - .011, ang - 1.22, hem - p[..., 1], p[..., 1] - top])
    AP.cut = cut

    def cloth(v, n, c, a):
        fine = fbm(v * 30 + 2)[:, None]
        c = np.array([.62, .61, .59]) * (.75 + .5 * fine)
        b = step(.50, .60, fbm(np.c_[np.abs(v[:, 0]) * 17, v[:, 1] * 3, v[:, 2] * 11] + 12) + .13 * step(.90, .60, v[:, 1]) - .10 * step(.95, 1.0, v[:, 1]))[:, None]
        c = c * (1 - b) + np.array([.46, .028, .022]) * (.65 + .6 * fine) * b
        return c * (1 - step(.53, .48, v[:, 1])[:, None] * .5) * (a[:, None] ** 1.2 * .85 + .15)
    AP.paint = cloth
    ST = Part('strap', 'plain', rough=.7)
    ST.sh = [x for x in B.sh if x[0] in ('spine', 'chest', 'neck')]
    ST.cut = lambda p, d: np.maximum.reduce([np.abs(d - .004) - .009, np.abs(np.abs(p[..., 0]) - np.interp(p[..., 1], [.90, .97, 1.10, 1.24, 1.30], [.0, .030, .120, .165, .170])) - .040,
                                            .90 - p[..., 1], p[..., 2] - .02, np.abs(p[..., 0]) - .215])
    ST.paint = cloth
    F.bake(B, occl=[AP], soft=.012).bake(AP).bake(ST, ao=False)
    F.bake(brute_horns(BONE))
    h = np.array([.585, .565, -.055])
    F.bake(Part('grip', 'wood', res=.7).rc('hand.R', h + [0, 0, .10], h + [0, 0, -.13], .020, .018, (.16, .09, .05), .01))

    def bloody(v, c):
        c = c * (.55 + .7 * fbm(v * 18 + 5)[:, None])
        e = step(.48, .60, fbm(v * np.array([14, 9, 9.]) + 3) + .25 * step(-.05, -.17, v[:, 1]))[:, None]
        return c * (1 - e) + np.array([.40, .02, .02]) * e
    F.blade('hand.R', [(0, .035, 1), (.06, .085, 1), (.36, .105, 1), (.39, .06, .6), (.375, -.115, 0), (.20, -.135, 0), (.03, -.105, 0), (0, -.03, 1)], h + np.array([0, 0, -.12]), (90, 0, 0), .011,
            (.66, .66, .68), paint=bloody)
    F.scale(1.07)
    S = dict(at=(.0, .725, .02), hips=(-6, -4, 0), chest=(4, -6, 0), head=(4, 6, 0), rh=(.40, .74, -.20), rhp=(.9, -.1, .7), rhd=(-.45, -.05, -.9), lh=(-.50, .72, -.10), lhp=(-.9, -.1, .7),
             rf=(.27, .107, .20), rfr=(-38, 0, 0), rfp=(.6, 0, -1), lf=(-.25, .107, -.15), lfr=(24, 0, 0), lfp=(-.5, 0, -1))
    wind = put(S, at=(.02, .74, .04), chest=(-12, 6, 6), spine=(-6, 2, 0), head=(10, 0, 0), rh=(.30, 1.62, .06), rhp=(1, .3, -.4), rhd=(.1, -.10, 1, 0, -1, -.3), lh=(-.42, .86, -.36), lhp=(-1, -.3, .6))
    strike = put(S, at=(-.02, .72, -.08), chest=(18, -10, 0), spine=(6, -4, 0), head=(-14, 8, 0), rh=(.18, .92, -.66), rhp=(.8, .2, .6), rhd=(-.2, .35, -.9), lh=(-.70, .92, .16), lhp=(-.4, .2, 1))
    hurt = put(S, at=(0, .73, .08), chest=(8, 14, 4), spine=(0, 6, 0), head=(-10, 20, 0), rh=(.66, .84, -.10), rhp=(.6, .3, .8), lh=(-.74, 1.14, -.02), lhp=(-.4, -.3, 1), jaw=(0, -18, 0))
    standard(F, S, put(wind, jaw=(0, -14, 0)), put(strike, jaw=(0, -22, 0)), after=put(strike, rh=(.02, .72, -.55), rhd=(-.7, -.4, -.6), chest=(28, -14, -2)),
             wk=dict(stride=.55, lift=.11, bob=.03, twist=10, swing=.10, wide=.20), hurt=[(0, S), (.4, hurt), (1, S)], dead=fall(S, 'back', flat=.20, spread=.46, legs=.27))
    F.meta = {'raw': 'fatc_fatc', 'frames': [10, 8, 12, 6, 16, 0], 'strike': 8}
    return F


@figure
def zombie():
    r, par = joints(hip=.80, hw=.080, torso=.44, sh=.185, up=.26, fore=.25, knee=.43, kw=.10, ankle=.075, aw=.11, neck=.055, nz=-.02)
    F = Fig('zombie', r, par, tris=8500, h=.0125)
    SK, LT, DK = (.47, .42, .27), (.56, .51, .34), (.34, .30, .19)
    B = Part('body', 'skin', .62, tint=0)
    kit.trunk(B, r, w=.115, d=.080, chest=.150, cd=.100, col=SK, lit=LT, muscle=.45, neck=.048, traps=.6)
    B.el('spine', lerp(r['hips'], r['chest'], .55) + [0, 0, -.105], (.09, .10, .045), SK, .03, op='-')        # the belly has fallen in
    ribs(B, r, .138, .098, LT, n=6, rad=.011, k=.012)
    for i in range(7):
        B.el('chest' if i > 2 else 'spine', (0, .90 + .055 * i, .092 + .012 * np.sin(i)), (.014, .016, .018), LT, .012)
    kit.limbs(B, r, arm=.044, fore=.038, thigh=.070, calf=.048, col=SK, lit=LT, muscle=.55, ankle=.032, wrist=.024)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.12, SK, 'claw', claw=.35, claw_col=(.20, .16, .10))
        kit.foot(B, r, S, .17, .042, DK, 'toes')
        B.el('thigh.' + S, r['shin.' + S] + [0, .01, -.045], (.036, .042, .026), LT, .012)
    kit.head(B, r, 1.0, SK, eye=(.45, .05, .03), jaw=.92, nose=.35, brow=1.3, age=1.0, lips=(.25, .10, .08), white=(.62, .58, .36))
    o = r['head'] + [0, .105, 0]
    for s in (-1, 1):
        B.el('head', o + [s * .050, -.045, -.062], (.018, .028, .018), DK, .012, op='-')
    mouth(B, r, 1.0, w=.034, at=(0, -.066, -.082), open_=.013, n=6, fang=.6)
    gore(B, [(0, o[1] + .105, .015, .082), (.075, o[1] + .055, .03, .05), (.13, 1.20, .07, .085), (.05, 1.08, .105, .075), (-.02, .97, .10, .055), (.30, .86, .0, .055), (-.33, .74, -.02, .05), (-.115, .77, -.03, .06),
             (.10, .44, -.045, .055), (-.13, .28, .02, .045), (.06, 1.02, -.10, .040)], (.42, .055, .045), chan=1)
    F.bake(B)
    L = kit.skirt(r, 'rag', 'cloth', (.25, .215, .13), .800, .635, .122, .140, .090, .105, thick=.012, ragged=.26, res=.9, fold=kit.pleats(7, .008, .8, .6))
    F.bake(L)
    S = dict(at=(.0, .765, .06), hips=(4, -10, 0), spine=(0, -10, 0), chest=(4, -18, 3), neck=(0, -8, 0), head=(-6, 8, -4), rh=(.31, .72, -.24), rhp=(.7, 0, .8), lh=(-.29, .67, -.32), lhp=(-.8, 0, .7),
             rf=(.13, .075, .20), rfr=(-14, 0, 0), rfp=(.25, 0, -1), lf=(-.11, .075, -.15), lfr=(8, 0, 0), lfp=(-.2, 0, -1))
    wind = put(S, at=(.0, .785, .06), hips=(0, 2, 0), spine=(-6, 4, 0), chest=(-16, 6, -6), neck=(0, 0, 0), head=(14, 4, 0), rh=(.52, 1.46, .16), rhp=(1, -.3, .5), lh=(-.30, .82, -.34))
    strike = put(S, at=(.0, .74, .0), hips=(6, -16, 0), spine=(6, -14, 0), chest=(18, -18, 4), head=(-10, 24, 0), rh=(.16, .86, -.62), rhp=(1, .2, .4), lh=(-.26, .74, -.46))
    hurt = put(S, at=(.02, .785, .08), hips=(0, 8, 0), spine=(0, 8, 0), chest=(8, 12, 4), neck=(0, 0, 0), head=(-8, 16, 6), rh=(.42, .84, .10), lh=(-.50, .86, -.02))
    dead = fall(S, 'front', flat=.11, spread=.42, legs=.34)
    standard(F, S, wind, strike, key=.62, after=put(strike, rh=(-.08, .60, -.50)), wk=dict(stride=.34, lift=.045, bob=.018, twist=5, swing=.05, foot=1.0), hurt=[(0, S), (.4, hurt), (1, S)], dead=dead)
    F.grade = (1.0, .90)
    F.meta = {'raw': 'zombie_zombie', 'frames': [11, 24, 12, 6, 16, 0], 'strike': 8, 'ramps': [['yellow'], ['beige']]}
    return F


def fallen(name, armed):
    r, par = joints(hip=.51, hw=.056, torso=.285, sh=.128, up=.185, fore=.185, knee=.275, kw=.070, ankle=.052, aw=.085, neck=.030, nz=-.035, spread=.45)
    F = Fig(name, r, par, tris=8000, h=.0092)
    SK, LT, DK = (.43, .37, .22), (.55, .46, .28), (.27, .22, .13)
    B = Part('body', 'skin', .55, tint=0)
    kit.trunk(B, r, w=.070, d=.054, chest=.104, cd=.068, col=SK, lit=LT, muscle=.75, neck=.032, traps=.6)
    ribs(B, r, .098, .066, LT, n=5, rad=.0075, k=.009)
    kit.limbs(B, r, arm=.033, fore=.029, thigh=.048, calf=.036, col=SK, lit=LT, muscle=.85, ankle=.024, wrist=.019)
    for S, s in SIDES:
        kit.hand(B, r, S, .80, SK, 'fist')
        kit.foot(B, r, S, .125, .036, LT, 'claw', (.16, .12, .08))
        B.el('forearm.' + S, r['forearm.' + S] + [0, 0, .030], (.012, .020, .018), DK, .008)
    o = r['head'] + [0, .075, 0]
    # a broad, flat head: brow like the brim of a hat, long ears, a snout full of teeth
    B.el('head', o + [0, .012, .010], (.070, .062, .072), SK, .02).el('head', o + [0, .034, -.030], (.078, .018, .040), LT, .018)
    B.el('head', o + [0, -.022, -.052], (.044, .034, .046), SK, .02).el('head', o + [0, -.050, -.040], (.040, .018, .042), SK, .012)
    B.rc('head', o + [0, .010, -.082], o + [0, -.006, -.100], .012, .015, LT, .010)
    for s in (-1, 1):
        B.chain('head', [[o[0] + s * .060, o[1] + .018, .010, .026], [s * .115, o[1] + .036, .022, .019], [s * .165, o[1] + .062, .036, .003]], SK, .012)
        B.el('head', o + [s * .030, .008, -.072], (.017, .010, .012), DK, .005, op='-').el('head', o + [s * .030, .008, -.062], (.013, .009, .008), (.98, .80, .22), .001, tint=-1)
        B.el('head', o + [s * .030, .008, -.069], (.0035, .007, .003), (.10, .03, .02), .001, tint=-1)
        B.el('head', o + [s * .044, -.010, -.044], (.020, .016, .020), LT, .010)
    P = B
    P.el('head', o + [0, -.036, -.088], (.034, .0095, .022), (.14, .03, .02), .003, op='-').el('head', o + [0, -.036, -.066], (.032, .009, .010), (.14, .03, .02), .002, tint=-1)
    for i in range(6):
        x = (i - 2.5) * .0105
        P.rc('head', o + [x, -.029, -.092 + abs(x) * .7], o + [x, -.043, -.094 + abs(x) * .7], .0042, .001, (.82, .76, .58), .001, tint=-1)
    B.paint = lambda v, n, c, a: stain(v, c * (1 - .30 * step(.02, 0, np.abs(fbm(v * 24 + 50) - .5))[:, None]), (.20, .15, .08), .55, .70, 16, amount=.55)
    F.bake(B)
    H = Part('horn', 'bone', .45, res=.7)
    kit.horns(H, 'head', (.040, o[1] + .058, .000), [(0, 0, 0), (.018, .030, .006), (.020, .062, .016), (.010, .092, .020)], (.72, .64, .46), .015)
    for i in range(4):
        H.rc('chest', (0, .66 + .036 * i, .060), (0, .672 + .036 * i, .088), .009, .001, (.60, .52, .36), .005)
    F.bake(H)
    F.bake(kit.skirt(r, 'loin', 'leather', (.24, .155, .085), .520, .385, .076, .100, .060, .078, thick=.011, ragged=.10, open_front=0, fold=kit.pleats(6, .006, .5, .38)))
    F.bake(kit.belt(r, .520, .080, .064, (.20, .12, .07), .012, (.50, .42, .26)))
    for S, s in SIDES:
        a, b = r['forearm.' + S], r['hand.' + S]
        F.bake(Part('band', 'leather', .5, res=.8).rc('forearm.' + S, lerp(a, b, .62), lerp(a, b, .86), .0265, .0245, (.24, .15, .08), .003))
    g = r['grip.R']
    feet = dict(rf=(.150, .052, .06), rfr=(-24, 0, 0), rfp=(.4, 0, -1), lf=(-.165, .052, -.05), lfr=(20, 0, 0), lfp=(-.4, 0, -1))
    if armed == 'spear':
        ln = .72
        F.bake(Part('shaft', 'wood', .6, res=.75).rc('hand.R', g + [0, 0, .58], g + [0, 0, -ln], .0125, .0115, (.40, .19, .15), .004))
        F.bake(Part('lash', 'leather', .6, res=.7).rc('hand.R', g + [0, 0, -ln + .07], g + [0, 0, -ln - .01], .017, .015, (.22, .15, .10), .003))
        F.blade('hand.R', [(0, .0, 1), (.03, .042, .4), (.075, .030, 0), (.175, 0, 0), (.075, -.030, 0), (.03, -.042, .4)], g + [0, 0, -ln - .01], (90, 0, 0), .009, (.62, .63, .66))
        S = dict(at=(0, .500, .01), hips=(0, 0, 0), chest=(0, -6, 0), head=(0, 4, 0), rg=(.27, .40, -.06), rhp=(.8, 0, .8), rhd=(-.92, .40, -.18), lg=(-.17, .60, -.145), lhp=(-.9, 0, .6), lhd=(.92, -.40, .18), **feet)
        d = np.array([.05, .16, -1.]) / np.linalg.norm([.05, .16, -1.])
        rg = np.array([.21, .50, .26])
        wind = put(S, at=(.02, .49, .08), hips=(-14, 0, 0), chest=(-30, 0, 0), head=(36, 0, 0), rg=rg, rhd=d, rhp=(.8, .3, .8), lg=rg + d * .46, lhd=d, lhp=(-1, -.2, .2))
        rg = np.array([.10, .80, -.34])
        strike = put(S, at=(0, .50, -.04), hips=(10, 6, 0), chest=(22, 4, 0), head=(-26, 0, 0), rg=rg, rhd=(-.05, .14, -1), rhp=(1, .2, .4), lg=(-.08, .84, -.42), lhd=(-.05, .14, -1), lhp=(-1, .1, .3),
                     rf=(.17, .052, .20), lf=(-.14, .052, -.12))
        walk0 = put(S, at=(0, .455, .0), chest=(0, -22, 0), head=(0, 20, 0), rg=(.26, .40, -.04), lg=(-.17, .50, -.12), rhd=(-.92, .24, -.18), lhd=(.92, -.24, .18))
        up = put(S, at=(0, .56, 0), chest=(0, 12, 0), head=(0, 16, 0), rg=(.30, 1.02, .02), rhd=(.95, .25, 0), rhp=(1, 0, .3), lg=(-.30, .98, .0), lhd=(-.95, .25, 0), lhp=(-1, 0, .3))
        cry = [(0, S), (.22, put(up, rg=(.33, .72, .05), lg=(-.35, .74, .05), at=(0, .46, 0))), (.38, put(up, at=(0, .72, 0), rf=(.17, .24, .03), lf=(-.17, .24, .0))), (.52, put(up, at=(0, .45, 0), chest=(0, -20, 0))),
               (.70, put(S, rg=(.32, .66, -.12), rhd=(0, 1, -.1))), (.84, put(S, rg=(.32, .60, -.12), rhd=(0, 1, -.1), at=(0, .46, 0), chest=(0, -18, 0))), (1, S)]
        fr, k = [11, 11, 13, 11, 18, 13], 7
    else:
        F.bake(Part('hilt', 'leather', .5, res=.7).rc('hand.R', g + [0, 0, .045], g + [0, 0, -.052], .013, .013, (.26, .15, .08), .004).el('hand.R', g + [0, 0, .056], (.018, .018, .016), (.55, .42, .18), .003)
               .rc('hand.R', g + [0, .034, -.058], g + [0, -.034, -.058], .012, .012, (.55, .42, .18), .003))
        F.blade('hand.R', [(0, .016, 1), (.10, .024, 1), (.20, .046, 1), (.28, .092, .8), (.325, .150, 0), (.330, .070, 0), (.275, .005, 0), (.18, -.030, 0), (.08, -.030, 0), (0, -.018, 0)], g + [0, 0, -.064], (90, 0, 0), .007, (.72, .73, .76))
        disc(F, 'shield', r['shield'] + [0, 0, -.045], .195, (.33, .26, .15), (.42, .35, .20), (.52, .42, .22), rings=(.62,), bulge=.045,
             paint=lambda v, n, c, a: c * (1 - .35 * step(.012, .0, np.abs(np.sin(v[:, 0] * 42)) * .02)[:, None]))
        S = dict(at=(0, .500, .01), hips=(0, 0, 0), chest=(0, -6, 0), head=(0, 4, 0), rg=(.27, .36, -.16), rhp=(.9, 0, .6), rhd=(.12, .06, -1), lh=(-.30, .47, -.05), lhp=(-1, .1, .4), sd=(-.45, .10, -1), **feet)
        wind = put(S, at=(0, .34, .04), hips=(0, -20, 0), chest=(0, -30, 0), head=(0, 44, 0), rg=(.42, .34, -.18), rhd=(.35, .10, -1), rhp=(1, .4, .3), lh=(-.48, .42, -.02), lhp=(-1, .3, .4), sd=(-.7, .2, -.8),
                   rf=(.18, .052, .10), lf=(-.18, .052, -.06))
        strike = put(S, at=(0, .88, -.02), hips=(8, -30, 0), chest=(20, -14, 0), head=(-20, 40, 0), rg=(.10, 1.14, -.46), rhd=(0, .10, -1), rhp=(1, .1, .2), lh=(-.34, 1.18, .18), lhp=(-.8, .2, .8), sd=(-1, .1, .3),
                     rf=(.12, .40, .22), rfr=(0, -46, 0), lf=(-.11, .44, .10), lfr=(0, -40, 0))
        walk0 = put(S, at=(0, .47, .0), chest=(0, -14, 0), head=(0, 12, 0))
        cry = [(0, S), (.2, put(wind, at=(0, .30, .02))), (.42, put(S, rg=(.44, .72, -.10), rhd=(.6, .4, -.6), lh=(-.44, .74, -.04), sd=(-.6, 0, -.8), chest=(0, 8, 0))),
               (.62, put(strike, at=(0, .92, 0), hips=(0, 10, 0), chest=(0, 14, 0), rg=(.46, 1.10, 0), rhd=(.9, .3, -.3), lh=(-.46, 1.16, 0), sd=(-.8, .2, -.6), rf=(.16, .58, .05), lf=(-.16, .56, .05))),
               (.80, put(wind, at=(0, .42, 0))), (1, S)]
        fr, k = [12, 12, 13, 11, 14, 15], 8
    kw = [(0, S), (.35, put(S, at=(0, .50, .07), chest=(8, 18, 0), head=(-8, 18, 0), **({'rg': (.32, .72, .02), 'rhd': (0, 1, -.1), 'lg': (-.26, .58, -.20), 'lhd': (0, 0, -1)} if armed == 'spear' else
                                                                                        {'rg': (.38, .82, -.08), 'rhd': (.3, .5, -.8), 'lh': (-.36, .62, -.12)}))), (1, S)]
    b = {k2: v for k2, v in S.items() if k2 not in ('lg', 'lhd')} if armed == 'spear' else S
    if armed == 'spear':
        b['lh'] = (-.17, .60, -.10)
    standard(F, S, wind, strike, key=(k - .5) / 13, wk=dict(stride=.40, lift=.07, bob=.02, swing=.0 if armed == 'spear' else .05, foot=.9), hurt=kw, dead=fall(b, 'back', flat=.085, spread=.30, legs=.18), wb=walk0)
    table(F, 'SPECIAL', cry, sub=2)
    F.grade = (1.0, .84)
    F.meta = {'raw': 'falspear_phall' if armed == 'spear' else 'falsword_fall', 'frames': fr, 'strike': k, 'ramps': [['red', 'red8', 'beige', 'orange', 'org8']], 'limit': 8500}
    return F


@figure
def fallen_spear():
    return fallen('fallen_spear', 'spear')


@figure
def fallen_sword():
    return fallen('fallen_sword', 'sword')


BONE = (.80, .765, .59)


def skeleton_rig(k=1.0, **kw):
    return joints(**dict(dict(hip=.82, hw=.070, torso=.40, sh=.160, up=.26, fore=.235, knee=.43, kw=.085, ankle=.060, aw=.095, neck=.070, nz=-.01), **kw))


def bone_body(F, r, k=1.18, col=BONE, tint=0, **kw):
    B = Part('bones', 'bone', .5, tint=tint)
    kit.bones(B, r, k, col, w=.108, **kw)
    F.bake(B, soft=.006)
    H = Part('skull', 'bone', .45, tint=tint, res=.8)
    kit.skull(H, r, 1.02, col, glow=(.55, .10, .04))
    F.bake(H, soft=.004)
    return F


@figure
def skeleton_axe():
    r, par = skeleton_rig()
    F = Fig('skeleton_axe', r, par, tris=9000, h=.0092)
    bone_body(F, r)
    for S, s in SIDES:
        g = r['grip.' + S]
        F.bake(Part('haft', 'wood', .6, res=.8).rc('hand.' + S, g + [0, 0, .09], g + [0, 0, -.25], .012, .013, (.26, .17, .10), .004))
        F.blade('hand.' + S, [(-.030, .022, 1), (.030, .022, 1), (.045, .070, .6), (.085, .120, 0), (.030, .140, 0), (-.030, .135, 0), (-.075, .110, 0), (-.045, .065, .6)], g + [0, 0, -.215], (90, 0, 0), .011, (.34, .35, .38))
        F.blade('hand.' + S, [(-.026, -.012, 1), (.026, -.012, 1), (.016, -.050, .7), (-.016, -.050, .7)], g + [0, 0, -.215], (90, 0, 0), .012, (.30, .31, .34))
    S = dict(at=(0, .79, .03), hips=(-8, 0, 0), chest=(-10, -4, 0), head=(18, 2, 0), rg=(.40, 1.12, .12), rhp=(1, -.4, .4), rhd=(.15, .85, .35), lg=(-.26, .78, -.24), lhp=(-1, 0, .6), lhd=(-.1, .3, -1),
             rf=(.13, .060, .17), rfr=(-16, 0, 0), rfp=(.2, 0, -1), lf=(-.12, .060, -.16), lfr=(10, 0, 0), lfp=(-.2, 0, -1))
    wind = put(S, at=(0, .80, .05), chest=(-22, 8, 0), head=(26, -2, 0), rg=(.30, 1.42, .18), rhd=(.1, .6, .9), lg=(-.22, .86, -.36))
    strike = put(S, at=(0, .76, -.05), hips=(8, -6, 0), chest=(24, -14, 0), head=(-26, 12, 0), rg=(.06, 1.02, -.60), rhp=(1, .2, .4), rhd=(-.1, .15, -1), lg=(-.36, .86, .06), lhd=(-.2, .5, -.8))
    walk0 = put(S, hips=(0, -4, 0), chest=(0, -10, 0), head=(0, 10, 0), rg=(.27, .66, -.02), rhd=(.05, .15, -1), rhp=(.6, 0, 1), lg=(-.27, .66, -.02), lhd=(-.05, .15, -1), lhp=(-.6, 0, 1), at=(0, .79, 0))
    hurt = put(S, at=(0, .79, .08), chest=(6, 18, 0), head=(-4, 16, 0), rg=(.46, 1.20, .06), lg=(-.44, .84, .02))
    standard(F, S, wind, strike, key=7.5 / 13, after=put(strike, rg=(-.12, .70, -.50), rhd=(-.3, -.5, -.8), chest=(32, -20, 0)), wb=walk0, wk=dict(stride=.58, lift=.08, swing=.13, foot=1.0), hurt=[(0, S), (.4, hurt), (1, S)],
             dead=fall(S, 'back', flat=.085, spread=.36, legs=.30))
    table(F, 'SPECIAL', rise(S), sub=2)
    F.meta = {'raw': 'skelaxe_sklax', 'frames': [12, 8, 13, 6, 17, 16], 'strike': 8, 'ramps': [['beige', 'red']]}
    return F


@figure
def skeleton_captain():
    r, par = skeleton_rig()
    F = Fig('skeleton_captain', r, par, tris=9000, h=.0092)
    bone_body(F, r)
    g = r['grip.R']
    F.bake(Part('hilt', 'leather', .5, res=.7).rc('hand.R', g + [0, 0, .06], g + [0, 0, -.055], .014, .014, (.18, .12, .08), .004).el('hand.R', g + [0, 0, .075], (.022, .022, .020), (.48, .42, .28), .003)
           .rc('hand.R', g + [0, .085, -.062], g + [0, -.085, -.062], .011, .011, (.48, .42, .28), .003))
    F.blade('hand.R', [(0, .026, 0), (.44, .022, 0), (.52, 0, 0), (.44, -.022, 0), (0, -.026, 0), (0, 0, 1)], g + [0, 0, -.068], (90, 0, 0), .008, (.62, .64, .70))
    c = r['shield'] + np.array([-.03, .02, -.055])

    def face(v, n, c0, a):
        q = (v - c) / np.array([1, 1.35, 1])
        x, y = np.abs(q[:, 0]), q[:, 1]
        front = n[:, 2] < .2
        sk = np.maximum(step(.098, .090, np.hypot(x, (y - .03) * .92)), step(.062, .054, x) * step(-.105, -.097, y) * (y < .02))
        hole = np.maximum(step(.031, .025, np.hypot(x - .040, y - .025)), np.maximum(step(.014, .010, np.hypot(x * 1.4, y + .025)), step(.005, .003, np.abs(np.mod(x + .008, .016) - .008)) * (y < -.055) * (y > -.092)))
        sk = (sk * (1 - hole) * front)[:, None]
        return c0 * (1 - sk) + np.array([.60, .54, .34]) * (.7 + .5 * fbm(v * 30)[:, None]) * sk
    disc(F, 'shield', c, .175, (.24, .20, .11), (.36, .30, .17), None, tall=1.42, bulge=.05, paint=face, point=.55, tint=1)
    S = dict(at=(0, .77, .03), hips=(-6, 0, 0), chest=(-8, -4, 0), head=(12, 2, 0), rg=(.40, 1.02, .06), rhp=(1, -.4, .4), rhd=(.25, .85, .30), lh=(-.14, .92, -.32), lhp=(-1, -.2, .4), sd=(.12, .10, -1),
             rf=(.14, .060, .20), rfr=(-20, 0, 0), rfp=(.2, 0, -1), lf=(-.13, .060, -.17), lfr=(10, 0, 0), lfp=(-.2, 0, -1))
    wind = put(S, at=(0, .78, .05), chest=(-20, 8, 0), head=(24, -2, 0), rg=(.34, 1.36, .16), rhd=(.35, .55, .75), lh=(-.12, .96, -.34))
    strike = put(S, at=(0, .74, -.06), hips=(8, -4, 0), chest=(26, -10, 0), head=(-28, 8, 0), rg=(.10, .86, -.56), rhp=(1, .2, .4), rhd=(.1, -.12, -1), lh=(-.46, 1.02, -.04), lhp=(-.6, -.4, .8), sd=(-.9, .15, -.5))
    walk0 = put(S, hips=(0, -4, 0), chest=(0, -10, 0), head=(0, 10, 0), rg=(.28, .72, -.10), rhd=(.05, .20, -1), rhp=(.6, 0, 1), lh=(-.32, .82, -.12), lhp=(-.8, 0, .8), sd=(-1, .05, -.35), at=(0, .79, 0))
    hurt = put(S, at=(0, .77, .08), chest=(6, 18, 0), head=(-4, 16, 0), rg=(.46, 1.16, .02), rhd=(.3, .9, .1), lh=(-.42, .86, -.18), sd=(-.7, .1, -.7))
    standard(F, S, wind, strike, key=7.5 / 12, after=put(strike, rg=(-.10, .66, -.50), rhd=(-.5, -.4, -.8), chest=(34, -16, 0)), wb=walk0, wk=dict(stride=.58, lift=.08, swing=.09, foot=1.0), hurt=[(0, S), (.4, hurt), (1, S)],
             dead=fall(S, 'back', flat=.085, spread=.40, legs=.30))
    table(F, 'SPECIAL', rise(S), sub=2)
    F.meta = {'raw': 'skelsd_sklsr', 'frames': [13, 8, 12, 7, 15, 16], 'strike': 8, 'ramps': [['beige', 'red'], ['yellow']]}
    return F


def bow(F, bone, g, ln=.54, curve=.13, col=(.36, .20, .11), r0=.012, nock=.10):
    """A bow held upright in the fist, its belly towards -z, the string behind."""
    pts = []
    for u in np.linspace(-1, 1, 13):
        pts.append([g[0], g[1] + ln * u, g[2] - .012 + curve * abs(u) ** 1.7 - (.05 * step(.86, 1, abs(u))), r0 * (1.15 - .62 * abs(u))])
    F.bake(Part('bow', 'wood', .5, res=.75).chain(bone, pts, col, .005))
    a, b = np.array(pts[0][:3]), np.array(pts[-1][:3])
    F.bake(Part('grip', 'leather', .6, res=.7).rc(bone, g + [0, .045, -.010], g + [0, -.045, -.010], .0165, .0165, (.20, .12, .07), .003))
    F.bake(Part('string', 'plain', .8, res=.45).rc(bone, a, b, .0036, .0036, (.62, .60, .56), .001), ao=False)


@figure
def skeleton_bow():
    r, par = skeleton_rig()
    F = Fig('skeleton_bow', r, par, tris=9000, h=.0092)
    bone_body(F, r)
    F.bake(kit.belt(r, .845, .100, .070, (.20, .12, .07), .018, (.45, .37, .22)))
    Q = Part('quiver', 'leather', .6, res=.9)
    Q.rc('hips', (.10, .86, .085), (.135, .52, .165), .046, .040, (.30, .13, .07), .006).rc('hips', (.098, .875, .082), (.100, .850, .086), .052, .052, (.22, .15, .09), .004)
    F.bake(Q)
    A = Part('arrows', 'wood', .7, res=.7)
    for i in range(5):
        x, z = .10 + .018 * np.cos(i * 1.3), .080 + .018 * np.sin(i * 1.3)
        A.rc('hips', (x, .87, z), (x - .012, .955 + .01 * (i % 2), z - .02), .0055, .0085, (.55, .50, .42), .001)
    F.bake(A)
    bow(F, 'hand.L', r['grip.L'], ln=.50, curve=.13, col=(.34, .15, .08))
    side = dict(hips=(-34, 0, 0), chest=(-26, -2, 0), head=(56, 0, 0))
    S = dict(at=(0, .80, .02), rh=(.26, 1.06, -.06), rhp=(1, .25, .5), lg=(-.06, .88, -.44), lhp=(-.6, -.5, .3), lhd=(.05, -.25, -1, .25, 1, 0), rf=(.13, .060, .15), rfr=(-60, 0, 0), rfp=(.6, 0, -1),
             lf=(-.09, .060, -.14), lfr=(-6, 0, 0), lfp=(-.1, 0, -1), **side)
    wind = put(S, rh=(.02, 1.16, -.34), rhp=(1, .2, .2), lg=(-.08, 1.16, -.50), lhd=(0, 0, -1, .1, 1, 0))
    strike = put(S, hips=(-40, 0, 0), chest=(-34, 0, 0), head=(70, 0, 0), rh=(.16, 1.24, .10), rhp=(1, .3, .6), lg=(-.06, 1.20, -.62), lhd=(0, 0, -1, .06, 1, 0))
    walk0 = put(S, hips=(0, -4, 0), chest=(0, -10, 0), head=(0, 10, 0), rh=(.27, .74, -.04), rhp=(.6, 0, 1), lg=(-.28, .70, -.10), lhd=(0, -.95, -.3, 0, .3, -1), lhp=(-.6, 0, 1), at=(0, .79, 0))
    hurt = put(S, at=(0, .79, .08), chest=(-10, 16, 0), head=(30, 14, 0), rh=(.30, .96, .10), lg=(-.10, 1.12, -.46))
    standard(F, S, wind, strike, key=11.5 / 16, hold=.42, after=put(strike, rh=(.22, 1.22, .16)), wb=walk0, wk=dict(stride=.58, lift=.08, swing=.10, foot=1.0), hurt=[(0, S), (.4, hurt), (1, S)],
             dead=fall({k: v for k, v in S.items() if k not in ('lg', 'lhd')} | {'lh': (-.2, .8, -.3)}, 'back', flat=.085, spread=.34, legs=.30))
    table(F, 'SPECIAL', rise(put(S, rh=(.26, 1.06, -.06))), sub=2)
    F.meta = {'raw': 'skelbow_sklbw', 'frames': [9, 8, 16, 5, 16, 16], 'strike': 12, 'ramps': [['beige', 'red']]}
    return F


def sneak(name, twin):
    r, par = joints(hip=.76, hw=.105, torso=.45, sh=.225, up=.29, fore=.29, knee=.42, kw=.15, ankle=.080, aw=.17, neck=.015, nz=-.13, spread=.42, extra={'head2': ('neck', (.135, 1.345, -.13))} if twin else None)
    if twin:                                     # two heads side by side
        r['head'] = np.array([-.135, 1.345, -.13])
    heads = [('head', r['head'])] + ([('head2', r['head2'])] if twin else [])
    F = Fig(name, r, par, tris=8500, h=.0125)
    SK, LT, DK, YL = ((.26, .26, .275), (.37, .37, .385), (.13, .13, .14), (.38, .34, .20)) if twin else ((.34, .34, .35), (.46, .46, .47), (.18, .18, .19), (.42, .35, .20))
    B = Part('body', 'skin', .46, tint=0)
    kit.trunk(B, r, w=.140, d=.105, chest=.200, cd=.135, col=SK, lit=LT, muscle=.85, neck=.070, traps=1.0)
    for _, h in heads:
        B.rc('neck', r['neck'] + [h[0] * .5, .0, -.02], h + [0, .04, .0], .085, .062, SK, .04)
    kit.limbs(B, r, arm=.060, fore=.050, thigh=.105, calf=.066, col=SK, lit=LT, muscle=1.0, ankle=.044, wrist=.032)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.45, SK, 'claw', claw=.9, claw_col=(.42, .20, .12))
        kit.foot(B, r, S, .21, .056, SK, 'claw', (.42, .20, .10))
        B.el('chest', (s * .10, 1.17, .13), (.055, .11, .04), LT, .03, (0, 0, s * -14))
    for i in range(8):
        B.el('chest' if i > 2 else 'spine', (0, .86 + .055 * i, .130 - .003 * (i - 4) ** 2), (.018, .022, .024), LT, .014)
    for hb, h in heads:
        o = h + [0, .055, -.02]
        B.el(hb, o + [0, .015, .02], (.070, .072, .090), SK, .03).el(hb, o + [0, -.030, -.055], (.052, .046, .056), SK, .025).el(hb, o + [0, .022, -.062], (.060, .014, .022), LT, .012)
        for s in (-1, 1):
            B.el(hb, o + [s * .030, .000, -.092], (.018, .010, .014), DK, .006, op='-').el(hb, o + [s * .030, .000, -.080], (.013, .009, .009), (.95, .62, .12), .001, tint=-1)
            B.chain(hb, [[o[0] + s * .064, o[1] + .01, o[2] + .02, .018], [o[0] + s * .092, o[1] + .035, o[2] + .06, .010], [o[0] + s * .105, o[1] + .055, o[2] + .10, .002]], SK, .010)
        w = 1.75 if twin else 1.0                     # the twin's mouths stand open and red
        B.el(hb, o + [0, -.040, -.098], (.040, .018 * w, .034), (.20, .02, .015), .004, op='-').el(hb, o + [0, -.040, -.072], (.038, .017 * w, .012), (.62, .05, .04) if twin else (.42, .04, .03), .002, tint=-1)
        for i in range(6):
            x = (i - 2.5) * .0125
            for y0, y1 in ((-.024, -.044), (-.057, -.040)):
                B.rc(hb, o + [x, y0, -.103 + abs(x) * .5], o + [x, y1, -.106 + abs(x) * .5], .005, .001, (.82, .76, .56), .001, tint=-1)

    def spots(v, n, c, a):
        m = step(.62, .72, fbm(v * 6 + 21))[:, None] * step(.2, .6, np.abs(n[:, 2:3]))
        return c * (1 - .5 * m) + np.array(YL) * .5 * m * (.6 + .7 * fbm(v * 30)[:, None])
    B.paint = spots
    F.bake(B)
    S = dict(at=(0, .66, .08), hips=(0, -14, 0), spine=(0, -10, 0), chest=(0, -14, 0), neck=(0, 6, 0), head=(0, 26, 0), rh=(.40, .62, -.22), rhp=(1, .3, .6), lh=(-.40, .66, -.30), lhp=(-1, .3, .6),
             rf=(.21, .080, .10), rfr=(-24, 0, 0), rfp=(.5, 0, -1), lf=(-.21, .080, -.10), lfr=(20, 0, 0), lfp=(-.5, 0, -1))
    wind = put(S, at=(0, .54, .10), hips=(-10, -22, 0), chest=(-34, -16, -8), head=(34, 50, 0), rh=(.62, .66, .20), rhp=(.6, .6, .8), lh=(-.26, .74, -.52), lhp=(-1, .1, .4))
    strike = put(S, at=(0, .72, -.06), hips=(10, -10, 0), chest=(38, -14, 6), head=(-40, 30, 0), rh=(.06, 1.02, -.70), rhp=(1, .1, .3), lh=(-.60, .92, .10), lhp=(-.7, .3, .9))
    walk0 = put(S, at=(0, .73, .03), hips=(0, -8, 0), spine=(0, -6, 0), chest=(0, -10, 0), head=(0, 18, 0), rh=(.42, .74, -.18), lh=(-.42, .74, -.18))
    hurt = put(S, at=(0, .76, .08), hips=(0, 4, 0), spine=(0, 6, 0), chest=(0, 14, 0), head=(0, 26, 0), rh=(.74, 1.16, .02), rhp=(.3, -1, .4), lh=(-.74, 1.18, .02), lhp=(-.3, -1, .4))
    standard(F, S, wind, strike, key=7.5 / 12, wb=walk0, wk=dict(stride=.52, lift=.10, bob=.03, swing=.12, foot=1.5), hurt=[(0, S), (.35, hurt), (1, S)], dead=fall(S, 'front', flat=.16, spread=.44, legs=.28))
    low = put(S, at=(0, .42, .10), hips=(0, -26, 0), chest=(0, -26, 0), head=(0, 60, 0), rh=(.42, .30, -.36), lh=(-.42, .30, -.40))
    table(F, 'SPECIAL', [(0, low), (.5, put(low, at=(0, .46, .10))), (1, S)], sub=2)
    F.meta = {'raw': 'sneak_sneak', 'frames': [16, 8, 12, 8, 24, 15], 'strike': 8, 'ramps': [['gray']]}
    return F, S


@figure
def hidden():
    return sneak('hidden', False)[0]


@figure
def scavenger():
    r, par = beast(hips=(.44, .20), chest=(.47, -.10), neck=(.44, -.25), head=(.37, -.36), shoulder=(.095, .42, -.15), elbow=(.185, .27, -.06), wrist=(.190, .045, -.17), hip=(.080, .40, .20), hock=(.150, .22, .35),
                   ankle=(.155, .042, .24), tail=((.46, .30), (.50, .44), (.62, .54)))
    F = Fig('scavenger', r, par, tris=8000, h=.0090)
    RD, LT, DK = (.38, .055, .045), (.52, .11, .07), (.20, .025, .025)
    B = Part('body', 'skin', .42, tint=0)
    B.el('chest', (0, .425, -.10), (.100, .105, .145), RD, .04).el('hips', (0, .44, .04), (.074, .070, .12), RD, .04).el('hips', (0, .425, .19), (.080, .085, .085), RD, .035)
    B.rc('chest', (0, .50, -.15), (0, .505, .02), .030, .026, LT, .03).rc('hips', (0, .505, .02), (0, .47, .26), .026, .022, LT, .03)
    ribs(B, r, .080, .100, LT, n=0)
    for i in range(6):
        z = -.19 + .042 * i
        for s in (-1, 1):
            B.chain('chest' if i < 4 else 'hips', [[s * .018, .515, z, .010], [s * (.084 - .003 * i), .475, z - .004, .010], [s * (.098 - .005 * i), .410, z - .014, .009], [s * .055, .345 + .008 * i, z - .024, .006]], LT, .010)
    B.rc('neck', (0, .47, -.20), (0, .40, -.35), .050, .040, RD, .03)
    B.el('head', (0, .385, -.385), (.052, .048, .065), RD, .025).rc('head', (0, .375, -.41), (0, .345, -.500), .038, .029, LT, .018).el('head', (0, .415, -.405), (.046, .012, .030), LT, .010)
    B.rc('jaw', (0, .335, -.385), (0, .275, -.465), .029, .020, RD, .010)
    B.el('jaw', (0, .315, -.440), (.022, .012, .055), (.30, .03, .03), .004, (0, 24, 0), op='-')
    for s in (-1, 1):
        S = 'L' if s < 0 else 'R'
        B.el('head', (s * .034, .392, -.435), (.013, .010, .013), DK, .004, op='-').el('head', (s * .032, .392, -.430), (.010, .008, .009), (1.0, .72, .15), .001, tint=-1)
        B.chain('head', [[s * .040, .415, -.36, .014], [s * .075, .455, -.30, .009], [s * .088, .470, -.25, .002]], RD, .010)
        for i in range(5):
            z = -.436 - .0145 * i
            B.rc('head', (s * (.026 - .003 * i), .345 - .006 * i, z), (s * (.025 - .003 * i), .312 - .008 * i - .010 * (i == 3), z - .004), .0050, .001, (.84, .78, .60), .001, tint=-1)
            B.rc('jaw', (s * (.019 - .002 * i), .318 - .014 * i, z + .014), (s * (.020 - .002 * i), .348 - .014 * i, z + .006), .0045, .001, (.84, .78, .60), .001, tint=-1)
        a, b, c = r['upper_arm.' + S], r['forearm.' + S], r['hand.' + S]
        B.el('upper_arm.' + S, lerp(a, b, .12), (.036, .052, .044), LT, .025).rc('upper_arm.' + S, a, b, .032, .021, RD, .02).rc('forearm.' + S, b, c, .021, .015, RD, .012).el('forearm.' + S, lerp(b, c, .3) + [0, 0, .010], (.020, .050, .021), LT, .012)
        a, b, c = r['thigh.' + S], r['shin.' + S], r['foot.' + S]
        B.el('thigh.' + S, lerp(a, b, .25) + [0, .0, -.03], (.036, .090, .062), LT, .03).rc('thigh.' + S, lerp(a, b, .4) + [0, 0, -.02], b, .032, .018, RD, .02).rc('shin.' + S, b, c, .018, .014, RD, .010)
        for pw, bn in ((r['hand.' + S], 'hand.'), (r['foot.' + S], 'foot.')):
            B.el(bn + S, pw + [0, -.012, -.020], (.024, .019, .036), RD, .012)
            for i in (-1, 0, 1):
                q = pw + [i * .017, -.022, -.045]
                B.rc(bn + S, q + [0, .006, .015], q + [i * .008, -.004, -.022], .0105, .0085, RD, .006).rc(bn + S, q + [i * .008, -.004, -.022], q + [i * .014, -.014, -.058], .0080, .001, (.24, .10, .07), .002, tint=-1)
    B.chain(['hips', 'tail1', 'tail2'], [[0, .465, .22, .026], [0, .47, .30, .017], [0, .50, .44, .011], [0, .62, .54, .008]], RD, .012).rc('tail3', (0, .62, .54), (.0, .78, .565), .008, .005, RD, .006).el('tail3', (0, .79, .568), (.009, .024, .009), DK, .006)
    line = [[0, .465, -.30], [0, .525, -.17], [0, .530, .0], [0, .500, .20], [0, .475, .30]]
    spikes(B, [(b, r[b]) for b in ('neck', 'chest', 'hips')], line, 13, .100, .014, DK, lean=.65)
    for s in (-1, 1):
        spikes(B, [(b, r[b]) for b in ('chest', 'hips')], [[s * .045, .505, -.20], [s * .060, .505, .0], [s * .045, .485, .20]], 8, .062, .011, DK, lean=.8)
    B.paint = lambda v, n, c, a: stain(v, c, (.13, .012, .015), .48, .66, 15, amount=.7)
    F.bake(B)
    F.scale(1.08, poses=True)
    S = dict(at=(0, .44, .20), chest=(0, -2, 0), neck=(0, -8, 0), head=(0, 6, 0), jaw=(0, -6, 0), rh=(.21, .045, -.14), lh=(-.24, .045, -.32), rhp=(.7, .2, 1), lhp=(-.7, .2, 1), rhd=(.1, 0, -1), lhd=(-.1, 0, -1),
             rf=(.18, .042, .30), lf=(-.17, .042, .16), rfp=(.2, .2, 1), lfp=(-.2, .2, 1), tail1=(6, 0, 0), tail2=(8, 0, 0))
    stand = [(0, S), (.25, put(S, at_=(0, -.008, 0), tail1=(-6, 6, 0), tail2=(-16, 0, 0), tail3=(-20, 0, 0), head=(8, 4, 0))), (.5, put(S, at_=(0, -.014, 0), jaw=(0, -14, 0), head=(0, 0, 4))), (.75, put(S, at_=(0, -.006, 0), tail1=(12, -4, 0), tail2=(20, 0, 0), tail3=(24, 0, 0), head=(-8, 6, 0)))]
    wind = put(S, at=(0, .40, .26), hips=(0, 4, 0), chest=(0, 6, 0), head=(0, 16, 0), jaw=(0, -26, 0), rh=(.16, .20, -.30), lh=(-.16, .17, -.38), tail1=(0, 30, 0), tail2=(0, 20, 0))
    strike = put(S, at=(0, .46, .06), hips=(0, 34, 0), chest=(0, 16, 0), neck=(0, -10, 0), head=(0, 0, 0), jaw=(0, -46, 0), rh=(.15, .80, -.58), lh=(-.13, .70, -.64), rhp=(.6, -.4, .6), lhp=(-.6, -.4, .6), rhd=(.1, .5, -1), lhd=(-.1, .4, -1),
                 rf=(.14, .042, .20), lf=(-.14, .042, .12), tail1=(0, -30, 0), tail2=(10, -20, 0))
    hurt = put(S, at=(0, .46, .26), hips=(0, 24, 0), chest=(8, 14, 0), head=(-14, 26, 0), jaw=(0, -34, 0), rh=(.30, .50, -.16), lh=(-.24, .30, -.30))
    standard(F, S, wind, strike, key=6.5 / 12, hold=.5, stand=stand, hurt=[(0, S), (.4, hurt), (1, S)], dead=roll_over(S, flat=.115, legs=1.15, tail={'tail1': (0, -8, 0), 'tail2': (30, 10, 0), 'tail3': (30, 0, 0)}))
    table(F, 'WALK', trot(S, .40, .09, .025, tail=12), sub=1, loop=True)
    eat = [put(S, at=(0, .40, .20), hips=(0, -10, 0), chest=(0, -16, 0), neck=(x, -20, 0), head=(x, -16 + y, 0), jaw=(0, j, 0), tail1=(x, 14, 0), tail2=(x * 2, 20, 0)) for x, y, j in ((0, 0, -8), (8, -8, -30), (-4, 6, -4), (-10, -6, -28), (4, 4, -6))]
    table(F, 'SPECIAL', [(0, S), (.18, eat[0]), (.34, eat[1]), (.50, eat[2]), (.66, eat[3]), (.82, eat[4]), (1, S)], sub=2)
    F.grade = (1.0, .90)
    F.meta = {'raw': 'scav_scav', 'frames': [12, 8, 12, 6, 20, 11], 'strike': 7, 'ramps': [['red', 'red8', 'beige']]}
    return F


def goat_rig(k=1.0, extra=None):
    r, par = joints(extra=extra, hip=.76, hw=.105, torso=.47, sh=.215, up=.250, fore=.225, knee=.50, kw=.155, ankle=.25, aw=.165, neck=.050, nz=-.055, spread=.42)
    for S, s in SIDES:
        r['shin.' + S] = np.array([s * .155, .490, -.085])
        r['foot.' + S] = np.array([s * .165, .240, .085])
    return r, par


def goat_body(F, r, cols=((.50, .285, .24), (.56, .39, .30), (.36, .135, .065), (.20, .06, .035), (.10, .075, .06)), patch=(.52, .46, .29), nose=(.42, .20, .13), horn=(.72, .66, .50)):
    FL, LT, FUR, DK, HF = cols
    B = Part('body', 'skin', .48, tint=0)
    kit.trunk(B, r, w=.140, d=.100, chest=.205, cd=.135, col=FL, lit=LT, muscle=1.0, neck=.075, traps=1.1)
    kit.limbs(B, r, arm=.070, fore=.059, col=FL, lit=LT, muscle=1.0, legs=False, wrist=.043)
    for S, s in SIDES:
        kit.hand(B, r, S, 1.25, (.44, .20, .16), 'fist')
    B.paint = lambda v, n, c, a: stain(v, c * (1 - .30 * step(.035, 0, np.abs(fbm(v * 15 + 50) - .5))[:, None]), patch, .47, .60, 7, 5, .75)
    F.bake(B)
    L = Part('fur', 'fur', .80, tint=1)
    L.el('hips', r['hips'] + [0, -.01, .01], (.150, .105, .118), FUR, .05)
    for S, s in SIDES:
        a, b, c = r['thigh.' + S], r['shin.' + S], r['foot.' + S]
        h = np.array([s * .165, .0, .010])
        F.hoof['foot.' + S] = h
        L.el('thigh.' + S, lerp(a, b, .35) + [0, 0, .015], (.098, .165, .115), FUR, .05).rc('thigh.' + S, a, b, .098, .066, FUR, .05)
        L.rc('shin.' + S, b, c, .064, .040, FUR, .035).el('shin.' + S, lerp(b, c, .30) + [0, 0, .030], (.055, .085, .055), FUR, .03).el('shin.' + S, c + [0, .005, .022], (.034, .045, .034), FUR, .02)
        L.rc('foot.' + S, c, h + [0, .070, .015], .037, .032, FUR, .018).el('foot.' + S, h + [0, .070, .010], (.044, .030, .046), DK, .012)

    def bands(v, n, c, a):
        d = step(.45, .60, fbm(np.c_[v[:, 0] * 3, v[:, 1] * 22 + v[:, 2] * 9, v[:, 2] * 3]))[:, None]
        return c * (1 - .55 * d)
    L.paint = bands
    F.bake(L)
    H = Part('hoof', 'bone', .4, res=.8)
    for S, s in SIDES:
        h = F.hoof['foot.' + S]
        for x in (-.018, .018):
            H.rc('foot.' + S, h + [x, .055, -.002], h + [x * 1.15, .016, -.022], .027, .031, HF, .003)
    F.bake(H)
    o = r['head'] + [0, .015, -.015]
    N = Part('head', 'fur', .75, tint=1)
    N.rc('neck', r['neck'] + [0, -.045, .045], o + [0, .06, .02], .095, .068, FUR, .04)
    N.el('head', o + [0, .085, -.005], (.076, .080, .092), FUR, .03).rc('head', o + [0, .080, -.05], o + [0, -.005, -.200], .062, .040, FUR, .025).el('head', o + [0, -.006, -.205], (.040, .032, .028), nose, .014)
    N.rc('jaw' if 'jaw' in r else 'head', o + [0, .025, -.055], o + [0, -.030, -.150], .032, .022, FUR, .012).el('head', o + [0, .112, -.062], (.060, .014, .026), LT, .012)
    for i in range(3):
        N.rc('head', o + [(i - 1) * .012, -.035, -.135], o + [(i - 1) * .016, -.125 - .02 * (i == 1), -.125], .016, .003, DK, .008)
    for s in (-1, 1):
        N.el('head', o + [s * .050, .092, -.095], (.014, .011, .015), DK, .004, op='-').el('head', o + [s * .047, .092, -.089], (.012, .0095, .011), (.95, .70, .15), .001, tint=-1)
        N.el('head', o + [s * .018, .002, -.230], (.007, .007, .007), DK, .002, op='-')
        N.chain('head', [[s * .060, o[1] + .095, o[2] + .015, .017], [s * .110, o[1] + .090, o[2] + .030, .021], [s * .160, o[1] + .060, o[2] + .040, .003]], FUR, .010)
    F.bake(N)
    R = Part('horns', 'bone', .4, res=.75)
    kit.horns(R, 'head', (.036, o[1] + .145, o[2] + .0), [(0, 0, 0), (.012, .085, .010), (.030, .180, .030), (.056, .270, .046), (.088, .350, .042)], horn, .026)
    F.bake(R)
    F.bake(kit.belt(r, .800, .152, .112, (.14, .10, .07), .020, (.40, .36, .28)))
    F.grade = (.95, .82)
    return F


GOAT_FEET = dict(rf=(.15, .24, .27), rfr=(-14, 0, 0), rfp=(.35, .1, -1), lf=(-.18, .24, -.02), lfr=(12, 0, 0), lfp=(-.35, .1, -1))


@figure
def goat_mace():
    r, par = goat_rig()
    F = Fig('goat_mace', r, par, tris=9000, h=.0125)
    goat_body(F, r)
    g = r['grip.R']
    F.bake(Part('haft', 'wood', .6, res=.7).rc('hand.R', g + [0, 0, .12], g + [0, 0, -.33], .017, .015, (.24, .15, .09), .004).rc('hand.R', g + [0, 0, .06], g + [0, 0, -.06], .021, .021, (.16, .10, .07), .003))
    M_ = Part('mace', 'metal', .4, .6, res=.75)
    c = g + [0, 0, -.40]
    M_.el('hand.R', c, (.068, .068, .068), (.30, .31, .34), .01).rc('hand.R', g + [0, 0, -.30], c, .024, .026, (.30, .31, .34), .008)
    for i in range(18):
        ph, th = np.arccos(1 - 2 * (i + .5) / 18), i * 2.39996
        d = np.array([np.sin(ph) * np.cos(th), np.sin(ph) * np.sin(th), np.cos(ph)])
        if d[2] < .85:
            M_.rc('hand.R', c + d * .055, c + d * .112, .015, .001, (.44, .45, .48), .004)
    F.bake(M_)
    F.scale(1.10, poses=True)
    S = dict(at=(0, .660, .07), hips=(0, -12, 0), spine=(0, -6, 0), chest=(0, -6, 0), neck=(0, -4, 0), head=(0, 8, 0), rg=(.44, .86, -.14), rhp=(1, -.2, .5), rhd=(.02, .92, -.25), lh=(-.40, .66, -.22), lhp=(-1, 0, .7), **GOAT_FEET)
    wind = put(S, at=(0, .725, .08), hips=(0, -2, 0), spine=(-6, 0, 0), chest=(-16, 8, -8), head=(18, 0, 0), rg=(.46, 1.62, .10), rhp=(1, -.2, -.2), rhd=(-.75, .20, .65), lh=(-.34, .84, -.42))
    strike = put(S, at=(0, .70, -.02), hips=(6, -10, 0), chest=(20, -4, 4), head=(-20, 6, 0), rg=(.16, 1.32, -.60), rhp=(1, .2, .3), rhd=(-.08, .55, -.85), lh=(-.44, .74, .02))
    after = put(strike, rg=(-.10, .62, -.62), rhd=(-.35, -.55, -.75), chest=(28, -24, 6), at=(0, .66, -.04), lh=(-.50, .86, .16))
    walk0 = put(S, at=(0, .70, .02), hips=(0, -16, 0), chest=(0, -10, 0), head=(0, 20, 0), rg=(.40, .80, -.14), rhd=(.05, .85, -.5), lh=(-.38, .72, -.14))
    hurt = put(S, at=(0, .73, .14), hips=(0, 4, 0), chest=(4, 20, 6), head=(-10, 18, 0), rg=(.56, .80, .10), rhd=(.7, .25, -.4), lh=(-.34, 1.48, -.06), lhp=(-1, -.2, .2))
    d = fall(S, 'front', flat=.17, spread=.36, legs=.25)
    standard(F, S, wind, strike, key=7.5 / 12, after=after, wb=walk0, wk=dict(stride=.62, lift=.11, bob=.03, swing=.08, foot=0, wide=.16), hurt=[(0, S), (.4, hurt), (1, S)], dead=d)
    side = put(S, chest=(-30, -4, 0), spine=(-12, 0, 0), head=(34, 0, 0), rg=(.72, .92, .10), rhd=(1, .06, .1), rhp=(.3, -.4, 1), lh=(-.30, .96, -.40))
    sweep = put(S, at=(0, .72, -.04), chest=(38, -4, 0), spine=(14, 0, 0), hips=(12, -6, 0), head=(-46, 4, 0), rg=(-.16, 1.04, -.62), rhd=(-.95, .02, -.3), rhp=(1, .1, .2), lh=(-.60, .92, .20), lhp=(-.5, -.2, 1))
    table(F, 'SPECIAL', [(0, S), (.22, put(side, at=(0, .66, .10))), (.36, side), (.60, put(sweep, rg=(.34, 1.06, -.60), rhd=(.2, .05, -1), chest=(10, -4, 0))), (.72, sweep), (1, S)], sub=2, action=.62)
    F.meta = {'raw': 'goatmace_goat', 'frames': [12, 8, 12, 6, 20, 12], 'strike': 8, 'ramps': [['beige', 'yellow'], ['orange', 'red']]}
    return F


@figure
def goat_bow():
    r, par = goat_rig()
    F = Fig('goat_bow', r, par, tris=9000, h=.0125)
    goat_body(F, r)
    Q = Part('quiver', 'leather', .6, res=.9)
    Q.rc('chest', (-.12, .90, .175), (.15, 1.36, .185), .044, .052, (.40, .30, .18), .006).rc('chest', (.143, 1.345, .185), (.155, 1.370, .185), .058, .058, (.34, .12, .08), .004)
    F.bake(Q)
    A = Part('arrows', 'wood', .7, res=.7)
    for i in range(5):
        o = np.array([.150 + .020 * np.cos(i * 1.3), 1.37, .185 + .020 * np.sin(i * 1.3)])
        A.rc('chest', o, o + [.045, .080 + .012 * (i % 2), 0], .006, .010, (.62, .30, .24), .001)
    F.bake(A)
    B = Part('strap', 'plain', .7)
    kit.trunk(B, r, w=.140, d=.100, chest=.205, cd=.135, muscle=1.0, neck=.075, traps=1.1)
    B.cut = lambda p, d: np.maximum.reduce([np.abs(d - .006) - .009, np.abs(p[..., 0] * .72 - (p[..., 1] - 1.10) * .70) - .026, .86 - p[..., 1], p[..., 1] - 1.30])
    B.paint = lambda v, n, c, a: np.array([.22, .13, .08]) * (.6 + .7 * fbm(v * 30)[:, None])
    F.bake(B)
    bow(F, 'hand.L', r['grip.L'], ln=.42, curve=.15, col=(.42, .33, .22), r0=.013)
    F.scale(1.10, poses=True)
    S = dict(at=(0, .665, .07), hips=(-18, -8, 0), spine=(-4, -4, 0), chest=(-18, -6, 0), neck=(0, -4, 0), head=(36, 6, 0), rh=(.36, 1.04, .02), rhp=(1, .2, .6), lg=(-.10, .90, -.46), lhp=(-.8, -.3, .3), lhd=(.05, -.20, -1, .2, 1, 0), **GOAT_FEET)
    wind = put(S, rh=(.06, 1.14, -.44), rhp=(1, .2, .2), lg=(-.12, 1.06, -.54), lhd=(0, 0, -1, .1, 1, 0))
    strike = put(S, hips=(-26, -6, 0), chest=(-34, 0, 0), head=(58, 0, 0), rh=(.22, 1.26, .06), rhp=(1, .3, .5), lg=(-.08, 1.18, -.66), lhd=(0, 0, -1, .06, 1, 0))
    walk0 = put(S, at=(0, .70, .02), hips=(0, -16, 0), chest=(0, -10, 0), head=(0, 20, 0), rh=(.38, .74, -.10), rhp=(1, 0, .7), lg=(-.38, .74, -.20), lhp=(-1, 0, .7), lhd=(0, -.5, -1, .1, 1, -.4))
    hurt = put(S, at=(0, .72, .14), chest=(-10, 18, 6), head=(24, 16, 0), rh=(.46, 1.02, -.10), lg=(-.44, 1.14, -.22))
    standard(F, S, wind, strike, key=12.5 / 16, hold=.42, after=put(strike, rh=(.30, 1.22, .12)), wb=walk0, wk=dict(stride=.62, lift=.11, bob=.03, swing=.08, foot=0, wide=.16), hurt=[(0, S), (.4, hurt), (1, S)],
             dead=fall({k: v for k, v in S.items() if k not in ('lg', 'lhd')} | {'lh': (-.2, .8, -.3)}, 'front', flat=.17, spread=.44, legs=.28))
    F.meta = {'raw': 'goatbow_goatb', 'frames': [12, 8, 16, 6, 20, 0], 'strike': 13, 'ramps': [['beige', 'yellow'], ['orange', 'red']]}
    return F


@figure
def fiend():
    r, par = joints(hip=1.02, hw=.038, torso=.20, sh=.075, up=.115, fore=.115, knee=.90, kw=.055, ankle=.775, aw=.060, neck=.012, nz=-.040, spread=.6,
                    extra={'wing.L': ('chest', (-.035, 1.215, .055)), 'wing2.L': ('wing.L', (-.215, 1.385, .100)), 'tail1': ('hips', (0, 1.00, .045))})
    F = Fig('fiend', r, par, tris=7000, h=.0075)
    BD, LT, WG = (.25, .085, .080), (.34, .125, .11), (.21, .042, .040)
    B = Part('body', 'skin', .5, tint=0)
    kit.trunk(B, r, w=.044, d=.036, chest=.066, cd=.048, col=BD, lit=LT, muscle=.8, neck=.024, traps=.8)
    kit.limbs(B, r, arm=.022, fore=.018, thigh=.030, calf=.021, col=BD, lit=LT, muscle=.8, ankle=.013, wrist=.012)
    o = r['head'] + [0, .042, -.004]
    B.el('head', o, (.036, .038, .042), BD, .014).el('head', o + [0, -.020, -.030], (.026, .020, .026), BD, .010).el('head', o + [0, -.024, -.050], (.020, .009, .014), (.10, .02, .02), .002, op='-')
    for s in (-1, 1):
        S = 'L' if s < 0 else 'R'
        B.el('head', o + [s * .017, .004, -.036], (.0075, .005, .005), (1.0, .60, .12), .001, tint=-1)
        B.chain('head', [[s * .028, o[1] + .018, .0, .013], [s * .048, o[1] + .050, .014, .009], [s * .062, o[1] + .085, .020, .001]], BD, .006)
        for x in (.006, .014):
            B.rc('head', o + [s * x, -.014, -.052], o + [s * x, -.030, -.054], .0035, .0008, (.86, .80, .62), .001, tint=-1)
        h, f = r['hand.' + S], r['foot.' + S]
        B.el('hand.' + S, h + [0, -.012, 0], (.014, .018, .015), BD, .006)
        for i in (-1, 0, 1):
            B.rc('hand.' + S, h + [0, -.022, i * .010], h + [-s * .010, -.058, i * .017 - .008], .0065, .001, (.26, .18, .12), .003, tint=-1)
            B.rc('foot.' + S, f + [0, 0, 0], f + [i * .012, -.045, -.030], .010, .006, BD, .005).rc('foot.' + S, f + [i * .012, -.045, -.030], f + [i * .016, -.075, -.028], .006, .001, (.26, .18, .12), .001, tint=-1)
    B.chain('tail1', [[0, 1.00, .040, .013], [0, .93, .095, .010], [0, .84, .120, .007], [0, .77, .100, .002]], BD, .008)
    F.bake(B)
    for S, s in SIDES:
        kit.wing(F, S, ('wing.', 'wing2.'), {'root': (.035, 1.215, .055), 'elbow': (.125, 1.300, .085), 'wrist': (.215, 1.385, .100), 'tips': [(.520, 1.215, .150), (.470, 1.060, .165), (.340, .965, .150)], 'heel': (.050, 1.045, .075)},
                 WG, thick=.004, tint=1, arm_col=LT, arm_r=.0105, sag=.055, cols=6)
    F.scale(1.16, poses=True)
    S = dict(at=(0, .95, 0), hips=(0, -24, 0), chest=(0, 10, 0), head=(0, 12, 0), rh=(.15, .98, -.12), lh=(-.15, .98, -.12), rhp=(1, 0, .5), lhp=(-1, 0, .5), rf=(.065, .75, .10), lf=(-.065, .73, .06), rfp=(.4, 0, -1), lfp=(-.4, 0, -1),
             rfr=(0, -40, 0), lfr=(0, -40, 0))

    def flap(p, a, b, dy=0.0):
        return put(p, at_=(0, dy, 0), **{'wing__R': (0, 0, a), 'wing__L': (0, 0, -a), 'wing2__R': (0, 0, b), 'wing2__L': (0, 0, -b)})
    beat = [(0, 16, -6, -.020), (.17, 38, 4, -.045), (.33, 30, 26, -.02), (.5, -6, 22, .03), (.67, -34, 2, .045), (.83, -14, -24, .015)]
    stand = [(t, flap(S, a * .8, b * .8, y)) for t, a, b, y in beat]
    fly = [(t, flap(put(S, hips=(0, -44, 0), head=(0, 30, 0)), a, b, y)) for t, a, b, y in beat]
    dive = put(S, at=(0, .92, .04), hips=(0, -10, 0), chest=(0, 14, 0), rf=(.10, .66, -.10), lf=(-.10, .68, -.06))
    bite = put(S, at=(0, .62, -.30), hips=(0, -34, 0), chest=(0, -6, 0), head=(0, 26, 0), rh=(.12, .70, -.58), lh=(-.12, .68, -.58), rhp=(1, .2, .3), lhp=(-1, .2, .3), rf=(.10, .40, -.44), lf=(-.10, .42, -.40), rfr=(0, 20, 0), lfr=(0, 20, 0))
    hurt = put(S, at=(0, .97, .14), hips=(0, 16, 0), chest=(0, 18, 0), head=(0, 24, 0), rh=(.24, 1.09, .0), lh=(-.24, 1.07, .0))
    lie = put(S, at=(0, .07, .02), lie=(20, 78, 14), hips=(0, 0, 0), rh=(.17, .15, .03), lh=(-.18, .10, .03), rf=(.10, -.10, .02), lf=(-.05, -.08, .02))
    table(F, 'STAND', stand, sub=2, loop=True, length=.62)
    table(F, 'WALK', fly, sub=2, loop=True)
    table(F, 'ATTACK', [(0, flap(S, 10, 0)), (.24, flap(dive, 44, 20)), (.45, flap(bite, 50, 10)), (.60, flap(put(bite, at=(0, .70, -.24)), -10, 10)), (.8, flap(put(S, at=(0, .87, -.06)), -30, 0)), (1, flap(S, 10, 0))], sub=2, action=.45)
    table(F, 'GOTHIT', [(0, flap(S, 10, 0)), (.35, flap(hurt, 34, 26)), (.7, flap(put(hurt, at=(0, .93, .06)), -20, 0)), (1, flap(S, 10, 0))], sub=2)
    table(F, 'DEATH', [(0, flap(put(S, lie=(0, 0, 0)), 10, 0)), (.15, flap(put(hurt, lie=(0, 20, 0)), 40, 30)), (.40, flap(put(S, at=(0, .62, .04), lie=(10, 50, 20)), 60, 20)), (.62, flap(lie, 6, -4)), (.72, flap(put(lie, at=(0, .10, .02)), 14, 4)), (1, flap(lie, -2, -6))], sub=2)
    F.grade = (1.0, .68)
    F.meta = {'raw': 'bat_bat', 'frames': [9, 13, 10, 9, 13, 0], 'strike': 5, 'hover': .6, 'ramps': [['beige', 'gray', 'red'], ['blue']], 'limit': 8000}
    return F


@figure
def skeleton_king():
    r, par = joints(hip=1.06, hw=.090, torso=.52, sh=.215, up=.335, fore=.300, knee=.555, kw=.115, ankle=.075, aw=.130, neck=.075, nz=-.03, spread=.36)
    F = Fig('skeleton_king', r, par, tris=11000, h=.0120)
    IR, IL, GD = (.22, .22, .24), (.40, .40, .43), (.56, .47, .26)
    B = Part('bones', 'bone', .5)
    kit.bones(B, r, 1.45, BONE, w=.150)
    F.bake(B, soft=.006)
    H = Part('skull', 'bone', .45, res=.7)
    kit.skull(H, r, 1.36, BONE, glow=(.90, .22, .06))
    F.bake(H, soft=.004)
    o = r['head'] + [0, .130, 0]
    C = Part('crown', 'bone', .35, res=.7)      # the crown has grown into the skull: bone spikes on a gold band
    C.add('head', lambda p: np.maximum(np.abs(np.hypot(p[..., 0] / .112, (p[..., 2] - o[2] - .020) / .132) - 1) * .115 - .010, np.abs(p[..., 1] - o[1] - .055 - .10 * (p[..., 2] - o[2]) * -.6) - .020), GD, .004, lo=o - [.15, .06, .16], hi=o + [.15, .14, .20])
    for i, (x, z, h) in enumerate(((-.108, -.01, .190), (.108, -.01, .190), (-.062, -.105, .095), (.062, -.105, .095), (0, -.118, .135), (-.09, .09, .10), (.09, .09, .10), (0, .155, .09))):
        out = np.array([x * .55, 0, z * .3])
        C.chain('head', [[o[0] + x, o[1] + .055, o[2] + z, .020], [o[0] + x + out[0] * .7, o[1] + .055 + h * .55, o[2] + z + out[2], .013], [o[0] + x + out[0] * .75, o[1] + .055 + h, o[2] + z + out[2], .002]], (.70, .62, .42), .008)
    F.bake(C)
    # torn black mail over the ribs, wound round the shoulders in folds
    W = Part('wrap', 'cloth', .40, .30)
    W.el('chest', (0, 1.44, .01), (.215, .185, .165), IR, .05).el('chest', (0, 1.30, .015), (.170, .13, .135), IR, .05).rc('chest', (-.20, 1.58, .01), (.20, 1.57, .01), .105, .105, IR, .05)
    for S, s in SIDES:
        a, b = r['upper_arm.' + S], r['forearm.' + S]
        W.el('upper_arm.' + S, lerp(a, b, .10), (.140, .135, .140), IR, .04, (0, 0, s * 20)).rc('upper_arm.' + S, lerp(a, b, .1), lerp(a, b, .45), .100, .085, IR, .03)

    def wrap(p, d):
        d = d + .019 * np.sin(p[..., 1] * 58 + p[..., 0] * 34 + 2.6 * np.sin(p[..., 0] * 7 + p[..., 2] * 8))
        low = 1.235 + .05 * np.sin(p[..., 0] * 17 + 1) + .10 * (fbm(p * 7) - .5)
        neck = .098 - np.hypot(p[..., 0], p[..., 2] + .02)
        return np.maximum.reduce([np.maximum(d, -(d + .022)), low - p[..., 1] - 1.0 * (np.abs(p[..., 0]) > .24), np.where(p[..., 1] > 1.54, neck, -1.)])
    W.cut = wrap
    W.paint = lambda v, n, c, a: c * (.40 + 1.05 * step(.30, .98, n[:, 1:2]))
    F.bake(W)
    P = Part('plates', 'metal', .42, .55)
    for S, s in SIDES:
        a, b, c = r['forearm.' + S], r['hand.' + S], r['shin.' + S]
        P.rc('forearm.' + S, lerp(a, b, .42), lerp(a, b, .98), .040, .034, IR, .004)
        for t in (.46, .66, .88):
            P.rc('forearm.' + S, lerp(a, b, t), lerp(a, b, t + .05), .047, .044, IL, .004)
        P.el('shin.' + S, c + [0, .015, -.030], (.050, .062, .034), IR, .010).rc('shin.' + S, c + [0, -.03, -.022], c + [s * .004, -.13, -.014], .036, .024, IL, .010)
        q = lerp(r['upper_arm.' + S], r['forearm.' + S], .06) + [s * .03, .075, 0]
        P.chain('upper_arm.' + S, [[*q, .034], [*(q + [s * .045, .045, 0]), .018], [*(q + [s * .062, .100, 0]), .002]], IL, .010)
    F.bake(P)
    F.bake(kit.belt(r, 1.075, .125, .090, (.13, .11, .10), .024, (.50, .42, .22)))
    g = r['grip.R']
    F.bake(Part('hilt', 'leather', .5, res=.7).rc('hand.R', g + [0, 0, .20], g + [0, 0, -.075], .017, .017, (.30, .14, .11), .004).el('hand.R', g + [0, 0, .22], (.030, .030, .026), GD, .004).rc('hand.R', g + [0, .14, -.085], g + [0, -.14, -.085], .014, .014, GD, .004))
    F.blade('hand.R', [(0, .044, 0), (1.00, .036, 0), (1.13, 0, 0), (1.00, -.036, 0), (0, -.044, 0), (0, 0, 1)], g + [0, 0, -.09], (90, 0, 0), .010, (.52, .53, .56))
    up = np.array([.24, .95, -.16]) / np.linalg.norm([.24, .95, -.16])
    F.scale(1.07, poses=True)
    rg = np.array([.17, 1.12, -.36])
    S = dict(at=(0, 1.02, .04), hips=(-8, -2, 0), chest=(-8, -6, 0), head=(16, 2, 0), rg=rg, rhp=(1, -.1, .4), rhd=tuple(up), lg=rg - up * .13, lhp=(-1, -.1, .3), lhd=tuple(up),
             rf=(.16, .075, .24), rfr=(-20, 0, 0), rfp=(.2, 0, -1), lf=(-.17, .075, -.20), lfr=(10, 0, 0), lfp=(-.2, 0, -1))

    def two(p, g0, d, **kw):
        d = np.array(d, float) / np.linalg.norm(d)
        g0 = np.array(g0, float)
        return put(p, rg=g0, rhd=tuple(d), lg=g0 - d * .13, lhd=tuple(d), **kw)
    wind = two(S, (.30, 1.62, .06), (-.10, .45, .88), at=(0, 1.04, .06), chest=(-20, 8, 0), head=(26, -2, 0), rhp=(1, .2, -.1), lhp=(-1, .2, -.4))
    strike = two(S, (.05, 1.26, -.60), (-.04, .42, -.92), at=(0, .98, -.05), hips=(4, -4, 0), chest=(16, -16, 0), head=(-18, 14, 0), rhp=(1, .1, .3), lhp=(-1, .1, .3))
    after = two(S, (-.10, .82, -.56), (-.20, -.45, -.86), at=(0, .94, -.06), chest=(24, -26, 0), head=(-22, 22, 0))
    hurt = two(S, (.44, 1.10, -.14), (.30, .90, .10), at=(0, 1.02, .10), chest=(6, 14, 4), head=(-6, 14, 0), lh=(-.46, 1.02, -.08))
    base = {k: v for k, v in S.items() if k not in ('lg', 'lhd')} | {'lh': (-.24, .9, -.3)}
    standard(F, S, wind, strike, key=7.5 / 16, after=after, wk=dict(stride=.72, lift=.10, bob=.03, hold=True, foot=1.1, twist=5), hurt=[(0, S), (.4, hurt), (1, S)], dead=fall(base, 'back', flat=.15, spread=.44, legs=.38))
    down = two(S, (.34, .98, -.26), (.42, -.88, -.10), chest=(-6, -4, 0), lh=(-.40, .92, -.08))
    table(F, 'SPECIAL', [(0, S), (.25, down), (.55, put(down, chest=(-14, 6, 0), head=(20, 16, 0))), (.78, down), (1, S)], sub=2)
    F.meta = {'raw': 'sking_sking', 'frames': [8, 6, 16, 6, 16, 6], 'strike': 8, 'limit': 12000, 'ramps': [['beige', 'red'], ['gray']]}
    return F
