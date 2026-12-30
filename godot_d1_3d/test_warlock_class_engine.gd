extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 105, task 2: a Warlock can be made, played, saved and loaded, holds what he
# may hold and nothing else; with DIABDAT.MPQ alone too, and an old one stays when the class is switched off.
# needs-local: godot_d1_3d/bin

const SHORT_BOW := 143 # numbers in the engine's item table
const BUCKLER := 71
const FLAIL := 141
const MACE_TYPE := 4
const STAFF_TYPE := 10
const SORCERER_SAVE := 50 # BitiAutoTest_1
const OPTION := "Warlock Class"

const BLOOD_ARROW := 53

func _init() -> void:
	match OS.get_environment("D1DE_TEST_PART"):
		"":
			var plain := new_folder(true)
			again("plain Diablo", plain)
			set_option(plain, OPTION, "0")
			again("plain Diablo, class switched off", plain)
			remove_folder(plain)
			var hellfire := new_folder()
			DirAccess.copy_absolute(HOME_DIR.path_join("single_%d.hsv" % SORCERER_SAVE), hellfire.path_join("single_%d.hsv" % SORCERER_SAVE))
			_new_hero(hellfire, true)
			if _fails == 0:
				_rules()
				_others()
			remove_folder(hellfire)
		"plain Diablo":
			_new_hero(OS.get_environment("D1DE_TEST_FOLDER"), false)
		_:
			_old_hero(OS.get_environment("D1DE_TEST_FOLDER"))
	finish()


func _is_he(when: String) -> void:
	var i := info()
	_check(int(i.get("class", -1)) == WARLOCK and i["name"] == HERO, "%s: a Warlock" % when)
	_check([i["str_now"], i["mag_now"], i["dex_now"], i["vit_now"]].map(func(v): return int(v)) == [20, 10, 20, 35], "%s: 20 / 10 / 20 / 35" % when)
	_check([i["str_max"], i["mag_max"], i["dex_max"], i["vit_max"]].map(func(v): return int(v)) == [120, 50, 90, 200], "%s: at most 120 / 50 / 90 / 200" % when)
	_check(int(i["max_hp"]) == 72 and int(i["max_mana"]) == 5, "%s: 90 life, 18 of them held by his demon, 5 mana (%s, %s)" % [when, i["max_hp"], i["max_mana"]])
	var staff := worn(HAND_LEFT)
	_check(int(staff.get("type", -1)) == STAFF_TYPE and bool(staff.get("can_use")), "%s: his staff in his hands (%s)" % [when, staff.get("name", "nothing")])


func _new_hero(at: String, hellfire: bool) -> void:
	_check(open_menu(at), "the hero list")
	_check(bridge.is_hellfire() == hellfire, "Hellfire is %s" % ("there" if hellfire else "not there"))
	_check(bridge.is_class_allowed(WARLOCK) and bridge.get_allowed_classes().has(WARLOCK), "offered by default")
	var s: Dictionary = bridge.get_class_base_stats(WARLOCK)
	_check([s["strength"], s["magic"], s["dexterity"], s["vitality"]] == [20, 10, 20, 35], "his start values in the menu")
	_check(bridge.get_random_hero_name(WARLOCK).length() > 2, "a name for him: %s" % bridge.get_random_hero_name(WARLOCK))
	var made: bool = bridge.create_hero(HERO, WARLOCK)
	_check(made, "he can be made")
	if not made:
		return
	_until(func(): return bridge.get_hero_list().any(func(h): return h["name"] == HERO), 5000)
	var listed: Array = bridge.get_hero_list().filter(func(h): return h["name"] == HERO)
	_check(listed.size() == 1 and int(listed[0]["class_id"]) == WARLOCK and listed[0]["class_name"] == "Warlock", "he is in the list")
	bridge.launch_hero_game(int(listed[0]["save_num"]), 0, false)
	_check(_in_game() and warp(1), "he is in the dungeon")
	_is_he("new")
	_looks()
	_holds()
	_flail()
	_check(save_and_load(), "saved with the flail and loaded")
	_check(int(worn(HAND_LEFT).get("type", -1)) == MACE_TYPE and worn(HAND_LEFT).get("place") == "hands", "it is still in both his hands")
	_wear(STAFF_TYPE)
	_check(save_and_load(), "saved and loaded")
	_is_he("loaded")


