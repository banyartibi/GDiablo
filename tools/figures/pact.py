"""The Warlock's own demon in its three shapes (plan item 105): waist high, hunched and all claws; man-high with horns and
bone plates; a little taller than its master, its wings folded and the fire showing through its skin. One creature that
grows: the same red hide, the same burning eyes, and round the neck the chain it tore."""
import numpy as np

import kit
from kit import SIDES, joints, lerp
from mob import flap, lizard_head, ribs, standard
from pose import breathe, fall, put, table, walk
from sculpt import PATTERN, Fig, Part, fbm, stain, step

FIGURES = {}
HIDE, LIT, DARK = (.33, .048, .040), (.46, .095, .070), (.10, .022, .022)
BONE, TIP, IRON = (.62, .54, .40), (.13, .09, .07), (.30, .29, .30)
FIRE = (1.0, .42, .08)


def figure(fn):
    FIGURES[fn.__name__] = fn
    return fn


def hide(v, n, c, a):
    """Blood red, darker in the folds and underneath, black where it was burnt."""
    vein = step(.028, 0, np.abs(fbm(v * 15 + 50) - .5))[:, None]
    c = c * (1 - .34 * vein) * (.72 + .36 * step(-.5, .7, n[:, 1:2])) * (.55 + .45 * a)[:, None]
    return stain(v, c, DARK, .47, .68, 7, amount=.78)


def ring(F, bone, at, along, out, size, col=IRON, wire=.26):
    """One link of a chain: a rounded oblong of round iron, `along` its length, `out` across its flat side."""
    at, u, w = np.array(at, float), np.array(along, float), np.array(out, float)
    u /= np.linalg.norm(u)
    w -= u * (w @ u)
    w /= np.linalg.norm(w)
    x = np.cross(u, w)
    n, m, r = 10, 4, size * wire
    th = np.arange(n) / n * 2 * np.pi
    mid = np.stack([np.cos(th) * size * .62, np.sin(th) * size * .62 + np.sign(np.round(np.sin(th), 6)) * size * .38], 1)
    side = np.stack([np.cos(th), np.sin(th)], 1)
    ph = (np.arange(m) + .5) / m * 2 * np.pi
    d = side[:, None, 0:1] * np.cos(ph)[None, :, None] * x + side[:, None, 1:2] * np.cos(ph)[None, :, None] * u + np.sin(ph)[None, :, None] * w
    v = (at + mid[:, None, 0:1] * x + mid[:, None, 1:2] * u + d * r).reshape(-1, 3)
    nn = d.reshape(-1, 3)
    i, j = np.meshgrid(np.arange(n), np.arange(m), indexing='ij')
    q = np.stack([i * m + j, i * m + (j + 1) % m, (i + 1) % n * m + (j + 1) % m, (i + 1) % n * m + j], -1).reshape(-1, 4)
    f = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    back = (np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]) * nn[f].mean(1)).sum(1) < 0
    f[back] = f[back][:, ::-1]
    c = np.tile(np.array(col, float), (len(v), 1)) * (.65 + .7 * fbm(v * 45)[:, None])
    bw = np.zeros((len(v), len(F.bones)))
    bw[:, F.bones.index(bone)] = 1
    F._push(v, nn, np.clip(c, 0, 1), bw, f, np.zeros((len(v), 4)), [.42, .75, 0, PATTERN['metal'] / 16.0], True)


