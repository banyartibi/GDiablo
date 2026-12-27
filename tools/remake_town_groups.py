# Remake Town debug: stats of every solid group that holds blue floor pieces (size, blue floor, tall, tall blue,
# thickness, bbox), as town_layout.classify() sees them. The ROOF flag mirrors the classify() roof rules:
#   - the thickness rule: 9+ cells and inner share >= 0.25;
#   - the _solid_block() fallback: a 3x3..8x8 block, 85% solid, or 75% solid with a blue-floor roof core
#     (4+ floor-height blue cells and 8+ tall cells -- Gillian's house, R-2).
# The rock rule runs first, as in classify(): a group that is mostly tall blue never gets the flag.
# Usage: remake_town_groups.py <town_inputs.json>.
import json, colorsys, sys
d = json.load(open(sys.argv[1]))
g = d['grid']; s = d['solid']; st = d['stats']
N = 112

def blue(c):
    hh, ss, vv = colorsys.rgb_to_hsv(*c)
    return 0.5 <= hh <= 0.72 and ss >= 0.12

tall = [0] * (N * N); bl = [0] * (N * N)
for i in range(N * N):
    p = st.get(str(g[i]))
    if p is None: continue
    tall[i] = 1 if p['tall'] else 0
    bl[i] = 1 if blue(p['floor']) else 0
bf = [1 if s[i] == 2 and bl[i] and not tall[i] else 0 for i in range(N * N)]
body = [1 if s[i] == 2 and (tall[i] or bf[i]) else 0 for i in range(N * N)]

def nb(i):
    x, y = i % N, i // N
    o = []
    if x > 0: o.append(i - 1)
    if x < N - 1: o.append(i + 1)
    if y > 0: o.append(i - N)
    if y < N - 1: o.append(i + N)
    return o

seen = [0] * (N * N)
for i in range(N * N):
    if not body[i] or seen[i]: continue
    grp = [i]; seen[i] = 1; k = 0
    while k < len(grp):
        j = grp[k]; k += 1
        for m in nb(j):
            if body[m] and not seen[m]:
                seen[m] = 1; grp.append(m)
    b = sum(bf[j] for j in grp)
    if b == 0: continue
    t = sum(tall[j] for j in grp)
    tb = sum(1 for j in grp if tall[j] and bl[j])
    inner = sum(1 for j in grp if len(nb(j)) == 4 and all(body[m] for m in nb(j)))
    xs = [j % N for j in grp]; ys = [j // N for j in grp]
    roof = len(grp) >= 9 and inner / len(grp) >= 0.25
    is_rocks = t > 0 and t >= b and tb >= 0.8 * t   # classify() catches rocks before the roof rules
    w = max(xs) - min(xs) + 1; h = max(ys) - min(ys) + 1
    if not is_rocks and not roof and 3 <= w <= 8 and 3 <= h <= 8:
        filled = sum(s[y * N + x] == 2 for y in range(min(ys), max(ys) + 1) for x in range(min(xs), max(xs) + 1))
        if filled * 100 >= 85 * w * h or (b >= 4 and t >= 8 and filled * 4 >= 3 * w * h):
            roof = True   # _solid_block() in town_layout.gd
    print('size %4d blue_floor %4d tall %4d tall_blue %4d inner %.2f bbox (%d,%d)-(%d,%d) %s' % (
        len(grp), b, t, tb, inner / len(grp), min(xs), min(ys), max(xs), max(ys), 'ROOF' if roof else ''))