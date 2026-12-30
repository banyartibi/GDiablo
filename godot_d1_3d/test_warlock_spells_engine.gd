extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 105, task 4: his spells are paid with life, Blood Arrow is known from the start
# and hurts what no magic hurts, and its level is kept in the save, with DIABDAT.MPQ alone too.
# needs-local: godot_d1_3d/bin

const BIND := 52
const BLOOD_ARROW := 53
const SPELL := 1
const SKILL := 0
const FIREBOLT := 1
const HEALING := 2
const BLOOD_STAR := 35
const ZOMBIE := 0


func _init() -> void:
	match OS.get_environment("D1DE_TEST_PART"):
		"":
			var plain := new_folder(true)
			var other := plain + "_warrior"
			DirAccess.make_dir_absolute(other)
			DirAccess.copy_absolute(plain.path_join("diablo.ini"), other.path_join("diablo.ini"))
			var parts := [beside("plain Diablo", plain), beside("a Warrior", other)]
			_check(start(1), "a new Warlock in the Cathedral")
			_known()
			_paid()
			_learnt()
			_blood_star()
			again("a new game", folder)
			again("a save without his part", folder)
			for t in parts:
				finished(t)
			for at in [folder, plain, other]:
				remove_folder(at)
		"a new game":
			_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and launch(false), "the hero in a new game")
			_check(_arrow()["level"] == 3, "level 3 comes from the hero's file %s" % [_arrow()])
			dev(NO_PACT_FILE, 1)
			_check(save(), "saved, but not his part")
		"a save without his part":
			_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and launch(false), "the hero in a new game")
			_check(_arrow()["level"] == 1, "Blood Arrow is known, at level 1 %s" % [_arrow()])
		"plain Diablo":
			folder = OS.get_environment("D1DE_TEST_FOLDER")
			_check(_start_in(folder, WARLOCK), "a new Warlock")
			_check(not bridge.is_hellfire(), "without Hellfire")
			_known()
			_paid()
			_learnt()
		"a Warrior":
			folder = OS.get_environment("D1DE_TEST_FOLDER")
			_check(_start_in(folder, 0) and save(), "a Warrior, saved")
			_check(_measured("warlock/save/pact") == [0], "his save has no such part")
			_check(not bridge.get_available_spells().any(func(s): return s["id"] == BLOOD_ARROW), "nor does he know the spell")
			dev(LEARN, BLOOD_STAR * 100 + 1)
			var star: Dictionary = bridge.get_spell_info(BLOOD_STAR, SPELL)
			_check(star["mana"] > 0 and star["life_cost"] == 0 and star["note"] == "", "Blood Star stays as it was for him: mana %s" % [star])
	finish()


func _start_in(at: String, hero_class: int) -> bool:
	if not open_menu(at) or not bridge.create_hero(HERO, hero_class):
		return false
	_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
	return launch(false) and warp(1)


func _arrow() -> Dictionary:
	return bridge.get_spell_info(BLOOD_ARROW, SPELL)


func _measured(key: String) -> Array:
	_until(func(): return bridge.dev_class_rules() != "", 60000)
	return Array(JSON.parse_string(bridge.dev_class_rules()).get(key, [])).map(func(v): return int(v))


func _raw() -> int:
	return bridge.get_player_hp_raw()


## Casts at a cell and waits until the life falls. How much it fell, in 1/64 points; 0 when nothing was cast.
func _cast(cell: Vector2i) -> int:
	var before := _raw()
	bridge.cast_at_cell(0, cell)
	_until(func(): return _raw() != before, 1500)
	return before - _raw()


