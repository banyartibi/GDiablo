"""Sculpts and poses figures into scratch/figures/. bake.py [--jobs N] [--draft] [name or prefix* ...] ; no name = all.
scripts/bake_figures.sh runs this and packs the result into assets/figures/; level objects go to assets/objects/."""
from fnmatch import fnmatch
import importlib
import multiprocessing as mp
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import colours  # noqa: E402
import pose  # noqa: E402

OBJECTS = ['objects_stone', 'objects_wood', 'objects_bodies', 'objects_light', 'objects_quest', 'objects_statues', 'objects_checkpoint']      # level objects (thing.py)
MODULES = ['heroes', 'town', 'monsters_cathedral', 'monsters_catacombs', 'monsters_caves', 'monsters_hell', 'monsters_hive', 'monsters_crypt', 'pact']


def registry():
    out = {}
    for m in MODULES + OBJECTS:
        if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), m + '.py')):
            for k, fn in (lambda k: k.OBJECTS if m in OBJECTS else k.FIGURES)(importlib.import_module(m)).items():
                out[k] = (m, fn)
    return out


def _check_maps(fig):
    """Warns when a map named in the meta (skin/armour/emissive, pipeline contract §1) is not on disk yet."""
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'godot_d1_3d')
    for key, val in fig.meta.items():
        if isinstance(val, str) and val.startswith('res://assets/figures/') and val.endswith('.png'):
            if not os.path.exists(os.path.join(root, val[len('res://'):])):  # res://assets/... is godot_d1_3d/assets/...
                print('WARNING %s: %s (%s) not baked yet, the slot falls back to vertex paint' % (fig.name, key, val), flush=True)


def one(a):
    name, draft = a
    m, fn = registry()[name]
    fig = fn()
    if m in OBJECTS:
        fig.save()
        return name
    for key, table in (('variants', colours.VARIANTS), ('uniques', colours.UNIQUES)):
        if name in table:
            fig.meta[key] = {str(k): v for k, v in table[name].items()}
    for key, e in fig.anims.items():
        if key.split('|')[0] in ('WALK', 'CHARGE'):
            e['travel'] = pose.travel(fig, key)
    _check_maps(fig)
    fig.save()
    return name


def main():
    args = sys.argv[1:]
    jobs = 8
    if '--jobs' in args:
        i = args.index('--jobs')
        jobs = int(args[i + 1])
        del args[i:i + 2]
    draft = '--draft' in args
    args = [a for a in args if a != '--draft']
    reg = registry()
    names = [n for n in reg if not args or any(fnmatch(n, a) or reg[n][0] == a for a in args)]
    if not names:
        sys.exit('no such figure: ' + ' '.join(args))
    if len(names) == 1:
        one((names[0], draft))
    else:
        with mp.Pool(min(jobs, len(names))) as p:
            for _ in p.imap_unordered(one, [(n, draft) for n in names]):
                pass
    print('names: ' + ' '.join(('objects/' if reg[n][0] in OBJECTS else '') + n for n in names))


if __name__ == '__main__':
    os.environ.setdefault('OMP_NUM_THREADS', '1')
    main()
