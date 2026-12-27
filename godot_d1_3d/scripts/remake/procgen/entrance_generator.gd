class_name RemakeEntranceGenerator
extends RefCounted

# R-7, rebuilt for item 92: the Town's dungeon entrances as code-drawn set pieces after the original, closed and open:
#  - Catacombs: a low brick tomb under a tiled roof, writhing bodies carved on its walls; bars while closed;
#  - Caves: a heap of the same blue boulders that lie all round it, with a black mouth on its right;
#  - Hell: plain grass while closed, then a ravine across the meadow, broken rock down to the lava;
#  - Hive: a ring of worms' ends sticking out of the grass, then a torn hole of flesh and slime in its middle;
#  - Crypt: a carved lid between four stone cones, a winged statue behind it; then the open grave.
# build() returns a root at the entrance zone's corner (x = cells east, z = cells south). Walkability and the warp trigger
# stay the engine's (Rule #8). Lights that should flicker are named "HeatLight" (the layer animates them).
# The Town's ground is one flat skin, so a pit cannot go below it: _press() draws the pit as the fixed camera sees it, laid
# on the ground inside its rim.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const RemakePropGenerator = preload("res://scripts/remake/procgen/prop_generator.gd")
const RemakeTreeGenerator = preload("res://scripts/remake/procgen/tree_generator.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const SH_CARVED := preload("res://shaders/remake/remake_carved.gdshader")
const SH_LAVA := preload("res://shaders/remake/remake_lava.gdshader")

const RAY := Vector3(1.2247449, 1.0, 1.2247449)   # along a line of sight, per unit of height (RemakeProjection: 45, 30 deg)
const PIT_LIFT := 0.055     # a pressed pit's rim over the ground
const PIT_SQUASH := 0.03    # and how much of its depth is left: enough to keep near before far

# measured against the grass beside it, on the original
const BRICK := Color(0.19, 0.18, 0.225)
const BRICK_DARK := Color(0.13, 0.125, 0.16)
const RELIEF := Color(0.24, 0.24, 0.31)
const TILE := Color(0.25, 0.245, 0.335)
const TOMB := Color(0.195, 0.205, 0.275)          # the Crypt's blue-grey stone
const TOMB_DARK := Color(0.11, 0.115, 0.155)
const VINE := Color(0.15, 0.165, 0.09)
const IRON := Color(0.09, 0.09, 0.13)
const BLACK := Color(0.015, 0.013, 0.02)
const EMBER := Color(0.95, 0.10, 0.03)
const SCORCH := Color(0.24, 0.17, 0.17)
const DIRT := Color(0.215, 0.155, 0.145)
const WORM := Color(0.28, 0.225, 0.125)
const FLESH := Color(0.33, 0.165, 0.16)
const SLIME := Color(0.46, 0.41, 0.17)

static func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	return st

static func _carved(params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_CARVED
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

static func _part(parent: Node3D, part_name: String, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = RemakeMeshKit.commit(st)
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _heat_light(root: Node3D, pos: Vector3, color: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.name = "HeatLight"
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	l.position = pos
	l.set_meta("base_energy", energy)
	root.add_child(l)

static func _rng(seed: int, salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2i(seed, salt))
	return r

static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, c: Color, bevel := 0.02) -> void:
	st.set_color(Color(c, 1.0))
	RemakeMeshKit.add_bevel_box(st, (lo + hi) * 0.5, hi - lo, bevel)

static func _limb(st: SurfaceTool, pts: Array, radii: Array, c: Color, sides := 7) -> void:
	st.set_color(Color(c, 1.0))
	Kit._limb(st, pts, radii, sides)

static func _flat(st: SurfaceTool, pts: PackedVector2Array, y: float, c: Color, n := Vector3.UP) -> void:
	st.set_color(Color(c, 1.0))
	var tri := Geometry2D.triangulate_polygon(pts)
	for i in range(0, tri.size(), 3):
		var q: Array[Vector3] = []
		for k in 3:
			q.append(Vector3(pts[tri[i + k]].x, y, pts[tri[i + k]].y))
		RemakeMeshKit._tri(st, q[0], q[1], q[2], n, n, n, Vector3.UP, pts[tri[i]], pts[tri[i + 1]], pts[tri[i + 2]])

# A soft edge round a hole in the ground: earth at the rim that runs out into the grass.
static func _dirt_rim(root: Node3D, rim: PackedVector2Array, wide: float, c: Color, rng: RandomNumberGenerator) -> void:
	var st := _new_st()
	var n := rim.size()
	var turn := -1.0 if Geometry2D.is_polygon_clockwise(rim) else 1.0
	var inner: Array[Vector3] = []
	var outer: Array[Vector3] = []
	for i in n:
		var d := (rim[(i + 1) % n] - rim[(i + n - 1) % n]).normalized()
		var out := Vector2(d.y, -d.x) * turn * wide * rng.randf_range(0.6, 1.25)
		inner.append(Vector3(rim[i].x - out.x * 0.15, 0.012, rim[i].y - out.y * 0.15))
		outer.append(Vector3(rim[i].x + out.x, 0.012, rim[i].y + out.y))
	for i in n:
		var j := (i + 1) % n
		var clear := Color(c, 0.0)
		for t in [[inner[i], inner[j], outer[j], c, c, clear], [inner[i], outer[j], outer[i], c, clear, clear]]:
			var turned: bool = ((t[1] - t[0]) as Vector3).cross(t[2] - t[0]).y > 0.0
			for k in ([0, 2, 1] if turned else [0, 1, 2]):
				st.set_color(t[3 + k])
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(t[k].x, t[k].z))
				st.add_vertex(t[k])
	_part(root, "Dirt", st, _carved({"rough": 1.0, "grain": 12.0})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# One flat convex face of a pit (heights below 0), as the camera sees it through the rim: every corner slides along its line
# of sight until the pit is a skin on the ground, and what the ground in front would hide is cut off.
static func _press(st: SurfaceTool, rim: PackedVector2Array, pts: Array, n: Vector3, c: Color, tones: Array = []) -> void:   # tones: a colour for each corner instead of c
	st.set_color(Color(c, 1.0))
	n = n.normalized()
	for i in range(1, pts.size() - 1):
		var tri: Array[Vector3] = [pts[0], pts[i], pts[i + 1]]
		var flat := PackedVector2Array()
		for p in tri:
			flat.append(Vector2(p.x - RAY.x * p.y, p.z - RAY.z * p.y))
		var e1 := flat[1] - flat[0]
		var e2 := flat[2] - flat[0]
		var area := e1.cross(e2)
		if absf(area) < 1e-6:
			continue   # seen from its edge
		for piece in Geometry2D.intersect_polygons(flat, rim):
			var idx := Geometry2D.triangulate_polygon(piece)
			for k in range(0, idx.size(), 3):
				var v: Array[Vector3] = []
				var uv: Array[Vector2] = []
				var tone: Array[Color] = []
				for j in 3:
					var q: Vector2 = piece[idx[k + j]]
					var a := (q - flat[0]).cross(e2) / area
					var b := e1.cross(q - flat[0]) / area
					var solid := tri[0] + (tri[1] - tri[0]) * a + (tri[2] - tri[0]) * b
					var y := PIT_LIFT + PIT_SQUASH * solid.y
					v.append(Vector3(q.x, 0.0, q.y) + RAY * y)
					uv.append(RemakeMeshKit.planar_uv(solid, n))
					if not tones.is_empty():
						tone.append(tones[0] + (tones[i] - tones[0]) * a + (tones[i + 1] - tones[0]) * b)
				if not tone.is_empty():
					for j in ([0, 2, 1] if (v[1] - v[0]).cross(v[2] - v[0]).y > 0.0 else [0, 1, 2]):
						st.set_color(Color(tone[j], 1.0))
						st.set_normal(n)
						st.set_uv(uv[j])
						st.add_vertex(v[j])
					continue
				RemakeMeshKit._tri(st, v[0], v[1], v[2], n, n, n, Vector3.UP, uv[0], uv[1], uv[2])

static func build(kind: String, open: bool, _zone_size: Vector2i, trigger: Vector2i, seed: int) -> Node3D:
	var root := Node3D.new()
	match kind:
		"catacombs": _catacombs(root, open, seed)
		"caves": _caves(root, open, seed)
		"hell": _hell(root, open, seed)
		"hive": _hive(root, open, Vector3(trigger.x, 0, trigger.y), seed)
		"crypt": _crypt(root, open, seed)
	root.name = "RemakeEntrance_%s_%s" % [kind, "open" if open else "closed"]
	return root

# ---- Catacombs: the zone is 3 x 4 cells; the tomb's open side looks south (+z), its long side east.

static func _catacombs(root: Node3D, open: bool, seed: int) -> void:
	var rng := _rng(seed, 11)
	var st := _new_st()
	# two steps of brick, then the floor of the tomb
	_box(st, Vector3(0.0, 0.0, 0.55), Vector3(2.70, 0.20, 3.92), BRICK_DARK)
	_box(st, Vector3(0.10, 0.18, 0.65), Vector3(2.60, 0.38, 3.76), BRICK)
	for x in [0.18, 2.20]:   # the corner posts
		for z in [0.75, 3.26]:
			_box(st, Vector3(x, 0.36, z), Vector3(x + 0.34, 2.02, z + 0.34), BRICK if z > 2.0 else BRICK_DARK)
			_box(st, Vector3(x - 0.04, 1.90, z - 0.04), Vector3(x + 0.38, 2.02, z + 0.38), BRICK_DARK)
	_box(st, Vector3(0.24, 0.36, 0.80), Vector3(2.46, 2.0, 0.98), BRICK_DARK)     # the back wall
	_box(st, Vector3(0.18, 0.36, 1.0), Vector3(0.34, 2.0, 3.3), BRICK_DARK)       # the west wall
	_box(st, Vector3(2.30, 0.36, 1.0), Vector3(2.44, 2.0, 3.3), Color(0.10, 0.09, 0.13))   # the east wall: a dark ground for the bodies
	_box(st, Vector3(2.28, 0.36, 1.0), Vector3(2.54, 0.62, 3.3), BRICK)
	_box(st, Vector3(0.16, 1.98, 3.24), Vector3(2.56, 2.16, 3.60), BRICK_DARK)    # the beams under the roof
	_box(st, Vector3(2.24, 1.98, 0.72), Vector3(2.58, 2.12, 3.60), BRICK_DARK)
	_part(root, "Bricks", st, _carved({"course": 0.085}))
	# the way down: black, in the right half of the floor
	var dark := _new_st()
	_flat(dark, PackedVector2Array([Vector2(1.10, 1.2), Vector2(2.28, 1.2), Vector2(2.28, 3.20), Vector2(1.10, 3.20)]), 0.386, BLACK)
	dark.set_color(BLACK)
	RemakeMeshKit.add_polygon(dark, PackedVector3Array([Vector3(0.36, 0.38, 0.99), Vector3(2.3, 0.38, 0.99), Vector3(2.3, 1.98, 0.99), Vector3(0.36, 1.98, 0.99)]), Vector3.BACK)
	_part(root, "Dark", dark, _carved({"rough": 1.0}))
	var bodies := _new_st()
	_relief(bodies, Vector3(2.44, 0.62, 1.10), Vector3(0, 0, 1), Vector3(1, 0, 0), Vector2(2.14, 1.34), 26, RELIEF, rng)
	_relief(bodies, Vector3(0.34, 0.80, 1.60), Vector3(0, 0, 1), Vector3(1, 0, 0), Vector2(1.6, 1.10), 12, RELIEF * 0.75, rng)
	_part(root, "Relief", bodies, _carved({"grain": 14.0}))
	# the gable, dark, with studs and old red stains
	var gable := _new_st()
	var apex := Vector3(1.35, 2.74, 3.56)
	gable.set_color(BRICK_DARK.lerp(Color(0.30, 0.13, 0.13), 0.45))
	RemakeMeshKit.add_polygon(gable, PackedVector3Array([Vector3(-0.02, 2.14, 3.56), Vector3(2.72, 2.14, 3.56), apex]), Vector3.BACK)
	for k in 7:
		var t := float(k) / 6.0
		var x := lerpf(0.30, 2.40, t)
		var top := 2.14 + 0.60 * (1.0 - absf(x - 1.35) / 1.37)
		gable.set_color(RELIEF)
		RemakeMeshKit.add_blob(gable, Vector3(x, top - 0.13, 3.57), Vector3(0.045, 0.045, 0.045), rng, 0, 0.1)
	_part(root, "Gable", gable, _carved())
	# the roof: big worn tiles, a row of buds along each eave, a ring at each end of the ridge
	var roof := _new_st()
	var holder := Node3D.new()
	holder.name = "Roof"
	holder.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.35, 2.18, 2.10))
	root.add_child(holder)
	roof.set_color(TILE)
	RemakeMeshKit.add_gable_roof(roof, Vector3.ZERO, Vector3(3.0, 0, 2.7), 0.66, 0.14)
	_part(holder, "Tiles", roof, _carved({"course": 0.17, "brick": 1.0, "joint": 0.55, "shift": 0.0, "spread": 0.35}))
	var orn := _new_st()
	for side in [-1.0, 1.0]:
		for k in 6:
			var at := Vector3(1.35 + side * 1.30, 2.24, 0.78 + 0.53 * float(k))
			orn.set_color(Color(TILE * 0.62, 1.0))
			RemakeMeshKit.add_cylinder(orn, at - Vector3(0, 0.05, 0), 0.11, 0.04, 0.12, 6)
			orn.set_color(Color(TILE * 0.85, 1.0))
			RemakeMeshKit.add_blob(orn, at + Vector3(0, 0.10, 0), Vector3(0.062, 0.07, 0.062), rng, 1, 0.1)
	for z in [0.62, 3.58]:
		var ring: Array = []
		var radii: Array = []
		for k in 13:
			var a := TAU * float(k) / 12.0
			ring.append(Vector3(1.35 + cos(a) * 0.13, 3.0 + sin(a) * 0.15, z))
			radii.append(0.045)
		_limb(orn, ring, radii, TILE * 0.9, 6)
	_limb(orn, [Vector3(1.35, 2.85, 0.6), Vector3(1.35, 2.85, 2.0), Vector3(1.35, 2.85, 3.6)], [0.035, 0.035, 0.035], TILE * 0.8, 6)
	_part(root, "Ornaments", orn, _carved())
	if not open:
		var iron := _new_st()
		for k in 6:
			var x := 0.66 + 0.27 * float(k)
			_box(iron, Vector3(x - 0.022, 0.38, 3.40), Vector3(x + 0.022, 1.98, 3.445), IRON, 0.0)
		for y in [0.80, 1.45]:
			_box(iron, Vector3(0.52, y, 3.39), Vector3(2.20, y + 0.045, 3.455), IRON, 0.0)
		_part(root, "Bars", iron, _carved({"rough": 0.5}))
	# the little tree that grows out of its foot
	var tree: Node3D = RemakeTreeGenerator.build(seed)
	tree.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.42), Vector3(2.62, 0.0, 2.05))
	root.add_child(tree)

