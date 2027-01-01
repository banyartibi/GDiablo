extends Node3D

# The floor items of the Definitive look in 3D (plan items 74 and 93): gold as heaps of coins (gold_pile.gd), everything else
# as its own model (item_models.gd), in the size, the lie and the fall of the original (item_floor.gd). One node per engine
# item id. The engine places, drops, lists and picks up every item (GEMINI.md Rule #8); this only draws. draws() tells the
# view which 2D sprites to hide; labels and loot beams stay 2D.

const GoldPile = preload("res://scripts/remake/items/gold_pile.gd")
const Models = preload("res://scripts/remake/items/item_models.gd")
const Floor = preload("res://scripts/remake/items/item_floor.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const Silhouette = preload("res://scripts/remake/silhouette.gd")

const MAGIC_ROCK := 76          # floats over its stand from frame 10 on, and never "lands"
const MAGIC_ROCK_LIFT := 0.86

var nodes: Dictionary = {}      # engine item id -> Node3D with "Body" and "Shade"

static var _shade_mesh: PlaneMesh = null
static var _hosts := 0


func _init() -> void:
	name = "RemakeItems"


func _enter_tree() -> void:
	_hosts += 1
	Models.warm()


## At a level change the new layer may come before the old one goes: only the last one ends the building.
func _exit_tree() -> void:
	_hosts -= 1
	if _hosts == 0:
		Models.stop()


func _process(delta: float) -> void:
	advance(delta)


## The graphic is drawn here from this frame on.
static func draws(icurs: int) -> bool:
	return GoldPile.tier_for_curs(icurs) >= 0 or Models.ready(icurs)


## items: [{"id", "curs_id" (engine _iCurs), "tile_x", "tile_y", "anim_frame"}], the engine's floor items this frame.
## `cover`: where a wall may hide something (Silhouette.cover_of()); what lies behind one shows through it (owner, 2026-12-30).
func update(items: Array, cover := PackedByteArray(), in_town := false) -> void:
	var seen := {}
	for it: Dictionary in items:
		var id := int(it.get("id", -1))
		var curs := int(it.get("curs_id", -1))
		if id < 0:
			continue
		if not draws(curs):
			Models.request(curs)
			continue
		seen[id] = true
		var key := Vector3i(curs, int(it.get("tile_x", 0)), int(it.get("tile_y", 0)))
		var last := Floor.last_frame(curs)
		var frame := clampi(int(it.get("anim_frame", last)), 0, last)
		var n: Node3D = nodes.get(id, null)
		if n != null and n.get_meta(&"key") != key:
			n.queue_free()
			n = null
		if n == null:
			n = piece(key)
			add_child(n)
			n.set_meta(&"t", float(frame) / float(maxi(last, 1)))
			nodes[id] = n
			n.set_meta(&"frame", frame)
			_place(n)
		n.set_meta(&"frame", frame)
		var hidden := in_town or (not cover.is_empty() and Silhouette.may_hide(Vector2i(key.y, key.z), cover))
		var shape: ShaderMaterial = Silhouette.of(Silhouette.LOOT, in_town) if hidden else null
		var body: MeshInstance3D = n.get_node(^"Body")
		if body.material_overlay != shape:
			body.material_overlay = shape
	for id: int in nodes.keys():
		if not seen.has(id):
			(nodes[id] as Node).queue_free()
			nodes.erase(id)


## Moves what falls: between two engine frames the body goes on, but never past the next one.
func advance(delta: float) -> void:
	Models.collect()
	for n: Node3D in nodes.values():
		var t: float = n.get_meta(&"t")
		var key: Vector3i = n.get_meta(&"key")
		if key.x == MAGIC_ROCK:
			_place(n)
			continue
		if t >= 1.0:
			continue
		var last := float(maxi(Floor.last_frame(key.x), 1))
		var frame: int = n.get_meta(&"frame")
		n.set_meta(&"t", clampf(t + delta * Floor.FPS / last, float(frame) / last, minf(float(frame + 1) / last, 1.0)))
		_place(n)


func drawn_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	for id: int in nodes:
		out.append(id)
	return out


func clear() -> void:
	for n: Node in nodes.values():
		if is_instance_valid(n):
			n.queue_free()
	nodes.clear()


## An item as it lies there: (curs id, tile x, tile y); its model must be ready.
static func piece(key: Vector3i) -> Node3D:
	var n := Node3D.new()
	n.set_meta(&"key", key)
	n.position = RemakeProjection.hero_world(float(key.y), float(key.z))
	var tier := GoldPile.tier_for_curs(key.x)
	var body: MeshInstance3D
	var rest := Transform3D.IDENTITY
	if tier >= 0:
		# variant and turn from the cell, so the same drop looks the same every frame and after a reload
		body = GoldPile.build(tier, (key.y * 7 + key.z * 13) % 3)
		rest.basis = Basis(Vector3.UP, float((key.y * 31 + key.z * 17) % 12) * TAU / 12.0)
	else:
		body = MeshInstance3D.new()
		body.mesh = Models.mesh(key.x)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rest = Models.floor_pose(key.x)
	body.name = "Body"
	n.set_meta(&"rest", rest)
	n.add_child(body)
	if tier < 0:
		n.add_child(_shade(rest * body.mesh.get_aabb()))
	return n


## Where the middle of a model at rest is on the screen, in the 2D view's px from the middle of its cell.
static func middle(icurs: int) -> Vector2:
	return RemakeProjection.world_to_screen_px((Models.floor_pose(icurs) * Models.mesh(icurs).get_aabb()).get_center())


## The body at its height and turn; its shadow stays on the floor and fades with the height.
func _place(n: Node3D) -> void:
	var key: Vector3i = n.get_meta(&"key")
	var t: float = n.get_meta(&"t")
	var rest: Transform3D = n.get_meta(&"rest")
	var up := Floor.height(key.x, t)
	if key.x == MAGIC_ROCK:
		up = MAGIC_ROCK_LIFT if int(n.get_meta(&"frame")) >= 10 else 0.0
		t = 1.0
	var body: MeshInstance3D = n.get_node(^"Body")
	body.transform = Transform3D(Floor.tumble(key.x, t) * rest.basis, rest.origin + Vector3.UP * up)
	var shade := n.get_node_or_null(^"Shade") as MeshInstance3D
	if shade != null:
		shade.transparency = clampf(0.35 + up * 0.35, 0.0, 1.0)


## A soft dark spot, a little to the lower left like the shadows in the original pictures.
static func _shade(box: AABB) -> MeshInstance3D:
	if _shade_mesh == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 1))
		g.set_color(1, Color(0, 0, 0, 0))
		g.add_point(0.45, Color(0, 0, 0, 0.75))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.width = 64
		tex.height = 64
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = tex
		mat.disable_receive_shadows = true
		_shade_mesh = PlaneMesh.new()
		_shade_mesh.material = mat
	var s := MeshInstance3D.new()
	s.name = "Shade"
	s.mesh = _shade_mesh
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.scale = Vector3(box.size.x * 0.66 + 0.04, 1.0, box.size.z * 0.66 + 0.04)
	s.position = Vector3(-0.03, 0.012, 0.03)
	return s
