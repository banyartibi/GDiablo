#!/usr/bin/env python3
""".venv/bin/python tools/test_blender.py - checks the way from Blender to tools/figures/ on a small model. Needs Blender (tools/figures/blend.py)."""
import pathlib
import sys
import tempfile
import unittest

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / 'figures'))
import blend
from sculpt import PATTERN, Fig
from thing import Thing

MODEL = '''
import bpy, kit
red = kit.material('metal', (.8, .2, .1), .3, .9, .5, tint=2)
nose = kit.box('Nose', (0, -.4, .5), (.05, .05, .05), red)          # in front of the face
hand = kit.box('Hand', (-.4, 0, .5), (.05, .05, .05), red)          # the right hand
hand.scale = (1, -1, 1)                                             # mirrored: its faces must still look out
hand['bone'] = 'b'
arm = kit.box('Arm', (0, 0, .5), (.1, .1, .5), kit.material('stone', (.5, .5, .5)))
for name, up in (('a', 0), ('b', 1)):
    g = arm.vertex_groups.new(name=name)
    g.add([v.index for v in arm.data.vertices if (v.co.z > 0) == bool(up)], 1.0, 'ADD')
nose.vertex_groups.new(name='a').add(range(8), 1.0, 'ADD')
hidden = kit.box('Hidden', (5, 5, 5), (1, 1, 1))
hidden.hide_render = True
'''

MODEL_UV = '''
import bpy, kit
o = kit.box('Card', (0, 0, .5), (.1, .1, .01), kit.material('cloth', (.5, .5, .5)))
me = o.data
ul = me.uv_layers.new(name='UVMap')
for poly in me.polygons:
    for i in poly.loop_indices:
        co = me.vertices[me.loops[i].vertex_index].co
        ul.data[i].uv = (co.x * 5 + .5, co.y * 5 + .5)
'''


class Blender(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.TemporaryDirectory()
        cls.model = str(pathlib.Path(cls.dir.name) / 'model.py')
        pathlib.Path(cls.model).write_text(MODEL)
        cls.p = {p['name']: p for p in blend.pieces(cls.model)}

    @classmethod
    def tearDownClass(cls):
        cls.dir.cleanup()

    def test_what_is_hidden_stays_out(self):
        self.assertEqual(sorted(self.p), ['Arm', 'Hand', 'Nose'])

    def test_the_face_looks_to_minus_z_and_the_right_hand_is_at_plus_x(self):
        np.testing.assert_allclose(self.p['Nose']['v'].mean(0), [0, .5, -.4], atol=1e-5)
        np.testing.assert_allclose(self.p['Hand']['v'].mean(0), [.4, .5, 0], atol=1e-5)

    def test_faces_look_out_and_edges_stay_hard(self):
        for p in self.p.values():
            self.assertEqual((len(p['v']), len(p['f'])), (24, 12))
            v, f = p['v'], p['f']
            n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
            self.assertTrue(((n * (v[f].mean(1) - v.mean(0))).sum(1) > 0).all())
            self.assertTrue(((n * p['n'][f[:, 0]]).sum(1) > 0).all())

    def test_the_material_comes_along(self):
        p = self.p['Nose']
        np.testing.assert_allclose(p['c'][0], [.8, .2, .1], atol=1e-3)
        np.testing.assert_allclose([p['rough'], p['metal'], p['glow']], [.3, .9, .5], atol=1e-5)
        self.assertEqual((p['kind'], p['tint']), ('metal', 2))

    def test_what_is_covered_is_darker(self):
        a = self.p['Arm']
        self.assertGreater(a['a'].min(), .95)                       # nothing near it
        self.assertLessEqual(max(p['a'].max() for p in self.p.values()), 1)

    def test_a_figure_gets_its_weights(self):
        fig = Fig('t', {'a': (0, 0, 0), 'b': (0, .5, 0)}, {'a': None, 'b': 'a'}).blend(self.model)
        W, V = np.concatenate(fig.W), np.concatenate(fig.V)
        np.testing.assert_allclose(W.sum(1), 1)
        self.assertTrue((W[V[:, 1] > .9][:, 1] == 1).all())         # the upper end of the arm
        self.assertTrue((W[V[:, 0] > .3][:, 1] == 1).all())         # the hand, by its property
        self.assertEqual(np.concatenate(fig.T)[:, 2].sum(), 48)     # Nose and Hand follow the third channel

    def test_a_level_object_takes_one_part_of_it(self):
        T = Thing('t').blend(self.model, 'Arm', keep=True, k=2, at=(0, 1, 0))
        f = T.parts[0]['fig']
        self.assertEqual(len(f.V), 1)
        self.assertEqual(T.parts[0]['low'], {0})
        np.testing.assert_allclose([f.V[0].min(0), f.V[0].max(0)], [[-.2, 1, -.2], [.2, 3, .2]], atol=1e-5)
        self.assertEqual(f.M[0][0, 3], PATTERN['stone'] / 16)

    def test_no_uv_layer_means_no_uv_key(self):
        for p in self.p.values():
            self.assertNotIn('uv', p)

    def test_uv_comes_along_when_the_mesh_has_it(self):
        m = str(pathlib.Path(self.dir.name) / 'uv_model.py')
        pathlib.Path(m).write_text(MODEL_UV)
        p = blend.pieces(m)[0]
        self.assertEqual(p['uv'].shape, (len(p['v']), 2))
        self.assertGreaterEqual(p['uv'].min(), -1e-6)   # float32 in Blender: -0.1 * 5 + 0.5 is one ulp under 0
        self.assertLessEqual(p['uv'].max(), 1.0 + 1e-6)
        fig = Fig('u', {'o': (0, 0, 0)}, {'o': None}).blend(m)
        self.assertIsNotNone(fig.U[0])


if __name__ == '__main__':
    unittest.main()
