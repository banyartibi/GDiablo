class_name RemakeCharacter
extends "res://scripts/remake/figures/figure_body.gd"

# A Definitive hero (plan docs/superpowers/plans/2026-12-23-indie-figures.md): the class's baked figure for the worn armour
# tier (assets/figures/hero_<class>_<l|m|h>.res, one skeleton for the three), the worn weapon, shield and helm as the item
# models of plan item 93, and a RemakeAnimator that follows the engine's player state through the figure's own tables.
# Host-agnostic: a 3D world (Town, dungeon) or the shared atlas viewport adds it as a child and calls drive() every
# frame. The engine decides every action, the gear and the position (GEMINI.md Rule #8); this only mirrors them.
#
# A weapon goes where the original carries it: in the fighting hand in the dungeon; in Tristram a sword hangs at the hip,
# an axe or staff is in the hand the figure's meta "town_hand" names. The dead hold nothing. Item models are built in the
# background when the engine changes the gear (drive), at once when a host sets it (set_gear: menu, tests).

const Reach = preload("res://scripts/remake/figures/figure_reach.gd")
const RemakeGearState = preload("res://scripts/remake/character/remake_gear.gd")
const RemakeAnimator = preload("res://scripts/remake/character/remake_animator.gd")
const RemakeEngineTables = preload("res://scripts/remake/character/remake_engine_tables.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")
const Items = preload("res://scripts/remake/figures/hero_items.gd")
const ItemModels = preload("res://scripts/remake/items/item_models.gd")
const ItemKit = preload("res://scripts/remake/items/item_kit.gd")
const Flail = preload("res://scripts/remake/figures/flail.gd")

const FIGURES: Array[String] = ["warrior", "rogue", "sorcerer", "monk", "bard", "barbarian", "warlock"]   # by the engine's HeroClass
const TIERS: Array[String] = ["l", "m", "h"]
const HELM := "helm"
const WARLOCK := 6

var hero_class := 0
var gear: RemakeGearState = null          # the gear shown now (this character's own copy)
var animator := RemakeAnimator.new()
var last_out: Dictionary = {}               # the animator's result of the last drive() (read-only for dev traces: action_key_passed, action)

var _moves: DefinitiveFigureData = null         # the light tier: its tables serve all three
var _scratch := RemakeGearState.new()
var _skin: ShaderMaterial = null
var _item_skin: ShaderMaterial = null
var _held := {}                            # "grip.R", "grip.L", HELM -> MeshInstance3D
var _flails := {}                          # slot -> the chain and ball of a flail held there
var _wanted := {}                          # the same keys -> icurs whose model is still being built
var _xray_pass: Material = null
var _light_map: Texture2D = null
var _town := false
var _dead := false


static func figure_id(cls: int, tier: int) -> String:
	return "hero_%s_%s" % [FIGURES[clampi(cls, 0, FIGURES.size() - 1)], TIERS[clampi(tier, 0, 2)]]


func _init(cls: int = 0) -> void:
	hero_class = cls
	_moves = Store.data(figure_id(cls, 0))
	# Every hero on the AAA path (item 65): finer grain, micro-detail texture, full PBR metal. The warlock was first.
	var more := {"aaa_hero": 1.0, "use_detail": 1.0, "detail_tex": load("res://assets/figures/detail_atlas.png")}
	more.merge(Store.albedo_more(_moves))
	_skin = Store.new_material([], more)
	_item_skin = ItemKit.material().duplicate() as ShaderMaterial
	super(_moves, _skin)
	name = "RemakeCharacter"
	set_gear(RemakeGearState.from_bridge({}))


## The animator's tables: (action, stance, town) -> table.
func library(action: String, stance: String, town: bool) -> Dictionary:
	if stance == "mace" and hero_class == WARLOCK and gear != null and gear.right_item == Flail.ICURS:
		stance = "flail"   # in both his hands (plan item 152); a maul he holds like a two-handed sword
	return _moves.table(action, stance, town)


## A second pass on everything of this character: the Town layer's silhouette through walls. null removes it.
func set_xray_pass(pass_material: Material) -> void:
	_xray_pass = pass_material
	_skin.next_pass = pass_material
	_item_skin.next_pass = pass_material


