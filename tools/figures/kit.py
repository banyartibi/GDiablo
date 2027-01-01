"""Body builders shared by the figures: skeletons, flesh, hands, feet, heads, clothes, bones, wings. Sizes in cells."""
import numpy as np

from sculpt import Fig, Part, euler, fbm, stain, step

SIDES = (('L', -1), ('R', 1))


def joints(hip=.80, hw=.082, torso=.42, sh=.185, up=.215, fore=.215, spread=.40, knee=.445, kw=.105, ankle=.085, aw=.115, neck=.065,
           nz=-.005, head=0.0, extra=None):
    """Rest positions of a two-legged figure. torso: hips to shoulders; spread: how far the arms hang out at rest;
    extra: {bone: (parent, position)}, '.L' names are mirrored."""
    top = hip + torso
    sp, c = np.sin(spread), np.cos(spread)
    r = {'root': (0, 0, 0), 'hips': (0, hip, 0), 'spine': (0, hip + torso * .25, 0), 'chest': (0, hip + torso * .58, .01), 'neck': (0, top + .04, .01),
         'head': (0, top + .04 + neck, nz)}
    par = {'root': None, 'hips': 'root', 'spine': 'hips', 'chest': 'spine', 'neck': 'chest', 'head': 'neck'}
    el = (sh + up * sp, top - up * c, .015)
    wr = (el[0] + fore * sp * .62, el[1] - fore * np.sqrt(1 - (sp * .62) ** 2), -.015)
    for S, s in SIDES:
        for b, p, q in (('upper_arm.', (sh, top, .01), 'chest'), ('forearm.', el, 'upper_arm.' + S), ('hand.', wr, 'forearm.' + S),
                        ('thigh.', (hw, hip - .02, 0), 'hips'), ('shin.', (kw, knee, -.01), 'thigh.' + S), ('foot.', (aw, ankle, .02), 'shin.' + S)):
            r[b + S] = (s * p[0], p[1], p[2])
            par[b + S] = q
        r['grip.' + S] = (s * (wr[0] + .012), wr[1] - .072, wr[2] - .015)
        par['grip.' + S] = 'hand.' + S
    r['shield'], par['shield'] = r['grip.L'], 'hand.L'
    for b, (q, p) in (extra or {}).items():
        r[b], par[b] = tuple(p), q
        if b.endswith('.L'):
            b2, q2 = b[:-1] + 'R', q[:-1] + 'R' if q.endswith('.L') else q
            r[b2], par[b2] = (-p[0], p[1], p[2]), q2
    # parents first
    order = []
    while len(order) < len(r):
        for b in r:
            if b not in order and (par[b] is None or par[b] in order):
                order.append(b)
    order.remove('hips')
    order.insert(1, 'hips')
    return {b: np.array(r[b], float) for b in order}, par


def lerp(a, b, t):
    return np.array(a, float) + (np.array(b, float) - np.array(a, float)) * t


def trunk(P, r, w=.145, d=.105, chest=.165, cd=.115, belly=0.0, col=(.5, .4, .3), lit=None, muscle=.5, neck=.05, back=0.0, traps=.5):
    """Pelvis, belly, ribcage, shoulders and neck. w, d: waist half width and depth; belly pushes the front out."""
    lit = lit or col
    H, C, N = r['hips'], r['chest'], r['neck']
    sh = r['upper_arm.R']
    tl = sh[1] - H[1]
    P.el('hips', H + [0, 0, .01], (w * 1.0, tl * .26, d * 1.08), col, .05)
    P.el('spine', lerp(H, C, .55) + [0, 0, -belly * .5], (w * .93 + belly * .6, tl * .30 + belly * .4, d * .95 + belly), col, .06)
    P.el('chest', lerp(C, sh * [0, 1, 1], .30) + [0, 0, -.004], (chest, tl * .36, cd), col, .06)
    P.rc('neck', lerp(C, N, .82) + [0, 0, .012], r['head'] + [0, .015, 0], neck * 1.12, neck, col, .035)
    for S, s in SIDES:
        a = r['upper_arm.' + S]
        P.rc('chest', np.array([s * .05, a[1] + tl * .05, .015]), a + [-s * .02, .008, .002], neck * (.9 + .5 * traps), sh[0] * .33, col, .04)
        if muscle > 0:
            m = muscle
            P.el('chest', (s * chest * .44, lerp(C, a, .42)[1], -cd * .66), (chest * .50, tl * .155, cd * (.30 + .22 * m)), lit, .028, (0, 0, s * 8))
            P.el('chest', (s * chest * .55, lerp(C, a, .25)[1], cd * .62), (chest * .46, tl * .26, cd * (.28 + .22 * m)), lit, .035, (0, 0, s * -10))
            P.el('hips', H + [s * w * .47, -tl * .06, d * .62], (w * .56, tl * .20, d * .62), col, .03)
            if m > .6 and belly < .03:
                for i in range(3):
                    P.el('spine', (s * w * .27, H[1] + tl * (.10 + .13 * i), -d * (.93 - .02 * i)), (w * .26, tl * .062, d * .16), lit, .014)
    return P


