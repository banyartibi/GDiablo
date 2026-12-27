# Remake Town debug: print the cell map of a region of scratch/remake_town/town_inputs.json (written by
# the Town capture). Usage: remake_town_map.py <json> x0 x1 y0 y1 [h]. Legend: ~ blue floor (solid), B tall blue,
# # solid floor, T tall solid, L leaf (solidity 3), b/t walkable blue/tall, . walkable, W Wirt; "h" prints heights.
import json, colorsys, sys
d = json.load(open(sys.argv[1]))
g = d['grid']; s = d['solid']; st = d['stats']
x0, x1, y0, y1 = [int(v) for v in sys.argv[2:6]]
mode = sys.argv[6] if len(sys.argv) > 6 else 'type'

def blue(c):
    hh, ss, vv = colorsys.rgb_to_hsv(*c)
    return 0.5 <= hh <= 0.72 and ss >= 0.12

print('    ' + ''.join(str(x % 10) for x in range(x0, x1)))
for y in range(y0, y1):
    row = ''
    for x in range(x0, x1):
        i = y * 112 + x
        p = st.get(str(g[i]))
        if p is None:
            row += '?'; continue
        b = blue(p['floor']); t = p['tall']; so = s[i]
        if mode == 'h':
            row += '%d' % min(9, p['h'] // 32) if p['h'] > 32 else ('-' if so == 2 else '.')
            continue
        if (x, y) == (11, 53): ch = 'W'
        elif so == 2 and b and not t: ch = '~'
        elif so == 2 and b and t: ch = 'B'
        elif so == 2 and t: ch = 'T'
        elif so == 2: ch = '#'
        elif so == 3: ch = 'L'
        elif b: ch = 'b'
        elif t: ch = 't'
        elif so == 0: ch = ' '
        else: ch = '.'
        row += ch
    print('%3d ' % y + row)
