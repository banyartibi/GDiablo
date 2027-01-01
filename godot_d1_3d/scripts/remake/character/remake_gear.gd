class_name RemakeGearState
extends RefCounted

# What a Definitive hero wears and holds (docs/superpowers/plans/2026-12-06-remake-heroes.md, Task 6), read from
# the engine's player state. The engine decides the gear (GEMINI.md Rule #8);
# this only names the models RemakeCharacter shows:
#   tier    RemakeEngineTables.ARMOUR_LIGHT / _MEDIUM / _HEAVY, from the gfx_num armour bits
#   stance  RemakeEngineTables.WEAPON_GFX name, from the gfx_num weapon bits (the animation set)
#   right   model in grip.R ("" = empty), left: model in grip.L
#
# Hand mapping (the plan's Global Constraints): a shield always goes to grip.L; otherwise the
# INVLOC_HAND_LEFT item (bridge hand_l_*) goes to grip.R and the INVLOC_HAND_RIGHT item (hand_r_*) to
# grip.L, because the engine's sprites hold the weapon in the right hand.
#
# The items themselves are the models of scripts/remake/items/ (RemakeCharacter).

# This script itself: the class_name is not registered in a fresh checkout (no editor scan), so the file
# names itself by preload.
const GearState = preload("res://scripts/remake/character/remake_gear.gd")
const RemakeEngineTables = preload("res://scripts/remake/character/remake_engine_tables.gd")
const RemakeAnimator = preload("res://scripts/remake/character/remake_animator.gd")

const DEFAULT_RIGHT := "sword"
const DEFAULT_LEFT := "shield_small"
const DEFAULT_STANCE := "sword_shield"

var tier: int = RemakeEngineTables.ARMOUR_LIGHT
var stance: String = DEFAULT_STANCE
var right: String = DEFAULT_RIGHT
var left: String = DEFAULT_LEFT
var right_item := -1     # the engine's graphic (_iCurs) of what is in grip.R, grip.L and on the head; -1: not told or empty
var left_item := -1
var helm := -1


## The gear in an engine player state (get_player_continuous_pos()). Missing keys keep the starting Warrior's
## gear: no gfx_num -> light tier, stance sword_shield; no hand_*_type keys -> sword and buckler.
static func from_bridge(p: Dictionary) -> GearState:
	var g := GearState.new()
	g.read_bridge(p)
	return g


## from_bridge() into this object (no allocation: RemakeCharacter.drive() reads every frame).
func read_bridge(p: Dictionary) -> void:
	tier = RemakeEngineTables.ARMOUR_LIGHT
	if p.has("gfx_num"):
		tier = RemakeEngineTables.armour_tier(int(p["gfx_num"]))
	stance = RemakeAnimator.stance_of(p)
	helm = int(p.get("head_curs", -1))
	right_item = -1
	left_item = -1
	if not p.has("hand_l_type") and not p.has("hand_r_type"):
		right = DEFAULT_RIGHT
		left = DEFAULT_LEFT
		return
	var l_model := _hand_model(p, "hand_l")
	var r_model := _hand_model(p, "hand_r")
	if is_shield(l_model):
		right = r_model
		left = l_model
		right_item = int(p.get("hand_r_curs", -1))
		left_item = int(p.get("hand_l_curs", -1))
	else:
		right = l_model
		left = r_model
		right_item = int(p.get("hand_l_curs", -1))
		left_item = int(p.get("hand_r_curs", -1))
	_fit_hands()


## Plan item 52: the hand and the stance a weapon class is held with. An archer holds the bow in the left hand
## (the draw pose raises the left arm and pulls the string with the right); the engine draws a two-handed sword
## with the one-handed sword gfx, so the Remake gives it the two-handed stance (both hands on the grip, chop).
func _fit_hands() -> void:
	if right == "bow" and left == "":
		left = "bow"
		right = ""
		left_item = right_item
		right_item = -1
	if right == "sword_2h" and left == "" and stance == "sword":
		stance = "axe"


## True when this state's bridge keys are present (drive() keeps the current gear otherwise).
static func has_gear_keys(p: Dictionary) -> bool:
	return p.has("gfx_num") or p.has("hand_l_type") or p.has("hand_r_type")


static func _hand_model(p: Dictionary, prefix: String) -> String:
	var item_type: int = int(p.get(prefix + "_type", -1))
	var idx: int = int(p.get(prefix + "_idx", -1))
	if item_type < 0 or idx < 0:
		return ""
	return RemakeEngineTables.item_model(idx, item_type, bool(p.get(prefix + "_2h", false)))


static func is_shield(model: String) -> bool:
	return model.begins_with("shield")


func equals(o: GearState) -> bool:
	return o != null and o.tier == tier and o.stance == stance and o.right == right and o.left == left \
			and o.right_item == right_item and o.left_item == left_item and o.helm == helm


func copy() -> GearState:
	var g := GearState.new()
	g.tier = tier
	g.stance = stance
	g.right = right
	g.left = left
	g.right_item = right_item
	g.left_item = left_item
	g.helm = helm
	return g


func _to_string() -> String:
	return "RemakeGearState(tier %d, %s, R '%s', L '%s')" % [tier, stance, right, left]
