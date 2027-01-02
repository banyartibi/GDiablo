"""The seven heroes in light, medium and heavy armour. Shapes, dress and stances after the original's sprites (the Bard has the
Rogue's and the Barbarian the Warrior's there; here they keep those stances in a dress of their own). The three tiers of a
class share one skeleton; the light one carries the animation tables. Weapons and shields are not part of the body: the
game puts the worn item's own model into the hand."""
import numpy as np

import hero_poses
import kit
from kit import SIDES, joints, lerp, over, skirt
from sculpt import Fig, Part, fbm, stain, step

FIGURES = {}
STEEL, IRON, DARK = (.66, .67, .70), (.40, .41, .44), (.23, .235, .26)
BRIGHT, GOLD = (.86, .87, .90), (.78, .60, .26)
MAIL = (.44, .44, .47)
LEG = ('hips', 'thigh.L', 'thigh.R', 'shin.L', 'shin.R')
TRUNK = ('hips', 'spine', 'chest')


def ab(y):
    return lambda p: y - p[..., 1]


def be(y):
    return lambda p: p[..., 1] - y


def both(*f):
    return lambda p: np.maximum.reduce([g(p) for g in f])


def along(r, a, b, t0, t1):
    """Keeps what lies between t0 and t1 on the way from joint a to joint b (past the ends too)."""
    A, d = r[a], r[b] - r[a]
    ln = np.linalg.norm(d)
    u = d / ln
    return lambda p: np.maximum(t0 * ln - (p - A) @ u, (p - A) @ u - t1 * ln)


def band(point, normal, half, side=0):
    """A strap: the slab round a plane."""
    o, n = np.array(point, float), np.array(normal, float)
    n /= np.linalg.norm(n)
    return lambda p: np.maximum(np.abs((p - o) @ n) - half, side * p[..., 2] - 9 * (side == 0))


def edged(trim, col, w=.012, lines=None):
    """Paint for a layer: a bright rim along its cut edge, darker joints at the given heights."""
    def paint(v, n, c, a):
        e = trim(v)
        m = step(-w * 1.25, -w * .8, e)[:, None]
        c = c * (1 - m) + np.array(col) * (.75 + .5 * fbm(v * 40)[:, None]) * m
        if lines:
            for y in lines:
                q = np.abs(v[:, 1:2] - y)
                c = np.where(q < .004, c * .35, np.where((v[:, 1:2] > y) & (q < .012), np.array(col), c))
        return c
    return paint


class Hero:
    def __init__(s, cls, tier, tris=12000, h=.0105, **jo):
        s.r, s.par = joints(**jo)
        s.F = Fig('hero_%s_%s' % (cls, tier), s.r, s.par, tris=tris, h=h)
        s.cls, s.tier = cls, tier
        s.F.grade = (.90, .88)
        s.flesh = Part('flesh', 'skin', rough=.60)
        s.sheath = []

    def layer(s, name, kind, col, thick, trim, bones=None, rough=.7, metal=0.0, folds=None, edge=None, lines=None, paint=None, base=None, res=1.0, occl=(), w=.012):
        if edge is not None:
            paint = edged(trim, edge, w, lines)
        P = over(base or s.flesh, name, kind, col, thick, trim, bones, rough, metal, None, res, folds, paint)
        s.F.bake(P, occl=occl)
        return P

    def head(s, size=1.0, face=None, hair=None, hair_col=(.15, .085, .05), beard=None, stubble=.4, skin=(.76, .52, .38), **kw):
        H = Part('head', 'skin', rough=.60, res=.62)
        H.rc('neck', s.r['neck'] + [0, -.03, .008], s.r['head'] + [0, .03, 0], s.neck, s.neck * .96, skin, .02)
        kit.head(H, s.r, size, skin, **kw)
        H.paint = face or kit.face_paint(s.r, size, hair_col, stubble)
        s.F.bake(H, soft=.004)
        if hair:
            s.F.bake(kit.hair(s.r, size, hair_col, hair), ao=True)
        if beard:
            B = Part('beard', 'leather', rough=.6, res=.7)
            kit.beard(B, s.r, size, hair_col, beard)
            B.paint = lambda v, n, c, a: np.array(hair_col) * (.5 + 1.1 * fbm(v * np.array([80, 14, 80.]))[:, None]) * a[:, None]
            s.F.bake(B)

    def hands(s, col, kind='skin', size=1.0, bare=True, rough=.55):
        for S, _ in SIDES:
            P = Part('hand', kind, rough=rough, res=.62)
            kit.hand(P, s.r, S, size, col)
            s.F.bake(P, soft=.004)

    def gloves(s, col, t=.35, thick=.010, size=1.08, kind='leather', rough=.5, metal=0.0, edge=None):
        s.hands(col, kind, size, rough=rough)
        for S, _ in SIDES:
            s.layer('glove', kind, col, thick, along(s.r, 'forearm.' + S, 'hand.' + S, t, 1.02), ('forearm.' + S,), rough, metal, edge=edge, res=.8)

    def boots(s, col, top=.42, thick=.013, kind='leather', rough=.5, metal=0.0, cuff=0.0, edge=None, sole=(.10, .06, .04), wd=.043, ln=.165, folds=None):
        for S, sg in SIDES:
            def cut(p, S=S):
                return np.maximum(p[..., 1] - top, -p[..., 1] + .02)
            P = over(s.flesh, 'boot', kind, col, thick, cut, ('shin.' + S, 'thigh.' + S), rough, metal, None, .8, folds or kit.folds(60, .0025), None)
            if edge is not None:
                P.paint = edged(cut, edge, .012)
            s.F.bake(P)
            Q = Part('shoe', kind, rough, metal, res=.7)
            kit.foot(Q, s.r, S, ln, wd, col)
            Q.cut = lambda p, d: np.maximum(d, .003 - p[..., 1])
            Q.paint = lambda v, n, c, a: np.where(v[:, 1:2] < .016, np.array(sole), c)
            s.F.bake(Q)
            if cuff:
                a = lerp(s.r['foot.' + S], s.r['shin.' + S], np.clip((top - s.r['foot.' + S][1]) / (s.r['shin.' + S][1] - s.r['foot.' + S][1]), 0, 1))
                b = 'shin.' + S if top < s.r['shin.' + S][1] + .02 else 'thigh.' + S
                C = Part('cuff', kind, rough, metal, res=.7).rc(b, [a[0], top + .012, a[2]], [a[0], top - .045, a[2]], cuff, cuff * .92, col, .01)
                C.cut = lambda p, d: np.maximum.reduce([np.abs(d) - .008, top - .042 + .012 * np.sin(p[..., 0] * 60) - p[..., 1], p[..., 1] - top - .012])
                s.F.bake(C)

    def pauldron(s, S, col, size=.095, plates=3, spikes=0, edge=BRIGHT, rough=.32, metal=.45, kind='metal', lift=0.0, lip=.010):
        sg = -1 if S == 'L' else 1
        a = s.r['upper_arm.' + S]
        o = a + [sg * .022, lift, .0]
        P = Part('pauldron', kind, rough, metal, res=.72).el('upper_arm.' + S, o, (size, size, size * 1.02), col, .01)
        lay = size * 1.35 / plates

        def cut(p, d):
            q = (p - o) @ np.array([sg * .55, -.83, 0])       # downwards along the arm
            saw = ((q + size) / lay) % 1.0
            return np.maximum.reduce([np.abs(d + .006 - lip * saw) - .006, q - size * .62, -(p[..., 0] * sg - a[0] * sg + .050) - .4 * (p[..., 1] - a[1])])
        P.cut = cut

        def paint(v, n, c, aa):
            q = ((v - o) @ np.array([sg * .55, -.83, 0]) + size) / lay
            e = step(.72, .90, q % 1.0)[:, None]
            if lip > .010:                # the shadow under the plate above
                c = c * (1 - .70 * step(.30, .02, q % 1.0)[:, None])
            return c * (1 - e) + np.array(edge) * (.7 + .5 * fbm(v * 40)[:, None]) * e
        P.paint = paint
        s.F.bake(P, ao=False)
        if spikes:
            K = Part('spikes', 'metal', .3, .45, res=.55)
            for i in range(spikes):
                z = (i - (spikes - 1) / 2) * .052
                b = o + [sg * size * .35, size * .80 - abs(z) * .5, z]
                K.rc('upper_arm.' + S, b, b + [sg * .045, .085, z * .35], .016, .002, BRIGHT, .004)
            s.F.bake(K, ao=False)
        return P

    def quiver(s, bone, at, rot, col=(.42, .12, .07)):
        P = Part('quiver', 'quiver', .6, res=.8)
        R = kit.euler(rot)
        a, b = np.array(at) + R @ [0, .17, 0], np.array(at) - R @ [0, .17, 0]
        P.rc(bone, a, b, .040, .032, col, .004).rc(bone, a, lerp(a, b, .06), .044, .044, (.60, .46, .24), .003)
        for i in range(5):
            q = R @ [.018 * np.cos(i * 1.3), .17, .018 * np.sin(i * 1.3)]
            P.rc(bone, np.array(at) + q, np.array(at) + q * 1.0 + R @ [0, .075, 0], .006, .009, (.72, .68, .60) if i % 2 else (.62, .18, .12), .001)
        s.F.bake(P, ao=False)

    def scabbard(s, a, b, col=(.48, .05, .05), r=.020):
        P = Part('scabbard', 'scabbard', .45, res=.7)
        s.sheath = [[round(float(x), 4) for x in q] for q in (a, b)]
        P.rc('hips', a, b, r * 1.1, r * .85, col, .003).rc('hips', a, lerp(a, b, .07), r * 1.35, r * 1.3, GOLD, .002).rc('hips', lerp(a, b, .93), b, r * 1.1, r * .8, GOLD, .002)
        s.F.bake(P, ao=False)

    def done(s, helmet=False):
        s.F.meta = {'scabbard': s.sheath, 'class': s.cls, 'tier': s.tier, 'need': hero_poses.NEED if s.tier == 'l' else [], 'helmet': helmet, 'hair': True}
        if s.tier == 'l':
            hero_poses.pose(s.F, s.cls)
        return s.F


def belt_studs(h, y, d, col):
    """A row of small studs on the belt's front, clear of the buckle in the middle (the Warlock's max-out, for all)."""
    xs = (-.105, -.070, -.035, .035, .070, .105)
    h.F.gems('hips', [(x, y, -(d + .004)) for x in xs], [[[.009, 0, 0], [0, .009, 0], [0, 0, .009]]] * 6, col, 0, .3, .8)


def hand_studs(h, col):
    """Studs over the knuckles: on a bare hand rings, on a glove its own rivets."""
    for S, s in SIDES:
        e0 = h.r['hand.' + S]
        h.F.gems('hand.' + S, [e0 + [dx, .025, -.055] for dx in (-.020, .020)], [[[.0075, 0, 0], [0, .0075, 0], [0, 0, .0075]]] * 2, col, 0, .35, .8)


def man(h, w=.130, d=.098, chest=.165, cd=.112, arm=.054, fore=.046, thigh=.086, calf=.058, muscle=.55, neck=.052, col=(.76, .52, .38)):
    h.neck = neck
    kit.trunk(h.flesh, h.r, w, d, chest, cd, col=col, muscle=muscle, neck=neck)
    kit.limbs(h.flesh, h.r, arm, fore, thigh, calf, col=col, muscle=muscle)
    h.flesh.cut = lambda p, x: x
    return h


