"""The example model (it is in no level): an anvil on a block of oak. ./scripts/show_blend.sh anvil shows it in the game's look.
It looks to -y as every model does; the horn is at its right hand (-x)."""
import math

import kit

STEEL = kit.material('metal', (.42, .43, .47), .42, .7)
FACE = kit.material('metal', (.62, .63, .66), .28, .8, name='metal_face')
OAK = kit.material('wood', (.40, .27, .16), .85)
IRON = kit.material('metal', (.20, .19, .20), .60, .5, name='metal_band')


def loft(name, rings, mat):
    """A skin over rings of points, closed at both ends; every ring has as many points, counterclockwise seen from the last one."""
    n = len(rings[0])
    f = [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(len(rings) - 1) for j in range(n)]
    f += [tuple(reversed(range(n))), tuple((len(rings) - 1) * n + j for j in range(n))]
    return kit.mesh(name, [p for r in rings for p in r], f, mat)


def circle(r, z, sides):
    return [(r * math.cos(2 * math.pi * j / sides), r * math.sin(2 * math.pi * j / sides), z) for j in range(sides)]


def square(x, y, z):
    return [(-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]


block = loft('Block', [circle(.235, 0, 14), circle(.222, .15, 14), circle(.215, .30, 14)], OAK)
kit.modifier(block, 'BEVEL', width=.014, segments=2, limit_method='ANGLE')
for z in (.07, .235):
    band = loft('Band', [circle(.246 - z * .06, z - .018, 20), circle(.246 - z * .06, z + .018, 20)], IRON)
    kit.modifier(band, 'BEVEL', width=.004, limit_method='ANGLE')

body = loft('Body', [square(.165, .105, .30), square(.160, .100, .335), square(.085, .062, .385), square(.080, .060, .430),
                     square(.150, .078, .490), square(.155, .080, .545)], STEEL)
kit.modifier(body, 'BEVEL', width=.012, segments=2)
top = kit.box('Face', (.012, 0, .553), (.170, .082, .012), FACE)
hole = kit.box('Hole', (.135, 0, .55), (.014, .014, .06))
kit.modifier(top, 'BEVEL', width=.004)
kit.cut(top, hole)

# the horn: rings that grow smaller to the right hand and lift a little
horn = loft('Horn', [[(-x, r * math.cos(a) * .95, .515 + up + r * math.sin(a) * .62) for a in (2 * math.pi * j / 12 for j in range(12))]
                     for x, r, up in ((.13, .078, 0), (.19, .070, .003), (.25, .054, .010), (.30, .034, .018), (.335, .010, .027))], STEEL)
for p in horn.data.polygons:
    p.use_smooth = True
