"""Spell and skill icon drawing: a 100x100 unit tile, school-coloured, one readable glyph each."""
import math
from .canvas import Cv, rgb, shade, mix, catmull, arc_pts, ellipse_pts, rot, OUTLINE

SCHOOL = {
    'fire': (rgb('#4a1208'), rgb('#190604'), rgb('#ff6a1a')),
    'light': (rgb('#0f2a55'), rgb('#06101f'), rgb('#4aa8ff')),
    'magic': (rgb('#2a1450'), rgb('#0d0720'), rgb('#b07aff')),
    'holy': (rgb('#4a3a10'), rgb('#1a1404'), rgb('#ffe27a')),
    'life': (rgb('#124a2a'), rgb('#06190e'), rgb('#5fe08a')),
    'blood': (rgb('#4a0a18'), rgb('#18030a'), rgb('#ff3a56')),
    'stone': (rgb('#32353d'), rgb('#101216'), rgb('#aab2bd')),
    'steel': (rgb('#2c3340'), rgb('#0f1218'), rgb('#cfd8e6')),
    'bone': (rgb('#3a3426'), rgb('#14110a'), rgb('#efe6cf')),
    'pact': (rgb('#38060c'), rgb('#0c0204'), rgb('#ff4a1c')),
}
ORANGE, YELLOW, RED = rgb('#ff7a1a'), rgb('#ffe45c'), rgb('#e0301a')
BLUE, CYAN, WHITE = rgb('#3a8cff'), rgb('#7af0ff'), rgb('#f4fbff')


def tile(school):
    c = Cv(1, 1, cell=256)
    top, bot, acc = SCHOOL[school]
    c.poly(catmull([(4, 10), (10, 4), (90, 4), (96, 10), (96, 90), (90, 96), (10, 96), (4, 90)], True, 4), top, bot, ang=90,
           olw=3.2)
    c.glow(50, 52, 56, acc, .45, 1.6)
    c.poly(catmull([(7, 12), (12, 7), (88, 7), (93, 12), (93, 88), (88, 93), (12, 93), (7, 88)], True, 4),
           (0, 0, 0, 0), (0, 0, 0, 0), ol=shade(acc, -.2), olw=1.2)
    return c, acc


def flame(c, cx, by, h, w, cols=(RED, ORANGE, YELLOW), lean=0.0):
    for i, col in enumerate(cols):
        s = 1 - i * .27
        hh, ww = h * s, w * s
        pts = [(cx - ww * .5, by), (cx - ww * .56, by - hh * .3), (cx - ww * .3, by - hh * .6), (cx + lean - ww * .08, by - hh),
               (cx + lean * .6 + ww * .12, by - hh * .62), (cx + ww * .38, by - hh * .46), (cx + ww * .52, by - hh * .2),
               (cx + ww * .4, by - hh * .02), (cx, by + hh * .06)]
        c.poly(catmull(pts, True, 6), shade(col, .15), shade(col, -.2), ol=OUTLINE if i == 0 else None, olw=2.2)


def bolt(c, cx, cy, s=1.0, col=CYAN, ang=0):
    pts = [(55, 6), (28, 54), (46, 54), (36, 96), (74, 40), (54, 40), (68, 6)]
    pts = [(cx + (x - 50) * s, cy + (y - 50) * s) for x, y in pts]
    if ang:
        pts = rot(pts, cx, cy, ang)
    c.glow(cx, cy, 50 * s, col, .55)
    c.poly(pts, WHITE, col, ang=90, ol=shade(col, -.55), olw=2)


def starburst(c, cx, cy, r, n, col, inner=.4):
    pts = []
    for i in range(n * 2):
        rr = r if i % 2 == 0 else r * inner
        a = math.pi * i / n - math.pi / 2
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    c.poly(pts, shade(col, .5), col, ang=45, ol=shade(col, -.5), olw=1.8)


def eye(c, cx, cy, rw, col, pupil=rgb('#14090f'), slit=False):
    pts = [(cx - rw, cy), (cx - rw * .5, cy - rw * .5), (cx + rw * .5, cy - rw * .5), (cx + rw, cy), (cx + rw * .5, cy + rw * .5),
           (cx - rw * .5, cy + rw * .5)]
    c.glow(cx, cy, rw * 1.6, col, .5)
    c.poly(catmull(pts, True, 8), rgb('#f6efe0'), rgb('#bfae90'), olw=2.2)
    c.ellipse(cx, cy, rw * .38, rw * .38, shade(col, .2), shade(col, -.3), olw=1.6, ang=45)
    if slit:
        c.ellipse(cx, cy, rw * .08, rw * .34, pupil, pupil, ol=None)
    else:
        c.ellipse(cx, cy, rw * .17, rw * .17, pupil, pupil, ol=None)
    c.dot(cx - rw * .1, cy - rw * .1, rw * .06, rgb('#ffffff'))


