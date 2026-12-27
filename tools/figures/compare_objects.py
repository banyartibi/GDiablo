"""Level objects, original | ours, for the eye and the colour grade. Local only (engine invariant #12).

  compare_objects.py [--zoom 3] [--k 3] [--cols 6] [--out file] name[:state[:turn]] ...

A Thing names its originals in raw = (sprite, {"state" or "state/turn": picture number}). Prints the mean colours of both pictures
(the original's black shadow left out) and the grade (saturation, gain) that would bring ours to the original's."""
import json
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..'))
OBJ = os.path.join(REPO, 'scratch', 'figures', 'objects')
RAW = os.environ.get('RAW_SPRITES', os.path.join(REPO, 'scratch', 'raw_sprites'))
B = 160


def raw(sprite, n):
    p = os.path.join(RAW, 'objects_' + sprite, 'g0_f%03d.png' % (n - 1))
    if not os.path.exists(p):
        return None
    im = Image.open(p).convert('RGBA')
    c = Image.new('RGBA', (B, B + 60))
    c.paste(im, ((B - im.width) // 2, B + 60 - im.height - 20), im)
    return c


def mean(im):
    a = np.asarray(im.convert('RGBA'), float)
    m = (a[..., 3] > 200) & (a[..., :3].sum(-1) > 36)
    return a[m][:, :3].mean(0) / 255 if m.any() else np.zeros(3)


def main():
    args = sys.argv[1:]
    opt = {'--zoom': '3', '--k': '3', '--cols': '6', '--out': os.path.join(OBJ, 'sheet.png')}
    for o in list(opt):
        if o in args:
            i = args.index(o)
            opt[o] = args[i + 1]
            del args[i:i + 2]
    jobs, cells = [], []
    for a in args:
        name, _, rest = a.partition(':')
        head = json.load(open(os.path.join(OBJ, name + '.json')))
        r = head['meta'].get('raw')
        looks = [rest] if rest else list(r[1]) if r else ['%d' % i for i in range(head['states'])]
        for l in looks:
            st, _, turn = l.replace(':', '/').partition('/')
            jobs.append({'object': name, 'out': '%s_%d' % (name, len(jobs)), 'state': int(st), 'turn': float(turn or 0)})
            cells.append((name, l, raw(r[0], r[1][l]) if r and l in r[1] else None))
    lst = os.path.join(OBJ, 'jobs.json')
    json.dump(jobs, open(lst, 'w'))
    subprocess.run([os.path.join(REPO, 'scripts', 'show_figures.sh'), '--list=' + lst, '--out=' + os.path.join(OBJ, 'f'), '--k=' + opt['--k'], '--tall=60'], check=True, stdout=subprocess.DEVNULL)
    z, cols = float(opt['--zoom']), int(opt['--cols'])
    pics = []
    for (name, l, o), j in zip(cells, jobs):
        us = Image.open(os.path.join(OBJ, 'f', j['out'] + '.png')).convert('RGBA')
        k = us.width // B
        boxes = [b for b in ((o.getbbox() if o else None), tuple(v / k for v in us.getbbox())) if b]
        x0, y0 = max(min(b[0] for b in boxes) - 2, 0), max(min(b[1] for b in boxes) - 2, 0)
        x1, y1 = min(max(b[2] for b in boxes) + 2, B), min(max(b[3] for b in boxes) + 2, B + 60)
        w, h = int((x1 - x0) * z), int((y1 - y0) * z)
        c = Image.new('RGB', (w * (2 if o else 1) + 4, h + 14), (84, 82, 80))
        if o:
            t = o.crop((int(x0), int(y0), int(x1), int(y1))).resize((w, h), Image.NEAREST)
            c.paste(t, (0, 14), t)
        t = us.crop((int(x0 * k), int(y0 * k), int(x1 * k), int(y1 * k))).resize((w, h), Image.LANCZOS)
        c.paste(t, (w if o else 0, 14), t)
        ImageDraw.Draw(c).text((2, 1), '%s %s' % (name, l), fill=(255, 220, 120))
        pics.append(c)
        if o:
            a, b = mean(o), mean(us)
            la, lb = a @ [.3, .59, .11], b @ [.3, .59, .11]
            print('%-20s %-6s original %s ours %s  gain x%.2f  sat %.2f -> %.2f' % (name, l, (a * 255).astype(int), (b * 255).astype(int), la / max(lb, 1e-3), np.ptp(b) / max(lb, 1e-3), np.ptp(a) / max(la, 1e-3)))
    W = 1800
    x = y = line = 0
    pos = []
    for p in pics:
        if x + p.width > W and x:
            x, y, line = 0, y + line + 8, 0
        pos.append((x, y))
        x, line = x + p.width + 8, max(line, p.height)
    S = Image.new('RGB', (W, y + line), (60, 58, 56))
    for p, q in zip(pics, pos):
        S.paste(p, q)
    S.save(opt['--out'])
    print(opt['--out'], S.size)


if __name__ == '__main__':
    main()
