extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 105, task 5: the Warlock's own demon. It is there from the start, follows and
# fights for him, comes along to every level but Town, can be called back from the dead with Bind, grows with him and is kept
# in the save. A Sorcerer's Golem stays what it was. Five games side by side, each in a process of its own.
# needs-local: godot_d1_3d/bin

const BIND := 52
const BLOOD_ARROW := 53
const SKILL := 0
const MOUSE_MOVE := 1
const SPELL := 1
const GOLEM := 21
const GOLEM_TYPE := 109
const ZOMBIE := 0
const FLOOR := 1                  # in the solidity grid: a cell to walk on
const SHAPES := [138, 139, 140]
const SORCERER := 2
const TOMB := 1                   # King Leoric's


func _init() -> void:
	var part := OS.get_environment("D1DE_TEST_PART")
	if part == "":
		var first := new_folder()
		var games := {}
		for game in ["with him", "his death", "new levels", "a crowd", "a Sorcerer"]:
			var at: String = first + "_" + game.replace(" ", "_")
			DirAccess.make_dir_absolute(at)
			DirAccess.copy_absolute(first.path_join("diablo.ini"), at.path_join("diablo.ini"))
			games[at] = beside(game, at)
		for at in games:
			finished(games[at])
			remove_folder(at)
		remove_folder(first)
	else:
		_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and bridge.create_hero(HERO, SORCERER if part == "a Sorcerer" else WARLOCK), "a new hero")
		_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
		_check(launch(false) and warp(1), "in the Cathedral")
		match part:
			"with him":
				_there()
				_nobody_to_hunt()
				bridge.bind_spell_hotkey(BIND, SKILL, 0)
				_lets_him_pass()
				_not_his_target()
				_named()
				_follows()
				_fights()
				_travels()
			"his death":
				_called_back()
				_card()
				_no_golem()
			"new levels":
				_grows()
				_same_lair()
				_saved()
			"a crowd":
				_crowd()
			"a Sorcerer":
				_sorcerer()
	finish()


func _pact() -> Dictionary:
	return bridge.get_pact_state()


func _monsters() -> Array:
	return bridge.get_active_monsters_data().filter(func(m): return m["is_alive"])


## The monster in the hero's own place of the list, the first; {} when it is not on the level.
func _demon() -> Dictionary:
	for m in _monsters():
		if m["id"] == 0 and m["type"] in SHAPES + [GOLEM_TYPE] and _at(m) != Vector2i(1, 0):
			return m
	return {}


func _at(m: Dictionary) -> Vector2i:
	return Vector2i(m["pos_x"], m["pos_y"])


func _near(most: int) -> bool:
	var d := _demon()
	return not d.is_empty() and steps(_at(d), hero()) <= most


func _life() -> Array:
	return [int(info()["hp"]), int(info()["max_hp"])]


func _there() -> void:
	var p := _pact()
	_check(p["demon_id"] == 0 and p["demon_stage"] == 0 and p["held_life"] == 18 and p["full_max_life"] == 90, "his demon is there from the start %s" % [p])
	_check([p["demon_name"], p["demon_alive"], p["demon_to_hit"], p["demon_dmg_min"], p["demon_dmg_max"], p["demon_armor"]] == ["Hellspawn", true, 51, 2, 6, 6]
		and p["bound_ones"] == [], "and its numbers can be read")
	_check(_life() == [72, 72], "it holds 18 of his 90 life %s" % [_life()])
	_check(_near(3) and _demon()["type"] == SHAPES[0], "beside him, in its first shape %s" % [_demon()])


## His own arrows fly past it, and he cannot strike it.
func _not_his_target() -> void:
	bridge.bind_spell_hotkey(BLOOD_ARROW, SPELL, 1)
	dev(MONSTER_LIFE, 5)
	for i in 6:
		dev(HERO_LIFE, 40)
		if not _demon().is_empty():
			bridge.cast_at_cell(1, _at(_demon()))
		OS.delay_msec(500)
	_check(not _demon().is_empty() and int(_demon()["hp"]) >= 5, "six of his own arrows at it: not hurt %s" % [_demon().get("hp")])
	dev(MONSTER_LIFE, 20)