# Carved bodies, writhing one over the other, on a wall face: at = its lower corner, size = along it and up it.
static func _relief(st: SurfaceTool, at: Vector3, along: Vector3, out: Vector3, size: Vector2, n: int, c: Color, rng: RandomNumberGenerator) -> void:
	for i in n:
		var o := at + along * (size.x * (float(i % (n / 2)) + rng.randf_range(0.2, 0.8)) / float(n / 2)) \
			+ Vector3.UP * size.y * (rng.randf_range(0.12, 0.42) if i < n / 2 else rng.randf_range(0.5, 0.86)) + out * 0.02
		var lean := rng.randf_range(-1.1, 1.1)
		var up := (Vector3.UP * cos(lean) + along * sin(lean))
		var side := (along * cos(lean) - Vector3.UP * sin(lean))
		var s := rng.randf_range(0.8, 1.15)
		var tone := c * rng.randf_range(0.62, 1.12)
		var hip := o
		var neck := o + (up * 0.24 + side * rng.randf_range(-0.06, 0.06)) * s + out * 0.05
		_limb(st, [hip, hip.lerp(neck, 0.5) + out * 0.045, neck], [0.05 * s, 0.062 * s, 0.03 * s], tone, 6)
		st.set_color(Color(tone, 1.0))
		RemakeMeshKit.add_blob(st, neck + up * 0.075 * s + out * 0.01, Vector3.ONE * 0.05 * s, rng, 1, 0.15)
		for sgn in [-1.0, 1.0]:
			var elbow: Vector3 = neck + (side * sgn * rng.randf_range(0.08, 0.15) + up * rng.randf_range(-0.10, 0.12)) * s + out * 0.03
			_limb(st, [neck - up * 0.03, elbow, elbow + (side * sgn * rng.randf_range(-0.08, 0.12) + up * rng.randf_range(-0.12, 0.16)) * s], [0.026, 0.021, 0.014], tone, 5)
			var knee: Vector3 = hip + (side * sgn * rng.randf_range(0.03, 0.15) - up * rng.randf_range(0.06, 0.15)) * s + out * 0.04
			_limb(st, [hip, knee, knee + (side * sgn * rng.randf_range(-0.1, 0.05) - up * rng.randf_range(0.06, 0.16)) * s - out * 0.02], [0.038, 0.028, 0.017], tone, 5)