## In Legacy he is the Warrior (owner, 2026-12-29; the Sorcerer before): red leather and steel, black trousers, his own skin.
func _looks() -> void:
	var s: Dictionary = bridge.get_player_sprite_data()
	var picture := Image.create_from_data(s["width"], s["height"], false, Image.FORMAT_RGBA8, s["rgba"])
	var used := picture.get_used_rect()
	var red := 0
	var skin := 0
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			var c := picture.get_pixel(x, y)
			if c.a == 0.0:
				continue
			if c.r > 2.2 * c.g and c.r > 2.2 * c.b and c.r > 0.15:
				red += 1
			if c.h > 0.02 and c.h < 0.14 and c.s > 0.35 and c.v > 0.3:
				skin += 1
	_check(s["width"] == 96 and red >= 150, "red leather and steel (%d pixels)" % red)
	_check(skin >= 30, "his skin stays (%d pixels)" % skin)
	var blue := 0
	var blood := 0
	bridge.bind_spell_hotkey(BLOOD_ARROW, 1, 0)
	OS.delay_msec(200)
	bridge.cast_at_cell(0, hero() + Vector2i(3, 3))
	_until(func(): return int(bridge.get_player_continuous_pos()["anim_frame"]) >= 6 and str(bridge.get_player_continuous_pos()["action"]).begins_with("SPELL"), 2000)
	s = bridge.get_player_sprite_data()
	picture = Image.create_from_data(s["width"], s["height"], false, Image.FORMAT_RGBA8, s["rgba"])
	for y in picture.get_height():
		for x in picture.get_width():
			var c := picture.get_pixel(x, y)
			blue += 1 if c.a > 0.0 and c.b > 1.15 * c.r else 0
			blood += 1 if c.a > 0.0 and c.r > 1.3 * c.b else 0
	_check(s["width"] == 96 and blue < 40 and blood > 300, "nothing of his spells is blue (%d red pixels, %d blue)" % [blood, blue])
	OS.delay_msec(600)


func _old_hero(at: String) -> void:
	_check(open_menu(at), "the hero list")
	_check(not bridge.is_class_allowed(WARLOCK) and not bridge.get_allowed_classes().has(WARLOCK), "not offered for a new hero")
	_check(not bridge.create_hero("Nobody", WARLOCK), "and cannot be made")
	var listed: Array = bridge.get_hero_list().filter(func(h): return h["name"] == HERO)
	_check(listed.size() == 1, "the old one is still in the list")
	if listed.is_empty():
		return
	bridge.launch_hero_game(int(listed[0]["save_num"]), 0, true)
	_check(_in_game(), "and still plays")
	_is_he("switched off")


func _refusal() -> String:
	return "A boszorkánymester nem forgathatja" if hungarian() else "The Warlock cannot hold this"


func _holds() -> void:
	for item in [SHORT_BOW, BUCKLER]:
		var had: Array = bridge.get_player_backpack().map(func(i): return i["inv_list_index"])
		dev(GIVE, item)
		var given: Array = bridge.get_player_backpack().filter(func(i): return not had.has(i["inv_list_index"]))
		_check(given.size() == 1, "item %d is in the bag" % item)
		if given.is_empty():
			continue
		var it: Dictionary = given[0]
		_check(not it["can_use"] and str(it["stats"]).begins_with(_refusal()), "%s: its text says that he cannot hold it (%s)" % [it["name"], str(it["stats"]).get_slice("\n", 0)])
		_check(it["refused"] == _refusal() and it["needs_met"], "%s: he has the attributes, only the class is in the way" % it["name"])
		act(func(): bridge.equip_item(int(it["cell_y"]) * 10 + int(it["cell_x"])))
		_check(int(worn(HAND_LEFT).get("type", -1)) == STAFF_TYPE and worn(HAND_RIGHT).is_empty() and bridge.get_player_backpack().any(func(i): return i["name"] == it["name"]), "%s stays in the bag, the staff in his hands" % it["name"])


