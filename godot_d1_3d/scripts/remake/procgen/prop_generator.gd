class_name RemakePropGenerator
extends RefCounted

# A small clutter prop for one cell: crate stack, barrel pair, rock cluster or tree stump. Everything stays
# inside [0.1, 0.9]^2 of the cell, stands on y = 0 and is at most 1.2 tall.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const SH_WOOD := preload("res://shaders/remake/remake_wood.gdshader")
const SH_STONE := preload("res://shaders/remake/remake_stone.gdshader")
const SH_ROCK := preload("res://shaders/remake/remake_rock.gdshader")
const ROCK := Color(0.125, 0.145, 0.275)   # the original's indigo boulders, measured on its own pieces against the grass (item 92)

static func _mat(shader: Shader, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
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

static func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

enum Kind { CRATES = 0, BARRELS = 1, ROCKS = 2, STUMP = 3 }

# kind: one of Kind, or -1 to pick from the seed.
static func build(seed: int, kind: int = -1) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(seed, 31))
	var root := Node3D.new()
	root.name = "RemakeProp"
	var wood := Color(0.20, 0.14, 0.10) * rng.randf_range(0.85, 1.2)
	wood.a = 1.0
	var pick := rng.randi() % 4
	match pick if kind < 0 else kind:
		0:
			_crates(root, rng, wood)
		1:
			_barrels(root, rng, wood)
		2:
			_rocks(root, rng)
		_:
			_stump(root, rng, wood)
	return root

static func _crates(root: Node3D, rng: RandomNumberGenerator, wood: Color) -> void:
	var st := _new_st()
	var s1 := rng.randf_range(0.45, 0.55)
	RemakeMeshKit.add_bevel_box(st, Vector3(0.38, s1 * 0.5, 0.42), Vector3(s1, s1, s1), 0.03)
	var s2 := rng.randf_range(0.36, 0.44)
	RemakeMeshKit.add_bevel_box(st, Vector3(0.66, s2 * 0.5, 0.62), Vector3(s2, s2, s2), 0.03)
	var s3 := rng.randf_range(0.30, 0.38)
	if rng.randf() < 0.7:
		RemakeMeshKit.add_bevel_box(st, Vector3(0.40, s1 + s3 * 0.5, 0.42), Vector3(s3, s3, s3), 0.03)
	_part(root, "Crates", st, _mat(SH_WOOD, {"base_color": wood, "grain_vertical": false}))

static func _barrels(root: Node3D, rng: RandomNumberGenerator, wood: Color) -> void:
	var st := _new_st()
	for p in [[0.36, 0.40, 0.17], [0.66, 0.62, 0.15]]:
		var r: float = p[2] * rng.randf_range(0.95, 1.1)
		var h := rng.randf_range(0.62, 0.78)
		var base := Vector3(p[0], 0.0, p[1])
		RemakeMeshKit.add_cylinder(st, base, r * 0.88, r, h * 0.5, 10)
		RemakeMeshKit.add_cylinder(st, base + Vector3(0, h * 0.5, 0), r, r * 0.88, h * 0.5, 10)
	_part(root, "Barrels", st, _mat(SH_WOOD, {"base_color": wood * 0.9, "grain_vertical": true}))

# Item 92: broken boulders like the original's, blue and faceted: balls cut by random planes, flat faces. ROCK_SHAPES
# clusters are built once and shared; a cell only picks one and turns it by quarter turns, so equal rocks draw together.
const ROCK_SHAPES := 4
const ROCK_SHADES: Array[float] = [1.0, 0.88, 1.12]
static var _rock_meshes: Array[ArrayMesh] = []
static var _pebble_meshes: Array[ArrayMesh] = []
static var _boulder_meshes: Array[ArrayMesh] = []
static var _rock_mats: Array[ShaderMaterial] = []

static func make_rocks() -> void:
	if not _rock_meshes.is_empty():
		return
	for k in ROCK_SHAPES:
		_rock_meshes.append(_rock_cluster(k))
	for f in ROCK_SHADES:
		var c := ROCK * float(f)
		c.a = 1.0
		_rock_mats.append(_mat(SH_ROCK, {"base_color": c}))

# The shared clusters, each about the origin and standing on y = 0 (the boulder fields and the pebbles use them too).
static func rock_mesh(k: int) -> ArrayMesh:
	make_rocks()
	return _rock_meshes[k % ROCK_SHAPES]

# The same stones cut out of a coarser ball, a quarter of the triangles: for pebbles, some twenty pixels wide.
static func pebble_mesh(k: int) -> ArrayMesh:
	while _pebble_meshes.size() < ROCK_SHAPES:
		_pebble_meshes.append(_rock_cluster(_pebble_meshes.size(), 1))
	return _pebble_meshes[k % ROCK_SHAPES]

