extends SceneTree

# What the engine-driven suites of the Warlock share (plan item 105): a new hero of his in a save folder of its own, the
# engine without a picture, and short names for what a test asks. The engine starts once in a process, so a second game
# (plain Diablo, other settings) is a second process: again(). Suites are test_warlock_*_engine.gd.

static var HOME_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2
const WARLOCK := 6
const HERO := "Mordan"

# dev commands
const GOD := 4
const GIVE := 10
const STRIP := 11
const SPAWN := 16
const HERO_LEVEL := 19
const MONSTER_LIFE := 20          # id * 10000 + life; 0 kills it
const PRETEND_BOUND := 21
const NO_DEMON := 22              # his own demon is dead
const HERO_LIFE := 23             # points
const LEARN := 24                 # spell * 100 + level
const NO_PACT_FILE := 25          # his part stays out of the save

const HAND_LEFT := 4
const HAND_RIGHT := 5

var _fails := 0
var bridge
var folder := ""


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(5)
	return cond.call()


## A save folder for one game. Plain: only DIABDAT.MPQ is there, so the engine runs Diablo without Hellfire.
func new_folder(plain := false) -> String:
	var at := OS.get_cache_dir().path_join("d1de_warlock_%d_%s" % [OS.get_process_id(), "plain" if plain else "hellfire"])
	DirAccess.make_dir_recursive_absolute(at)
	DirAccess.copy_absolute(HOME_DIR.path_join("diablo.ini"), at.path_join("diablo.ini"))
	if plain:
		var file := at.path_join("DIABDAT.MPQ")
		var err := DirAccess.open(at).create_link(HOME_DIR.path_join("DIABDAT.MPQ"), file)
		if err != OK or not FileAccess.file_exists(file):      # Windows lets not everybody make a link
			print("  no link to DIABDAT.MPQ (%s), a copy instead" % error_string(err))
			DirAccess.remove_absolute(file)
			DirAccess.copy_absolute(HOME_DIR.path_join("DIABDAT.MPQ"), file)
	return at


static func remove_folder(at: String) -> void:
	for d in [at.path_join("before_leave"), at]:
		if DirAccess.dir_exists_absolute(d):
			for f in DirAccess.get_files_at(d):
				DirAccess.remove_absolute(d.path_join(f))
			DirAccess.remove_absolute(d)


## A line of [Game] in the folder's diablo.ini.
static func set_option(at: String, key: String, value: String) -> void:
	var path := at.path_join("diablo.ini")
	var lines := Array(FileAccess.get_file_as_string(path).split("\n")).filter(func(l): return not l.begins_with(key + "="))
	lines.insert(lines.map(func(l): return l.strip_edges()).find("[Game]") + 1, "%s=%s" % [key, value])
	FileAccess.open(path, FileAccess.WRITE).store_string("\n".join(lines))


## The engine on a folder, as far as the hero list.
func open_menu(at: String) -> bool:
	folder = at
	OS.set_environment("D1DE_SAVE_DIR", at)
	OS.set_environment("D1DE_CONFIG_DIR", at)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(at if FileAccess.file_exists(at.path_join("DIABDAT.MPQ")) else HOME_DIR)
	_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 20000)
	bridge.menu_select_single_player()
	return _until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000)


func _in_game() -> bool:
	var ok := _until(func(): return bridge.is_game_running() and not bridge.is_level_loading() and bridge.get_read_gate_state().get("safe", false), 20000)
	OS.delay_msec(300)
	return ok


## A new Warlock on a level (0 is Town).
func start(level: int, plain := false) -> bool:
	if not open_menu(new_folder(plain)) or not bridge.create_hero(HERO, WARLOCK):
		return false
	_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
	return launch(false) and (level == 0 or warp(level))


func launch(saved: bool) -> bool:
	bridge.launch_hero_game(int(bridge.get_hero_list()[0]["save_num"]), 0, saved)
	return _in_game()


func warp(level: int) -> bool:
	bridge.dev_warp_to_level(level)
	var ok := _until(func(): return bridge.get_current_level() == level and bridge.get_read_gate_state().get("safe", false), 15000)
	OS.delay_msec(300)
	return ok


func save() -> bool:
	var seq: int = bridge.save_on_leave()
	_until(func(): return int(bridge.get_leave_save()["seq"]) >= seq, 3000)
	return bridge.get_leave_save()["answer"] == "saved"


## Saves, then loads the hero of this name from the file.
func save_and_load(who := HERO) -> bool:
	return save() and load_last(who)


## "Load Game" in the running game.
func load_last(who := HERO) -> bool:
	var before: int = bridge.get_last_action_seq()
	var his: Array = bridge.get_hero_list().filter(func(h): return h["name"] == who)
	bridge.dev_load_save_slot(int(his[0]["save_num"]) if not his.is_empty() else 0)
	_until(func(): return bridge.get_last_action_seq() > before, 5000)
	OS.delay_msec(500)
	return _in_game()


## One queued action, waited for.
func act(action: Callable) -> void:
	var before: int = bridge.get_last_action_seq()
	action.call()
	_until(func(): return bridge.get_last_action_seq() > before, 1000)
	OS.delay_msec(60)


func dev(command: int, number: int) -> void:
	act(func(): bridge.dev_debug_command(command, number))


func info() -> Dictionary:
	return bridge.get_character_info()


func hero() -> Vector2i:
	var p: Dictionary = bridge.get_player_continuous_pos()
	return Vector2i(p["tile_x"], p["tile_y"])


static func steps(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Walks until the hero has done so many cells: long ways first, short ones where the room is small.
func walk(cells: int) -> int:
	var gone := 0
	var ways := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	for n in 120:
		if gone >= cells:
			break
		var from := hero()
		var to: Vector2i = from + ways[n % 8] * [6, 4, 2][n / 8 % 3]
		bridge.walk_to_tile(to.x, to.y)
		if _until(func(): return hero() != from, 300):
			var last := [hero()]
			while _until(func(): return hero() != last[0], 600):
				last[0] = hero()
			gone += steps(from, hero())
	return gone


func worn(place: int) -> Dictionary:
	for i in bridge.get_player_equipment():
		if i["slot_id"] == place:
			return i
	return {}


func hungarian() -> bool:
	return bridge.get_language_code().begins_with("hu")


## This suite once more in a process of its own, as another part. Its lines come out in finished().
func beside(part: String, at: String) -> Thread:
	var t := Thread.new()
	t.start(func() -> Array:
		var said := []
		var sets := ["D1DE_TEST_PART=" + part, "D1DE_TEST_FOLDER=" + at]
		var suite: String = (get_script() as Script).resource_path
		var code := -1
		if OS.has_feature("template"):      # a test export: scripts/tools/suite_runner.gd sets them
			code = OS.execute(OS.get_executable_path(), ["--headless", "-s", suite, "--"] + sets, said, true)
		else:
			code = OS.execute("/usr/bin/env", sets + [OS.get_executable_path(), "--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", suite], said, true)
		return [part, code, str(said[0])])
	return t


func finished(t: Thread) -> void:
	var r: Array = t.wait_to_finish()
	for line in (r[2] as String).split("\n"):
		if line.begins_with("PASS") or line.begins_with("FAIL") or line.contains("SCRIPT ERROR"):
			print("  %s: %s" % [r[0], line])
	_check(r[1] == 0, "the part \"%s\" (exit code %d)" % [r[0], r[1]])


func again(part: String, at: String) -> void:
	finished(beside(part, at))


func finish() -> void:
	if bridge != null:
		bridge.quit_engine()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