func _wear(type: int) -> void:
	for it in bridge.get_player_backpack():
		if int(it["type"]) == type:
			act(func(): bridge.equip_item(int(it["cell_y"]) * 10 + int(it["cell_x"])))
			return


## Item 152 (owner, 2026-12-29): he may hold a flail, and it takes both his hands.
func _flail() -> void:
	dev(GIVE, FLAIL)
	var given: Array = bridge.get_player_backpack().filter(func(i): return int(i["type"]) == MACE_TYPE)
	_check(given.size() == 1, "a flail is in the bag")
	if given.is_empty():
		return
	var it: Dictionary = given[0]
	_check(it["can_use"] and it["needs_met"] and it["refused"] == "" and it["place"] == "hands", "a new Warlock can use it, with two hands (%s)" % [it])
	_check(it.get("class_lines", []).size() == 5 and Array(it["class_lines"]).all(func(l): return str(it["stats"]).contains(l)), "its card says what it does in his hands %s" % [it.get("class_lines")])
	_wear(MACE_TYPE)
	_check(int(worn(HAND_LEFT).get("type", -1)) == MACE_TYPE and worn(HAND_LEFT)["place"] == "hands" and worn(HAND_RIGHT).is_empty(), "the flail is in his hands, no second thing beside it")
	_check(bridge.get_player_backpack().any(func(i): return int(i["type"]) == STAFF_TYPE), "the staff went to the bag")
	_check(bridge.get_player_backpack().all(func(i): return i.get("class_lines", ["?"]).is_empty()), "other things have no such lines")


## What cannot be tried with single items: every weapon of the game, and needs that only his Vitality meets.
func _rules() -> void:
	_until(func(): return bridge.dev_class_rules() != "", 60000)
	var now: Dictionary = JSON.parse_string(bridge.dev_class_rules())
	_check(now.has("warlock/holds/uniques"), "the engine tells his rules")
	if not now.has("warlock/holds/uniques"):
		return
	_check(now["warlock/unique_staves"].size() >= 6 and now["warlock/holds/uniques"].size() == 17 + now["warlock/unique_staves"].size(), "16 two-handed uniques, the Celestial Star and the %d unique staves" % now["warlock/unique_staves"].size())
	_check(now["warlock/common_staves"].size() >= 6 and now["warlock/holds/common"].filter(func(i): return not now["warlock/common_staves"].has(i)) == [float(FLAIL)], "of the common and magic weapons only the %d staves and the flail; no shield" % now["warlock/common_staves"].size())
	_check(now["warlock/needs/start"] == [1.0, 0.0], "10 Magic, 35 Vitality: a staff that needs 27 yes, 28 no")
	_check(now["warlock/needs/end"] == [1.0], "50 Magic, 200 Vitality: the staff of Apocalypse")
	_check(now.get("warlock/spell_hit/start") == [77.0, 77.0, 60.0], "Blood Arrow and Doom Serpents: 50 + 10 Magic + half of 35 Vitality; a Firebolt from a staff without it %s" % [now.get("warlock/spell_hit/start")])
	_check(now.get("warlock/spell_hit/end") == [200.0, 200.0, 100.0], "the same with 50 Magic and 200 Vitality %s" % [now.get("warlock/spell_hit/end")])
	_check(now.get("sorcerer/spell_hit") == [0.0, 0.0], "a Sorcerer's Vitality helps no spell %s" % [now.get("sorcerer/spell_hit")])
	_check(now["warlock/needs/armour"] == [0.0], "Vitality does not help with armour")
	_check(now["warlock/needs/ring"] == [1.0, 0.0, 1.0], "a staff that needs 30: with a ring of +6 Vitality, without it, with it again")
	_check(now.get("warlock/flail_hands") == [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 2.0], "a flail takes two hands of his and one of the six others %s" % [now.get("warlock/flail_hands")])
	_flail_rules(now)
	_check(now["warlock/others"] == [1.0, 1.0, 1.0, 1.0, 1.0, 1.0], "the six others hold everything")