def limbs(P, r, arm=.060, fore=.048, thigh=.088, calf=.060, col=(.5, .4, .3), lit=None, muscle=.5, arms=True, legs=True, ankle=None, wrist=None, sides='LR'):
    lit = lit or col
    for S, s in SIDES:
        if S not in sides:
            continue
        if arms:
            a, b, c = r['upper_arm.' + S], r['forearm.' + S], r['hand.' + S]
            wr = wrist or fore * .72
            P.el('upper_arm.' + S, lerp(a, b, .10), (arm * 1.28, arm * 1.40, arm * 1.25), col, .035, (0, 0, s * 24))
            P.rc('upper_arm.' + S, lerp(a, b, .22), lerp(a, b, .95), arm * 1.02, arm * .84, col, .03)
            P.rc('forearm.' + S, b, lerp(b, c, .96), fore, wr, col, .025)
            if muscle > 0:
                P.el('upper_arm.' + S, lerp(a, b, .52) + [s * arm * .06, 0, -arm * .42], (arm * .66, np.linalg.norm(b - a) * .33, arm * .70), lit, .022, (0, 0, s * 20))
                P.el('upper_arm.' + S, lerp(a, b, .48) + [s * arm * .10, 0, arm * .50], (arm * .62, np.linalg.norm(b - a) * .34, arm * .62), col, .022, (0, 0, s * 20))
                P.el('forearm.' + S, lerp(b, c, .28) + [s * fore * .18, 0, 0], (fore * (1.05 + .25 * muscle), np.linalg.norm(c - b) * .32, fore * 1.12), lit, .025, (8, 0, s * 14))
        if legs:
            a, b, c = r['thigh.' + S], r['shin.' + S], r['foot.' + S]
            an = ankle or calf * .72
            P.rc('thigh.' + S, a + [0, -.005, .005], b + [0, .02, 0], thigh, max(calf * 1.02, thigh * .68), col, .04)
            P.rc('shin.' + S, b, c + [0, .02, 0], calf * .98, an, col, .025)
            if muscle > 0:
                P.el('thigh.' + S, lerp(a, b, .45) + [s * .006, 0, -thigh * .34], (thigh * .78, np.linalg.norm(b - a) * .36, thigh * .72), lit, .03)
                P.el('shin.' + S, b + [0, .004, -calf * .62], (calf * .72, calf * .85, calf * .60), lit, .018)
                P.el('shin.' + S, lerp(b, c, .30) + [0, 0, calf * .52], (calf * (.92 + .2 * muscle), np.linalg.norm(c - b) * .30, calf * .95), col, .025)
    return P


def hand(P, r, S, size=1.0, col=(.7, .5, .4), kind='fist', claw=None, claw_col=(.16, .12, .09), n=4, bone=None):
    """fist: closed round the grip; open: loose fingers; claw: long bent fingers with nails."""
    s = -1 if S == 'L' else 1
    b = 'hand.' + S
    w, g = r[b], r['grip.' + S]
    k = size
    P.el(b, lerp(w, g, .52) + [0, .004 * k, 0], (.024 * k, .042 * k, .038 * k), col, .014 * k)
    reach = (.80, .98, 1.04, .88)   # no two fingers the same length: index to little
    for i in range(n):
        z = (-.040 + (.080 / max(n - 1, 1)) * i) * k
        lf = reach[i] if i < len(reach) else 1.0
        o = g + [s * .012 * k, .018 * k, z]
        if kind == 'fist':
            P.rc(b, o, o + [0, -.032 * k * lf, 0], .0115 * k, .0105 * k, col, .0045 * k)
            P.rc(b, o + [0, -.032 * k * lf, 0], o + [-s * .030 * k * lf, -.030 * k * lf, z * .14], .0105 * k, .009 * k, col, .0035 * k)
        else:
            ln = 1.0 if kind == 'open' else 1.75
            spread = z * .55
            q = o + [s * .004 * k, -.040 * k * ln * lf, spread * .5]
            t = q + [-s * .014 * k * ln * lf, -.034 * k * ln * lf, spread * .4]
            P.rc(b, o, q, .0110 * k, .0100 * k, col, .0045 * k).rc(b, q, t, .0100 * k, .008 * k, col, .0035 * k)
            if claw:
                P.rc(b, t, t + [-s * .022 * k * claw, -.040 * k * claw, 0], .0085 * k, .0015, claw_col, .003)
    o = g + [-s * .016 * k, .036 * k, -.040 * k]
    P.rc(b, o, o + [-s * .006 * k, -.036 * k, -.006 * k], .013 * k, .0105 * k, col, .006 * k)
    if claw and kind != 'fist':
        P.rc(b, o + [-s * .012 * k, -.040 * k, -.010 * k], o + [-s * .024 * k, -.075 * k * claw ** .5, -.012 * k], .010 * k, .0015, claw_col, .003)
    return P


