extends SceneTree

## Engine-free golden values for D1ItemLogic.predict_use_item, one block per item kind and class,
## derived by hand from Source/items.cpp UseItem, Player::RestorePartial{Life,Mana}, RestoreFull*
## and ModifyPlr{Str,Mag,Dex,Vit} (player.cpp). Plan item 31.
## Run: tools/godot4/godot4 --headless --path godot_d1_3d --script res://test_item_use_mirror.gd

const IL := preload("res://scripts/logic/d1_item_logic.gd")

var failures := 0


## Stand-in for the engine LCG: every draw returns the same roll, so the expected numbers are exact.
class FixedRng:
	var roll := 3
	func generate_rnd(_v: int) -> int:
		return roll


func check(label: String, got, want) -> void:
	if got == want:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label, "  got=", got, " want=", want)


func hero(cls: int, extra: Dictionary = {}) -> Dictionary:
	var p := {"hp": 50, "max_hp": 100, "mana": 40, "max_mana": 80, "class": cls, "item_flags": 0}
	p.merge(extra, true)
	return p


func use(misc: int, p: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	return IL.predict_use_item({"misc_id": misc, "can_use": true}, p, FixedRng.new(), ctx)


func hpmana(r: Dictionary) -> Array:
	return [r["effects"]["hp"], r["effects"]["mana"]]


func _init() -> void:
	# HeroClass ids of Source/player.h
	check("class ids Bard/Barbarian/Warlock", [IL.CLASS_BARD, IL.CLASS_BARBARIAN, IL.CLASS_WARLOCK], [4, 5, 6])

	# Partial healing: whole=100, roll 3 -> l = 15 (<<6). Warrior/Barbarian/Warlock x2, Rogue/Monk/Bard x1.5.
	var heal := {0: 30, 1: 22, 2: 15, 3: 22, 4: 22, 5: 30, 6: 30}
	for c in heal:
		check("HEAL class %d" % c, use(IL.IMISC_HEAL, hero(c))["effects"]["hp"], heal[c])
	# Partial mana: whole=80, roll 3 -> l = 13. Sorcerer x2, Rogue/Monk/Bard x1.5 (59.5 -> 59).
	var mana := {0: 13, 1: 19, 2: 26, 3: 19, 4: 19, 5: 13, 6: 13}
	for c in mana:
		check("MANA class %d" % c, use(IL.IMISC_MANA, hero(c))["effects"]["mana"], mana[c])
	check("MANA is rng dependent", use(IL.IMISC_MANA, hero(0))["rng_dependent"], true)
	check("HEAL clamps at max", use(IL.IMISC_HEAL, hero(0, {"hp": 90}))["effects"]["hp"], 10)
	check("MANA clamps at max", use(IL.IMISC_MANA, hero(2, {"mana": 70}))["effects"]["mana"], 10)
	# NoMana: the draw still happens, the effect is dropped.
	var nm := {"item_flags": IL.ITEM_FLAG_NO_MANA}
	check("MANA NoMana", hpmana(use(IL.IMISC_MANA, hero(2, nm))), [0, 0])
	check("FULLMANA NoMana is a no-op", hpmana(use(IL.IMISC_FULLMANA, hero(0, nm))), [0, 0])
	check("FULLMANA", hpmana(use(IL.IMISC_FULLMANA, hero(0))), [0, 40])
	check("FULLHEAL", hpmana(use(IL.IMISC_FULLHEAL, hero(0))), [50, 0])

	# Rejuvenation: life first, then mana (same stream order as the engine).
	check("REJUV warrior", hpmana(use(IL.IMISC_REJUV, hero(0))), [30, 13])
	check("REJUV sorcerer", hpmana(use(IL.IMISC_REJUV, hero(2))), [15, 26])
	check("REJUV bard", hpmana(use(IL.IMISC_REJUV, hero(4))), [22, 19])
	check("REJUV barbarian NoMana", hpmana(use(IL.IMISC_REJUV, hero(5, nm))), [30, 0])
	check("FULLREJUV", hpmana(use(IL.IMISC_FULLREJUV, hero(1))), [50, 40])
	check("FULLREJUV NoMana", hpmana(use(IL.IMISC_FULLREJUV, hero(1, nm))), [50, 0])
	check("ARENAPOT", hpmana(use(IL.IMISC_ARENAPOT, hero(1))), [50, 40])

	# Elixir of Magic: max mana and mana both grow by chrMana (Sorcerer 2, others 1).
	check("ELIXMAG warrior", hpmana(use(IL.IMISC_ELIXMAG, hero(0))), [0, 1])
	check("ELIXMAG sorcerer", hpmana(use(IL.IMISC_ELIXMAG, hero(2))), [0, 2])
	check("ELIXMAG warlock: half a point, not seen", hpmana(use(IL.IMISC_ELIXMAG, hero(6))), [0, 0])
	check("ELIXMAG NoMana", hpmana(use(IL.IMISC_ELIXMAG, hero(2, nm))), [0, 0])
	check("ELIXMAG mag", use(IL.IMISC_ELIXMAG, hero(0))["effects"]["mag"], 1)
	# Hellfire: full mana AFTER the bigger pool, so the gain is 40 + chrMana.
	check("ELIXMAG hellfire warrior", hpmana(use(IL.IMISC_ELIXMAG, hero(0), {"hellfire": true})), [0, 41])
	check("ELIXMAG hellfire sorcerer", hpmana(use(IL.IMISC_ELIXMAG, hero(2), {"hellfire": true})), [0, 42])
	check("ELIXMAG hellfire NoMana", hpmana(use(IL.IMISC_ELIXMAG, hero(2, nm), {"hellfire": true})), [0, 0])
	# Elixir of Vitality: chrLife (Warrior/Barbarian 2, others 1) added to HP and max HP.
	check("ELIXVIT warrior", hpmana(use(IL.IMISC_ELIXVIT, hero(0))), [2, 0])
	check("ELIXVIT barbarian", hpmana(use(IL.IMISC_ELIXVIT, hero(5))), [2, 0])
	check("ELIXVIT warlock", hpmana(use(IL.IMISC_ELIXVIT, hero(6))), [2, 0])
	check("ELIXVIT rogue", hpmana(use(IL.IMISC_ELIXVIT, hero(1))), [1, 0])
	check("ELIXVIT bard", hpmana(use(IL.IMISC_ELIXVIT, hero(4))), [1, 0])
	check("ELIXVIT hellfire warrior", hpmana(use(IL.IMISC_ELIXVIT, hero(0), {"hellfire": true})), [52, 0])
	check("ELIXVIT hellfire monk", hpmana(use(IL.IMISC_ELIXVIT, hero(3), {"hellfire": true})), [51, 0])
	# Strength / Dexterity touch no pool.
	check("ELIXSTR", use(IL.IMISC_ELIXSTR, hero(0))["effects"]["str"], 1)
	check("ELIXSTR pools", hpmana(use(IL.IMISC_ELIXSTR, hero(0))), [0, 0])
	check("ELIXDEX", use(IL.IMISC_ELIXDEX, hero(1))["effects"]["dex"], 1)
	# Attribute caps (only when the base value is known).
	check("ELIXSTR capped", use(IL.IMISC_ELIXSTR, hero(0, {"base_str": 250}))["effects"]["str"], 0)
	check("ELIXDEX 1 below cap", use(IL.IMISC_ELIXDEX, hero(0, {"base_dex": 59}))["effects"]["dex"], 1)
	check("ELIXVIT capped: no HP", hpmana(use(IL.IMISC_ELIXVIT, hero(1, {"base_vit": 80}))), [0, 0])
	check("ELIXMAG warlock at his 50", use(IL.IMISC_ELIXMAG, hero(6, {"base_mag": 50}))["effects"]["mag"], 0)
	check("ELIXVIT warlock below his 200", use(IL.IMISC_ELIXVIT, hero(6, {"base_vit": 199}))["effects"]["vit"], 1)
	check("ELIXMAG barbarian cap 0: no mana", hpmana(use(IL.IMISC_ELIXMAG, hero(5, {"base_mag": 0}))), [0, 0])

	# Elixir of Wonder... (mushroom): +3 to all, pools follow Mag and Vit.
	var sp := use(IL.IMISC_SPECELIX, hero(0))
	check("SPECELIX stats", [sp["effects"]["str"], sp["effects"]["mag"], sp["effects"]["dex"], sp["effects"]["vit"]], [3, 3, 3, 3])
	check("SPECELIX warrior pools", hpmana(sp), [6, 3])
	check("SPECELIX sorcerer pools", hpmana(use(IL.IMISC_SPECELIX, hero(2))), [3, 6])
	check("SPECELIX capped sorcerer vit", hpmana(use(IL.IMISC_SPECELIX, hero(2, {"base_vit": 79}))), [1, 6])

	# Spell book: mana refund of the spell cost, clamped; level up until 15.
	var book := {"misc_id": IL.IMISC_BOOK, "can_use": true, "spell_id": 3}
	var b1 = IL.predict_use_item(book, hero(2), FixedRng.new(), {"spell_mana_cost": 15})
	check("BOOK mana", b1["effects"]["mana"], 15)
	check("BOOK level", b1["effects"]["spell_level"], 1)
	var b2 = IL.predict_use_item(book, hero(2, {"mana": 75, "spell_levels": {3: 15}}), FixedRng.new(), {"spell_mana_cost": 15})
	check("BOOK clamps mana", b2["effects"]["mana"], 5)
	check("BOOK level 15 stays", b2["effects"].has("spell_level"), false)
	check("BOOK NoMana", IL.predict_use_item(book, hero(2, nm), FixedRng.new(), {"spell_mana_cost": 15})["effects"]["mana"], 0)

	# Hellfire / vanilla difference only exists for the two elixirs: the others must not change.
	check("FULLHEAL hellfire same", hpmana(use(IL.IMISC_FULLHEAL, hero(0), {"hellfire": true})), [50, 0])
	check("HEAL hellfire same", hpmana(use(IL.IMISC_HEAL, hero(0), {"hellfire": true})), [30, 0])

	# Raw 64ths: the display delta follows the raw remainder, not the rounded display values.
	var raw := hero(0, {"hp_raw": (50 << 6) + 63, "max_hp_raw": (100 << 6), "mana_raw": 40 << 6, "max_mana_raw": 80 << 6})
	check("HEAL raw remainder", use(IL.IMISC_HEAL, raw)["effects"]["hp"], 30)
	check("FULLHEAL raw remainder", use(IL.IMISC_FULLHEAL, raw)["effects"]["hp"], 50)

	# Handover payload carries the clamped attribute and the new pools' effect modes.
	var h = IL.native_handover_request({"misc_id": IL.IMISC_ELIXSTR, "can_use": true}, hero(0, {"base_str": 250}))
	check("handover capped str", h.get("str", -1), 0)

	print("test_item_use_mirror: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