def cross(c, cx, cy, s, col):
    t = s * .34
    pts = [(cx - t, cy - s), (cx + t, cy - s), (cx + t, cy - t), (cx + s, cy - t), (cx + s, cy + t), (cx + t, cy + t),
           (cx + t, cy + s), (cx - t, cy + s), (cx - t, cy + t), (cx - s, cy + t), (cx - s, cy - t), (cx - t, cy - t)]
    c.glow(cx, cy, s * 1.9, col, .55)
    c.poly(pts, WHITE, col, ang=45, ol=shade(col, -.55), olw=2.2)


def skull(c, cx, cy, s, col=rgb('#efe6cf'), eyes=rgb('#ff3a2a')):
    c.poly(catmull([(cx - s * .8, cy + s * .1), (cx - s * .76, cy - s * .5), (cx - s * .3, cy - s * .95), (cx + s * .3, cy - s * .95),
                    (cx + s * .76, cy - s * .5), (cx + s * .8, cy + s * .1), (cx + s * .4, cy + s * .35), (cx + s * .38, cy + s * .8),
                    (cx - s * .38, cy + s * .8), (cx - s * .4, cy + s * .35)], True, 6), col, shade(col, -.45), ang=90)
    for sg in (-1, 1):
        c.ellipse(cx + sg * s * .33, cy - s * .12, s * .2, s * .24, rgb('#1a1418'), rgb('#1a1418'), ol=None)
        c.glow(cx + sg * s * .33, cy - s * .12, s * .4, eyes, .7)
    c.poly([(cx - s * .08, cy + s * .2), (cx + s * .08, cy + s * .2), (cx, cy + s * .05)], rgb('#1a1418'), rgb('#1a1418'), ol=None)
    for i in (-2, -1, 0, 1, 2):
        c.line([(cx + i * s * .14, cy + s * .5), (cx + i * s * .14, cy + s * .78)], rgb('#3a3226'), 1.6)


def orb(c, cx, cy, r, col, hl=True):
    c.glow(cx, cy, r * 2.2, col, .6)
    c.ellipse(cx, cy, r, r, shade(col, .5), shade(col, -.35), ang=45, ol=shade(col, -.6), olw=2)
    if hl:
        c.dot(cx - r * .32, cy - r * .34, r * .2, rgb('#ffffff'))


def ring_of(c, cx, cy, r, col, w=5, n=0, glow=True):
    pts = ellipse_pts(cx, cy, r, r, 48)
    if glow:
        c.glow(cx, cy, r * 1.5, col, .5)
    c.stroke(pts, col, w, ol=shade(col, -.6))
    c.stroke(pts, shade(col, .55), w * .35, ol=None)


def shield_shape(c, cx, cy, s, col):
    pts = [(cx - s, cy - s * .8), (cx + s, cy - s * .8), (cx + s, cy + s * .1), (cx, cy + s * 1.05), (cx - s, cy + s * .1)]
    c.poly(catmull(pts, True, 6), shade(col, .3), shade(col, -.4), ang=60)


def sword_glyph(c, cx, cy, s, ang=45):
    pts = [(cx - 4 * s, cy + 6 * s), (cx - 4 * s, cy - 36 * s), (cx, cy - 46 * s), (cx + 4 * s, cy - 36 * s), (cx + 4 * s, cy + 6 * s)]
    g = [(cx - 14 * s, cy + 6 * s), (cx + 14 * s, cy + 6 * s), (cx + 14 * s, cy + 12 * s), (cx - 14 * s, cy + 12 * s)]
    h = [(cx - 3 * s, cy + 12 * s), (cx + 3 * s, cy + 12 * s), (cx + 3 * s, cy + 30 * s), (cx - 3 * s, cy + 30 * s)]
    for p, a, b in ((pts, WHITE, rgb('#8a95a6')), (g, rgb('#ffe27a'), rgb('#a0701a')), (h, rgb('#a06a3e'), rgb('#4e2e17'))):
        c.poly(rot(p, cx, cy, ang), a, b, ang=0)


def wave(c, cx, cy, w, col, n=3, amp=6):
    for i in range(n):
        y = cy + (i - (n - 1) / 2) * amp * 2.1
        pts = [(cx - w + k * (2 * w / 16), y + math.sin(k * 0.9) * amp) for k in range(17)]
        c.stroke(pts, shade(col, .1 * i), 5, ol=shade(col, -.6))


def hand(c, cx, cy, s, col=rgb('#e3b894')):
    c.poly(catmull([(cx - s * .5, cy + s * .8), (cx - s * .55, cy), (cx - s * .5, cy - s * .55), (cx - s * .3, cy - s * .55),
                    (cx - s * .3, cy - s * .9), (cx - s * .1, cy - s * .9), (cx - s * .1, cy - s * .95), (cx + s * .1, cy - s * .95),
                    (cx + s * .1, cy - s * .9), (cx + s * .3, cy - s * .85), (cx + s * .32, cy - s * .3), (cx + s * .65, cy - s * .2),
                    (cx + s * .55, cy + s * .2), (cx + s * .35, cy + s * .8)], True, 6), col, shade(col, -.4), ang=0)


