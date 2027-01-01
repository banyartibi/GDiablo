extends SceneTree

# Rule #6 soak of the Warlock (plan item 105) with the picture on: a new hero goes from Town through the Cathedral, the Catacombs
# and the Caves to Hell and back, on each level with bound demons, his spells, character sheet and bag open and both looks; then
# he is saved and loaded in the fight. Run through scripts/soak_warlock.sh. Prints [SOAK] lines; a FAIL line means it failed.

const WARLOCK := 6
const GOAT := 34
const BIND := 52
const SPELLS := [53, 54, 16, 55, 56, 17] # Arrow, Drain, Serpents, Fury, Trade, Ritual
const FILL := 17
const HERO_LEVEL := 19
const LEARN := 24
const SPAWN_TYPE := 27

var game
var bridge
var view
var _fails := 0
var _bound_key := false


func _initialize() -> void:
	game = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(game)
	_run()


func _ok(ok: bool, what: String) -> void:
	print("[SOAK] %s %s" % ["PASS" if ok else "FAIL", what])
	_fails += 0 if ok else 1


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _here(level: int) -> bool:
	return bridge.is_game_running() and bridge.get_current_level() == level and not bridge.is_level_loading()


func _run() -> void:
	await process_frame
	bridge = game.diablo_bridge
	await _until(func(): return int(bridge.get_menu_mode()) == 1, 30.0)
	bridge.menu_select_single_player()
	await _until(func(): return int(bridge.get_menu_mode()) == 2, 10.0)
	bridge.create_hero("Soak", WARLOCK)
	var his := func() -> Array: return bridge.get_hero_list().filter(func(h): return h["name"] == "Soak")
	await _until(func(): return not his.call().is_empty(), 10.0)
	bridge.launch_hero_game(int(his.call()[0]["save_num"]), 0, false)
	_ok(await _until(func(): return _here(0), 40.0), "In Town")
	view = game.native_25d_instance
	await _wait(2.0)
	bridge.dev_debug_command(HERO_LEVEL, 50)
	for spell in SPELLS:
		bridge.dev_debug_command(LEARN, spell * 100 + 5)
	var orphans := []               # what a level keeps ready (the Cathedral some 300) goes with it: measured 267, 250, 23, 4, 4, 297
	for level in [1, 5, 9, 13, 15, 1]:
		await _level(level)
		orphans.append(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
	_ok(orphans.slice(1, -1).min() <= 50, "nodes without a parent after each level: %s" % [orphans])
	await _save_and_load()
	bridge.dev_warp_to_level(0)
	_ok(await _until(func(): return _here(0), 30.0), "back in Town")
	await _wait(1.0)
	_ok(bridge.get_pact_state()["bound"].is_empty() and int(bridge.get_player_held_life()) == int(bridge.get_pact_state()["held_life"]), "no bound one came along: %s" % bridge.get_pact_state())
	print("[SOAK] done, %d failed" % _fails)
	quit(1 if _fails > 0 else 0)


func _bind(want: int) -> void:
	if not _bound_key:              # a second time would take it off again
		_bound_key = true
		bridge.bind_spell_hotkey(BIND, 0, 0)
	for n in 30:
		var bound: Array = bridge.get_pact_state()["bound"]
		if bound.size() >= want:
			break
		bridge.dev_debug_command(FILL, 0)
		var goats: Array = bridge.get_active_monsters_data().filter(func(m): return m["is_alive"] and int(m["type"]) == GOAT and not bound.has(m["id"]))
		# levels 4 to 6 have goats of their own, first in the list and behind some wall far away (2026-12-27: 30 casts at one): only a near one counts
		var him: Vector2 = Vector2(bridge.get_player_tile_pos())
		var far := func(m: Dictionary) -> float: return him.distance_to(Vector2(m["pos_x"], m["pos_y"]))
		goats.sort_custom(func(a, b): return far.call(a) < far.call(b))
		if n == 0 and not goats.is_empty():
			print("[SOAK] the level has %d goats of its own, the nearest %.0f cells away" % [goats.size(), far.call(goats[0])])
		if goats.is_empty() or far.call(goats[0]) > 8.0:
			bridge.dev_debug_command(SPAWN_TYPE, GOAT + 1000 + 1000000)
		else:
			bridge.cast_at_cell(0, Vector2i(roundi(goats[0]["pos_x"]), roundi(goats[0]["pos_y"])))
		await _wait(0.5)


func _level(level: int) -> void:
	bridge.dev_warp_to_level(level)
	if not await _until(func(): return _here(level), 30.0):
		return _ok(false, "level %d" % level)
	await _wait(1.0)
	await _bind(2)
	var bound: int = bridge.get_pact_state()["bound"].size()
	bridge.set_ui_panels(1, 1)
	bridge.dev_debug_command(SPAWN_TYPE, GOAT + 6000)
	var seen := {}
	for i in SPELLS.size() * 2:
		if i == SPELLS.size():
			_picture(level, "definitive")
			view.set_art_style(view.ArtStyle.LEGACY)
		bridge.dev_debug_command(FILL, 0)
		bridge.bind_spell_hotkey(SPELLS[i % SPELLS.size()], 1, 1)
		await _wait(0.1)
		bridge.cast_at_nearest(1)
		var end := Time.get_ticks_msec() + 700
		while Time.get_ticks_msec() < end:
			for m in bridge.get_active_missiles():
				if int(m.get("pact", 0)) > 0 or int(m["type"]) == 14:
					seen[int(m["pact"])] = true
			await process_frame
	_picture(level, "legacy")
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	bridge.set_ui_panels(0, 0)
	await _wait(0.5)
	var state: Dictionary = bridge.get_pact_state()
	_ok(bound >= 1 and seen.size() >= 4 and int(bridge.get_player_hp()) > 0, "level %d: %d bound, looks of his spells seen %s, he lives (%d), %d nodes" % [level, bound, seen.keys(),
		bridge.get_player_hp(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	_ok(int(state["held_life"]) == int(bridge.get_player_held_life()), "level %d: locked life %d for %s" % [level, state["held_life"], state["bound"]])


## With SOAK_PICTURES=<folder>: the screen as it is.
func _picture(level: int, look: String) -> void:
	var folder := OS.get_environment("SOAK_PICTURES")
	if folder != "":
		root.get_texture().get_image().save_png(folder.path_join("%d_%s.png" % [level, look]))


func _save_and_load() -> void:
	await _bind(2)
	var before: Dictionary = bridge.get_pact_state()
	var seq: int = bridge.save_on_leave()
	_ok(await _until(func(): return int(bridge.get_leave_save()["seq"]) >= seq, 5.0) and bridge.get_leave_save()["answer"] == "saved", "saved in the fight")
	bridge.dev_load_save_slot(int(bridge.get_hero_list().filter(func(h): return h["name"] == "Soak")[0]["save_num"]))
	await _wait(1.0)
	_ok(await _until(func(): return _here(1), 30.0), "loaded")
	await _wait(0.3)
	var after: Dictionary = bridge.get_pact_state()
	_ok(after["bound"].all(func(id): return before["bound"].has(id)) and not after["bound"].is_empty(), "the same are his: %s, then %s" % [before["bound"], after["bound"]])
