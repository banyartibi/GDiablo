class_name RemakeCathedralProps
extends RefCounted

# The Definitive level objects (plan item 94): what the dungeon layer places for the engine's objects, and what the set pieces and the
# loading scenes are dressed with. build() returns a detached Node3D whose origin is the cell's middle on the floor (world
# (x + 0.5, 0, y + 0.5) of cell (x, y)). All but the blood pools are sculpted models (RemakeObjectStore, assets/objects/), each after
# its picture in the original; the engine light map darkens them, so what the engine leaves dark stays dark.
#
# States are the object's own (chest closed / open, pedestal with 0..3 stones); cathedral_objects.gd says which one a picture frame
# means. apply_state() only reads the parts' metas:
#   META_STATES (PackedInt32Array)     the part is visible only in those states
#   META_POSES (Array of Transform3D)  the part's transform per state (a lid, a lever's handle)

const RemakeCathedralKit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Shared = preload("res://scripts/remake/dungeon/cathedral_props_shared.gd")
const Store = preload("res://scripts/remake/objects/object_store.gd")

const KINDS: Array[StringName] = [&"brazier", &"skull_fire", &"lever", &"skull_lever", &"crypt_lever", &"chest_small", &"chest_iron", &"chest_large",
	&"candle_stand", &"banner", &"wall_banner", &"skull_pile", &"bones", &"blood_pool", &"impaled_skeleton", &"crucifix", &"stone_stand", &"angel_statue",
	&"book_bone", &"book_hands", &"book_crypt", &"burning_cross", &"chained_body", &"impaled_1", &"impaled_2", &"impaled_3", &"impaled_4", &"impaled_5",
	&"impaled_6", &"impaled_7", &"torn_1", &"torn_2", &"torn_3", &"torn_4", &"torn_5", &"torn_6", &"beheaded_body", &"torch_wall", &"torch_bracket",
	&"sarcophagus", &"sealed_sarcophagus", &"king_tomb", &"crypt_sarcophagus", &"flame_hole", &"water_pool", &"trap_hole", &"bookcase", &"low_shelf", &"weapon_rack", &"armor_stand", &"barrel",
	&"pod", &"urn", &"shrine", &"goat_shrine", &"cauldron", &"blood_fountain", &"pure_fountain", &"murky_fountain", &"tear_fountain", &"pedestal",
	&"altar_boy", &"circle_star", &"circle_rings", &"lazarus_stand", &"mushroom_patch", &"crypt_lamp",
	&"stone_cross", &"stone_knight", &"burial_slabs", &"scaffold", &"broken_scaffold",
	&"tapestry", &"dead_torch", &"wall_breach", &"shoring", &"crypt_rocks", &"throne_demon", &"winged_demon", &"winged_demon_left", &"crypt_door_head", &"crypt_mask", &"lava_stump", &"pillar_stump", &"lava_pour"]
# Kinds that hang on a wall: modelled on the room face of the wall on the cell's ne edge, turned for a nw one.
const WALL_KINDS: Array[StringName] = [&"torch_wall", &"torch_bracket", &"trap_hole", &"wall_banner"]

const META_KIND := Shared.META_KIND
const META_STATE := Shared.META_STATE
const META_STATES := Shared.META_STATES
const META_POSES := Shared.META_POSES
const FLAME_COLOR := Shared.FLAME_COLOR
const FLAME_ENERGY := Shared.FLAME_ENERGY
const CIRCLES: Array[StringName] = [&"circle_star", &"circle_rings"]
const CIRCLE_COLOR := Color(1.0, 0.76, 0.36)
const RUSTED_IRON := Shared.RUSTED_IRON
const IRON_RUST := Shared.IRON_RUST
const BARREL_OAK := Shared.BARREL_OAK


# The seed turns what may stand at any angle (barrels, urns, bone piles) and shapes the blood pools; nothing else depends on it.
static func build(kind: StringName, seed: int, state: int = 0) -> Node3D:
	var k := KINDS.find(kind)
	if k < 0:
		push_error("RemakeCathedralProps: unknown kind %s" % kind)
		return null
	var root := Node3D.new()
	root.name = "Object" + str(kind).to_pascal_case()
	root.set_meta(META_KIND, kind)
	if kind == &"blood_pool":
		Shared._blood_pool(root, RemakeCathedralKit.seeded_rng(seed, 5, 40))
	else:
		var into := root
		var d := Store.data(kind)
		if d != null and bool(d.meta.get("spin", false)):
			into = Node3D.new()
			into.name = "Spin"
			into.rotation.y = RemakeCathedralKit.seeded_rng(seed, k, 40).randf() * TAU
			root.add_child(into)
		if not Store.fill(into, kind):
			push_error("RemakeCathedralProps: no baked object %s (scripts/bake_figures.sh)" % kind)
		if kind in CIRCLES:
			_shine(root)
	apply_state(root, kind, state)
	return root


# The light of a magic circle (plan item 127): on the walls round it, for one of them may hide the circle itself.
static func _shine(root: Node3D) -> void:
	var l := OmniLight3D.new()
	l.name = "Flame"             # the layer lets it live as a torch's
	l.light_color = CIRCLE_COLOR
	l.light_energy = FLAME_ENERGY * 0.55
	l.omni_range = 3.2
	l.omni_attenuation = 1.0
	l.position = Vector3(0.0, 0.45, 0.0)
	root.add_child(l)


# Shows a state on a node build() made for this kind. Instant; the layer animates by blending between the poses itself.
static func apply_state(node: Node3D, kind: StringName, state: int) -> void:
	var built: StringName = node.get_meta(META_KIND, &"")
	if built != kind:
		push_error("RemakeCathedralProps.apply_state: node is a %s, not a %s" % [built, kind])
		return
	_apply_state_to_children(node, maxi(state, 0))
	node.set_meta(META_STATE, state)


static func _apply_state_to_children(n: Node, s: int) -> void:
	for c in n.get_children():
		if c is Node3D:
			var c3: Node3D = c
			if c3.has_meta(META_STATES):
				var only: PackedInt32Array = c3.get_meta(META_STATES)
				c3.visible = only.has(s)
			if c3.has_meta(META_POSES):
				var poses: Array = c3.get_meta(META_POSES)
				c3.transform = poses[mini(s, poses.size() - 1)]
		_apply_state_to_children(c, s)


# ---------------------------------------------------------------------------------------------------------
# Delegates: the helpers cathedral_set_pieces.gd reaches through this facade.

static func _obox(st: SurfaceTool, c: Vector3, size: Vector3, basis: Basis) -> void:
	Shared._obox(st, c, size, basis)

static func _outline(rng: RandomNumberGenerator, lobes: int) -> PackedFloat32Array:
	return Shared._outline(rng, lobes)

static func _blood_material(wet: bool) -> ShaderMaterial:
	return Shared._blood_material(wet)

static func _splat(st: SurfaceTool, c: Vector3, r: float, outline: PackedFloat32Array, y: float) -> void:
	Shared._splat(st, c, r, outline, y)

static func _flat_material(key: String, c: Color, roughness: float) -> ShaderMaterial:
	return Shared._flat_material(key, c, roughness)