def foot(P, r, S, ln=.17, wd=.046, col=(.5, .3, .2), kind='boot', claw_col=(.2, .15, .1)):
    s = -1 if S == 'L' else 1
    b = 'foot.' + S
    a = r[b]
    x, z = a[0], a[2]
    if kind == 'hoof':
        P.rc(b, a, (x, .045, z - .01), wd * .8, wd * .95, col, .02)
        P.rc(b, (x, .045, z - .02), (x, .018, z - .035), wd * .95, wd * 1.25, claw_col, .006)
        return P
    P.rc(b, (x, min(a[1] * .62, .055), z + .018), (x + s * .008, wd * .80, z - ln * .72), wd * 1.05, wd * .82, col, .025)
    if kind == 'boot':
        P.el(b, (x + s * .010, wd * .74, z - ln * .80), (wd * .98, wd * .70, ln * .32), col, .016)
    else:
        P.el(b, (x + s * .010, wd * .70, z - ln * .62), (wd * 1.22, wd * .62, ln * .34), col, .02)
        n = 5 if kind == 'toes' else 3
        for i in range(n):
            u = (i / (n - 1) - .5) * 2
            t = np.array([x + s * .010 + u * wd * 1.0, wd * .46, z - ln * (.98 - .10 * abs(u) ** 2)])
            rad = wd * (.36 if kind == 'toes' else .46)
            P.rc(b, t + [0, .006, ln * .30], t, rad, rad * .9, col, .010)
            if kind == 'claw':
                P.rc(b, t, t + [u * .01, -wd * .22, -ln * .26], rad * .8, .002, claw_col, .004)
    return P


def head(P, r, size=1.0, skin=(.76, .52, .38), eye=(.10, .08, .06), jaw=1.0, nose=1.0, brow=1.0, age=0.0, lips=(.56, .28, .22), ears=True, bone='head', white=(.86, .84, .78)):
    """A human head: skull, brow, sockets with eyes, nose, cheeks, lips, chin, ears. About .22 high at size 1."""
    k = size
    o = r[bone] + np.array([0, .105 * k, 0])

    def q(x, y, z):
        return o + np.array([x, y, z]) * k
    P.el(bone, q(0, .020, .010), np.array([.080, .092, .094]) * k, skin, .03 * k)
    P.el(bone, q(0, -.050, -.030), np.array([.056 * jaw, .058, .058]) * k, skin, .03 * k)
    P.el(bone, q(0, -.090, -.062), np.array([.026 * jaw, .020, .022]) * k, skin, .02 * k)
    P.el(bone, q(0, .025, -.076), np.array([.060, .012 * brow, .018 * brow]) * k, skin, .014 * k)
    P.rc(bone, q(0, .014, -.086), q(0, -.026, -.086 - .019 * nose), .0082 * k, .0125 * k * nose, skin, .010 * k)
    P.el(bone, q(0, -.062, -.083), np.array([.023, .0068, .011]) * k, lips, .004 * k)
    P.el(bone, q(0, -.0555, -.096), np.array([.030, .0025, .009]) * k, skin, .003 * k, op='-')
    for s in (-1, 1):
        P.el(bone, q(s * .044, -.026, -.060), np.array([.023, .019 - .005 * age, .019]) * k, skin, .014 * k)
        P.el(bone, q(s * .031, .003, -.090), np.array([.017, .0095, .012]) * k, skin, .007 * k, op='-')
        P.el(bone, q(s * .031, .003, -.078), np.array([.0148, .0076, .0088]) * k, white, .002 * k)
        P.el(bone, q(s * .031, .003, -.0868), np.array([.0062, .0066, .004]) * k, eye, .001 * k)
        P.el(bone, q(s * .031, .0085, -.081), np.array([.0148, .0052, .0078]) * k, skin, .0025 * k)   # the upper lid over the eye
        if ears:
            P.el(bone, q(s * .080, -.010, .008), np.array([.010, .026, .017]) * k, skin, .006 * k)
    return P


