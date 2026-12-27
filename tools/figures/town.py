"""Tristram's people and cows, sculpted, dressed and posed after the original's sprites. Each has one table, STAND: the
original's idle movement as a loop. Meta: turn = degrees between the way the sprite is drawn and the way the engine says it
faces, label = height of the name over the feet."""
import numpy as np

import kit
from heroes import LEG, TRUNK, Hero, ab, along, be, both, edged, man, woman
from kit import SIDES, joints, lerp, skirt
from pose import breathe, put, table
from sculpt import Fig, Part, fbm, stain, step

FIGURES = {}
BLACK, GOLD = (.055, .05, .05), (.74, .58, .22)


def person(name, raw, label, turn=0.0, tris=9000):
    """Files a townsman. The function builds the body and returns (Hero, keys of the loop, its length in seconds)."""
    def deco(fn):
        def build():
            h, keys, length = fn()
            h.F.meta = {'need': ['STAND'], 'label': label, 'turn': turn, 'limit': tris, 'raw': {'STAND': 'towners_' + raw}, 'one_dir': True, 'frames': [20] * 6}
            table(h.F, 'STAND', keys, sub=4, loop=True, length=length)
            return h.F
        FIGURES['town_' + name] = build
        return fn
    return deco


class Folk(Hero):
    def __init__(s, name, tris=9000, h=.0105, **jo):
        super().__init__(name, 'l', tris, h, **jo)
        s.F.name = 'town_' + name
        s.F.grade = (.95, .92)

    def shell(s, name, col, pts, kind='cloth', rough=.85, folds=None, k=.03, paint=None, res=.9, cut=None):
        """Loose cloth along a chain of (bone, from, to, r0, r1)."""
        P = Part(name, kind, rough, res=res)
        for b, p, q, r0, r1 in pts:
            P.rc(b, p, q, r0, r1, col, k)
        f = folds or kit.folds(60, .004)
        P.cut = (lambda p, d: np.maximum(d + f(p), cut(p))) if cut else (lambda p, d: d + f(p))
        P.paint = paint
        s.F.bake(P)
        return P

    def sleeve(s, S, col, r0, r1, to=1.0, open_=0.0, kind='cloth', folds=None, top=-.12, paint=None):
        """A sleeve from the shoulder to `to` (0..1 upper arm, 1..2 forearm); open_ = hollow at its end by this wall."""
        a, b, c = s.r['upper_arm.' + S], s.r['forearm.' + S], s.r['hand.' + S]
        e = lerp(a, b, to) if to <= 1 else lerp(b, c, to - 1)
        m = (r0 + r1) / 2
        pts = [('upper_arm.' + S, lerp(a, b, top), e, r0, r1)] if to <= 1 else [('upper_arm.' + S, lerp(a, b, top), b, r0, m), ('forearm.' + S, b, e, m, r1)]
        ax = (e - (a if to <= 1 else b)) / np.linalg.norm(e - (a if to <= 1 else b))
        f = folds or kit.folds(75, .005)
        P = Part('sleeve', kind, .85, res=.85)
        for b_, p, q, u, v in pts:
            P.rc(b_, p, q, u, v, col, .03)

        def cut(p, d):
            d = d + f(p)
            d = np.maximum(d, (p - e) @ ax)
            if open_:
                near = (p - e) @ ax > -.07
                d = np.maximum(d, -(d + open_) - 9 * ~near)
            return d
        P.cut, P.paint = cut, paint
        s.F.bake(P)

    def bare_arms(s, col, t0=.4):
        for S, _ in SIDES:
            s.layer('arm', 'skin', col, .0, along(s.r, 'upper_arm.' + S, 'forearm.' + S, t0, 2.1), ('upper_arm.' + S, 'forearm.' + S), .55)

    def trousers(s, col, y0, w=.012, top=None, folds=None, paint=None, baggy=0.0):
        r = s.r
        if not baggy:
            return s.layer('trousers', 'cloth', col, w, both(be(top or r['hips'][1] + .10), ab(y0)), LEG, .85, folds=folds or kit.folds(60, .005), paint=paint)
        P = Part('trousers', 'cloth', .9, res=.95).el('hips', r['hips'] + [0, 0, .01], (s.wide * 1.05, .10, s.deep * 1.12), col, .03)
        for S, sg in SIDES:
            t, k, f = r['thigh.' + S], r['shin.' + S], r['foot.' + S]
            P.rc('thigh.' + S, t, k + [0, .02, 0], baggy * 1.05, baggy * .86, col, .04).rc('shin.' + S, k + [0, .02, 0], lerp(k, f, .8), baggy * .86, baggy * .72, col, .03)
        f_ = folds or kit.folds(55, .006)
        P.cut = lambda p, d: np.maximum.reduce([d + f_(p), y0 - p[..., 1], p[..., 1] - (top or r['hips'][1] + .10)])
        P.paint = paint
        s.F.bake(P)
        return P


def folk(name, w, d, chest, cd, arm, forearm, thigh, calf, muscle, neck_r, col, belly=0.0, tris=9000, h=.0105, **jo):
    s = Folk(name, tris, h, **jo)
    s.neck, s.wide, s.deep = neck_r, w, d
    kit.trunk(s.flesh, s.r, w, d, chest, cd, belly=belly, col=col, muscle=muscle, neck=neck_r)
    kit.limbs(s.flesh, s.r, arm, forearm, thigh, calf, col=col, muscle=muscle)
    s.flesh.cut = lambda p, x: x
    return s


def stand(s, wide=.0, y=.0, out=22, **kw):
    """Standing at ease: weight on both feet, arms hanging."""
    r = s.r
    o = dict(at=(0, r['hips'][1] - .008 + y, 0))
    for S, k, sg in (('R', 'r', 1), ('L', 'l', -1)):
        f, a, e, w = (r[b + S] for b in ('foot.', 'upper_arm.', 'forearm.', 'hand.'))
        ln = np.linalg.norm(e - a) + np.linalg.norm(w - e)
        o[k + 'f'] = (f[0] + sg * wide, f[1], f[2])
        o[k + 'fr'] = (-sg * out, 0, 0)
        o[k + 'fp'] = (sg * .25, 0, -1)
        o[k + 'h'] = (a[0] + sg * .055, a[1] - ln * .965, -.035)
        o[k + 'hp'] = (sg * .7, -.3, 1)
    return put(o, **kw)


