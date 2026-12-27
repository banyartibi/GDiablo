extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88, the first try on the phone (2026-12-23): Godot's menu is on the
# screen before the engine waits in its own main menu. SINGLE PLAYER pressed in that time was thrown away, the engine
# stayed in the main menu, the hero list was empty and CREATE said "Failed to create the hero."
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const MAIN_MENU := 1
const HERO_SELECT := 2

var _fails := 0
var bridge


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_for_mode(mode: int, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if bridge.get_menu_mode() == mode:
			return true
		OS.delay_msec(5)
	return false


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_early_press_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_SKIP_INTRO", "0")
	# no videos, but the start is the player's: Splash=1 is the engine's title screen alone
	var ini := FileAccess.open(tmp.path_join("diablo.ini"), FileAccess.WRITE)
	ini.store_string("[GameMode]\nGame=1\n\n[StartUp]\nDiablo Intro=0\nHellfire Intro=0\nSplash=1\n")
	ini.close()

	bridge = ClassDB.instantiate("DiabloBridge")
	bridge.init_engine(MPQ_DIR)
	var start := Time.get_ticks_msec()
	bridge.menu_select_single_player()   # as early as a player can
	_check(_wait_for_mode(HERO_SELECT, 5000), "a press before the engine's menu is up still opens the hero list (%d ms)" % (Time.get_ticks_msec() - start))
	_check(bridge.create_hero("Fruher", 0), "a hero can be made then")
	_check(FileAccess.file_exists(tmp.path_join("single_0.hsv")), "and is saved")

	# a second tap on the button must not bring him back into the hero list after BACK
	bridge.menu_select_single_player()
	bridge.cancel_hero_select()
	_check(_wait_for_mode(MAIN_MENU, 2000), "BACK leads to the main menu")
	OS.delay_msec(400)
	_check(bridge.get_menu_mode() == MAIN_MENU, "and stays there, after a double tap too (mode %d)" % bridge.get_menu_mode())
	bridge.menu_select_single_player()
	_check(_wait_for_mode(HERO_SELECT, 2000), "the button works again after that")

	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("RESULT: %s" % ("ok" if _fails == 0 else "%d failed" % _fails))
	bridge.menu_exit_game()
	quit(0 if _fails == 0 else 1)