# --------------------------------------------------------------------------- registry
def draw_spell(sid):
    fn = GLYPHS[sid]
    c, acc = tile(fn[0])
    fn[1](c, acc)
    return c.finish(shadow=0.0)


def g_attack(c, a):
    sword_glyph(c, 50, 54, 1.25, 40)
    sword_glyph(c, 50, 54, 1.25, -40)
    c.glow(50, 50, 28, WHITE, .35)


def g_firebolt(c, a):
    c.glow(58, 46, 40, ORANGE, .5)
    flame(c, 36, 82, 62, 34, lean=-6)
    flame(c, 24, 90, 34, 22)
    orb(c, 62, 40, 15, ORANGE)
    c.dot(62, 40, 8, YELLOW)


def g_healing(c, a):
    cross(c, 50, 50, 32, rgb('#6af0a0'))
    ring_of(c, 50, 50, 40, rgb('#b8ffd8'), 3.4)


def g_lightning(c, a):
    bolt(c, 50, 50, 1.05, CYAN)


def g_flash(c, a):
    starburst(c, 50, 50, 42, 8, rgb('#bfe6ff'), .32)
    c.dot(50, 50, 10, WHITE)


def g_identify(c, a):
    c.poly(catmull([(20, 82), (24, 22), (76, 18), (80, 78)], True, 6), rgb('#f2e3b2'), rgb('#c9ab6c'), ang=45)
    eye(c, 50, 50, 28, BLUE)


def g_firewall(c, a):
    for i, x in enumerate((20, 38, 56, 74)):
        flame(c, x, 90, 52 + (i % 2) * 14, 24, lean=(-3 if i % 2 else 3))


def g_portal(c, a):
    c.glow(50, 52, 46, BLUE, .8)
    c.ellipse(50, 52, 24, 38, rgb('#bfe8ff'), rgb('#2a56d0'), ol=rgb('#0e2a70'), olw=2.4, ang=90)
    c.ellipse(50, 52, 16, 28, rgb('#60b0ff'), rgb('#1a3aa0'), ol=None)
    c.ellipse(50, 52, 8, 17, rgb('#ffffff'), rgb('#7ad0ff'), ol=None)
    c.stroke([(26, 86), (74, 86)], rgb('#4a5060'), 5)


def g_stonecurse(c, a):
    c.poly(catmull([(24, 84), (22, 36), (40, 14), (62, 14), (78, 36), (76, 84)], True, 6), rgb('#b8bdc7'), rgb('#4d525c'), ang=60)
    for sg in (-1, 1):
        c.ellipse(50 + sg * 13, 42, 6, 8, rgb('#15171c'), rgb('#15171c'), ol=None)
    c.ellipse(50, 66, 10, 7, rgb('#15171c'), rgb('#15171c'), ol=None)
    c.line([(36, 20), (44, 40), (38, 56)], rgb('#2a2d34'), 2)
    c.line([(66, 24), (58, 44), (68, 60)], rgb('#2a2d34'), 2)


def g_infravision(c, a):
    eye(c, 50, 50, 38, rgb('#ff3a3a'), slit=True)


def g_phasing(c, a):
    for i, al in enumerate((0.25, 0.5, 1.0)):
        x = 30 + i * 18
        col = (int(100 + 100 * al), int(180 + 60 * al), 255, int(90 + 165 * al))
        c.poly(catmull([(x - 10, 84), (x - 12, 50), (x, 24), (x + 12, 50), (x + 10, 84)], True, 6), col, shade(col, -.3), ol=None)
    c.stroke([(14, 82), (80, 82)], CYAN, 3, ol=None)


def g_manashield(c, a):
    c.glow(50, 50, 48, BLUE, .5)
    shield_shape(c, 50, 48, 34, BLUE)
    orb(c, 50, 46, 11, CYAN)


def g_fireball(c, a):
    flame(c, 40, 90, 56, 30, lean=-8)
    flame(c, 24, 80, 34, 22, lean=-6)
    orb(c, 62, 42, 22, ORANGE)
    c.dot(62, 42, 12, YELLOW)


def g_guardian(c, a):
    c.glow(50, 50, 46, rgb('#ffd24a'), .5)
    shield_shape(c, 50, 50, 28, rgb('#ffcf4a'))
    eye(c, 50, 48, 18, rgb('#ffcf4a'))
    for sg in (-1, 1):
        c.poly([(50 + sg * 30, 30), (50 + sg * 46, 14), (50 + sg * 40, 40)], rgb('#fff1b0'), rgb('#d89a20'), olw=1.6)


def g_chain(c, a):
    bolt(c, 30, 40, .55, CYAN, -14)
    bolt(c, 56, 56, .65, CYAN, 8)
    bolt(c, 76, 36, .5, CYAN, 16)
    c.stroke([(36, 54), (52, 46), (60, 60), (72, 50)], WHITE, 2.2, ol=None)