# ---- Griswold the blacksmith: bald and heavy, leather apron ----------------------------------------------------------
@person('griswold', 'smith_smithn', 1.84)
def griswold():
    SK, RUST, WINE, OLIVE, BOOT = (.80, .52, .45), (.50, .165, .06), (.36, .125, .105), (.36, .32, .20), (.24, .095, .06)
    s = folk('griswold', .165, .130, .190, .140, .074, .060, .108, .068, .6, .062, SK, .055, hip=.76, hw=.100, torso=.425, sh=.205, up=.215, fore=.205, spread=.44, aw=.115, kw=.108)
    r = s.r
    s.trousers(WINE, .30, baggy=.112)
    for S, g in SIDES:
        a = lerp(r['shin.' + S], r['foot.' + S], .36)
        s.F.bake(Part('cuff', 'cloth', .9, res=.8).el('shin.' + S, a, (.106, .024, .108), (.58, .53, .36), .01))
    s.bare_arms(SK, .5)
    for S, _ in SIDES:
        s.sleeve(S, OLIVE, .090, .094, .62, .012)
        s.layer('wrist', 'leather', (.34, .10, .05), .013, along(r, 'forearm.' + S, 'hand.' + S, .62, .98), ('forearm.' + S,), .5)
    s.hands(SK, size=1.12)
    s.layer('shirt', 'cloth', OLIVE, .012, lambda p: np.maximum.reduce([.86 - p[..., 1], p[..., 1] - 1.24, np.abs(p[..., 0]) - .20]), TRUNK, .9)
    s.layer('apron', 'leather', RUST, .026, lambda p: np.maximum.reduce([.74 - p[..., 1], p[..., 1] - 1.235 - .10 * np.abs(p[..., 0]), np.abs(p[..., 0]) - .235]), TRUNK, .5, folds=kit.folds(30, .004, 16), edge=(.30, .10, .05), w=.010)
    T = skirt(r, 'apronskirt', 'leather', RUST, .86, .46, .205, .222, .185, .180, z=-.02, rough=.5, fold=kit.pleats(8, .010, .85, .45))
    T.paint = lambda v, n, c, a: stain(v, c * np.where(np.abs(v[:, 0:1]) > .13, .62, 1.0), (.10, .05, .03), .45, .8, 8)
    s.F.bake(T)
    s.F.bake(kit.belt(r, .845, .212, .200, (.09, .055, .04), .024, GOLD, z=-.025))
    s.boots(BOOT, .26, .014, sole=(.28, .24, .13), wd=.054, ln=.185)
    s.head(1.06, stubble=.7, skin=SK, hair_col=(.10, .09, .09), jaw=1.16, brow=1.25, nose=1.15, beard=.012)
    s.layer('collar', 'cloth', (.12, .11, .11), .034, lambda p: np.maximum(1.205 - p[..., 1], p[..., 1] - 1.265), ('neck', 'chest'), .9)
    A = stand(s, .01, chest=(0, -3, 0), head=(0, -6, 0))
    B = put(A, rh=(.10, 1.03, -.26), lh=(-.02, .98, -.28), rhp=(1, -.5, .2), lhp=(-1, -.5, .2), rhd=(-1, .1, -.3, 0, 0, -1), lhd=(1, .15, -.3, 0, 0, -1), head_=(0, -6, 0))
    return s, [(0, A), (.22, put(A, chest_=(0, 1.5, 0))), (.40, B), (.50, put(B, rh_=(.03, .05, .02), rhd=(-1, .5, -.3, 0, 0, -1))), (.58, B), (.70, put(B, rh_=(.03, .05, .02), rhd=(-1, .5, -.3, 0, 0, -1))), (.78, B)], 7.2


# ---- Pepin the healer: white robe, arms folded -----------------------------------------------------------------------
@person('pepin', 'healer_healer', 1.82)
def pepin():
    SK, WHITE, SHADE = (.84, .62, .42), (.70, .695, .68), (.42, .30, .20)
    s = folk('pepin', .122, .095, .150, .104, .050, .042, .078, .052, .3, .048, SK, hip=.82, hw=.076, torso=.40, sh=.165, up=.215, fore=.210, spread=.38, aw=.085)
    r = s.r
    s.layer('fore', 'skin', SK, .0, along(r, 'forearm.L', 'hand.L', -.05, 1.05), ('forearm.L',), .5)
    s.layer('fore', 'skin', SK, .0, along(r, 'forearm.R', 'hand.R', -.05, 1.05), ('forearm.R',), .5)
    s.hands(SK, size=1.0, kind='skin')
    s.boots((.36, .33, .17), .30, .012, sole=(.15, .12, .06), wd=.041, ln=.175)
    s.layer('robe', 'cloth', WHITE, .020, lambda p: np.maximum.reduce([.84 - p[..., 1], p[..., 1] - 1.245, np.where(p[..., 2] < 0, 1.19 + 1.0 * np.abs(p[..., 0]) * 0 + .0, 9) * 0 - 1]), TRUNK, .9, folds=kit.folds(40, .005, 14))
    for S, _ in SIDES:
        s.sleeve(S, WHITE, .072, .076, 1.42, .012)
    s.F.bake(skirt(r, 'skirt', 'cloth', WHITE, .90, .17, .145, .168, .118, .145, thick=.022, rough=.9, z1=.01, fold=kit.pleats(9, .011, .88, .2)))
    s.F.bake(kit.belt(r, .905, .150, .124, (.10, .075, .06), .018, (.30, .24, .14)))
    s.layer('strap', 'leather', SHADE, .031, both(lambda p: np.abs((p - [0, 1.05, 0]) @ np.array([.66, .75, 0])) - .014, ab(.90), be(1.235)), TRUNK, .5, res=.75)
    P = Part('pouch', 'leather', .5, res=.7).el('hips', (-.178, .830, .0), (.036, .066, .050), (.36, .11, .06), .01).rc('hips', (-.165, .90, .0), (-.172, .84, .0), .012, .020, (.30, .09, .05), .01)
    s.F.bake(P)
    s.head(.98, hair='fringe', hair_col=(.52, .51, .49), stubble=.0, skin=SK, brow=1.0, nose=1.1, age=.5, beard=.015)
    A = stand(s, .0, rh=(-.09, 1.015, -.155), lh=(.10, .985, -.150), rhp=(1, -.7, .1), lhp=(-1, -.7, .1), rhd=(-1, .10, .05, 0, 0, -1), lhd=(1, .12, .05, 0, 0, -1), chest=(0, -2, 0))
    B = put(A, rh=(.07, 1.10, -.21), rhd=(-.5, 1, .1, -1, 0, 0), rhp=(1, -.8, .0), head_=(-8, -5, 0))
    return s, [(0, A), (.25, put(A, chest_=(0, 2, 0))), (.45, B), (.60, put(B, head_=(4, -3, 0))), (.78, A)], 8.0


# ---- Ogden the innkeeper -----------------------------------------------------------------------------------------------
@person('ogden', 'twnf_twnfn', 1.80)
def ogden():
    SK, BROWN, CAPE, OLIVE = (.72, .60, .42), (.21, .155, .085), (.34, .105, .045), (.44, .385, .23)
    s = folk('ogden', .135, .108, .162, .114, .058, .048, .090, .058, .35, .054, SK, .030, hip=.80, hw=.084, torso=.40, sh=.178, up=.215, fore=.210, spread=.40, aw=.095)
    r = s.r
    s.trousers(OLIVE, .24, baggy=.088)
    s.bare_arms(SK, .5)
    for S, _ in SIDES:
        s.sleeve(S, (.52, .47, .31), .076, .070, .80, .010)
    s.hands(SK, size=1.02)
    s.boots((.29, .11, .065), .24, .013, sole=(.14, .06, .04), wd=.046, ln=.170)
    s.layer('jerkin', 'leather', BROWN, .022, lambda p: np.maximum.reduce([.80 - p[..., 1], p[..., 1] - 1.235, np.abs(p[..., 0]) - .185]), TRUNK, .6, folds=kit.folds(34, .004, 12))
    T = skirt(r, 'jerkinskirt', 'leather', BROWN, .86, .64, .160, .182, .136, .150, rough=.6, fold=kit.pleats(9, .008, .85, .62))
    s.F.bake(T)
    s.F.bake(kit.belt(r, .872, .166, .142, (.085, .06, .045), .018, GOLD))
    s.F.bake(Part('pouch', 'leather', .5, res=.7).el('hips', (-.10, .825, -.145), (.050, .040, .032), (.48, .15, .07), .01))
    C = Part('cape', 'cloth', .85, res=.9).el('chest', r['chest'] + [0, .155, .005], (.232, .108, .158), CAPE, .04).rc('neck', r['neck'] + [0, -.03, .01], r['neck'] + [0, .035, .0], .098, .076, CAPE, .03)
    C.cut = lambda p, d: np.maximum.reduce([d + .006 * np.sin(np.arctan2(p[..., 0], p[..., 2]) * 13), 1.110 + .012 * np.sin(np.arctan2(p[..., 0], p[..., 2]) * 26) - p[..., 1]])
    s.F.bake(C)
    s.head(1.0, stubble=.35, skin=SK, hair_col=(.12, .07, .04), jaw=1.08, nose=1.1, hair='short')
    o = r['head'] + np.array([0, .105, 0])
    Q = Part('cap', 'cloth', .85, res=.7).el('head', o + [0, .052, .014], (.098, .074, .106), (.34, .095, .06), .02)
    Q.cut = lambda p, d: np.maximum(d, .040 - (p[..., 1] - o[1]) - .10 * (p[..., 2] - .0))
    s.F.bake(Q)
    A = stand(s, .0, chest=(0, -2, 0))
    return s, [(0, A), (.28, put(A, chest_=(3, 2, 0), head_=(10, 0, 0))), (.55, put(A, rh_=(.03, .03, -.05), chest_=(-4, -2, 0), head_=(-12, -4, 0))), (.80, put(A, chest_=(0, 2, 0)))], 7.5


