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
	_what_diablo_leaves(now)
	_check(now.get("voices") == [0.0, 1.0, 2.0, 3.0, 4.0, 5.0], "each old class has its own voice (%s)" % [now.get("voices")])


# Plan item 153 (owner, 2026-12-29): a book, a weapon and an armor for the class, a ring or amulet, a unique item that no quest gives, then
# elixirs and gold; how good they are grows with the difficulty. A Barbarian reads nothing, he has one more elixir.
func _what_diablo_leaves(now: Dictionary) -> void:
	const GOLD := 11
	const RING := 12
	const AMULET := 13
	const STAFF := 10
	const HEAVY := [6, 8, 9]
	const WEAPONS := [[1, 2, 4], [3], [STAFF], [STAFF], [1], [1, 2, 4], [STAFF, 4]]      # by class: ItemType
	const LEVELS := [[8, 17], [13, 22], [19, 63]]
	const BARBARIAN := 5
	const GOLEM := 21
	var worth := [0.0, 0.0, 0.0]
	var bad := []
	var uniques := {}
	var types := {}
	for game in ["diablo", "hellfire"]:
		for hero in 7:
			for difficulty in 3:
				for turn in 3:
					var key := "end_loot/%s/class%d/%d/%d" % [game, hero, difficulty, turn]
					var all: Array = now.get(key, [])
					var things := []
					for i in range(0, all.size(), 8):
						things.append(all.slice(i, i + 8).map(func(v): return int(v)))
					var magic := things.filter(func(t): return t[2] == 1)
					var unique := things.filter(func(t): return t[2] == 2)
					var gold := things.filter(func(t): return t[1] == GOLD)
					var rest := things.size() - magic.size() - unique.size() - gold.size()
					var reads: bool = hero != BARBARIAN
					var right: bool = magic.size() == 3 and unique.size() == 1 and gold.size() == difficulty + 1 and rest == difficulty + 2
					right = right and magic.any(func(t): return t[1] in WEAPONS[hero]) and magic.any(func(t): return t[1] in HEAVY) and magic.any(func(t): return t[1] in [RING, AMULET])
					right = right and (things[0][4] > 0) == reads
					right = right and things.all(func(t): return t[7] == 1 and t[6] > 0)
					right = right and magic.all(func(t): return t[6] == 1 and not (hero == 6 and t[4] == GOLEM))
					if not right:
						bad.append([key, things])
						continue
					for t in magic:
						worth[difficulty] += t[5]
					uniques[unique[0][3]] = true
					types[unique[0][1]] = true
	_check(bad.is_empty(), "what Diablo leaves is right for every class (%d wrong, the first: %s)" % [bad.size(), bad.slice(0, 1)])
	_check(worth[0] * 1.2 < worth[1] and worth[1] * 1.2 < worth[2], "and better by the difficulty (%s)" % [worth])
	_check(uniques.size() > 15 and types.size() > 4, "many unique items (%d of %d types)" % [uniques.size(), types.size()])