func _known() -> void:
	var a := _arrow()
	_check(a["name"] != "" and a["level"] == 1 and a["can_cast"], "Blood Arrow at level 1 %s" % [a])
	_check(a.get("life_cost") == 2 and a["mana"] == 0, "its price: 2 life, no mana")
	_check(a["detail"] == "Damage: 5 - 10" or hungarian(), "what it does: %s" % a["detail"])
	_check(a.get("note", "").contains("15%"), "and what comes back to him (item 134): %s" % a.get("note"))
	_check(bridge.get_spell_info(BIND, SKILL)["detail"].contains("5%") and bridge.get_spell_info(BIND, SKILL)["detail"].contains("10%"), "Bind says it of his blows and his demons'")
	dev(LEARN, 100 + FIREBOLT)
	_check(bridge.get_spell_info(FIREBOLT, SPELL).get("note", "x") == "", "nothing of a Firebolt: only his blows and his own spells give life back (owner, 2026-12-28)")
	dev(LEARN, 100 + HEALING)
	_check(bridge.get_spell_info(HEALING, SPELL).get("note", "x") == "", "nothing of Healing")
	var listed: Array = bridge.get_available_spells().filter(func(s): return s["id"] == BLOOD_ARROW)
	_check(listed.size() == 1 and listed[0].get("life_cost") == 2 and listed[0]["mana_cost"] == 0, "in the list of what he can cast %s" % [listed])
	var pages := 6 if bridge.is_hellfire() else 5
	_check(bridge.get_spell_book_pages() == pages, "one page more than the others: %d" % bridge.get_spell_book_pages())
	_check(bridge.get_spell_book_entries().map(func(e): return e["spell_id"]) == [BIND, BLOOD_ARROW], "his own page is the first %s" % [bridge.get_spell_book_entries()])
	bridge.bind_spell_hotkey(BLOOD_ARROW, SPELL, 0)
	OS.delay_msec(200)


func _paid() -> void:
	dev(NO_DEMON, 0)          # the numbers here are those of his whole life
	var mana: int = bridge.get_player_mana_raw()
	dev(HERO_LIFE, 90)
	var at := hero()
	var fell := 0
	for way: Vector2i in [Vector2i(4, 0), Vector2i(0, 4), Vector2i(-4, 0), Vector2i(0, -4)]:
		fell = _cast(at + way)
		if fell > 0:
			break
	_check(fell == 90 * 64 * 2 / 100 and int(info()["hp"]) == 88, "a cast takes 2%% of his life (%d, %d left)" % [fell, info()["hp"]])
	_check(bridge.get_player_mana_raw() == mana, "and no mana")
	OS.delay_msec(700)
	_check(_until(func(): return bridge.get_active_missiles().is_empty(), 6000), "the arrow is gone") # a late hit would give life back
	dev(HERO_LIFE, 2)
	fell = _cast(at + Vector2i(4, 0))
	_check(fell == 0 and int(info()["hp"]) == 2, "with 2 life nothing starts (%d, %d left)" % [fell, info()["hp"]])
	var said := str(bridge.get_messages(0))
	_check(said.contains("Not enough life") or said.contains("Nincs elég életed"), "he is told why")
	_check(not _arrow()["can_cast"], "and the book says so")
	dev(HERO_LIFE, 90)
	var before: Array = bridge.get_active_monsters_data().map(func(m): return m["id"])
	dev(27, 1000 + ZOMBIE) # on the next free cell, not behind a wall
	var near := func() -> Array: # the new one: another that magic hurts can stand there too
		var found: Array = bridge.get_active_monsters_data().filter(func(m): return m["is_alive"] and not before.has(m["id"]) and Vector2(m["pos_x"], m["pos_y"]).distance_to(hero()) < 4.0)
		return found
	_until(func(): return not near.call().is_empty(), 2000)
	var them: Array = near.call()
	_check(not them.is_empty(), "a Zombie beside him")
	if them.is_empty():
		return
	var id: int = them[0]["id"]
	dev(MONSTER_LIFE, id * 10000 + 200)
	var zombie := func() -> Dictionary: return bridge.get_target_monster_summary(id)
	var looks := {}
	var hurt := []
	var back := []                    # what came back to him, in 1/64 points
	dev(29, id)                       # it stands still: no blow of its own in between
	for i in 20:
		dev(HERO_LIFE, 50)
		dev(MONSTER_LIFE, id * 10000 + 200)
		bridge.cast_at_nearest(0)
		if _until(func():
				for m in bridge.get_active_missiles():
					looks[m.get("pact", -1)] = true
				return looks.has(2) and int(zombie.call().get("hp", 200)) < 200, 900):
			hurt.append(200 - int(zombie.call()["hp"]))
			back.append(_raw() - (50 * 64 - 90 * 64 * 2 / 100))
		if hurt.size() == 4:
			break
	_check(looks.has(1) and looks.has(2) and looks.size() == 2, "the picture knows the arrow and where it struck: %s" % [looks.keys()])
	_check(hurt.size() == 4 and hurt.all(func(h): return h >= 1 and h <= 3), "it is immune to magic, Blood Arrow does a quarter of 5 - 10, a part of a point counted as one: %s" % [hurt])
	# 15% of 1.25 to 2.5 points (owner, 2026-12-27 and 30)
	_check(back.size() == 4 and back.all(func(b): return b >= 11 and b <= 24), "and 15%% of it comes back to him: %s" % [back])