# ---- Cain the elder: blue-grey robe, grey beard ------------------------------------------------------------------------
@person('cain', 'strytell_strytell', 1.76)
def cain():
    SK, BLUE, BLK = (.46, .235, .135), (.150, .185, .300), (.060, .055, .065)
    s = folk('cain', .130, .102, .158, .108, .052, .043, .080, .052, .2, .046, SK, hip=.80, hw=.078, torso=.395, sh=.172, up=.212, fore=.208, spread=.36, aw=.080)
    r = s.r
    for S, _ in SIDES:
        s.layer('fore', 'skin', SK, .0, along(r, 'forearm.' + S, 'hand.' + S, .4, 1.05), ('forearm.' + S,), .5)
    s.hands(SK, size=.98)
    s.boots((.13, .10, .09), .16, .010, wd=.042, ln=.165)
    s.layer('robe', 'cloth', BLUE, .024, lambda p: np.maximum(.82 - p[..., 1], p[..., 1] - 1.24), TRUNK, .95, folds=kit.folds(36, .006, 14))
    s.F.bake(skirt(r, 'skirt', 'cloth', BLUE, .89, .03, .155, .182, .128, .165, thick=.024, rough=.95, z1=.01, fold=kit.pleats(9, .013, .88, .1)))
    s.F.bake(kit.belt(r, .895, .162, .138, BLK, .020, None))
    for S, _ in SIDES:
        s.sleeve(S, BLUE, .076, .092, 1.70, .013, folds=kit.folds(48, .006))
    s.layer('collar', 'cloth', BLK, .036, lambda p: np.maximum(1.200 + .10 * step(.07, .16, np.abs(p[..., 0])) - .035 * (p[..., 2] < 0) - p[..., 1], p[..., 1] - 1.262), ('chest', 'neck', 'upper_arm.L', 'upper_arm.R'), .9, folds=lambda p: .006 * np.sin(np.arctan2(p[..., 0], p[..., 2]) * 11))
    s.head(.97, hair='fringe', hair_col=(.46, .44, .42), stubble=.0, skin=SK, age=1.0, brow=1.2, nose=1.2, beard=.055, jaw=.95)
    A = stand(s, .0, chest=(0, -5, 0), head=(0, -4, 0), lh_=(-.02, .02, 0), rh_=(.02, .02, 0))
    B = put(A, rh=(.33, .84, -.24), rhd=(.35, -.15, -1, .4, 1, 0), rhp=(1, -.5, .6), chest_=(4, -2, 0), head_=(8, -2, 0))
    C_ = put(A, rh=(.27, .95, -.27), rhd=(-.2, .5, -1, .6, 1, 0), rhp=(1, -.6, .5), head_=(-6, 3, 0))
    return s, [(0, A), (.18, put(A, chest_=(0, 1.5, 0))), (.38, B), (.52, C_), (.66, B), (.84, A)], 7.5


# ---- Adria the witch: black dress, black hair, pale bosom ----------------------------------------------------------------
WJ = dict(hip=.775, hw=.068, torso=.345, sh=.135, up=.195, fore=.190, spread=.34, knee=.43, kw=.074, aw=.076, neck=.060)


def lady(name, col, k=1.0, **jo):
    s = Folk(name, 9000, .0100, **dict(WJ, **jo))
    s.wide, s.deep = .10 * k, .078 * k
    return woman(s, col, k)


@person('adria', 'townwmn1_witch', 1.66)
def adria():
    SK, BLK, NAVY, GREY = (.74, .68, .64), (.075, .072, .088), (.125, .145, .25), (.60, .59, .60)
    s = lady('adria', SK)
    r = s.r
    s.layer('skin', 'skin', SK, .0, both(ab(.96), be(1.21)), ('chest', 'neck', 'spine'), .5)
    for S, _ in SIDES:
        s.layer('sleeve', 'cloth', BLK, .010, both(along(r, 'upper_arm.' + S, 'forearm.' + S, -.7, 1.86), lambda p: .092 - np.abs(p[..., 0])), ('chest', 'upper_arm.' + S, 'forearm.' + S), .8, folds=kit.folds(90, .003))
    s.hands(SK, size=.88)
    v_neck = lambda p: np.where(p[..., 2] < 0, 1.000 + 2.2 * np.maximum(np.abs(p[..., 0]) - .058, 0), 9)
    s.layer('bodice', 'cloth', BLK, .012, lambda p: np.maximum.reduce([.80 - p[..., 1], p[..., 1] - 1.165, p[..., 1] - v_neck(p)]), TRUNK, .7, edge=(.30, .30, .32), w=.006)
    s.boots((.10, .045, .05), .16, .008, wd=.032, ln=.140)
    s.F.bake(skirt(r, 'skirt', 'cloth', BLK, .87, .045, .112, .142, .096, .130, thick=.022, rough=.85, z1=.01, fold=kit.pleats(8, .010, .86, .1)))
    s.F.bake(kit.belt(r, .855, .122, .104, NAVY, .034, None, thick=.010))
    s.head(.90, hair='long', hair_col=(.045, .04, .05), stubble=0, skin=SK, jaw=.84, nose=.8, brow=.6, lips=(.42, .12, .16), eye=(.06, .09, .05))
    o = r['head'] + np.array([0, .0945, 0])
    H = Part('streak', 'hair', .5, res=.8)
    for g in (-1, 1):
        H.chain('head', [[g * .012, o[1] + .108, -.020, .010], [g * .050, o[1] + .080, -.058, .013], [g * .080, o[1] + .0, -.034, .013], [g * .084, o[1] - .105, -.028, .006]], (.42, .41, .43), .006)
    s.F.bake(H)
    P = Part('pendant', 'metal', .3, .45, res=.5).el('chest', (0, 1.055, -.118), (.013, .016, .007), (.72, .60, .30), .002)
    s.F.bake(P, ao=False)
    A = stand(s, .0, chest=(0, 1, 0), lh_=(-.02, .01, 0), rh_=(.02, .01, 0))
    B = put(A, rh=(.150, .845, -.03), lh=(-.150, .845, -.03), rhp=(1, .1, .6), lhp=(-1, .1, .6), rhd=(-.6, -.6, -.5, 0, 0, -1), lhd=(.6, -.6, -.5, 0, 0, -1), hips=(0, 0, 3), head_=(8, 0, 4))
    return s, [(0, A), (.22, put(A, chest_=(0, 2, 0), head_=(-8, 0, 0))), (.45, B), (.72, put(B, chest_=(0, 2, 0), head_=(-14, 0, 0)))], 8.0


