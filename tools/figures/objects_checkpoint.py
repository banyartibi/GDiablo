"""The checkpoint (plan item 155): a stone circle on every level. The stone is sculpted here; the light in its grooves is a picture of how
far each point is from a groove (runes(), assets/objects/<name>_runes.png), which remake_checkpoint.gdshader fills with light.
It rises out of the floor (owner, 2026-12-30: "on a stone that stands out"): HIGH is how far, checkpoint_stone.gd lifts who walks on it."""
import os

import numpy as np

from objects_stone import seg
from sculpt import fbm, step
from thing import Shape, Thing, cracks, worn

OBJECTS = {}
STONE, EDGE, DARK, IRON = (.335, .330, .345), (.400, .392, .405), (.150, .148, .158), (.175, .168, .170)
REACH = 1.30              # the picture shows so far from the middle, in cells
HIGH = .24                # the top, in cells
FAR = .10                 # and white is so far from a groove
RES = 768
HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.normpath(os.path.join(HERE, '..', '..', 'assets', 'objects'))


def thing(fn):
    OBJECTS[fn.__name__] = fn
    return fn


def polar(r, deg):
    a = np.radians(deg)
    return r * np.cos(a), r * np.sin(a)


# strokes on a field of -1..1 across and up: letters of no real writing
SIGNS = [
    [((-.5, -1), (-.5, 1)), ((-.5, 1), (.6, .3)), ((.6, .3), (-.5, -.2))],
    [((0, -1), (0, 1)), ((0, .9), (.65, .3)), ((0, .9), (-.65, .3))],
    [((-.55, -1), (-.55, 1)), ((.55, -1), (.55, 1)), ((-.55, .5), (.55, -.3))],
    [((-.6, 1), (.6, 1)), ((.6, 1), (-.6, -1)), ((-.6, -1), (.6, -1))],
    [((0, -1), (0, 1)), ((-.6, .55), (.6, .05)), ((-.6, .05), (.6, -.45))],
    [((-.6, -1), (0, 1)), ((0, 1), (.6, -1)), ((-.2, -.1), (.5, -.55))],
    [((-.5, 1), (.5, .35)), ((.5, .35), (-.5, -.35)), ((-.5, -.35), (.5, -1))],
    [((-.5, -1), (-.5, 1)), ((-.5, .2), (.6, 1)), ((-.5, .2), (.6, -1))],
]


def sign(x, z, r, deg, k, i):
    """A letter whose head looks outwards."""
    cx, cz = polar(r, deg)
    ux, uz = polar(1, deg)                    # out
    q = lambda p: (cx + k * (p[0] * -uz * .72 + p[1] * ux), cz + k * (p[0] * ux * .72 + p[1] * uz))
    return np.minimum.reduce([seg(x, z, q(a), q(b)) for a, b in SIGNS[i % len(SIGNS)]])


def ring(x, z, r):
    return np.abs(np.hypot(x, z) - r)


def dashes(x, z, r, n, share, off=0.0):
    """A ring of n arcs with gaps between."""
    a = (np.degrees(np.arctan2(z, x)) - off) % (360 / n) / (360 / n)
    beyond = np.maximum(np.abs(a - .5) - share / 2, 0) * np.radians(360 / n) * r
    return np.hypot(ring(x, z, r), beyond)


def runes(name, lines):
    """The picture for the shader: 0 in the middle of a groove, 255 from FAR on."""
    from PIL import Image
    g = (np.arange(RES) + .5) / RES * 2 * REACH - REACH
    x, z = np.meshgrid(g, g)
    d = np.clip(lines(x, z) / FAR, 0, 1) ** .5
    os.makedirs(ASSETS, exist_ok=True)
    Image.fromarray((d * 255 + .5).astype(np.uint8), 'L').save(os.path.join(ASSETS, name + '_runes.png'))


