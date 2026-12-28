extends SceneTree

# Plan item 143: what the PC's and the phone's hero choice share to take a hero out as a file and in again
# (scripts/platform/hero_files.gd), without the engine: a mock bridge, a chooser that answers at once, files in a temp folder.

const HeroFiles = preload("res://scripts/platform/hero_files.gd")

var _fails := 0
var tmp := ""
var bridge: MockBridge
var files: Node
var said := []
var twins := []
var came := []


class MockBridge extends Node:
	var hellfire := true
	var mode := 2
	var problem := ""
	var next := 5                 # the number a new one gets
	var waiting := PackedByteArray()
	var taken := []
	func is_hellfire() -> bool: return hellfire
	func get_menu_mode() -> int: return mode
	func read_hero_file(s: int) -> PackedByteArray: return ("hero %d" % s).to_utf8_buffer() if s != 99 else PackedByteArray()
	func look_at_hero_file(b: PackedByteArray) -> Dictionary:
		waiting = b
		if b.is_empty():
			return {"problem": "no_hero", "name": "", "level": 0, "class_id": 0}
		return {"problem": problem, "name": "Aidan", "level": 30, "class_id": 0}
	func take_hero_file(over: int) -> int:
		if waiting.is_empty():
			return -1
		taken.append([waiting.get_string_from_utf8(), over])
		waiting = PackedByteArray()
		return over if over >= 0 else next


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _hero(n: String, c: int, level: int, save: int) -> Dictionary:
	return {"name": n, "class_id": c, "level": level, "save_num": save}


func _initialize() -> void:
	_run.call_deferred()


# The chooser gives `path` back ("": it was closed), as the system's does: later.
func _chooser(path: String, asked := []) -> void:
	files.choose = func(save: bool, title: String, file: String, done: Callable) -> int:
		asked.append([save, title, file])
		done.call_deferred(path != "", PackedStringArray([path] if path != "" else []), 0)
		return OK


func _wait() -> void:
	for i in 3:
		await process_frame


func _clear() -> void:
	said = []
	twins = []
	came = []
	bridge.taken = []


