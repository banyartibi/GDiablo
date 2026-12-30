class_name RemakeCheckpointStone
extends Node3D

# The checkpoint of a level in the Definitive Edition's look (plan item 155): a stone circle that rises a little out of the floor, cold and
# grey until the hero comes by; then light runs through its letters and stays. Both 3D layers keep one (keep()).

const Store := preload("res://scripts/remake/objects/object_store.gd")
const Silhouette := preload("res://scripts/remake/silhouette.gd")
const Iso := preload("res://scripts/remake/remake_projection.gd")
const SHADER := preload("res://shaders/remake/remake_checkpoint.gdshader")

const RUNES_REACH := 1.30        # tools/figures/objects_checkpoint.py REACH
const HIGH := 0.24               # and HIGH: how far its top is over the floor
const FOOT := 1.32               # who comes nearer than this begins to step up,
const TOP := 0.98                # and stands on it from here on
const WAKES := 1.7               # seconds
const LIGHT := Color(0.30, 0.55, 1.0)

var cell := Vector2i(-1, -1)
var level := -1
var _awake := 0.0
var _is_active := false
var _lamp: OmniLight3D
var _glow: Array[MeshInstance3D] = []
var _shade: MeshInstance3D
var _hidden := -1


## Three of them, each in its places (owner, 2026-12-30): a hewn slab among standing stones in the Caves and the Nest, iron horns round
## one in Hell and the Crypt, a mason's disc with a star in the town, the Cathedral and the Catacombs.
static func kind_of(on_level: int) -> StringName:
	if on_level in range(9, 13) or on_level in range(17, 21):
		return &"checkpoint_stones"
	return &"checkpoint_star" if on_level < 9 else &"checkpoint_horns"


## The layer's one stone after what the engine says of its checkpoint ({}: none). Returns it, or null.
static func keep(stone: Node3D, checkpoint: Dictionary, world: Node3D, cover: PackedByteArray, delta: float) -> Node3D:
	if checkpoint.is_empty():
		if stone != null:
			stone.queue_free()
		Iso.no_mound()
		return null
	if stone != null and (stone.cell != checkpoint["cell"] or stone.level != checkpoint["level"]):
		stone.queue_free()
		stone = null
	if stone == null:
		stone = new()
		stone.build(checkpoint)
		world.add_child(stone)
	Iso.mound = Vector2(stone.position.x, stone.position.z)
	Iso.mound_rises = Vector3(FOOT, TOP, HIGH)
	stone.show_state(checkpoint["active"], cover, delta)
	return stone


func build(checkpoint: Dictionary) -> void:
	var is_active: bool = checkpoint["active"]
	cell = checkpoint["cell"]
	level = checkpoint["level"]
	var kind := kind_of(level)
	name = "Checkpoint"
	position = Vector3(cell.x + 0.5, 0.0, cell.y + 0.5)
	Store.fill(self, kind)
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * RUNES_REACH * 2.0
	_part(disc, Vector3(0, HIGH + 0.012, 0), Vector3(-PI * 0.5, 0, 0), load("res://assets/objects/%s_runes.png" % kind))
	var ring := CylinderMesh.new()
	ring.top_radius = 0.98
	ring.bottom_radius = 0.92
	ring.height = 0.95
	ring.cap_top = false
	ring.cap_bottom = false
	ring.radial_segments = 40
	ring.rings = 1
	_part(ring, Vector3(0, HIGH + ring.height * 0.5, 0), Vector3.ZERO, null)
	var top := CylinderMesh.new()
	top.top_radius = 1.0
	top.bottom_radius = 1.0
	top.height = 0.01
	top.cap_bottom = false
	_shade = MeshInstance3D.new()
	_shade.name = "Shade"
	_shade.mesh = top
	_shade.position = Vector3(0, HIGH, 0)
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shade)
	_lamp = OmniLight3D.new()
	_lamp.name = "Light"
	_lamp.light_color = LIGHT
	_lamp.omni_range = 4.2
	_lamp.omni_attenuation = 1.1
	_lamp.position = Vector3(0, 0.85, 0)
	_lamp.light_specular = 0.0      # it would lie on the wet floor as a spot of its own
	_lamp.shadow_enabled = false
	add_child(_lamp)
	_is_active = is_active
	_awake = 1.0 if is_active else 0.0
	_shine()


# With `runes` the light in the letters, without them the light that rises over the edge.
func _part(mesh: Mesh, at: Vector3, turn: Vector3, runes: Texture2D) -> void:
	var rises := runes == null
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter(&"rises", rises)
	if not rises:
		m.set_shader_parameter(&"runes", runes)
	var part := MeshInstance3D.new()
	part.name = "Rising" if rises else "Runes"
	part.mesh = mesh
	part.material_override = m
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = at
	part.rotation = turn
	add_child(part)
	_glow.append(part)


func show_state(is_active: bool, cover: PackedByteArray, delta: float) -> void:
	_is_active = is_active
	var to := 1.0 if is_active else 0.0
	if _awake != to:
		_awake = move_toward(_awake, to, delta / WAKES)
		_shine()
	_shape(cover)


func _shine() -> void:
	for part in _glow:
		part.visible = _awake > 0.0
		part.set_instance_shader_parameter(&"awake", _awake)
	_lamp.visible = _awake > 0.0
	_lamp.light_energy = 1.5 * smoothstep(0.1, 1.0, _awake) + 1.6 * sin(PI * _awake)


# Behind a wall it shows as other things do, blue once it is awake: one flat disc, or its slabs would add up to a solid patch.
func _shape(cover: PackedByteArray) -> void:
	var hidden := 0
	if cover.size() == Silhouette.GRID * Silhouette.GRID and Silhouette.may_hide(cell, cover):
		hidden = 2 if _is_active else 1
	if hidden == _hidden:
		return
	_hidden = hidden
	_shade.visible = hidden != 0
	_shade.material_override = Silhouette.of(Silhouette.WAY if hidden == 2 else Silhouette.THING)


func _exit_tree() -> void:
	if Iso.mound == Vector2(position.x, position.z):
		Iso.no_mound()