def visor_helm(h, col, edge, size=1.0, crest=0.0, slit='T', kind='helm'):
    """A closed steel helmet over the head."""
    o = h.r['head'] + np.array([0, .105 * size, 0])
    P = Part('helmet', kind, .30, .45, res=.62)
    P.el('head', o + [0, .022, .008], (.104 * size, .112 * size, .118 * size), col, .02)
    P.rc('head', o + [0, -.02, -.012], o + [0, -.105 * size, -.018], .098 * size, .082 * size, col, .03)
    if crest:
        P.el('head', o + [0, .10, .02], (.012, .05 * crest, .11), edge, .008)

    def cut(p, d):
        q = p - o
        ax = np.abs(q[..., 0])
        front = q[..., 2] + .03
        eye = np.maximum(np.abs(q[..., 1] - .004) - .0085, ax - .060)
        slot = np.maximum(ax - .010, np.abs(q[..., 1] + .058) - .055)
        hole = np.maximum(np.minimum(eye, slot) if slit == 'T' else eye, front)
        groove = np.abs(ax - .001) - .002
        return np.maximum(d + .004 * (np.abs(d) < .02) * (groove < 0), -np.maximum(hole, -(d + .020)))

    def paint(v, n, c, a):
        q = v - o
        ax = np.abs(q[:, 0])
        rim = ((np.abs(q[:, 1] - .004) < .020) & (ax < .074) & (q[:, 2] < -.02)) | ((ax < .020) & (q[:, 1] < .01) & (q[:, 1] > -.115) & (q[:, 2] < -.02)) | (np.abs(q[:, 1] - .045) < .007)
        dark = ((np.abs(q[:, 1] - .004) < .0095) & (ax < .061) & (q[:, 2] < -.02)) | (((ax < .011) & (q[:, 1] < .0) & (q[:, 1] > -.108) & (q[:, 2] < -.02)) if slit == 'T' else False)
        c = np.where(rim[:, None], np.array(edge) * (.7 + .5 * fbm(v * 40)[:, None]), c)
        return np.where(dark[:, None], c * .12, c)
    P.cut, P.paint = cut, paint
    h.F.bake(P, ao=False)


# ---- the Warrior ----------------------------------------------------------------------------------------------------
WJ = dict(hip=.80, hw=.082, torso=.40, sh=.180, up=.218, fore=.212, spread=.40)
# Measured MPFB joints, in game cells. All three Blender files use this rest pose.
WX_REST = {'root': (0, 0, 0), 'hips': (0, .82425, -.00593), 'spine': (0, .90136, .02224), 'chest': (0, 1.13789, .04065),
           'neck': (0, 1.32091, -.0132), 'head': (0, 1.40556, -.04127),
           'upper_arm.L': (-.18161, 1.22885, -.0188), 'forearm.L': (-.32834, 1.06062, -.01688), 'hand.L': (-.44508, .9496, -.1816),
           'thigh.L': (-.09637, .81945, .00336), 'shin.L': (-.13392, .44534, -.027), 'foot.L': (-.1724, .0635, -.01661),
           'upper_arm.R': (.18161, 1.22885, -.0188), 'forearm.R': (.32834, 1.06062, -.01688), 'hand.R': (.44508, .9496, -.1816),
           'thigh.R': (.09637, .81945, .00336), 'shin.R': (.13392, .44534, -.027), 'foot.R': (.1724, .0635, -.01661),
           'grip.L': (-.4699, .91776, -.20027), 'grip.R': (.4699, .91776, -.20027), 'shield': (-.4699, .91776, -.20027)}
WX_PAR = {'root': None, 'hips': 'root', 'spine': 'hips', 'chest': 'spine', 'neck': 'chest', 'head': 'neck',
          'upper_arm.L': 'chest', 'forearm.L': 'upper_arm.L', 'hand.L': 'forearm.L',
          'thigh.L': 'hips', 'shin.L': 'thigh.L', 'foot.L': 'shin.L',
          'upper_arm.R': 'chest', 'forearm.R': 'upper_arm.R', 'hand.R': 'forearm.R',
          'thigh.R': 'hips', 'shin.R': 'thigh.R', 'foot.R': 'shin.R',
          'grip.L': 'hand.L', 'grip.R': 'hand.R', 'shield': 'hand.L'}


def warrior(tier):
    """Vigil • three fitted sets on the same anatomical rest pose."""
    from scipy.spatial.transform import Rotation
    from sculpt import PATTERN

    f = Fig('hero_warrior_' + tier, {k: np.array(v, float) for k, v in WX_REST.items()}, WX_PAR, tris=36000)
    f.blend('vigil_' + tier, keep=True)
    # the armour atlas patterns (pipeline contract §3): their UVs flip like the skin's, and sample the armour maps
    pbr_pids = {PATTERN[k] for k in ('metal', 'cloth', 'leather', 'mail', 'hair', 'plain', 'helm', 'quiver', 'scabbard')}
    for v, c, mt, uv in zip(f.V, f.C, f.M, f.U):
        if uv is not None and round(mt[0, 3] * 16) in pbr_pids:
            uv[:, 1] = 1 - uv[:, 1]  # Blender UV origin to Godot, armour atlas included
        if uv is None or round(mt[0, 3] * 16) != PATTERN['skin']:
            # Keep the baked contact shading while softening the default mottling.
            c[:] = np.sqrt(c * np.maximum(.001, c.mean(axis=0)))
            continue
        uv[:, 1] = 1 - uv[:, 1]  # Blender UV origin to Godot
        x, y, z = (v / .878).T
        a = np.abs(x)
        front = (z < -.085) & (a < .075)
        brow = np.exp(-((y - 1.654 + .006 * np.cos(a * 80)) / .0045)**2) * (a > .008) * (a < .052)
        beard = (y > 1.515) & (y < 1.554 + np.maximum(a - .021, 0) * 1.1)
        lip = (a < .024) & (y > 1.573 - a*.21) & (y < 1.585 - a*.2)
        c[:] = (1 - front * np.maximum.reduce([.82*brow, .44*beard, .54*lip]))[:, None]
    f.meta = {'class': 'warrior', 'tier': tier, 'helmet': False, 'hair': True,
              'scabbard': [[-.175, .83, -.03], [-.225, .42, .26]],
              'albedo': 'res://assets/figures/vigil_skin.png',
              # full-PBR armour atlas (scratch/pbr/pipeline/contract.md §1); no emissive content on the Warrior
              'pbr_albedo': 'res://assets/figures/vigil_armour_%s.png' % tier,
              'pbr_normal': 'res://assets/figures/vigil_armour_%s_normal.png' % tier,
              'pbr_roughness': 'res://assets/figures/vigil_armour_%s_rough.png' % tier,
              'need': hero_poses.NEED if tier == 'l' else []}
    if tier == 'l':
        hero_poses.pose(f, 'warrior')
        # Compensate for the lower chin of the anatomical head in upright poses.
        lift = Rotation.from_euler('x', 11, degrees=True)
        for key, table in f.anims.items():
            if key.startswith(('STAND|', 'WALK|')):
                for _, _, pose in table['keys']:
                    pose['head'] = (Rotation.from_quat(pose.get('head', [0, 0, 0, 1])) * lift).as_quat().round(5).tolist()
    return f


for _t in 'lmh':
    FIGURES['hero_warrior_' + _t] = (lambda t=_t: warrior(t))


def warlock(tier):
    """Ashen Cantor • the Blender figure (scratch/warlock/HANDOFF.md, scratch/warlock/pbr/HANDOFF.md): the Warrior's
    WX_REST/WX_PAR skeleton, full-PBR armour atlas plus emissive maps and a skin albedo. The sculpted predecessor
    is warlock_sculpt() below, superseded 2027-01-02."""
    from sculpt import PATTERN

    f = Fig('hero_warlock_' + tier, {k: np.array(v, float) for k, v in WX_REST.items()}, WX_PAR, tris=36000)
    f.blend('warlock_' + tier, keep=True)
    pbr_pids = {PATTERN[k] for k in ('metal', 'cloth', 'leather', 'mail', 'hair', 'plain', 'helm', 'quiver', 'scabbard')}
    for v, c, mt, uv in zip(f.V, f.C, f.M, f.U):
        pid = round(mt[0, 3] * 16)
        if uv is not None and pid != PATTERN['skin']:
            # as on the Warrior: quiet the baked mottling, the armour maps carry the detail
            c[:] = np.sqrt(c * np.maximum(.001, c.mean(axis=0)))
        if uv is not None and (pid == PATTERN['skin'] or pid in pbr_pids):
            ok = (uv[:, 0] >= 0) & (uv[:, 1] >= 0)   # the MPFB undergarment faces carry (-1, -1): never flipped, shader falls back
            uv[ok, 1] = 1 - uv[ok, 1]  # Blender UV origin to Godot, skin and armour atlas alike
        if uv is not None and pid == PATTERN['skin']:
            c[(uv[:, 0] >= 0) & (uv[:, 1] >= 0)] = 1.0  # identity where the albedo maps (Warrior convention); invalid faces keep paint for the fallback
    f.meta = {'class': 'warlock', 'tier': tier, 'helmet': True, 'hair': False,
              'albedo': 'res://assets/figures/warlock_skin.png',
              'skin_emissive': 'res://assets/figures/warlock_skin_emissive.png',
              'pbr_albedo': 'res://assets/figures/warlock_armour_%s.png' % tier,
              'pbr_normal': 'res://assets/figures/warlock_armour_%s_normal.png' % tier,
              'pbr_roughness': 'res://assets/figures/warlock_armour_%s_rough.png' % tier,
              'pbr_emissive': 'res://assets/figures/warlock_armour_%s_emissive.png' % tier,
              'need': hero_poses.NEED if tier == 'l' else []}
    if tier == 'l':
        hero_poses.pose(f, 'warlock')
    return f


# ---- the Barbarian: the Warrior's stances, a raider's dress -----------------------------------------------------------
def barbarian(tier):
    h = Hero('barbarian', tier, tris=36000, h={'l': .0064, 'm': .0074, 'h': .0052}[tier], **{k: v * 1.06 if k != 'spread' else v for k, v in dict(WJ, sh=.198, up=.222, fore=.214).items()})
    TAN, FUR, LEA, TROU, BOOT = (.72, .47, .33), (.36, .28, .20), (.30, .17, .10), (.27, .21, .15), (.25, .15, .09)
    man(h, .142, .108, .188, .128, .066, .056, .094, .064, .95, .062, TAN)
    r = h.r
    HAIR = (.36, .20, .08)

    def woad(v, n, c, a):
        x, y = np.abs(v[:, 0]), v[:, 1]
        m = ((np.abs(x - .055 - .35 * (y - 1.15)) < .012) & (y > .98) & (y < 1.24) & (v[:, 2] < .0)) | ((np.abs(x - .105 - .25 * (y - 1.15)) < .008) & (y > 1.0) & (y < 1.22) & (v[:, 2] < 0))
        return np.where(m[:, None], np.array([.12, .22, .42]) * (.6 + .7 * fbm(v * 50)[:, None]), c)
    h.head(1.04, hair='mane', hair_col=HAIR, beard=.07, skin=TAN, jaw=1.1, brow=1.3, stubble=.6, nose=1.08, age=.5, eye=(.14, .08, .05), lips=(.44, .20, .16), white=(.82, .78, .70))
    if tier != 'h':
        h.layer('torso', 'skin', TAN, .0, ab(.82), TRUNK + ('neck',), .5, paint=woad)
    for S, s in SIDES:
        h.layer('arm', 'skin', TAN, .0, along(r, 'upper_arm.' + S, 'forearm.' + S, -.8, 1.7), ('upper_arm.' + S, 'forearm.' + S), .5)
        M = Part('mantle', 'fur', .9, res=1.0)
        M.el('chest', r['upper_arm.' + S] * [.72, 1, 1] + [0, .055, .015], (.120, .062, .125), FUR, .04).el('upper_arm.' + S, r['upper_arm.' + S] + [s * .020, .012, .01], (.092, .078, .100), FUR, .04)
        M.cut = lambda p, d: d + .016 * (fbm(p * np.array([34, 12, 34.])) - .5)
        h.F.bake(M)
        h.layer('bracer', 'leather', LEA, .013, along(r, 'forearm.' + S, 'hand.' + S, .30, .92), ('forearm.' + S,), .5, edge=(.62, .50, .30) if tier != 'l' else None)
    h.hands(TAN, size=1.10)
    h.layer('trousers', 'cloth', TROU, .013, both(be(.92), ab(.34)), LEG, .9, folds=kit.folds(60, .005))
    K = skirt(r, 'kilt', 'leather' if tier == 'l' else 'mail', LEA if tier == 'l' else MAIL, .93, .60, .160, .205, .130, .170, rough=.7, fold=lambda p: .010 * np.abs(np.sin(np.arctan2(p[..., 0], -p[..., 2]) * 9)), metal=0 if tier == 'l' else .3)
    h.F.bake(K)
    h.F.bake(kit.belt(r, .915, .166, .134, (.20, .11, .07), .030, (.62, .52, .34)))
    belt_studs(h, .915, .134, (.62, .52, .34))
    hand_studs(h, (.62, .50, .30))
    h.boots(BOOT, .44, .018, folds=lambda p: .010 * (fbm(p * np.array([30, 10, 30.])) - .5) * step(.30, .42, p[..., 1]), cuff=0, wd=.048, ln=.175)
    for S, s in SIDES:
        a = lerp(r['foot.' + S], r['shin.' + S], .86)
        C = Part('furcuff', 'fur', .9, res=.9).el('shin.' + S, a, (.098, .052, .100), FUR, .02)
        C.cut = lambda p, d: d + .014 * (fbm(p * np.array([40, 14, 40.])) - .5)
        h.F.bake(C)
    if tier == 'm':
        h.layer('harness', 'leather', LEA, .012, both(lambda p: np.minimum(np.abs((p - [0, 1.06, 0]) @ np.array([.70, .71, 0])) - .026, np.abs((p - [0, 1.06, 0]) @ np.array([-.70, .71, 0])) - .026), ab(.90), be(1.30)), TRUNK, .5)
        h.pauldron('L', IRON, .112, 3, lift=.02)
        D = Part('disc', 'metal', .3, .45, res=.6).el('chest', (0, 1.06, -.145), (.045, .045, .014), STEEL, .004)
        h.F.bake(D)
    if tier == 'h':
        t = both(ab(.90), lambda p: p[..., 1] - 1.29 - .25 * np.abs(p[..., 0]), lambda p: np.abs(p[..., 0]) - .215)
        h.layer('breastplate', 'metal', IRON, .028, t, TRUNK, .32, .45, edge=BRIGHT, lines=(.99, 1.05))
        h.pauldron('L', IRON, .125, 3, spikes=2, lift=.02)
        h.pauldron('R', IRON, .125, 3, spikes=2, lift=.02)
        for S, s in SIDES:
            h.layer('greave', 'metal', IRON, .026, along(r, 'shin.' + S, 'foot.' + S, .22, .86), ('shin.' + S,), .32, .45, edge=BRIGHT)
        visor_helm(h, IRON, BRIGHT, 1.06, slit='open')
        o = r['head'] + np.array([0, .16, 0])
        HN = Part('horns', 'helm', .5, res=.6)
        kit.horns(HN, 'head', o + [.095, .0, .0], [(0, 0, 0), (.055, .012, 0), (.105, .055, -.01), (.120, .125, -.02)], (.80, .74, .58), .030)
        h.F.bake(HN)
    h.scabbard((-.185, .87, -.03), (-.235, .45, .27), LEA)
    h.quiver('chest', (.05, 1.14, .21), (0, 0, 24))
    return h.done(tier == 'h')


