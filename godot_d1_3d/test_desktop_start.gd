extends SceneTree

# Plan item 22: the packages for Windows and Linux. Where they keep things, how they unpack the engine's own files, how they
# find the player's game files, and the page that asks for them with a mouse and a keyboard.

const GamePaths = preload("res://scripts/platform/game_paths.gd")
const PhoneSetup = preload("res://scripts/platform/phone_setup.gd")
const Search = preload("res://scripts/platform/game_file_search.gd")
const FirstStart = preload("res://scripts/ui/touch/touch_first_start.gd")
const Made = preload("res://test_first_start.gd")       # its made-up archives
const SWITCHES: Array[String] = ["D1_ASSETS_DIR", "D1DE_SAVE_DIR", "D1DE_CONFIG_DIR"]

var _fails := 0
var _tmp := ""


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func(): print("FAIL: it hangs"); quit(1))
	_run.call_deferred()


func _run() -> void:
	_tmp = OS.get_cache_dir().path_join("d1de_desktop_%d" % OS.get_process_id())
	var before := {}
	for s in SWITCHES:
		before[s] = OS.get_environment(s)
	_test_folders()
	_test_prepare()
	for s in SWITCHES:
		if before[s] == "":
			OS.unset_environment(s)
		else:
			OS.set_environment(s, before[s])
	_test_places()
	_test_found()
	await _test_page()
	_remove(_tmp)
	print("[desktop start] %d failed" % _fails)
	quit(1 if _fails > 0 else 0)


func _store(path: String, bytes: PackedByteArray) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return path


func _remove(dir: String) -> void:
	for below in DirAccess.get_directories_at(dir):
		_remove(dir.path_join(below))
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _good(file: String) -> PackedByteArray:
	return Made.archive([GamePaths.Archive.MARKS[file]])


func _test_folders() -> void:
	print("-- the folders")
	var roaming := "C:\\Users\\Árpád\\AppData\\Roaming"
	_check(GamePaths.pc_dir("windows", "", roaming) == "C:/Users/Árpád/AppData/Roaming/DiabloDefinitiveEdition", "Windows: a folder of its own, not DevilutionX's")
	_check(GamePaths.pc_dir("linux", "/home/a", "") == "/home/a/.local/share/diasurgical/devilution", "Linux: the one that the game has used so far")
	_check(GamePaths.saves_in("windows", "C:/x") == "C:/x/saves", "Windows: the heroes in a folder below")
	_check(GamePaths.saves_in("linux", "/x") == "/x", "Linux: where they are now")
	_check(PhoneSetup.packaged() == OS.has_feature("template"), "only an exported game is a package")
	if not PhoneSetup.packaged():
		_check(not PhoneSetup.start_blocked(), "a game from the source tree asks for nothing")


func _test_prepare() -> void:
	print("-- the start of a package")
	var core := _tmp.path_join("core")
	var saves := _tmp.path_join("data/saves")
	var zip := _tmp.path_join("core.zip")
	DirAccess.make_dir_recursive_absolute(_tmp)
	var packer := ZIPPacker.new()
	packer.open(zip)
	packer.start_file("fonts/a.txt")
	packer.write_file("first".to_utf8_buffer())
	packer.close_file()
	packer.close()
	for s in SWITCHES:
		OS.unset_environment(s)
	_check(PhoneSetup.prepare_pc(zip, core, saves) == OK, "it starts")
	_check(FileAccess.get_file_as_string(core.path_join("fonts/a.txt")) == "first", "the engine's own files are there")
	_check(DirAccess.dir_exists_absolute(saves), "and the folder for the heroes")
	_check(OS.get_environment("D1_ASSETS_DIR") == core and OS.get_environment("D1DE_SAVE_DIR") == saves and OS.get_environment("D1DE_CONFIG_DIR") == saves, "the engine is told of both")
	_store(core.path_join("fonts/a.txt"), "kept".to_utf8_buffer())
	PhoneSetup.prepare_pc(zip, core, saves)
	_check(FileAccess.get_file_as_string(core.path_join("fonts/a.txt")) == "kept", "the second start unpacks nothing")
	OS.set_environment("D1DE_SAVE_DIR", "/chosen")
	PhoneSetup.prepare_pc(zip, core, saves)
	_check(OS.get_environment("D1DE_SAVE_DIR") == "/chosen", "a folder that somebody chose stays chosen")