func _run() -> void:
	tmp = OS.get_cache_dir().path_join("d1de_hero_files_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	OS.set_environment("D1DE_SAVE_DIR", tmp)       # a runner's own folder may have the hero that is missing here
	bridge = MockBridge.new()
	files = HeroFiles.new()
	root.add_child(bridge)
	root.add_child(files)
	files.bridge = bridge
	files.said.connect(func(title, text): said.append([title, text]))
	files.twin_found.connect(func(who, twin): twins.append([who, twin]))
	files.came_in.connect(func(save): came.append(save))
	await _test_out()
	await _test_in()
	await _test_twin()
	await _test_problems()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _test_out() -> void:
	var asked := []
	var to := tmp.path_join("out.hsv")
	_chooser(to, asked)
	files.take_out(_hero("Aidan", 0, 24, 4))
	await _wait()
	_check(asked == [[true, "Export Hero", "Aidan_24.hsv"]], "a place to save is asked for, with a name that tells who it is: %s" % [asked])
	_check(FileAccess.get_file_as_string(to) == "hero 4", "his save is in the file")
	_check(said.size() == 1 and said[0][1].contains("Aidan"), "and the player hears of it: %s" % [said])
	_clear()
	bridge.hellfire = false
	files.take_out(_hero("A/b:c", 0, 1, 4))
	await _wait()
	_check(asked[-1][2] == "A_b_c_1.sv", "a name that no file can have, without Hellfire: %s" % asked[-1][2])
	bridge.hellfire = true
	_clear()
	_chooser("")
	files.take_out(_hero("Aidan", 0, 24, 4))
	await _wait()
	_check(said.is_empty(), "closed without a choice: nothing is said")
	_chooser(tmp.path_join("no/such/folder/out.hsv"))
	files.take_out(_hero("Aidan", 0, 24, 4))
	await _wait()
	_check(said.size() == 1 and said[0][1].begins_with("The file could not be written.\n") and said[0][1].contains(error_string(ERR_FILE_NOT_FOUND)),
			"a file that cannot be written, and why: %s" % [said])
	_clear()
	asked.clear()
	_chooser(tmp.path_join("99.hsv"), asked)
	files.take_out(_hero("Nobody", 0, 24, 99))
	await _wait()
	_check(asked.is_empty() and said.size() == 1 and said[0][1].begins_with("The file could not be read.\n") and said[0][1].contains("99"),
			"a save that is not there: said at once, and which one: %s" % [said])
	# owner's phone, 0.3.0: no chooser came, only "could not be written". What the engine does not give is read from its folder.
	_clear()
	FileAccess.open(tmp.path_join("single_99.hsv"), FileAccess.WRITE).store_string("from the folder")
	files.take_out(_hero("Nobody", 0, 24, 99))
	await _wait()
	_check(FileAccess.get_file_as_string(tmp.path_join("99.hsv")) == "from the folder" and said[0][1].contains("Nobody"), "the engine gives nothing: from the save folder %s" % [said])
	# a phone's cloud folder gives a place that Godot cannot open for writing
	_clear()
	var streamed := []
	files.stream = func(path: String, bytes: PackedByteArray) -> bool:
		streamed.append([path, bytes.get_string_from_utf8()])
		return true
	_chooser("content://cloud/7")
	files.take_out(_hero("Aidan", 0, 24, 4))
	await _wait()
	_check(streamed == [["content://cloud/7", "hero 4"]] and said.size() == 1 and said[0][1].contains("Aidan"), "through the phone's own way: %s %s" % [streamed, said])
	_clear()
	files.stream = func(_path: String, _bytes: PackedByteArray) -> bool: return false
	files.take_out(_hero("Aidan", 0, 24, 4))
	await _wait()
	_check(said.size() == 1 and said[0][1].begins_with("The file could not be written.\n"), "and when that fails too: %s" % [said])


func _test_in() -> void:
	_clear()
	FileAccess.open(tmp.path_join("in.hsv"), FileAccess.WRITE).store_string("the save")
	var asked := []
	_chooser(tmp.path_join("in.hsv"), asked)
	files.take_in([_hero("Aidan", 1, 9, 3), _hero("Brann", 0, 9, 4)])
	await _wait()
	_check(asked == [[false, "Import Hero", ""]], "a file is asked for")
	_check(bridge.taken == [["the save", -1]] and came == [5], "nobody like him is there: he gets a new place %s %s" % [bridge.taken, came])
	_check(said.size() == 1 and said[0][1].contains("Aidan") and twins.is_empty(), "and it is said: %s" % [said])
	_clear()
	_chooser("")
	files.take_in([])
	await _wait()
	_check(bridge.taken.is_empty() and said.is_empty(), "closed without a choice")
	_chooser(tmp.path_join("in.hsv"))
	files.take_in([])
	bridge.mode = 0
	await _wait()
	_check(bridge.taken.is_empty() and said.is_empty(), "the hero choice was left meanwhile: nothing happens")
	bridge.mode = 2


func _test_twin() -> void:
	_clear()
	_chooser(tmp.path_join("in.hsv"))
	var list := [_hero("Brann", 0, 9, 4), _hero("Aidan", 0, 24, 7)]
	files.take_in(list)
	await _wait()
	_check(twins.size() == 1 and twins[0][0]["level"] == 30 and twins[0][1] == list[1], "one of the same name and class: it is the player's choice")
	_check(bridge.taken.is_empty() and came.is_empty() and bridge.waiting.is_empty(), "and nothing is done or left lying about before that")
	files.settle(7)
	_check(bridge.taken == [["the save", 7]] and came == [7], "in his place")
	files.settle(-1)
	_check(bridge.taken.size() == 1, "one file, one hero")
	_clear()
	files.take_in(list)
	await _wait()
	files.settle(-1)
	_check(bridge.taken == [["the save", -1]] and came == [5], "or beside him")


func _test_problems() -> void:
	for p in ["no_hero", "hellfire", "class"]:
		_clear()
		bridge.problem = p
		files.take_in([])
		await _wait()
		_check(said.size() == 1 and said[0][1] == HeroFiles.PROBLEMS[p] and bridge.taken.is_empty(), "%s: %s" % [p, said])
	bridge.problem = ""
	_clear()
	bridge.next = -1
	files.take_in([])
	await _wait()
	_check(came.is_empty() and said.size() == 1 and said[0][1] == "There is no room for another hero.", "99 heroes: %s" % [said])
	_clear()
	_chooser(tmp.path_join("gone.hsv"))
	files.take_in([])
	await _wait()
	_check(said.size() == 1 and said[0][1] == "The file could not be read.", "a file that cannot be read: %s" % [said])
	_clear()
	files.choose = func(_s: bool, _t: String, _f: String, _d: Callable) -> int: return FAILED
	files.take_in([])
	_check(said.size() == 1 and said[0][1] == "The file chooser does not open.", "no chooser: %s" % [said])