def g_flamewave(c, a):
    wave(c, 50, 54, 38, ORANGE, 3, 7)
    flame(c, 30, 52, 30, 20)
    flame(c, 70, 52, 30, 20)


def g_nova(c, a):
    ring_of(c, 50, 50, 38, CYAN, 6)
    for i in range(12):
        r = math.radians(i * 30)
        c.line([(50 + 12 * math.cos(r), 50 + 12 * math.sin(r)), (50 + 30 * math.cos(r), 50 + 30 * math.sin(r))], shade(CYAN, .3), 3)
    c.dot(50, 50, 9, WHITE)


def g_invis(c, a):
    col = rgb('#9fb4d8')
    pts = [(50, 18), (66, 30), (64, 48), (80, 84), (20, 84), (36, 48), (34, 30)]
    c.poly(catmull(pts, True, 6), (160, 180, 216, 70), (160, 180, 216, 20), ol=(200, 220, 255, 170), olw=1.8)
    for i in range(3):
        c.stroke([(20 + i * 6, 30 + i * 18), (80 - i * 6, 30 + i * 18)], (200, 220, 255, 60), 1.4, ol=None)


def g_inferno(c, a):
    flame(c, 28, 86, 60, 28, lean=4)
    flame(c, 52, 90, 74, 34)
    flame(c, 74, 84, 46, 24, lean=-4)


def g_golem(c, a):
    c.poly(catmull([(24, 82), (20, 52), (28, 28), (50, 18), (72, 28), (80, 52), (76, 82)], True, 5), rgb('#a8825a'), rgb('#4e3722'), ang=60)
    for sg in (-1, 1):
        c.rect(50 + sg * 14 - 6, 40, 50 + sg * 14 + 6, 48, rgb('#ffcf4a'), rgb('#ff9a1a'), ol=None)
        c.glow(50 + sg * 14, 44, 14, rgb('#ffcf4a'), .6)
    c.rect(36, 62, 64, 72, rgb('#2a2018'), rgb('#2a2018'), ol=None)
    c.line([(32, 30), (42, 40)], rgb('#3a2a1a'), 1.8)


def g_rage(c, a):
    hand(c, 50, 54, 32, rgb('#e7a36e'))
    c.glow(50, 54, 40, RED, .45)
    for sg in (-1, 1):
        c.line([(50 + sg * 34, 24), (50 + sg * 40, 40)], rgb('#ff4a3a'), 3)


def g_teleport(c, a):
    c.stroke(catmull([(18, 74), (36, 50), (60, 62), (76, 26)], False, 10), rgb('#d9a8ff'), 6, ol=rgb('#33124f'))
    c.poly([(66, 14), (88, 22), (76, 40)], rgb('#f0d8ff'), rgb('#b07aff'), olw=2)
    for (x, y) in ((22, 30), (80, 74), (30, 82)):
        starburst(c, x, y, 6, 4, rgb('#e6c8ff'), .4)


def g_apoc(c, a):
    for (x, y, s) in ((30, 40, 1.0), (60, 28, .8), (66, 62, 1.1), (36, 76, .7)):
        c.glow(x, y, 26 * s, ORANGE, .5)
        c.poly(catmull([(x - 8 * s, y + 20 * s), (x - 12 * s, y), (x, y - 12 * s), (x + 12 * s, y), (x + 8 * s, y + 20 * s)], True, 5),
               rgb('#ff6a2a'), rgb('#6a1408'), ang=90)
        c.stroke([(x - 10 * s, y - 20 * s), (x, y)], rgb('#ffcf4a'), 3, ol=None)


def g_ether(c, a):
    skull(c, 50, 48, 30, col=rgb('#bfeaff'), eyes=CYAN)
    c.glow(50, 50, 44, CYAN, .4)


def g_repair(c, a):
    c.poly([(20, 76), (74, 76), (80, 88), (14, 88)], rgb('#8a909c'), rgb('#363a44'), ang=90)
    c.poly([(16, 56), (60, 56), (70, 66), (24, 76)], rgb('#9aa0ac'), rgb('#40444e'), ang=90)
    c.rect(54, 14, 64, 56, WOOD[0] if False else rgb('#b07a45'), rgb('#5e3a1c'), olw=1.8, ang=0)
    c.rect(40, 12, 80, 28, rgb('#a9b0bc'), rgb('#4a4f5a'), ang=90)
    starburst(c, 28, 44, 8, 5, YELLOW, .4)


def g_recharge(c, a):
    c.rect(46, 34, 54, 90, rgb('#7a5230'), rgb('#3a2412'), olw=1.8, ang=0)
    orb(c, 50, 26, 12, BLUE)
    for i in range(6):
        r = math.radians(i * 60 + 20)
        c.line([(50 + 18 * math.cos(r), 26 + 18 * math.sin(r)), (50 + 28 * math.cos(r), 26 + 28 * math.sin(r))], YELLOW, 2.6)