# A boulder for the Town's rock field, about the origin and inside a circle of half a cell: scaled to its cells it fills them and
# never lies on the way beside it (item 151). One great stone with one or two smaller ones against it.
static func boulder_mesh(k: int) -> ArrayMesh:
	while _boulder_meshes.size() < ROCK_SHAPES:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(_boulder_meshes.size(), 61417))
		var st := _new_st()
		_cut_stone(st, Vector3.ZERO, Vector3(0.49, rng.randf_range(0.46, 0.62), rng.randf_range(0.42, 0.48)), rng, 2)
		for i in rng.randi_range(1, 2):
			var r := rng.randf_range(0.15, 0.21)
			var a := rng.randf_range(0.0, PI) + PI * i
			_cut_stone(st, Vector3(cos(a) * (0.49 - r), 0, sin(a) * (0.49 - r)), Vector3(r, r * rng.randf_range(1.0, 1.6), r), rng, 1)
		_boulder_meshes.append(st.commit())
	return _boulder_meshes[k % ROCK_SHAPES]

static func rock_material(i: int) -> ShaderMaterial:
	make_rocks()
	return _rock_mats[i % ROCK_SHADES.size()]

static func _rocks(root: Node3D, rng: RandomNumberGenerator) -> void:
	make_rocks()
	var rocks := MeshInstance3D.new()
	rocks.name = "Rocks"
	rocks.mesh = _rock_meshes[rng.randi() % ROCK_SHAPES]
	rocks.material_override = _rock_mats[rng.randi() % _rock_mats.size()]
	rocks.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 * float(rng.randi() % 4)), Vector3(0.5, 0, 0.5))
	root.add_child(rocks)

# One cluster about the origin, inside +-0.4, standing on y = 0: a large stone and one to three splinters at its foot.
static func _rock_cluster(k: int, fine := 2) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(k, 90533))
	var st := _new_st()
	var big := rng.randf_range(0.24, 0.29)
	var at := Vector2(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06))
	_cut_stone(st, Vector3(at.x, 0, at.y), Vector3(big, big * rng.randf_range(1.0, 1.35), big * rng.randf_range(0.8, 1.0)), rng, fine)
	for _i in rng.randi_range(1, 3):
		var r := rng.randf_range(0.09, 0.14)
		var a := rng.randf_range(0.0, TAU)
		var d := 0.39 - r
		_cut_stone(st, Vector3(cos(a) * d, 0, sin(a) * d), Vector3(r, r * rng.randf_range(0.7, 1.1), r), rng, fine)
	return st.commit()

static func _cut_stone(st: SurfaceTool, foot: Vector3, radius: Vector3, rng: RandomNumberGenerator, fine := 2) -> void:
	var ico: Array = RemakeMeshKit._icosphere(fine)
	var verts: PackedVector3Array = (ico[0] as PackedVector3Array).duplicate()
	var faces: PackedInt32Array = ico[1]
	for _i in 13:
		var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.25, 1.0), rng.randf_range(-1, 1)).normalized()
		var reach := rng.randf_range(0.52, 0.86)
		for v in verts.size():
			var over := verts[v].dot(n) - reach
			if over > 0.0:
				verts[v] -= n * over
	for v in verts.size():
		verts[v] = foot + Vector3(verts[v].x * radius.x, (maxf(verts[v].y, -0.3) + 0.3) * radius.y, verts[v].z * radius.z)
	for i in range(0, faces.size(), 3):
		var a := verts[faces[i]]
		var b := verts[faces[i + 1]]
		var c := verts[faces[i + 2]]
		var fn := (b - a).cross(c - a)
		if fn.length() < 1e-7:
			continue
		fn = fn.normalized()
		if fn.dot((a + b + c) / 3.0 - (foot + Vector3(0, radius.y * 0.4, 0))) < 0.0:
			fn = -fn
		RemakeMeshKit._tri(st, a, b, c, fn, fn, fn, fn, Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(c.x, c.y))

static func _stump(root: Node3D, rng: RandomNumberGenerator, wood: Color) -> void:
	var st := _new_st()
	var r := rng.randf_range(0.2, 0.28)
	var h := rng.randf_range(0.3, 0.5)
	RemakeMeshKit.add_cylinder(st, Vector3(0.5, 0.0, 0.5), r * 1.2, r, h, 9)
	RemakeMeshKit.add_cylinder(st, Vector3(0.5, 0.0, 0.5), r * 1.35, r * 1.2, 0.08, 9)
	_part(root, "Stump", st, _mat(SH_WOOD, {"base_color": wood * 0.95, "grain_vertical": true}))
