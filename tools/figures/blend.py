"""Models made in Blender for the level objects and figures: runs tools/blender/kit.py and hands over what it wrote.

  Thing('anvil', 'left', tris=1500).blend('anvil')             a level object from tools/blender/models/anvil.py (or .blend)
  T.part('Lid', poses=...).blend('chest', 'Lid')               of the same model only the objects or the collection called Lid
  fig.blend('pauldron')                                        on a figure: vertex groups called like its bones carry the weights, or the
                                                               object has a property "bone" and follows that one

The paint is the one of the sculpted parts (sculpt.paint_kind); space and materials: see kit.py. Blender: $BLENDER_BIN, or `blender`.
"""
import functools
import os
import shutil
import subprocess
import sys
import tempfile

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.normpath(os.path.join(HERE, '..', 'blender', 'kit.py'))
MODELS = os.path.join(os.path.dirname(KIT), 'models')


def blender():
    b = os.environ.get('BLENDER_BIN') or shutil.which('blender') or os.path.expanduser('~/.local/bin/blender')
    if not os.path.exists(b):
        sys.exit('no Blender: put 5.2 LTS from https://www.blender.org/download/lts/ on the PATH or set BLENDER_BIN')
    return b


def find(model):
    for p in (model, os.path.join(MODELS, model + '.py'), os.path.join(MODELS, model + '.blend')):
        if os.path.isfile(p):
            return os.path.abspath(p)
    sys.exit('no such Blender model: ' + model)


_scene = {}                       # model -> where its scene is to be kept


def save(model, path):
    """The scene of a model script is kept as this .blend when it is run: to look at it, or to go on by hand."""
    _scene[model] = path


@functools.lru_cache(None)
def pieces(model):
    """Everything of a model, a list of dicts (kit.pieces())."""
    with tempfile.TemporaryDirectory() as d:
        out = os.path.join(d, 'model.npz')
        r = subprocess.run([blender(), '-b', '--factory-startup', '--python-exit-code', '1', '-P', KIT, '--', find(model), out] + ([_scene[model]] if model in _scene else []),
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if r.returncode or not os.path.exists(out):
            sys.exit('Blender failed on %s:\n%s' % (model, r.stdout[-3000:]))
        with np.load(out) as z:
            got = [{k.partition('_')[2]: z[k] for k in z.files if k.startswith('%d_' % i)} for i in range(int(z['count']))]
    return [{k: x.item() if x.ndim == 0 else x for k, x in p.items()} for p in got]


def pick(model, only=None):
    ps = [p for p in pieces(model) if only is None or only in (p['collection'], p['name'].split('.')[0])]
    if not ps:
        sys.exit('nothing called %s in the Blender model %s' % (only, model))
    return ps
