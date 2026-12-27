extends SceneTree

# Engine-driven (run_tests.sh --all). A fatal error in the middle of a game: Save Game when the save file cannot be
# written. The engine reports it and ends its thread while it holds the bridge's state lock (ActivateModalItem). The
# lock must not stay with the dead thread: Godot's next read would stand still, and the window with the message too.
# Runs on a temp copy of one save and diablo.ini.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1, a test-hero clone
const KEY_ESC := 4194305
const PAUSE_MENU := 1
const SAVE_GAME := 0 # the first line of the single player game menu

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


func _writable(file: String, yes: bool) -> void:
	if OS.has_feature("windows"):
		FileAccess.set_read_only_attribute(file, not yes)
	else:
		FileAccess.set_unix_permissions(file, FileAccess.UNIX_READ_OWNER | (FileAccess.UNIX_WRITE_OWNER if yes else 0))


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_fatal_in_game_%d" % OS.get_process_id())
	var save := tmp.path_join("single_%d.hsv" % SAVE)
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join("single_%d.hsv" % SAVE), save)
	DirAccess.copy_absolute(MPQ_DIR.path_join("diablo.ini"), tmp.path_join("diablo.ini"))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)

	var bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	_wait_until(func(): return int(bridge.get_menu_mode()) == 1, 20000)
	bridge.menu_select_single_player()
	_wait_until(func(): return int(bridge.get_menu_mode()) == 2, 5000)
	bridge.launch_hero_game(SAVE, 0, true)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading(), 15000), "the game runs")
	OS.delay_msec(500)
	bridge.send_key_event(KEY_ESC, true)
	bridge.send_key_event(KEY_ESC, false)
	_check(_wait_until(func(): return int(bridge.get_modal_type()) == PAUSE_MENU, 5000), "the game menu is open")

	_writable(save, false)
	bridge.activate_modal_item(SAVE_GAME)
	_check(_wait_until(bridge.is_quit_requested, 10000), "the engine gives up")
	var text: String = bridge.take_fatal_error()
	print("message: " + text.replace("\n", " | "))
	_check(text.contains("single_%d.hsv" % SAVE), "the message names the save file")

	# In a thread, so that a read that never comes back fails this test instead of hanging it.
	var reader := Thread.new()
	reader.start(func(): bridge.get_quests_info())
	var alive := _wait_until(func(): return not reader.is_alive(), 3000)
	_check(alive, "Godot can still read the bridge")
	_writable(save, true)
	if alive:
		reader.wait_to_finish()
		_check(not bridge.is_game_running(), "no game is running any more")
		bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("fatal error in game: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	if not alive:
		OS.kill(OS.get_process_id()) # the stuck thread would keep this process alive
	quit(1 if _fails > 0 else 0)