def g_disarm(c, a):
    c.poly(arc_pts(50, 62, 34, 28, 180, 360, 12), rgb('#8a909c'), rgb('#363a44'), ang=90)
    for i in range(7):
        x = 20 + i * 10
        c.poly([(x - 4, 62), (x + 4, 62), (x, 40)], rgb('#cfd5de'), rgb('#6a707c'), olw=1.4)
    c.rect(16, 62, 84, 74, rgb('#6a707c'), rgb('#2a2d34'), olw=1.8)
    c.stroke([(26, 20), (74, 84)], rgb('#ff4a3a'), 6, ol=rgb('#4a0a08'))
    c.stroke([(74, 20), (26, 84)], rgb('#ff4a3a'), 6, ol=rgb('#4a0a08'))


def g_elemental(c, a):
    c.glow(50, 50, 46, ORANGE, .5)
    c.poly(arc_pts(50, 50, 32, 32, 90, 270, 14) + [(50, 50)], rgb('#ffb04a'), rgb('#c0301a'), ang=0)
    c.poly(arc_pts(50, 50, 32, 32, -90, 90, 14) + [(50, 50)], rgb('#a8e0ff'), rgb('#2a5ac0'), ang=0)
    flame(c, 38, 66, 34, 20)
    c.dot(50, 50, 6, WHITE)


def g_charged(c, a):
    for (x, y, r) in ((30, 62, 10), (54, 40, 13), (76, 62, 9)):
        orb(c, x, y, r, CYAN)
    c.stroke([(30, 62), (42, 52), (50, 58), (54, 40), (66, 56), (76, 62)], WHITE, 2.2, ol=None)


def g_holybolt(c, a):
    c.glow(50, 50, 46, rgb('#ffe27a'), .5)
    pts = [(50, 8), (62, 40), (54, 44), (60, 88), (44, 56), (52, 52), (38, 38)]
    c.poly(pts, rgb('#fffbe0'), rgb('#e8b830'), ang=90, ol=rgb('#6a4a08'), olw=2)
    cross(c, 50, 30, 16, rgb('#ffe27a'))


def g_resurrect(c, a):
    c.glow(50, 46, 44, rgb('#ffe27a'), .5)
    c.stroke(arc_pts(50, 34, 16, 18, 0, 360, 30), rgb('#ffd24a'), 7, ol=rgb('#5a3a08'))
    c.stroke([(50, 52), (50, 90)], rgb('#ffd24a'), 7, ol=rgb('#5a3a08'))
    c.stroke([(32, 64), (68, 64)], rgb('#ffd24a'), 7, ol=rgb('#5a3a08'))


def g_telekinesis(c, a):
    hand(c, 50, 58, 28)
    for i in range(5):
        r = math.radians(-150 + i * 30)
        c.line([(50 + 34 * math.cos(r), 40 + 34 * math.sin(r)), (50 + 46 * math.cos(r), 40 + 46 * math.sin(r))], rgb('#d9a8ff'), 3)
    c.glow(50, 58, 40, rgb('#b07aff'), .45)


def g_healother(c, a):
    cross(c, 62, 40, 20, rgb('#6af0a0'))
    hand(c, 36, 66, 22)


def g_bloodstar(c, a):
    c.glow(50, 50, 46, rgb('#ff3a56'), .5)
    starburst(c, 50, 52, 38, 5, rgb('#ff3a56'), .42)
    ring_of(c, 50, 52, 40, rgb('#ff3a56'), 2.4, glow=False)


def g_bonespirit(c, a):
    skull(c, 50, 46, 28)
    c.glow(50, 46, 44, rgb('#d8ecff'), .35)
    for sg in (-1, 1):
        c.stroke(catmull([(50 + sg * 20, 76), (50 + sg * 34, 62), (50 + sg * 40, 80)], False, 8), rgb('#e9e2cf'), 4, ol=rgb('#3a3226'))


def g_mana(c, a):
    orb(c, 50, 54, 26, BLUE)
    c.poly([(50, 14), (40, 32), (60, 32)], rgb('#a8d8ff'), BLUE, olw=1.8)


def g_magi(c, a):
    starburst(c, 50, 48, 36, 6, rgb('#d9a8ff'), .4)
    orb(c, 50, 48, 10, rgb('#ffffff'))


def g_jester(c, a):
    c.poly(catmull([(50, 62), (20, 70), (14, 40), (26, 20)], True, 6), rgb('#ff5a5a'), rgb('#7a1010'), ang=45)
    c.poly(catmull([(50, 62), (80, 70), (86, 40), (74, 20)], True, 6), rgb('#4a9cff'), rgb('#10307a'), ang=45)
    c.poly(catmull([(50, 62), (34, 34), (50, 14), (66, 34)], True, 6), rgb('#ffd24a'), rgb('#8a5a10'), ang=90)
    c.rect(24, 62, 76, 78, rgb('#f2f2f2'), rgb('#8a8a8a'), olw=2)
    for (x, y) in ((26, 20), (74, 20), (50, 14)):
        c.dot(x, y, 5, rgb('#ffd24a'), OUTLINE)


