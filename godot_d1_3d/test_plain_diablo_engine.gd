extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88, stage 4, task 6: only DIABDAT.MPQ is there - plain Diablo from the menu
# to the first level, and nothing asks for Hellfire's files. D1DE_TEST_PART=1 adds one of Hellfire's four: still Diablo.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const Archive = preload("res://scripts/platform/game_archive.gd")
const GamePaths = preload("res://scripts/platform/game_paths.gd")
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2
const GOD := 4

var _fails := 0
var bridge
var complaint := ""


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


func _complaint() -> String:
	complaint += bridge.take_fatal_error()
	return complaint


func _init() -> void:
	if OS.get_environment("D1DE_TEST_PART") == "":
		print("-- the real files")
		for n in GamePaths.GAME_FILES:
			var f := FileAccess.open(MPQ_DIR.path_join(n), FileAccess.READ)
			var start := Time.get_ticks_msec()
			_check(Archive.problem(f) == "" and Archive.kind(f) == n, "%s is known by its content (%d ms)" % [n, Time.get_ticks_msec() - start])
		# the engine starts once in a process, so the second case has its own
		OS.set_environment("D1DE_TEST_PART", "1")
		var pid := OS.create_process(OS.get_executable_path(), ["--headless"] + ([] if OS.has_feature("template") else ["--path", ProjectSettings.globalize_path("res://")]) + ["--log-file", OS.get_cache_dir().path_join("d1de_plain_part.log"), "--script", "test_plain_diablo_engine.gd"])
		OS.set_environment("D1DE_TEST_PART", "")
		_run(false)
		_wait_until(func(): return not OS.is_process_running(pid), 40000)
		_check(not OS.is_process_running(pid) and OS.get_process_exit_code(pid) == 0, "the same with one of Hellfire's four files (exit code %d)" % OS.get_process_exit_code(pid))
	else:
		_run(true)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _run(part: bool) -> void:
	print("-- plain Diablo%s" % (", one Hellfire file" if part else ""))
	var tmp := OS.get_cache_dir().path_join("d1de_plain_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	var dir := DirAccess.open(tmp)
	dir.create_link(MPQ_DIR.path_join("DIABDAT.MPQ"), tmp.path_join("DIABDAT.MPQ"))
	if part:
		dir.create_link(MPQ_DIR.path_join("hellfire.mpq"), tmp.path_join("hellfire.mpq"))
	DirAccess.copy_absolute(MPQ_DIR.path_join("diablo.ini"), tmp.path_join("diablo.ini"))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(tmp)
	_check(_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 20000), "the menu comes: %s" % _complaint())
	_check(not bridge.is_hellfire() and range(6).filter(func(c): return bridge.is_class_allowed(c)) == [0, 1, 2], "Diablo with its three classes")
	bridge.menu_select_single_player()
	_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000)
	_check(bridge.create_hero("Aidan", 0), "a new warrior")
	_check(_wait_until(func(): return bridge.get_hero_list().any(func(h): return h["name"] == "Aidan"), 5000), "he is in the list")
	bridge.launch_hero_game(0, 0, false)
	var runs := _wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading() and bridge.get_read_gate_state().get("safe", false), 15000)
	_check(runs, "the game runs: %s" % _complaint())
	if not runs:
		return
	OS.delay_msec(300)
	_check(bridge.get_current_level() == 0, "in Town")
	bridge.dev_debug_command(GOD, 0)
	for level in [1, 5, 9, 13]:
		bridge.dev_warp_to_level(level)
		_check(_wait_until(func(): return bridge.get_current_level() == level and bridge.get_read_gate_state().get("safe", false), 12000), "level %d: %s" % [level, _complaint()])
		OS.delay_msec(150)
	var seq: int = bridge.save_on_leave()
	_wait_until(func(): return int(bridge.get_leave_save()["seq"]) >= seq, 2000)
	_check(bridge.get_leave_save()["answer"] == "saved" and FileAccess.file_exists(tmp.path_join("single_0.sv")), "leaving saves Diablo's kind of file")
	_check(_complaint() == "", "no complaint")
	bridge.quit_engine()
	for d in [tmp.path_join("before_leave"), tmp]:
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))
		DirAccess.remove_absolute(d)