# ---- Gillian the barmaid ------------------------------------------------------------------------------------------------
@person('gillian', 'townwmn1_wmnn', 1.66)
def gillian():
    SK, BLUE, RED, HAIR = (.84, .62, .54), (.235, .315, .52), (.44, .165, .165), (.32, .125, .075)
    s = lady('gillian', SK, 1.03)
    r = s.r
    s.layer('skin', 'skin', SK, .0, both(ab(.96), be(1.21)), ('chest', 'neck', 'spine'), .5)
    s.bare_arms(SK, .35)
    s.hands(SK, size=.88)
    neck = lambda p: 1.075 + 1.6 * np.maximum(np.abs(p[..., 0]) - .062, 0) + .05 * (p[..., 2] > 0)
    s.layer('blouse', 'cloth', BLUE, .013, lambda p: np.maximum.reduce([.82 - p[..., 1], p[..., 1] - neck(p), p[..., 1] - 1.15]), TRUNK, .85, folds=kit.folds(60, .004), edge=(.42, .50, .68), w=.005)
    for S, g in SIDES:
        P = Part('puff', 'cloth', .85, res=.85).el('upper_arm.' + S, lerp(r['upper_arm.' + S], r['forearm.' + S], .20), (.062, .072, .066), BLUE, .02)
        P.cut = lambda p, d, g=g: d + .005 * np.sin(np.arctan2(p[..., 0] - g * .16, p[..., 2]) * 10)
        s.F.bake(P)
    s.boots((.30, .13, .07), .16, .008, wd=.032, ln=.140)
    s.F.bake(skirt(r, 'skirt', 'cloth', RED, .87, .045, .116, .148, .100, .136, thick=.022, rough=.9, z1=.01, fold=kit.pleats(8, .011, .86, .1)))
    s.F.bake(kit.belt(r, .860, .124, .108, (.22, .08, .08), .018, None, thick=.010))
    s.head(.90, hair='short', hair_col=HAIR, stubble=0, skin=SK, jaw=.88, nose=.75, brow=.55, lips=(.68, .24, .22))
    o = r['head'] + np.array([0, .0945, 0])
    s.F.bake(Part('bun', 'hair', .5, res=.7).el('head', o + [0, .070, .095], (.044, .042, .040), HAIR, .01))
    A = stand(s, .0, hips=(0, 0, -2), chest=(0, 1, 2))
    B = put(A, rh=(.085, .885, -.115), rhp=(1, -.1, .5), rhd=(-1, -.15, -.1, 0, 0, -1), hips=(0, 0, 3), chest_=(0, 0, -4), head_=(6, 0, 3))
    return s, [(0, A), (.25, put(A, head_=(-10, 0, 0))), (.45, B), (.70, put(B, head_=(-10, 2, 0)))], 8.0


# ---- Wirt: red hair, a wooden leg --------------------------------------------------------------------------------------
@person('wirt', 'townboy_pegkid1', 1.36)
def wirt():
    SK, ROSE, OLIVE, HAIR, BOOT = (.88, .62, .46), (.52, .20, .19), (.42, .365, .22), (.62, .20, .05), (.42, .155, .06)
    s = folk('wirt', .092, .074, .112, .080, .038, .033, .060, .042, .3, .036, SK, hip=.53, hw=.058, torso=.285, sh=.128, up=.150, fore=.145, spread=.42, knee=.29, kw=.085, ankle=.070, aw=.115, neck=.045, h=.0095)
    r = s.r
    s.flesh.sh = [x for x in s.flesh.sh if x[0] not in ('shin.L', 'foot.L')]
    s.trousers(OLIVE, .185, baggy=.060)
    s.bare_arms(SK, .5)
    s.hands(SK, size=.78)
    s.layer('skin', 'skin', SK, .0, both(ab(.68), be(.89)), ('chest', 'neck'), .5)
    s.layer('shirt', 'cloth', ROSE, .015, lambda p: np.maximum.reduce([.545 - p[..., 1], p[..., 1] - .845, np.where(p[..., 2] < 0, p[..., 1] - .725 - 2.2 * np.abs(p[..., 0]), -1)]), TRUNK, .9, folds=kit.folds(60, .005, 12))
    for S, _ in SIDES:
        s.sleeve(S, ROSE, .056, .054, .85, .009)
    s.F.bake(kit.belt(r, .560, .112, .096, BLACK, .017, (.86, .74, .12)))
    k, f = r['shin.L'], r['foot.L']
    P = Part('peg', 'wood', .6, res=.75).rc('shin.L', k + [0, -.02, 0], lerp(k, f, .45), .052, .044, (.44, .13, .09), .01).rc('shin.L', lerp(k, f, .40), [f[0], .008, f[2]], .024, .019, (.44, .16, .08), .01)
    P.rc('shin.L', lerp(k, f, .40), lerp(k, f, .46), .047, .047, (.20, .10, .06), .004)
    s.F.bake(P)
    for S in 'R':
        s.F.bake(Part('shaft', 'leather', .5, res=.8).rc('shin.R', lerp(r['shin.R'], r['foot.R'], .35), r['foot.R'], .050, .040, BOOT, .01))
        Q = Part('shoe', 'leather', .5, res=.7)
        kit.foot(Q, r, 'R', .135, .036, BOOT)
        Q.cut = lambda p, d: np.maximum(d, .003 - p[..., 1])
        s.F.bake(Q)
    s.head(.90, stubble=0, skin=SK, jaw=.95, nose=.7, brow=.6, hair_col=HAIR)
    o = r['head'] + np.array([0, .0945, 0])
    W = Part('hair', 'hair', .5, res=.85).el('head', o + [0, .028, .012], (.090, .094, .096), HAIR, .02).rc('head', o + [0, .0, .045], o + [0, -.085, .045], .072, .062, HAIR, .03).rc('head', o + [-.066, .02, .0], o + [-.070, -.070, .005], .026, .016, HAIR, .02).rc('head', o + [.066, .02, .0], o + [.070, -.070, .005], .026, .016, HAIR, .02)

    def bowl(p, d):
        q = (p - o) / .9
        d = d + .004 * np.sin(np.arctan2(q[..., 0], q[..., 2] + .02) * 19)
        return np.maximum(d, np.where(q[..., 1] < .052 + .010 * np.cos(q[..., 0] * 90), -(q[..., 2] + .040), -1.0) * .9)
    W.cut = bowl
    s.F.bake(W)
    A = stand(s, .045, out=14, rh=(.115, .575, -.02), lh=(-.115, .575, -.02), rhp=(1, .1, .5), lhp=(-1, .1, .5), rhd=(-.7, -.5, -.4, 0, 0, -1), lhd=(.7, -.5, -.4, 0, 0, -1), head=(0, 3, 0))
    B = put(stand(s, .045, out=14), rh_=(.05, .02, -.02), lh_=(-.05, .02, -.02), head=(12, -2, 0))
    return s, [(0, A), (.22, put(A, head_=(-12, 0, 5))), (.45, B), (.62, put(B, chest_=(6, 0, 0), head_=(8, 0, 0))), (.80, A)], 6.0