def g_lwall(c, a):
    for (x, s) in ((22, .6), (50, .85), (78, .6)):
        bolt(c, x, 52, s, CYAN)


def g_immolation(c, a):
    flame(c, 50, 88, 66, 40)
    ring_of(c, 50, 76, 36, ORANGE, 4)


def g_warp(c, a):
    pts = []
    for i in range(70):
        t = i / 69
        r = 4 + t * 38
        ang = t * 4.2 * math.pi
        pts.append((50 + r * math.cos(ang), 50 + r * math.sin(ang)))
    c.stroke(pts, rgb('#d9a8ff'), 5, ol=rgb('#33124f'))
    c.glow(50, 50, 30, rgb('#b07aff'), .5)


def g_reflect(c, a):
    shield_shape(c, 40, 52, 28, rgb('#cfd8e6'))
    c.stroke([(76, 24), (58, 44), (74, 62)], rgb('#ffe27a'), 4, ol=rgb('#5a3a08'))
    c.poly([(70, 56), (82, 64), (68, 70)], rgb('#fff1b0'), rgb('#d89a20'), olw=1.4)


def g_berserk(c, a):
    for sg in (-1, 1):
        c.poly([(50 + sg * 4, 22), (50 + sg * 36, 14), (50 + sg * 30, 32), (50 + sg * 10, 36)], rgb('#cfd8e6'), rgb('#59616c'), olw=2)
        c.poly([(50 + sg * 8, 56), (50 + sg * 40, 50), (50 + sg * 30, 78), (50 + sg * 8, 70)], rgb('#cfd8e6'), rgb('#59616c'), olw=2)
    c.rect(46, 20, 54, 90, rgb('#7a5230'), rgb('#3a2412'), olw=1.8, ang=0)
    c.glow(50, 50, 44, RED, .5)


def g_ringoffire(c, a):
    ring_of(c, 50, 54, 28, ORANGE, 8)
    for i in range(8):
        r = math.radians(i * 45)
        flame(c, 50 + 30 * math.cos(r), 56 + 30 * math.sin(r) + 8, 26, 16)


def g_search(c, a):
    c.stroke(arc_pts(42, 44, 22, 22, 0, 360, 30), rgb('#cfd8e6'), 6, ol=rgb('#2a2d34'))
    c.ellipse(42, 44, 18, 18, (150, 200, 255, 90), (150, 200, 255, 60), ol=None)
    c.stroke([(58, 60), (82, 86)], rgb('#a06a3e'), 9, ol=rgb('#2a1608'))
    c.line([(32, 34), (38, 30)], WHITE, 2.6)


def g_rune(color, glyph):
    def f(c, a):
        g = {'red': rgb('#ff5a3a'), 'yellow': rgb('#ffe45c'), 'blue': rgb('#4aa3ff'), 'orange': rgb('#ff9a3c'), 'grey': rgb('#cfd5de')}[color]
        c.glow(50, 52, 46, g, .5)
        c.poly(catmull([(24, 86), (22, 36), (40, 14), (62, 14), (78, 38), (76, 86)], True, 6), rgb('#6c7078'), rgb('#2c2f36'), ang=45)
        paths = [
            [(50, 28), (36, 56), (64, 56), (50, 80)],
            [(40, 28), (62, 28), (42, 78), (62, 78)],
            [(38, 28), (62, 46), (38, 62), (62, 80)],
            [(50, 26), (50, 80), (36, 54), (64, 54)],
            [(38, 28), (62, 28), (62, 80), (38, 80), (38, 28)],
        ][glyph]
        c.line(paths, g, 6)
        c.line(paths, shade(g, .6), 2)
    return f


# ---- the Warlock's (plan item 105): dark blood with a burning edge
GORE, GORE_D, EMBER, IRON = rgb('#c81428'), rgb('#4a0510'), rgb('#ff7a2a'), rgb('#8d8f98')


def smooth(pts, closed=True, n=7):
    return catmull(pts, closed, n)


def blood(c, pts, ang=60):
    """A shape of dark blood, its rim burning."""
    c.poly(pts, GORE, GORE_D, ang=ang, ol=EMBER, olw=2.6)


def drop_of(c, x, y, s, ang=0):
    pts = smooth([(x, y - s * 1.5), (x + s * .62, y - s * .1), (x + s * .62, y + s * .62), (x, y + s), (x - s * .62, y + s * .62), (x - s * .62, y - s * .1)])
    blood(c, rot(pts, x, y, ang) if ang else pts)
    c.dot(x - s * .22, y + s * .22, s * .13, rgb('#ffb09a'))