def face_paint(r, size, hair, stubble=.4, brows=True, bone='head'):
    o = r[bone] + np.array([0, .105 * size, 0])

    def paint(v, n, c, a):
        p = (v - o) / size
        f = p[:, 2:3] < -.02
        s = step(-.015, -.070, p[:, 1:2]) * f * stubble * (.5 + .7 * fbm(v * 90)[:, None])
        c = c * (1 - .55 * s)
        if brows:
            b = (np.abs(p[:, 1:2] - .0245 - .10 * np.abs(np.abs(p[:, 0:1]) - .034)) < .0062) & (np.abs(np.abs(p[:, 0:1]) - .034) < .022) & (p[:, 2:3] < -.06)
            c = np.where(b, np.array(hair) * .8, c)
        # the small darks a face is read by: shadow in the sockets, the nostrils, the line of the mouth
        eye = (np.abs(np.abs(p[:, 0:1]) - .031) < .018) & (np.abs(p[:, 1:2] - .004) < .011) & (p[:, 2:3] < -.055)
        c = np.where(eye, c * .80, c)
        nos = (np.abs(np.abs(p[:, 0:1]) - .008) < .0045) & (np.abs(p[:, 1:2] + .028) < .006) & (p[:, 2:3] < -.080)
        c = np.where(nos, c * .45, c)
        mouth = (np.abs(p[:, 1:2] + .0565) < .0032) & (np.abs(p[:, 0:1]) < .024) & (p[:, 2:3] < -.065)
        c = np.where(mouth, c * .55, c)
        return c
    return paint


def hair(r, size=1.0, col=(.15, .09, .05), style='short', bone='head', ridges=17):
    """short, long (to the nape and shoulders), tail (tied at the back), fringe (bald crown)."""
    P = Part('hair', 'hair', rough=.5)
    k = size
    o = r[bone] + np.array([0, .105 * k, 0])

    def q(x, y, z):
        return o + np.array([x, y, z]) * k
    if style == 'fringe':
        P.el(bone, q(0, -.005, .030), np.array([.090, .050, .085]) * k, col, .02 * k)
    else:
        P.el(bone, q(0, .040, .020), np.array([.094, .088, .104]) * k, col, .03 * k)
    if style in ('long', 'mane'):
        P.rc(bone, q(0, .010, .070), q(0, -.140 if style == 'long' else -.21, .080), .076 * k, .045 * k, col, .04 * k)
        for s in (-1, 1):
            P.rc(bone, q(s * .070, .040, -.015), q(s * .082, -.085, .016), .032 * k, .018 * k, col, .02 * k)
    if style == 'short':
        P.rc(bone, q(0, .010, .062), q(0, -.050, .062), .066 * k, .045 * k, col, .03 * k)
        for s in (-1, 1):
            P.rc(bone, q(s * .074, .030, -.010), q(s * .080, -.020, .004), .020 * k, .010 * k, col, .012 * k)
    if style == 'tail':
        P.rc(bone, q(0, .02, .10), q(0, -.05, .135), .030 * k, .034 * k, col, .02 * k).rc(bone, q(0, -.05, .135), q(0, -.20, .125), .034 * k, .010 * k, col, .02 * k)

    def cut(p, d):
        u = (p - o) / k
        d = d + .0055 * k * np.sin(np.arctan2(u[..., 0], u[..., 2] + .02) * ridges + np.sin(u[..., 1] * 30) * 1.2)
        line = .070 if style != 'fringe' else .0
        face = np.minimum(-(u[..., 2] + .050) * -1, 1)      # in front of the hairline only above the forehead
        open_ = np.where(u[..., 1] < line + .02 * np.cos(u[..., 0] * 30), -(u[..., 2] + .050), -1.0) * k
        if style == 'fringe':
            open_ = np.maximum(open_, (u[..., 1] - .025) * k)
        return np.maximum(d, open_)
    P.cut = cut
    return P