## Under the mouse it has a name, but it is nothing to strike: the engine aims at nothing there.
func _named() -> void:
	var seen := {}
	var aimed := {}
	for n in 40:
		var at := _demon()
		if at.is_empty():
			continue
		var feet := Vector2((at["pos_x"] - at["pos_y"]) * 32.0, (at["pos_x"] + at["pos_y"]) * 16.0 + 16.0 - 24.0)
		var mouse: Vector2i = bridge.map_world_to_screen(feet)
		bridge.send_input(MOUSE_MOVE, 0, 0, mouse.x, mouse.y)
		OS.delay_msec(100)
		seen = bridge.get_target_monster_summary(-1)
		aimed = bridge.get_cursor_target()
		if seen["has_target"] and seen["is_own"]: # else it has moved on, and another stands there
			break
	_check(seen["has_target"] and seen["is_hovered"] and seen["is_own"] and seen["name"] == "Hellspawn", "under the mouse its name is there, as his own %s" % [seen])
	_check(int(aimed.get("monster", -1)) == -1, "but the mouse aims at nothing %s" % [aimed])
	_check(_monsters().filter(func(m): return m["is_own"]).map(func(m): return m["id"]) == [0], "the list says which one is his")


## In a narrow place it must not lock him in: he can walk where it stands, and it takes the cell he leaves. It roams, so only the
## moments count when both stand side by side; without one for two seconds he calls it.
func _lets_him_pass() -> void:
	dev(GOD, 0)
	var asked := 0
	var passed := 0
	for n in 16:
		if asked == 5:
			break
		if not _until(func(): return bridge.get_player_continuous_pos()["mode"] == 0 and _near(1) and _demon()["mode"] == 0, 2000):
			bridge.cast_at_cell(0, hero() + Vector2i(1, 0))
			OS.delay_msec(300)
			continue
		var there := _at(_demon())
		bridge.walk_to_tile(there.x, there.y)
		asked += 1
		if _until(func(): return hero() == there, 1500):
			passed += 1
	_check(asked >= 3 and passed >= asked - 1, "he can go where his demon stands (%d of %d)" % [passed, asked]) # one: it may set out in that very moment
	_until(func(): return _near(3), 4000)
	_check(_near(3) and _monsters().filter(func(m): return m["type"] in SHAPES).size() == 1, "it is beside him, one")
	dev(GOD, 0)


## Else it is off after the level's own monsters, farther away than he walks.
func _nobody_to_hunt() -> void:
	for m in _monsters():
		if not m["is_own"]:
			dev(MONSTER_LIFE, m["id"] * 10000)
	OS.delay_msec(300)


func _follows() -> void:
	dev(GOD, 0)
	var gone := walk(12)
	_check(gone >= 12 and _until(func(): return _near(3), 8000), "after a walk of %d cells it is within 3 of him: %s, he at %s" % [gone, _demon().get("pos_x"), hero()])


## In the mouth of an arch he bars his demon's way to whoever stands on the other side: he goes where there is floor all round.
func _to_open_ground() -> bool:
	var ground: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var open := []
	for x in range(hero().x - 12, hero().x + 13):
		for y in range(hero().y - 12, hero().y + 13):
			var walls := 0
			for n in 9:
				walls += int(ground[(y + n / 3 - 1) * 112 + x + n % 3 - 1] != FLOOR)
			if walls == 0:
				open.append(Vector2i(x, y))
	open.sort_custom(func(a, b): return steps(a, hero()) < steps(b, hero()))
	for cell in open.slice(0, 12):
		bridge.walk_to_tile(cell.x, cell.y)
		if _until(func(): return hero() == cell, 2500):
			return true
	return false


