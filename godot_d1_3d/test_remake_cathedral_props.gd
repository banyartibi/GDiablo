extends SceneTree

# The props facade (cathedral_props.gd): the same seed gives the same node, chests, sarcophagi and levers move their named part and
# put it back, a broken barrel is low, wall kinds hang on the room face, every material follows the engine light map.
# The sculpted models themselves (every kind and state, sizes, triangles, fires) are checked in test_definitive_objects.gd.

const PROPS_PATH := "res://scripts/remake/dungeon/cathedral_props.gd"
const RemakeCathedralKit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
# the named part that must move between state 0 and state 1
const MOVING_PART := {&"chest_small": "Lid", &"chest_iron": "Lid", &"chest_large": "Lid", &"sarcophagus": "Lid", &"crypt_sarcophagus": "Lid", &"lever": "Handle",
	&"skull_lever": "Handle", &"crypt_lever": "Handle"}
# kinds that look different with another seed: what may stand at any angle, and the blood pools
const SEEDED: Array[StringName] = [&"barrel", &"urn", &"pod", &"skull_pile", &"bones", &"cauldron", &"blood_pool"]

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

# Every visible MeshInstance3D under root with its transform relative to root.
func _collect_meshes(node: Node, xf: Transform3D, out: Array, visible_only: bool) -> void:
	for c in node.get_children():
		var cxf := xf
		if c is Node3D:
			var n3: Node3D = c
			if visible_only and not n3.visible:
				continue
			cxf = xf * n3.transform
		if c is MeshInstance3D:
			var mi: MeshInstance3D = c
			if mi.mesh != null:
				out.append([mi, cxf])
		_collect_meshes(c, cxf, out, visible_only)

func _aabb(root: Node3D, visible_only: bool = true) -> AABB:
	var parts: Array = []
	_collect_meshes(root, Transform3D.IDENTITY, parts, visible_only)
	var box := AABB()
	var first := true
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var xf: Transform3D = p[1]
		var b: AABB = xf * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func _vertices(root: Node3D) -> PackedVector3Array:
	var parts: Array = []
	_collect_meshes(root, Transform3D.IDENTITY, parts, false)
	var out := PackedVector3Array()
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var xf: Transform3D = p[1]
		for s in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for q in v:
				out.append(xf * q)
	return out

func _test_determinism(props: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var kinds: Array[StringName] = props.KINDS
	for k in kinds:
		var a: Node3D = props.build(k, 7)
		var b: Node3D = props.build(k, 7)
		var c: Node3D = props.build(k, 8)
		var va := _vertices(a)
		if va.is_empty():
			_fail("%s has no vertices" % k)
		if va != _vertices(b):
			_fail("%s: seed 7 twice gives different meshes" % k)
		if (va == _vertices(c)) == (k in SEEDED):
			_fail("%s: seeds 7 and 8 must %s" % [k, "differ" if k in SEEDED else "give the same (it stands one way)"])
		for n in [a, b, c]:
			n.free()
	if not _failed:
		print("  PASS: same seed same mesh; only what may stand at any angle differs by seed")
	_failed = _failed or was_failed

func _test_barrel(props: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var whole: Node3D = props.build(&"barrel", 7, 0)
	var broken: Node3D = props.build(&"barrel", 7, 1)
	var hw := _aabb(whole).size.y
	var hb := _aabb(broken).size.y
	if hb > hw * 0.75:
		_fail("a broken barrel (height %.2f) must stand clearly lower than a whole one (%.2f)" % [hb, hw])
	props.apply_state(whole, &"barrel", 1)
	if absf(_aabb(whole).size.y - hb) > 0.001:
		_fail("apply_state(barrel, 1) does not give the broken barrel (height %.3f vs %.3f)" % [_aabb(whole).size.y, hb])
	whole.free()
	broken.free()
	if not _failed:
		print("  PASS: barrel breaks with state 1 (lower stump, staves on the floor)")
	_failed = _failed or was_failed

func _test_moving_parts(props: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	for k in MOVING_PART:
		var part_name: String = MOVING_PART[k]
		if not (k in props.KINDS):
			continue
		var n: Node3D = props.build(k, 7, 0)
		var part := n.find_child(part_name, true, false) as Node3D
		if part == null:
			_fail("%s has no %s node" % [k, part_name])
			n.free()
			continue
		var closed := part.transform
		props.apply_state(n, k, 1)
		var open := part.transform
		var moved := open.origin.distance_to(closed.origin) + (open.basis.x - closed.basis.x).length() + (open.basis.y - closed.basis.y).length()
		if moved < 0.15:
			_fail("%s: state 1 moves %s only %.3f, want >= 0.15" % [k, part_name, moved])
		props.apply_state(n, k, 0)
		if not part.transform.is_equal_approx(closed):
			_fail("%s: state 0 does not put %s back" % [k, part_name])
		n.free()
	if not _failed:
		print("  PASS: chest and sarcophagus Lid, lever Handle move with state 1 and back")
	_failed = _failed or was_failed

# Spec section 5: what the engine leaves dark stays dark. Every mesh of every kind (hidden state parts too) uses
# a ShaderMaterial that samples the engine light map, unless its part is listed here with the reason.
const LIGHT_MAP_EXEMPT := {}   # part name -> reason; none today

func _test_light_map(props: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var kinds: Array[StringName] = props.KINDS
	for k in kinds:
		var node: Node3D = props.build(k, 7)
		var parts: Array = []
		_collect_meshes(node, Transform3D.IDENTITY, parts, false)
		for p in parts:
			var mi: MeshInstance3D = p[0]
			if LIGHT_MAP_EXEMPT.has(str(mi.name)):
				continue
			var label := "%s/%s" % [k, mi.name]
			var sm := mi.material_override as ShaderMaterial
			if sm == null or sm.shader == null:
				_fail("%s: material %s is not a ShaderMaterial (cannot follow the light map)" % [label, str(mi.material_override)])
				continue
			var code := sm.shader.code
			if code.find("remake_lightmap.gdshaderinc") < 0 or code.find("remake_light_sample") < 0:
				_fail("%s: shader %s does not sample the engine light map" % [label, sm.shader.resource_path])
		node.free()
	if not _failed:
		print("  PASS: every prop material follows the engine light map")
	_failed = _failed or was_failed

func _test_torch_wall_mount(props: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	# against the room face of a kit wall on the cell's NE (z-min) edge
	var face := -0.5 + float(RemakeCathedralKit.WALL_THICKNESS)
	for k: StringName in props.WALL_KINDS:
		var t: Node3D = props.build(k, 7, 0)
		var b := _aabb(t)
		if absf(b.position.z - face) > 0.03:
			_fail("%s back at z %.3f, want the NE wall's room face %.3f" % [k, b.position.z, face])
		if b.position.y < 0.6:
			_fail("%s hangs too low (bottom %.2f)" % [k, b.position.y])
		t.free()
	if not _failed:
		print("  PASS: wall kinds hang on the room face of a NE wall")
	_failed = _failed or was_failed

func _initialize() -> void:
	if not ResourceLoader.exists(PROPS_PATH):
		_fail("missing %s" % PROPS_PATH)
	else:
		var props: GDScript = load(PROPS_PATH)
		if props == null or not props.can_instantiate():
			_fail("%s does not load" % PROPS_PATH)
		else:
			_test_determinism(props)
			_test_barrel(props)
			_test_moving_parts(props)
			_test_torch_wall_mount(props)
			_test_light_map(props)
	if _failed:
		print("FAIL: test_remake_cathedral_props")
		quit(1)
	else:
		print("PASS: test_remake_cathedral_props")
		quit(0)
