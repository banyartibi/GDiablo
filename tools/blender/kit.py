"""Runs inside Blender: opens a model and writes it out for tools/figures/blend.py, which starts this.

  blender -b --factory-startup -P tools/blender/kit.py -- <model.py | model.blend> <out.npz> [save.blend]

A model is a .blend file, or a script in tools/blender/models/ that builds its scene with bpy and, if it likes, the helpers here
(`import kit`). Every mesh that is not hidden from rendering counts, with its modifiers applied.

Space: 1 unit = 1 cell of the level, z up, the middle of the cell at the origin, the floor at z = 0. The model looks to -y (Blender's front view shows
its face), so its right hand is at -x. In the game that becomes y up, facing -z, the right hand at +x, as in tools/figures/.

Only what the game's shaders know is taken along: a colour, roughness, metal and glow for each material, a colour painted on the points
(it is multiplied with the material's), and the surface pattern (`kind`, sculpt.PATTERN). UVs come along when the mesh has a UV layer (the figure shader's future detail textures read them); a mesh without one bakes exactly as before. Image and node textures are not: the grain comes from the shader.
"""
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

AXES = np.array([[-1, 0, 0], [0, 0, 1], [0, 1, 0]], float)        # Blender's x, y, z -> the game's
REACH = .13                                                       # how far away a surface still darkens another, in cells
RAYS = 40


# ---- for the model scripts ------------------------------------------------------------------------------------------
def material(kind, col, rough=.6, metal=0.0, glow=0.0, tint=-1, name=None):
    """kind: the surface pattern of sculpt.PATTERN; col: the colour as in tools/figures/ (0..1 as on the screen, not linear);
    tint: which of a figure's four recolour channels it follows."""
    m = bpy.data.materials.new(name or kind)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = [*(np.array(col, float) ** 2.2), 1]
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    b.inputs['Emission Color'].default_value = b.inputs['Base Color'].default_value
    b.inputs['Emission Strength'].default_value = glow
    m['kind'], m['tint'] = kind, tint
    return m


def mesh(name, verts, faces, mat=None):
    """An object from points and faces."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if mat:
        me.materials.append(mat)
    return o


def box(name, at, half, mat=None):
    x, y, z = half
    v = [(sx * x, sy * y, sz * z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    o = mesh(name, v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], mat)
    o.location = at
    return o


def modifier(o, kind, **kw):
    m = o.modifiers.new(kind.lower(), kind)
    for k, v in kw.items():
        setattr(m, k, v)
    return m


def cut(o, tool):
    """Takes the shape of `tool` out of o."""
    modifier(o, 'BOOLEAN', operation='DIFFERENCE', object=tool, solver='EXACT')
    tool.hide_render = True                                       # not part of the model
    tool.display_type = 'WIRE'
    return o


# ---- out ------------------------------------------------------------------------------------------------------------
def _look(m):
    """(colour, roughness, metal, glow, kind, tint) of a material; also of one made by hand in a .blend."""
    if m is None:
        return (.7, .7, .7), .6, 0.0, 0.0, 'plain', -1
    col, rough, metal, glow = m.diffuse_color[:3], m.roughness, m.metallic, 0.0
    b = next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None) if m.node_tree else None
    if b:
        col = b.inputs['Base Color'].default_value[:3]
        rough, metal, glow = (b.inputs[k].default_value for k in ('Roughness', 'Metallic', 'Emission Strength'))
        if max(b.inputs['Emission Color'].default_value[:3]) <= 0:
            glow = 0.0
    kind = m.get('kind') or m.name.split('.')[0].split('_')[0]        # by hand: a material called "metal" or "metal_rim" will do
    return tuple(max(c, 0) ** (1 / 2.2) for c in col), rough, metal, glow, kind, int(m.get('tint', -1))


def _read(me, name, n, kind='f'):
    a = np.empty(len(me) * n, np.float32 if kind == 'f' else np.int32)
    me.foreach_get(name, a)
    return a.reshape(-1, n) if n > 1 else a


def pieces():
    """One piece for each object and material: points with a normal and a colour of their own, in the game's space."""
    dg = bpy.context.evaluated_depsgraph_get()
    out = []
    for o in sorted(bpy.context.scene.objects, key=lambda o: o.name):
        if o.hide_render or o.type not in ('MESH', 'CURVE', 'SURFACE', 'META', 'FONT'):
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        if not len(me.loop_triangles):
            ev.to_mesh_clear()
            continue
        T = np.array(ev.matrix_world, float)
        P = _read(me.vertices, 'co', 3) @ T[:3, :3].T + T[:3, 3]
        lv = _read(me.loops, 'vertex_index', 1, 'i')
        N = _read(me.corner_normals, 'vector', 3) @ np.linalg.inv(T[:3, :3])
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        tri = _read(me.loop_triangles, 'loops', 3, 'i')
        if np.linalg.det(T[:3, :3]) < 0:                              # mirrored by its scale
            tri = tri[:, ::-1]
        mi = _read(me.loop_triangles, 'material_index', 1, 'i')
        C = np.ones((len(lv), 3))
        ca = me.color_attributes.active_color
        if ca:
            c = _read(ca.data, 'color', 4)[:, :3]
            C = np.clip(c[lv] if ca.domain == 'POINT' else c, 0, None) ** (1 / 2.2)
        uv_loops = None
        ul = me.uv_layers.active
        if ul is not None:                                  # phase 2 textures read these; a mesh without UVs is unchanged
            uv_loops = _read(ul.data, 'uv', 2)
        groups = [g.name for g in o.vertex_groups]
        W = np.zeros((len(me.vertices), len(groups)))
        for v in me.vertices if groups else ():
            for g in v.groups:
                if g.group < len(groups):
                    W[v.index, g.group] = g.weight
        for slot in np.unique(mi):
            f = tri[mi == slot]
            cols = [lv[f.ravel()], np.round(N[f.ravel()] * 500), np.round(C[f.ravel()] * 255)]
            if uv_loops is not None:
                cols.append(np.round(uv_loops[f.ravel()] * 2048))
            key = np.column_stack(cols).astype(int)
            _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
            c = f.ravel()[first]
            col, rough, metal, glow, kind, tint = _look(me.materials[slot] if slot < len(me.materials) else None)
            d = dict(name=o.name, collection=o.users_collection[0].name if o.users_collection else '', bone=str(o.get('bone', '')), groups=groups,
                       kind=kind, rough=rough, metal=metal, glow=glow, tint=tint,
                       v=P[lv[c]], n=N[c], c=C[c] * col, w=W[lv[c]], f=inv.reshape(-1, 3))
            if uv_loops is not None:
                d['uv'] = uv_loops[c]
            out.append(d)
        ev.to_mesh_clear()
    return out