# ---- the Rogue ------------------------------------------------------------------------------------------------------
RJ = dict(hip=.835, hw=.072, torso=.355, sh=.142, up=.205, fore=.200, spread=.36, knee=.465, kw=.080, aw=.082, neck=.062)
FAIR = (.86, .62, .50)


def woman(h, col=FAIR, k=1.0):
    h.neck = .040
    r = h.r
    kit.trunk(h.flesh, r, .100 * k, .078 * k, .116 * k, .084 * k, col=col, muscle=.0, neck=.040, traps=.1)
    for S, s in SIDES:
        h.flesh.el('chest', (s * .050 * k, r['chest'][1] + .070, -.070 * k), np.array([.047, .046, .045]) * k, col, .018)
        h.flesh.el('hips', r['hips'] + [s * .060 * k, -.035, .035], np.array([.070, .085, .075]) * k, col, .035)
    kit.limbs(h.flesh, r, .037 * k, .033 * k, .070 * k, .046 * k, col=col, muscle=.35)
    h.flesh.cut = lambda p, x: x
    return h


def guard(h, S, col, size, edge=None, kind='leather', metal=0.0, wide=1.0, rise=.4):
    """The Rogue's winged shoulder guard: two plates that run out to a point, one over the other."""
    s = -1 if S == 'L' else 1
    a = h.r['upper_arm.' + S]
    P = Part('guard', kind, .45, metal, res=.62)
    tip = a + [s * size * 1.25 * wide, size * rise, .004]
    P.el('upper_arm.' + S, a + [s * size * .18, size * .22, 0], (size * .78, size * .50, size * .92), col, .01)
    P.rc('upper_arm.' + S, a + [s * size * .30, size * .26, 0], tip, size * .52, size * .06, col, .03)
    low = lambda p: a[1] - size * .10 + .30 * (p[..., 0] - a[0]) * s - p[..., 1] + .35 * np.abs(p[..., 2])
    P.cut = lambda p, d: np.maximum(np.abs(d + .005) - .006, low(p))
    rim = np.array(edge if edge is not None else np.array(col) * 1.4)
    P.paint = lambda v, n, c, q: np.where((low(v)[:, None] > -.013) | (np.abs(np.abs(v[:, 2:3]) - size * .34) < .004), rim * (.75 + .5 * fbm(v * 40)[:, None]), c)
    h.F.bake(P, ao=False)


def rogue(tier):
    h = woman(Hero('rogue', tier, tris=36000, h={'l': .0064, 'm': .0074, 'h': .0052}[tier], **RJ))
    r = h.r
    RED, BOOT, ORG, HAIR = (.50, .14, .06), (.52, .17, .08), (.78, .30, .10), (.48, .11, .06)
    h.head(.90, hair='tail', hair_col=HAIR, stubble=0, skin=FAIR, jaw=.88, nose=.86, brow=.8, eye=(.10, .18, .10), lips=(.70, .24, .20), white=(.88, .86, .80))
    bare = both(ab(.50), be(1.24))
    if tier == 'l':
        h.layer('skin', 'skin', FAIR, .0, bare, None, .55)
        h.layer('bodice', 'leather', RED, .012, lambda p: np.maximum.reduce([.850 + .05 * np.abs(p[..., 0]) / .1 - p[..., 1], p[..., 1] - 1.075 - .035 * np.cos(p[..., 0] * 40) + .06 * (p[..., 2] > .0)]), TRUNK, .5, edge=(.72, .30, .14), w=.008)
        h.layer('straps', 'leather', RED, .010, both(lambda p: np.abs(np.abs(p[..., 0]) - .070) - .012, ab(1.05), be(1.22)), TRUNK, .5)
        h.layer('briefs', 'leather', RED, .010, lambda p: np.maximum(.735 + 1.0 * np.maximum(np.abs(p[..., 0]) - .02, 0) - p[..., 1], p[..., 1] - .87), LEG, .5)
        for S, s in SIDES:
            guard(h, S, ORG, .070, (.95, .60, .30), rise=.55)
        h.gloves(BOOT, .05, .009, .92)
    elif tier == 'm':
        h.layer('skin', 'skin', FAIR, .0, both(ab(.50), be(.90)), None, .55)
        for S, s in SIDES:
            h.layer('arm', 'skin', FAIR, .0, along(r, 'upper_arm.' + S, 'forearm.' + S, .2, 1.5), ('upper_arm.' + S, 'forearm.' + S), .55)
            h.layer('mailarm', 'mail', MAIL, .010, both(along(r, 'upper_arm.' + S, 'forearm.' + S, -.8, .75), lambda p, s=s: .07 - s * p[..., 0]), ('chest', 'upper_arm.' + S), .45, .35)
            guard(h, S, STEEL, .066, GOLD, 'metal', .45, rise=.75)
        h.layer('mail', 'mail', MAIL, .013, lambda p: np.maximum(.79 + .5 * np.maximum(.06 - np.abs(p[..., 0]), 0) - p[..., 1], p[..., 1] - 1.235), TRUNK, .45, .35)
        h.layer('collar', 'metal', GOLD, .020, lambda p: np.maximum(1.150 + .55 * np.abs(p[..., 0]) - p[..., 1], p[..., 1] - 1.245), ('chest', 'neck'), .35, .45)
        h.layer('briefs', 'leather', RED, .012, lambda p: np.maximum(.735 + 1.0 * np.maximum(np.abs(p[..., 0]) - .02, 0) - p[..., 1], p[..., 1] - .87), LEG, .5)
        for S, s in SIDES:
            T = skirt(r, 'cloth', 'cloth', (.46, .06, .05), .86, .50, .125, .150, .105, .12, rough=.85, fold=kit.pleats(8, .008, .8, .5))
            q = T.cut
            T.cut = lambda p, d, s=s, q=q: np.maximum(q(p, d), .045 - s * p[..., 0] + .25 * np.maximum(-p[..., 2], 0))
            h.F.bake(T)
        h.F.bake(kit.belt(r, .868, .122, .102, (.20, .11, .08), .014, GOLD))
        h.gloves(BOOT, .05, .010, .92)
    else:
        BLK = (.30, .29, .28)
        h.layer('suit', 'mail', (.20, .20, .21), .008, both(ab(.44), be(1.25)), None, .45, .35)
        h.layer('plate', 'metal', BLK, .018, lambda p: np.maximum(.90 - p[..., 1], p[..., 1] - 1.215 - .2 * np.abs(p[..., 0])), TRUNK, .28, .45, edge=GOLD, lines=(.985,), w=.009)
        h.layer('waist', 'metal', (.74, .74, .76), .020, both(ab(.915), be(.975)), TRUNK, .28, .45)
        T = skirt(r, 'tassets', 'metal', BLK, .905, .72, .128, .160, .108, .135, rough=.3, metal=.45, fold=lambda p: .006 * np.sin(np.arctan2(p[..., 0], -p[..., 2]) * 8))
        T.paint = edged(lambda p: np.maximum(.72 - p[..., 1], p[..., 1] - .905), GOLD, .010, (.80,))
        h.F.bake(T)
        for S, s in SIDES:
            guard(h, S, BLK, .074, GOLD, 'metal', .45, 1.1, rise=1.0)
            h.layer('cuisse', 'metal', BLK, .016, both(along(r, 'thigh.' + S, 'shin.' + S, .22, .86), lambda p: p[..., 2] - .03), ('thigh.' + S,), .28, .45, edge=GOLD, w=.008)
        h.gloves(BLK, .05, .013, .98, 'metal', .3, .45, GOLD)
        o = r['head'] + np.array([0, .095, 0])
        P = Part('helmet', 'helm', .28, .45, res=.6).el('head', o + [0, .030, .012], (.088, .092, .102), BLK, .02).rc('head', o + [0, .0, .05], o + [0, -.085, .05], .070, .055, BLK, .03)
        P.cut = lambda p, d: np.maximum(d, np.minimum(np.minimum(.028 - (p[..., 1] - o[1]), -(p[..., 2] + .03)), 9) * 1.0)
        P.paint = lambda v, n, c, a: np.where((np.abs(v[:, 1:2] - o[1] - .036) < .011) & (v[:, 2:3] < .03), np.array(GOLD), c)
        for s in (-1, 1):
            for i in range(3):
                b = o + np.array([s * .080, .035 + .012 * i, .005 + .020 * i])
                P.rc('head', b, b + np.array([s * (.040 + .012 * i), .085 - .018 * i, .020 + .018 * i]), .013, .003, (.88, .74, .36), .004)
        h.F.bake(P, ao=False)
        PL = Part('plume', 'helm', .8, res=.8).chain('head', [[0, o[1] + .115, .02, .012], [0, o[1] + .14, .08, .030], [0, o[1] + .06, .145, .036], [0, o[1] - .09, .165, .020], [0, o[1] - .16, .150, .004]], (.70, .12, .06), .02)
        PL.cut = lambda p, d: d + .006 * np.sin(p[..., 0] * 160 + p[..., 1] * 20)
        h.F.bake(PL)
    belt_studs(h, .868, .102, GOLD)
    hand_studs(h, (.72, .58, .30))
    BT = BOOT if tier != 'h' else (.30, .29, .28)
    if tier == 'h':
        h.boots(BT, .50, .015, 'metal', .3, .45, edge=GOLD, sole=(.6, .6, .62), wd=.036, ln=.145)
    else:
        h.boots(BT, .565, .012, sole=(.60, .34, .26), wd=.035, ln=.145, edge=(.62, .26, .14))
    h.scabbard((-.125, .85, -.02), (-.180, .46, .24), (.30, .10, .06), .016)
    h.quiver('hips', (-.155, .72, .10), (0, -14, 14))
    return h.done(tier == 'h')


