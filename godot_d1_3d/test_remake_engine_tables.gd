extends SceneTree

# Remake heroes, Task 2 (.superpowers/sdd/2026-12-06-remake-heroes/task-2-brief.md): the engine
# animation and item tables. The expected values below are copied from DevilutionX/Source
# (playerdat.cpp PlayersAnimData lines 115-121, itemdat.cpp AllItemsList); a mismatch means the
# table drifted from the engine, not that the test is wrong.

const RemakeEngineTables = preload("res://scripts/remake/character/remake_engine_tables.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _initialize() -> void:
	# 1. class and weapon order match the engine enums
	if RemakeEngineTables.CLASSES != ["warrior", "rogue", "sorcerer", "monk", "bard", "barbarian", "warlock"]:
		_fail("CLASSES order: %s" % str(RemakeEngineTables.CLASSES))
	if RemakeEngineTables.WEAPON_GFX != ["unarmed", "unarmed_shield", "sword", "sword_shield", "bow", "axe", "mace", "mace_shield", "staff"]:
		_fail("WEAPON_GFX order: %s" % str(RemakeEngineTables.WEAPON_GFX))

	# 2. exact values copied from PlayersAnimData (warrior row, playerdat.cpp:116)
	var war: Dictionary = RemakeEngineTables.anim_frames(0)
	var war_attack: Dictionary = war["attack"]
	if war_attack["sword_shield"] != [16, 9]:
		_fail("warrior attack sword_shield = %s, want [16, 9]" % str(war_attack["sword_shield"]))
	if war_attack["unarmed"] != [16, 9] or war_attack["bow"] != [16, 11] or war_attack["staff"] != [16, 11]:
		_fail("warrior attack unarmed/bow/staff = %s %s %s" % [str(war_attack["unarmed"]), str(war_attack["bow"]), str(war_attack["staff"])])
	if war_attack["axe"] != [20, 10] or war_attack["mace_shield"] != [16, 9]:
		_fail("warrior attack axe/mace_shield = %s %s" % [str(war_attack["axe"]), str(war_attack["mace_shield"])])
	if war["idle"] != 10 or war["walk"] != 8 or war["town_idle"] != 20 or war["town_walk"] != 8:
		_fail("warrior idle/walk/town = %s %s %s %s" % [str(war["idle"]), str(war["walk"]), str(war["town_idle"]), str(war["town_walk"])])
	if war["block"] != 2 or war["death"] != 20 or war["cast"] != 20 or war["recovery"] != 6:
		_fail("warrior block/death/cast/recovery = %s %s %s %s" % [str(war["block"]), str(war["death"]), str(war["cast"]), str(war["recovery"])])
	if war["cast_action_frame"] != 14:
		_fail("warrior cast_action_frame = %s, want 14" % str(war["cast_action_frame"]))

	# a sorcerer spot check (playerdat.cpp:118)
	var sor: Dictionary = RemakeEngineTables.anim_frames(2)
	var sor_attack: Dictionary = sor["attack"]
	if sor_attack["bow"] != [20, 16] or sor_attack["axe"] != [24, 16] or sor["cast"] != 12 or sor["cast_action_frame"] != 8:
		_fail("sorcerer spot check failed: bow %s axe %s cast %s cast_af %s" % [str(sor_attack["bow"]), str(sor_attack["axe"]), str(sor["cast"]), str(sor["cast_action_frame"])])

	if RemakeEngineTables.anim_frames(6) != sor:
		_fail("the Warlock moves as the Sorcerer does (playerdat.cpp)")

	# 3. every class has all 9 weapon kinds, with 1 <= action frame <= frame count
	for c in 7:
		var d: Dictionary = RemakeEngineTables.anim_frames(c)
		var attack: Dictionary = d["attack"]
		for gfx in RemakeEngineTables.WEAPON_GFX:
			if not attack.has(gfx):
				_fail("class %d has no attack entry for %s" % [c, gfx])
				continue
			var pair: Array = attack[gfx]
			if pair.size() != 2:
				_fail("class %d attack %s has %d values" % [c, gfx, pair.size()])
				continue
			if pair[0] < 1 or pair[1] < 1 or pair[1] > pair[0]:
				_fail("class %d attack %s = %s breaks 1 <= action <= frames" % [c, gfx, str(pair)])
		if attack.size() != 9:
			_fail("class %d has %d attack kinds, want 9" % [c, attack.size()])

	# 4. weapon and armour split of _pgfxnum (player.cpp SetPlrAnims uses & 0xF; items.cpp
	#    PlayerArmorGraphic Light=0, Medium=1<<4, Heavy=1<<5)
	if RemakeEngineTables.weapon_gfx(0x25) != 5:
		_fail("weapon_gfx(0x25) = %d, want 5 (axe)" % RemakeEngineTables.weapon_gfx(0x25))
	if RemakeEngineTables.weapon_gfx(0x30) != 0:
		_fail("weapon_gfx(0x30) = %d, want 0 (unarmed)" % RemakeEngineTables.weapon_gfx(0x30))
	if RemakeEngineTables.armour_tier(0x00) != 0 or RemakeEngineTables.armour_tier(0x05) != 0:
		_fail("light armour tier should be 0")
	if RemakeEngineTables.armour_tier(0x10) != 1 or RemakeEngineTables.armour_tier(0x17) != 1:
		_fail("medium armour tier should be 1")
	if RemakeEngineTables.armour_tier(0x20) != 2 or RemakeEngineTables.armour_tier(0x2F) != 2:
		_fail("heavy armour tier should be 2")

	# 5. item models from base items (itemdat.cpp AllItemsList indices)
	var models := [
		[71, 5, false, "shield_small"],   # Buckler
		[75, 5, false, "shield_large"],   # Tower Shield
		[129, 1, true, "sword_2h"],       # Great Sword
		[132, 2, true, "axe_2h"],         # Large Axe
		[36, 10, true, "staff"],          # Short Staff
	]
	for m in models:
		var got: String = RemakeEngineTables.item_model(m[0], m[1], m[2])
		if got != m[3]:
			_fail("item_model(%d, %d, %s) = '%s', want '%s'" % [m[0], m[1], str(m[2]), got, m[3]])
	if RemakeEngineTables.item_model(-1, -1, false) != "":
		_fail("item_model(-1, -1, false) should be empty")
	# unknown index falls back by type
	if RemakeEngineTables.item_model(9999, 1, true) != "sword_2h":
		_fail("unknown two-handed sword should fall back to sword_2h")
	if RemakeEngineTables.item_model(9999, 5, false) != "shield_medium":
		_fail("unknown shield should fall back to shield_medium")

	if not _failed:
		print("  PASS: engine tables match PlayersAnimData and the item indices")
	quit(1 if _failed else 0)
