extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88, stage 2: the touch controls' main button in Town, where nobody is
# struck: it talks to who stands beside the hero and does nothing in an empty street. Runs on a temp copy of one test hero.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1; a new game of an old hero starts in Town
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2

var _fails := 0
var bridge


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(5)
	return cond.call()


func _hero() -> Vector2i:
	return bridge.get_player_tile_pos()


func _far(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _kind() -> String:
	return bridge.get_touch_target()["kind"]


func _walk_beside(cell: Vector2i, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end and _far(_hero(), cell) > 1:
		var step := (_hero() - cell).sign()
		bridge.walk_to_tile(cell.x + step.x, cell.y + step.y)
		_wait_until(func(): return _far(_hero(), cell) <= 1, 700)
	OS.delay_msec(300)
	return _far(_hero(), cell) <= 1


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_touch_town_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	for f in ["single_%d.hsv" % SAVE, "diablo.ini"]:
		DirAccess.copy_absolute(MPQ_DIR.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	for m in ["set_touch_controls", "touch_main", "get_touch_target", "cast_at_nearest", "cast_at_cell", "talk_to_towner", "get_map_level", "get_map_state"]:
		_check(bridge.has_method(m), "the bridge has %s" % m)
	if _fails == 0:
		_run()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	quit(1 if _fails > 0 else 0)


func _run() -> void:
	bridge.init_engine(MPQ_DIR)
	_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 20000)
	bridge.menu_select_single_player()
	_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000)
	bridge.launch_hero_game(SAVE, 0, false)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading(), 15000), "the game runs")
	bridge.set_touch_controls(true)
	OS.delay_msec(500)
	_check(bridge.get_current_level() == 0, "in Town")
	var people: Array = bridge.get_active_monsters_data()
	people.sort_custom(func(a, b): return _far(_hero(), Vector2i(a["pos_x"], a["pos_y"])) < _far(_hero(), Vector2i(b["pos_x"], b["pos_y"])))
	print("    hero ", _hero(), " nearest ", people.slice(0, 3).map(func(p): return [p["id"], p["name"], p["pos_x"], p["pos_y"]]))
	if _kind() == "none":
		_test_nothing()
	var who: Dictionary = people[0]
	_check(_walk_beside(Vector2i(who["pos_x"], who["pos_y"]), 12000), "beside %s" % who["name"])
	_check(_wait_until(func(): return _kind() == "talk", 1500), "the button talks (%s)" % _kind())
	bridge.touch_main(true)
	bridge.touch_main(false)
	_check(_wait_until(bridge.is_modal_active, 3000), "and a talk opens")
	if _kind() == "talk":
		bridge.touch_main(true)
		bridge.touch_main(false)
	_check(bridge.get_map_level()["words"].size() == 2 and not bridge.get_map_state().is_empty(), "the small map works in Town")
	bridge.quit_engine()


func _test_nothing() -> void:
	bridge.touch_main(true)
	var acts := {}
	for i in 30:
		acts[bridge.get_player_continuous_pos()["action"]] = true
		OS.delay_msec(20)
	bridge.touch_main(false)
	_check(acts.keys() == ["STAND"], "with nobody near nothing happens (%s)" % str(acts.keys()))
