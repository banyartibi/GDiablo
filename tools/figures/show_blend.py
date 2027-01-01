"""A picture of a Blender model in the game's look; run by scripts/show_blend.sh."""
import argparse
import json
import os
import subprocess

from PIL import Image

import blend
from thing import DIR, Thing

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
OUT = os.path.join(REPO, 'scratch', 'blender')


def main():
    a = argparse.ArgumentParser()
    a.add_argument('model')
    a.add_argument('--tris', type=int, default=3000)
    a.add_argument('--turns', default='0,90,180,270')
    a.add_argument('--k', type=int, default=5, help='pixels of the picture for one of the original')
    a = a.parse_args()
    name = os.path.splitext(os.path.basename(a.model))[0]
    os.makedirs(OUT, exist_ok=True)
    src = blend.find(a.model)
    if src.endswith('.py'):
        blend.save(a.model, os.path.join(OUT, name + '.blend'))
    T = Thing('draft_' + name, 'cam', tris=a.tris)
    T.blend(a.model)
    T.save()
    subprocess.run([os.environ['GODOT_BIN'], '--headless', '--path', os.path.join(REPO, 'godot_d1_3d'), '-s', 'res://scripts/tools/pack_figures.gd', '--',
                    '--to=' + OUT, 'objects/draft_' + name], check=True)
    turns = [float(t) for t in a.turns.split(',')]
    jobs = [dict(file=os.path.join(OUT, 'objects', 'draft_%s.res' % name), out='%s_%d' % (name, i), turn=t) for i, t in enumerate(turns)]
    lst = os.path.join(DIR, 'draft_%s_jobs.json' % name)
    with open(lst, 'w') as f:
        json.dump(jobs, f)
    subprocess.run([os.path.join(REPO, 'scripts', 'show_figures.sh'), '--list=' + lst, '--out=' + os.path.join(OUT, 'f'), '--k=%d' % a.k, '--tall=60'], check=True)
    pics = [Image.open(os.path.join(OUT, 'f', j['out'] + '.png')).convert('RGBA') for j in jobs]
    boxes = [p.getbbox() for p in pics]
    if None in boxes:
        raise SystemExit('nothing to be seen: is the model near the origin?')
    x0, y0, x1, y1 = (f(b[i] for b in boxes) for i, f in enumerate((min, min, max, max)))
    sheet = Image.new('RGB', ((x1 - x0 + 12) * len(pics), y1 - y0 + 12), (84, 82, 80))
    for i, p in enumerate(pics):
        p = p.crop((x0, y0, x1, y1))
        sheet.paste(p, (i * (x1 - x0 + 12) + 6, 6), p)
    out = os.path.join(OUT, name + '.png')
    sheet.save(out)
    print(out)


if __name__ == '__main__':
    main()