# ---- the Bard: the Rogue's stances, a duellist's dress ---------------------------------------------------------------
def bard(tier):
    h = woman(Hero('bard', tier, tris=36000, h={'l': .0064, 'm': .0074, 'h': .0052}[tier], **RJ))
    r = h.r
    WINE, GLD, HOSE, HAIR, BOOT = (.38, .07, .13), (.74, .54, .20), (.17, .14, .16), (.62, .40, .16), (.26, .15, .09)
    h.head(.90, hair='long', hair_col=HAIR, stubble=0, skin=FAIR, jaw=.88, nose=.86, brow=.75, eye=(.12, .12, .20), lips=(.70, .24, .22), white=(.88, .86, .80))
    h.layer('hose', 'cloth', HOSE, .006, both(be(.90), ab(.34)), LEG, .7)
    slash = lambda v, n, c, a: np.where((np.abs(((np.arctan2(v[:, 0:1], -v[:, 2:3]) * 4.0) % 1.0) - .5) < .10) & (v[:, 1:2] > .94) & (v[:, 1:2] < 1.16), np.array(GLD) * (.7 + .5 * fbm(v * 40)[:, None]), c)
    h.layer('doublet', 'cloth', WINE, .014, lambda p: np.maximum(.86 - p[..., 1], p[..., 1] - 1.225), TRUNK, .8, paint=slash)
    R = Part('ruff', 'cloth', .9, res=.7).el('neck', r['neck'] + [0, .012, .0], (.074, .020, .078), (.80, .75, .64), .01)
    R.cut = lambda p, d: d + .006 * np.sin(np.arctan2(p[..., 0], p[..., 2]) * 16)
    h.F.bake(R)
    T = skirt(r, 'peplum', 'cloth', WINE, .885, .70, .118, .172, .100, .150, rough=.8, open_front=.05, fold=kit.pleats(9, .010, .88, .7))
    T.paint = lambda v, n, c, a: np.where(v[:, 1:2] < .716, np.array(GLD), c)
    h.F.bake(T)
    for S, s in SIDES:
        P = Part('puff', 'cloth', .8, res=.85).el('upper_arm.' + S, lerp(r['upper_arm.' + S], r['forearm.' + S], .22), (.072, .080, .074), WINE, .02)
        P.cut = lambda p, d: d + .005 * np.sin(np.arctan2(p[..., 0] - s * .17, p[..., 2]) * 9)
        P.paint = lambda v, n, c, a, s=s: np.where(np.abs(((np.arctan2(v[:, 0:1] - s * .17, v[:, 2:3]) * 1.4) % 1.0) - .5) < .13, np.array(GLD), c)
        h.F.bake(P)
        h.layer('sleeve', 'cloth', WINE, .009, along(r, 'upper_arm.' + S, 'forearm.' + S, .45, 1.7), ('upper_arm.' + S, 'forearm.' + S), .8, folds=kit.folds(90, .004))
    h.gloves(BOOT, .35, .010, .92)
    h.boots(BOOT, .47, .013, cuff=.074, wd=.036, ln=.145)
    h.F.bake(kit.belt(r, .880, .120, .100, (.20, .11, .07), .013, GLD))
    belt_studs(h, .880, .100, GLD)
    hand_studs(h, GLD)
    if tier == 'm':
        h.layer('mail', 'mail', MAIL, .018, lambda p: np.maximum.reduce([.99 - p[..., 1], p[..., 1] - 1.205]), TRUNK, .45, .35)
        for S, s in SIDES:
            h.layer('greave', 'leather', (.40, .24, .13), .021, both(along(r, 'shin.' + S, 'foot.' + S, .06, .84), lambda p: p[..., 2] - .02), ('shin.' + S,), .5, edge=GLD, w=.008)
            guard(h, S, (.40, .24, .13), .076, GLD)
    if tier == 'h':
        h.layer('plate', 'metal', STEEL, .022, lambda p: np.maximum(.93 - p[..., 1], p[..., 1] - 1.205 - .2 * np.abs(p[..., 0])), TRUNK, .28, .45, edge=GLD, w=.009)
        for S, s in SIDES:
            guard(h, S, STEEL, .092, GLD, 'metal', .45, 1.1)
            h.layer('cuisse', 'metal', STEEL, .016, both(along(r, 'thigh.' + S, 'shin.' + S, .25, .86), lambda p: p[..., 2] - .03), ('thigh.' + S,), .28, .45, edge=GLD, w=.008)
            h.layer('greave', 'metal', STEEL, .021, both(along(r, 'shin.' + S, 'foot.' + S, .04, .86), lambda p: p[..., 2] - .03), ('shin.' + S,), .28, .45, edge=GLD, w=.008)
            h.layer('vambrace', 'metal', STEEL, .018, along(r, 'forearm.' + S, 'hand.' + S, .15, .9), ('forearm.' + S,), .28, .45, edge=GLD, w=.008)
    o = r['head'] + np.array([0, .100, 0])
    if tier == 'h':
        P = Part('helmet', 'helm', .28, .45, res=.6).el('head', o + [0, .034, .010], (.090, .094, .104), STEEL, .02).rc('head', o + [0, .01, .055], o + [0, -.06, .075], .072, .060, STEEL, .03)
        P.cut = lambda p, d: np.maximum(d, np.minimum(.028 - (p[..., 1] - o[1]), -(p[..., 2] + .03)))
        P.paint = lambda v, n, c, a: np.where((np.abs(v[:, 1:2] - o[1] - .034) < .008), np.array(GLD), c)
        h.F.bake(P, ao=False)
    else:
        P = Part('hat', 'helm', .85, res=.7).el('head', o + [0, .070, .018], (.088, .058, .095), WINE, .02)
        P.el('head', o + [.0, .052, .010], (.205, .010, .195), WINE, .012, (0, 6, 10))
        P.paint = lambda v, n, c, a: np.where((np.abs(v[:, 1:2] - o[1] - .068) < .010) & (np.hypot(v[:, 0:1], v[:, 2:3]) < .115), np.array(GLD), c)
        h.F.bake(P)
    PL = Part('plume', 'helm', .8, res=.75).chain('head', [[-.080, o[1] + .080, -.02, .008], [-.115, o[1] + .150, .06, .020], [-.110, o[1] + .150, .15, .026], [-.080, o[1] + .080, .24, .016], [-.060, o[1] + .02, .28, .003]], (.90, .78, .46), .015)
    PL.cut = lambda p, d: d + .005 * np.sin(p[..., 2] * 150)
    h.F.bake(PL)
    h.scabbard((-.125, .85, -.02), (-.180, .46, .24), (.20, .11, .08), .015)
    h.quiver('hips', (-.155, .72, .10), (0, -14, 14), (.28, .16, .09))
    return h.done(True)


# ---- the Sorcerer ---------------------------------------------------------------------------------------------------
SJ = dict(hip=.82, hw=.074, torso=.385, sh=.160, up=.215, fore=.212, spread=.36, knee=.455, kw=.086, aw=.090)
DARKSKIN = (.36, .20, .13)


def sorcerer(tier):
    h = man(Hero('sorcerer', tier, tris=36000, h={'l': .0064, 'm': .0074, 'h': .0052}[tier], **SJ), .112, .086, .138, .094, .044, .037, .072, .047, .35, .046, DARKSKIN)
    r = h.r
    RED, GREY, SHOE, BLK = (.82, .07, .05), (.62, .62, .62), (.48, .06, .06), (.17, .165, .165)
    BOOT = (.46, .19, .09)
    h.head(.97, hair='short', hair_col=(.30, .30, .31), beard=None, stubble=.1, skin=DARKSKIN, jaw=.92, nose=1.06, brow=1.35, age=.9, eye=(.48, .30, .07), white=(.80, .78, .70), lips=(.30, .13, .11))
    coat, legs, legkind = {'l': (RED, GREY, 'cloth'), 'm': (BLK, MAIL, 'mail'), 'h': (RED, MAIL, 'mail')}[tier]
    h.layer('legs', legkind, legs, .010, both(be(.90), ab(.12 if tier == 'l' else .3)), LEG, .8, .3 if legkind == 'mail' else 0, folds=kit.folds(60, .004) if tier == 'l' else None)
    v_neck = lambda p: np.where(p[..., 2] < 0, .055 * step(.98, 1.20, p[..., 1]) - np.abs(p[..., 0]), -1.0)
    body = lambda p: np.maximum.reduce([.86 - p[..., 1], p[..., 1] - 1.245, v_neck(p)])
    h.layer('skin', 'skin', DARKSKIN, .0, both(ab(.95), be(1.25)), ('chest', 'spine', 'neck'), .5)
    chest = coat if tier != 'h' else (.16, .13, .13)
    h.layer('robe', 'cloth', chest, .018, body, TRUNK, .8, folds=kit.folds(34, .005, 10), edge=GOLD if tier != 'l' else None, w=.009)
    arm = {'l': RED, 'm': BLK, 'h': RED}[tier]
    for S, s in SIDES:
        a, b = r['upper_arm.' + S], r['forearm.' + S]
        P = Part('sleeve', 'cloth', .8, res=.9).rc('upper_arm.' + S, lerp(a, b, -.08), lerp(a, b, .55), .064, .078, arm, .03).rc('upper_arm.' + S, lerp(a, b, .55), lerp(a, b, 1.08), .078, .086, arm, .03)
        ax = (b - a) / np.linalg.norm(b - a)
        P.cut = lambda p, d, a=a, ax=ax: np.maximum(np.maximum(d + .006 * np.sin((p - a) @ ax * 60 + p[..., 2] * 30), -(d + .012) * ((p - a) @ ax > .10) - 9 * ((p - a) @ ax <= .10)), (p - a) @ ax - .222)
        h.F.bake(P)
        h.layer('fore', 'skin', DARKSKIN, .0, along(r, 'forearm.' + S, 'hand.' + S, -.25, 1.05), ('forearm.' + S,), .5)
        if tier != 'l':
            C = Part('cap', 'metal', .35, .4, res=.7).el('upper_arm.' + S, a + [s * .030, .020, 0], (.100, .040, .078), GOLD if tier == 'm' else (.55, .46, .30), .01, (0, 0, s * 14))
            C.rc('upper_arm.' + S, a + [s * .09, .040, 0], a + [s * .150, .062, .01], .026, .004, GOLD, .015)
            h.F.bake(C, ao=False)
            h.layer('bracer', 'leather', (.16, .12, .10) if tier == 'h' else (.42, .20, .10), .010, along(r, 'forearm.' + S, 'hand.' + S, .30, .95), ('forearm.' + S,), .5, edge=GOLD, w=.007)
    h.hands(DARKSKIN if tier != 'h' else (.13, .12, .12), 'skin' if tier != 'h' else 'leather', .95)
    # the long coat, open in front
    T = skirt(r, 'coat', 'cloth', coat, .90, .10, .132, .205, .108, .190, z=.01, z1=.055, thick=.012, open_front=.115, rough=.85, fold=kit.pleats(10, .016, .86, .15))
    q = T.cut
    T.cut = lambda p, d: np.maximum(q(p, d), .035 + .10 * step(.85, .35, p[..., 1]) * 0 - 9 * (p[..., 2] > -.01) - np.abs(p[..., 0]) + .055 * step(.88, .4, p[..., 1]))
    if tier != 'l':
        T.paint = lambda v, n, c, a: np.where(v[:, 1:2] < .135, np.array(GOLD) * (.7 + .5 * fbm(v * 40)[:, None]), c)
    h.F.bake(T)
    yoke = lambda p: np.where(p[..., 2] < 0, np.abs(np.abs(p[..., 0]) - .010 - .055 * step(.98, 1.20, p[..., 1])) - .020, 1.228 - p[..., 1])      # along the open front and round the neck
    h.layer('collar', 'metal' if tier != 'l' else 'cloth', GOLD, .025, lambda p: np.maximum.reduce([yoke(p), 1.00 - p[..., 1], p[..., 1] - 1.255]), ('chest', 'neck'), .45, .3)
    if tier == 'h':
        h.layer('plate', 'metal', (.24, .22, .22), .023, lambda p: np.maximum.reduce([.95 - p[..., 1], p[..., 1] - 1.19, np.where(p[..., 2] < 0, .032 - np.abs(p[..., 0]), -1), np.abs(p[..., 0]) - .15]), ('chest', 'spine'), .35, .45, edge=GOLD, w=.008)
    B = kit.belt(r, .892, .140, .114, GOLD if tier != 'h' else (.30, .05, .05), .026, (.30, .12, .06), thick=.014)
    h.F.bake(B)
    belt_studs(h, .892, .114, GOLD)
    hand_studs(h, GOLD)
    for x in (-.03, .035):
        Q = Part('sash', 'cloth', .8, res=.8).rc('hips', (x, .88, -.118), (x * 1.2, .72 - abs(x), -.128), .022, .018, (.12, .10, .10), .01)
        h.F.bake(Q)
    if tier == 'l':
        h.boots(SHOE, .16, .010, sole=(.2, .04, .04), wd=.040, ln=.160)
    else:
        h.boots(BOOT, .40, .013, wd=.040, ln=.160, cuff=.070)
    if tier != 'l':
        o = r['head'] + np.array([0, .102, 0])
        P = Part('cap', 'helm', .35, .4, res=.6).el('head', o + [0, .040, .012], (.088, .080, .098), (.42, .42, .44), .02)
        P.cut = lambda p, d: np.maximum(d, .034 - (p[..., 1] - o[1]) - .09 * (p[..., 2] > .03))
        P.paint = lambda v, n, c, a: np.where(np.abs(v[:, 1:2] - o[1] - .042) < .007, np.array(GOLD), c)
        h.F.bake(P, ao=False)
    h.scabbard((-.145, .85, -.02), (-.200, .46, .26), (.12, .08, .08), .017)
    h.quiver('chest', (.05, 1.06, .175), (0, 0, 24))
    return h.done(tier != 'l')