def beard(P, r, size=1.0, col=(.3, .2, .1), ln=.05, bone='head'):
    o = r[bone] + np.array([0, .105 * size, 0])
    k = size
    P.el(bone, o + np.array([0, -.075, -.055]) * k, np.array([.060, .046, .050]) * k, col, .012 * k)
    P.rc(bone, o + np.array([0, -.095, -.070]) * k, o + np.array([0, -.110 - ln, -.072]) * k, .040 * k, .014 * k, col, .02 * k)
    for s in (-1, 1):
        P.rc(bone, o + np.array([s * .066, .0, -.020]) * k, o + np.array([s * .054, -.060, -.045]) * k, .012 * k, .022 * k, col, .012 * k)
        P.rc(bone, o + np.array([s * .006, -.046, -.100]) * k, o + np.array([s * .036, -.064, -.082]) * k, .009 * k, .005 * k, col, .004 * k)
    return P


# ---- clothes ----------------------------------------------------------------------------------------------------------
def over(base, name, kind, col, thick, trim, bones=None, rough=.7, metal=0.0, tint=None, res=1.0, folds=None, paint=None):
    """A layer worn over another part: its shapes blown up by `thick`, cut to where trim(p) < 0."""
    P = Part(name, kind, rough, metal, tint, res)
    for x in base.sh:
        if bones is None or x[0] in bones:
            P.sh.append((x[0], x[1], np.array(col, float), x[3], x[4], tint, None if x[6] is None else x[6] - thick, None if x[7] is None else x[7] + thick))

    def cut(p, d):
        d = d - thick
        if folds:
            d = d + folds(p)
        return np.maximum(d, trim(p))
    P.cut = cut
    P.paint = paint
    return P


def folds(f=70, amp=.0035, slant=6):
    return lambda p: amp * np.sin(p[..., 1] * f + slant * p[..., 0] + 3 * np.sin(p[..., 0] * 14 + p[..., 2] * 9))


def pleats(n=11, amp=.008, y0=.75, y1=.2, wave=2.0):
    """Vertical folds that deepen toward the hem."""
    return lambda p: amp * step(y0, y1, p[..., 1]) * np.sin(np.arctan2(p[..., 0], -p[..., 2]) * n + wave * np.sin(p[..., 1] * 7))


def skirt(r, name, kind, col, top, hem, w0, w1, d0=None, d1=None, z=0.0, z1=None, thick=.012, open_front=0.0, rough=.75, tint=None, fold=None, ragged=0.0, res=1.0, paint=None, metal=0.0):
    """A cloth cone from the waist to the hem that follows the hips and, lower down, the legs. Hollow from below."""
    P = Part(name, kind, rough, metal, tint, res)
    d0, d1 = d0 or w0 * .8, d1 or w1 * .8
    n = 4
    for i in range(n):
        t = (i + .5) / n
        y = top + (hem - top) * t
        w = w0 + (w1 - w0) * t
        dd = d0 + (d1 - d0) * t
        zz = z + ((z1 if z1 is not None else z) - z) * t
        hh = abs(top - hem) / n
        if t < .35 or 'thigh.L' not in r:
            P.add('hips', _tube(y, hh, w, dd, zz, 0), col, .03, tint=tint, lo=np.array([-w, y - hh, zz - dd]) - .02, hi=np.array([w, y + hh, zz + dd]) + .02)
        else:
            low = y < r['shin.L'][1] - .02
            for S, s in SIDES:
                P.add(('shin.' if low else 'thigh.') + S, _tube(y, hh, w, dd, zz, s * w * .06), col, .05, tint=tint, lo=np.array([-w, y - hh, zz - dd]) - .02,
                      hi=np.array([w, y + hh, zz + dd]) + .02)
    f = fold or pleats(11, .010, top, hem)

    def cut(p, d):
        d = d + f(p)
        shell = np.maximum(d, -(d + thick)) if thick else d
        edge = hem + (ragged * (fbm(p * np.array([14, 2, 14.]) + 3) - .5) if ragged else 0)
        out = np.maximum.reduce([shell, edge - p[..., 1], p[..., 1] - top])
        if open_front:
            out = np.maximum(out, np.minimum(open_front * step(top, hem, p[..., 1]) - np.abs(p[..., 0]), -p[..., 2] - .02))
        return out
    P.cut = cut
    P.paint = paint
    return P