def torn_chain(F, r, neck, size, n, ends):
    """The chain round the neck and what is left of it: neck = (height, back, half width, half depth, how much lower in front);
    ends = [(bones, points it hangs along)], the last link of each torn open."""
    y, z, w, d, low = neck
    for i in range(n):
        th = 2 * np.pi * i / n
        p = np.array([w * np.sin(th), y - low * (1 - np.cos(th)) * -.5 - low * .5, z + d * np.cos(th)])
        t = np.array([w * np.cos(th), -low * .5 * np.sin(th), -d * np.sin(th)])
        o = np.array([np.sin(th) / w, 0, np.cos(th) / d])
        o /= np.linalg.norm(o)
        ring(F, 'chest', p, t, o if i % 2 else [0, 1, 0] + .35 * o, size)
    for bones, pts in ends:
        pts = np.array(pts, float)
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
        k = max(int(L[-1] / (size * 1.42)), 2)
        for i in range(k):
            at = L[-1] * (i + .5) / k
            p = np.array([np.interp(at, L, pts[:, a]) for a in range(3)])
            j = min(int(np.searchsorted(L, at)) - 1, len(bones) - 1)
            u = pts[min(j + 1, len(pts) - 1)] - pts[j]
            last = i == k - 1
            ring(F, bones[j], p, u + ([size * 2, 0, 0] if last else 0), [1, 0, .2] if i % 2 else [0, .2, 1], size * (1.12 if last else 1))


def hang(keys, amount, lag=.12):
    """The torn ends swing a little behind the step."""
    out = []
    for t, p in keys:
        a = 2 * np.pi * (t - lag)
        out.append((t, put(p, link1_=(0, amount * .6 * np.sin(2 * a), amount * np.sin(a)), link2_=(0, amount * .6 * np.sin(2 * a - .7), amount * 1.2 * np.sin(a - .7)))))
    return out


def eyes(F, bone, at, size, glow=1.9):
    at = np.array(at, float)
    F.gems(bone, [at * [s, 1, 1] for _, s in SIDES], [[[size * 1.35, s * size * .45, 0], [0, size * .62, 0], [0, 0, size * .5]] for _, s in SIDES], (1.0, .62, .12), glow=glow, kind='plain')


def cracks(F, part, seeds, width, glow, rng):
    """Jagged cracks with the fire under them: from each seed (point, direction, length) a line that runs its way in short, sharp
    turns, thinning out, with a side crack at every third turn. Drawn on both sides, each its own way."""
    lines = []
    for p, d, ln in seeds:
        for m in (1, -1):
            q, d2 = np.array(p, float) * [m, 1, 1], np.array(d, float) * [m, 1, 1]
            d2 /= np.linalg.norm(d2)
            side = np.cross(d2, q * [1, 0, 1] / max(np.linalg.norm(q * [1, 0, 1]), 1e-6))
            line, n = [q], max(int(ln / .034), 3)
            for i in range(n):
                q = q + d2 * .034 + side * (.021 if i % 2 else -.021) * rng.uniform(.5, 1.5)
                line.append(q)
                if i % 3 == 1:
                    e = d2 * .4 + side * (1 if i % 2 else -1)
                    lines.append([q, q + e * .026 + d2 * .010, q + e * .058])
            lines.append(line)
    F.strokes(part, lines, width, FIRE, glow=glow, lift=.006, sink=.006, every=.017, rough=.8, taper=.05)


def lies(keys, y0, right, left):
    """The death of fall() with the long arms thrown out flat on the floor: right, left = (out, up along the body)."""
    out = keys[:3]
    for t, p in keys[3:]:
        out.append((t, put(p, rh=(right[0], y0 + right[1], .07 + y0 * .9), lh=(-left[0], y0 + left[1], .07 + y0 * .5))))
    return out