# ---- Farnham the drunk: on the ground, legs crossed, mug in hand -----------------------------------------------------------
@person('farnham', 'drunk_twndrunk', 1.22)
def farnham():
    SK, OLIVE, DIRT, GREY = (.70, .50, .40), (.375, .315, .18), (.235, .195, .11), (.33, .32, .30)
    s = folk('farnham', .128, .102, .158, .110, .054, .045, .084, .055, .3, .050, SK, .03, hip=.80, hw=.080, torso=.395, sh=.172, up=.212, fore=.205, spread=.38, aw=.090)
    r = s.r
    s.trousers(OLIVE, .15, baggy=.082, paint=lambda v, n, c, a: stain(v, c, DIRT, .40, .75, 9))
    s.hands(SK, size=1.0)
    s.boots((.17, .085, .055), .22, .010, wd=.045, ln=.165)
    s.layer('tunic', 'cloth', OLIVE, .022, lambda p: np.maximum(.76 - p[..., 1], p[..., 1] - 1.24), TRUNK, .95, folds=kit.folds(38, .006, 12), paint=lambda v, n, c, a: stain(v, c, DIRT, .40, .70, 8))
    for S, _ in SIDES:
        s.sleeve(S, OLIVE, .074, .066, 1.75, .009)
    s.F.bake(kit.belt(r, .865, .162, .140, (.16, .11, .07), .014, None))
    s.head(1.0, hair='long', hair_col=GREY, stubble=1.0, skin=SK, age=.9, nose=1.25, beard=.035)
    g = r['grip.R']
    M = Part('mug', 'metal', .4, .4, res=.6).rc('hand.R', g + [-.01, .05, -.005], g + [-.01, -.06, -.005], .046, .050, (.42, .42, .43), .004)
    M.rc('hand.R', g + [-.01, .062, -.005], g + [-.01, .03, -.005], .038, .038, (.42, .42, .43), .001, '-').rc('hand.R', g + [-.01, .035, -.005], g + [-.01, .025, -.005], .040, .040, (.62, .36, .10), .001)
    s.F.bake(M, ao=False)
    A = dict(at=(0, .125, .05), chest=(0, -16, 0), spine=(0, -10, 0), head=(0, -8, 0), rf=(-.12, .070, -.20), rfp=(1.0, .30, -.45), rfr=(80, 0, 40), lf=(.19, .060, -.36), lfp=(-1.0, .30, -.45), lfr=(-70, 0, -40),
             rh=(.10, .355, -.345), rhp=(1, -.5, .2), rhd=(-.5, .0, -1, 0, 1, 0), lh=(-.09, .33, -.34), lhp=(-1, -.5, .2), lhd=(.8, .1, -.6, 0, 1, 0))
    B = put(A, chest=(0, 2, 0), head=(0, 22, 0), rh=(.07, .665, -.235), rhd=(-.35, .55, -.7, .1, .8, .5), rhp=(1, -.7, 0), lh=(-.20, .27, -.28))
    C = put(A, chest=(6, -14, 6), head=(10, -14, 12))
    return s, [(0, A), (.16, C), (.34, put(A, chest_=(-6, 0, -5), head_=(-8, 0, -10))), (.48, A), (.60, B), (.74, put(B, head_=(0, 4, 0))), (.86, A)], 9.0


# ---- the townsman the Butcher wounded: on his back in his blood ------------------------------------------------------------
@person('wounded', 'butch_deadguy', .75)
def wounded():
    SK, OLIVE, RED, BOOT = (.78, .57, .44), (.42, .37, .22), (.50, .10, .07), (.20, .10, .065)
    s = folk('wounded', .120, .095, .152, .106, .050, .043, .080, .053, .4, .048, SK, hip=.80, hw=.080, torso=.395, sh=.170, up=.212, fore=.208, spread=.40, aw=.095)
    r = s.r
    blood = lambda v, n, c, a: stain(v, c, (.36, .012, .01), .56, .68, 9, amount=.95)
    s.bare_arms(SK, .4)
    s.hands(SK)
    s.trousers(OLIVE, .20, .012, paint=blood)
    s.boots(BOOT, .27, .012, wd=.043, ln=.165)
    s.layer('shirt', 'cloth', OLIVE, .016, lambda p: np.maximum(.75 - p[..., 1], p[..., 1] - 1.235), TRUNK, .8, folds=kit.folds(44, .005, 12), paint=lambda v, n, c, a: stain(v, np.where(v[:, 1:2] > 1.04, np.array(RED) * c / np.array(OLIVE).mean() * .8, c), (.36, .012, .01), .48, .62, 9, amount=.95))
    for S, _ in SIDES:
        s.sleeve(S, RED, .066, .058, .9, .009)
    s.head(1.0, hair='short', hair_col=(.12, .07, .045), skin=SK, stubble=.6)
    # the pool: flat, wet, on the floor under him; it hangs on the root bone, so it stays when he moves
    P = Part('blood', 'plain', .10, res=1.1)
    for x, z, a, b in ((-.74, .04, .20, .13), (-.40, -.16, .26, .15), (.02, -.24, .16, .09), (.46, -.20, .28, .11), (.24, .28, .18, .09), (-.16, .26, .12, .07), (.66, .06, .12, .05), (-.56, .22, .09, .05)):
        P.el('root', (x, .0, z), (a, .010, b), (.34, .004, .006), .02)
    P.cut = lambda p, d: d + .05 * (fbm(p * np.array([9, 0, 9.]) + 2) - .5) * (p[..., 1] < .02)
    s.F.bake(P, ao=False, soft=.004)
    # laid down with the head to the figure's left: `lie` tips him back about the hips and turns him
    D = dict(at=(-.02, .105, .0), lie=(-86, 88, 0), hips=(0, 0, 0), spine=(0, 1, 0), chest=(0, 2, 0), head=(-20, 4, 6))
    y0 = D['at'][1]
    D.update(rh=(.42, y0 + .10, -.02), rhp=(1, 0, .2), lh=(-.20, y0 + .02, -.17), lhp=(-1, .2, .6), rf=(.17, y0 - .74, .02), lf=(-.12, y0 - .75, .02), rfp=(.4, 0, -1), lfp=(-.5, 0, -1), rfr=(-35, -10, 0), lfr=(35, -10, 0))
    B = put(D, spine=(0, -12, 0), chest=(0, -16, 0), neck=(0, -10, 0), head=(14, -20, 0), lh=(-.12, y0 + .32, -.36), lhp=(-1, -.4, .4))
    table(s.F, 'SLAIN', [(0, D)], sub=1, loop=True, length=4.0)
    return s, [(0, D), (.18, put(D, chest_=(0, -4, 0))), (.45, B), (.60, put(B, lh_=(0, .05, -.04), head_=(8, 0, 0))), (.85, D)], 5.0


