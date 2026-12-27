"""Original | ours, side by side, for the eye. The originals come from the local export (scripts/export_raw_sprites.sh) and
the sheets go to scratch/figures/look/: they are never committed (engine invariant #12).

  compare.py [--k 3] [--zoom 2] [--cells SPEC] name ...

A figure names its original in its meta: {"raw": folder stem with the engine's letters left out, "frames": [6], "strike"}.
SPEC: comma list of <action><direction>[@t], action S stand, W walk, A attack, H hit, D death, X special; t 0..1, or w wind-up,
s strike. Default: S0,S2,S5,W6@0,W0@.5,A0@w,A0@s,A3@s,H1@.4,D0@1
"""
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..'))
FIG = os.path.join(REPO, 'scratch', 'figures')
RAW = os.environ.get('RAW_SPRITES', os.path.join(REPO, 'scratch', 'raw_sprites'))
ACT = {'S': ('STAND', 'n', 0), 'W': ('WALK', 'w', 1), 'A': ('ATTACK', 'a', 2), 'H': ('GOTHIT', 'h', 3), 'D': ('DEATH', 'd', 4), 'X': ('SPECIAL', 's', 5)}
B = 160


def raw_frame(meta, act, d, t):
    letter, n = ACT[act][1], meta['frames'][ACT[act][2]]
    names = meta['raw'] if isinstance(meta['raw'], dict) else None
    if names is not None:
        folder, d = names.get(ACT[act][0], names.get('STAND')), (0 if meta.get('one_dir') else d)
        n = len([f for f in os.listdir(os.path.join(RAW, folder)) if f.startswith('g%d_' % d)]) if folder else 0
    else:
        if letter == 'n':
            letter, n, t = 'a', 1, 0        # the stand was not exported; an attack starts from it
        folder = 'monsters_' + meta['raw'] + letter
    if not n:
        return None
    if t in ('w', 's'):
        k = max(meta.get('strike', n // 2) - 1, 0)
        i = k if t == 's' else max(int(k * .55), 0)
    else:
        i = int(round(t * (n - 1))) if act != 'W' else int(t * n) % n
    p = os.path.join(RAW, folder, 'g%d_f%03d.png' % (d, min(i, n - 1)))
    return Image.open(p).convert('RGBA') if os.path.exists(p) else None


def ours_t(anims, act, t):
    if t not in ('w', 's'):
        return t
    k = anims.get(ACT[act][0], {}).get('action_key', .5)
    k = k if k > 0 else .5
    return k if t == 's' else k * .55


def main():
    args = sys.argv[1:]
    opt = {'--k': '4', '--zoom': '3', '--cells': 'S0,S2,S5,W6@0,W0@.5,A0@w,A0@s,A3@s,H1@.4,D0@1', '--out': '', '--cols': '5', '--crop': '20,140,40,160'}
    for o in list(opt):
        if o in args:
            i = args.index(o)
            opt[o] = args[i + 1]
            del args[i:i + 2]
    look = os.path.join(FIG, 'look')
    os.makedirs(look, exist_ok=True)
    cells = []
    for c in opt['--cells'].split(','):
        a, _, t = c.partition('@')
        cells.append((a[0], int(a[1]), t if t in ('w', 's') else float(t or 0)))
    jobs, rows = [], []
    for n in args:
        name, _, tint = n.partition(':')
        head = json.load(open(os.path.join(FIG, name + '.json')))
        for i, (a, d, t) in enumerate(cells):
            table = ACT[a][0] if ACT[a][0] in head['anims'] else 'ATTACK' if a == 'X' else 'STAND'
            jobs.append({'id': name, 'out': '%s_%d' % (name, i), 'dir': d, 'table': table, 't': ours_t(head['anims'], a, t), 'scale': head['meta'].get('scale', 1.0)})
        rows.append((name, head))
    lst = os.path.join(look, 'jobs.json')
    json.dump(jobs, open(lst, 'w'))
    run = os.environ.get('SHOW', '').split() or [os.path.join(REPO, 'scripts', 'show_figures.sh')]
    subprocess.run(run + ['--list=' + lst, '--out=' + os.path.join(look, 'f'), '--k=' + opt['--k']], check=True, stdout=subprocess.DEVNULL)
    z = int(opt['--zoom'])
    x0, x1, y0, y1 = (int(v) for v in opt['--crop'].split(','))
    w, h = (x1 - x0) * z, (y1 - y0) * z
    cols = min(int(opt['--cols']), len(cells))
    lines = (len(cells) + cols - 1) // cols
    S = Image.new('RGB', (cols * w, len(rows) * lines * (2 * h + 6)), (72, 70, 68))
    dr = ImageDraw.Draw(S)
    for r, (name, head) in enumerate(rows):
        for i, (a, d, t) in enumerate(cells):
            x, y = (i % cols) * w, (r * lines + i // cols) * (2 * h + 6)
            im = raw_frame(head['meta'], a, d, t) if 'raw' in head['meta'] else None
            if im is not None:
                c = Image.new('RGBA', (B, B))
                c.paste(im, ((B - im.width) // 2, B - im.height), im)
                c = c.crop((x0, y0, x1, y1)).resize((w, h), Image.NEAREST)
                S.paste(c, (x, y), c)
            p = Image.open(os.path.join(look, 'f', '%s_%d.png' % (name, i))).convert('RGBA')
            k = p.width // B
            c = p.crop((x0 * k, y0 * k, x1 * k, y1 * k)).resize((w, h), Image.LANCZOS)
            S.paste(c, (x, y + h), c)
            dr.text((x + 3, y + 2), '%s %s%d' % (name if i == 0 else '', a, d), fill=(255, 220, 120))
    out = opt['--out'] or os.path.join(look, 'sheet.png')
    S.save(out)
    print(out, S.size)


if __name__ == '__main__':
    main()
