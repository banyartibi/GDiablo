class_name D1ItemLogic
extends RefCounted

## Native Godot mirror of DevilutionX `UseItem()` (Source/items.cpp:4041).
## Pure and side-effect free: it only *predicts* the effect of using an item.
## The C++ engine remains the source of truth until parity is proven
## (see D1LogicAuthority). Player state is in DISPLAY units, exactly as the bridge
## getters expose it (g_D1EngineData.playerHp / playerMaxHp are already >> 6).

# item_misc_id values, exactly as in Source/itemdat.h.
const IMISC_NONE := 0
const FP_SHIFT := 6                  # HP/mana are stored in 64ths
const ITEM_FLAG_NO_MANA := 1 << 27  # ItemSpecialEffect::NoMana (itemdat.h)
const IMISC_USEFIRST := 1
const IMISC_FULLHEAL := 2
const IMISC_HEAL := 3
const IMISC_MANA := 6
const IMISC_FULLMANA := 7
const IMISC_ELIXSTR := 10
const IMISC_ELIXMAG := 11
const IMISC_ELIXDEX := 12
const IMISC_ELIXVIT := 13
const IMISC_REJUV := 18
const IMISC_FULLREJUV := 19
const IMISC_USELAST := 20
const IMISC_SCROLL := 21
const IMISC_SCROLLT := 22
const IMISC_STAFF := 23
const IMISC_BOOK := 24
const IMISC_OILFIRST := 29
const IMISC_OILOF := 30
const IMISC_OILACC := 31
const IMISC_OILMAST := 32
const IMISC_OILSHARP := 33
const IMISC_OILDEATH := 34
const IMISC_OILSKILL := 35
const IMISC_OILBSMTH := 36
const IMISC_OILFORT := 37
const IMISC_OILPERM := 38
const IMISC_OILHARD := 39
const IMISC_OILIMP := 40
const IMISC_OILLAST := 41
const IMISC_MAPOFDOOM := 42
const IMISC_SPECELIX := 44
const IMISC_RUNEFIRST := 46
const IMISC_RUNEF := 47
const IMISC_RUNEL := 48
const IMISC_GR_RUNEL := 49
const IMISC_GR_RUNEF := 50
const IMISC_RUNES := 51
const IMISC_RUNELAST := 52
const IMISC_ARENAPOT := 55

const MAX_SPELL_LEVEL := 15  # Source/player.h:37

const CURSOR_OIL := "CURSOR_OIL"
const CURSOR_TELEPORT := "CURSOR_TELEPORT"

const CLASS_WARRIOR := 0
const CLASS_ROGUE := 1
const CLASS_SORCERER := 2
const CLASS_MONK := 3
# HeroClass order of Source/player.h: Bard = 4, Barbarian = 5 (they were swapped here before).
const CLASS_BARD := 4
const CLASS_BARBARIAN := 5
const CLASS_WARLOCK := 6

const CONTROL_KEYBOARD_AND_MOUSE := 0

# PlayersData (Source/playerdat.cpp), indexed by class id, values in 64ths exactly as the engine
# stores them. ModifyPlrMag / ModifyPlrVit add attribute * chrMana / chrLife to the pools.
const CHR_LIFE_RAW := [2 << 6, 1 << 6, 1 << 6, 1 << 6, 1 << 6, 2 << 6, 2 << 6]
const CHR_MANA_RAW := [1 << 6, 1 << 6, 2 << 6, 1 << 6, 1 << 6, 1 << 6, 32]
# maxStr, maxMag, maxDex, maxVit per class (same table). Only used when the caller supplies the
# base attribute (player "base_str" ... "base_vit"); without it the +N is assumed to fit.
const MAX_ATTR := [
	[250, 50, 60, 100], [55, 70, 250, 80], [45, 250, 85, 80],
	[150, 80, 150, 80], [120, 120, 120, 100], [255, 0, 55, 150], [120, 50, 90, 200],
]

# --- Native handover (Task 2 Step 5) -------------------------------------------------------
# The consumables whose effect contains NO RNG draw. For these the mirror can decide the effect
# before the engine runs the action, so the decision is handed to C++ (UseItem applies it instead
# of running its own switch). Partial heals/mana/rejuv are deliberately absent: they draw from the
# engine's LCG at drain time, which the native layer cannot know in advance.
const NATIVE_HANDOVER_MISC := [
	IMISC_FULLHEAL, IMISC_FULLMANA, IMISC_FULLREJUV,
	IMISC_ELIXSTR, IMISC_ELIXMAG, IMISC_ELIXDEX, IMISC_ELIXVIT,
	IMISC_SPECELIX,
]