func _fights() -> void:
	_check(_to_open_ground(), "he stands on open ground, at %s" % hero())
	dev(HERO_LIFE, 20)
	dev(SPAWN, 1000 + ZOMBIE)
	var before: int = bridge.get_player_hp_raw()
	var zombies := func() -> Array: return _monsters().filter(func(m): return m["type"] == ZOMBIE and steps(_at(m), hero()) <= 8)
	_until(func(): return not zombies.call().is_empty(), 2000)
	for z in zombies.call():
		dev(MONSTER_LIFE, z["id"] * 10000 + 60)
	_until(func(): return zombies.call().any(func(m): return int(m["hp"]) == 60), 400) # it came with less
	_check(_until(func(): return zombies.call().any(func(m): return int(m["hp"]) < 60), 15000), "it hurts a Zombie, he does nothing")
	_check(_until(func(): return bridge.get_player_hp_raw() > before, 2000), "and he gets life from it (%d, %d)" % [before, bridge.get_player_hp_raw()])
	dev(GOD, 0)


func _travels() -> void:
	dev(MONSTER_LIFE, 9)
	_check(warp(2) and _until(func(): return _near(4), 1000), "level 2: it came along")
	_check(int(_demon().get("hp", 0)) in [9, 10, 11], "with the life it had: %s" % _demon().get("hp"))
	dev(MONSTER_LIFE, 9)
	_check(warp(0) and _pact()["demon_id"] == -1 and _demon().is_empty(), "Town: it stays outside %s %s" % [_pact(), _demon()])
	_check(_life()[1] == int(_pact()["full_max_life"]) - int(_pact()["held_life"]) and int(_pact()["held_life"]) >= 18, "but holds his life all the same %s" % [_life()])
	_check(warp(1) and _until(func(): return _near(4), 1000) and int(_demon().get("hp", 0)) in [9, 10, 11], "back in the Cathedral: there again %s" % [_demon().get("hp")])
	_check(warp(2) and _monsters().filter(func(m): return m["type"] in SHAPES).size() == 1, "a level seen before: one demon, not two")


func _called_back() -> void:
	bridge.bind_spell_hotkey(BIND, SKILL, 0)
	dev(HERO_LIFE, 50)
	dev(MONSTER_LIFE, 0)
	_check(_until(func(): return _pact()["demon_id"] == -1, 3000) and _life() == [50, 90], "it is dead: his whole life is free %s" % [_life()])
	OS.delay_msec(1500)
	_check(_demon().is_empty(), "it does not come back by itself")
	bridge.cast_at_cell(0, hero() + Vector2i(2, 0))
	_check(_until(func(): return _pact()["demon_id"] == 0, 3000) and _near(5), "Bind on a free cell: it stands there again %s" % [_pact()])
	_check(_life() == [41, 72], "that took a tenth of his life, and it holds the rest %s" % [_life()])
	var p := _pact()
	_check(int(p["demon_hp"]) <= int(p["demon_max_hp"]) / 2 + 1 and int(p["demon_hp"]) > 0, "with half of its own %s" % [p])
	OS.delay_msec(800)
	bridge.cast_at_cell(0, hero() + Vector2i(0, 2))
	OS.delay_msec(800)
	_check(_near(5) and _life()[0] >= 41, "while it lives, calling it costs nothing %s" % [_life()])
	dev(MONSTER_LIFE, 0)
	_until(func(): return _pact()["demon_id"] == -1, 3000)
	OS.delay_msec(1500)
	dev(HERO_LIFE, 9)
	bridge.cast_at_cell(0, hero() + Vector2i(2, 0))
	OS.delay_msec(1200)
	# its price is 9: paid, nothing would be left. Less than 9 is a monster's blow, for he stands there without his demon
	_check(_pact()["demon_id"] == -1 and _life()[0] > 0, "with 9 life he cannot pay for it %s" % [_life()])
	dev(HERO_LIFE, 90)