# ---- the Monk -------------------------------------------------------------------------------------------------------
MJ = dict(hip=.80, hw=.080, torso=.385, sh=.170, up=.212, fore=.206, spread=.42, aw=.100)
UMBER = (.50, .205, .165)


def monk(tier):
    h = man(Hero('monk', tier, tris=36000, h={'l': .0064, 'm': .0074, 'h': .0052}[tier], **MJ), .118, .092, .158, .106, .055, .045, .080, .052, .85, .052, UMBER)
    r = h.r
    BLUE, CREAM, GREY = (.29, .34, .60), (.78, .68, .42), (.42, .43, .45)
    h.head(.98, hair=None, stubble=0, skin=UMBER, brow=1.2, jaw=1.02, nose=1.02, age=.8, eye=(.18, .12, .08), white=(.84, .80, .72), lips=(.42, .15, .12))
    o = r['head'] + np.array([0, .103, 0])
    Q = Part('topknot', 'hair', .5, res=.7).chain('head', [[0, o[1] + .095, .045, .022], [0, o[1] + .105, .085, .026], [0, o[1] + .03, .120, .024], [0, o[1] - .07, .125, .014], [0, o[1] - .13, .115, .003]], (.045, .04, .045), .015)
    h.F.bake(Q)
    if tier != 'h':
        h.layer('torso', 'skin', UMBER, .0, both(ab(.80), be(1.27)), TRUNK + ('neck',), .5)
    for S, s in SIDES:
        h.layer('arm', 'skin', UMBER, .0, along(r, 'upper_arm.' + S, 'forearm.' + S, -.8, 2.1), ('upper_arm.' + S, 'forearm.' + S), .5)
        h.layer('calf', 'skin', UMBER, .0, both(be(.40), ab(.05)), ('shin.' + S, 'foot.' + S), .5)
    # baggy trousers
    P = Part('trousers', 'cloth', .9, res=1.0).el('hips', r['hips'] + [0, .0, .01], (.140, .10, .125), BLUE, .03)
    for S, s in SIDES:
        P.rc('thigh.' + S, r['thigh.' + S] + [0, .0, .0], r['shin.' + S] + [s * .012, .02, 0], .100, .098, BLUE, .03).rc('shin.' + S, r['shin.' + S] + [s * .012, .02, 0], lerp(r['shin.' + S], r['foot.' + S], .50), .098, .070, BLUE, .03)
    P.cut = lambda p, d: np.maximum.reduce([d + .009 * np.sin(np.arctan2(np.abs(p[..., 0]) - .10, p[..., 2]) * 9 + 3 * np.sin(p[..., 1] * 9)) * step(.86, .6, p[..., 1]), .262 - p[..., 1], p[..., 1] - .885])
    h.F.bake(P)
    h.F.bake(kit.belt(r, .872, .140, .118, CREAM, .024, None, thick=.014))
    belt_studs(h, .872, .118, (.62, .52, .34))
    hand_studs(h, (.72, .58, .30))
    for x, y in ((-.030, .60), (.012, .54)):
        h.F.bake(Part('sash', 'cloth', .9, res=.8).rc('hips', (x, .865, -.122), (x * 1.5, y, -.150), .018, .020, CREAM, .008))
    if tier == 'l':
        h.hands(UMBER)
    else:
        h.hands(UMBER) if tier == 'm' else h.hands((.50, .51, .54), 'metal', 1.04, rough=.35)
        for S, s in SIDES:
            h.layer('wrap', 'cloth' if tier == 'm' else 'metal', CREAM if tier == 'm' else (.50, .51, .54), .010, along(r, 'forearm.' + S, 'hand.' + S, .12, .96), ('forearm.' + S,), .9 if tier == 'm' else .32, 0 if tier == 'm' else .45, folds=kit.folds(150, .003, 30) if tier == 'm' else None)
    if tier == 'm':
        h.layer('mantle', 'leather', GREY, .016, lambda p: np.maximum.reduce([np.where(p[..., 2] < 0, .055 + .75 * (p[..., 1] - 1.02) - np.abs(p[..., 0]), 1.02 + .9 * (.10 - np.abs(p[..., 0])) * (np.abs(p[..., 0]) < .1) - p[..., 1]), 1.02 - p[..., 1], p[..., 1] - 1.245, np.abs(p[..., 0]) - .20]), TRUNK + ('upper_arm.R', 'upper_arm.L'), .5, edge=(.68, .66, .60), w=.010)
    if tier == 'h':
        for S, s in SIDES:
            h.layer('sleeve', 'cloth', BLUE, .013, along(r, 'upper_arm.' + S, 'forearm.' + S, -.5, 1.05), ('chest', 'upper_arm.' + S, 'forearm.' + S), .9, folds=kit.folds(80, .005))
        h.layer('breastplate', 'metal', (.60, .61, .64), .022, lambda p: np.maximum.reduce([.87 - p[..., 1], p[..., 1] - 1.235 - .1 * np.abs(p[..., 0]), np.abs(p[..., 0]) - .172]), TRUNK, .30, .45, edge=BRIGHT, w=.009)
        T = skirt(r, 'mailskirt', 'mail', MAIL, .87, .56, .142, .165, .122, .150, rough=.45, metal=.35, fold=lambda p: p[..., 0] * 0)
        q = T.cut
        T.cut = lambda p, d: np.maximum(q(p, d), np.abs(p[..., 0]) - .085 - 9 * (p[..., 2] > .05) * 0)
        h.F.bake(T)
        C = Part('cap', 'helm', .32, .45, res=.6).el('head', o + [0, .040, .010], (.090, .080, .100), (.52, .53, .56), .02)
        C.cut = lambda p, d: np.maximum(d, .040 - (p[..., 1] - o[1]) - .06 * (p[..., 2] > .02))
        h.F.bake(C, ao=False)
    for S, s in SIDES:
        F = Part('sandal', 'leather', .7, res=.75)
        kit.foot(F, r, S, .165, .044, CREAM if tier != 'l' else UMBER, 'toes')
        F.paint = lambda v, n, c, a: np.where((v[:, 1:2] < .020) | (np.abs(((v[:, 2:3] * 16) % 1) - .5) < .16), np.array(CREAM) * (.6 + .6 * fbm(v * 40)[:, None]), c)
        F.cut = lambda p, d: np.maximum(d, .003 - p[..., 1])
        h.F.bake(F)
        if tier != 'l':
            h.layer('gaiter', 'cloth', CREAM, .010, both(along(r, 'shin.' + S, 'foot.' + S, .3, 1.1)), ('shin.' + S,), .9, folds=kit.folds(150, .003, 30))
    h.scabbard((-.150, .84, -.02), (-.210, .45, .26), (.40, .32, .16), .019)
    h.quiver('hips', (-.170, .70, .10), (0, -14, 14), (.44, .12, .10))
    return h.done(tier == 'h')


# ---- the Warlock: a hooded pact maker. Three costumes, tied together by blood red cloth and the glowing cuts on his bare forearms -----------
LJ = dict(hip=.81, hw=.079, torso=.39, sh=.178, up=.218, fore=.216, spread=.40, knee=.452, kw=.092, aw=.096, nz=-.022)
ASHEN, BLOOD, EMBER = (.70, .585, .53), (.45, .030, .028), (1.0, .27, .06)
PITCH, TAN_HIDE, SOOT, WORN = (.125, .095, .085), (.25, .135, .085), (.225, .215, .23), (.58, .56, .56)
BONE = (.78, .71, .56)
# strokes in a glyph's box (-1..1): signs of this project's own
GLYPHS = (((-.7, 0, 0, 1), (0, 1, .7, 0), (.7, 0, 0, -1), (0, -1, -.7, 0), (0, .35, 0, -.35)),
          ((0, -1, 0, .5), (-.8, 1, 0, .3), (0, .3, .8, 1), (-.5, -.5, .5, -.5)),
          ((-.7, .8, .7, .8), (-.7, .3, 0, -1), (0, -1, .7, .3), (.7, .3, -.7, .3)),
          ((-.6, 1, .5, .5), (.5, .5, .5, -.5), (.5, -.5, -.6, -1), (-.7, 0, .1, 0)))


def signs(r, S):
    """The strokes of the signs on a forearm, as lines near its skin: three rows of three round it, the first one outward."""
    a, b = r['forearm.' + S], r['hand.' + S]
    s = -1 if S == 'L' else 1
    u = (b - a) / np.linalg.norm(b - a)
    out = np.array([s, 0, 0.]) - u * (s * u[0])
    out /= np.linalg.norm(out)
    side = np.cross(u, out)
    lines = []
    for k in range(3):
        for j in range(3):
            for x0, y0, x1, y1 in GLYPHS[(j + 2 * k) % len(GLYPHS)]:
                ln = []
                for x, y in ((x0, y0), ((x0 + x1) / 2, (y0 + y1) / 2), (x1, y1)):
                    th = k * 2.094 + .3 + x * .50
                    ln.append(a + u * (.050 + .056 * j - y * .023) + (out * np.cos(th) + side * np.sin(th)) * .052)
                lines.append(ln)
    return lines


def sign(at, i, size, z=(0, 0, -.02)):
    """Sign i standing upright on something in front of the point `at`."""
    return [[np.array(at) + [x * size, y * size, 0] + np.array(z) for x, y in ((x0, y0), (x1, y1))] for x0, y0, x1, y1 in GLYPHS[i % len(GLYPHS)]]


def ring(at, rad, n=12, z=(0, 0, -.02)):
    return [[np.array(at) + [rad * np.cos(t), rad * np.sin(t), 0] + np.array(z) for t in np.linspace(0, 2 * np.pi, n + 1)]]


def scarred(P, lines, reach=.013, col=(.24, .035, .035)):
    """Paints burnt skin round the lines."""
    from scipy.spatial import cKDTree
    q = np.concatenate([np.linspace(np.array(a, float), np.array(b, float), 6) for ln in lines for a, b in zip(ln, ln[1:])])
    was = P.paint

    def paint(v, n, c, a):
        c = was(v, n, c, a) if was else c
        m = step(reach, reach * .45, cKDTree(q).query(v)[0])[:, None] * .85
        return c * (1 - m) + np.array(col) * m
    P.paint = paint
    return P


