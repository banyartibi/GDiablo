extends SceneTree

# Plan item 88, stage 4, task 6: a phone without the game's files asks for them. Small made-up archives stand for the
# player's files; the real ones are read in test_plain_diablo_engine.gd.

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const Import = preload("res://scripts/platform/game_file_import.gd")
const Archive = preload("res://scripts/platform/game_archive.gd")
const GamePaths = preload("res://scripts/platform/game_paths.gd")
const PhoneSetup = preload("res://scripts/platform/phone_setup.gd")
const FirstStart = preload("res://scripts/ui/touch/touch_first_start.gd")
const TouchButton = preload("res://scripts/ui/touch/touch_button.gd")
const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const SHAPES := {"phone": [Vector2(2772, 1280), 6.83], "small": [Vector2(1280, 720), 5.0], "wide": [Vector2(2520, 1080), 6.8], "tablet": [Vector2(2048, 1536), 11.0]}

var _fails := 0
var _tmp := ""
var _data := ""
var _picked := ""
var _ends := []
var _steps := []
var _import: Node


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func(): print("FAIL: it hangs"); quit(1))
	_run.call_deferred()


# An archive as the game's are: the files' data, then the table of their names, then the table of their places.
static func archive(names: Array, room := 5000) -> PackedByteArray:
	var entries := 16
	var table := PackedInt64Array()
	table.resize(entries * 4)
	table.fill(0xFFFFFFFF)
	for i in names.size():
		var at: int = Archive.name_hash(names[i], 0) % entries
		while table[at * 4 + 3] != 0xFFFFFFFF:
			at = (at + 1) % entries
		table[at * 4] = Archive.name_hash(names[i], 1)
		table[at * 4 + 1] = Archive.name_hash(names[i], 2)
		table[at * 4 + 2] = 0
		table[at * 4 + 3] = i
	var out := PackedByteArray()
	out.resize(32 + room + entries * 16 + names.size() * 16)
	out.encode_u32(0, 0x1A51504D)
	out.encode_u32(4, 32)
	out.encode_u32(8, out.size())
	out.encode_u16(14, 3)
	out.encode_u32(16, 32 + room)
	out.encode_u32(20, 32 + room + entries * 16)
	out.encode_u32(24, entries)
	out.encode_u32(28, names.size())
	var coded: PackedInt64Array = Archive.coded(table, Archive.name_hash("(hash table)", 3), true)
	for i in coded.size():
		out.encode_u32(32 + room + i * 4, coded[i])
	return out


func _store(path: String, bytes: PackedByteArray) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return path


func _pick(file_name: String, bytes: PackedByteArray) -> String:
	return _store(_picked.path_join(file_name), bytes)


func _good(name: String) -> PackedByteArray:
	return archive([Archive.MARKS[name], "something\\else.txt"])


func _take(uris: Array) -> void:
	_ends.clear()
	_steps.clear()
	_import.take(PackedStringArray(uris))
	while _import.busy():
		await process_frame
	await process_frame


func _clear() -> void:
	for dir in [_data, _picked]:
		DirAccess.make_dir_recursive_absolute(dir)
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))


func _there() -> Array:
	return Array(DirAccess.get_files_at(_data))


func _run() -> void:
	_tmp = OS.get_cache_dir().path_join("d1de_first_%d" % OS.get_process_id())
	_data = _tmp.path_join("data")
	_picked = _tmp.path_join("picked")
	GamePaths.places_file = _tmp.path_join("places.cfg")
	_clear()
	_import = Import.new()
	_import.target = _data
	_import.free_bytes = func(): return 1 << 40
	_import.progress.connect(func(done, all): _steps.append([done, all]))
	_import.finished.connect(func(name, problem): _ends.append([name, problem]))
	root.add_child(_import)
	await _test_good_file()
	await _test_all_at_once()
	await _test_wrong_file()
	await _test_cut_short()
	await _test_full_phone()
	await _test_left_while_copying()
	await _test_same_again()
	await _test_game_closed_while_copying()
	_test_what_starts()
	await _test_two_steps()
	await _test_hellfire_later()
	await _test_sizes()
	_clear()
	for dir in [_data.path_join("saves"), _data.path_join("core"), _data, _picked, _tmp]:
		DirAccess.remove_absolute(dir)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _test_good_file() -> void:
	print("-- a good file")
	_clear()
	var bytes := _good("DIABDAT.MPQ")
	bytes.append_array("24 bytes behind the end!".to_utf8_buffer())     # as GOG's has
	await _take([_pick("my diablo (1).bin", bytes)])
	_check(_ends == [["DIABDAT.MPQ", ""]], "told by what is in it, not by its name: %s" % [_ends])
	_check(_there() == ["DIABDAT.MPQ"] and FileAccess.get_file_as_bytes(_data.path_join("DIABDAT.MPQ")) == bytes, "it is there, whole, and nothing else")
	_check(not _steps.is_empty() and _steps.back() == [bytes.size(), bytes.size()], "with its progress")