# ---- Lester the farmer ---------------------------------------------------------------------------------------------------
@person('lester', 'farmer_farmrn2', 1.88, -38)
def lester():
    SK, GREY, SHIRT, BOOT, STRAW = (.58, .27, .21), (.205, .205, .20), (.47, .17, .155), (.47, .175, .075), (.70, .58, .30)
    s = folk('lester', .138, .112, .160, .114, .058, .048, .092, .060, .4, .054, SK, .035, hip=.80, hw=.086, torso=.40, sh=.178, up=.215, fore=.210, spread=.40, aw=.090)
    r = s.r
    s.trousers(GREY, .20, baggy=.092, folds=kit.folds(48, .007))
    s.bare_arms(SK, 1.0)
    s.hands(SK, size=1.05)
    s.layer('shirt', 'cloth', SHIRT, .012, lambda p: np.maximum.reduce([.88 - p[..., 1], p[..., 1] - 1.24, np.where(p[..., 2] < 0, p[..., 1] - 1.19 - .6 * np.abs(p[..., 0]), -1)]), TRUNK, .9)
    for S, _ in SIDES:
        s.sleeve(S, SHIRT, .076, .066, 1.18, .010)
    bib = lambda p: np.where(p[..., 2] < 0, np.maximum(p[..., 1] - 1.085, np.abs(p[..., 0]) - .125), p[..., 1] - 1.00 - .10 * (np.abs(p[..., 0]) < .06))
    strap = lambda p: np.maximum(np.abs(np.abs(p[..., 0]) - .098 + .35 * (p[..., 1] - 1.08) * (p[..., 2] > 0)) - .019, .98 - p[..., 1])
    s.layer('bib', 'cloth', GREY, .024, lambda p: np.maximum.reduce([.80 - p[..., 1], p[..., 1] - 1.255, np.minimum(bib(p), strap(p))]), TRUNK, .9, folds=kit.folds(40, .004, 12), w=.007)
    B = Part('buttons', 'metal', .35, .45, res=.5)
    for g in (-1, 1):
        B.el('chest', (g * .098, 1.070, -.142), (.012, .012, .007), GOLD, .001)
    s.F.bake(B, ao=False)
    s.boots(BOOT, .24, .015, sole=(.20, .09, .05), wd=.050, ln=.180, cuff=.072)
    s.head(1.0, hair='short', hair_col=(.42, .40, .38), stubble=0, skin=SK, age=.8, nose=1.2, beard=.045)
    o = r['head'] + np.array([0, .105, 0])
    H = Part('hat', 'plain', .9, res=.75).el('head', o + [0, .088, .012], (.092, .070, .098), STRAW, .02).el('head', o + [0, .062, .008], (.168, .015, .160), STRAW, .02, (0, -5, 4))
    H.cut = lambda p, d: np.maximum(d + .010 * np.sin(np.arctan2(p[..., 0], p[..., 2]) * 3 + 1) * step(.10, .17, np.hypot(p[..., 0], p[..., 2])) + .0022 * np.sin(np.hypot(p[..., 0], p[..., 2]) * 260 + p[..., 1] * 260), .042 - (p[..., 1] - o[1]) - 9 * (np.hypot(p[..., 0], p[..., 2]) > .085))
    H.paint = lambda v, n, c, a: np.where((np.abs(v[:, 1:2] - o[1] - .082) < .011) & (np.hypot(v[:, 0:1], v[:, 2:3]) < .115), np.array([.24, .12, .07]), c * (.72 + .5 * fbm(v * np.array([60, 20, 60.]))[:, None]))
    s.F.bake(H)
    A = stand(s, -.005, rh=(.135, .90, .115), lh=(-.135, .90, .115), rhp=(1, -.1, .3), lhp=(-1, -.1, .3), rhd=(-1, -.2, .5, 0, 0, 1), lhd=(1, -.2, .5, 0, 0, 1), chest=(0, 4, 0), head=(0, -4, 0))
    return s, [(0, A), (.5, put(A, at_=(0, -.006, .0), chest_=(0, -5, 0), head_=(14, -4, 0)))], 5.0


# ---- Celia, with and without her bear ---------------------------------------------------------------------------------------
def girl(name, bear):
    SK, BLUE, DARK, WHITE = (.80, .62, .48), (.055, .07, .50), (.085, .10, .20), (.84, .84, .85)
    s = Folk(name, 9000, .0095, hip=.605, hw=.056, torso=.285, sh=.112, up=.155, fore=.150, spread=.36, knee=.335, kw=.066, ankle=.065, aw=.070, neck=.048)
    s.wide, s.deep = .085, .070
    s.neck = .034
    kit.trunk(s.flesh, s.r, .084, .070, .098, .074, col=SK, muscle=0, neck=.034, traps=.1)
    kit.limbs(s.flesh, s.r, .033, .029, .054, .038, col=SK, muscle=.1)
    s.flesh.cut = lambda p, x: x
    r = s.r
    s.layer('neck', 'skin', SK, .0, both(ab(.88), be(.98)), ('chest', 'neck'), .5)
    s.bare_arms(SK, .3)
    s.hands(SK, size=.76)
    s.layer('calf', 'skin', SK, .0, both(be(.34), ab(.05)), ('shin.L', 'foot.L', 'shin.R', 'foot.R'), .5)
    s.boots(BLUE, .12, .008, sole=(.03, .03, .2), wd=.032, ln=.120)
    s.layer('bodice', 'cloth', BLUE, .013, lambda p: np.maximum(.60 - p[..., 1], p[..., 1] - .935), TRUNK, .85, folds=kit.folds(60, .003))
    T = skirt(r, 'skirt', 'cloth', BLUE, .665, .13, .098, .150, .084, .138, thick=.020, rough=.9, fold=kit.pleats(9, .012, .66, .15))
    T.paint = lambda v, n, c, a: np.where(v[:, 1:2] < .168, np.array(WHITE) * .75 * (.8 + .4 * fbm(v * 60)[:, None]), c)
    s.F.bake(T)
    Q = skirt(r, 'pinafore', 'cloth', DARK, .675, .165, .106, .154, .092, .145, thick=.016, rough=.9, fold=kit.pleats(7, .010, .66, .2))
    q = Q.cut
    Q.cut = lambda p, d: np.maximum.reduce([q(p, d), np.abs(p[..., 0]) - .085 - .05 * step(.6, .2, p[..., 1]), p[..., 2]])
    s.F.bake(Q)
    s.layer('bib', 'cloth', DARK, .022, lambda p: np.maximum.reduce([.62 - p[..., 1], p[..., 1] - .885, np.abs(p[..., 0]) - .060, p[..., 2]]), TRUNK, .9)
    C = Part('collar', 'cloth', .9, res=.8).el('chest', r['neck'] + [0, -.030, 0], (.098, .022, .086), WHITE, .01)
    C.cut = lambda p, d: d + .004 * np.sin(np.arctan2(p[..., 0], p[..., 2]) * 14)
    s.F.bake(C)
    for S, g in SIDES:
        P = Part('puff', 'cloth', .9, res=.85).el('upper_arm.' + S, lerp(r['upper_arm.' + S], r['forearm.' + S], .16) + [g * .012, .0, 0], (.064, .062, .064), WHITE, .02)
        P.cut = lambda p, d, g=g: d + .005 * np.sin(np.arctan2(p[..., 0] - g * .13, p[..., 2]) * 9)
        s.F.bake(P)
    s.head(.86, hair='long', hair_col=(.05, .045, .05), stubble=0, skin=SK, jaw=.90, nose=.65, brow=.4, lips=(.66, .28, .24))
    o = r['head'] + np.array([0, .0905, 0])
    B = Part('bonnet', 'cloth', .9, res=.8).el('head', o + [0, .062, .016], (.098, .064, .102), WHITE, .02).el('head', o + [0, .030, .012], (.106, .018, .110), WHITE, .01)
    B.cut = lambda p, d: np.maximum(d + .004 * np.sin(np.arctan2(p[..., 0], p[..., 2]) * 15), .016 - (p[..., 1] - o[1]) - .35 * np.maximum(p[..., 2], 0))
    s.F.bake(B)
    A = stand(s, .0, out=16)
    B_ = put(A, rh_=(.04, .03, -.04), lh_=(-.04, .03, -.04), chest_=(5, 0, 0), head_=(12, 0, 0))
    keys = [(0, A), (.25, put(A, chest_=(-5, 1, 0), head_=(-10, 0, 0))), (.5, B_), (.75, put(A, head_=(0, -6, 0)))]
    if bear:
        FURR, c = (.60, .44, .20), np.array([-.035, .86, -.165])
        T = Part('bear', 'fur', .9, res=.8).el('chest', c, (.056, .066, .046), FURR, .012).el('chest', c + [0, .092, -.006], (.046, .042, .042), FURR, .010).el('chest', c + [0, .084, -.046], (.018, .014, .016), (.74, .60, .34), .004)
        for g in (-1, 1):
            T.el('chest', c + [g * .036, .126, 0], (.015, .015, .008), FURR, .004).rc('chest', c + [g * .045, .035, -.01], c + [g * .078, -.005, -.030], .020, .018, FURR, .008).rc('chest', c + [g * .028, -.045, -.01], c + [g * .042, -.092, -.034], .024, .020, FURR, .008)
            T.el('chest', c + [g * .016, .102, -.045], (.0050, .0050, .004), (.02, .015, .01), .001)
        T.cut = lambda p, d: d + .003 * np.sin(p[..., 0] * 200) * np.sin(p[..., 1] * 200)
        s.F.bake(T)
        hold = dict(rh=(-.045, .800, -.215), rhp=(1, -.7, .1), rhd=(-1, .1, -.1, 0, 0, -1))
        keys = [(t, {**p, **hold}) for t, p in keys]
    return s, keys, 6.0


