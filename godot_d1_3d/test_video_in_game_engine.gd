extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 87, Task 13 follow-up: a scene in the middle of a game (Lazarus,
# fprst3.smk). The game starts it inside GameLogic(), which holds the bridge's state lock:
# Godot's own reads must not wait for the end of the video, and the picture must be exported although the game runs.
# Runs on a temp copy of one save and diablo.ini. Needs a _DEBUG core (dev_debug_command 5).
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1, a test-hero clone
const LAZARUS_SCENE := 5
const KEY_ESC := 4194305
const KEY_LEFT_ALT := 4194328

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
		OS.delay_msec(10)
	return cond.call()


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_video_in_game_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join("single_%d.hsv" % SAVE), tmp.path_join("single_%d.hsv" % SAVE))
	DirAccess.copy_absolute(MPQ_DIR.path_join("diablo.ini"), tmp.path_join("diablo.ini"))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")

	var bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	_wait_until(func(): return int(bridge.get_menu_mode()) == 1, 20000)
	bridge.menu_select_single_player()
	_wait_until(func(): return int(bridge.get_menu_mode()) == 2, 5000)
	bridge.launch_hero_game(SAVE, 0, true)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading(), 15000), "the game runs")
	OS.delay_msec(500)

	var labels: bool = bridge.is_item_label_highlight_enabled()
	bridge.send_key_event(KEY_LEFT_ALT, true)
	_check(_wait_until(func(): return bridge.is_item_label_highlight_enabled() != labels, 3000), "Alt held: the item labels switch")

	_check(bridge.dev_debug_command(LAZARUS_SCENE, 0), "the scene is queued")
	_check(_wait_until(bridge.is_video_playing, 5000), "it plays")
	OS.delay_msec(1500)
	var start := Time.get_ticks_msec()
	bridge.get_dungeon_light_grid()
	var ms := Time.get_ticks_msec() - start
	_check(ms < 200, "Godot can read the game meanwhile (%d ms)" % ms)
	_check(bridge.is_video_playing(), "and it still plays")
	var bytes: PackedByteArray = bridge.get_frame_bytes()
	var lit := 0
	for i in range(0, bytes.size() - 4, 4 * 37):
		if bytes[i] > 16 or bytes[i + 1] > 16 or bytes[i + 2] > 16:
			lit += 1
	_check(lit > 500, "its picture is exported (%d lit samples)" % lit)

	bridge.send_key_event(KEY_LEFT_ALT, false)
	bridge.send_key_event(KEY_ESC, true)
	bridge.send_key_event(KEY_ESC, false)
	_check(_wait_until(func(): return not bridge.is_video_playing(), 3000), "Esc skips it")
	var frame := int(bridge.get_frame_id())
	_check(_wait_until(func(): return bridge.is_game_running() and int(bridge.get_frame_id()) > frame + 20, 5000), "and the game goes on")
	# While the picture fades back in, the bridge hands out defaults.
	_check(_wait_until(func(): return bridge.get_read_gate_state().get("safe", false), 5000), "and is readable again")
	_check(bridge.is_item_label_highlight_enabled() == labels, "Alt let go during the scene: the item labels are back as they were")

	bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("video in game: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