def horned(c, cx, cy, s, fill=(GORE, GORE_D), eyes=rgb('#ffd84a')):
    """The head of a demon seen from the front."""
    for sg in (-1, 1):
        c.poly(smooth([(cx + sg * s * .30, cy - s * .42), (cx + sg * s * .82, cy - s * .62), (cx + sg * s * 1.02, cy - s * 1.22), (cx + sg * s * 1.24, cy - s * .62), (cx + sg * s * .92, cy - s * .12), (cx + sg * s * .50, cy - s * .06)]),
               rgb('#d8c49a'), rgb('#5a4630'), ang=90, olw=2.2)
    c.poly(smooth([(cx, cy - s * .72), (cx + s * .56, cy - s * .52), (cx + s * .66, cy + s * .02), (cx + s * .40, cy + s * .52), (cx, cy + s * .92), (cx - s * .40, cy + s * .52), (cx - s * .66, cy + s * .02), (cx - s * .56, cy - s * .52)]),
           fill[0], fill[1], ang=90, ol=EMBER, olw=2.4)
    for sg in (-1, 1):
        c.glow(cx + sg * s * .29, cy - s * .02, s * .42, eyes, .8)
        c.poly([(cx + sg * s * .10, cy + s * .10), (cx + sg * s * .50, cy - s * .20), (cx + sg * s * .44, cy + s * .10)], WHITE, eyes, ol=None)
    c.poly([(cx - s * .30, cy + s * .42), (cx + s * .30, cy + s * .42), (cx + s * .16, cy + s * .62), (cx - s * .16, cy + s * .62)], rgb('#140306'), rgb('#140306'), ol=None)
    for i in (-1.5, -.5, .5, 1.5):
        c.poly([(cx + s * (i * .15 - .06), cy + s * .42), (cx + s * (i * .15 + .06), cy + s * .42), (cx + s * i * .15, cy + s * .56)], rgb('#f0e4c4'), rgb('#f0e4c4'), ol=None)


def chain_round(c, cx, cy, r, n, size=7.0, gap=()):
    """Iron links in a circle, every other one seen on edge; gap: the links that are missing."""
    for k in list(range(1, n, 2)) + list(range(0, n, 2)):
        if k in gap:
            continue
        a = 2 * math.pi * k / n - math.pi / 2
        x, y = cx + r * math.cos(a), cy + r * math.sin(a)
        d = math.degrees(a) + 90
        ring = rot(ellipse_pts(x, y, size * 1.18, size * (.70 if k % 2 == 0 else .28), 24), x, y, d)
        c.line(ring + [ring[0]], rgb('#15161a'), 5.4)
        c.line(ring + [ring[0]], IRON, 2.8)
        c.line(ring[:9], rgb('#d4d6dc'), 1.2)


def g_bind(c, a):
    c.glow(50, 52, 46, EMBER, .55)
    horned(c, 50, 55, 22)
    chain_round(c, 50, 52, 36, 16)


def g_bloodarrow(c, a):
    c.glow(62, 38, 44, EMBER, .6)
    for off, ln in ((-13, 26), (13, 22)):
        c.stroke(rot([(50 + off, 62), (50 + off * .7, 62 + ln)], 50, 50, 45), GORE, 3.6, ol=GORE_D)
    blood(c, rot(smooth([(50, 6), (62, 34), (55, 44), (57, 70), (50, 92), (43, 70), (45, 44), (38, 34)], True, 5), 50, 50, 45), 20)
    c.line(rot([(50, 18), (50, 64)], 50, 50, 45), rgb('#ff9a80'), 2.2)
    drop_of(c, 26, 52, 6)
    drop_of(c, 48, 82, 5)


def g_drain(c, a):
    c.glow(34, 36, 34, EMBER, .5)
    for k, (w, col) in enumerate(((13, GORE_D), (8, GORE), (3, rgb('#ff9a80')))):
        for ph in (0, math.pi):
            pts = [(30 + 44 * t, 34 + 40 * t + 9 * math.sin(t * 7.5 + ph) * math.sin(math.pi * t)) for t in [i / 24 for i in range(25)]]
            c.stroke(pts, col, w * .62, ol=EMBER if k == 0 else None, olw=1.2)
    heart = [(30, 52), (12, 34), (14, 20), (24, 17), (30, 25), (36, 17), (46, 20), (48, 34)]
    blood(c, smooth(heart, True, 6), 70)
    c.dot(21, 27, 3.2, rgb('#ffb09a'))
    drop_of(c, 76, 78, 11)


def g_fury(c, a):
    for x, h, w in ((22, 54, 22), (78, 54, 22), (36, 74, 26), (64, 74, 26), (50, 84, 30)):
        flame(c, x, 88, h, w, (GORE_D, GORE, EMBER))
    horned(c, 50, 60, 25, (rgb('#e02a2a'), rgb('#5a0810')), rgb('#fff07a'))