person('celia', 'girl_girlw1', 1.44, -38)(lambda: girl('celia', False))
person('celia_bear', 'girl_girls1', 1.44, -38)(lambda: girl('celia_bear', True))


# ---- the Complete Nut: a man in a cow suit, later in a moose suit --------------------------------------------------------------
def suit(name, moose):
    SK = (.74, .52, .40)
    BASE = (.34, .115, .042) if moose else (.70, .695, .68)
    s = folk(name, .150, .125, .172, .126, .064, .054, .096, .066, .2, .060, BASE, .055, hip=.78, hw=.088, torso=.42, sh=.180, up=.212, fore=.206, spread=.40, aw=.082, tris=9500)
    r = s.r

    def hide(v, n, c, a):
        if moose:
            return c * (.72 + .5 * fbm(v * np.array([26, 8, 26.]))[:, None])
        m = step(.52, .55, fbm(v * 6.5 + 5, 3))[:, None]
        return c * (1 - m) + np.array([.055, .05, .055]) * (.7 + .6 * fbm(v * 40)[:, None]) * m
    P = kit.over(s.flesh, 'suit', 'fur', BASE, .016, lambda p: np.maximum(.10 - p[..., 1], p[..., 1] - 1.27), None, .9, folds=kit.folds(34, .009, 10), paint=hide)
    s.F.bake(P)
    for S, _ in SIDES:
        s.hands(BASE, 'fur', 1.15, rough=.9) if S == 'L' else None
        Q = Part('shoe', 'leather', .25 if moose else .6, res=.7)
        kit.foot(Q, r, S, .180, .052, (.05, .045, .05) if moose else (.10, .09, .09))
        Q.cut = lambda p, d: np.maximum(d, .003 - p[..., 1])
        s.F.bake(Q)
    if moose:
        s.F.bake(Part('belly', 'cloth', .9, res=.9).el('spine', (0, .94, -.150), (.070, .130, .040), (.60, .25, .20), .02))
    else:
        U = Part('udder', 'skin', .5, res=.8).el('hips', (0, .82, -.175), (.115, .098, .085), (.76, .36, .36), .02)
        for x, y in ((-.045, .775), (.045, .775), (-.045, .845), (.045, .845)):
            U.rc('hips', (x, y, -.235), (x * 1.15, y - .012, -.285), .018, .011, (.80, .40, .40), .008)
        s.F.bake(U)
    # the mask: a beast's head with the wearer's chin lost in it
    o = r['head'] + np.array([0, .115, 0])
    H = Part('mask', 'fur', .9, res=.75).el('head', o + [0, .015, .012], (.118, .120, .122), BASE, .03).rc('head', o + [0, .005, -.06], o + [0, -.050, -.215 if moose else -.190], .092, .066, BASE, .03)
    H.rc('neck', r['neck'] + [0, -.02, .01], r['head'] + [0, .05, 0], .090, .105, BASE, .04)
    z = -.27 if moose else -.245
    H.el('head', o + [0, -.052, z + .03], (.062, .044, .040), (.10, .05, .04) if moose else (.72, .45, .42), .012)
    H.el('head', o + [0, -.092, z + .055], (.040, .012, .050), (.80, .28, .26), .004)
    for g in (-1, 1):
        H.el('head', o + [g * .024, -.040, z - .004], (.010, .008, .008), (.03, .02, .02), .002)
        H.el('head', o + [g * .060, .045, -.092], (.022, .020, .015), (.86, .84, .80), .002).el('head', o + [g * .063, .043, -.103], (.010, .012, .008), (.03, .02, .02), .001)
        H.el('head', o + [g * .150, .035 if not moose else .050, .02], (.062, .026, .020), BASE, .01, (0, 0, g * -18))
    H.paint = lambda v, n, c, a: np.where((c.max(1, keepdims=True) - c.min(1, keepdims=True) < .20) | (moose & (c[:, :1] > .15) & (c[:, 1:2] < .16)), hide(v, n, c, a), c) if not moose else c * (.8 + .4 * fbm(v * 30)[:, None])
    s.F.bake(H)
    if moose:
        A_ = Part('antlers', 'bone', .7, res=.8)
        for g in (-1, 1):
            A_.rc('head', o + [g * .06, .10, .02], o + [g * .16, .16, .03], .022, .024, (.72, .62, .38), .02)
            A_.el('head', o + [g * .245, .245, .02], (.062, .135, .020), (.72, .62, .38), .02, (0, 10, g * -38))
            for i in range(5):
                b = o + np.array([g * (.215 + .040 * i), .180 + .045 * i, .02])
                A_.rc('head', b + [g * .02, -.01, 0], b + [g * .075, .035 + .012 * i, -.012], .018, .005, (.78, .69, .46), .012)
        A_.stiff = 'head'
        s.F.bake(A_)
    else:
        K = Part('horns', 'bone', .5, res=.65)
        kit.horns(K, 'head', o + [.075, .095, .01], [(0, 0, 0), (.055, .025, -.01), (.115, .045, -.03), (.165, .085, -.045)], (.84, .66, .30), .026)
        s.F.bake(K)
        T = Part('tuft', 'hair', .8, res=.8).el('head', o + [0, .125, -.02], (.042, .030, .050), (.07, .06, .06), .01)
        s.F.bake(T)
    T = Part('tail', 'fur', .9, res=.8)
    if moose:
        T.el('hips', (0, .86, .155), (.035, .055, .040), BASE, .02)
    else:
        T.chain('hips', [[0, .88, .135, .020], [.01, .78, .185, .016], [.02, .60, .190, .014], [.02, .46, .185, .014]], BASE, .01).el('hips', (.02, .42, .185), (.028, .060, .028), (.07, .06, .06), .01)
    s.F.bake(T)
    A = stand(s, .0, rh=(.175, .925, .02), lh=(-.175, .925, .02), rhp=(1, .0, .5), lhp=(-1, .0, .5), rhd=(-1, -.5, -.1, 0, 0, -1), lhd=(1, -.5, -.1, 0, 0, -1), chest=(0, 3, 0))
    return s, [(0, A), (.5, put(A, at_=(0, -.012, 0), hips_=(0, 0, 3), chest_=(4, -6, -3), head_=(-12, -6, 6)))], 4.0


person('cow_suit', 'farmer_cfrmrn2', 1.96, 0, 9500)(lambda: suit('cow_suit', False))
person('moose_suit', 'farmer_mfrmrn2', 2.16, 0, 9500)(lambda: suit('moose_suit', True))