# ---- Caves: x, height, z and size of every boulder, measured off the original (zone 3 x 4 cells; the heap reaches over it,
# across cells that are rock anyway).
const HEAP := [
	[-0.00, 2.26, 1.60, 0.73],   # back top
	[0.54, 2.13, 1.06, 0.66],   # back
	[1.07, 2.07, 0.93, 0.62],   # back right
	[-0.43, 1.88, 2.43, 0.55],   # spire
	[-0.64, 1.36, 3.24, 0.84],   # left
	[-1.39, 1.37, 3.39, 0.31],   # left end
	[0.32, 1.57, 2.48, 0.62],   # mid
	[0.71, 1.68, 1.89, 0.98],   # brow
	[1.19, 1.32, 2.01, 0.77],   # brow front
	[1.37, 1.81, 1.33, 0.69],   # lintel
	[1.77, 1.79, 0.73, 0.73],   # lintel right
	[1.90, 1.44, 1.60, 0.40],   # hanging
	[1.66, 1.67, 0.14, 0.88],   # behind right
	[2.23, 1.18, -0.23, 0.88],   # right
	[-0.14, 0.49, 3.74, 0.80],   # left foot
	[-0.69, 0.76, 3.69, 0.40],   # left foot 2
	[0.41, 0.65, 3.59, 0.77],   # left front
	[0.80, 0.68, 2.80, 0.98],   # dark
	[1.41, 0.95, 2.39, 0.91],   # dark 2
	[1.43, 0.37, 2.97, 0.66],   # front
	[2.08, 0.32, 2.52, 0.84],   # front point
	[2.23, 0.85, 0.37, 0.55],   # jamb
	[2.12, 0.32, 0.68, 0.51],   # jamb foot
	[2.55, 0.16, 0.25, 0.45],   # pebble
]
const HEAP_PLUG := [[2.29, 0.62, 1.71, 1.12], [2.03, 1.35, 1.37, 0.72]]   # what lies in the mouth while it is closed

static func _caves(root: Node3D, open: bool, seed: int) -> void:
	var rng := _rng(seed, 23)
	var st := _new_st()
	var all := HEAP.duplicate()
	if not open:
		all.append_array(HEAP_PLUG)
	for b in all:
		var r: float = float(b[3]) * 1.12
		var foot := Vector3(b[0], maxf(float(b[1]) - r * 0.55, -0.02), b[2])
		RemakePropGenerator._cut_stone(st, foot, Vector3(r, r * rng.randf_range(0.95, 1.15), r * rng.randf_range(0.85, 1.05)), rng)
	_part(root, "Rocks", st, RemakePropGenerator.rock_material(1))
	if open:
		var dark := _new_st()
		var mouth := PackedVector3Array()
		for p in [[-0.95, 0.0], [0.95, 0.0], [0.95, 1.1], [0.60, 1.6], [-0.60, 1.6], [-0.95, 1.1]]:
			mouth.append(Vector3(1.96, p[1], 1.48 - p[0]))
		dark.set_color(BLACK)
		RemakeMeshKit.add_polygon(dark, mouth, Vector3(1, 0, 0))   # the boulders at its sides and over it give it its shape
		_part(root, "Mouth", dark, _carved({"rough": 1.0}))
		_dirt_rim(root, PackedVector2Array([Vector2(1.95, 0.95), Vector2(2.25, 1.05), Vector2(2.40, 1.5), Vector2(2.25, 1.95), Vector2(1.95, 2.05)]), 0.4, Color(0.09, 0.06, 0.05), rng)