def _tube(y, hh, w, d, z, x):
    def fn(p):
        q = p - np.array([x, 0, z])
        k = np.sqrt((q[..., 0] / w) ** 2 + (q[..., 2] / d) ** 2)
        rad = (k - 1) * min(w, d)
        v = np.abs(p[..., 1] - y) - hh * .62
        return np.maximum(rad, 0) + np.maximum(v, 0) * .6 + np.minimum(np.maximum(rad, v), 0)
    return fn


def belt(r, y, w, d, col=(.24, .13, .08), h=.020, buckle=(.72, .56, .25), z=0.0, bone='hips', thick=.012):
    P = Part('belt', 'leather', .5, 0, res=.8)
    P.add(bone, lambda p: np.maximum(np.abs((np.sqrt((p[..., 0] / w) ** 2 + ((p[..., 2] - z) / d) ** 2) - 1) * min(w, d)) - thick, np.abs(p[..., 1] - y) - h), col, .004,
          lo=np.array([-w, y - h, z - d]) - .02, hi=np.array([w, y + h, z + d]) + .02)
    if buckle:
        P.bx(bone, (0, y, z - d - .008), (.026, h * 1.25, .010), buckle, .002)
    return P


def sock(r, name, S, bones, kind, col, prof, rough=.5, metal=0.0, tint=None, res=.85, paint=None):
    """A sleeve or a boot shaft along two bones: prof = [(t, radius)], t 0..1 over the first bone, 1..2 over the second."""
    P = Part(name, kind, rough, metal, tint, res)
    a, b, c = (r[x + S] for x in bones)
    for (t0, r0), (t1, r1) in zip(prof, prof[1:]):
        p0 = lerp(a, b, t0) if t0 <= 1 else lerp(b, c, t0 - 1)
        p1 = lerp(a, b, t1) if t1 <= 1 else lerp(b, c, t1 - 1)
        P.rc((bones[0] if (t0 + t1) / 2 <= 1 else bones[1]) + S, p0, p1, r0, r1, col, .012)
    P.paint = paint
    return P


def horns(P, bone, base, pts, col, r0, side=True, k=.010, tint=None):
    """pts: offsets from base, thinning to a point; mirrored when side."""
    for s in ((-1, 1) if side else (1,)):
        ch = []
        n = len(pts)
        for i, q in enumerate(pts):
            ch.append([base[0] * s + q[0] * s, base[1] + q[1], base[2] + q[2], max(r0 * (1 - i / (n - 1)) ** .8, .002)])
        P.chain(bone, ch, col, k, tint=tint)
    return P


