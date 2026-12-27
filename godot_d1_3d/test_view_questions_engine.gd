extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88: what the game view asks the engine every frame has to be cheap on a
# phone. get_game_tick() says whether anything can have changed since the last frame, and get_active_monsters_data()
# takes the part of the 2D world on the screen. Runs on a temp copy of one test hero.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 51 # BitiAutoTest_2: Cathedral, level 2
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(20)
	return cond.call()


# where the game view puts a monster's feet
func _feet(m: Dictionary) -> Vector2:
	return Vector2((m["pos_x"] - m["pos_y"]) * 32.0, (m["pos_x"] + m["pos_y"]) * 16.0 + 20.0)


func _ids(list: Array) -> Array:
	var out := list.map(func(m: Dictionary) -> int: return m["id"])
	out.sort()
	return out


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_view_questions_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	for f in ["single_%d.hsv" % SAVE, "diablo.ini"]:
		DirAccess.copy_absolute(MPQ_DIR.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	var bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	_check(bridge.has_method("get_game_tick"), "the bridge counts the engine's steps")
	if _fails == 0:
		_run(bridge)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	quit(1 if _fails > 0 else 0)


# Two seconds of frames that read for a while, say so and leave the engine alone for the rest. A step locks what the frame
# reads, so it belongs in the rest.
func _frames(bridge: Object, reads_ms: int, rest_ms: int, what: String, room := true) -> void:
	var from := int(bridge.get_game_tick())
	var end := Time.get_ticks_msec() + 2000
	var disturbed := 0
	while Time.get_ticks_msec() < end:
		var at := int(bridge.get_game_tick())
		OS.delay_msec(reads_ms)
		disturbed += int(bridge.get_game_tick()) - at
		bridge.frame_read()
		OS.delay_msec(rest_ms)
	var steps := int(bridge.get_game_tick()) - from
	_check(steps >= 35 and steps <= 45, "%s: 20 steps a second (%d in two)" % [what, steps])
	if room:                             # a frame longer than a step cannot keep them all out
		_check(disturbed <= 2, "%s: none while the frame reads (%d of %d)" % [what, disturbed, steps])


func _run(bridge: Object) -> void:
	bridge.init_engine(MPQ_DIR)
	_check(_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 20000), "main menu reached")
	_check(bridge.get_game_tick() == 0, "no step before a game runs")
	bridge.menu_select_single_player()
	_check(_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000), "hero select reached")
	bridge.launch_hero_game(SAVE, 0, true)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading(), 15000), "the game runs")
	OS.delay_msec(500)
	var from := int(bridge.get_game_tick())
	OS.delay_msec(2000)
	var steps := int(bridge.get_game_tick()) - from
	_check(steps >= 35 and steps <= 45, "20 steps a second (%d in two)" % steps)

	_frames(bridge, 8, 8, "at 60 frames a second")
	_frames(bridge, 20, 13, "at 30")
	_frames(bridge, 30, 53, "at 12", false)

	var all: Array = bridge.get_active_monsters_data()
	_check(all.size() > 20, "the level has monsters (%d)" % all.size())
	var pos: Dictionary = bridge.get_player_continuous_pos()
	var here := Rect2((pos["pos_x"] - pos["pos_y"]) * 32.0 - 700.0, (pos["pos_x"] + pos["pos_y"]) * 16.0 - 400.0, 1400.0, 800.0)
	var near: Array = bridge.get_active_monsters_data(here)
	var want := _ids(all.filter(func(m: Dictionary) -> bool: return here.grow(-60.0).has_point(_feet(m))))
	_check(want.all(func(id: int) -> bool: return _ids(near).has(id)), "every monster in the rectangle is told (%d of %d)" % [near.size(), all.size()])
	_check(near.all(func(m: Dictionary) -> bool: return here.has_point(_feet(m))), "and none outside it")
	_check(near.size() < all.size(), "fewer than all")
	_check(bridge.get_active_monsters_data(Rect2(-90000, 0, 10, 10)).is_empty(), "none in an empty corner")
	bridge.quit_engine()