func _test_all_at_once() -> void:
	print("-- all five at once")
	_clear()
	var files := GamePaths.GAME_FILES.map(func(n): return _pick(n + ".copy", _good(n)))
	await _take(files)
	_check(_ends.size() == 5 and _ends.all(func(e): return e[1] == "") and GamePaths.missing_files(_data).is_empty(), "each to its place: %s" % [_ends])


func _test_wrong_file() -> void:
	print("-- wrong files")
	_clear()
	await _take([_pick("photo.jpg", PackedByteArray([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4, 5, 6, 7, 8]))])
	_check(_ends == [["photo.jpg", "wrong"]], "a photo: %s" % [_ends])
	await _take([_pick("empty.mpq", PackedByteArray())])
	_check(_ends == [["empty.mpq", "wrong"]], "an empty file: %s" % [_ends])
	await _take([_pick("other.mpq", archive(["units\\zerg.txt"]))])
	_check(_ends == [["other.mpq", "wrong"]], "another game's archive: %s" % [_ends])
	await _take([_pick("spawn.mpq", archive(["ui_art\\title.pcx"]))])
	_check(_ends == [["spawn.mpq", ""]] and _there() == ["spawn.mpq"] and GamePaths.can_start(_data) and GamePaths.only_demo(_data), "the free demo is taken, and is enough to start: %s" % [_ends])
	_clear()
	await _take([_picked.path_join("gone.mpq")])
	_check(_ends == [["gone.mpq", "unreadable"]], "a file that cannot be read: %s" % [_ends])
	_check(_there() == [], "nothing of them stays")
	await _take([_pick("photo.jpg", PackedByteArray([1, 2, 3, 4])), _pick("x.mpq", _good("hfmonk.mpq"))])
	_check(_ends == [["photo.jpg", "wrong"], ["hfmonk.mpq", ""]] and _there() == ["hfmonk.mpq"], "a wrong one does not stop the others")


func _test_cut_short() -> void:
	print("-- cut short")
	_clear()
	var bytes := _good("DIABDAT.MPQ")
	for keep in [20, 3000, bytes.size() - 40]:
		await _take([_pick("DIABDAT.MPQ", bytes.slice(0, keep))])
		_check(_ends == [["DIABDAT.MPQ", "wrong" if keep < 32 else "short"]] and _there() == [], "%d of %d bytes: %s" % [keep, bytes.size(), _ends])


func _test_full_phone() -> void:
	print("-- no room")
	_clear()
	_import.free_bytes = func(): return 30 << 20
	await _take([_pick("DIABDAT.MPQ", _good("DIABDAT.MPQ"))])
	_check(_ends == [["DIABDAT.MPQ", "room"]] and _import.lacking_mb == 71 and _there() == [], "it says how much is lacking: %s, %d MB" % [_ends, _import.lacking_mb])
	_import.free_bytes = func(): return 0
	await _take([_pick("DIABDAT.MPQ", _good("DIABDAT.MPQ"))])
	_check(_ends == [["DIABDAT.MPQ", ""]], "a phone that does not say how much there is: it is tried")
	_import.free_bytes = func(): return 1 << 40