def fingers(F, B, r, S, size, ln, nail=BONE):
    """A long hand, half open: the palm belongs to the body; fingers and nails keep their triangles, they would melt away otherwise."""
    s = -1 if S == 'L' else 1
    b, w, g, k = 'hand.' + S, r['hand.' + S], r['grip.' + S], size
    B.el(b, lerp(w, g, .55), (.027 * k, .052 * k, .044 * k), DARK, .016 * k)
    for i in range(4):
        z = (-.036 + .024 * i) * k
        long = ln * (1.0, 1.10, 1.06, .88)[i]
        o = g + [s * .004 * k, .012 * k, z]
        a = o + [s * .022 * k, -.048 * k * long, z * .50]
        c = a + [-s * .010 * k, -.050 * k * long, z * .30]
        F.horn(b, [[*(o + [0, .020 * k, 0]), .0125 * k], [*o, .0135 * k], [*a, .0135 * k], [*c, .0095 * k]], HIDE, DARK, sides=6, rings=7, kind='skin', bands=.10)
        F.horn(b, [[*(c + [s * .002 * k, .012 * k, 0]), .0105 * k], [*(c + [-s * .012 * k, -.040 * k * long, -.004 * k]), .0085 * k], [*(c + [-s * .046 * k, -.088 * k * long, -.008 * k]), .0008]], nail, TIP, sides=5, rings=6)
    o = lerp(w, g, .50) + [-s * .006 * k, 0, -.034 * k]              # the thumb
    c = o + [-s * .020 * k, -.040 * k, -.034 * k]
    F.horn(b, [[*o, .0150 * k], [*c, .0100 * k]], HIDE, DARK, sides=6, rings=4, kind='skin', bands=.10)
    F.horn(b, [[*c, .0105 * k], [*(c + [-s * .018 * k, -.030 * k, -.012 * k]), .0075 * k], [*(c + [-s * .046 * k, -.052 * k, -.012 * k]), .0008]], nail, TIP, sides=5, rings=5)


