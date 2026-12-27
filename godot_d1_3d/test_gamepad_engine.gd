extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 87, Task 14: the engine's own gamepad play, fed with the bridge's
# input messages 6-9 instead of SDL's devices. Default pad bindings (diablo.cpp), save 50 (a test-hero clone).
# Runs on a temp copy of the save and a diablo.ini without the player's own bindings.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1

const PAD_BUTTON := 6
const PAD_AXIS := 7
const PAD_ADDED := 8
const PAD_REMOVED := 9
const LEFT_X := 0
const LEFT_Y := 1
const TRIGGER_RIGHT := 5
const DPAD_UP := 11
const PAD := 2
const LAYOUT_XBOX := 1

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
		OS.delay_msec(10)
	return cond.call()


func _stick(x: int, y: int) -> void:
	bridge.send_input(PAD_AXIS, LEFT_X, 0, PAD, x)
	bridge.send_input(PAD_AXIS, LEFT_Y, 0, PAD, y)


func _pull_trigger() -> void:
	bridge.send_input(PAD_AXIS, TRIGGER_RIGHT, 0, PAD, 32767)
	OS.delay_msec(100)
	bridge.send_input(PAD_AXIS, TRIGGER_RIGHT, 0, PAD, 0)


# True when `start` made the hero change tile.
func _walks(start: Callable, stop: Callable, max_ms: int) -> bool:
	var from: Vector2i = bridge.get_player_tile_pos()
	start.call()
	var moved := _wait_until(func(): return bridge.get_player_tile_pos() != from, max_ms)
	stop.call()
	return moved


func _stays_put() -> bool:
	OS.delay_msec(900) # the step in progress ends
	var at: Vector2i = bridge.get_player_tile_pos()
	OS.delay_msec(700)
	return bridge.get_player_tile_pos() == at


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_gamepad_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join("single_%d.hsv" % SAVE), tmp.path_join("single_%d.hsv" % SAVE))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)

	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	_wait_until(func(): return int(bridge.get_menu_mode()) == 1, 20000)
	bridge.menu_select_single_player()
	_wait_until(func(): return int(bridge.get_menu_mode()) == 2, 5000)
	bridge.launch_hero_game(SAVE, 0, true)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading(), 15000), "the game runs")
	OS.delay_msec(500)

	bridge.send_input(PAD_ADDED, LAYOUT_XBOX, 0, PAD, 0)
	var walked := false
	for dir in [Vector2i(0, 32767), Vector2i(32767, 0), Vector2i(0, -32768), Vector2i(-32768, 0)]:
		if _walks(_stick.bind(dir.x, dir.y), _stick.bind(0, 0), 1500):
			walked = true
			break
	_check(walked, "the left stick walks the hero")
	_check(_stays_put(), "a centred stick stops him")

	walked = false
	for button in range(DPAD_UP, DPAD_UP + 4):
		if _walks(func(): bridge.send_input(PAD_BUTTON, button, 1, PAD, 0),
				func(): bridge.send_input(PAD_BUTTON, button, 0, PAD, 0), 1500):
			walked = true
			break
	_check(walked, "the d-pad walks the hero")
	_check(_stays_put(), "a released d-pad stops him")

	_check(not bridge.is_inventory_open(), "the inventory is closed")
	_pull_trigger()
	_check(_wait_until(bridge.is_inventory_open, 2000), "the right trigger opens it")
	_pull_trigger()
	_check(_wait_until(func(): return not bridge.is_inventory_open(), 2000), "and closes it")

	bridge.send_input(PAD_REMOVED, 0, 0, PAD, 0)
	_check(not _walks(_stick.bind(0, 32767), _stick.bind(0, 0), 1000), "a removed pad does nothing")

	bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("gamepad: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