func _test_left_while_copying() -> void:
	print("-- the app was ended while it copied")
	_clear()
	_store(_data.path_join("DIABDAT.MPQ.part"), _good("DIABDAT.MPQ").slice(0, 4000))
	_store(_data.path_join("hfmonk.mpq"), _good("hfmonk.mpq"))
	PhoneSetup.remove_parts(_data)
	_check(_there() == ["hfmonk.mpq"], "the unfinished one goes at the next start, the others stay")
	_check("DIABDAT.MPQ" in GamePaths.missing_files(_data), "and it is asked for again")


func _test_same_again() -> void:
	print("-- the same again")
	_clear()
	_store(_data.path_join("DIABDAT.MPQ"), _good("DIABDAT.MPQ"))
	var newer := archive([Archive.MARKS["DIABDAT.MPQ"]], 9000)
	await _take([_pick("DIABDAT.MPQ", newer)])
	_check(_ends == [["DIABDAT.MPQ", ""]] and FileAccess.get_file_as_bytes(_data.path_join("DIABDAT.MPQ")) == newer, "the new one takes its place")
	await _take([_pick("bad.mpq", newer.slice(0, 6000))])
	_check(FileAccess.get_file_as_bytes(_data.path_join("DIABDAT.MPQ")) == newer, "a bad one does not")
	await _take([_data.path_join("DIABDAT.MPQ")])
	_check(_ends == [["DIABDAT.MPQ", ""]] and FileAccess.get_file_as_bytes(_data.path_join("DIABDAT.MPQ")) == newer, "picked in the game's own folder: it stays as it is")


func _test_game_closed_while_copying() -> void:
	print("-- closed while it copies")
	_clear()
	var big := Import.new()
	big.target = _data
	big.free_bytes = _import.free_bytes
	root.add_child(big)
	big.take(PackedStringArray([_pick("big.mpq", archive([Archive.MARKS["DIABDAT.MPQ"]], 120 << 20))]))
	var start := Time.get_ticks_msec()
	root.remove_child(big)         # as when the tree goes
	_check(Time.get_ticks_msec() - start < 1000 and _there() == [], "it stops, and leaves nothing: %d ms %s" % [Time.get_ticks_msec() - start, _there()])
	big.free()


func _test_what_starts() -> void:
	print("-- what the game needs")
	_clear()
	_check(GamePaths.NEEDED == ["DIABDAT.MPQ"] and GamePaths.HELLFIRE.size() == 4, "Diablo's own file; Hellfire's four are for those who have them")
	_check(not GamePaths.can_start(_data), "without it there is nothing to start")
	_store(_data.path_join("DIABDAT.MPQ"), _good("DIABDAT.MPQ").slice(0, 4000))
	_check(not GamePaths.can_start(_data), "with half of it neither")
	_store(_data.path_join("DIABDAT.MPQ"), _good("DIABDAT.MPQ"))
	_check(GamePaths.can_start(_data) and not GamePaths.has_hellfire(_data), "with it alone: Diablo")
	for n in GamePaths.HELLFIRE:
		_check(not GamePaths.has_hellfire(_data), "not yet Hellfire")
		_store(_data.path_join(n), _good(n))
	_check(GamePaths.has_hellfire(_data), "with all four: Hellfire")


# --- the screen ---

func _screen(in_options: bool, shape := "phone") -> Control:
	var s := FirstStart.new()
	s.data_dir = _data
	s.in_options = in_options
	s.import.free_bytes = _import.free_bytes
	_glass(s, shape)
	root.add_child(s)
	s.refresh()
	await _frames()
	return s


func _glass(s: Control, shape: String) -> void:
	var screen: Vector2 = SHAPES[shape][0]
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(screen)
	s.place(screen, Layout.px_per_mm(screen, roundi(screen.length() / SHAPES[shape][1])), Rect2())


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


func _tap(b: Control) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.device = InputEvent.DEVICE_ID_EMULATION
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = b.get_global_rect().get_center()
		e.global_position = e.position
		e.pressed = pressed
		root.push_input(e, true)
	await _frames()


func _chosen(s: Control, uris: Array) -> void:
	s.picked(true, PackedStringArray(uris), 0)
	while s.import.busy():
		await process_frame
	await _frames()