def wing(F, S, bones, pts, col, thick=.006, tint=None, arm_col=None, arm_r=.016, sag=.05, cols=9, rough=.7, arm_kind='skin', finger=.6, claw=None, torn=0.0):
    """A bat's wing: pts = {'root','elbow','wrist','tips': [...], 'heel'} in rest space of the right side; the skin hangs
    between the fingers. bones = (arm bone, tip bone). claw = (length, colour, tint): a demon's, with a hook at the wrist and every
    finger ending in a claw past the skin; torn: how ragged the skin's edge is."""
    s = -1 if S == 'L' else 1
    m = np.array([s, 1, 1])
    p = {k: ([np.array(x, float) * m for x in v] if k == 'tips' else np.array(v, float) * m) for k, v in pts.items()}
    a, t = bones[0] + S, bones[1] + S
    A = Part('wingarm', arm_kind, .6, 0, tint, res=.8)
    ac = arm_col or col
    A.rc(a, p['root'], p['elbow'], arm_r * 1.5, arm_r * 1.1, ac, .01).rc(a, p['elbow'], p['wrist'], arm_r * 1.1, arm_r, ac, .01)
    for q in p['tips']:
        mid = lerp(p['wrist'], q, .5) + np.array([0, .03, .0])
        A.rc(t, p['wrist'], mid, arm_r * .85, arm_r * finger, ac, .008).rc(t, mid, q, arm_r * finger, .003 if claw is None else .007, ac, .006)
    if claw is None:
        A.rc(t, p['wrist'], p['wrist'] + np.array([s * .01, .07, -.02]), arm_r * .8, .002, (.75, .70, .55), .006)
    F.bake(A)
    if claw is not None:
        n, cc, ct = claw
        C = Part('wingclaw', 'bone', .35, 0, ct, res=.7)
        w = p['wrist']
        C.rc(t, w, w + np.array([-s * .25, .55, -.35]) * n, arm_r * 1.0, arm_r * .65, cc, .006).rc(t, w + np.array([-s * .25, .55, -.35]) * n, w + np.array([-s * .75, .85, -.80]) * n, arm_r * .65, .002, cc, .004)
        for q in p['tips']:
            d = (q - w) / np.linalg.norm(q - w)
            C.rc(t, q - d * n * .30, q + d * n * .55 + np.array([0, -n * .15, 0]), .0095, .003, cc, .003)
        F.bake(C)
    spokes = [np.array([lerp(p['wrist'], q, u) + np.array([0, .12 * u * (1 - u), 0]) for u in np.linspace(0, 1, cols)]) for q in p['tips']]
    arm = np.array([lerp(p['wrist'], p['elbow'], u * 2) if u < .5 else lerp(p['elbow'], p['root'], u * 2 - 1) for u in np.linspace(0, 1, cols)])
    heel = np.array([lerp(p['wrist'], p['heel'], u) for u in np.linspace(0, 1, cols)])
    rows = []
    ln = spokes + [heel]
    cuts = (0, .25, .5, .75) if not torn else tuple(np.arange(8) / 8.0)
    rag = np.random.default_rng(7)
    for i in range(len(ln) - 1):
        for k, w in enumerate(cuts):
            c = ln[i] * (1 - w) + ln[i + 1] * w
            u = np.linspace(0, 1, cols)[:, None]
            c = lerp(p['wrist'], c, 1 - (sag * 2.2 * np.sin(np.pi * w) + torn * (k % 2) * rag.uniform(.4, 1)) * u ** (2 if not torn else 4)) if w else c
            rows.append(c + np.array([0, 0, .06]) * np.sin(np.pi * w) * u)
    rows.append(ln[-1])
    G = np.array(rows)
    F.sheet(lambda i, j: ({t: 1.0} if j > 1 and i < len(rows) - len(cuts) - 1 else {t: .5, a: .5} if i < len(rows) - 2 else {a: 1.0}), G, thick, col, rough, 'skin', tint,
            lambda v, n, c, q: c * (.75 + .5 * fbm(v * 16)[:, None]))
    # between the forearm, the upper arm and the body
    rows = []
    for w in np.linspace(0, 1, 5):
        rows.append(np.array([lerp(arm[j], lerp(p['heel'], p['root'], (j / (cols - 1)) ** 1.5), w) for j in range(cols)]))
    F.sheet(lambda i, j: {a: 1.0}, np.array(rows), thick, col, rough, 'skin', tint)
    return F


# ---- skulls and bones -------------------------------------------------------------------------------------------------
def skull(P, r, size=1.0, col=(.80, .74, .60), eye=(.02, .015, .012), glow=None, jaw=True, bone='head'):
    k = size
    o = r[bone] + np.array([0, .095 * k, 0])
    dark = eye

    def q(x, y, z):
        return o + np.array([x, y, z]) * k
    P.el(bone, q(0, .035, .015), np.array([.078, .080, .092]) * k, col, .02 * k)
    P.el(bone, q(0, -.030, -.045), np.array([.046, .040, .042]) * k, col, .02 * k)
    P.el(bone, q(0, .020, -.070), np.array([.058, .011, .018]) * k, col, .010 * k)
    if jaw:
        P.el(bone, q(0, -.088, -.050), np.array([.042, .016, .038]) * k, col, .012 * k)
        for s in (-1, 1):
            P.rc(bone, q(s * .050, -.030, .005), q(s * .036, -.085, -.035), .012 * k, .012 * k, col, .010 * k)
    for s in (-1, 1):
        P.rc(bone, q(s * .062, -.012, .0), q(s * .045, -.012, -.062), .010 * k, .011 * k, col, .008 * k)
        P.el(bone, q(s * .029, .000, -.082), np.array([.0195, .0185, .030]) * k, dark, .005 * k, op='-')
        P.el(bone, q(s * .029, .000, -.066), np.array([.018, .017, .012]) * k, dark, .002 * k)
        if glow:
            P.el(bone, q(s * .029, .000, -.074), np.array([.007, .007, .005]) * k, glow, .001 * k)
    P.el(bone, q(0, -.026, -.092), np.array([.009, .013, .015]) * k, dark, .003 * k, op='-')
    for i in range(6):
        x = (i - 2.5) * .0125
        P.rc(bone, q(x, -.052, -.082 + abs(x) * .45), q(x, -.066, -.082 + abs(x) * .45), .0056 * k, .0048 * k, col, .002 * k)
        if jaw:
            P.rc(bone, q(x, -.078, -.080 + abs(x) * .45), q(x, -.069, -.081 + abs(x) * .45), .0052 * k, .0045 * k, col, .002 * k)
    return P


