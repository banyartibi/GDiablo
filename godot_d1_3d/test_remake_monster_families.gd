extends SceneTree

# The engine monster type -> family table, compared with the engine's own monster data. Engine-free.

const Families = preload("res://scripts/remake/monster/monster_families.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _initialize() -> void:
	if Families.family_of(0).get("family", &"") != &"zombie":
		_fail("type 0 is the Zombie")
	if int(Families.family_of(2).get("variant", -1)) != 2:
		_fail("Rotting Carcass is the zombie's variant 2")
	if Families.family_of(51).get("family", &"") != &"butcher":
		_fail("type 51 is the Butcher")
	if Families.family_of(50).get("frames", PackedInt32Array()) != PackedInt32Array([8, 6, 16, 6, 16, 6]):
		_fail("Skeleton King frames: %s" % str(Families.family_of(50).get("frames")))
	if int(Families.family_of(20).get("strike", -1)) != 12:
		_fail("the skeleton archer releases on frame 12")
	if int(Families.family_of(4).get("strike_special", -1)) != 5:
		_fail("the Fallen's special strikes on frame 5")
	for t in [28, 56, -1, 999]:
		if not Families.family_of(t).is_empty():
			_fail("type %d has no family" % t)
	if Families.family_of_name("Ghoul") != &"zombie" or Families.family_of_name("Skeleton King") != &"skeleton_king":
		_fail("corpse names map to families")
	if Families.family_of_name("Unknown Thing") != &"":
		_fail("an unknown corpse name maps to no family")
	var seen := {}
	for t in range(0, 141):
		var f: Dictionary = Families.family_of(t)
		if f.is_empty():
			continue
		seen[f["family"]] = true
		if not Store.has(f["family"]):
			_fail("%s has no figure" % f["family"])
	if seen.size() != 58:
		_fail("58 families expected (13 Cathedral, 6 Catacombs, 5 Caves, Diablo, the Golem, 14 Hive, 15 Crypt, 3 of the pact), got %d: %s" % [seen.size(), str(seen.keys())])
	if Families.family_of(123).get("family", &"") != &"hork_demon":
		_fail("type 123, the Hork Demon the game places on level 19 (plan item 66), has its own family")
	if Families.family_of(109).get("family", &"") != &"golem":
		_fail("type 109 is the Golem (plan item 58)")
	if Families.family_of(110).get("family", &"") != &"diablo" or int(Families.family_of(110).get("strike_special", -1)) != 11:
		_fail("type 110 is Diablo, his Apocalypse on special frame 11")
	# the quest uniques' colours are in their base type's figure
	for u: Array in [["Warlord of Blood", 95], ["Arch-Bishop Lazarus", 108], ["Red Vex", 103], ["Black Jade", 103], ["The Butcher", 51]]:
		var uniques: Dictionary = Store.data(Families.family_of(int(u[1]))["family"]).meta.get("uniques", {})
		if not uniques.has(u[0]) and u[0] != "The Butcher":
			_fail("%s is a unique of its base type's figure" % u[0])
	# plan item 10, Caves (levels 9-12): the band's new families; the Never types the band's uniques sit on stay out
	for t: int in {76: &"storm", 85: &"slayer", 89: &"snake", 93: &"black_knight", 101: &"succubus"}:
		if Families.family_of(t).get("family", &"") != {76: &"storm", 85: &"slayer", 89: &"snake", 93: &"black_knight", 101: &"succubus"}[t]:
			_fail("Caves type %d" % t)
	if Families.family_of(88).get("family", &"") != &"slayer" or Families.family_of_name("Balrog") != &"slayer":
		_fail("the Balrog is the Slayer's variant 3")
	if int(Families.family_of(77).get("strike_special", -1)) != 8 or int(Families.family_of(101).get("strike", -1)) != 10:
		_fail("storm demons cast on special frame 8, the Succubus looses on frame 10")
	for t in [69, 70, 71, 72, 73, 74, 75, 111]:
		if not Families.family_of(t).is_empty():
			_fail("type %d never spawns (MonsterAvailability::Never or Hellfire): no family" % t)
	var band := {46: &"acid", 52: &"overlord", 60: &"magma", 64: &"horned", 81: &"gargoyle", 105: &"counselor"}
	for t: int in band:
		if Families.family_of(t).get("family", &"") != band[t]:
			_fail("type %d is the %s" % [t, band[t]])
	if Families.family_of(54).get("variant", -1) != 2 or Families.family_of_name("Toad Demon") != &"overlord":
		_fail("the Toad Demon is the Overlord's variant 2")
	if Families.family_of(60).get("frames", PackedInt32Array()) != PackedInt32Array([8, 10, 14, 7, 18, 18]) or int(Families.family_of(60).get("strike_special", -1)) != 13:
		_fail("Magma Demon frames and its special strike (frame 13)")
	for t in [56, 57, 58, 59]:   # the Wyrms are never spawned (MonsterAvailability::Never)
		if not Families.family_of(t).is_empty():
			_fail("type %d (a Wyrm) is no family" % t)
	# the Warlock's own demon (item 105): a figure of its own for each of its three shapes
	var shapes := {138: &"pact_small", 139: &"pact_man", 140: &"pact_great"}
	for t: int in shapes:
		if Families.family_of(t).get("family", &"") != shapes[t]:
			_fail("type %d is %s: %s" % [t, shapes[t], Families.family_of(t)])
	_test_engine_data()
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_remake_monster_families")
	quit(0)

# Every family's frames and strike frames are the engine's (monstdat.cpp: ... { frames[6] }, { rate[6] }, minDunLvl,
# maxDunLvl, level, hpMin, hpMax, ai, abilityFlags, intelligence, toHit, animFrameNum, minDamage, maxDamage, toHitSpecial,
# animFrameNumSpecial, ...).
func _test_engine_data() -> void:
	var src := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../DevilutionX/Source/monstdat.cpp"))
	var row := RegEx.create_from_string("(?m)^/\\* MT_\\w+,? *\\*/ \\{.*?\\{([^}]*)\\}, \\{[^}]*\\},(.*)$")
	var t := 0
	for m in row.search_all(src):
		var f: Dictionary = Families.family_of(t)
		if not f.is_empty():
			var frames := PackedInt32Array()
			for s in m.get_string(1).split(","):
				frames.append(int(s.strip_edges()))
			var rest := m.get_string(2).split(",")
			if frames != f["frames"]:
				_fail("type %d: the engine's frames are %s, here %s" % [t, frames, f["frames"]])
			if int(rest[9].strip_edges()) != int(f["strike"]) or (int(f["strike_special"]) > 0 and int(rest[13].strip_edges()) != int(f["strike_special"])):
				_fail("type %d: the engine strikes on %s / %s, here %d / %d" % [t, rest[9], rest[13], f["strike"], f["strike_special"]])
			if int(f["strike_special"]) == 0 and int(rest[13].strip_edges()) > 0 and frames[5] > 0:
				_fail("type %d: the engine's special strikes on %s, here not at all" % [t, rest[13]])
		t += 1
	if t != 141:
		_fail("141 monster types in monstdat.cpp, read %d" % t)
