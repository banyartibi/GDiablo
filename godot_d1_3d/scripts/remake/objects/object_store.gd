class_name RemakeObjectStore
extends RefCounted

# The baked Definitive level objects (assets/objects/<id>.res) as scene nodes. All of them share one material and equal objects share
# their meshes. A node built here follows the props' state metas (cathedral_props.gd): META_STATES the states a part shows in,
# META_POSES its transform per state.

const Data := preload("res://scripts/remake/objects/object_data.gd")
const Shared := preload("res://scripts/remake/dungeon/cathedral_props_shared.gd")
const SH_OBJECT := preload("res://shaders/remake/remake_object.gdshader")
const SH_FIRE := preload("res://shaders/remake/remake_fire.gdshader")
const DIR := "res://assets/objects/"

static var _data := {}
static var _material: ShaderMaterial = null
static var _fading: ShaderMaterial = null
static var _fire: ShaderMaterial = null
static var _quad: ArrayMesh = null


static func has(id: StringName) -> bool:
	return _data.has(id) or ResourceLoader.exists(DIR + str(id) + ".res")


static func data(id: StringName) -> Data:
	if not _data.has(id):
		_data[id] = load(DIR + str(id) + ".res") if has(id) else null
	return _data[id]


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SH_OBJECT
	return _material


# The see-through twin, for what belongs to a wall and fades with it (the instance's "fade", as the walls' own twin has it).
static func fading_material(alpha: float) -> ShaderMaterial:
	if _fading == null:
		var s := Shader.new()
		s.code = SH_OBJECT.code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode blend_mix, depth_draw_opaque;\n#define REMAKE_OBJECT_FADE")
		_fading = ShaderMaterial.new()
		_fading.shader = s
	_fading.set_shader_parameter("fade_alpha", alpha)
	return _fading


static func fire_material() -> ShaderMaterial:
	if _fire == null:
		_fire = ShaderMaterial.new()
		_fire.shader = SH_FIRE
		_fire.render_priority = 4      # after the floor mist, one plane over the whole map that would otherwise be painted over every fire
	return _fire


# The render layer of what holds a burning light, and nothing else's: a torch's bowl hangs right under its flame and would
# keep the light off the floor all round its foot. The other lights throw its shadow as any other's.
const FLAME_HOLDER := 1 << 16

# Fills `root` with the object's parts and fires.
static func fill(root: Node3D, id: StringName) -> bool:
	var d := data(id)
	if d == null:
		return false
	var holds: bool = not d.flames.is_empty() and float(d.flames[0]["light"]) > 0.0
	for p: Dictionary in d.parts:
		var mi := MeshInstance3D.new()
		mi.name = str(p["name"])
		mi.mesh = p["mesh"]
		mi.material_override = material()
		if holds:
			mi.layers = FLAME_HOLDER
		var poses: Array = p["poses"]
		if not poses.is_empty():
			mi.transform = poses[0]
			if poses.size() > 1:
				mi.set_meta(Shared.META_POSES, poses)
		_only(mi, p["only"])
		root.add_child(mi)
	for i in d.flames.size():
		var e: Dictionary = d.flames[i]
		add_fire(root, e["at"], e["size"], float(e["light"]), "" if i == 0 else str(i + 1), e["only"], float(e.get("wind", 0.0)), float(e.get("heat", 1.0)))
	return true


# A fire with its foot at `at`; the first of an object is "FlameMesh" with the light "Flame" (the layer lights and flickers it).
# wind: how far the tip is blown to the picture's right (world +x -z); heat: under 1 redder. The shader reads both from the basis:
# its y column is the fire's axis, its z column's length against the x column's is the heat.
static func add_fire(root: Node3D, at: Vector3, size: Vector2, light: float, suffix: String = "", only: PackedInt32Array = PackedInt32Array(), wind := 0.0, heat := 1.0) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "FlameMesh" + suffix
	mi.mesh = _fire_quad()
	mi.material_override = fire_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(Basis(Vector3(size.x, 0, 0), Vector3(wind * sqrt(0.5), size.y, -wind * sqrt(0.5)), Vector3(0, 0, size.x * heat)), at)
	_only(mi, only)
	root.add_child(mi)
	if light <= 0.0 or suffix != "":
		return
	var l := OmniLight3D.new()
	l.name = "Flame"
	l.light_color = Shared.FLAME_COLOR
	l.light_energy = Shared.FLAME_ENERGY * light
	l.omni_range = Shared.FLAME_RANGE
	l.omni_attenuation = 1.0
	l.position = at + Vector3(0.0, minf(size.y * 0.35, 0.18), 0.0)
	_only(l, only)
	root.add_child(l)


static func _only(n: Node3D, only: PackedInt32Array) -> void:
	if not only.is_empty():
		n.set_meta(Shared.META_STATES, only)


static func _fire_quad() -> ArrayMesh:
	if _quad == null:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		_quad = ArrayMesh.new()
		_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_quad.custom_aabb = AABB(Vector3(-0.6, 0, -0.6), Vector3(1.2, 1.0, 1.2))     # it turns in the shader
	return _quad