def slabs(T, r0, r1, y, n, col, seed, off=0.0, gap=.010, lift=.012, cut=.006, lines=None):
    """A ring of n worn stones."""
    rng = np.random.default_rng(seed)
    up, tone = rng.uniform(-lift, lift, n), rng.uniform(.80, 1.12, n)
    P = Shape('ring', 'stone', .80)

    def field(p):
        x, yy, z = p[..., 0], p[..., 1], p[..., 2]
        r = np.hypot(x, z)
        a = (np.degrees(np.arctan2(z, x)) - off) % 360 / (360 / n)
        i = np.minimum(a.astype(int), n - 1)
        side = (np.abs(a - i - .5) - .5) * np.radians(360 / n) * r + gap
        t = y + up[i]
        q = np.stack([np.maximum(r0 - r, r - r1), side, yy - t], -1) + .014
        d = np.minimum(q.max(-1), 0) + np.linalg.norm(np.maximum(q, 0), axis=-1) - .014
        if lines is not None:
            d = np.maximum(d, np.minimum(.020 - lines(x, z), yy - t + .022))
        return np.maximum(d, -yy - .04)
    P.fn(field, col, (-r1, -.03, -r1), (r1, y + lift + .02, r1), .001)
    P.cut = worn(cut, 9, seed)

    def paint(v, nn, c, a):
        i = np.minimum(((np.degrees(np.arctan2(v[:, 2], v[:, 0])) - off) % 360 / (360 / n)).astype(int), n - 1)
        c = c * tone[i][:, None]
        c = c * (.55 + .45 * step(y - .030, y - .004, v[:, 1]))[:, None]                # dust and dark in the grooves and joints
        return cracks(v, c, .45, 5.0, .030, (.05, .05, .055), seed)
    P.paint = paint
    T.bake(P)


def standing(T, r, deg, wide, high, lean, seed):
    """A stone that stands on the rim and leans outwards."""
    x, z = polar(r, deg)
    P = Shape('stone', 'stone', .82, res=1.3)
    poly = [(-wide, -.03), (wide, -.03), (wide * .92, high * .72), (wide * .30, high), (-wide * .55, high * .93), (-wide * .95, high * .60)]
    P.prism(poly, (x, 0, z), wide * .52, EDGE, 'z', rnd=.012, rot=(90 - deg, lean, 0))
    P.cut = worn(.016, 8, seed)
    P.paint = lambda v, n, c, a: cracks(v, c, .5, 5.5, .035, (.05, .05, .055), seed)
    T.bake(P)


def rough(T, r, y0, y1, col, seed, sides=11, out=.05, lines=None, cut=.012):
    """A great slab, hewn to a circle by hand: its foot stands out further than its top."""
    rng = np.random.default_rng(seed)
    turn, off = rng.uniform(0, 360 / sides), rng.uniform(-.035, .025, sides)
    at = [np.radians(turn + 360 / sides * (i + rng.uniform(-.16, .16))) for i in range(sides)]
    P = Shape('slab', 'stone', .82)

    def field(p):
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        d = np.hypot(x, z) - r * 1.06
        slope = out * (y1 - y) / (y1 - y0)
        for a, o in zip(at, off):
            d = np.maximum(d, x * np.cos(a) + z * np.sin(a) - r - o - slope)
        q = np.stack([d, y - y1], -1) + .022
        d = np.minimum(q.max(-1), 0) + np.linalg.norm(np.maximum(q, 0), axis=-1) - .022
        if lines is not None:
            d = np.maximum(d, np.minimum(.020 - lines(x, z), y - y1 + .024))
        return np.maximum(d, y0 - .04 - y)
    m = r * 1.06 + out + .05
    P.fn(field, col, (-m, y0 - .03, -m), (m, y1 + .03, m), .001)
    P.cut = worn(cut, 8, seed)

    def paint(v, n, c, a):
        c = c * (.60 + .40 * step(y1 - .032, y1 - .006, v[:, 1]) + .16 * step(y1 - .05, y0, v[:, 1]))[:, None]
        return cracks(v, c, .5, 4.5, .030, (.05, .05, .055), seed)
    P.paint = paint
    T.bake(P)