@figure
def pact_small():
    r, par = joints(hip=.52, hw=.066, torso=.33, sh=.165, up=.235, fore=.245, knee=.285, kw=.085, ankle=.070, aw=.105, neck=.042, nz=-.085, spread=.42,
                    extra={'link1': ('chest', (.045, .755, -.105)), 'link2': ('link1', (.045, .665, -.110))})
    F = Fig('pact_small', r, par, tris=7400, h=.0096)
    B = Part('body', 'skin', .42)
    kit.trunk(B, r, w=.078, d=.064, chest=.130, cd=.092, col=HIDE, lit=LIT, muscle=1.0, neck=.046, traps=1.0)
    ribs(B, r, .122, .086, LIT, n=5, rad=.008, k=.010)
    kit.limbs(B, r, arm=.043, fore=.040, thigh=.060, calf=.043, col=HIDE, lit=LIT, muscle=1.0, ankle=.027, wrist=.026)
    for S, s in SIDES:
        fingers(F, B, r, S, 1.30, 1.25)
        kit.foot(B, r, S, .160, .044, DARK, 'claw', TIP)
    o = r['head'] + [0, .070, -.015]
    lizard_head(B, o, 1.20, HIDE, LIT, eye=DARK, ln=.66, open_=.85, teeth=(.84, .76, .58), dark=(.10, .015, .012))
    for S, s in SIDES:
        B.chain('head', [[s * .062, o[1] + .020, o[2] + .015, .026], [s * .120, o[1] + .050, o[2] + .055, .017], [s * .185, o[1] + .060, o[2] + .110, .003]], HIDE, .012)      # long ears, laid back
    B.paint = hide
    F.bake(B)
    eyes(F, 'head', o + [.053, .031, -.088], .0190)
    for S, s in SIDES:
        F.horn('head', [[s * .036, o[1] + .055, o[2] + .010, .017], [s * .046, o[1] + .098, o[2] + .030, .012], [s * .040, o[1] + .128, o[2] + .075, .001]], BONE, TIP)
    top = r['neck'][1]
    for i in range(6):                                             # a ridge of spikes down the bent back
        y = top - .010 - .052 * i
        z = .085 + .012 * np.sin(np.pi * i / 5)
        ln = .055 + .035 * np.sin(np.pi * (i + .5) / 6)
        F.horn('chest' if i < 3 else 'spine' if i < 5 else 'hips', [[0, y, z - .012, .015], [0, y + ln * .35, z + ln * .6, .009], [0, y + ln * .95, z + ln, .001]], BONE, TIP, sides=5, rings=6)
    F.bake(kit.skirt(r, 'loin', 'leather', (.10, .06, .05), .535, .360, .092, .122, .078, .102, thick=.012, ragged=.13, open_front=0, fold=kit.pleats(6, .006, .5, .38)))
    F.bake(kit.belt(r, .535, .094, .080, (.12, .08, .06), .012, IRON))
    torn_chain(F, r, (top - .010, .005, .098, .094, .045), .0185, 14, [(['link1', 'link2'], [(.045, .770, -.108), (.045, .665, -.114), (.050, .560, -.114)])])
    S = dict(at=(0, .455, .06), hips=(0, -24, 0), spine=(0, -12, 0), chest=(0, -20, 0), neck=(0, 14, 0), head=(0, 34, 0), link1=(0, 50, 0), rh=(.30, .345, -.22), rhp=(1, .3, .6), lh=(-.28, .365, -.25), lhp=(-1, .3, .6),
             rf=(.165, .070, .08), rfr=(-22, 0, 0), rfp=(.6, 0, -1), lf=(-.170, .070, -.07), lfr=(20, 0, 0), lfp=(-.6, 0, -1))
    go = put(S, at=(0, .455, .02), rh=(.27, .33, -.17), lh=(-.27, .33, -.17))
    wind = put(S, at=(0, .42, .11), hips=(-14, -14, 0), chest=(-26, -4, 0), head=(26, 20, 0), rh=(.40, .82, .02), rhp=(1, .2, .4), lh=(-.30, .40, -.26), link1=(0, 26, 14))
    strike = put(S, at=(0, .47, -.12), hips=(12, -36, 0), chest=(26, -26, 0), head=(-26, 44, 0), rh=(.02, .36, -.60), rhp=(1, .3, .2), lh=(-.38, .56, .06), lhp=(-1, .4, .4), link1=(0, 74, -16), rf=(.16, .070, .22), lf=(-.15, .070, -.18))
    hurt = [(0, S), (.35, put(S, at=(0, .47, .13), hips=(0, -4, 0), chest=(8, 6, 0), head=(-8, 22, 0), rh=(.40, .62, -.06), lh=(-.40, .60, -.08), link1=(0, -10, 10))), (1, S)]
    k = 6.5 / 13
    standard(F, S, wind, strike, key=k, hurt=hurt, wk=dict(stride=.44, lift=.08, bob=.025, twist=9, swing=.10, foot=1.1), wb=go, dead=lies(fall(S, 'back', flat=.115, spread=.34, legs=.20), .115, (.55, .55), (.50, .05)))
    table(F, 'WALK', hang(walk(go, stride=.44, lift=.08, bob=.025, twist=9, swing=.10, foot=1.1), 14), sub=1, loop=True)
    howl = put(S, at=(0, .50, .06), hips=(0, -8, 0), spine=(0, 4, 0), chest=(0, 10, 0), head=(0, 34, 0), rh=(.42, .60, -.02), lh=(-.42, .60, -.02), link1=(0, -8, 0))
    table(F, 'SPECIAL', [(0, S), (.22, put(S, at=(0, .37, .06))), (.36, howl), (.60, put(howl, head_=(0, 6, 0))), (1, S)], sub=2, action=4.5 / 13)
    F.meta = {'frames': [11, 11, 13, 11, 18, 13], 'strike': 7, 'limit': 9000}
    return F