# ---- Hell: a ravine torn across the meadow (plan item 132), its outline measured off the original (zone 10 x 3 cells) and drawn
# wider across, so that both its rock and the lava at its foot are seen.
const CRACK := [Vector2(1.29, 0.94), Vector2(1.61, 1.07), Vector2(2.10, 1.21), Vector2(2.49, 0.92), Vector2(2.81, 1.00), Vector2(3.03, 0.86), Vector2(3.24, 0.52), Vector2(3.62, 0.71), Vector2(3.99, 0.69), Vector2(4.30, 0.38), Vector2(4.73, 0.74), Vector2(4.89, 0.58), Vector2(5.22, 0.62), Vector2(5.81, 0.42), Vector2(6.45, 0.60), Vector2(6.67, 0.56), Vector2(7.15, 0.74), Vector2(7.42, 0.39), Vector2(7.58, 0.52), Vector2(7.92, 0.54), Vector2(8.12, 0.69), Vector2(8.53, 0.81), Vector2(8.91, 1.27), Vector2(8.48, 1.12), Vector2(7.99, 1.16), Vector2(7.55, 1.31), Vector2(7.36, 1.32), Vector2(6.89, 1.57), Vector2(6.73, 1.74), Vector2(6.31, 1.71), Vector2(5.99, 1.42), Vector2(5.74, 1.67), Vector2(5.23, 1.82), Vector2(4.79, 1.52), Vector2(4.49, 1.55), Vector2(4.35, 1.49), Vector2(3.71, 1.68), Vector2(3.47, 1.66), Vector2(3.15, 1.45), Vector2(2.98, 1.44), Vector2(2.68, 1.21), Vector2(2.45, 1.38), Vector2(2.16, 1.44), Vector2(1.72, 1.30)]
const CRACK_WIDER := 1.28
const CRACK_LEDGES := [   # how deep, how far in from the rim (from, to): torn earth, rock, a ledge, rock down into the lava
	[0.0, 0.0, 0.0], [0.07, 0.01, 0.04], [0.25, 0.05, 0.14], [0.29, 0.10, 0.27], [0.52, 0.15, 0.40]]
const HELL_MELT := {"melt_dark": Vector3(0.42, 0.025, 0.0), "melt_hot": Vector3(0.90, 0.16, 0.01), "melt_core": Vector3(1.0, 0.50, 0.06),
	"crust_color": Vector3(0.10, 0.02, 0.012), "veins": 0.45, "glow": 1.5}
const ROCK := Color(0.30, 0.225, 0.205)
const HOT_ROCK := Color(0.62, 0.13, 0.05)

static func _crack_rim() -> PackedVector2Array:
	var rim := PackedVector2Array()
	for p: Vector2 in CRACK:
		rim.append(Vector2(p.x, 0.98 + (p.y - 0.98) * CRACK_WIDER))
	return rim