## The engine light map of a 3D dungeon world (112 x 112, one texel per cell); null: Town, the atlas.
func set_light_map(tex: Texture2D) -> void:
	_light_map = tex
	for m: ShaderMaterial in [_skin, _item_skin]:
		Store.apply_light_map(m, tex)


# --- gear ---

## Shows gear `g`; an equal state touches no node. Keeps its own copy of g. `wait`: build missing item models now.
func set_gear(g: RemakeGearState, wait := true) -> void:
	if g == null or g.equals(gear):
		return
	var old := gear
	gear = g.copy()
	if old == null or old.tier != g.tier:
		var d := Store.data(figure_id(hero_class, g.tier))
		if d != null:
			show_mesh(d, _skin)
	if old == null or old.right != g.right or old.right_item != g.right_item:
		_hold("grip.R", _graphic(g.right, g.right_item), wait)
	if old == null or old.left != g.left or old.left_item != g.left_item:
		_hold("grip.L", _graphic(g.left, g.left_item), wait)
	if old == null or old.helm != g.helm:
		_hold(HELM, g.helm if Items.is_helm(g.helm) else -1, wait)
	_arrange()


## The hand item in a grip ("grip.R", "grip.L"), or on the head (HELM); null when empty.
func hand_item(slot: String) -> Node3D:
	return _held.get(slot, null)


static func _graphic(model: String, icurs: int) -> int:
	if model == "":
		return -1
	return icurs if icurs >= 0 else int(Items.PLAIN.get(model, 64))


func _hold(slot: String, icurs: int, wait: bool) -> void:
	var old: MeshInstance3D = _held.get(slot, null)
	if old != null:
		old.get_parent().remove_child(old)
		old.queue_free()
		_held.erase(slot)
	if _flails.has(slot):
		_flails[slot].queue_free()
		_flails.erase(slot)
	_wanted.erase(slot)
	if icurs < 0:
		return
	if icurs == Flail.ICURS:
		_hold_flail(slot)
		return
	if not wait and not ItemModels.ready(icurs):
		ItemModels.request(icurs)
		_wanted[slot] = icurs
		return
	var m := Items.helm_mesh(icurs) if slot == HELM else ItemModels.mesh(icurs)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Helm" if slot == HELM else ("Shield" if Items.is_shield(icurs) else "Weapon") + slot.right(1)
	mi.mesh = m
	mi.material_override = _item_skin
	mi.set_meta(&"icurs", icurs)
	mi.layers |= QualityLevel.FIGURES
	_held[slot] = mi


## Demonic Fury on himself (pact_marks.gd): laid over his figure, null takes it off.
func set_glow(glow: ShaderMaterial) -> void:
	if mesh.material_overlay != glow:
		mesh.material_overlay = glow


## A flail is two things: the shaft in the hand, and the chain with its ball, which swings (drive()).
func _hold_flail(slot: String) -> void:
	var shaft := MeshInstance3D.new()
	shaft.name = "Weapon" + slot.right(1)
	shaft.mesh = Flail.shaft_mesh(hero_class == WARLOCK)
	shaft.set_meta(&"icurs", Flail.ICURS)
	var head := Flail.new(hero_class == WARLOCK)
	for mi: MeshInstance3D in [shaft, head]:
		mi.material_override = _item_skin
		mi.layers |= QualityLevel.FIGURES
	add_child(head)
	_held[slot] = shaft
	_flails[slot] = head


func _swing(delta: float) -> void:
	for slot: String in _flails:
		var shaft: MeshInstance3D = _held[slot]
		var head: Flail = _flails[slot]
		head.visible = shaft.visible
		var bone := skeleton.find_bone(slot)
		if shaft.visible and is_inside_tree() and bone >= 0:   # the bone itself: its attachment follows a frame later
			head.follow(delta, skeleton.global_transform * skeleton.get_bone_global_pose(bone) * Flail.tip(hero_class == WARLOCK), global_position)


