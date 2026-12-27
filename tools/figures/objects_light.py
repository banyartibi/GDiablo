"""What burns (plan item 94): braziers, torches, candles, the skull fire, the burning cross."""
import numpy as np

from objects_stone import skull
from sculpt import euler, fbm, stain, step
from thing import Shape, Thing, worn

OBJECTS = {}
BLACK, IRON = (.075, .072, .070), (.17, .165, .16)
WALL = -.5 + .32                                    # the room face of a wall on the cell's far right edge (kit WALL_THICKNESS)
SIZE = {'candle_stand': .88}
GRADE = {'candle_stand': (.8, 1.0), 'skull_fire': (.8, .95)}


def thing(fn):
    def graded():
        T = fn()
        T.grade, T.size = GRADE.get(T.name, (1.0, 1.0)), SIZE.get(T.name, 1.0)
        return T
    OBJECTS[fn.__name__] = graded
    return graded


def coals(T, c, r, seed=1, n=16):
    E = Shape('coals', 'rock', .8, glow=1.0, res=.95)
    R = np.random.RandomState(seed)
    for i in range(n):
        a, d = 2.4 * i, r * np.sqrt((i + .5) / n)
        E.el((c[0] + d * np.cos(a), c[1] + R.uniform(0, .02), c[2] + d * np.sin(a)), (.034, .026, .030), (.09, .07, .06), .006, (R.uniform(0, 180), 0, 0))
    hot = lambda v: step(.44, .66, fbm(v * 19 + seed))
    E.paint = lambda v, n, c_, a: c_ * (1 - hot(v)[:, None]) + np.array([.95, .24, .05]) * hot(v)[:, None]
    E.glowmap = lambda v: hot(v)
    T.bake(E, ao=False)


@thing
def brazier():
    """The Cathedral's light: a fire in an iron basket on a black pole with a white stone foot."""
    T = Thing('brazier', 'cam', .0105, 3400)
    F = Shape('foot', 'stone', .6).lathe([(.215, 0), (.22, .03), (.19, .06), (.15, .07), (.14, .10), (.07, .13)], (.46, .46, .465), rnd=.005)
    F.cut = worn(.003, 14)
    T.bake(F)
    P = Shape('pole', 'metal', .55, .35).lathe([(.050, .10), (.034, .16), (.030, .70), (.048, .74), (.048, .78), (.030, .82), (.030, 1.34), (.055, 1.40), (.10, 1.44)], BLACK, rnd=.004)
    T.bake(P)
    B = Shape('basket', 'metal', .55, .35)
    B.lathe([(.10, 1.42), (.165, 1.46), (.205, 1.55), (.215, 1.60), (.195, 1.60), (.15, 1.49), (.06, 1.455)], IRON, rnd=.004)
    for i in range(10):
        a = 2 * np.pi * i / 10
        B.rc((.200 * np.cos(a), 1.56, .200 * np.sin(a)), (.225 * np.cos(a), 1.69, .225 * np.sin(a)), .013, .004, BLACK, .006)
    B.torus((0, 1.60, 0), .213, .013, IRON)
    T.bake(B)
    coals(T, (0, 1.54, 0), .15, 3)
    T.flame((0, 1.52, 0), .50, .88, 1.0)
    T.raw = ('l1braz', {'0': 1})
    return T


@thing
def skull_fire():
    T = Thing('skull_fire', 'cam', .0105, 4200)
    C = (.52, .44, .26)
    P = Shape('ring', 'bone', .5)
    for i in range(9):
        a = 2 * np.pi * i / 9 + .1
        skull(P, (.285 * np.cos(a), 0, .285 * np.sin(a)), .86, -90 - np.degrees(a) + (i * 29 % 30 - 15), 4, np.array(C) * (1 + .1 * ((i * 5) % 3 - 1)), jaw=False)
    soot = lambda v, n, c, a: c * (1 - .75 * step(.24, .14, np.hypot(v[:, 0], v[:, 2])))[:, None]
    P.paint = soot
    T.bake(P)
    T.bake(Shape('ash', 'rock', .9).el((0, .0, 0), (.24, .05, .24), (.05, .042, .04), .01))
    coals(T, (0, .055, 0), .17, 5, 18)
    T.flame((0, .05, 0), .42, .85, 1.0)
    T.raw = ('skulfire', {'0': 1})
    return T


@thing
def candle_stand():
    T = Thing('candle_stand', 'cam', .0085, 1500)
    B = (.27, .245, .155)
    S = Shape('stand', 'metal', .45, .4)
    S.lathe([(.205, 0), (.21, .012), (.17, .035), (.10, .05), (.045, .075), (.024, .11), (.018, .18), (.018, 1.10), (.030, 1.13), (.075, 1.16), (.115, 1.175), (.112, 1.195), (.05, 1.185)], B, rnd=.003)
    for y in (.30, .66, 1.02):
        S.lathe([(.017, y - .02), (.029, y), (.017, y + .02)], B, rnd=.002)
    T.bake(S)
    W = Shape('candle', 'plain', .35, glow=.35).lathe([(.050, 1.18), (.046, 1.22), (.044, 1.32), (.030, 1.325)], (.70, .66, .56), rnd=.004)
    for a, y in ((.3, 1.24), (2.0, 1.21), (4.1, 1.26)):
        W.rc((.045 * np.cos(a), 1.32, .045 * np.sin(a)), (.050 * np.cos(a), y, .050 * np.sin(a)), .010, .013, (.72, .68, .58), .006)
    W.glowmap = lambda v: .55 * step(1.18, 1.33, v[:, 1])
    T.bake(W, ao=False)
    T.tube([(0, 1.32, 0), (.003, 1.35, 0)], .004, (.05, .04, .03), 'plain', .9, 0, 4)
    T.flame((0, 1.335, 0), .085, .20, .62)
    T.raw = ('candle2', {'0': 1})
    return T