static func _hell(root: Node3D, open: bool, seed: int) -> void:
	if not open:
		return   # the meadow shows nothing before Hell opens
	var rng := _rng(seed, 31)
	var rim := _crack_rim()
	var turn := -1.0 if Geometry2D.is_polygon_clockwise(rim) else 1.0
	_dirt_rim(root, rim, 0.42, DIRT * 0.8, rng)
	var lava := _new_st()
	var melted := PackedVector2Array()
	for p in rim:
		melted.append(p + Vector2(RAY.x, RAY.z) * 0.02)      # as the camera sees it, under the rim and not beside it
	_flat(lava, melted, 0.02, Color.WHITE)
	var melt := ShaderMaterial.new()
	melt.shader = SH_LAVA
	for k in HELL_MELT:
		melt.set_shader_parameter(k, HELL_MELT[k])
	_part(root, "Lava", lava, melt).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the walls: points down from the rim, closer than its corners, each a little elsewhere
	var columns: Array = []
	var way_down := FastNoiseLite.new()      # here the rock goes down steep and dark, there the lava stands high
	way_down.seed = seed
	way_down.frequency = 0.55
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var steps := maxi(roundi(a.distance_to(b) / 0.24), 1)
		for k in steps:
			var at := a.lerp(b, float(k) / float(steps))
			var along := (b - a).normalized()
			if k == 0:
				along = (along + (a - rim[(i + rim.size() - 1) % rim.size()]).normalized()).normalized()
			var in_ := Vector2(-along.y, along.x) * turn
			var spur := rng.randf_range(0.10, 0.26) if rng.randf() < 0.22 else 0.0   # rock that juts out over the lava
			var column: Array = []
			var deep := clampf(0.66 + 0.75 * way_down.get_noise_2d(at.x, 0.0), 0.34, 1.0)
			for l in CRACK_LEDGES.size():
				var ledge: Array = CRACK_LEDGES[l]
				var p := at + in_ * (rng.randf_range(ledge[1], ledge[2]) * deep + spur * float(l) / 4.0) + along * (rng.randf_range(-0.06, 0.06) if l > 0 else 0.0)
				column.append(Vector3(p.x, -float(ledge[0]) * deep * rng.randf_range(0.88, 1.12), p.y))
			columns.append(column)
	var walls := _new_st()
	var hot := _new_st()
	for i in columns.size():
		var left: Array = columns[i]
		var right: Array = columns[(i + 1) % columns.size()]
		for l in CRACK_LEDGES.size() - 1:
			var last := l == CRACK_LEDGES.size() - 2
			var shade := rng.randf_range(0.6, 1.4)
			var top: Color = (DIRT * 0.75 if l == 0 else ROCK * (1.0 if l != 2 else 1.15)) * shade
			var low: Color = HOT_ROCK * shade if last else ROCK * 0.8 * shade
			for t in [[left[l], right[l], right[l + 1], top, top, low], [left[l], right[l + 1], left[l + 1], top, low, low]]:
				var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0])
				if n.length() < 1e-6:
					continue
				n = n.normalized()
				var mid2 := Vector2(4.9, 1.05) - Vector2(left[l].x, left[l].z)
				if n.dot(Vector3(0.0, 0.35, signf(mid2.y))) < 0.0:
					n = -n
				_press(hot if last else walls, rim, [t[0], t[1], t[2]], n, Color.WHITE, [t[3], t[4], t[5]])
	_part(root, "Walls", walls, _carved({"grain": 13.0, "spread": 0.75})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_part(root, "HotWalls", hot, _carved({"grain": 13.0, "spread": 0.75, "glow": 0.45})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the meadow round it: thin cracks that run out, and what it threw up, high behind it and low in front, where it would hide it
	var cracks := _new_st()
	var shards := _new_st()
	for i in rim.size():
		var out := (rim[(i + 1) % rim.size()] - rim[(i + rim.size() - 1) % rim.size()]).normalized()
		out = Vector2(out.y, -out.x) * turn
		if rng.randf() < 0.45:
			var way := out.rotated(rng.randf_range(-0.5, 0.5))
			var p := rim[i] - out * 0.05
			var wide := rng.randf_range(0.035, 0.06)
			for k in 4:
				var q := p + way * rng.randf_range(0.12, 0.22)
				var side := Vector2(-way.y, way.x) * wide
				var next := side * (0.72 if k < 3 else 0.02)
				_flat(cracks, PackedVector2Array([p - side, q - next, q + next, p + side]), 0.016, SCORCH * 0.22)
				p = q
				wide *= 0.72
				way = way.rotated(rng.randf_range(-0.6, 0.6))
		var behind := out.y < 0.1
		for k in rng.randi_range(0, 2) if behind else rng.randi_range(0, 1):
			var r := rng.randf_range(0.07, 0.17) if behind else rng.randf_range(0.04, 0.08)
			var foot := rim[i] + out * (r * 0.55 + rng.randf_range(0.0, 0.12)) + Vector2(rng.randf_range(-0.2, 0.2), 0.0)
			if Geometry2D.is_point_in_polygon(foot, rim):
				continue
			shards.set_color(Color(ROCK * rng.randf_range(0.6, 0.95), 1.0))
			RemakePropGenerator._cut_stone(shards, Vector3(foot.x, -0.02, foot.y), Vector3(r, r * rng.randf_range(0.5, 1.5), r * rng.randf_range(0.5, 0.9)), rng, 1)
	_part(root, "Cracks", cracks, _carved({"rough": 1.0})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_part(root, "Shards", shards, _carved({"grain": 10.0, "spread": 0.7}))
	for x in [2.9, 5.0, 7.2]:
		_heat_light(root, Vector3(x, 0.45, 1.25), Color(1.0, 0.34, 0.13), 0.8, 2.6)

# ---- Hive: places relative to the trigger's cell (Town 80, 62), measured off the original. The river and the plank bridge
# west of the ring stay free.
const WORMS := [   # points x, height, z; thickness at the foot
	[[[0.16, 0.0, 0.84], [0.13, 0.22, 0.84], [0.20, 0.44, 0.74], [0.17, 0.60, 0.80]], 0.085],
	[[[0.40, 0.0, 1.62], [0.30, 0.17, 1.75], [0.45, 0.24, 1.90], [0.66, 0.15, 1.88], [0.70, 0.0, 1.80]], 0.105],
	[[[1.72, 0.0, 1.70], [1.62, 0.28, 1.72], [1.70, 0.56, 1.66], [1.62, 0.90, 1.70]], 0.085],
	[[[1.95, 0.0, 1.92], [1.86, 0.10, 1.80], [1.70, 0.05, 1.86]], 0.07],
	[[[2.60, 0.0, 2.62], [2.64, 0.30, 2.50], [2.86, 0.50, 2.30], [3.12, 0.46, 2.10], [3.28, 0.24, 1.98], [3.34, 0.0, 1.94]], 0.125],
	[[[3.60, 0.0, 0.62], [3.50, 0.34, 0.62], [3.56, 0.62, 0.52], [3.78, 0.74, 0.36], [3.98, 0.62, 0.26]], 0.10],
	[[[2.80, 0.0, -0.26], [2.90, 0.20, -0.34], [2.84, 0.46, -0.30], [2.74, 0.70, -0.30]], 0.065],
	[[[1.62, 0.0, -0.68], [1.64, 0.26, -0.70], [1.56, 0.52, -0.66], [1.60, 0.66, -0.76]], 0.095],
	[[[1.68, 0.18, -0.72], [1.86, 0.40, -0.86], [1.98, 0.70, -0.98]], 0.055],
	[[[0.90, 0.0, -0.10], [0.66, 0.16, -0.22], [0.46, 0.40, -0.36], [0.40, 0.72, -0.44], [0.50, 0.98, -0.52]], 0.105],
]
const HIVE_MIDDLE := Vector2(1.15, 0.35)

static func _worm(st: SurfaceTool, at: Vector3, w: Array, keep: float, c: Color, rng: RandomNumberGenerator) -> Vector3:
	var pts: Array = []
	for p in w[0]:
		pts.append(at + Vector3(p[0], p[1], p[2]))
	var path: Array = []
	var radii: Array = []
	var steps := 7
	var total := (pts.size() - 1) * steps
	var arch: bool = float(w[0][-1][1]) < 0.1
	for i in total + 1:
		var f := float(i) / float(total)
		if f > keep:
			break
		var k := mini(i / steps, pts.size() - 2)
		var p0: Vector3 = pts[maxi(k - 1, 0)]
		var p3: Vector3 = pts[mini(k + 2, pts.size() - 1)]
		path.append((pts[k] as Vector3).cubic_interpolate(pts[k + 1], p0, p3, float(i - k * steps) / float(steps)))
		var thin := 1.0 if arch else lerpf(1.0, 0.45, f)
		radii.append(float(w[1]) * thin * (0.86 + 0.22 * absf(sin(float(i) * 1.45))))   # ringed like an earthworm
	path.append((path[-1] as Vector3) + ((path[-1] as Vector3) - (path[-2] as Vector3)) * 0.5)
	radii.append(float(radii[-1]) * 0.35)
	_limb(st, path, radii, c * rng.randf_range(0.85, 1.15), 9)
	return path[-2]

static func _hive(root: Node3D, open: bool, at: Vector3, seed: int) -> void:
	var rng := _rng(seed, 47)
	var st := _new_st()
	var gore := _new_st()
	for k in WORMS.size():
		var tip := _worm(st, at, WORMS[k], rng.randf_range(0.45, 0.7) if open else 1.0, WORM, rng)
		if open:   # torn off, and bleeding
			for j in 3:
				var out := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.3, 1.2), rng.randf_range(-1, 1)).normalized() * float(WORMS[k][1])
				_limb(gore, [tip - out * 0.3, tip + out * 0.5, tip + out * 1.3], [float(WORMS[k][1]) * 0.55, float(WORMS[k][1]) * 0.4, 0.004], FLESH * rng.randf_range(0.7, 1.1), 6)
	for k in 9:   # thorns round the thick clump in front
		var a := rng.randf_range(0.0, TAU)
		var foot := at + Vector3(1.62 + cos(a) * 0.32, 0.0, 2.12 + sin(a) * 0.30)
		_limb(st, [foot, foot + Vector3(cos(a) * 0.07, 0.12, sin(a) * 0.07), foot + Vector3(cos(a) * 0.05, rng.randf_range(0.2, 0.34), sin(a) * 0.05)], [0.04, 0.03, 0.006], WORM * 0.8, 6)
	_part(root, "Worms", st, _carved({"rough": 0.45, "grain": 16.0, "spread": 0.7}))
	var mid := Vector2(at.x, at.z) + HIVE_MIDDLE
	var cracks := _new_st()
	if not open:   # the ground over the nest is sore: red cracks running out from the middle
		_dirt_rim(root, _blot(mid, 0.35, 9, rng), 0.5, Color(0.33, 0.17, 0.13), rng)
		for k in 7:
			var a := TAU * float(k) / 7.0 + rng.randf_range(-0.25, 0.25)
			var p := Vector3(mid.x, 0.0, mid.y)
			var path: Array = [p]
			for j in 4:
				a += rng.randf_range(-0.5, 0.5)
				path.append((path[-1] as Vector3) + Vector3(cos(a), 0, sin(a)) * 0.17)
			_limb(cracks, path, [0.035, 0.032, 0.026, 0.02, 0.004], Color(0.30, 0.13, 0.10), 6)
		_part(root, "Cracks", cracks, _carved())
		return
	# the hole: torn earth, black inside, flaps of flesh over its edge and slime across it
	var rim := _blot(mid, 0.92, 15, rng)
	_dirt_rim(root, rim, 1.25, Color(0.20, 0.19, 0.18), rng)
	var pit := _new_st()
	var n := rim.size()
	for i in n:
		var a := rim[i]
		var b := rim[(i + 1) % n]
		var a2 := mid + (a - mid) * 0.72
		var b2 := mid + (b - mid) * 0.72
		var inward := mid - (a + b) * 0.5
		_press(pit, rim, [Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b2.x, -0.55, b2.y), Vector3(a2.x, -0.55, a2.y)], Vector3(inward.x, 0.4, inward.y), Color(0.13, 0.08, 0.075).lerp(FLESH * 0.5, rng.randf_range(0.0, 0.5)))
		_press(pit, rim, [Vector3(a2.x, -0.55, a2.y), Vector3(b2.x, -0.55, b2.y), Vector3(b2.x, -1.6, b2.y), Vector3(a2.x, -1.6, a2.y)], Vector3(inward.x, 0.2, inward.y), Color(0.035, 0.02, 0.025))
	_press(pit, rim, [Vector3(mid.x - 2, -1.6, mid.y - 2), Vector3(mid.x + 2, -1.6, mid.y - 2), Vector3(mid.x + 2, -1.6, mid.y + 2), Vector3(mid.x - 2, -1.6, mid.y + 2)], Vector3.UP, BLACK)
	_part(root, "Pit", pit, _carved({"rough": 0.6})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# flaps of flesh, folded back over the edge: a big lobe in the west, one in the south, a small one in the east
	for f in [[2.55, 0.75, 8], [1.05, 0.40, 4], [-0.80, 0.30, 3]]:
		for k in int(f[2]):
			var a := float(f[0]) + (float(k) / float(int(f[2]) - 1) - 0.5) * 2.0 * float(f[1]) + rng.randf_range(-0.08, 0.08)
			var way := Vector3(cos(a), 0, sin(a))
			var from := Vector3(mid.x, 0.03, mid.y) + way * rng.randf_range(0.45, 0.62)
			var reach := rng.randf_range(0.45, 0.75)
			_limb(gore, [from, from + way * reach * 0.35 + Vector3(0, 0.12, 0), from + way * reach * 0.75 + Vector3(0, 0.10, 0), from + way * reach], [0.09, rng.randf_range(0.12, 0.19), rng.randf_range(0.09, 0.15), 0.03],
				FLESH * rng.randf_range(0.65, 1.25), 8)
	_part(root, "Flesh", gore, _carved({"rough": 0.3, "grain": 15.0, "spread": 1.25}))
	var slime := _new_st()
	for k in 5:
		var a := 2.0 + 0.55 * float(k) + rng.randf_range(-0.2, 0.2)
		var p0 := Vector3(mid.x + cos(a) * 0.95, 0.13, mid.y + sin(a) * 0.95)
		var p1 := Vector3(mid.x + cos(a + 2.6) * 0.9, 0.13, mid.y + sin(a + 2.6) * 0.9)
		var path: Array = []
		for j in 7:
			var t := float(j) / 6.0
			path.append(p0.lerp(p1, t) + Vector3(0.13, 0.0, 0.13) * sin(t * PI))   # it sags
		_limb(slime, path, [0.034, 0.018, 0.012, 0.010, 0.011, 0.016, 0.03], SLIME, 6)
	for k in 26:   # drops thrown over the grass
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(1.2, 2.6)
		var p := Vector3(mid.x + cos(a) * d, 0.0, mid.y + sin(a) * d)
		var along := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.16)
		_limb(slime, [p - along, p + Vector3(0, 0.015, 0), p + along], [0.008, 0.024, 0.006], SLIME * 0.9, 5)
	_part(root, "Slime", slime, _carved({"rough": 0.12, "spread": 0.3}))
	_heat_light(root, Vector3(mid.x, 0.5, mid.y), Color(0.95, 0.55, 0.30), 0.5, 2.0)