func _card() -> void:
	var card := func() -> String: return bridge.get_spell_info(BIND, SKILL)["detail"]
	_check(card.call().contains("+17"), "the card of Bind has the rule of his weapons with his number: %s" % card.call())
	_check(card.call().contains("20%") and card.call().count("10%") == 2, "what his demons lock and give back")
	_check(card.call().contains("not towards what armor needs") or hungarian(), "and says that armor is not in it")
	bridge.set_spell_book_page(0)
	OS.delay_msec(200)
	var listed: Array = bridge.get_spell_book_entries().filter(func(e): return e["spell_id"] == BIND)
	_check(listed.size() == 1 and listed[0]["detail"] == card.call(), "in his book too")
	dev(HERO_LEVEL, 2)
	for i in 5:
		act(func(): bridge.add_attribute_point(3))
	_check(int(info()["vit_now"]) == 40 and card.call().contains("+20"), "with 40 Vitality it says 20: %s" % card.call())


func _no_golem() -> void:
	_until(func(): return bridge.dev_class_rules() != "", 60000)
	var all: Dictionary = JSON.parse_string(bridge.dev_class_rules())
	var now := func(key: String) -> Array: return Array(all.get(key, [])).map(func(v): return int(v))
	_check(now.call("warlock/golem") == [0, 0, 0, 0, 0], "no Golem for him: spell, scroll, staff, book, staff's spell in the list %s" % [now.call("warlock/golem")])
	_check(now.call("warlock/demon") == [0, 0, 5], "it neither feels his own weapon nor staggers under a blow, a Zombie does %s" % [now.call("warlock/demon")])
	_check(now.call("warlock/prey") == [1, 1, 0, 0], "it goes for what he sees, awake or asleep, not for what is behind a wall %s" % [now.call("warlock/prey")])
	_check(now.call("warlock/hunt") == [1, 0, 1, 1], "it hunts to the edge of his screen and no farther, takes what only it can see, and leaves one nobody can reach for the next %s" % [now.call("warlock/hunt")])
	_check(now.call("sorcerer/golem") == [1, 1, 1, 1, 1], "a Sorcerer has them all %s" % [now.call("sorcerer/golem")])


func _grows() -> void:
	var before: int = _pact()["demon_max_hp"]
	dev(HERO_LEVEL, 2)
	_check(int(_pact()["demon_max_hp"]) > before, "level 2: it has more life at once (%d, %d)" % [before, _pact()["demon_max_hp"]])
	dev(HERO_LEVEL, 15)
	_check(_pact()["demon_stage"] == 0 and _demon().get("type") == SHAPES[0], "level 15: on this level it keeps its shape")
	_check(warp(2) and _until(func(): return _near(4), 1000) and _pact()["demon_stage"] == 1 and _demon()["type"] == SHAPES[1], "on the next it has the second %s" % [_demon().get("type")])
	dev(HERO_LEVEL, 30)
	_check(warp(3) and _until(func(): return _near(4), 1000) and _pact()["demon_stage"] == 2 and _demon()["type"] == SHAPES[2], "level 30: the third %s" % [_demon().get("type")])


## Every monster that was not awake yet: type and cell.
func _lair() -> Array:
	var them := _monsters().filter(func(m): return m["id"] > 3 and steps(_at(m), hero()) > 12).map(func(m): return [m["type"], m["pos_x"], m["pos_y"]])
	them.sort()
	return them


func _tomb() -> bool:
	dev(1, TOMB)
	var ok := _until(func(): return bridge.get_read_gate_state().get("safe", false) and _monsters().any(func(m): return m["type"] == 50), 15000)
	return ok


func _same_lair() -> void:
	_check(save_and_load(), "saved and loaded on level 3")
	_check(warp(4) and _near(4), "level 4 with it")
	var with := _lair()
	_check(_tomb() and _until(func(): return _near(4), 1500), "King Leoric's tomb: it comes along")
	var tomb := _lair()
	_check(save_and_load_old(), "back to the save")
	dev(NO_DEMON, 0)
	_check(warp(4) and _demon().is_empty(), "level 4 without it")
	var without := _lair()
	_check(with.size() > 10 and with == without, "the same monsters in the same places (%d, %d)" % [with.size(), without.size()])
	_check(_tomb() and _demon().is_empty(), "the tomb without it")
	_check(tomb.size() > 5 and tomb == _lair(), "the same again (%d, %d)" % [tomb.size(), _lair().size()])