## Item 152 (owner, 2026-12-29): the flail is his weapon for close combat. A hero of level 30, 100 Vitality, 20 Strength, 20 Dexterity; blows of 200.
func _flail_rules(now: Dictionary) -> void:
	var of := func(who: String, what: String) -> Array: return Array(now.get("warlock/flail/%s/%s" % [who, what], [])).map(func(v): return int(v))
	var to_hit := 30 + 20 / 2 + 50 + 10 + 100 / 2
	_check(of.call("staff", "hero") == [6, to_hit, 12, 4, 6], "a staff: Strength alone adds damage, half of his Vitality to the chance to hit, as fast as the Monk's %s" % [of.call("staff", "hero")])
	_check(of.call("flail", "hero") == [6 + 30, to_hit, 12, 0, 2], "a flail: Vitality adds 30 damage %s" % [of.call("flail", "hero")])
	_check(of.call("staff_fury", "hero") == of.call("staff", "hero"), "Demonic Fury does nothing for him with a staff")
	_check(of.call("flail_fury", "hero") == [36, to_hit, 12, 4, 5], "with a flail a third of the way to the hit is gone %s" % [of.call("flail_fury", "hero")])
	_check(of.call("warrior", "hero").slice(3) == [0, 2] and of.call("warrior", "hero")[0] < 36, "a Warrior's flail is as it was %s" % [of.call("warrior", "hero")])
	var points := func(who: String) -> Array: return of.call(who, "struck").map(func(v): return v / 64)
	_check(points.call("staff") == [206, 10, 0, 0, 0, 0], "a staff strikes one, 5%% back %s" % [points.call("staff")])
	_check(points.call("flail") == [236, 35, 118, 118, 0, 0], "a flail strikes one and half as hard both beside it, 15%% back %s" % [points.call("flail")])
	_check(points.call("flail_fury") == [313, 62, 156, 156, 0, 0], "in a fury of spell level 1 a third harder, 20%% back %s" % [points.call("flail_fury")])
	_check(points.call("staff_fury") == points.call("staff"), "not with a staff")
	_check(points.call("warrior").slice(1) == [0, 0, 0, 0, 0], "a Warrior's flail strikes one cell and gives nothing back %s" % [points.call("warrior")])
	_check(of.call("staff", "bind") == [1, 0, 0, 0] and of.call("flail", "bind") == [1, 1, 1, 0], "a demon can be bound at a third of its life, with a flail at half %s %s" % [of.call("staff", "bind"), of.call("flail", "bind")])


func _others() -> void:
	bridge.dev_load_save_slot(SORCERER_SAVE)
	_check(_until(func(): return int(info().get("class", -1)) == 2, 15000) and _in_game(), "a Sorcerer")
	dev(STRIP, 0)
	dev(GIVE, SHORT_BOW)
	var bag: Array = bridge.get_player_backpack()
	_check(bag.size() == 1 and bag[0]["can_use"] and not str(bag[0]["stats"]).contains(_refusal()), "his bow has no such line")
	dev(GIVE, FLAIL)
	_check(bridge.get_player_backpack().all(func(i): return i.get("class_lines", ["?"]).is_empty()), "nor has a flail in his bag one of the Warlock's")
