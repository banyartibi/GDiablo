class_name RemakeTreeGenerator
extends RefCounted

# A Tristram tree in late autumn (item 92, after the original's Town): a crooked, bare trunk that forks into thin
# branches, with a loose cloud of rust-red leaves on the twigs and gaps one can see through. Origin at the cell's
# corner, the trunk stays inside the centre 0.6 x 0.6; the crown may overhang the neighbours, as Diablo's trees do.
# SHAPES meshes are built once and shared by every tree (the last one is bare); a tree only turns, scales and picks
# one of LEAF_TINTS leaf colours, so Forward+ draws equal trees together.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const SH_WOOD := preload("res://shaders/remake/remake_wood.gdshader")
const SH_LEAVES := preload("res://shaders/remake/remake_leaves.gdshader")

const SHAPES := 5
const BARE_SHAPE := 4
const SPARSE_SHAPE := 5   # a few leaves on the twigs; only where the Town asks for it
const MIN_HEIGHT := 2.9
const MAX_HEIGHT := 4.0
const FOOT_RADIUS := 0.299 / MAX_HEIGHT   # the roots of the tallest tree still end inside the cell's centre
const LEAF_TINTS: Array[Color] = [Color(0.345, 0.225, 0.215), Color(0.300, 0.205, 0.190), Color(0.350, 0.240, 0.215)]

static var _shapes: Array = []        # [trunk mesh, leaf mesh or null], heights normalised to 1
static var _bark: ShaderMaterial = null
static var _leaves: Array = []

static func shape_of(seed: int) -> int:
	return absi(hash(Vector2i(seed, 7717))) % SHAPES

# shape and height: 0..SHAPES and units where the caller knows what stands there; else the seed decides
static func build(seed: int, shape_id := -1, height := 0.0) -> Node3D:
	_make_shared()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(seed, 7717))
	var root := Node3D.new()
	root.name = "RemakeTree"
	var shape: Array = _shapes[shape_id if shape_id >= 0 else shape_of(seed)]
	var h := rng.randf_range(MIN_HEIGHT, MAX_HEIGHT)
	if height > 0.0:
		h = height * rng.randf_range(0.94, 1.0)
	var at := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(h, h, h)), Vector3(0.5, 0, 0.5))
	var trunk := MeshInstance3D.new()
	trunk.name = "Trunk"
	trunk.mesh = shape[0]
	trunk.material_override = _bark
	trunk.transform = at
	root.add_child(trunk)
	if shape[1] != null:
		var canopy := MeshInstance3D.new()
		canopy.name = "Canopy"
		canopy.mesh = shape[1]
		canopy.material_override = _leaves[rng.randi() % _leaves.size()]
		canopy.transform = at
		root.add_child(canopy)
	return root

static func _make_shared() -> void:
	if not _shapes.is_empty():
		return
	_bark = ShaderMaterial.new()
	_bark.shader = SH_WOOD
	_bark.set_shader_parameter("grain_vertical", true)
	_bark.set_shader_parameter("base_color", Color(0.092, 0.084, 0.108))
	for c in LEAF_TINTS:
		var m := ShaderMaterial.new()
		m.shader = SH_LEAVES
		m.set_shader_parameter("leaf_color", c)
		_leaves.append(m)
	for k in SHAPES + 1:
		_shapes.append(_grow(k))

# One shape: the trunk forks three times; every twig end carries a small cloud of leaves. Built in any size, then
# scaled to height 1.
static func _grow(k: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(k, 40961))
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tips: Array[Vector3] = []
	var fork := Vector3(rng.randf_range(-0.04, 0.04), rng.randf_range(0.26, 0.36), rng.randf_range(-0.04, 0.04))
	var foot := 0.033
	add_limb(wood, Vector3.ZERO, fork * 0.5 + Vector3(rng.randf_range(-0.015, 0.015), 0, rng.randf_range(-0.015, 0.015)), foot * 1.25, foot, 8)
	add_limb(wood, fork * 0.5, fork, foot, foot * 0.82, 8)
	for r in 4:   # root flare
		var a := TAU * (float(r) + rng.randf_range(-0.2, 0.2)) / 4.0
		add_limb(wood, Vector3(cos(a) * 0.066, 0.0, sin(a) * 0.066), Vector3(0, 0.07, 0), 0.008, foot * 0.7, 5)
	var boughs := 3 + rng.randi() % 2
	for b in boughs:
		var a := TAU * (float(b) + rng.randf_range(-0.22, 0.22)) / float(boughs)
		var out := Vector3(cos(a), 0, sin(a))
		_branch(wood, tips, rng, fork, (out * rng.randf_range(0.85, 1.25) + Vector3.UP * rng.randf_range(0.65, 0.95)).normalized(),
			rng.randf_range(0.20, 0.27), foot * 0.6, 3)
	_branch(wood, tips, rng, fork, Vector3(rng.randf_range(-0.25, 0.25), 1.0, rng.randf_range(-0.25, 0.25)).normalized(), 0.24, foot * 0.62, 3)
	var trunk := RemakeMeshKit.commit(wood)
	var leaves: ArrayMesh = null
	if k != BARE_SHAPE:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var mid := Vector3(0, 0.62, 0)
		for t in tips:
			if rng.randf() < 0.12:
				continue   # a bare twig: the gaps
			for _i in (rng.randi_range(3, 7) if k == SPARSE_SHAPE else rng.randi_range(15, 23)):
				var off := Vector3(rng.randfn(0.0, 0.052), rng.randfn(0.0, 0.024), rng.randfn(0.0, 0.052))
				_leaf(st, t + off, (t + off - mid).normalized(), rng)
		leaves = st.commit()
	var top := trunk.get_aabb().end.y
	if leaves != null:
		top = maxf(top, leaves.get_aabb().end.y)
	return [_scaled(trunk, 1.0 / top, FOOT_RADIUS), null if leaves == null else _scaled(leaves, 1.0 / top)]