# ---- three ways it could look ---------------------------------------------------------------------------------------------------
@thing
def checkpoint_star():
    """Mason's work: a step of worn blocks round a disc with a ring of letters and a star of four points."""
    def lines(x, z):
        d = np.minimum.reduce([ring(x, z, .94), ring(x, z, .66), dashes(x, z, .59, 8, .55, 22.5)])
        for i in range(12):
            d = np.minimum(d, sign(x, z, .80, 15 + 30 * i, .084, i))
        for i in range(4):
            t = 45 + 90 * i
            d = np.minimum.reduce([d, seg(x, z, polar(.53, t), polar(.16, t + 45)), seg(x, z, polar(.53, t), polar(.16, t - 45)), seg(x, z, polar(.34, t + 45), polar(.16, t + 45))])
        return np.minimum(d, ring(x, z, .09))
    T = Thing('checkpoint_star', 'none', .0125, 9000)
    slabs(T, .96, 1.28, .115, 18, EDGE, 3, gap=.012, lift=.010)
    slabs(T, .00, 1.03, HIGH, 1, STONE, 5, gap=-1, lift=0, cut=.005, lines=lines)
    runes('checkpoint_star', lines)
    return T


@thing
def checkpoint_stones():
    """Older than the church: one hewn slab, and eight stones that stand round it, a letter before each."""
    def lines(x, z):
        d = np.minimum.reduce([ring(x, z, .78), ring(x, z, .73), ring(x, z, .30), dashes(x, z, .37, 4, .60, 0)])
        for i in range(8):
            t = 22.5 + 45 * i
            d = np.minimum(d, sign(x, z, .555, t, .120, i))
        for i in range(3):
            d = np.minimum(d, seg(x, z, polar(.21, 90 + 120 * i), polar(.21, 210 + 120 * i)))
        return d
    T = Thing('checkpoint_stones', 'none', .0125, 10000)
    rough(T, .90, .0, HIGH, STONE, 7, lines=lines)
    for i in range(8):
        standing(T, 1.13, 22.5 + 45 * i, .100 + .012 * (i % 3), (.52, .66, .46, .60, .54, .69, .48, .61)[i], -8 - 3 * (i % 2), 20 + i)
    runes('checkpoint_stones', lines)
    return T


@thing
def checkpoint_horns():
    """An eight-sided dais with bands of black iron and four horns of it that close over the rim."""
    def lines(x, z):
        d = np.minimum.reduce([ring(x, z, .52), dashes(x, z, .90, 8, .66, 0), ring(x, z, .14)])
        for i in range(8):
            t = 22.5 + 45 * i
            d = np.minimum(d, sign(x, z, .71, t, .100, i + 3))
            d = np.minimum(d, seg(x, z, polar(.20, 45 * i), polar(.46 if i % 2 else .52, 45 * i)))
        for i in range(4):
            t = 45 + 90 * i
            d = np.minimum.reduce([d, seg(x, z, polar(.32, t - 24), polar(.44, t)), seg(x, z, polar(.32, t + 24), polar(.44, t))])
        return d
    T = Thing('checkpoint_horns', 'none', .0125, 11000)
    for r, y, col in ((1.27, .055, DARK), (1.14, .150, tuple(np.array(DARK) * 1.35))):
        B = Shape('dais', 'stone', .82).prism([polar(r, 22.5 + 45 * i) for i in range(8)], (0, y - .055, 0), .045, col, 'y', rnd=.010)
        B.cut = worn(.007, 8, 2)
        T.bake(B)
    slabs(T, .00, 1.00, HIGH, 1, STONE, 11, gap=-1, lift=0, cut=.005, lines=lines)
    T.bake(Shape('iron', 'metal', .52, .55).torus((0, HIGH - .012, 0), 1.005, .032, IRON).torus((0, HIGH - .004, 0), .605, .012, IRON))
    for i in range(4):
        ux, uz = polar(1, 45 + 90 * i)
        H = Shape('horn', 'metal', .50, .55)
        H.chain([(ux * r, y, uz * r, k) for r, y, k in ((1.12, .10, .068), (1.20, .30, .060), (1.20, .47, .047), (1.12, .61, .032), (.99, .69, .011))], IRON, .012)
        for s in (-1, 1):
            H.chain([(ux * u - uz * s * w, y, uz * u + ux * s * w, k) for u, w, y, k in ((1.12, .02, .17, .052), (1.02, .20, .225, .036), (.95, .33, .245, .014))], IRON, .012)
        T.bake(H)
    runes('checkpoint_horns', lines)
    return T