@figure
def pact_man():
    r, par = joints(hip=.90, hw=.092, torso=.49, sh=.225, up=.285, fore=.275, knee=.500, kw=.118, ankle=.095, aw=.135, neck=.062, nz=-.075, spread=.40,
                    extra={'link1': ('chest', (.060, 1.275, -.165)), 'link2': ('link1', (.060, 1.150, -.170))})
    F = Fig('pact_man', r, par, tris=8300, h=.0128)
    B = Part('body', 'skin', .42)
    kit.trunk(B, r, w=.115, d=.090, chest=.185, cd=.130, col=HIDE, lit=LIT, muscle=1.0, neck=.070, traps=1.0)
    kit.limbs(B, r, arm=.064, fore=.056, thigh=.092, calf=.064, col=HIDE, lit=LIT, muscle=1.0, ankle=.044, wrist=.038)
    for S, s in SIDES:
        fingers(F, B, r, S, 1.45, 1.0)
        kit.foot(B, r, S, .215, .060, DARK, 'claw', TIP)
    o = r['head'] + [0, .085, -.015]
    lizard_head(B, o, 1.36, HIDE, LIT, eye=DARK, ln=.56, open_=.55, teeth=(.84, .76, .58), dark=(.10, .015, .012))
    B.paint = hide
    F.bake(B, soft=.012)
    eyes(F, 'head', o + [.061, .034, -.098], .0210)
    P = Part('plates', 'bone', .42, res=.8)                        # grown out of the skin: shoulders, shins, forearms, brow
    P.el('head', o + [0, .070, -.052], (.086, .028, .066), BONE, .012).el('head', o + [0, .108, .015], (.044, .032, .100), BONE, .014)
    for S, s in SIDES:
        a = r['upper_arm.' + S]
        for i, (x, y, w) in enumerate(((.000, .070, .106), (.044, .030, .100), (.074, -.026, .086))):
            P.el('upper_arm.' + S, a + [s * (x + .014), y, .0], (w, .030, w * 1.08), BONE, .005, (0, 0, s * (-18 - 22 * i)))
        b, c = r['shin.' + S], r['foot.' + S]
        P.el('shin.' + S, b + [0, .020, -.066], (.064, .072, .044), BONE, .010)
        for i in range(3):
            q = lerp(b, c, .32 + .24 * i)
            P.el('shin.' + S, q + [0, 0, -.052 + .007 * i], (.064 - .006 * i, .072, .036), BONE, .004, (0, 14, 0))
    P.paint = lambda v, n, c, a: stain(v, c * (.50 + .60 * step(.32, .62, fbm(v * np.array([26, 9, 26.]))))[:, None] * (.45 + .55 * a)[:, None], (.22, .08, .05), .50, .74, 13, amount=.6)
    F.bake(P)
    for S, s in SIDES:
        F.horn('head', [[s * .062, o[1] + .062, o[2] + .010, .032], [s * .130, o[1] + .085, o[2] + .030, .027], [s * .178, o[1] + .150, o[2] + .020, .019], [s * .165, o[1] + .235, o[2] - .030, .001]], BONE, TIP, rings=13)
        F.horn('head', [[s * .058, o[1] - .040, o[2] - .030, .013], [s * .078, o[1] - .080, o[2] - .055, .009], [s * .070, o[1] - .110, o[2] - .095, .001]], BONE, TIP, sides=5, rings=6)
        a = r['upper_arm.' + S]
        F.horn('upper_arm.' + S, [[*(a + [s * .040, .062, .0]), .026], [*(a + [s * .092, .128, .010]), .017], [*(a + [s * .110, .205, .0]), .001]], BONE, TIP)
        F.horn('upper_arm.' + S, [[*(a + [s * .078, .020, .0]), .022], [*(a + [s * .142, .052, .010]), .014], [*(a + [s * .180, .108, .0]), .001]], BONE, TIP)
        b = r['forearm.' + S]
        F.horn('forearm.' + S, [[*(b + [s * .014, .0, .030]), .022], [*(b + [s * .030, .020, .090]), .013], [*(b + [s * .036, .060, .140]), .001]], BONE, TIP)
        F.horn('shin.' + S, [[*(r['shin.' + S] + [0, .030, -.076]), .020], [*(r['shin.' + S] + [0, .060, -.118]), .011], [*(r['shin.' + S] + [0, .105, -.140]), .001]], BONE, TIP, sides=6, rings=7)
    cracks(F, B, [((.060, 1.300, -.150), (.5, -.7, 0), .13), ((.050, 1.12, -.10), (.3, -1, 0), .10)], .0070, 1.3, np.random.default_rng(5))
    top = r['neck'][1]
    F.bake(kit.skirt(r, 'loin', 'leather', (.10, .06, .05), .925, .560, .136, .180, .112, .146, thick=.015, ragged=.18, open_front=0, fold=kit.pleats(7, .009, .85, .60)))
    F.bake(kit.belt(r, .925, .138, .114, (.12, .08, .06), .020, IRON))
    torn_chain(F, r, (top + .010, .010, .132, .130, .075), .0265, 14, [(['link1', 'link2'], [(.060, 1.300, -.172), (.060, 1.150, -.176), (.066, 1.000, -.172)])])
    S = dict(at=(0, .855, .02), hips=(0, -6, 0), spine=(0, -4, 0), chest=(0, -10, 0), neck=(0, 2, 0), head=(0, 14, 0), link1=(0, 18, 0), rh=(.42, .80, -.17), rhp=(1, .1, .7), lh=(-.42, .82, -.21), lhp=(-1, .1, .7),
             rf=(.205, .095, .10), rfr=(-24, 0, 0), rfp=(.5, 0, -1), lf=(-.205, .095, -.07), lfr=(18, 0, 0), lfp=(-.5, 0, -1))
    go = put(S, at=(0, .86, 0), rh=(.40, .76, -.10), lh=(-.40, .76, -.10))
    wind = put(S, at=(0, .85, .09), hips=(-8, 0, 0), chest=(-26, 6, 0), head=(28, 4, 0), rh=(.52, 1.46, .02), rhp=(1, -.3, .4), lh=(-.40, .94, -.34), link1=(0, 6, 14))
    strike = put(S, at=(0, .82, -.10), hips=(10, -16, 0), chest=(30, -20, 0), head=(-32, 28, 0), rh=(-.02, .80, -.76), rhp=(1, .1, .3), lh=(-.52, .98, .10), lhp=(-.7, -.1, 1), link1=(0, 46, -16), rf=(.20, .095, .24), lf=(-.18, .095, -.19))
    k = 6.5 / 14
    standard(F, S, wind, strike, key=k, wk=dict(stride=.62), dead=lies(fall(S, 'back', flat=.16, spread=.48, legs=.32), .16, (.64, .80), (.55, .12)))
    table(F, 'WALK', hang(walk(go, stride=.62, lift=.11, bob=.03, twist=9, swing=.14, foot=1.3, wide=.15), 14), sub=1, loop=True)
    roar = put(S, at=(0, .87, .04), hips=(0, 0, 0), chest=(0, 10, 0), head=(0, 26, 0), rh=(.58, 1.02, -.04), lh=(-.58, 1.02, -.04), link1=(0, -10, 0))
    table(F, 'SPECIAL', [(0, S), (.25, put(S, at=(0, .78, .03), chest_=(0, -10, 0))), (.45, roar), (.70, put(roar, head_=(0, 5, 0))), (1, S)], sub=2)
    F.meta = {'frames': [14, 14, 14, 10, 18, 14], 'strike': 7, 'limit': 9000}
    return F