def g_trade(c, a):
    c.glow(50, 50, 46, EMBER, .4)
    for turn in (0, 180):
        arc = [(50 + 36 * math.cos(math.radians(t)), 50 + 36 * math.sin(math.radians(t))) for t in range(-158, -38, 8)]
        arc = rot(arc, 50, 50, turn)
        tip = rot([(86, 44), (68, 33), (89, 20)], 50, 50, turn)
        c.stroke(arc, GORE, 7, ol=EMBER, olw=1.6)
        c.poly(tip, GORE, GORE_D, ol=EMBER, olw=2.0)
    horned(c, 34, 57, 11.5)
    c.poly(smooth([(66, 31), (76, 40), (78, 54), (76, 62), (56, 62), (54, 54), (56, 40)]), rgb('#8a1420'), rgb('#2a040a'), ol=EMBER, olw=1.8)      # his hood
    c.poly(smooth([(66, 39), (72, 47), (70, 58), (62, 58), (60, 47)]), rgb('#0c0204'), rgb('#0c0204'), ol=None)
    for sg in (-1, 1):
        c.dot(66 + sg * 2.8, 49, 1.5, rgb('#ffd84a'))


def g_ritual(c, a):
    c.glow(50, 70, 44, EMBER, .6)
    rim = ellipse_pts(50, 72, 37, 15, 48)
    c.stroke(rim + [rim[0]], EMBER, 3.0, ol=GORE_D)
    star = [(50 + 34 * math.cos(math.radians(-90 + 144 * i)), 72 + 13.5 * math.sin(math.radians(-90 + 144 * i))) for i in range(6)]
    c.line(star, EMBER, 1.8)
    blood(c, smooth([(50, 78), (34, 70), (30, 52), (38, 60), (36, 36), (46, 52), (50, 24), (55, 52), (65, 34), (62, 60), (71, 50), (66, 70)], True, 5), 90)
    drop_of(c, 26, 32, 5)
    drop_of(c, 74, 26, 4.4)
    drop_of(c, 50, 14, 4.4)


def g_serpents(c, a):
    c.glow(50, 50, 46, EMBER, .45)
    for m in (1, -1):
        def q(x, y, m=m):
            return (50 + m * (x - 50), y)
        body = catmull([q(24, 90), q(62, 80), q(66, 62), q(36, 52), q(30, 34), q(40, 22)], False, 9)
        n = len(body)
        c.line(body, EMBER, 13)
        for i in range(n - 1):
            c.line(body[i:i + 2], GORE_D, 10.5)
        c.line(body, GORE, 6)
        for i in range(3, n - 2, 4):
            c.dot(body[i][0], body[i][1], 1.9, GORE_D)
        c.poly(smooth([q(36, 28), q(24, 24), q(12, 32), q(16, 38), q(28, 40), q(40, 34)]), GORE, GORE_D, ol=EMBER, olw=2.2)
        c.dot(*q(26, 30), 2.6, rgb('#ffd84a'))
        c.line([q(12, 35), q(6, 38)], EMBER, 1.6)


GLYPHS = {
    0: ('steel', g_attack), 1: ('fire', g_firebolt), 2: ('life', g_healing), 3: ('light', g_lightning), 4: ('light', g_flash),
    5: ('magic', g_identify), 6: ('fire', g_firewall), 7: ('light', g_portal), 8: ('stone', g_stonecurse),
    9: ('blood', g_infravision), 10: ('magic', g_phasing), 11: ('light', g_manashield), 12: ('fire', g_fireball),
    13: ('holy', g_guardian), 14: ('light', g_chain), 15: ('fire', g_flamewave), 16: ('pact', g_serpents),
    17: ('pact', g_ritual), 18: ('light', g_nova), 19: ('magic', g_invis), 20: ('fire', g_inferno), 21: ('stone', g_golem),
    22: ('blood', g_rage), 23: ('magic', g_teleport), 24: ('fire', g_apoc), 25: ('light', g_ether), 26: ('steel', g_repair),
    27: ('light', g_recharge), 28: ('steel', g_disarm), 29: ('fire', g_elemental), 30: ('light', g_charged),
    31: ('holy', g_holybolt), 32: ('holy', g_resurrect), 33: ('magic', g_telekinesis), 34: ('life', g_healother),
    35: ('blood', g_bloodstar), 36: ('bone', g_bonespirit), 37: ('light', g_mana), 38: ('magic', g_magi),
    39: ('magic', g_jester), 40: ('light', g_lwall), 41: ('fire', g_immolation), 42: ('magic', g_warp),
    43: ('steel', g_reflect), 44: ('blood', g_berserk), 45: ('fire', g_ringoffire), 46: ('steel', g_search),
    47: ('fire', g_rune('red', 0)), 48: ('holy', g_rune('yellow', 1)), 49: ('light', g_rune('blue', 2)),
    50: ('fire', g_rune('orange', 3)), 51: ('stone', g_rune('grey', 4)),
    52: ('pact', g_bind), 53: ('pact', g_bloodarrow), 54: ('pact', g_drain), 55: ('pact', g_fury), 56: ('pact', g_trade),
}
