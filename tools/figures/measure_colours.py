"""Measures how the original recolours its monsters and writes tools/figures/colours.py: per figure and per recolour
channel the mean colours of the original's colour ramps, in the type the figure is painted after and in each variant (or
named unique).

Needs the player's own game data on this machine: the 1x sprites of scripts/export_raw_sprites.sh and, in its folder _trn/,
the colour tables (<table>_<folder>.trn, u_<unique's table>.trn) and l1.pal; and the figures baked once (scratch/figures/). Only the mean colours leave it, no picture (Rule #12).

    measure_colours.py <raw_sprites folder>"""
import glob
import json
import os
import re
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
RAMPS = {'blu8': (128, 8), 'red8': (136, 8), 'yel8': (144, 8), 'org8': (152, 8), 'beige': (160, 16), 'blue': (176, 16), 'yellow': (192, 16), 'orange': (208, 16), 'red': (224, 16), 'gray': (240, 16)}
RAW = sys.argv[1].rstrip('/') + '/'
PAL = np.frombuffer(open(RAW + '_trn/l1.pal', 'rb').read(), np.uint8).reshape(256, 3)
LUT = {tuple(PAL[i]): i for i in [*range(128), *range(255, 127, -1)]}          # monsters use the upper half: it wins


def table(name):
    if not name:
        return np.arange(256)
    if '\\' in name:
        folder, b = name.split('\\\\')
        name = b + '_' + folder
    t = np.frombuffer(open(RAW + '_trn/' + name + '.trn', 'rb').read(), np.uint8)[:256].copy()
    t[t == 255] = 0
    return t


def histogram(stem):
    h = np.zeros(256)
    for f in sum([sorted(glob.glob(RAW + 'monsters_%s%s/g[0246]_f*.png' % (stem, a)))[::3] for a in 'wa'], []):
        a = np.array(Image.open(f).convert('RGBA'))
        c, n = np.unique(a[a[..., 3] > 0][:, :3], axis=0, return_counts=True)
        for u, k in zip(c, n):
            i = LUT.get(tuple(u))
            h[i if i is not None else 128 + np.abs(PAL[128:].astype(int) - u).sum(1).argmin()] += k
    h[0] = 0
    return h


def mean(h, t):
    return (h[:, None] * (PAL[t] / 255.) ** 2.2).sum(0) / max(h.sum(), 1)


def keys(h, ramps, base, other):
    """[channel, the original's mean colour of one of its colour ramps in the type the figure is painted after, the same
    ramp's in the other type] (sRGB): the shader turns what is painted near the first into the second."""
    out = []
    for ch, rs in enumerate(ramps):
        for r in rs:
            m = np.zeros(256)
            m[RAMPS[r][0]:sum(RAMPS[r])] = 1
            if (h * m).sum() > .02 * h.sum():
                out.append((ch, *(tuple(round(float(x), 3) for x in mean(h * m, t) ** (1 / 2.2)) for t in (base, other))))
    return out


def differs(a, b):
    return max(abs(x - y) for k, l in zip(a, b) for x, y in zip(k[2], l[2])) > .02 if a else False


def main():
    src = open(ROOT + '/DevilutionX/Source/monstdat.cpp', encoding='utf8').read()
    types = re.findall(r'^/\* (MT_\w+),? *\*/ \{ P_\("monster", "[^"]*"\),\s*"([^"]+)",\s*(?:nullptr|"[^"]*"),\s*(?:nullptr|"([^"]*)")', src, re.M)
    number = {t[0]: i for i, t in enumerate(types)}
    uniques = [(number[a], n, t) for a, n, t in re.findall(r'^\{ (MT_\w+),\s*P_\("monster", "([^"]+)"\),\s*"(\w+)"', src, re.M)]
    groups = re.findall(r'^\t&"(\w+)": \[(\d+), (\d+),', open(ROOT + '/godot_d1_3d/scripts/remake/monster/monster_families.gd').read(), re.M)
    v, u = {}, {}
    for name, a, b in groups:
        meta = json.load(open(ROOT + '/scratch/figures/%s.json' % name))['meta']
        h = histogram(meta['raw'])
        base = table(types[int(a)][2])
        for i in range(int(a), int(b) + 1):
            own = table(types[i][2])
            t = keys(h, meta.get('ramps', []), base, own)
            if differs(t, keys(h, meta.get('ramps', []), base, base)):
                v.setdefault(name, {})[i] = t
            for k, n, tr in uniques:
                if k == i:
                    w = keys(h, meta.get('ramps', []), base, table('u_' + tr)[own])
                    if differs(w, t):
                        u.setdefault(name, {})[n] = w
    with open(HERE + '/colours.py', 'w') as o:
        o.write('"""Written by measure_colours.py: how the variants (engine monster type) and the named uniques of each figure are recoloured:\n(recolour channel, a mean colour of the type the figure is painted after, what it becomes)."""\n')
        for title, d in (('VARIANTS', v), ('UNIQUES', u)):
            o.write('\n%s = {\n' % title)
            for name in d:
                o.write('    %r: {\n%s    },\n' % (name, ''.join('        %r: %r,\n' % (k, x) for k, x in d[name].items())))
            o.write('}\n')
    print(len(types), 'types,', sum(map(len, v.values())), 'variants,', sum(map(len, u.values())), 'uniques')


if __name__ == '__main__':
    main()