## Loads the last save without writing a new one.
func save_and_load_old() -> bool:
	var before: int = bridge.get_last_action_seq()
	bridge.dev_load_save_slot(0)
	_until(func(): return bridge.get_last_action_seq() > before, 5000)
	OS.delay_msec(500)
	return _in_game()


func _saved() -> void:
	_check(save_and_load_old() and _until(func(): return _near(5), 1500), "loaded: it is there")
	dev(MONSTER_LIFE, 30)
	OS.delay_msec(300)
	var at := _at(_demon())
	_check(save_and_load() and not _demon().is_empty(), "saved and loaded")
	_check(steps(_at(_demon()), at) <= 4, "about where it was (it roams): %s, %s" % [at, _at(_demon())])
	_check(absi(int(_demon()["hp"]) - 30) <= 6, "with the life it had: %s" % _demon()["hp"])
	_check(_monsters().filter(func(m): return m["type"] in SHAPES).size() == 1, "one, not two")
	dev(MONSTER_LIFE, 0)
	_until(func(): return _pact()["demon_id"] == -1, 3000)
	var free: int = _life()[1]
	_check(save_and_load() and _pact()["demon_id"] == -1 and _life()[1] == free, "dead it stays dead %s" % [_life()])


func _crowd() -> void:
	bridge.bind_spell_hotkey(BIND, SKILL, 0)
	dev(GOD, 0)
	dev(SPAWN, 40000 + ZOMBIE)
	var crowd := _monsters().filter(func(m): return m["type"] == ZOMBIE and steps(_at(m), hero()) <= 12)
	_check(crowd.size() >= 30, "%d Zombies around him" % crowd.size())
	dev(NO_DEMON, 1)
	_check(_until(func(): return _pact()["demon_id"] == -1, 1000), "alive, but not here")
	_check(_until(func(): return _pact()["demon_id"] == 0, 6000), "it finds a place by itself")
	dev(MONSTER_LIFE, 0)
	_until(func(): return _pact()["demon_id"] == -1, 3000)
	OS.delay_msec(1500)
	bridge.cast_at_cell(0, hero() + Vector2i(1, 0))
	var ticks: int = bridge.get_game_tick()
	_check(_until(func(): return bridge.get_game_tick() > ticks + 20, 4000), "the game goes on")
	for m in crowd:
		bridge.dev_debug_command(MONSTER_LIFE, m["id"] * 10000)
	_check(_until(func(): return _near(4), 6000), "they are gone: his demon is beside him %s" % [_demon()])


func _sorcerer() -> void:
	_check(_pact().is_empty() and _demon().is_empty() and _life()[1] == int(info()["max_hp"]), "no demon for him")
	dev(GOD, 0)
	dev(LEARN, GOLEM * 100 + 2)
	bridge.bind_spell_hotkey(GOLEM, SPELL, 0)
	dev(SPAWN, 1000 + ZOMBIE)
	var zombies := func() -> Array: return _monsters().filter(func(m): return m["type"] == ZOMBIE and steps(_at(m), hero()) <= 10)
	_until(func(): return not zombies.call().is_empty(), 2000)
	for z in zombies.call():
		dev(MONSTER_LIFE, z["id"] * 10000 + 60)
	var near: Array = zombies.call()     # the nearest is the new one; others of the level may stand behind a wall, where no Golem can come
	near.sort_custom(func(a, b): return steps(_at(a), hero()) < steps(_at(b), hero()))
	bridge.cast_at_cell(0, _at(near[0]))
	_check(_until(func(): return _demon().get("type") == GOLEM_TYPE, 3000), "his Golem comes (Zombies %s cells away, in the engine's order %s)" % [near.map(func(m): return steps(_at(m), hero())), zombies.call().map(func(m): return steps(_at(m), hero()))])
	_check(_until(func(): return zombies.call().any(func(m): return int(m["hp"]) < 60), 20000), "and fights")
	_check(_demon().get("is_own", false) and not bridge.get_target_monster_summary(0)["has_target"], "the list says it is his; it has no name under the mouse, as before")
	_check(warp(2) and _demon().is_empty(), "it does not come along")