## Every worn item to its bone for the place (Town or not) and the state, and what the armour itself hides or shows.
func _arrange() -> void:
	for slot: String in _held:
		var mi: MeshInstance3D = _held[slot]
		var icurs: int = mi.get_meta(&"icurs")
		if slot == HELM:
			_attach(mi, "head", Items.on_head(icurs))
			continue
		mi.visible = not _dead
		if Items.is_shield(icurs):
			_attach(mi, "shield", Items.on_arm(icurs))
		elif _town and slot == "grip.R" and gear.stance.begins_with("sword"):
			_attach(mi, "hips", _sheathed(icurs))
		elif _town and slot == "grip.R" and gear.stance in ["axe", "staff"]:
			_attach(mi, "grip." + str((_moves.meta.get("town_hand", {}) as Dictionary).get(gear.stance, "R")), Items.in_hand(icurs))
		else:
			_attach(mi, slot, Items.in_hand(icurs) if icurs != Flail.ICURS else Transform3D.IDENTITY)
	var helm_on := _held.has(HELM)
	var own_helm := bool(data_of_tier().meta.get("helmet", false))
	_skin.set_shader_parameter("hide", Vector4(
			1.0 if own_helm or (helm_on and Items.covers_hair(_held[HELM].get_meta(&"icurs"))) else 0.0,
			1.0 if helm_on else 0.0,
			0.0 if gear.stance == "bow" else 1.0,
			0.0 if gear.stance.begins_with("sword") else 1.0))
	_skin.set_shader_parameter("hood_down", 1.0 if helm_on else 0.0)


func data_of_tier() -> DefinitiveFigureData:
	var d := Store.data(figure_id(hero_class, gear.tier if gear != null else 0))
	return d if d != null else _moves


func _attach(n: Node3D, bone: String, xf: Transform3D) -> void:
	var to := attachment(bone)
	if n.get_parent() != to:
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		to.add_child(n)
	n.transform = xf


## A sword at the hip: its grip above the scabbard's mouth, pointing down along it.
func _sheathed(icurs: int) -> Transform3D:
	var s: Array = data_of_tier().meta.get("scabbard", [])
	if s.size() < 2:
		return Items.in_hand(icurs)
	var a := Vector3(s[0][0], s[0][1], s[0][2])
	var way := (Vector3(s[1][0], s[1][1], s[1][2]) - a).normalized()
	return Transform3D(Basis.looking_at(way, Vector3.UP), a - way * 0.10 - rest_position("hips")) * Items.in_hand(icurs)


# --- per frame ---

## One frame of the engine's player state (get_player_continuous_pos() plus `world: Vector3`, `town: bool` and, when known,
## `head_curs`, `hand_l_curs`, `hand_r_curs`): the gear (when the state carries gear keys), the pose, facing and position.
func drive(delta: float, state: Dictionary) -> void:
	if RemakeGearState.has_gear_keys(state):
		_scratch.read_bridge(state)
		if not _scratch.equals(gear):
			set_gear(_scratch, false)
	if not _wanted.is_empty():
		_collect()
	last_out = animator.update(delta, state, library)
	apply_pose(last_out["pose"])
	var town := bool(state.get("town", false))
	var dead := str(state.get("action", "")) == "DEATH"
	if town != _town or dead != _dead:
		_town = town
		_dead = dead
		_arrange()
	transform = Transform3D(Basis(Vector3.UP, last_out["facing"]), state.get("world", position))
	if not _flails.is_empty():
		_swing(delta)


## How far from where the hero stands, and how high, the body can be now; and what it holds, as it was drawn last.
func reach() -> Vector2:
	var out := Reach.of(figure_id(hero_class, gear.tier), Reach.how(str(last_out.get("action", "STAND")), animator.blending()))
	for mi: MeshInstance3D in _held.values():
		if mi.is_visible_in_tree():
			var box := mi.global_transform * mi.get_aabb()
			var far := (box.position - global_position).abs().max((box.end - global_position).abs())
			out = out.max(Vector2(Vector2(far.x, far.z).length(), box.end.y - global_position.y))
	for head: Flail in _flails.values():
		out = out.max(head.reach(global_position))
	return out


func _collect() -> void:
	ItemModels.collect()
	var came := false
	for slot: String in _wanted.keys():
		if ItemModels.ready(_wanted[slot]):
			_hold(slot, _wanted[slot], false)
			came = true
	if came:
		_arrange()