def cowl_hood(h, col, lining, rim, size=1.0, rough=.85):
    """The deep hood: its own pattern (sculpt.PATTERN 'hood'), so that a worn helm takes its place."""
    r, k = h.r, size
    o = r['head'] + np.array([0, .105, 0])
    P = Part('hood', 'hood', rough, res=.66)
    P.el('head', o + [0, .030 * k, .024], np.array([.112, .118, .124]) * k, col, .02)
    P.el('head', o + [0, .074 * k, -.046], np.array([.078, .056, .080]) * k, col, .035)
    P.rc('head', o + [0, .110 * k, .070], o + [0, .070 * k, .172], .050 * k, .014, col, .045)
    P.rc('neck', o + [0, -.03, .036], r['neck'] + [0, -.012, .030], .104 * k, .110, col, .04)
    for s in (-1, 1):
        P.rc('head', o + [s * .076 * k, .0, -.030], r['neck'] + [s * .058, .018, -.062], .034, .040, col, .03)

    def arch(p):
        """Below 0 inside the opening for the face: pointed at the top, narrow at the chin."""
        x, y = np.abs(p[..., 0]), p[..., 1] - o[1]
        up = np.clip((y + .015) / (.100 * k), 0, 1.4) ** 1.7
        low = np.clip((-.015 - y) / .125, 0, 1.4) ** 2.2
        return x - .070 * k * (1 - up) * (1 - .55 * low)

    def cut(p, d):
        q = p - o
        d = d + .0075 * np.sin(q[..., 1] * 58 + 9 * np.abs(q[..., 0]) + 5 * q[..., 2]) * step(.07, -.06, q[..., 1]) + .0045 * np.sin(np.arctan2(q[..., 0], q[..., 1] + .1) * 11)
        shell = np.maximum(d, -(d + .017))
        hole = np.maximum(arch(p), q[..., 2] + .012)
        return np.maximum(shell, -hole)
    P.cut = cut

    def paint(v, n, c, a):
        q = v - o
        inside = ((n * (q - [0, .01, .02])).sum(1) < -.01)[:, None]
        c = np.where(inside, np.array(lining) * (.30 + .5 * fbm(v * 30)[:, None]), c)
        e = step(.016, .009, np.abs(arch(v)))[:, None] * (q[:, 2:3] < -.02) * ~inside
        return c * (1 - e) + np.array(rim) * (.6 + .7 * fbm(v * 46)[:, None]) * e
    P.paint = paint
    h.F.bake(P)


def mantle(h, col, drop=.060, point=.055, rim=None, ragged=.030, wide=1.0, kind='cloth', back=.03):
    """The hood's collar over the shoulders, pointed on the breast; it stays when a helm is worn."""
    r = h.r
    top = r['upper_arm.R'][1]
    P = Part('mantle', kind, .85, res=.85)
    P.el('chest', (0, top - .012, .012), (.200 * wide, .092, .142), col, .03).el('neck', r['neck'] + [0, .012, .008], (.098, .062, .100), col, .04)
    for S, s in SIDES:
        P.el('upper_arm.' + S, r['upper_arm.' + S] + [s * .012, .006, .004], (.090 * wide, .084, .100), col, .04)

    def edge(p):
        x = np.abs(p[..., 0])
        f = p[..., 2] < 0
        low = top - drop - np.where(f, point, back) * np.clip(1 - x / .13, 0, 1) - .012 * step(.14, .24, x)
        return low + ragged * (fbm(p * np.array([26, 3, 26.]) + 5) - .5) - p[..., 1]

    def cut(p, d):
        d = d + .0060 * np.sin(p[..., 1] * 74 + 12 * np.abs(p[..., 0]) + 2.2 * np.sin(p[..., 0] * 15 + p[..., 2] * 10))
        hole = .070 - np.hypot(p[..., 0], p[..., 2] - .004) - 9 * (p[..., 1] < top + .03)
        return np.maximum.reduce([d, -(d + .020) - 9 * (p[..., 1] > top - .035), edge(p), hole])
    P.cut = cut
    if rim is not None:
        P.paint = lambda v, n, c, a: np.where(edge(v)[:, None] > -.016, np.array(rim) * (.6 + .7 * fbm(v * 46)[:, None]), c)
    h.F.bake(P)


def links(h, bones, pts, col=(.62, .60, .60), size=.0145):
    """A chain along the points, every second link turned; bones: one, or one for each stretch of it."""
    pts = np.array(pts, float)
    ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    n = max(int(ln[-1] / (size * 1.45)), 2)
    at, axes, bs = [], [], []
    for i in range(n):
        t = (i + .5) / n * ln[-1]
        c, e, g = (np.array([np.interp(np.clip(x, 0, ln[-1]), ln, pts[:, a]) for a in range(3)]) for x in (t, t + .01, t - .01))
        d = (e - g) / max(np.linalg.norm(e - g), 1e-6)
        x = np.cross(d, [.3, .2, 1.0])
        x /= np.linalg.norm(x)
        y = np.cross(d, x)
        x, y = (x, y) if i % 2 else (y, x)
        at.append(c)
        axes.append([d * size, x * size * .68, y * size * .30])
        bs.append(bones[min(int(i / n * len(bones)), len(bones) - 1)] if isinstance(bones, list) else bones)
    h.F.gems(bs, at, axes, col, 0, .32, .45)


def round_hips(way, w, d, top, hem, out=.022):
    """Points on a skirt's outside: way = (degrees from the front to the right, height); w, d = its (upper, lower) half axes."""
    pts = []
    for g, y in way:
        t = (top - y) / (top - hem)
        pts.append(((w[0] + (w[1] - w[0]) * t + out) * np.sin(np.radians(g)), y, -(d[0] + (d[1] - d[0]) * t + out) * np.cos(np.radians(g))))
    return pts


def trophy(P, bone, at, size, col=BONE, glow=None):
    """A small skull on a belt or a shoulder."""
    return kit.skull(P, {bone: np.array(at, float) - [0, .095 * size, 0]}, size, col, glow=glow, bone=bone)


def cloak(h, col, lining, top_w, hem_w, hem, ragged=.10, x0=0.0, back=.150):
    """A cloak down the back, in tatters at the hem: the shoulders carry it, lower down it follows the hips and the legs."""
    r = h.r
    top = r['upper_arm.R'][1] + .015
    rows, cols = 13, 15
    rag = np.random.default_rng(11)
    tear = rag.uniform(0, 1, cols) * ragged
    G = np.zeros((cols, rows, 3))
    for i in range(cols):
        u = i / (cols - 1) * 2 - 1
        for j in range(rows):
            t = j / (rows - 1)
            w = top_w + (hem_w - top_w) * step(.12, .85, t)
            y = top + (hem + tear[i] - top) * t
            z = .138 + (back - .10) * np.clip(t * 3.2, 0, 1) + .070 * t - .085 * u * u * (1 - .35 * t) + (.006 + .022 * t) * np.sin(u * 11 + 1)
            G[i, j] = (x0 + u * w, y - .03 * u * u * (1 - t), z)

    def bone_of(i, j):
        t = j / (rows - 1)
        u = i / (cols - 1)
        if t < .20:
            return {'chest': 1.0}
        if t < .42:
            m = (t - .20) / .22
            return {'chest': 1 - m, 'hips': m}
        m = min((t - .42) / .40, 1) * .62
        return {'hips': 1 - m, 'thigh.L': m * (1 - u), 'thigh.R': m * u}

    def paint(v, n, c, a):
        low = step(.75, hem, v[:, 1:2])
        c = c * (1 - .45 * low) * (.72 + .5 * fbm(v * np.array([30, 5, 30.]))[:, None])
        return np.where(n[:, 2:3] < 0, np.array(lining) * (.5 + .6 * fbm(v * 20)[:, None]), c)
    h.F.sheet(bone_of, G, .012, col, .85, 'cloth', None, paint)


def panels(h, col, hem, half, top=.905, w=(.142, .205), d=(.116, .175), ragged=.09, rim=None, sides=False, name='tabard'):
    """Long strips of cloth before and behind the legs (or, with sides, all but those)."""
    T = skirt(h.r, name, 'cloth', col, top, hem, w[0], w[1], d[0], d[1], z=.004, thick=.012, rough=.85, ragged=ragged, fold=kit.pleats(9, .012, top, hem))
    q = T.cut

    def way(p):
        e = np.abs(p[..., 0]) - half * (1 + .35 * step(top, hem, p[..., 1]))
        return -e if sides else e
    T.cut = lambda p, dd: np.maximum(q(p, dd), way(p))

    def paint(v, n, c, a):
        c = c * (1 - .42 * step(.62, hem, v[:, 1:2]))
        return c if rim is None else np.where(way(v)[:, None] > -.013, np.array(rim) * (.6 + .7 * fbm(v * 46)[:, None]), c)
    T.paint = paint
    h.F.bake(T)


def capped(col, size):
    """A tight cap on the skull and down the nape: seen under a helm that is open above."""
    def make(face, o):
        def paint(v, n, c, a):
            c = face(v, n, c, a)
            p = (v - o) / size
            m = step(-.004, .004, np.maximum(p[:, 1] - .062, np.minimum(p[:, 2] + .030, p[:, 1] + .200)))[:, None]
            return c * (1 - m) + np.array(col) * (.5 + .9 * fbm(v * 34)[:, None]) * m
        return paint
    return make


def warlock_sculpt(tier):
    # The sculpted Warlock, superseded by the Blender warlock() above (2027-01-02); kept as the record of the design.
    # AAA budget (item 65): three times the triangles on a finer grid; since 2027-01-01 every hero class has it.
    # The heavy tier is the SDF tyrant, refined in its own system (the Blender trial read worse: boxes, not sculpt).
    h = man(Hero('warlock', tier, tris=36000, h={'l': .0064, 'm': .0074, 'h': .0052}[tier], **LJ), .126, .096, .160, .110, .053, .046, .082, .055, .82, .052, ASHEN)
    r = h.r
    top = r['upper_arm.R'][1]
    # the face: gaunt, eyes like coals
    cap = capped((.15, .03, .028) if tier != 'm' else PITCH, .98)(kit.face_paint(r, .98, (.10, .08, .08), .35), r['head'] + np.array([0, .105 * .98, 0]))
    h.head(.98, face=cap, hair=None, beard=None, stubble=.5, hair_col=(.10, .08, .08), skin=ASHEN, jaw=.88, nose=1.12, brow=1.7, age=1.2, eye=(.30, .05, .02), lips=(.36, .18, .17), white=(.42, .16, .10))
    o = r['head'] + np.array([0, .105 * .98, 0])
    h.F.gems('head', [o + [s * .0315, .0025, -.0885] for s in (-1, 1)], [[[.0165, s * .0032, .003], [-.001, .0075, 0], [0, 0, .007]] for s in (-1, 1)], EMBER, 1.4, .3, 0, 'plain')
    h.F.gems('head', [o + [0, .058, -.078], o + [-.012, .048, -.078], o + [.012, .048, -.078]],
               [[[.0045, 0, 0], [0, .028, 0], [0, 0, .0045]], [[-.0125, -.025, 0], [.0036, .0018, 0], [0, 0, .004]],
                [[.0125, -.025, 0], [-.0036, .0018, 0], [0, 0, .004]]], EMBER, 1.2, .5, 0, 'plain')
    G = Part('goatee', 'leather', .6, res=.6).rc('head', o + [0, -.096, -.080], o + [0, -.165, -.090], .016, .004, (.09, .07, .07), .01)
    h.F.bake(G)
    # bare forearms with the cuts, the same in every armour
    for S, s in SIDES:
        P = over(h.flesh, 'arm', 'skin', ASHEN, .0, along(r, 'upper_arm.' + S, 'forearm.' + S, -.3 if tier == 'l' else .45, 2.08), ('upper_arm.' + S, 'forearm.' + S), .5, res=.60)
        ln = signs(r, S)
        h.F.bake(scarred(P, ln))
        h.F.strokes(P, ln, .0115, EMBER, .55)
    h.hands(ASHEN, size=1.02)
    {'l': _hexer, 'm': _binder, 'h': _tyrant}[tier](h, r, top)
    h.scabbard((-.170, .87, -.02), (-.225, .46, .27), PITCH, .021)
    return h.done(False)


