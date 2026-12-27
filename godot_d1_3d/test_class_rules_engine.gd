extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 105, the Warlock: the six old classes keep their numbers, their start
# items, their drops and the monsters of their levels. The engine writes them down (engine/dev_class_rules.cpp) and
# this suite compares them with tools/class_rules_baseline.json, written by the code before the Warlock.
#   D1DE_WRITE_CLASS_RULES=<file> writes the answer there instead of comparing (only for a wanted change).
# Needs a _DEBUG core. Runs on a temp copy of one save and diablo.ini.
# needs-local: godot_d1_3d/bin

## An export has no project folder around it; run_tests_windows.sh says where it is.
static var BASELINE := (OS.get_environment("D1DE_TEST_REPO") if OS.has_feature("template") else "res://..").path_join("tools/class_rules_baseline.json")
const SAVE := 50 # BitiAutoTest_1, a test-hero clone

var _fails := 0
var _bridge


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print(("PASS: " if ok else "FAIL: ") + what)


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(10)
	return cond.call()


func _start_game() -> bool:
	var home := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
	var tmp := OS.get_cache_dir().path_join("d1de_class_rules_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	for file in ["single_%d.hsv" % SAVE, "diablo.ini"]:
		DirAccess.copy_absolute(home.path_join(file), tmp.path_join(file))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	_bridge.init_engine(home)
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 1, 20000)
	_bridge.menu_select_single_player()
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 2, 5000)
	_bridge.launch_hero_game(SAVE, 0, true)
	return _wait_until(func(): return _bridge.is_game_running() and not _bridge.is_level_loading(), 15000)


func _init() -> void:
	_bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(_bridge)
	if not _bridge.has_method("dev_class_rules"):
		_check(false, "the bridge has dev_class_rules()")
		quit(1)
		return
	_check(_start_game(), "the game runs")
	var answer := [""]
	_wait_until(func(): answer[0] = _bridge.dev_class_rules(); return answer[0] != "", 60000)
	var now: Variant = JSON.parse_string(answer[0])
	_check(now is Dictionary and now.size() > 100, "the engine answers (%d characters)" % answer[0].length())
	var to := OS.get_environment("D1DE_WRITE_CLASS_RULES")
	if to != "":
		FileAccess.open(to, FileAccess.WRITE).store_string(answer[0])
		print("written: ", to)
	elif now is Dictionary:
		_compare(now)
	print("ALL PASS" if _fails == 0 else "%d FAILED" % _fails)
	quit(1 if _fails > 0 else 0)


func _compare(now: Dictionary) -> void:
	var before: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASELINE))
	if not before is Dictionary or before.is_empty():
		_check(false, "the baseline is there")
		return
	var same := 0
	for key in before:
		if now.get(key) == before[key]:
			same += 1
		else:
			_check(false, "unchanged: %s\n  before %s\n  now    %s" % [key, str(before[key]).left(300), str(now.get(key)).left(300)])
	_check(same == before.size(), "%d of %d unchanged" % [same, before.size()])
	# The Bard and the Barbarian have texts of their own: no old class speaks with another one's voice.
	_check(now.get("voices") == [0.0, 1.0, 2.0, 3.0, 4.0, 5.0], "each old class has its own voice (%s)" % [now.get("voices")])