@figure
def pact_great():
    r, par = joints(hip=.96, hw=.125, torso=.55, sh=.290, up=.370, fore=.355, knee=.530, kw=.170, ankle=.105, aw=.190, neck=.062, nz=-.120, spread=.36,
                    extra={'wing.L': ('chest', (-.10, 1.46, .155)), 'wing2.L': ('wing.L', (-.30, 1.88, .27)), 'link1': ('chest', (.075, 1.36, -.225)), 'link2': ('link1', (.075, 1.21, -.232))})
    F = Fig('pact_great', r, par, tris=10500, h=.0150)
    B = Part('body', 'skin', .46)
    kit.trunk(B, r, w=.170, d=.130, chest=.250, cd=.178, col=HIDE, lit=LIT, muscle=1.0, neck=.105, traps=1.2)
    kit.limbs(B, r, arm=.098, fore=.086, thigh=.132, calf=.092, col=HIDE, lit=LIT, muscle=1.0, ankle=.064, wrist=.056)
    for S, s in SIDES:
        fingers(F, B, r, S, 1.85, 1.0, (.24, .17, .13))
        kit.foot(B, r, S, .275, .080, DARK, 'claw', TIP)
    o = r['head'] + [0, .100, -.030]
    lizard_head(B, o, 1.66, HIDE, LIT, eye=DARK, ln=.66, open_=.75, teeth=(.84, .76, .58), dark=(.30, .04, .015))

    def burnt(v, n, c, a):
        c = hide(v, n, c, a)
        m = step(.46, .66, fbm(v * 4.2 + 19))[:, None] * .62       # crusted black, the fire breaks through there
        return c * (1 - m) + np.array(DARK) * m
    B.paint = burnt
    F.bake(B, soft=.013)
    eyes(F, 'head', o + [.075, .042, -.130], .0260, 2.2)
    for S, s in SIDES:
        F.horn('head', [[s * .082, o[1] + .060, o[2] + .020, .046], [s * .185, o[1] + .080, o[2] + .040, .040], [s * .270, o[1] + .140, o[2] + .0, .029], [s * .285, o[1] + .235, o[2] - .075, .016], [s * .245, o[1] + .290, o[2] - .150, .001]], (.20, .15, .12), TIP, sides=8, rings=17)
        F.horn('head', [[s * .078, o[1] - .035, o[2] - .010, .020], [s * .118, o[1] - .080, o[2] - .040, .014], [s * .110, o[1] - .125, o[2] - .100, .001]], (.20, .15, .12), TIP, sides=6, rings=7)
        a = r['upper_arm.' + S]
        for x, y, z, ln in ((.045, .090, .02, .13), (.095, .050, .0, .15)):
            F.horn('upper_arm.' + S, [[*(a + [s * x, y, z]), .032], [*(a + [s * (x + ln * .45), y + ln * .45, z + .015]), .021], [*(a + [s * (x + ln * .60), y + ln * 1.05, z]), .001]], (.20, .15, .12), TIP)
        b = r['forearm.' + S]
        F.horn('forearm.' + S, [[*(b + [s * .020, .0, .050]), .032], [*(b + [s * .040, .030, .130]), .019], [*(b + [s * .050, .085, .200]), .001]], (.20, .15, .12), TIP)
        kit.wing(F, S, ('wing.', 'wing2.'), {'root': (.10, 1.46, .155), 'elbow': (.30, 1.58, .31), 'wrist': (.30, 1.88, .27), 'tips': [(.66, .60, .43), (.50, .36, .47), (.32, .46, .43)], 'heel': (.13, .98, .20)},
                 (.21, .030, .030), thick=.008, arm_col=DARK, arm_r=.030, sag=.05, cols=7, claw=(.12, (.24, .17, .13), None), torn=.05)
    cracks(F, B, [((.085, 1.42, -.20), (.4, -.8, 0), .24), ((.060, 1.20, -.15), (.5, -1, 0), .20), ((.150, 1.46, -.14), (1, .2, 0), .14), ((.36, 1.30, -.09), (.4, -1, 0), .22), ((.47, 1.02, -.08), (.3, -1, 0), .18),
                 ((.150, .82, -.12), (.2, -1, 0), .22), ((.175, .48, -.09), (0, -1, 0), .20), ((.100, 1.44, .17), (.5, -1, 0), .30), ((.050, 1.28, .16), (.2, -1, 0), .26), ((.190, 1.52, .10), (1, .1, 0), .16), ((.38, 1.24, .09), (.4, -1, 0), .22), ((.160, .78, .12), (.1, -1, 0), .22), ((.030, 1.05, -.13), (.4, -1, 0), .12)], .0095, 1.9, np.random.default_rng(11))
    top = r['neck'][1]
    F.bake(kit.skirt(r, 'loin', 'leather', (.09, .055, .05), .985, .560, .178, .222, .140, .176, thick=.015, ragged=.20, open_front=0, fold=kit.pleats(8, .012, .92, .60)))
    F.bake(kit.belt(r, .985, .184, .146, (.12, .08, .06), .026, IRON))
    torn_chain(F, r, (top + .030, .010, .185, .185, .115), .0355, 14, [(['link1', 'link2'], [(.075, 1.40, -.232), (.075, 1.21, -.240), (.084, 1.02, -.232)])])
    S = dict(at=(0, .905, .03), hips=(0, -6, 0), spine=(0, -4, 0), chest=(0, -10, 0), neck=(0, 0, 0), head=(0, 14, 0), link1=(0, 18, 0), rh=(.54, .80, -.20), rhp=(1, .1, .7), lh=(-.54, .82, -.24), lhp=(-1, .1, .7),
             rf=(.27, .105, .12), rfr=(-24, 0, 0), rfp=(.5, 0, -1), lf=(-.27, .105, -.08), lfr=(20, 0, 0), lfp=(-.5, 0, -1))
    go = put(S, at=(0, .905, 0), rh=(.52, .74, -.10), lh=(-.52, .74, -.10))

    def wings(p, out, back=0):
        return flap(p, out, 0, back=back)
    table(F, 'STAND', [(0, wings(S, 0)), (.5, wings(breathe(S, 2.0, .010)[1][1], 4))], sub=4, loop=True, length=3.2)
    table(F, 'WALK', [(t, wings(p, 2 + 2 * np.sin(4 * np.pi * t))) for t, p in hang(walk(go, stride=.70, lift=.12, bob=.03, twist=8, swing=.14, foot=1.7, wide=.20), 12)], sub=1, loop=True)
    wind = put(S, at=(0, .92, .10), hips=(-8, 4, 0), chest=(-26, 10, 0), head=(26, 4, 0), rh=(.62, 1.60, .02), rhp=(1, -.4, .4), lh=(-.52, 1.02, -.40), link1=(0, 2, 12))
    strike = put(S, at=(0, .87, -.10), hips=(10, -14, 0), chest=(30, -18, 0), head=(-30, 26, 0), rh=(-.04, .80, -.88), rhp=(1, .1, .3), lh=(-.68, 1.02, .12), lhp=(-.7, -.1, 1), link1=(0, 44, -14), rf=(.26, .105, .28), lf=(-.24, .105, -.22))
    k = 7.5 / 14
    table(F, 'ATTACK', [(0, wings(S, 0)), (k * .55, wings(wind, 26, 8)), (k * .74, wings(wind, 30, 10)), (k, wings(strike, 10)), (.72, wings(strike, 6)), (1, wings(S, 0))], sub=2, action=k)
    hurt = put(S, at=(0, .91, .12), hips=(0, 2, 0), chest=(4, 10, 0), head=(0, 26, 0), rh=(.72, 1.06, -.08), lh=(-.72, 1.08, -.10), link1=(0, -14, 10))
    table(F, 'GOTHIT', [(0, wings(S, 0)), (.4, wings(hurt, 20, 6)), (1, wings(S, 0))], sub=2)
    ws = (20, 8, 4, 12, 12)
    table(F, 'DEATH', [(t, wings(p, a)) for (t, p), a in zip(lies(fall(S, 'back', flat=.23, spread=.62, legs=.38), .23, (.80, .95), (.72, .10)), ws)], sub=2)
    roar = put(S, at=(0, .92, .02), hips=(0, 0, 0), chest=(0, 8, 0), head=(0, 26, 0), rh=(.74, 1.02, -.06), lh=(-.74, 1.02, -.06), link1=(0, -8, 0))
    table(F, 'SPECIAL', [(0, wings(S, 0)), (.30, wings(roar, 30, 8)), (.70, wings(roar, 34, 8)), (1, wings(S, 0))], sub=2, action=2.5 / 5)
    F.meta = {'frames': [6, 7, 14, 1, 24, 5], 'strike': 8, 'limit': 12000}
    return F
