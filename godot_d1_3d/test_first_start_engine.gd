extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88, stage 4, task 6: the phone's first start as a dry run on the PC. The app's
# folder is empty; the game asks, the real DIABDAT.MPQ is chosen, and the same run of the app goes on to the main menu.
# needs-local: godot_d1_3d/bin
# needs-local: godot_d1_3d/core_assets.zip

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")

var _fails := 0
var _phone := ""


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _init() -> void:
	# before the first autoload, phone_setup.gd
	_phone = OS.get_cache_dir().path_join("d1de_phone_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_phone)
	OS.set_environment("D1DE_PHONE_DIR", _phone)
	OS.set_environment("D1DE_TOUCH", "1")
	OS.set_environment("D1DE_SKIP_INTRO", "1")
	OS.set_environment("D1DE_LAST_RUN", "1")      # item 104: as if the run before this one had crashed
	FileAccess.open(_phone.path_join("running.txt"), FileAccess.WRITE).store_string("x")


func _initialize() -> void:
	_run.call_deferred()


func _until(what: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not what.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _asks(page := "touch_first_start.gd") -> Control:
	for n in root.find_children("*", "Control", true, false):
		if n.get_script() != null and n.get_script().resource_path.ends_with(page):
			return n
	return null


func _run() -> void:
	change_scene_to_file("res://scenes/main_3d.tscn")
	await _until(func(): return _asks("touch_crash_note.gd") != null, 10.0)
	var note := _asks("touch_crash_note.gd")
	_check(note != null and current_scene.diablo_bridge == null, "after a crash the start tells of it first")
	if note != null:
		note.try_picture.pressed.emit()
		await _until(func(): return _asks("touch_picture_test.gd") != null, 10.0)
		var test := _asks("touch_picture_test.gd")
		_check(test != null and current_scene.diablo_bridge == null, "its third button draws the Town's parts one at a time")
		if test != null:
			await _until(func(): return test.test.result("box") == "fine", 10.0)
			_check(test.test.result("box") == "fine", "the first part is drawn")
			test.go_on.pressed.emit()
	await _until(func(): return _asks() != null, 10.0)
	var asks := _asks()
	_check(asks != null and current_scene.diablo_bridge == null, "an empty phone: the game asks, the engine waits")
	if asks != null:
		var start := Time.get_ticks_msec()
		asks.picked(true, PackedStringArray([MPQ_DIR.path_join("DIABDAT.MPQ")]), 0)
		_check(await _until(func(): return not asks.import.busy() and asks.play.enabled, 40.0), "the real file is in its place after %.1f s: %s" % [(Time.get_ticks_msec() - start) / 1000.0, asks.message])
		asks.play.pressed.emit()
		_check(await _until(func(): return current_scene != null and current_scene.diablo_bridge != null and int(current_scene.diablo_bridge.get_menu_mode()) == 1, 30.0), "Play: the engine starts and comes to its menu")
		var game = current_scene
		_check(_asks() == null and not game.diablo_bridge.is_hellfire(), "as plain Diablo, and it asks no more")
		_check(await _until(func(): return game.main_menu_instance != null and game.touch_hud.menus.main.is_visible_in_tree(), 10.0), "with the phone's menu")
		game.diablo_bridge.menu_select_single_player()
		await _until(func(): return int(game.diablo_bridge.get_menu_mode()) == 2, 5.0)
		_check(game.diablo_bridge.create_hero("Aidan", 0) and FileAccess.file_exists(_phone.path_join("saves/single_0.sv")), "heroes are saved in the phone's folder")
		game.diablo_bridge.quit_engine()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	_remove(_phone)
	quit(1 if _fails > 0 else 0)


func _remove(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		_remove(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