def bones(P, r, k=1.0, col=(.80, .74, .60), w=.105, hands=True, feet=True, ribs=6):
    """A skeleton's frame: spine, ribs, pelvis, collar and blades, limb bones with knobs, hands and feet."""
    H, C, N = r['hips'], r['chest'], r['neck']
    sh = r['upper_arm.R']
    n = 9
    for i in range(n):
        t = i / (n - 1)
        p = lerp(H + [0, .02, .03], N + [0, .0, .02], t) + [0, 0, .018 * np.sin(np.pi * t)]
        P.el('hips' if t < .2 else 'spine' if t < .45 else 'chest' if t < .9 else 'neck', p, np.array([.017, .017, .019]) * k, col, .008)
    P.rc('neck', N + [0, 0, .015], r['head'] + [0, .03, .01], .015 * k, .015 * k, col, .008)
    top, low = sh[1] - .01, lerp(H, C, .72)[1]
    for i in range(ribs):
        t = i / (ribs - 1)
        y = top + (low - top) * t
        ww = w * (.72 + .55 * np.sin(np.pi * (.18 + .60 * t)))
        dd = ww * .74
        for s in (-1, 1):
            pts = []
            for a in np.linspace(0, 1, 7):
                th = np.pi * (.06 + (.86 - .22 * max(t - .5, 0)) * a)
                pts.append([s * ww * np.sin(th), y - .035 * a - .010 * t, .022 + dd * np.cos(th) * 1.0 - .012, .0078 * k])
            P.chain('chest', pts, col, .004)
    P.rc('chest', (0, top - .015, -w * .72), (0, lerp([0, low, 0], [0, top, 0], .35)[1], -w * .80), .012 * k, .010 * k, col, .008)
    for S, s in SIDES:
        a, b, c = r['upper_arm.' + S], r['forearm.' + S], r['hand.' + S]
        P.rc('chest', (s * .012, top, -w * .60), a + [-s * .01, .012, -.005], .009 * k, .011 * k, col, .006)
        P.el('chest', (s * w * .62, top - .045, w * .70), np.array([.036, .052, .011]) * k, col, .008, (s * -20, 0, s * 12))
        for u, v, bn, ra, kn in ((a, b, 'upper_arm.', .0125, .021), (b, c, 'forearm.', .0095, .017)):
            P.rc(bn + S, u, v, ra * k, ra * k, col, .008).el(bn + S, u, np.array([kn, kn, kn]) * k, col, .008).el(bn + S, lerp(u, v, .97), np.array([kn, kn * .8, kn]) * k * .9, col, .008)
        P.rc('forearm.' + S, b + [s * .013, 0, .008], c + [-s * .010, 0, 0], .0070 * k, .0065 * k, col, .003)
        a, b, c = r['thigh.' + S], r['shin.' + S], r['foot.' + S]
        P.el('hips', H + [s * .055 * k, .004, .008], np.array([.050, .046, .026]) * k, col, .012, (s * 28, 0, s * 18))
        P.rc('hips', H + [s * .02, -.045, -.02], a, .012 * k, .016 * k, col, .010)
        for u, v, bn, ra, kn in ((a, b, 'thigh.', .0155, .026), (b, c, 'shin.', .0125, .022)):
            P.rc(bn + S, u, v, ra * k, ra * k * .9, col, .010).el(bn + S, u, np.array([kn, kn * .9, kn]) * k, col, .010).el(bn + S, lerp(u, v, .97), np.array([kn, kn * .8, kn]) * k * .92, col, .010)
        P.rc('shin.' + S, b + [s * .016, -.02, .010], c + [s * .012, .01, .006], .0065 * k, .0060 * k, col, .003)
        if hands:
            hand(P, r, S, .92 * k, col, 'fist')
        if feet:
            x, z = c[0], c[2]
            P.el('foot.' + S, (x, .035, z + .025), np.array([.022, .026, .032]) * k, col, .010)
            for i in range(4):
                u = (i - 1.5) * .017 * k
                P.rc('foot.' + S, (x + u * .5, .045, z - .01), (x + u, .020, z - .085 * k), .0085 * k, .0070 * k, col, .005).rc('foot.' + S, (x + u, .020, z - .085 * k), (x + u * 1.15, .012, z - .125 * k), .0075 * k, .005 * k, col, .003)
    return P
