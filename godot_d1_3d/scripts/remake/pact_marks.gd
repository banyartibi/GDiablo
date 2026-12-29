extends RefCounted

## The rings on the floor under a Warlock's demons (plan item 105): a thin red one that beats slowly under a demon weak enough to
## bind, a dim and still one under his own. The engine says which is which (get_pact_state). A ring hangs under what stands for
## the monster in the picture, a sprite of the first look or a figure of the second, so it goes and hides with it.

const RING := "PactRing"
const RADIUS := 0.5              # of a cell
const LIFT := 0.04               # above the floor and the blood on it
const COLOUR := Color(0.92, 0.07, 0.04)
const OWN := 0.4
const WEAK := Vector2(0.4, 1.0)  # least and most
const BEAT_S := 1.4
const FURY := preload("res://shaders/remake/remake_fury.gdshader")
const ON_HIMSELF := 0.45         # of his demons' glow: his clothes must stay seen

## Callable(id) -> what is drawn for this monster: a Node2D, a Node3D, or null when it is not in the picture.
var host_of: Callable
## Callable() -> the hero's own figure (RemakeCharacter) or null: with a flail in his hands Demonic Fury is on him too (item 152).
var himself: Callable

var _marks := {}                 # id -> &"weak" or &"own"
var _rings := {}                 # id -> its ring
var _raging := {}                # id -> the mesh that glows in Demonic Fury
var _his_glow: Node = null       # the hero's figure while it glows
var _clock := 0.0
static var _picture: GradientTexture2D
static var _materials := {}      # mark -> what all its rings in 3D share


func mark_of(id: int) -> StringName:
	return _marks.get(id, &"")


## Every frame. `state`: get_pact_state(), empty for any other hero. `monsters`: get_active_monsters_data().
func update(state: Dictionary, monsters: Array, delta := 0.0) -> void:
	_rage(state)
	_rage_himself(bool(state.get("fury_on_him", false)))
	if state.is_empty() and _rings.is_empty():
		_marks.clear()
		return
	_clock = fmod(_clock + delta, BEAT_S)
	_marks = _marks_in(state, monsters)
	for id: int in _rings.keys():
		var gone: bool = not _marks.has(id) or not is_instance_valid(_rings[id]) or _rings[id].get_parent() != _host(id)
		if gone:
			if is_instance_valid(_rings[id]):
				_rings[id].free()
			_rings.erase(id)
	var strength := {&"own": 1.0 if int(state.get("fury", 0)) > 0 else OWN, &"weak": lerpf(WEAK.x, WEAK.y, 0.5 + 0.5 * cos(TAU * _clock / BEAT_S))}
	for id: int in _marks:
		var host = _host(id)
		if host == null:
			continue
		if not _rings.has(id):
			_rings[id] = _on_figure() if host is Node3D else _on_sprite()
			host.add_child(_rings[id])
		_show(_rings[id], _marks[id], strength[_marks[id]])


func _rage_himself(on: bool) -> void:
	var him: Node = himself.call() if on and himself.is_valid() else null
	if is_instance_valid(_his_glow) and _his_glow != him:
		_his_glow.set_glow(null)
	_his_glow = him
	if him != null:
		him.set_glow(_fury_glow(ON_HIMSELF))


## Demonic Fury: his own glow, those that have a figure; in the first look only their rings are brighter.
func _rage(state: Dictionary) -> void:
	var own: Array = state.get("bound", []) + [state.get("demon_id", -1)] if int(state.get("fury", 0)) > 0 else []
	for id: int in _raging.keys():
		if not id in own or not is_instance_valid(_raging[id]):
			if is_instance_valid(_raging[id]):
				_raging[id].set_glow(null)
			_raging.erase(id)
	for id: int in own:
		var host = _host(id)
		if _raging.has(id) or not host is Node3D:
			continue
		if host.has_method("set_glow"):
			host.set_glow(_fury_glow())
			_raging[id] = host


static func _fury_glow(strength := 1.0) -> ShaderMaterial:
	var key := StringName("fury %.2f" % strength)
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = FURY
		mat.set_shader_parameter("strength", strength)
		_materials[key] = mat
	return _materials[key]


static func _marks_in(state: Dictionary, monsters: Array) -> Dictionary:
	var out := {}
	var own: Array = state.get("bound", []) + [state.get("demon_id", -1)]
	var weak: Array = state.get("bindable", [])
	for m: Dictionary in monsters:
		if not m.get("is_visible", true) or m.get("dark", false):
			continue                 # a ring would give it away
		var id := int(m["id"])
		if id in own:
			out[id] = &"own"
		elif id in weak:
			out[id] = &"weak"
	return out


func _host(id: int) -> Variant:
	var host = host_of.call(id)
	return host if is_instance_valid(host) and not host.is_queued_for_deletion() else null


static func _show(ring: Node, mark: StringName, strength: float) -> void:
	if ring is Sprite2D:
		ring.self_modulate = Color(COLOUR, strength)
		return
	if not _materials.has(mark):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.disable_fog = true
		mat.albedo_texture = _ring_picture()
		_materials[mark] = mat
	ring.material_override = _materials[mark]
	_materials[mark].albedo_color = Color(COLOUR, strength)


static func _on_sprite() -> Sprite2D:
	var ring := Sprite2D.new()
	ring.name = RING
	ring.texture = _ring_picture()
	ring.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	ring.z_index = -1
	var wide := RADIUS * 2.0 * 32.0 * sqrt(2.0)     # a circle on the floor, seen as the floor is
	ring.scale = Vector2(wide, wide * 0.5) / ring.texture.get_size()
	ring.position.y = -20.0                         # the middle of the cell: the view puts the node this much below it
	return ring


static func _on_figure() -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = RING
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * RADIUS * 2.0
	ring.mesh = plane
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = LIFT
	return ring


static func _ring_picture() -> GradientTexture2D:
	if _picture == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.8, 0.9, 0.95, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		_picture = GradientTexture2D.new()
		_picture.gradient = g
		_picture.width = 128
		_picture.height = 128
		_picture.fill = GradientTexture2D.FILL_RADIAL
		_picture.fill_from = Vector2(0.5, 0.5)
		_picture.fill_to = Vector2(1.0, 0.5)
	return _picture