static func _blot(c: Vector2, r: float, n: int, rng: RandomNumberGenerator) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in n:
		var a := TAU * float(k) / float(n)
		out.append(c + Vector2(cos(a), sin(a)) * r * rng.randf_range(0.82, 1.18))
	return out

# ---- Crypt: the grave lies over x 2..4, z 0..4 of the zone (Town 36..38, 21..25), its head in the north.

const GRAVE := Rect2(2.36, 1.02, 1.28, 2.62)   # the opening

static func _crypt(root: Node3D, open: bool, seed: int) -> void:
	var rng := _rng(seed, 59)
	var st := _new_st()
	# the kerb round the grave
	var g := GRAVE
	_box(st, Vector3(2.02, 0, 0.9), Vector3(g.position.x, 0.12, 3.98), TOMB * 0.72, 0.03)
	_box(st, Vector3(g.end.x, 0, 0.9), Vector3(3.98, 0.12, 3.98), TOMB * 0.72, 0.03)
	_box(st, Vector3(2.02, 0, g.end.y), Vector3(3.98, 0.12, 3.98), TOMB * 0.68, 0.03)
	_box(st, Vector3(2.02, 0, 0.05), Vector3(3.98, 0.12, g.position.y), TOMB * 0.6, 0.03)
	for x in [2.24, 3.76]:   # the cones on the front corners
		_box(st, Vector3(x - 0.17, 0.1, 3.59), Vector3(x + 0.17, 0.22, 3.93), TOMB, 0.03)
		_cone(st, Vector3(x, 0.20, 3.76), 0.17, TOMB, rng)
	for x in [2.32, 3.62]:   # the two pillars at the head
		var z := 0.58
		for b in [[0.34, 0.10, 0.36, 0.8], [0.27, 0.36, 0.72, 0.55], [0.36, 0.70, 0.80, 1.15], [0.27, 0.80, 0.98, 0.8], [0.36, 0.96, 1.06, 1.2]]:
			_box(st, Vector3(x - b[0], b[1], z - b[0]), Vector3(x + b[0], b[2], z + b[0]), TOMB * float(b[3]), 0.03)
		st.set_color(BLACK)
		RemakeMeshKit.add_polygon(st, _niche(Vector3(x + 0.275, 0.40, z), Vector3(0, 0, 1), 0.13, 0.26), Vector3.RIGHT)
		RemakeMeshKit.add_polygon(st, _niche(Vector3(x, 0.40, z + 0.275), Vector3(1, 0, 0), 0.13, 0.26), Vector3.BACK)
		_cone(st, Vector3(x, 1.04, z), 0.20, TOMB, rng)
	# the block between them, with its blind arches, carries the statue
	_box(st, Vector3(2.6, 0.1, 0.36), Vector3(3.34, 0.50, 0.92), TOMB * 0.75, 0.03)
	_box(st, Vector3(2.58, 0.47, 0.32), Vector3(3.36, 0.55, 0.97), TOMB, 0.02)
	for x in [2.78, 3.16]:
		st.set_color(BLACK)
		RemakeMeshKit.add_polygon(st, _niche(Vector3(x, 0.14, 0.925), Vector3(1, 0, 0), 0.13, 0.28), Vector3.BACK)
	_statue(st, Vector3(2.97, 0.54, 0.62), rng)
	if open:
		_grave(root, rng)
	else:
		_box(st, Vector3(g.position.x - 0.03, 0.1, g.position.y - 0.03), Vector3(g.end.x + 0.03, 0.26, g.end.y + 0.03), TOMB * 0.85, 0.04)
		_box(st, Vector3(g.position.x + 0.12, 0.24, g.position.y + 0.14), Vector3(g.end.x - 0.12, 0.31, g.end.y - 0.14), TOMB * 0.62, 0.03)
		_box(st, Vector3(g.position.x + 0.22, 0.28, g.position.y + 0.28), Vector3(g.end.x - 0.22, 0.36, g.end.y - 0.28), TOMB, 0.03)
		_box(st, Vector3(g.position.x + 0.42, 0.34, g.position.y + 0.75), Vector3(g.end.x - 0.42, 0.42, g.end.y - 0.75), TOMB * 0.9, 0.03)
		for k in 26:   # its worn frieze
			var t := float(k % 13) / 12.0
			var x := g.position.x + 0.06 if k < 13 else g.end.x - 0.06
			_limb(st, [Vector3(x - 0.05, 0.27, g.position.y + 0.1 + t * 2.4), Vector3(x, 0.285, g.position.y + 0.17 + t * 2.4), Vector3(x + 0.05, 0.27, g.position.y + 0.12 + t * 2.4)], [0.012, 0.024, 0.012], TOMB * 1.15, 5)
	_part(root, "Tomb", st, _carved({"grain": 12.0, "spread": 0.75}))
	var vines := _new_st()
	for v in [[Vector3(2.1, 0.13, 3.4), Vector3(3.3, 0.15, 2.5)], [Vector3(3.95, 0.12, 3.0), Vector3(3.65, 0.14, 1.2)], [Vector3(2.66, 1.0, 0.90), Vector3(2.55, 0.12, 1.4)],
			[Vector3(3.94, 1.06, 0.7), Vector3(3.92, 0.1, 1.3)], [Vector3(3.0, 0.56, 0.97), Vector3(3.1, 0.12, 1.02)], [Vector3(2.05, 0.13, 1.4), Vector3(2.4, 0.14, 2.9)]]:
		_vine(vines, v[0], v[1], rng)
	_part(root, "Vines", vines, _carved({"rough": 0.95}))