@thing
def burning_cross():
    """The cross that burns upside down: its arms near the floor, black in the fire that a wind blows to the right."""
    T = Thing('burning_cross', 'left', .0125, 1600)
    W = (.040, .036, .028)
    S = Shape('cross', 'wood', .85, glow=1.0)
    S.bx((0, .68, 0), (.062, .69, .050), W, rnd=.006).bx((0, .335, 0), (.60, .058, .046), W, rnd=.006, k=.006)
    S.cut = worn(.014, 13, 4)
    ember = lambda v: step(.63, .74, fbm(v * 15 + 3))
    S.paint = lambda v, n, c, a: c * (.6 + .9 * fbm(v * np.array([26, 5, 26.]))[:, None]) * (1 - ember(v)[:, None]) + np.array([.62, .10, .02]) * ember(v)[:, None]
    S.glowmap = lambda v: ember(v) * .7
    T.bake(S)
    back = euler((T.face, 0, 0)).T

    def fire(right, behind, y, w, h, wind, heat, light=0):
        """right and behind as the picture shows them: the wood stays black before the fire."""
        T.flame(back @ np.array([right * .7071 - behind * .7071, y, -right * .7071 - behind * .7071]), w, h, light, wind=wind, heat=heat)
    fire(.36, .22, -.04, 1.45, 1.25, .95, .88, 1.35)                  # the body of it, low and to the right
    fire(.16, .26, .06, 1.35, 1.75, .62, .50)
    fire(.66, .20, -.02, 1.30, 1.00, 1.00, .50)
    fire(.30, .30, .30, 1.10, 1.45, .95, .42)
    fire(.10, .28, .50, .95, 2.10, .40, .48)                          # the tall tongue over the post
    fire(.02, .34, .20, 1.05, 1.50, .15, .45)
    fire(-.30, .50, .06, .80, 1.05, .12, .50)                         # and round the left arm
    fire(.06, -.16, -.02, .55, .50, .20, .42)                         # a little before the wood
    T.raw = ('burncros', {'0': 1})
    return T


@thing
def torch_wall():
    """A long stick that leans out from the wall."""
    T = Thing('torch_wall', 'none', .0095, 1500)
    a, b = np.array([0, .82, WALL + .03]), np.array([0, 1.70, WALL + .46])
    S = Shape('stick', 'wood', .75).rc(a, b, .022, .034, (.26, .20, .115), .004)
    S.cut = worn(.006, 18)
    T.bake(S)
    H = Shape('head', 'wood', .9, glow=1.0).rc(b - (b - a) * .10, b + (b - a) * .02, .044, .052, (.10, .06, .04), .01)
    hot = lambda v: step(.45, .65, fbm(v * 20)) * step(1.60, 1.72, v[:, 1])
    H.paint = lambda v, n, c, a: c * (1 - hot(v)[:, None]) + np.array([.9, .25, .05]) * hot(v)[:, None]
    H.glowmap = hot
    T.bake(H)
    I = Shape('holder', 'metal', .5, .4).bx((0, 1.26, WALL + .018), (.048, .10, .018), IRON, rnd=.006)
    q = a + (b - a) * .42
    I.torus(q, .040, .012, IRON, (0, 24, 0)).rc((0, 1.28, WALL + .02), q + [0, 0, -.035], .014, .012, IRON, .006)
    T.bake(I)
    T.flame(b + [0, -.05, 0], .36, .74, 1.0)
    T.raw = ('wtorch4', {'0': 1})
    return T


@thing
def torch_bracket():
    """A short one on an iron plate."""
    T = Thing('torch_bracket', 'none', .0095, 1300)
    a, b = np.array([0, 1.28, WALL + .03]), np.array([0, 1.66, WALL + .42])
    P = Shape('plate', 'metal', .55, .4).bx((0, 1.28, WALL + .016), (.17, .19, .016), (.20, .20, .205), rnd=.006)
    for x in (-.135, .135):
        for y in (1.13, 1.43):
            P.el((x, y, WALL + .034), (.018, .018, .010), (.28, .28, .285), .002)
    P.cut = worn(.004, 16)
    T.bake(P)
    S = Shape('stick', 'wood', .75).rc(a, b, .030, .036, (.17, .095, .055), .004)
    S.cut = worn(.006, 18)
    T.bake(S)
    H = Shape('head', 'wood', .9, glow=1.0).rc(b - (b - a) * .18, b + (b - a) * .03, .050, .060, (.10, .06, .04), .01)
    hot = lambda v: step(.45, .65, fbm(v * 20)) * step(1.56, 1.68, v[:, 1])
    H.paint = lambda v, n, c, a: c * (1 - hot(v)[:, None]) + np.array([.9, .25, .05]) * hot(v)[:, None]
    H.glowmap = hot
    T.bake(H)
    T.flame(b + [0, -.05, 0], .36, .74, 1.0)
    T.raw = ('wtorch2', {'0': 1})
    return T