def shade(ps):
    """How open each point is, 1 .. 0.25, by the same few directions every time: the same model gives the same file."""
    v = np.concatenate([p['v'] for p in ps])
    f = np.concatenate([p['f'] + o for p, o in zip(ps, np.cumsum([0] + [len(p['v']) for p in ps]))])
    tree = BVHTree.FromPolygons(v.tolist(), f.tolist(), all_triangles=True)
    i = np.arange(RAYS) + .5
    z, a = 1 - 2 * i / RAYS, i * np.pi * (3 - 5 ** .5)
    D = np.column_stack([np.cos(a) * np.sqrt(1 - z * z), np.sin(a) * np.sqrt(1 - z * z), z])
    for p in ps:
        dn = p['n'] @ D.T
        o = np.zeros(len(p['v']))
        for k, (q, n) in enumerate(zip(p['v'], p['n'])):
            at = Vector(q + n * .002)
            for j in np.flatnonzero(dn[k] > .1):
                hit = tree.ray_cast(at, Vector(D[j]), REACH)[3]
                if hit is not None:
                    o[k] += (1 - hit / REACH) * dn[k, j]
        p['a'] = np.clip(1 - 1.5 * o / np.maximum((dn * (dn > .1)).sum(1), 1e-9), .25, 1)


def main():
    model, out, *save = sys.argv[sys.argv.index('--') + 1:]
    model = os.path.abspath(model)
    if model.endswith('.blend'):
        bpy.ops.wm.open_mainfile(filepath=model)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        sys.path[:0] = [os.path.dirname(model), os.path.dirname(os.path.abspath(__file__))]
        sys.dont_write_bytecode = True
        with open(model) as f:
            exec(compile(f.read(), model, 'exec'), {'__name__': '__main__', '__file__': model})
    bpy.context.view_layer.update()
    ps = pieces()
    if not ps:
        sys.exit('no mesh in ' + model)
    shade(ps)
    if save:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(save[0]), check_existing=False)
    data = {}
    for i, p in enumerate(ps):
        p['v'], p['n'] = p['v'] @ AXES.T, p['n'] @ AXES.T
        data.update({'%d_%s' % (i, k): np.array(x) for k, x in p.items()})
    np.savez(out, count=len(ps), **data)


if __name__ == '__main__':
    main()