static func _niche(c: Vector3, along: Vector3, w: float, h: float) -> PackedVector3Array:
	var out := PackedVector3Array([c - along * w, c + along * w])
	for k in 7:
		var a := PI * float(k) / 6.0
		out.append(c + along * cos(a) * w + Vector3(0, h - w + sin(a) * w, 0))
	return out

static func _vine(st: SurfaceTool, a: Vector3, b: Vector3, rng: RandomNumberGenerator) -> void:
	var path: Array = []
	var radii: Array = []
	for k in 9:
		var t := float(k) / 8.0
		path.append(a.lerp(b, t) + Vector3(rng.randf_range(-0.07, 0.07), 0.01, rng.randf_range(-0.07, 0.07)))
		radii.append(lerpf(0.022, 0.012, t))
	_limb(st, path, radii, VINE * rng.randf_range(0.8, 1.3), 5)

# A stone pine cone: rows of scales on an egg.
static func _cone(st: SurfaceTool, foot: Vector3, r: float, c: Color, rng: RandomNumberGenerator) -> void:
	st.set_color(Color(c * 0.5, 1.0))
	RemakeMeshKit.add_blob(st, foot + Vector3(0, r * 0.95, 0), Vector3(r * 0.86, r * 1.0, r * 0.86), rng, 1, 0.0)
	for row in 5:
		var lat := lerpf(-0.75, 1.15, float(row) / 4.0)
		var n: int = [8, 9, 9, 7, 4][row]
		for k in n:
			var a := TAU * (float(k) + 0.5 * float(row % 2)) / float(n)
			var d := Vector3(cos(a) * cos(lat), sin(lat) * 1.12, sin(a) * cos(lat))
			st.set_color(Color(c * rng.randf_range(1.0, 1.35), 1.0))
			var root_at := foot + Vector3(0, r * 0.95, 0) + d * r * 0.72
			_limb(st, [root_at - Vector3(0, r * 0.22, 0), root_at + d * r * 0.10, root_at + d * r * 0.24 + Vector3(0, r * 0.30, 0)], [r * 0.20, r * 0.30, r * 0.03], c * rng.randf_range(0.95, 1.35), 5)

