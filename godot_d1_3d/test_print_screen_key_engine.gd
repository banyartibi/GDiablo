extends SceneTree

# Engine-driven (run_tests.sh --all). The PrintScreen key belongs to the desktop. The engine's own screenshot (a red
# flash, a 0.3 s stop and a .pcx in the save folder) is off since 2026-12-22, also for a diablo.ini that still says
# Screenshot=PRINT. Runs on a temp copy of one save and diablo.ini.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1, a test-hero clone
const KEY_PRINT_SCREEN := 4194314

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
	var tmp := OS.get_cache_dir().path_join("d1de_print_screen_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join("single_%d.hsv" % SAVE), tmp.path_join("single_%d.hsv" % SAVE))
	# The saved binding of every player who started the game before the change.
	var ini := ConfigFileText.with_line(FileAccess.get_file_as_string(MPQ_DIR.path_join("diablo.ini")), "[Keymapping]", "Screenshot=PRINT")
	FileAccess.open(tmp.path_join("diablo.ini"), FileAccess.WRITE).store_string(ini)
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

	bridge.send_key_event(KEY_PRINT_SCREEN, true)
	bridge.send_key_event(KEY_PRINT_SCREEN, false)
	var frame := int(bridge.get_frame_id())
	_check(_wait_until(func(): return int(bridge.get_frame_id()) > frame + 40, 10000), "the game goes on")
	var pictures := Array(DirAccess.get_files_at(tmp)).filter(func(f): return f.ends_with(".pcx"))
	_check(pictures.is_empty(), "PrintScreen leaves no picture in the save folder %s" % [pictures])

	bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("print screen key: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)


class ConfigFileText:
	## `text` with `line` in place of the section's line for the same key, or as its first line.
	static func with_line(text: String, section: String, line: String) -> String:
		var key := line.get_slice("=", 0) + "="
		var out := PackedStringArray()
		var inside := false
		for l in text.split("\n"):
			if l.begins_with("["):
				inside = l.strip_edges() == section
				out.append(l)
				if inside:
					out.append(line)
			elif not (inside and l.begins_with(key)):
				out.append(l)
		return "\n".join(out)