## The decision to hand to the engine, or {} when the native layer must NOT decide.
## Shape matches D1NativeItemEffect (DevilutionX/Source/engine/render_bridge.hpp):
##   hp_mode / mana_mode: 0 = untouched, 1 = full restore, 2 = add delta
##   str/mag/dex/vit: attribute deltas
## Refuses whenever the prediction is not deterministic, is not applicable, or contains an action
## the handover cannot express - the caller then uses the plain C++ path.
static func native_handover_request(item: Dictionary, player: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	var misc := int(item.get("misc_id", IMISC_NONE))
	if misc not in NATIVE_HANDOVER_MISC:
		return {}
	# rng is passed null on purpose: none of the handover misc ids reach an rng-dependent branch,
	# and a null rng turns such a bug into an immediate crash instead of a silent wrong number.
	var pred := predict_use_item(item, player, null, ctx)
	if not bool(pred.get("ok", false)) or bool(pred.get("rng_dependent", false)):
		return {}
	var fx := {
		"misc_id": misc,
		"hp_mode": 0, "hp_delta": 0,
		"mana_mode": 0, "mana_delta": 0,
		"str": 0, "mag": 0, "dex": 0, "vit": 0,
	}
	var effects: Dictionary = pred.get("effects", {})
	for action in pred.get("actions", []):
		match action:
			"restore_full_life":
				fx["hp_mode"] = 1
			"restore_full_mana":
				fx["mana_mode"] = 1
			"modify_str":
				fx["str"] = int(effects.get("str", 0))
			"modify_mag":
				fx["mag"] = int(effects.get("mag", 0))
			"modify_dex":
				fx["dex"] = int(effects.get("dex", 0))
			"modify_vit":
				fx["vit"] = int(effects.get("vit", 0))
			"modify_all_stats":
				fx["str"] = int(effects.get("str", 0))
				fx["mag"] = int(effects.get("mag", 0))
				fx["dex"] = int(effects.get("dex", 0))
				fx["vit"] = int(effects.get("vit", 0))
			_:
				# An effect the handover payload cannot carry: leave the decision to the engine.
				return {}
	return fx


static func is_usable(item: Dictionary, ctx: Dictionary = {}) -> bool:
	## Mirror of Item::isUsable() (Source/items.cpp:4766).
	if not item.get("can_use", false):
		return false
	var misc := int(item.get("misc_id", IMISC_NONE))
	if misc == IMISC_SPECELIX and not bool(ctx.get("mushroom_quest_done", true)):
		return false
	return true


static func belt_usable(item: Dictionary, ctx: Dictionary = {}) -> bool:
	## isUsable() + belt slot rules: only consumables fit a belt slot.
	if not is_usable(item, ctx):
		return false
	var misc := int(item.get("misc_id", IMISC_NONE))
	return (misc >= IMISC_USEFIRST and misc <= IMISC_USELAST) or (misc >= IMISC_OILFIRST and misc <= IMISC_OILLAST)


static func rune_spell(misc: int) -> String:
	match misc:
		IMISC_RUNEF: return "RuneOfFire"
		IMISC_RUNEL: return "RuneOfLight"
		IMISC_GR_RUNEL: return "RuneOfNova"
		IMISC_GR_RUNEF: return "RuneOfImmolation"
		IMISC_RUNES: return "RuneOfStone"
	return ""


static func predict_use_item(item: Dictionary, player: Dictionary, rng, ctx: Dictionary = {}) -> Dictionary:
	var misc := int(item.get("misc_id", IMISC_NONE))
	var result := {
		"ok": false,
		"reason": "not_usable",
		"actions": [],
		"effects": {"hp": 0, "mana": 0, "str": 0, "mag": 0, "dex": 0, "vit": 0},
		"cursor": "",
		"flags": {"invflag": false, "sbookflag": false, "oil_type": IMISC_NONE, "prepare_spell": "", "spell_from": int(item.get("spell_from", -1))},
		"rng_dependent": false,
	}

	if not is_usable(item, ctx):
		return result
	result["ok"] = true
	result["reason"] = "applied"

	var hellfire := bool(ctx.get("hellfire", false))
	# The engine keeps HP/mana in 64ths and only the display value is raw >> 6. Predicting in
	# display units loses the remainder and is off by one whenever the remainder is non-zero, so
	# the mirror works on the raw values and converts back at the end.
	var hp_raw := _raw(player, "hp", "hp_raw")
	var max_hp_raw := _raw(player, "max_hp", "max_hp_raw")
	var mana_raw := _raw(player, "mana", "mana_raw")
	var max_mana_raw := _raw(player, "max_mana", "max_mana_raw")
	var hero_class := int(player.get("class", 0))
	var no_mana := int(player.get("item_flags", 0)) & ITEM_FLAG_NO_MANA != 0
	# Working copies, mutated in the engine's own order; the effects are the display deltas at the end.
	var s := {"hp": hp_raw, "mhp": max_hp_raw, "mn": mana_raw, "mmn": max_mana_raw}

	match misc:
		IMISC_HEAL, IMISC_FULLHEAL, IMISC_REJUV, IMISC_FULLREJUV, IMISC_ARENAPOT:
			if misc == IMISC_FULLHEAL or misc == IMISC_FULLREJUV or misc == IMISC_ARENAPOT:
				result["actions"].append("restore_full_life")
				s["hp"] = s["mhp"]
			else:
				result["actions"].append("restore_partial_life")
				result["rng_dependent"] = true
				s["hp"] = min(s["hp"] + _partial_life_gain64(rng, s["mhp"], hero_class), s["mhp"])
			if misc == IMISC_REJUV or misc == IMISC_FULLREJUV or misc == IMISC_ARENAPOT:
				if misc == IMISC_REJUV:
					result["actions"].append("restore_partial_mana")
					result["rng_dependent"] = true
					_partial_mana(s, rng, hero_class, no_mana)
				else:
					result["actions"].append("restore_full_mana")
					_full_mana(s, no_mana)
		IMISC_MANA:
			result["actions"].append("restore_partial_mana")
			result["rng_dependent"] = true
			_partial_mana(s, rng, hero_class, no_mana)
		IMISC_FULLMANA:
			result["actions"].append("restore_full_mana")
			_full_mana(s, no_mana)
		IMISC_ELIXSTR:
			result["actions"].append("modify_str")
			result["effects"]["str"] = _attr_delta(player, hero_class, 0, 1)
		IMISC_ELIXMAG:
			result["actions"].append("modify_mag")
			result["effects"]["mag"] = _modify_mag(s, player, hero_class, 1, no_mana)
			if hellfire:
				result["actions"].append("restore_full_mana")
				_full_mana(s, no_mana)
		IMISC_ELIXDEX:
			result["actions"].append("modify_dex")
			result["effects"]["dex"] = _attr_delta(player, hero_class, 2, 1)
		IMISC_ELIXVIT:
			result["actions"].append("modify_vit")
			result["effects"]["vit"] = _modify_vit(s, player, hero_class, 1)
			if hellfire:
				result["actions"].append("restore_full_life")
				s["hp"] = s["mhp"]
		IMISC_SPECELIX:
			result["actions"].append("modify_all_stats")
			result["effects"]["str"] = _attr_delta(player, hero_class, 0, 3)
			result["effects"]["mag"] = _modify_mag(s, player, hero_class, 3, no_mana)
			result["effects"]["dex"] = _attr_delta(player, hero_class, 2, 3)
			result["effects"]["vit"] = _modify_vit(s, player, hero_class, 3)
		IMISC_BOOK:
			result["actions"].append("spell_level_up")
			var spell_id := int(item.get("spell_id", -1))
			var levels: Dictionary = player.get("spell_levels", {})
			var current := int(levels.get(spell_id, 0))
			if current + 1 <= MAX_SPELL_LEVEL:
				result["effects"]["spell_level"] = 1
			if not no_mana:
				# UseItem / IMISC_BOOK: _pMana += sManaCost << 6, clamped to _pMaxMana.
				s["mn"] = min(s["mn"] + (int(ctx.get("spell_mana_cost", 0)) << FP_SHIFT), s["mmn"])
		IMISC_MAPOFDOOM:
			result["actions"].append("doom_init")
		IMISC_OILFIRST:
			pass
		IMISC_OILACC, IMISC_OILMAST, IMISC_OILSHARP, IMISC_OILDEATH, IMISC_OILSKILL, IMISC_OILBSMTH, IMISC_OILFORT, IMISC_OILPERM, IMISC_OILHARD, IMISC_OILIMP:
			result["actions"].append("set_oil_type")
			result["flags"]["oil_type"] = misc
			result["flags"]["sbookflag"] = false  # C++ closes the spellbook on oil use
			result["flags"]["invflag"] = true
			result["cursor"] = CURSOR_OIL
		IMISC_SCROLL, IMISC_SCROLLT:
			if int(ctx.get("control_mode", CONTROL_KEYBOARD_AND_MOUSE)) == CONTROL_KEYBOARD_AND_MOUSE and bool(ctx.get("spell_is_targeted", false)):
				result["actions"].append("prepare_spell")
				result["flags"]["prepare_spell"] = str(item.get("spell_id", -1))
				result["cursor"] = CURSOR_TELEPORT
			else:
				result["actions"].append("cmd_spellxy")
		IMISC_RUNEF, IMISC_RUNEL, IMISC_GR_RUNEL, IMISC_GR_RUNEF, IMISC_RUNES:
			result["actions"].append("prepare_spell")
			result["flags"]["prepare_spell"] = rune_spell(misc)
			result["cursor"] = CURSOR_TELEPORT
		_:
			result["reason"] = "no_effect"

	result["effects"]["hp"] = (s["hp"] >> FP_SHIFT) - (hp_raw >> FP_SHIFT)
	result["effects"]["mana"] = (s["mn"] >> FP_SHIFT) - (mana_raw >> FP_SHIFT)
	return result


## RestoreFullMana(): a no-op for a hero who cannot use magic (NoMana).
static func _full_mana(s: Dictionary, no_mana: bool) -> void:
	if not no_mana:
		s["mn"] = s["mmn"]


## RestorePartialMana(): the RNG draw happens even under NoMana, only the effect is dropped.
static func _partial_mana(s: Dictionary, rng, hero_class: int, no_mana: bool) -> void:
	var l := _partial_mana_gain64(rng, s["mmn"], hero_class)
	if not no_mana:
		s["mn"] = min(s["mn"] + l, s["mmn"])


## The attribute change ModifyPlrStr/Mag/Dex/Vit really applies: clamped to the class maximum when
## the caller gave the base attribute ("base_str"/"base_mag"/"base_dex"/"base_vit"), else +n.
## idx: 0 str, 1 mag, 2 dex, 3 vit.
static func _attr_delta(player: Dictionary, hero_class: int, idx: int, n: int) -> int:
	var key: String = ["base_str", "base_mag", "base_dex", "base_vit"][idx]
	if not player.has(key) or hero_class < 0 or hero_class >= MAX_ATTR.size():
		return n
	var base := int(player[key])
	return clampi(n, -base, int(MAX_ATTR[hero_class][idx]) - base)


## ModifyPlrMag: max mana always grows by n * chrMana, current mana too unless NoMana.
static func _modify_mag(s: Dictionary, player: Dictionary, hero_class: int, n: int, no_mana: bool) -> int:
	var d := _attr_delta(player, hero_class, 1, n)
	var ms: int = d * int(CHR_MANA_RAW[clampi(hero_class, 0, CHR_MANA_RAW.size() - 1)])
	s["mmn"] += ms
	if not no_mana:
		s["mn"] += ms
	return d


## ModifyPlrVit: current and max HP both grow by n * chrLife.
static func _modify_vit(s: Dictionary, player: Dictionary, hero_class: int, n: int) -> int:
	var d := _attr_delta(player, hero_class, 3, n)
	var ms: int = d * int(CHR_LIFE_RAW[clampi(hero_class, 0, CHR_LIFE_RAW.size() - 1)])
	s["mhp"] += ms
	s["hp"] += ms
	return d


static func _raw(player: Dictionary, display_key: String, raw_key: String) -> int:
	if player.has(raw_key):
		return int(player[raw_key])
	return int(player.get(display_key, 0)) << FP_SHIFT

## Player::RestorePartialLife (player.cpp): the << 6 happens BEFORE the class bonus, and the two
## bonus tests are separate ifs (not else-if). Mirrored exactly.
static func _partial_life_gain64(rng, max_hp_raw: int, hero_class: int) -> int:
	var whole: int = max_hp_raw >> FP_SHIFT
	var l: int = ((whole / 8) + rng.generate_rnd(whole / 4)) << FP_SHIFT
	if hero_class in [CLASS_WARRIOR, CLASS_BARBARIAN, CLASS_WARLOCK]:
		l *= 2
	if hero_class in [CLASS_ROGUE, CLASS_MONK, CLASS_BARD]:
		l += l / 2
	return l

## Player::RestorePartialMana (player.cpp).
static func _partial_mana_gain64(rng, max_mana_raw: int, hero_class: int) -> int:
	var whole: int = max_mana_raw >> FP_SHIFT
	var l: int = ((whole / 8) + rng.generate_rnd(whole / 4)) << FP_SHIFT
	if hero_class == CLASS_SORCERER:
		l *= 2
	if hero_class in [CLASS_ROGUE, CLASS_MONK, CLASS_BARD]:
		l += l / 2
	return l