# ---- the cow --------------------------------------------------------------------------------------------------------------
def cow():
    r = {'root': (0, 0, 0), 'hips': (0, .92, .45), 'chest': (0, .90, -.20), 'neck': (0, .98, -.48), 'head': (0, 1.18, -.80), 'jaw': (0, 1.11, -.88)}
    par = {'root': None, 'hips': 'root', 'chest': 'hips', 'neck': 'chest', 'head': 'neck', 'jaw': 'head'}
    for S, g in SIDES:
        for b, p, q in (('upper_arm.', (.17, .72, -.40), 'chest'), ('forearm.', (.18, .40, -.36), 'upper_arm.' + S), ('hand.', (.18, .10, -.41), 'forearm.' + S), ('thigh.', (.17, .78, .50), 'hips'),
                        ('shin.', (.19, .46, .62), 'thigh.' + S), ('foot.', (.19, .12, .60), 'shin.' + S), ('ear.', (.10, 1.23, -.76), 'head')):
            r[b + S], par[b + S] = (g * p[0], p[1], p[2]), q
    r['tail1'], par['tail1'] = (0, 1.06, .66), 'hips'
    r['tail2'], par['tail2'] = (0, .74, .74), 'tail1'
    F = Fig('town_cow', r, par, tris=8000, h=.0135)
    W, D, HOOF = (.60, .595, .58), (.115, .11, .11), (.05, .045, .04)
    B = Part('cow', 'fur', .75)
    B.el('chest', (0, .82, -.22), (.245, .285, .34), W, .07).el('hips', (0, .82, .16), (.275, .275, .36), W, .08).el('hips', (0, .90, .50), (.225, .215, .20), W, .06)
    B.rc('hips', (0, 1.06, .56), (0, 1.045, .0), .075, .070, W, .05).rc('chest', (0, 1.045, .0), (0, 1.03, -.40), .070, .080, W, .05)      # the straight back
    B.rc('neck', (0, .88, -.40), (0, 1.06, -.70), .205, .120, W, .07).rc('neck', (0, 1.04, -.42), (0, 1.18, -.72), .10, .085, W, .05).el('neck', (0, .74, -.52), (.050, .13, .10), W, .06)
    B.el('head', (0, 1.19, -.79), (.100, .100, .110), W, .03).rc('head', (0, 1.17, -.82), (0, 1.09, -1.03), .088, .066, W, .03).el('head', (0, 1.085, -1.045), (.066, .052, .045), (.50, .40, .38), .02)
    B.el('jaw', (0, 1.045, -.97), (.050, .028, .085), W, .015)
    for g in (-1, 1):
        S = 'L' if g < 0 else 'R'
        B.el('hips', (g * .13, 1.03, .42), (.055, .040, .055), W, .04).el('chest', (g * .15, .84, -.36), (.085, .20, .13), W, .05)
        B.rc('upper_arm.' + S, (g * .165, .72, -.40), (g * .18, .42, -.37), .090, .052, W, .05).rc('forearm.' + S, (g * .18, .42, -.37), (g * .18, .12, -.40), .050, .034, W, .02).el('forearm.' + S, (g * .18, .395, -.385), (.050, .045, .050), W, .02)
        B.rc('hand.' + S, (g * .18, .12, -.40), (g * .18, .055, -.42), .036, .046, W, .015).rc('hand.' + S, (g * .18, .050, -.42), (g * .18, .012, -.435), .050, .058, HOOF, .004)
        B.el('thigh.' + S, (g * .155, .75, .50), (.105, .22, .165), W, .05).rc('thigh.' + S, (g * .17, .66, .54), (g * .19, .46, .61), .092, .058, W, .04)
        B.rc('shin.' + S, (g * .19, .46, .62), (g * .19, .14, .595), .052, .034, W, .02).el('shin.' + S, (g * .19, .455, .635), (.044, .055, .040), W, .02)
        B.rc('foot.' + S, (g * .19, .13, .595), (g * .19, .055, .575), .036, .046, W, .015).rc('foot.' + S, (g * .19, .050, .575), (g * .19, .012, .560), .050, .058, HOOF, .004)
        B.el('ear.' + S, (g * .165, 1.225, -.750), (.078, .030, .020), W, .012, (0, 0, g * -16))
        B.el('head', (g * .082, 1.205, -.865), (.018, .018, .018), (.02, .015, .015), .003).el('head', (g * .030, 1.095, -1.080), (.012, .009, .009), (.10, .05, .05), .003)
    U = (.62, .42, .40)
    B.el('hips', (0, .56, .36), (.115, .080, .13), U, .04)
    for x in (-.05, .05):
        for z in (.31, .42):
            B.rc('hips', (x, .52, z), (x * 1.1, .445, z), .018, .012, U, .01)
    B.chain('tail1', [[0, 1.06, .65, .028], [0, .92, .73, .022], [0, .74, .74, .016]], W, .02).chain('tail2', [[0, .74, .74, .016], [0, .46, .735, .013]], W, .01).el('tail2', (0, .37, .735), (.030, .10, .030), D, .02)

    def hide(v, n, c, a):
        m = fbm(v * np.array([2.6, 2.6, 2.6]) + [4.2, 1.7, 8.4], 3)
        # dark behind the shoulders, a white saddle over the withers, a dark cheek, a white blaze
        d = step(.0, .09, v[:, 2] - .02 + .9 * (m - .5) + .25 * v[:, 1] - .2) * (1 - step(.0, .03, .055 - np.abs(v[:, 2] - .36 - .5 * (v[:, 1] - 1.0)) + .10 * (m - .5)) * (v[:, 1] > .86))
        d = np.maximum(d, step(.55, .60, m) * (v[:, 2] < -.1) * step(1.10, .98, v[:, 1]))
        d = np.maximum(d, (v[:, 2] < -.70) * (np.abs(v[:, 0]) > .045 + .05 * (m - .5)) * (v[:, 1] > 1.08) * step(.40, .46, m))
        d = d * (np.abs(c[:, 0] - c[:, 2]) < .06) * (v[:, 1] > .09)
        d = d[:, None]
        c = c * (1 - d) + np.array(D) * (.7 + .6 * fbm(v * 30)[:, None]) * d
        return stain(v, c * (1 - .45 * step(.90, .45, v[:, 1:2])), (.16, .14, .11), .45, .9, 7, amount=.6)
    B.paint = hide
    F.bake(B)
    H = Part('horns', 'bone', .5, res=.55)
    kit.horns(H, 'head', (.062, 1.275, -.765), [(0, 0, 0), (.045, .025, -.01), (.085, .055, -.035), (.100, .110, -.050)], (.40, .36, .28), .024)
    F.bake(H)
    F.grade = (.9, .86)
    S0 = dict(at=(0, .92, .45), rh=(.18, .10, -.41), lh=(-.18, .10, -.45), rhp=(0, 0, 1), lhp=(0, 0, 1), rhd=(0, 0, -1, 0, 1, 0), lhd=(0, 0, -1, 0, 1, 0), rf=(.19, .12, .60), lf=(-.19, .12, .55), rfp=(0, .4, 1), lfp=(0, .4, 1))
    chew = [put(S0, jaw=(4 * (i % 2), -7 * (i % 2), 0)) for i in range(8)]
    turn = [(0, 0, 0), (8, 2, 0), (26, 0, 4), (30, -4, 5), (24, -14, 0), (6, -20, 0), (-6, -12, 0), (-3, -3, 0)]
    tail = [0, 14, -10, 8, 0, -16, 12, 0]
    keys = []
    for i in range(8):
        y, p, q = turn[i]
        keys.append((i / 8, put(chew[i], neck=(y * .6, p * .7, q), head=(y * .5, p * .6, 0), tail1=(tail[i], abs(tail[i]) * .4, 0), tail2=(tail[i] * 1.6, abs(tail[i]) * .8, 0),
                                **{'ear__L': (0, 0, (i % 3) * 9), 'ear__R': (0, 0, -((i + 1) % 3) * 9)})))
    table(F, 'STAND', keys, sub=3, loop=True, length=9.0)
    F.meta = {'need': ['STAND'], 'label': 1.80, 'turn': 0, 'limit': 8000, 'raw': {'STAND': 'towners_animals_cow'}, 'frames': [12] * 6}
    return F


FIGURES['town_cow'] = cow
