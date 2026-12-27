class_name RemakeFenceGenerator
extends RefCounted

# A weathered wooden fence run: a post on every cell edge and two rails between them. The root sits at the
# run's corner and everything stays inside [0, len] x [0, 1] (or the transposed box), so a fence never
# covers a cell next to its own. Built along local X, then turned for runs along Z.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const SH_WOOD := preload("res://shaders/remake/remake_wood.gdshader")
const SH_CARVED := preload("res://shaders/remake/remake_carved.gdshader")

const POST_SIZE := 0.14
const RAIL_THICK := 0.06
const RAIL_DEPTH := 0.07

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

static func build(length_cells: int, along_x: bool, seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(seed, length_cells, 7))
	var n := maxi(length_cells, 1)
	var len := float(n)
	var root := Node3D.new()
	root.name = "RemakeFence"
	var body := Node3D.new()
	body.name = "Body"
	if not along_x:
		body.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(1.0, 0.0, 0.0))
	root.add_child(body)

	var tint := Color(0.20, 0.14, 0.10) * rng.randf_range(0.85, 1.15)
	tint.a = 1.0
	var h := rng.randf_range(0.96, 1.04)
	var half := POST_SIZE * 0.5

	var st := _new_st()
	for i in n + 1:
		var x := clampf(float(i), half, len - half)
		var ph := h + rng.randf_range(-0.04, 0.04)
		RemakeMeshKit.add_bevel_box(st, Vector3(x, ph * 0.5, 0.5), Vector3(POST_SIZE, ph, POST_SIZE), 0.02)
	_part(body, "Posts", st, _mat(SH_WOOD, {"base_color": tint, "grain_vertical": true}))

	st = _new_st()
	for ry in [h * 0.38, h * 0.78]:
		var y: float = ry + rng.randf_range(-0.02, 0.02)
		RemakeMeshKit.add_bevel_box(st, Vector3(len * 0.5, y, 0.5 + half * 0.4), Vector3(len - POST_SIZE, RAIL_THICK, RAIL_DEPTH), 0.015)
	_part(body, "Rails", st, _mat(SH_WOOD, {"base_color": tint * 0.92, "grain_vertical": false}))
	return root

# A dry-stone wall run (Tristram's field walls) inside [0, len] x [0, 1] like a fence.
static func build_stone(length_cells: int, along_x: bool, seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(seed, length_cells, 23))
	var len := float(maxi(length_cells, 1))
	var root := Node3D.new()
	root.name = "RemakeStoneWall"
	var body := Node3D.new()
	body.name = "Body"
	if not along_x:
		body.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(1.0, 0.0, 0.0))
	root.add_child(body)
	# item 92, after the original's: flat dark slabs in thin courses, the crown stepped where stones have fallen. The faces
	# are plain and the shader lays the courses; only the crown is made of single stones.
	var st := _new_st()
	var x := 0.22
	var end := len - 0.22
	var h := rng.randf_range(0.86, 0.98)
	while x < end - 0.01:
		var w := minf(rng.randf_range(0.28, 0.62), end - x)
		if end - x - w < 0.25:
			w = end - x
		h = clampf(h + rng.randf_range(-0.18, 0.18), 0.62, 0.98)
		for side in [-1.0, 1.0]:   # south and north when it runs along x, east and west when turned
			var shade: Color = DRY_S if along_x and side > 0.0 else DRY_E
			st.set_color(shade)
			var z := 0.5 + 0.24 * float(side)
			RemakeMeshKit.add_polygon(st, PackedVector3Array([Vector3(x, 0, z), Vector3(x + w, 0, z), Vector3(x + w, h, z - 0.03 * side), Vector3(x, h, z - 0.03 * side)]), Vector3(0, 0, side))
		for side in [-1.0, 1.0]:
			st.set_color(DRY_E if along_x else DRY_S)
			var ex: float = x if side < 0.0 else x + w
			RemakeMeshKit.add_polygon(st, PackedVector3Array([Vector3(ex, 0, 0.26), Vector3(ex, 0, 0.74), Vector3(ex, h, 0.71), Vector3(ex, h, 0.29)]), Vector3(side, 0, 0))
		var sx := x - 0.02
		while sx < x + w - 0.02:
			var sw := minf(rng.randf_range(0.20, 0.38), x + w + 0.02 - sx)
			st.set_color(Color(DRY_TOP * rng.randf_range(0.70, 1.25), 1.0))
			RemakeMeshKit.add_bevel_box(st, Vector3(sx + sw * 0.5, h + 0.03, 0.5 + rng.randf_range(-0.03, 0.03)), Vector3(sw - 0.015, rng.randf_range(0.07, 0.15), rng.randf_range(0.40, 0.56)), 0.02)
			sx += sw
		x += w
	_part(body, "Stones", st, _dry_stone())
	return root

const DRY_S := Color(0.112, 0.100, 0.135)
const DRY_E := Color(0.150, 0.134, 0.178)
const DRY_TOP := Color(0.135, 0.126, 0.165)
static var _dry_mat: ShaderMaterial = null

static func _dry_stone() -> ShaderMaterial:
	if _dry_mat == null:
		_dry_mat = ShaderMaterial.new()
		_dry_mat.shader = SH_CARVED
		for p in [["course", 0.105], ["brick", 2.9], ["joint", 0.30], ["spread", 1.9], ["grain", 9.0]]:
			_dry_mat.set_shader_parameter(p[0], p[1])
	return _dry_mat

# A plank footbridge over the stream, as plain as the original's: two stringers and cross planks on top, inside
# [0, len] x [0, 1] like a fence.
static func build_bridge(length_cells: int, along_x: bool, seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(seed, length_cells, 41))
	var len := float(maxi(length_cells, 1))
	var root := Node3D.new()
	root.name = "RemakeBridge"
	var body := Node3D.new()
	body.name = "Body"
	if not along_x:
		body.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(1.0, 0.0, 0.0))
	root.add_child(body)
	var tint := Color(0.17, 0.135, 0.15) * rng.randf_range(0.9, 1.1)
	tint.a = 1.0
	var deck := 0.14
	var st := _new_st()
	for z in [0.22, 0.78]:   # stringers resting on the banks
		RemakeMeshKit.add_bevel_box(st, Vector3(len * 0.5, (deck - 0.04) * 0.5, z), Vector3(len - 0.04, deck - 0.04, 0.12), 0.02)
	var x := 0.04
	while x < len - 0.05:   # cross planks, slightly uneven
		var w := minf(rng.randf_range(0.16, 0.22), len - 0.04 - x)
		RemakeMeshKit.add_bevel_box(st, Vector3(x + w * 0.5, deck - 0.02 + rng.randf_range(-0.01, 0.01), 0.5),
			Vector3(w - 0.015, 0.05, 0.86 + rng.randf_range(-0.04, 0.04)), 0.01)
		x += w
	_part(body, "Deck", st, _mat(SH_WOOD, {"base_color": tint, "grain_vertical": false}))
	return root