def _legs(h, r, trousers, boot, wraps, top=.43):
    h.layer('trousers', 'leather', trousers, .010, both(be(.92), ab(.32)), LEG, .75, folds=kit.folds(58, .0045))
    h.boots(boot, top, .014, wd=.045, ln=.172, sole=(.06, .045, .04), folds=lambda p: .005 * np.sin(p[..., 1] * 95 + p[..., 0] * 22))
    for S, s in SIDES:
        a, b = r['shin.' + S], r['foot.' + S]
        W = Part('straps', 'leather', .55, res=.62)
        for t in wraps:
            c = lerp(a, b, t)
            W.el('shin.' + S, c, (.074 - .012 * t, .011, .076 - .012 * t), TAN_HIDE, .001, (0, 8 * (1 if t < .5 else -1), s * 7))
        h.F.bake(W, ao=False)


def _hexer(h, r, top):
    """Light: a jerkin open over the brand on his breast, one torn cape, long strips of red cloth."""
    T = over(h.flesh, 'torso', 'skin', ASHEN, .0, both(ab(.84), be(1.25)), TRUNK + ('neck',), .5, res=.72)
    mark = ring((0, 1.012, -.10), .034) + sign((0, 1.012, -.10), 1, .021)
    h.F.bake(scarred(T, [[np.array(q) + [0, 0, -.012] for q in ln] for ln in mark], .020))
    h.F.strokes(T, mark, .0105, EMBER, .7)
    slit = lambda p: np.where(p[..., 2] < 0, .026 + .036 * step(.90, 1.02, p[..., 1]) - np.abs(p[..., 0]), -1.0)
    body = lambda p: np.maximum.reduce([.845 - p[..., 1], p[..., 1] - 1.235, slit(p)])
    h.layer('jerkin', 'leather', PITCH, .017, body, TRUNK, .55, folds=kit.folds(40, .003, 12), edge=TAN_HIDE, w=.011)
    L = Part('lacing', 'leather', .6, res=.5)
    for y in (.922, .946):
        for s in (-1, 1):
            L.rc('spine', (-s * .034, y, -.122), (s * .034, y + .026, -.122), .0048, .0048, TAN_HIDE, .001)
    h.F.bake(L, ao=False)
    _legs(h, r, (.17, .125, .105), PITCH, (.18, .36, .54, .72))
    panels(h, BLOOD, .16, .074, ragged=.08, rim=(.20, .02, .02))
    K = skirt(r, 'hipskirt', 'leather', PITCH, .91, .66, .146, .176, .120, .150, rough=.6, ragged=.07, fold=kit.pleats(8, .008, .90, .66))
    q = K.cut
    K.cut = lambda p, d: np.maximum(q(p, d), .070 - np.abs(p[..., 0]))
    h.F.bake(K)
    h.F.bake(kit.belt(r, .905, .156, .128, TAN_HIDE, .024, None))
    B = Part('buckle', 'bone', .5, res=.45)
    h.F.bake(trophy(B, 'hips', (0, .900, -.132), .52), ao=True)
    # what he works with: a bound book on the right hip, a chain on the left
    K = Part('book', 'leather', .6, res=.6).bx('hips', (.178, .800, -.030), (.022, .062, .048), (.34, .05, .04), .004, (0, 6, 10), .006).bx('hips', (.180, .800, -.034), (.017, .054, .047), (.74, .66, .50), .002, (0, 6, 10), .002)
    K.rc('hips', (.160, .905, -.030), (.176, .862, -.030), .007, .007, TAN_HIDE, .003)
    h.F.bake(K)
    V = Part('vial', 'metal', .25, .6, res=.5).el('hips', (-.185, .795, -.025), (.018, .026, .018), (.15, .30, .95), .004)
    V.rc('hips', (-.185, .825, -.025), (-.185, .855, -.025), .007, .007, (.60, .58, .55), .002)
    V.rc('hips', (-.170, .900, -.025), (-.183, .830, -.025), .006, .006, TAN_HIDE, .002)
    h.F.bake(V)
    SC = Part('scroll', 'leather', .6, res=.5).rc('hips', (-.168, .865, -.055), (-.148, .755, -.045), .012, .012, (.74, .66, .50), .003)
    h.F.bake(SC)
    PO = Part('pouch', 'leather', .6, res=.5).bx('hips', (.150, .875, .105), (.035, .045, .025), TAN_HIDE, .004, (0, 0, 0), .006)
    h.F.bake(PO)
    links(h, 'hips', round_hips(((-22, .888), (-34, .822), (-52, .792), (-72, .818), (-92, .888)), (.146, .176), (.120, .150), .91, .66))
    for S, s in SIDES:
        h.layer('cuff', 'leather', PITCH, .012, along(r, 'forearm.' + S, 'hand.' + S, .82, 1.04), ('forearm.' + S,), .5, edge=TAN_HIDE, w=.008, res=.7)
        e0, e1 = r['forearm.' + S], r['hand.' + S]
        h.F.gems('forearm.' + S, [lerp(e0, e1, t) + [s * .058, 0, -.005] for t in (.86, .92, .98)], [[[.006, 0, 0], [0, .006, 0], [0, 0, .006]]] * 3, (.70, .66, .58), 0, .5, 0, 'bone')
    band_ = lambda t0, t1: along(r, 'upper_arm.R', 'forearm.R', t0, t1)
    h.layer('armband', 'leather', TAN_HIDE, .010, band_(.52, .66), ('upper_arm.R',), .5, res=.7)
    h.layer('armband', 'leather', TAN_HIDE, .010, along(r, 'upper_arm.L', 'forearm.L', .52, .66), ('upper_arm.L',), .5, res=.7)
    for S, s in SIDES:
        e0 = r['hand.' + S]
        h.F.gems('hand.' + S, [e0 + [dx, .025, -.055] for dx in (-.020, .020)], [[[.008, 0, 0], [0, .008, 0], [0, 0, .008]]] * 2, (.72, .58, .30), 0, .35, .8, 'metal')
    # a torn cape over the left shoulder only
    M = Part('halfcape', 'cloth', .85, res=.85)
    a = r['upper_arm.L']
    M.el('chest', a + [.045, .010, .010], (.115, .070, .130), BLOOD, .03).el('upper_arm.L', a + [-.022, -.030, .010], (.092, .110, .108), BLOOD, .04).rc('upper_arm.L', a + [-.03, -.05, .03], lerp(a, r['forearm.L'], .98) + [-.012, 0, .020], .092, .102, BLOOD, .03)
    M.cut = lambda p, d: np.maximum.reduce([np.maximum(d + .0065 * np.sin(np.arctan2(p[..., 0] - a[0], p[..., 2]) * 9 + p[..., 1] * 8), -(d + .016)), a[1] - .185 + .075 * (fbm(p * np.array([24, 3, 24.])) - .5) - p[..., 1], p[..., 0] - .02])
    M.paint = lambda v, n, c, aa: c * (1 - .40 * step(a[1] - .08, a[1] - .19, v[:, 1:2]))
    h.F.bake(M)
    mantle(h, BLOOD, .030, .050, rim=(.20, .02, .02), wide=.88)
    cowl_hood(h, BLOOD, (.10, .012, .012), (.20, .02, .02))


def _binder(h, r, top):
    """Medium: mail and shoulder plates over a red coat, and the chain he binds with round his arm."""
    COAT, HIDE = (.38, .028, .026), (.155, .115, .10)
    h.layer('mail', 'mail', (.34, .335, .355), .014, both(ab(.80), be(1.24)), TRUNK, .42, .35)
    for S, s in SIDES:
        h.layer('sleeve', 'mail', (.34, .335, .355), .013, along(r, 'upper_arm.' + S, 'forearm.' + S, -.5, .92), ('chest', 'upper_arm.' + S), .42, .35, edge=WORN, w=.009)
    # a laced corselet of dark hide with iron bands
    h.layer('corselet', 'leather', HIDE, .026, lambda p: np.maximum.reduce([.86 - p[..., 1], p[..., 1] - 1.100]), TRUNK, .5, edge=(.40, .38, .385), lines=(.930, .985, 1.040), w=.008)
    h.layer('baldric', 'leather', TAN_HIDE, .032, both(lambda p: np.abs((p - [0, 1.06, 0]) @ np.array([.62, .78, 0])) - .020, ab(.90), be(1.21)), TRUNK, .5)
    D = Part('seal', 'metal', .30, .45, res=.5).el('chest', (.012, 1.066, -.162), (.049, .049, .014), WORN, .003)
    D.paint = lambda v, n, c, a: np.where(np.hypot(v[:, 0:1] - .012, v[:, 1:2] - 1.066) < .039, c * .35, c)
    h.F.bake(D, ao=False)
    h.F.strokes(D, sign((.012, 1.066, -.174), 0, .031, (0, 0, 0)), .0115, EMBER, .8, lift=.004)
    _legs(h, r, (.15, .115, .10), (.14, .10, .085), (.30, .62), top=.40)
    # the coat's skirts, open in front, and strips of hide with iron ends on top
    T = skirt(r, 'coat', 'cloth', COAT, .90, .13, .156, .262, .134, .246, z=.006, z1=.030, thick=.013, open_front=.10, rough=.85, ragged=.07, fold=kit.pleats(10, .017, .86, .15))
    T.paint = lambda v, n, c, a: c * (1 - .42 * step(.60, .14, v[:, 1:2]))
    h.F.bake(T)
    K = skirt(r, 'lames', 'leather', HIDE, .905, .62, .172, .234, .148, .208, rough=.55, fold=lambda p: p[..., 0] * 0, thick=.013)
    q = K.cut
    gap = lambda p: np.abs((np.arctan2(p[..., 0], -p[..., 2]) * 6 / np.pi) % 1 - .5) * .095          # from the middle between two strips
    K.cut = lambda p, d: np.maximum(q(p, d), .0055 + .16 * np.clip(.655 - p[..., 1], 0, 1) - gap(p))
    K.paint = lambda v, n, c, a: np.where(v[:, 1:2] < .652, np.array((.40, .38, .385)) * (.6 + .6 * fbm(v * 46)[:, None]), c)
    h.F.bake(K)
    h.F.bake(kit.belt(r, .900, .166, .138, TAN_HIDE, .026, None, thick=.014))
    B = Part('buckle', 'bone', .5, res=.45)
    h.F.bake(trophy(B, 'hips', (0, .896, -.146), .54))
    h.F.gems('hips', [(x, .900, -.155) for x in (-.145, -.10, -.05, .05, .10, .145)], [[[.010, 0, 0], [0, .010, 0], [0, 0, .010]]] * 6, WORN, 0, .3, .45, 'metal')
    # knees of iron
    for S, s in SIDES:
        c = r['shin.' + S]
        N = Part('knee', 'metal', .32, .45, res=.62).el('shin.' + S, c + [0, .008, -.040], (.050, .056, .028), IRON, .004)
        h.F.bake(N, ao=False)
        h.F.gems('shin.' + S, [c + [0, .008, -.070]], [[[.009, 0, 0], [0, .009, 0], [0, 0, .009]]], EMBER, .8, .5, 0, 'plain')
        f = r['foot.' + S]
        h.F.horn('foot.' + S, [[*(f + [0, .020, .085]), .016], [*(f + [0, .035, .120]), .010], [*(f + [0, .050, .150]), .001]], IRON, WORN, 6, 5, .30, .45, 'metal', 0)
        W = h.layer('wrist', 'metal', IRON, .013, along(r, 'forearm.' + S, 'hand.' + S, .84, 1.04), ('forearm.' + S,), .35, .4, edge=WORN, w=.008, res=.7)
        a, b = r['forearm.' + S], r['hand.' + S]
        h.F.strokes(W, [[lerp(a, b, t) + [s * .059, .026, -.008], lerp(a, b, t) + [s * .059, -.026, -.008]] for t in (.86, .95)], .010, EMBER, .8)
    # the binding chain round the right forearm, its end hanging
    a, b = r['forearm.R'], r['hand.R']
    u = (b - a) / np.linalg.norm(b - a)
    e1 = np.cross(u, [0, 0, 1.0])
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(u, e1)
    pts = [lerp(a, b, -.02 + .34 * t) + (e1 * np.cos(t * 18.8) + e2 * np.sin(t * 18.8)) * (.070 - .006 * t) for t in np.linspace(0, 1, 44)]
    links(h, 'forearm.R', pts, size=.0185)
    a, b = r['forearm.L'], r['hand.L']
    u = (b - a) / np.linalg.norm(b - a)
    e1 = np.cross(u, [0, 0, 1.0])
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(u, e1)
    pts = [lerp(a, b, -.02 + .34 * t) + (e1 * np.cos(t * 18.8) + e2 * np.sin(t * 18.8)) * (.070 - .006 * t) for t in np.linspace(0, 1, 44)]
    links(h, 'forearm.L', pts, size=.0185)
    hang = lambda way: round_hips(way, (.172, .234), (.148, .208), .905, .62)
    links(h, 'hips', hang(((18, .890), (30, .820), (48, .785), (70, .812), (92, .890))))
    links(h, ['hips', 'thigh.R'], hang(((50, .775), (52, .630))))
    mantle(h, (.13, .10, .095), .032, .034, rim=TAN_HIDE, kind='leather', ragged=.018)
    h.pauldron('L', IRON, .128, 3, edge=WORN, lift=.024, lip=.020)
    h.pauldron('R', IRON, .114, 3, edge=WORN, lift=.020, lip=.018)
    p0 = r['upper_arm.L']
    for z, ln in ((-.058, .085), (.0, .120), (.058, .085)):
        b = p0 + [-.078, .118 - abs(z) * .7, z]
        h.F.horn('upper_arm.L', [[*b, .021], [*(b + np.array([-.40, .45, z * 3]) * ln), .014], [*(b + np.array([-.55, 1.0, z * 5]) * ln), .001]], IRON, (.80, .79, .80), 6, 5, .30, .45, 'metal', 0)
    cowl_hood(h, (.135, .105, .10), (.42, .03, .028), BLOOD, rough=.7)