func _test_places() -> void:
	print("-- where the game files may be")
	var windows := Search.windows_places("D:/Games/D1DE", "C:/Users/a/AppData/Roaming", "C:/Users/a/Downloads", ["C:", "D:"])
	_check(windows[0] == "D:/Games/D1DE", "first beside the program")
	_check("C:/Users/a/AppData/Roaming/diasurgical/devilution" in windows, "DevilutionX's folder")
	_check("C:/GOG Games/Diablo" in windows and "D:/GOG Games/Diablo" in windows, "GOG's on every drive")
	_check("C:/Program Files (x86)/GOG Galaxy/Games/Diablo" in windows and "C:/Users/a/Downloads" in windows, "GOG Galaxy's, and the downloads")
	var linux := Search.linux_places("/opt/d1de", "/home/a", "/home/a/Downloads")
	_check(linux[0] == "/opt/d1de" and "/home/a/GOG Games/Diablo" in linux and "/usr/share/diasurgical/devilutionx" in linux, "on Linux the same kind of places")


func _test_found() -> void:
	print("-- finding them")
	var gog := _tmp.path_join("GOG Games/Diablo")
	var other := _tmp.path_join("other")
	_store(gog.path_join("Diabdat.mpq"), _good("DIABDAT.MPQ"))
	_store(gog.path_join("hellfire/HELLFIRE.MPQ"), _good("hellfire.mpq"))
	_store(gog.path_join("hellfire/hfmonk.mpq"), _good("hfmonk.mpq").slice(0, 100))
	_store(gog.path_join("a/b/hfvoice.mpq"), _good("hfvoice.mpq"))
	_store(other.path_join("DIABDAT.MPQ"), _good("DIABDAT.MPQ"))
	_store(other.path_join("hfmusic.mpq"), _good("hfvoice.mpq"))
	var all := Search.found([_tmp.path_join("nowhere"), gog, other])
	_check(Array(all) == [gog.path_join("Diabdat.mpq"), gog.path_join("hellfire/HELLFIRE.MPQ")],
		"whatever their letters, one folder deep; no broken one, none that is another file, each once: %s" % [all])
	var trial := _tmp.path_join("trial")
	_store(trial.path_join("DIABDAT.MPQ"), Made.archive([GamePaths.Archive.TRIAL]))
	_check(Search.found([trial]).is_empty(), "the free trial is not the game")
	_check(DirAccess.get_files_at(gog).size() == 1 and DirAccess.get_directories_at(gog).size() == 2, "nothing was written there")


func _page(data: String, files: PackedStringArray) -> Control:
	var s := FirstStart.new()
	s.on_pc = true
	s.data_dir = data
	s.hungarian = false
	s.import.free_bytes = func(): return 1 << 40
	s.place(Vector2(2560, 1440), 9.0, Rect2())
	root.add_child(s)
	s.refresh()
	s.take_found(files)
	while s.import.busy():
		await process_frame
	for i in 3:
		await process_frame
	return s


func _press(key: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.pressed = pressed
		root.push_input(e, true)
	await process_frame


func _test_page() -> void:
	print("-- the page")
	var data := _tmp.path_join("empty")
	DirAccess.make_dir_recursive_absolute(data)
	var s = await _page(data, PackedStringArray())
	var asked := [0]
	var left := [0]
	var began := [0]
	s.open_chooser = func(): asked[0] += 1
	s.leave_game = func(): left[0] += 1
	s.done.connect(func(): began[0] += 1)
	_check(s.choose.visible and s.close.visible and not s.play.enabled, "nothing found: it asks, and it can be left")
	var words := " ".join(s.lines())
	_check(words.contains(s._shown_folder(data)) and not words.contains("cable"), "it names the folder, and no cable: %s" % words)
	await _press(KEY_ENTER)
	_check(asked[0] == 1 and began[0] == 0, "Enter opens the chooser")
	await _press(KEY_ESCAPE)
	_check(left[0] == 1, "Escape leaves")
	for problem in ["short", "write", "room"]:
		s.message = ""
		s._on_finished("DIABDAT.MPQ", problem)
		_check(not s.message.contains("phone"), "no phone in its messages: %s" % s.message)
	s.queue_free()
	await process_frame
	var gog := _tmp.path_join("GOG Games/Diablo")
	s = await _page(data, PackedStringArray([gog.path_join("Diabdat.mpq")]))
	began = [0]
	s.done.connect(func(): began[0] += 1)
	_check(FileAccess.file_exists(data.path_join("DIABDAT.MPQ")) and s.play.enabled, "what was found is copied without a question")
	_check(" ".join(s.lines()).contains(s._shown_folder(gog)), "and the page says from where: %s" % " ".join(s.lines()))
	await _press(KEY_ENTER)
	_check(began[0] == 1, "Enter plays")
	s.queue_free()
	await process_frame
