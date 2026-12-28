extends "res://warlock_binding.gd"

# Engine-driven (run_tests.sh --all). Plan item 105: the soak of Rule #6 for the Warlock. The whole game without a picture,
# with the panels open, through Town, Cathedral, Catacombs, Caves, Hell, Hive, Crypt and back, saved and loaded in between,
# with two bound demons on every level but Town.
# needs-local: godot_d1_3d/bin

const LEVELS := [1, 0, 5, 9, 13, 17, 21, 0, 2]

var game


func _initialize() -> void:
	folder = new_folder()
	for e in [["D1DE_SAVE_DIR", folder], ["D1DE_CONFIG_DIR", folder], ["D1DE_SKIP_INTRO", "1"], ["D1DE_DEV_WARP", "1"]]:
		OS.set_environment(e[0], e[1])
	root.size = Vector2i(1920, 1080)
	game = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(game)
	_play()


func _wait(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _frames(seconds: float) -> void:
	await create_timer(seconds).timeout


func _there(level: int) -> bool:
	return await _wait(func(): return bridge.is_game_running() and not bridge.is_level_loading() and bridge.get_current_level() == level and bridge.get_read_gate_state().get("safe", false), 20.0)


func _bind_two() -> bool:
	for n in 40:
		if bridge.is_qtext_active():     # the Hive and the Crypt greet him with a page of the story, after a while
			bridge.dismiss_qtext()
			await _wait(func(): return not bridge.is_qtext_active(), 2.0)
		if pact()["bound"].size() == 2:
			return true
		var free := monsters().filter(func(m): return m["type"] == FLESH_CLAN and not m["is_own"] and away(m) < 6)
		if free.is_empty():
			bridge.dev_debug_command(SPAWN_TYPE, FLESH_CLAN + WEAK)
			await _frames(0.1)          # weak from the start: a blow already on its way would kill it
		else:
			bridge.dev_debug_command(MONSTER_LIFE, free[0]["id"] * 10000 + 3)
			bridge.cast_at_cell(0, at(free[0]))
			await _frames(0.6)
	return pact()["bound"].size() == 2


func _play() -> void:
	await _wait(func(): return game.diablo_bridge != null and int(game.diablo_bridge.get_menu_mode()) == MENU_MAIN, 30.0)
	bridge = game.diablo_bridge
	bridge.menu_select_single_player()
	await _wait(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5.0)
	_check(bridge.create_hero(HERO, WARLOCK), "he is made")
	await _wait(func(): return not bridge.get_hero_list().is_empty(), 5.0)
	var slot := int(bridge.get_hero_list()[0]["save_num"])
	bridge.launch_hero_game(slot, 0, false)
	_check(await _there(0), "in Town")
	bridge.dev_debug_command(GOD, 0)
	bridge.dev_debug_command(HERO_LEVEL, 15)
	bridge.bind_spell_hotkey(BIND, SKILL, 0)
	for i in LEVELS.size():
		var level: int = LEVELS[i]
		bridge.dev_warp_to_level(level)
		var there := await _there(level)
		_check(there, "level %d" % level)
		if not there:
			break
		var panels: Array = [[1, 1], [2, 2], [3, 1]][i % 3]
		game.hud.panels.show_both(panels[0], panels[1])
		await _frames(1.0)
		_check(int(info().get("class", -1)) == WARLOCK and int(info()["max_hp"]) > 0, "level %d: he stands there with the panels open" % level)
		game.hud.panels.close_all()
		_check(pact()["bound"].is_empty(), "level %d: nobody came along but his own" % level)
		if level > 0:
			_check(await _bind_two(), "level %d: two are bound %s; he said \"%s\", life %d, %s; near: %s" % [level, pact()["bound"], message(), int(info()["hp"]), bridge.get_player_continuous_pos().get("action"),
				monsters().filter(func(m): return away(m) < 6).map(func(m): return [m["id"], m["type"], m["hp"], at(m) - hero(), m["is_own"]])])
		if level in [5, 21]:
			for m in monsters().filter(func(m): return m["id"] in pact()["bound"]):
				bridge.dev_debug_command(MONSTER_LIFE, m["id"] * 10000 + 500)     # binding heals nobody: with three points one blow of the level's own ends it
			await _frames(0.2)
			_check(pact()["bound"].size() == 2 and pact()["bound"].all(func(id): return hp(id) > 100), "level %d: both are well before he saves %s" % [level, pact()["bound"].map(func(id): return hp(id))])
			_check(save(), "level %d: saved" % level)
			bridge.dev_load_save_slot(slot)
			await _frames(0.5)
			var back := await _there(level)
			_check(back and pact()["bound"].size() == 2, "level %d: loaded, with both: there %s, menu %d, level %d, pact %s, he said \"%s\"" % [level, back, int(bridge.get_menu_mode()), int(bridge.get_current_level()) if bridge.has_method("get_current_level") else -1, pact(), message()])
	game.queue_free()
	await process_frame
	remove_folder(folder)
	bridge = null
	finish()