func _test_two_steps() -> void:
	print("-- the screen: Diablo first")
	_clear()
	var s = await _screen(false)
	var asked := [0]
	var began := [0]
	s.open_chooser = func(): asked[0] += 1
	s.done.connect(func(): began[0] += 1)
	_check(s.choose.is_visible_in_tree() and not s.play.enabled, "it asks for the files; there is nothing to play yet")
	await _tap(s.choose)
	_check(asked[0] == 1, "the button opens the phone's own chooser")
	s.picked(false, PackedStringArray(), 0)
	await _frames()
	_check(s.message == "" and not s.play.enabled, "nothing chosen: as before")
	await _chosen(s, [_pick("a.jpg", PackedByteArray([1, 2, 3, 4]))])
	_check(s.message.contains("a.jpg") and not s.play.enabled, "a wrong one: %s" % s.message)
	await _chosen(s, [_pick("hf", _good("hfmusic.mpq"))])
	_check(not s.play.enabled and s.state_of("hfmusic.mpq") == "there" and s.state_of("DIABDAT.MPQ") == "missing", "Hellfire's before Diablo's: taken, but still nothing to play")
	await _chosen(s, [_pick("d", _good("DIABDAT.MPQ"))])
	_check(s.play.enabled and s.choose.is_visible_in_tree() and began[0] == 0, "Diablo's file: he can play, or go on with Hellfire's")
	await _tap(s.play)
	_check(began[0] == 1, "without Hellfire")
	await _chosen(s, GamePaths.HELLFIRE.map(func(n): return _pick(n, _good(n))))
	_check(GamePaths.has_hellfire(_data) and not s.choose.visible, "with all of them there is only Play")
	await _tap(s.play)
	_check(began[0] == 2, "and it goes on")
	s.queue_free()
	await _frames()


func _test_hellfire_later() -> void:
	print("-- later, from the options")
	_clear()
	_store(_data.path_join("DIABDAT.MPQ"), _good("DIABDAT.MPQ"))
	_store(_data.path_join("saves/single_0.sv"), PackedByteArray([1]))
	var s = await _screen(true)
	var left := [0, 0]
	s.close_requested.connect(func(): left[0] += 1)
	s.exit_requested.connect(func(): left[1] += 1)
	_check(s.close.is_visible_in_tree() and s.choose.is_visible_in_tree() and not s.play.visible, "a cross and the chooser")
	_check(" ".join(s.lines()).contains("without Hellfire"), "it says that the present heroes are not in Hellfire's list")
	await _chosen(s, GamePaths.HELLFIRE.map(func(n): return _pick(n, _good(n))))
	_check(s.play.visible and s.play.text == "Exit the Game" and " ".join(s.lines()).contains("next start"), "in use from the next start")
	await _tap(s.play)
	_check(left == [0, 1], "which one tap brings nearer")
	s.back()
	_check(left == [1, 1], "or later: Back closes the screen")
	s.import._thread = Thread.new()
	s.import._thread.start(func(): OS.delay_msec(300))
	s.back()
	_check(left == [1, 1], "but not while it copies")
	await create_timer(0.4).timeout
	s.queue_free()
	DirAccess.remove_absolute(_data.path_join("saves/single_0.sv"))
	await _frames()


func _test_sizes() -> void:
	print("-- sizes")
	_clear()
	for shape in SHAPES:
		for in_options in [false, true]:
			for language: String in ["en"] + GameLanguage.CODES:
				GameLanguage.use(language)
				var s = await _screen(in_options, shape)
				s.changed = in_options
				s.message = "x" if language != "en" else ""
				s.refresh()
				await _frames()
				var glass := Rect2(Vector2.ZERO, SHAPES[shape][0])
				var buttons: Array = [s.choose, s.play, s.close].filter(func(b): return b.visible)
				var ok: bool = buttons.all(func(b): return glass.encloses(b.get_global_rect()) and b.size.y >= 6.99 * s.mm)
				for i in buttons.size():
					for j in i:
						ok = ok and not buttons[i].get_global_rect().intersects(buttons[j].get_global_rect())
				var last: float = s.text_end()
				ok = ok and last <= s.choose.get_global_rect().position.y
				_check(ok, "%s, %s, %s: everything has its place" % [shape, "options" if in_options else "first start", language])
				s.free()
	GameLanguage.use("en")