def _tyrant(h, r, top):
    """Heavy: blackened plate ribbed like a breast of bone with coals behind it, horned shoulders, a cloak in tatters."""
    EDGE = (.52, .49, .48)
    h.layer('mail', 'mail', (.27, .265, .285), .012, both(ab(.78), be(1.24)), TRUNK, .45, .35)
    t = lambda p: np.maximum.reduce([.875 - p[..., 1] - .03 * np.clip(1 - np.abs(p[..., 0]) / .08, 0, 1) * (p[..., 2] < 0), p[..., 1] - 1.235, np.abs(p[..., 0]) - .200])
    P = over(h.flesh, 'breastplate', 'metal', SOOT, .030, t, TRUNK, .34, .45, res=.80)
    P.paint = edged(t, EDGE, .014)

    coals = [[(0, 1.128, -.16), (0, 1.03, -.17), (0, .930, -.17)]]
    for y in (.955, 1.005, 1.055, 1.105):
        coals += [[(s * .012, y, -.17), (s * .055, y + .013, -.16), (s * .100, y + .030, -.12)] for s in (-1, 1)]
    h.F.bake(scarred(P, coals, .022, (.07, .03, .03)))
    h.F.strokes(P, coals, .015, EMBER, .8, lift=.004, taper=.25)
    R = Part('ribs', 'metal', .32, .45, res=.55)
    for i, y in enumerate((.930, .980, 1.030, 1.080, 1.130)):
        w = (.092, .108, .120, .126, .120)[i]
        for s in (-1, 1):
            pts = [[s * (.022 + (w - .022) * u), y + .30 * w * u, -(.150 - .010 * abs(i - 2) - .066 * u ** 2.2), .0125 * (1 - .45 * u)] for u in np.linspace(0, 1, 5)]
            R.chain('chest' if i > 1 else 'spine', pts, (.30, .29, .305), .004)
    R.paint = lambda v, n, c, a: c * (1.05 + 1.1 * np.clip(-n[:, 2:3], 0, 1) * np.clip(n[:, 1:2] + .4, 0, 1))
    h.F.bake(R)
    for S, s in SIDES:
        h.layer('sleeve', 'mail', (.27, .265, .285), .012, along(r, 'upper_arm.' + S, 'forearm.' + S, -.5, .86), ('chest', 'upper_arm.' + S), .45, .35)
        e = r['forearm.' + S]
        N = Part('couter', 'metal', .32, .45, res=.62).el('forearm.' + S, e + [s * .012, .004, .022], (.062, .060, .058), SOOT, .006)
        N.cut = lambda p, d, e=e, s=s: np.maximum(d, -.010 - (p[..., 2] - e[2]) - .9 * s * (p[..., 0] - e[0]))
        h.F.bake(N, ao=False)
        h.F.horn('forearm.' + S, [[*(e + [s * .022, .006, .070]), .020], [*(e + [s * .040, .024, .108]), .013], [*(e + [s * .048, .060, .142]), .001]], SOOT, EDGE, 6, 5, .34, .45, 'metal', 0)
        V = h.layer('vambrace', 'metal', SOOT, .016, along(r, 'forearm.' + S, 'hand.' + S, .80, 1.05), ('forearm.' + S,), .34, .45, edge=EDGE, w=.009, res=.7)
        a, b = r['forearm.' + S], r['hand.' + S]   # his cuts burn through the steel too
        h.F.strokes(V, [[lerp(a, b, t) + [s * .062, .028, -.008], lerp(a, b, t) + [s * .062, -.028, -.008]] for t in (.82, .94)], .011, EMBER, .8)
        CU = h.layer('cuisse', 'metal', SOOT, .020, both(lambda p, S=S: p[..., 1] - .74, ab(.50), lambda p: p[..., 2] - .02), ('thigh.' + S,), .34, .45, edge=EDGE, w=.010, res=.85)
        h.F.strokes(CU, [[(s * .085, .70, -.095), (s * .085, .58, -.090)]], .011, EMBER, .7)
    h.layer('trousers', 'leather', (.13, .10, .09), .010, both(be(.92), ab(.32)), LEG, .75, folds=kit.folds(58, .004))
    h.boots(SOOT, .44, .018, 'metal', .34, .45, sole=(.05, .045, .045), wd=.049, ln=.182, edge=EDGE)
    for S, s in SIDES:
        c = r['shin.' + S]
        N = Part('knee', 'metal', .32, .45, res=.6).el('shin.' + S, c + [0, .012, -.054], (.060, .070, .040), SOOT, .004)
        h.F.bake(N, ao=False)
        h.F.horn('shin.' + S, [[*(c + [0, .010, -.086]), .020], [*(c + [0, .030, -.116]), .013], [*(c + [0, .072, -.140]), .001]], SOOT, EDGE, 6, 5, .34, .45, 'metal', 0)
        a, b = r['shin.' + S], r['foot.' + S]
        W = Part('straps', 'leather', .55, res=.62)
        for t in (.30, .62):
            cc = lerp(a, b, t)
            W.el('shin.' + S, cc, (.074 - .012 * t, .011, .076 - .012 * t), TAN_HIDE, .001, (0, 8 * (1 if t < .5 else -1), s * 7))
        h.F.bake(W, ao=False)
    # plates over the hips, red cloth between them, a cloak behind
    panels(h, BLOOD, .15, .070, ragged=.08, rim=(.18, .02, .02))
    for j in range(3):
        y, wide = .896 - .064 * j, .013 * j
        Q = skirt(r, 'fauld', 'metal', SOOT, y, y - .088, .164 + wide, .188 + wide, .140 + wide, .162 + wide, thick=.012, rough=.34, metal=.45, fold=lambda p: p[..., 0] * 0, res=.9)
        q = Q.cut
        Q.cut = lambda p, d, q=q, y=y: np.maximum(q(p, d + .010 * np.clip(np.abs(p[..., 0]) / .19, 0, 1) ** 3), .064 + .10 * (.896 - p[..., 1]) - np.abs(p[..., 0]))
        Q.paint = lambda v, n, c, a, y=y: np.where((v[:, 1:2] < y - .076) | (np.abs(v[:, 0:1]) < .074 + .10 * (.896 - v[:, 1:2])), np.array(EDGE) * (.6 + .6 * fbm(v * 46)[:, None]), c)
        h.F.bake(Q)
        h.F.strokes(Q, [[(s * .10, y - .03, -.165), (s * .10, y - .065, -.160)] for s in (-1, 1)], .010, EMBER, .7)
    K = Part('book', 'leather', .6, res=.6).bx('hips', (.182, .790, -.030), (.022, .062, .048), (.22, .03, .028), .004, (0, 6, 10), .006).bx('hips', (.184, .790, -.034), (.017, .054, .047), (.60, .52, .38), .002, (0, 6, 10), .002)
    K.rc('hips', (.164, .895, -.030), (.180, .852, -.030), .007, .007, TAN_HIDE, .003)
    h.F.bake(K)
    SK = Part('skull', 'bone', .5, res=.5)
    h.F.bake(trophy(SK, 'hips', (-.175, .845, -.09), .34), ao=True)
    links(h, 'hips', round_hips(((-18, .890), (-30, .820), (-48, .785), (-70, .812), (-92, .888)), (.172, .234), (.148, .208), .905, .62))
    links(h, 'hips', round_hips(((18, .890), (30, .820), (48, .785), (70, .812), (92, .890)), (.172, .234), (.148, .208), .905, .62))
    h.F.bake(kit.belt(r, .905, .172, .148, TAN_HIDE, .026, None, thick=.014))
    B = Part('buckle', 'bone', .5, res=.45)
    h.F.bake(trophy(B, 'hips', (0, .900, -.158), .60))
    cloak(h, BLOOD, (.17, .016, .015), .150, .320, .08, .20)
    mantle(h, BLOOD, .024, .020, rim=None, wide=.90, back=.07)
    # the collar plate and the shoulders
    C = Part('gorget', 'metal', .32, .45, res=.7).el('neck', r['neck'] + [0, .004, .004], (.112, .050, .112), SOOT, .01)
    C.cut = lambda p, d: np.maximum.reduce([np.abs(d) - .009, r['neck'][1] - .040 - p[..., 1], p[..., 1] - r['neck'][1] - .026, p[..., 2] - .035])
    C.paint = lambda v, n, c, a: np.where(v[:, 1:2] > r['neck'][1] + .014, np.array(EDGE) * (.6 + .6 * fbm(v * 46)[:, None]), c)
    h.F.bake(C)
    for S, s in SIDES:
        P = h.pauldron(S, SOOT, .146, 3, edge=EDGE, lift=.030, lip=.024)
        # his sign burning on the plate, outward and up
        z = np.array([s * .62, .52, -.58])
        x = np.cross([0, 1, 0], z)
        x /= np.linalg.norm(x)
        y = np.cross(z, x) / np.linalg.norm(z)
        o = r['upper_arm.' + S] + [s * .022, .030, 0] + z / np.linalg.norm(z) * .150
        h.F.strokes(P, [[o + x * a * .046 + y * b * .046 for a, b in ((x0, y0), (x1, y1))] for x0, y0, x1, y1 in GLYPHS[3]], .015, EMBER, .7)
        # horns of bone out of the shoulder blades: they stand still when he lifts his arms
        b = np.array([s * .120, top - .03, .120])
        h.F.horn('chest', [[*(b + np.array([s * x, y, z])), q] for x, y, z, q in ((0, 0, -.03, .046), (.052, .085, .030, .046), (.108, .180, .048, .039), (.145, .285, .022, .027), (.130, .375, -.045, .014), (.085, .435, -.110, .001))], (.20, .165, .13), (.80, .73, .58), sides=8, rings=14)
    cowl_hood(h, BLOOD, (.10, .012, .012), (.18, .02, .02), 1.02)


for _c, _fn in (('barbarian', barbarian), ('rogue', rogue), ('bard', bard), ('sorcerer', sorcerer), ('monk', monk), ('warlock', warlock)):
    for _t in 'lmh':
        FIGURES['hero_%s_%s' % (_c, _t)] = (lambda f=_fn, t=_t: f(t))