func _learnt() -> void:
	dev(LEARN, BLOOD_ARROW * 100 + 3)
	_check(_arrow()["level"] == 3, "level 3")
	dev(HERO_LIFE, 90)
	_check(save_and_load() and _arrow()["level"] == 3, "saved and loaded: still 3 %s" % [_arrow()])
	_check(_measured("warlock/save/pact") == [1], "his part is in the save")
	_check(_measured("warlock/book/pages") == [52, 53, 54, 55, 56, 17, 16, -1, 1], "the pages of his book %s" % [_measured("warlock/book/pages")])


## Blood Star (owner, 2026-12-28): he alone pays it with life, as much as others pay mana, and Vitality is what they have Magic for.
func _blood_star() -> void:
	dev(LEARN, BLOOD_STAR * 100 + 1)
	var star: Dictionary = bridge.get_spell_info(BLOOD_STAR, SPELL)
	_check(star["life_cost"] == 25 and star["mana"] == 0, "25 life, no mana %s" % [star])
	_check(star["detail"].contains("16"), "35 / 2 + 3 - 35 / 8 = 16 damage: %s" % star["detail"])
	_check(star["note"].length() > 20, "its card says so: %s" % star["note"])
	var listed: Array = bridge.get_available_spells().filter(func(s): return s["id"] == BLOOD_STAR)
	_check(listed.size() == 1 and listed[0]["life_cost"] == 25 and listed[0]["mana_cost"] == 0, "in the list too %s" % [listed])
	dev(NO_DEMON, 0)
	bridge.bind_spell_hotkey(BLOOD_STAR, SPELL, 0)
	OS.delay_msec(200)
	dev(HERO_LIFE, 80)
	var mana: int = bridge.get_player_mana_raw()
	var fell := _cast(hero() + Vector2i(1, 0))
	OS.delay_msec(500)
	_check(fell == 25 * 64 and _raw() == 55 * 64, "a cast takes 25 life and not the 5 more of the others: %.1f" % (fell / 64.0))
	_check(bridge.get_player_mana_raw() == mana, "and no mana")
	dev(HERO_LIFE, 25)
	_check(_cast(hero() + Vector2i(1, 0)) == 0, "one point must be left to him")
	for m in bridge.get_active_monsters_data(): # the one of _paid() still stands there, and the nearest is shot at
		if m["is_alive"] and Vector2(m["pos_x"], m["pos_y"]).distance_to(hero()) < 10.0:
			dev(MONSTER_LIFE, m["id"] * 10000)
	OS.delay_msec(300)
	var before: Array = bridge.get_active_monsters_data().map(func(m): return m["id"])
	dev(27, 1000 + ZOMBIE)
	var new := func() -> Array: return bridge.get_active_monsters_data().filter(func(m): return m["is_alive"] and not before.has(m["id"]) and Vector2(m["pos_x"], m["pos_y"]).distance_to(hero()) < 4.0)
	_until(func(): return not new.call().is_empty(), 2000)
	var id: int = new.call()[0]["id"] if not new.call().is_empty() else -1
	dev(29, id)
	var left := func() -> int: return int(bridge.get_target_monster_summary(id).get("hp", 200))
	for i in 12:
		dev(HERO_LIFE, 80)
		dev(MONSTER_LIFE, id * 10000 + 200)
		OS.delay_msec(100)
		bridge.cast_at_nearest(0)
		if id >= 0 and _until(func(): return left.call() < 200, 1200):
			break
	_check(id >= 0 and left.call() == 196, "a Zombie is immune to magic: a quarter of the 16 reaches it (%d of 200 left)" % left.call())
	_check(_measured("warlock/needs/star") == [0, 1, 0, 0, 1], "his book of it: 69 Vitality no, 70 yes, 255 Magic no; for the second one 83 no, 84 yes %s" % [_measured("warlock/needs/star")])
	_check(_measured("sorcerer/needs/star") == [0, 1, 0], "a Sorcerer's: 69 Magic no, 70 yes, 255 Vitality no %s" % [_measured("sorcerer/needs/star")])