static func _branch(st: SurfaceTool, tips: Array[Vector3], rng: RandomNumberGenerator, from: Vector3, dir: Vector3, length: float, r: float, depth: int) -> void:
	# two pieces with a bend: a straight stick looks drawn with a ruler
	var bend := dir.rotated(_any_axis(dir, rng), rng.randf_range(0.12, 0.38))
	var mid := from + dir * length * 0.5
	var to := mid + bend * length * 0.5
	var segs := 6 if depth == 3 else (4 if depth == 2 else 3)
	add_limb(st, from, mid, r, r * 0.8, segs)
	add_limb(st, mid, to, r * 0.8, r * 0.55, segs)
	if depth <= 1:
		tips.append(to)
		tips.append(mid + bend * length * 0.2)
		return
	var n := 2 + (1 if rng.randf() < 0.65 else 0)
	for i in n:
		var d := bend.rotated(_any_axis(bend, rng), rng.randf_range(0.35, 0.85))
		d.y = maxf(d.y, -0.12)   # twigs droop a little, never hang
		_branch(st, tips, rng, to if i > 0 else mid + bend * length * 0.35, d.normalized(), length * rng.randf_range(0.55, 0.78), r * 0.52, depth - 1)

static func _any_axis(dir: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).cross(dir)
	return v.normalized() if v.length() > 0.05 else dir.cross(Vector3(0.31, 0.2, 0.9)).normalized()

# A tapered limb between two points, open at both ends (they sit in one another).
static func add_limb(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, segs: int) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.8 else Vector3.FORWARD).normalized()
	var v := axis.cross(u)
	var length := (b - a).length()
	for k in segs:
		var a0 := TAU * float(k) / float(segs)
		var a1 := TAU * float(k + 1) / float(segs)
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		var fn := (d0 + d1).normalized()
		var u0 := a0 * ra
		var u1 := a1 * ra
		RemakeMeshKit._tri(st, a + d0 * ra, a + d1 * ra, b + d1 * rb, d0, d1, d1, fn, Vector2(u0, length), Vector2(u1, length), Vector2(u1, 0))
		RemakeMeshKit._tri(st, a + d0 * ra, b + d1 * rb, b + d0 * rb, d0, d1, d0, fn, Vector2(u0, length), Vector2(u1, 0), Vector2(u0, 0))

# One leaf: a small diamond of two triangles, lit as part of the crown (its normal points out of it); the colour's
# red channel varies the tint, green is how deep inside the crown it sits.
static func _leaf(st: SurfaceTool, at: Vector3, out: Vector3, rng: RandomNumberGenerator) -> void:
	var s := rng.randf_range(0.014, 0.025)
	var t := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1)).normalized()
	var w := t.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
	var n := (out + Vector3.UP * 0.55 + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))).normalized()
	st.set_color(Color(rng.randf(), clampf(out.y * 0.5 + 0.5, 0.0, 1.0), 0.0))
	st.set_normal(n)
	for p: Vector3 in [at - t * s, at + w * s * 0.55, at + t * s, at - t * s, at + t * s, at - w * s * 0.55]:
		st.add_vertex(p)

# `foot`: the widest the lowest part (the roots) may be after the scaling; 0 = as it is.
static func _scaled(mesh: ArrayMesh, k: float, foot := 0.0) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in pos.size():
		pos[i] *= k
		var r := Vector2(pos[i].x, pos[i].z).length()
		if foot > 0.0 and pos[i].y < 0.1 and r > foot:
			pos[i].x *= foot / r
			pos[i].z *= foot / r
	arrays[Mesh.ARRAY_VERTEX] = pos
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
