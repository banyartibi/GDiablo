extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 143: a hero goes out of the game as a file and comes in from another machine.
# He gets a free number and never takes another hero's place unasked; one whose place he takes is kept. Temp copies only.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const ONE := 50                # BitiAutoTest_1 and _2
const TWO := 51
const MENU_HERO_SELECT := 2

var _fails := 0
var bridge
var tmp := ""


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


func _file(save: int) -> String:
	return tmp.path_join("single_%d.hsv" % save)


func _hero(save: int) -> Dictionary:
	var found: Array = bridge.get_hero_list().filter(func(h): return int(h["save_num"]) == save)
	return found[0] if found.size() == 1 else {}


func _init() -> void:
	tmp = OS.get_cache_dir().path_join("d1de_hero_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp.path_join("before_leave"))
	for f in ["single_%d.hsv" % ONE, "single_%d.hsv" % TWO, "diablo.ini"]:
		DirAccess.copy_absolute(MPQ_DIR.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	_check(_until(func(): return int(bridge.get_menu_mode()) == 1, 20000), "the main menu")
	_check(bridge.read_hero_file(ONE).is_empty() and bridge.take_hero_file(-1) == -1, "nothing goes out or in outside the hero choice")
	bridge.menu_select_single_player()
	_check(_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT and bridge.get_hero_list().size() == 2, 8000), "two heroes to choose from")
	_test_out_and_in()
	_test_in_his_place()
	_test_no_hero()
	bridge.quit_engine()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	for dir in [tmp.path_join("before_leave"), tmp.path_join("before_import"), tmp]:
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)
	quit(1 if _fails > 0 else 0)


func _test_out_and_in() -> void:
	var one: PackedByteArray = bridge.read_hero_file(ONE)
	_check(one == FileAccess.get_file_as_bytes(_file(ONE)) and one.size() > 1000, "the file is the save itself (%d bytes)" % one.size())
	_check(bridge.read_hero_file(7).is_empty(), "a number without a hero gives nothing")
	var who: Dictionary = bridge.look_at_hero_file(one)
	var him := _hero(ONE)
	_check(who["problem"] == "" and who["name"] == him["name"] and who["level"] == him["level"] and who["class_id"] == him["class_id"], "whose it is: %s" % who)
	_check(bridge.get_hero_list().size() == 2, "a look changes nothing")
	FileAccess.open(_file(0), FileAccess.WRITE).store_string("not a save, but somebody's")
	_check(bridge.take_hero_file(-1) == 1, "he gets the first number without a file")
	_check(FileAccess.get_file_as_string(_file(0)) == "not a save, but somebody's", "what lay at 0 is still there")
	_check(FileAccess.get_file_as_bytes(_file(1)) == one and _hero(1).get("name", "") == him["name"], "and stands in the list")
	_check(_hero(1)["has_saved"] == him["has_saved"], "with his game")
	_check(bridge.take_hero_file(-1) == -1, "one look, one hero")


func _test_in_his_place() -> void:
	var two := FileAccess.get_file_as_bytes(_file(TWO))
	for end in ["", ".mark", ".stash"]:
		FileAccess.open(tmp.path_join("before_leave/single_1.hsv" + end), FileAccess.WRITE).store_string("of the one before")
	var before := FileAccess.get_file_as_bytes(_file(1))
	bridge.look_at_hero_file(two)
	_check(bridge.take_hero_file(7) == -1 and not FileAccess.file_exists(_file(7)), "nobody stands at 7, so there is no place to take")
	_check(bridge.take_hero_file(1) == 1 and FileAccess.get_file_as_bytes(_file(1)) == two, "the second one in the place of the first")
	_check(FileAccess.get_file_as_bytes(tmp.path_join("before_import/single_1.hsv")) == before, "who stood there is kept")
	_check(not bridge.has_leave_copy(1) and DirAccess.get_files_at(tmp.path_join("before_leave")).is_empty(), "the phone's own save of him is no way back any more")
	_check(bridge.get_hero_list().size() == 3 and _hero(1)["name"] == _hero(TWO)["name"], "three heroes")


func _test_no_hero() -> void:
	var broken := FileAccess.get_file_as_bytes(_file(ONE))
	broken = broken.slice(0, broken.size() / 3)
	for row in [["nothing", PackedByteArray()], ["a text", "Hello".to_utf8_buffer()], ["a cut file", broken], ["the stash", FileAccess.get_file_as_bytes(MPQ_DIR.path_join("stash.hsv"))]]:
		var who: Dictionary = bridge.look_at_hero_file(row[1])
		_check(who["problem"] == "no_hero" and bridge.take_hero_file(-1) == -1, "%s is no hero: %s" % [row[0], who])
	_check(bridge.get_hero_list().size() == 3 and not FileAccess.file_exists(tmp.path_join("hero.import")), "nobody came in and nothing is left lying about")