# The winged figure over the grave: a stooping body, one arm up with a barbed spear, the wing spread to the east.
static func _statue(st: SurfaceTool, o: Vector3, rng: RandomNumberGenerator) -> void:
	var c := TOMB * 1.15
	var p := func(x: float, y: float, z: float) -> Vector3: return o + Vector3(x, y, z)
	_limb(st, [p.call(-0.10, 0, 0.04), p.call(-0.13, 0.22, 0.14), p.call(-0.07, 0.46, 0.0)], [0.065, 0.09, 0.13], c, 8)
	_limb(st, [p.call(0.11, 0, 0.0), p.call(0.15, 0.24, 0.10), p.call(0.07, 0.46, 0.0)], [0.065, 0.09, 0.13], c, 8)
	_limb(st, [p.call(0, 0.42, 0), p.call(0, 0.60, 0.03), p.call(0, 0.80, 0.02), p.call(0, 0.93, 0.0)], [0.17, 0.125, 0.19, 0.07], c, 9)
	_limb(st, [p.call(0, 0.90, 0), p.call(0.0, 1.02, 0.05), p.call(0.0, 1.14, 0.02)], [0.055, 0.09, 0.03], c, 8)
	for sgn in [-1.0, 1.0]:
		_limb(st, [p.call(0.05 * sgn, 1.08, 0.02), p.call(0.11 * sgn, 1.18, 0.0), p.call(0.09 * sgn, 1.27, 0.03)], [0.03, 0.02, 0.005], c, 6)
	_limb(st, [p.call(-0.14, 0.86, 0.0), p.call(-0.28, 0.98, 0.06), p.call(-0.24, 1.22, 0.06)], [0.06, 0.045, 0.035], c, 7)
	_limb(st, [p.call(-0.24, 1.10, 0.06), p.call(-0.25, 1.32, 0.05), p.call(-0.26, 1.42, 0.05), p.call(-0.27, 1.74, 0.04)], [0.03, 0.035, 0.075, 0.006], c, 7)
	_limb(st, [p.call(0.14, 0.86, 0.0), p.call(0.26, 0.70, 0.08), p.call(0.16, 0.56, 0.16)], [0.055, 0.04, 0.03], c, 7)
	_limb(st, [p.call(0.0, 0.42, -0.06), p.call(0.16, 0.22, -0.2), p.call(0.3, 0.04, -0.12), p.call(0.42, 0.0, 0.0)], [0.05, 0.04, 0.03, 0.01], c, 6)
	var root_r: Vector3 = p.call(0.08, 0.84, -0.08)
	for w in [[root_r, [Vector3(0.24, 1.32, -0.10), Vector3(0.62, 1.30, -0.14), Vector3(0.82, 0.98, -0.12), Vector3(0.66, 0.74, -0.12), Vector3(0.42, 0.60, -0.10), Vector3(0.18, 0.50, -0.10)]],
			[p.call(-0.06, 0.84, -0.10), [Vector3(-0.10, 1.12, -0.26), Vector3(-0.22, 0.92, -0.34), Vector3(-0.18, 0.60, -0.30)]]]:
		var tips: Array = w[1]
		for k in tips.size():
			var t: Vector3 = o + tips[k]
			_limb(st, [w[0], (w[0] as Vector3).lerp(t, 0.55) + Vector3(0, 0.05, 0), t], [0.03, 0.018, 0.006], c, 6)
			if k > 0:   # the skin between two fingers, sagging
				var q: Vector3 = o + tips[k - 1]
				var sag := (q + t + (w[0] as Vector3) * 0.7) / 2.7
				st.set_color(Color(c * 0.8, 1.0))
				for tri in [[w[0], q, sag], [w[0], sag, t]]:
					var fn := ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
					RemakeMeshKit.add_polygon(st, PackedVector3Array(tri), fn)
					RemakeMeshKit.add_polygon(st, PackedVector3Array(tri), -fn)

# The open grave: a carved band under the kerb, brick below it in the red light of a door at the bottom, steps at the foot.
static func _grave(root: Node3D, rng: RandomNumberGenerator) -> void:
	var g := GRAVE
	var rim := PackedVector2Array([g.position, Vector2(g.end.x, g.position.y), g.end, Vector2(g.position.x, g.end.y)])
	var x := g.position.x
	var z0 := g.position.y
	var z1 := g.end.y
	var pit := _new_st()
	var wall := func(y0: float, y1: float, c: Color, st: SurfaceTool) -> void:
		_press(st, rim, [Vector3(x, y1, z0), Vector3(x, y1, z1), Vector3(x, y0, z1), Vector3(x, y0, z0)], Vector3.RIGHT, c)
		_press(st, rim, [Vector3(x, y1, z0), Vector3(g.end.x, y1, z0), Vector3(g.end.x, y0, z0), Vector3(x, y0, z0)], Vector3.BACK, c * 0.8)
	wall.call(-0.08, 0.0, TOMB * 0.8, pit)
	wall.call(-0.42, -0.08, TOMB_DARK * 0.5, pit)
	wall.call(-0.50, -0.42, TOMB * 0.6, pit)
	_part(root, "Band", pit, _carved({"grain": 12.0})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bricks := _new_st()
	wall.call(-1.5, -0.50, Color(0.42, 0.20, 0.17), bricks)
	for k in 5:   # the steps come down from the foot of the grave
		var za := z1 - 0.26 * float(k)
		var y := -0.28 * float(k + 1)
		_press(bricks, rim, [Vector3(x, y, za - 0.26), Vector3(g.end.x, y, za - 0.26), Vector3(g.end.x, y, za), Vector3(x, y, za)], Vector3.UP, TOMB_DARK.lerp(Color(0.40, 0.16, 0.13), float(k) / 5.0))
	_press(bricks, rim, [Vector3(x, -1.45, z0), Vector3(g.end.x, -1.45, z0), Vector3(g.end.x, -1.45, z1), Vector3(x, -1.45, z1)], Vector3.UP, Color(0.34, 0.12, 0.10))
	_part(root, "PitBricks", bricks, _carved({"course": 0.10})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := _new_st()
	_press(glow, rim, [Vector3(x + 0.25, -0.62, z0 + 0.01), Vector3(g.end.x - 0.05, -0.62, z0 + 0.01), Vector3(g.end.x - 0.05, -1.44, z0 + 0.01), Vector3(x + 0.25, -1.44, z0 + 0.01)], Vector3.BACK, EMBER)
	_part(root, "DoorGlow", glow, _carved({"glow": 1.0})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the scrolls on the band: raised, so they are pressed with it, a little nearer
	var scroll := _new_st()
	for k in 9:
		var z := z0 + 0.12 + float(k) * 0.285
		var tone := TOMB * rng.randf_range(1.1, 1.45)
		for s in [[0.0, 0.0, 0.10, 0.10], [0.08, -0.12, 0.17, 0.02], [0.15, 0.0, 0.24, 0.08]]:
			var ya := -0.24 + float(s[1])
			_press(scroll, rim, [Vector3(x + 0.02, ya + 0.10, z + float(s[0])), Vector3(x + 0.02, ya + 0.07, z + float(s[2])), Vector3(x + 0.02, ya - 0.07 + float(s[3]) * 0.3, z + float(s[2]) - 0.02), Vector3(x + 0.02, ya - 0.05, z + float(s[0]) + 0.01)], Vector3(1.0, 0.5, 0.2), tone)
	_part(root, "Scrolls", scroll, _carved()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heat_light(root, Vector3(3.0, 0.25, 1.9), Color(1.0, 0.25, 0.12), 0.18, 1.0)
