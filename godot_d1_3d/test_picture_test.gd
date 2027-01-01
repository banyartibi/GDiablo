extends SceneTree

# Plan item 104: the parts of the Definitive Town drawn one at a time on the phone that cannot draw the whole. Engine-free.

const LastRun = preload("res://scripts/platform/last_run.gd")
const PictureTest = preload("res://scripts/platform/picture_test.gd")
const RemakeDungeonLayer = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const Page = preload("res://scripts/ui/touch/touch_picture_test.gd")

var _fails := 0
var _file := ""


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


# As a new start of the app: nothing is left but the file.
func _again() -> PictureTest:
	return PictureTest.new(_file)


func _test_course() -> void:
	var t := _again()
	_check(not t.unfinished(), "nothing to go on with at first")
	t.start(["box", "glow", "sun"])
	_check(_again().unfinished() and t.next() == "box", "asked for, it is there at the next start, with the first part")
	t.begin("box")
	t.passed("box")
	t.begin("glow")
	# the app dies here
	t = _again()
	t.after_a_crash(PackedStringArray(["signal 11", "#00 libGLES_mali.so"]))
	_check(t.result("glow") == "stopped" and t.next() == "sun", "the part that ended the app is known, the next one comes")
	t.begin("sun")
	t = _again()
	t.after_a_crash(PackedStringArray())
	t = _again()
	_check(t.result("sun") == "stopped" and not t.unfinished(), "the last one too, and then it is over")
	t.start(["box", "glow"])
	t.begin("box")
	t = _again()
	t.put_away()
	_check(t.result("box") == "" and t.next() == "box", "an app that was only put away tries the part once more")
	t.after_a_crash(PackedStringArray(["x"]))
	_check(t.result("box") == "", "without a part begun nothing is blamed")


# What the start of the app does with it.
func _test_start() -> void:
	var t := _again()
	t.close()
	_check(PictureTest.at_start({"reason": 5}, _file) == null, "no test asked for: a crash is told as before")
	t.start(["box", "glow"])
	t.begin("box")
	var on := PictureTest.at_start({"reason": 5, "crash": PackedStringArray(["signal 11"])}, _file)
	_check(on != null and on.result("box") == "stopped" and on.next() == "glow", "after a crash in the middle it goes on")
	on.begin("glow")
	on = PictureTest.at_start({}, _file)
	_check(on != null and on.result("glow") == "" and on.next() == "glow", "after the app was put away it does the part again")
	on.passed("glow")
	_check(PictureTest.at_start({}, _file) != null, "the result stays until it was read")
	on.close()
	_check(PictureTest.at_start({}, _file) == null, "then the game starts as ever")


func _test_words() -> void:
	var t := _again()
	t.start(["box", "glow"])
	t.begin("box")
	t.passed("box")
	t.begin("glow")
	t.after_a_crash(PackedStringArray(["signal 11", "#00 libGLES_mali.so"]))
	_check(t.text().contains("STOPPED: glow") and t.text().contains("#00 libGLES_mali.so") and t.text().contains("fine: box"), "the text names them: %s" % t.text().replace("\n", " | "))


# Each stop costs the player a new start: what cannot tell more is left out.
func _test_spared() -> void:
	var t := _again()
	t.start(["lava", "lava: flat", "water", "water: flat", "cottage", "the game's caves"])
	t.passed("lava")
	_check(t.next() == "water", "a material that is fine needs no changed one")
	t.begin("water")
	t.after_a_crash(PackedStringArray())
	_check(t.next() == "water: flat", "one that stops is tried without its relief")
	t.passed("water: flat")
	_check(not t.unfinished(), "and what is made of the materials would stop for sure (next: %s)" % t.next())
	_check(t.text().contains("not needed: lava: flat, cottage, the game's caves"), "what was left out is named: %s" % t.text().replace("\n", " | "))


# The same end twice is told once.
func _test_short() -> void:
	var t := _again()
	t.start(["box", "glow", "sun"])
	for part in ["box", "glow"]:
		t.begin(part)
		t.after_a_crash(PackedStringArray(["Fatal signal 11 (SIGSEGV), code 1, fault addr 0x0 in tid %d (VkThread), pid 7 (x)" % hash(part), "#00 0199a5ac libGLES_mali.so"]))
	_check(t.text().count("#00 0199a5ac") == 1 and t.text().contains("STOPPED: glow, as box"), "the same end is told once: %s" % t.text().replace("\n", " | "))


# Every program the Definitive look draws 3D with is in a part of its own, or in one the first phone has drawn (2026-12-24).
func _test_materials() -> void:
	var drawn := ["ground", "figure", "item", "wood", "leaves", "rock", "grass", "carved", "stone", "xray", "thatch", "shingles", "timber_plaster"]
	var unused := ["crypt_flame", "foliage"]
	for file in DirAccess.get_files_at("res://shaders/remake"):
		if file.ends_with(".gdshader") and (load("res://shaders/remake/" + file) as Shader).get_mode() == Shader.MODE_SPATIAL:
			var its := file.trim_prefix("remake_").trim_suffix(".gdshader")
			_check(its in drawn or its in unused or PictureTest.PROGRAMS.values().has(its), "%s has a part" % its)
	var flat := PictureTest.names().filter(func(n): return n.ends_with(PictureTest.FLAT))
	_check(flat.size() >= 6, "%d are tried without their relief: %s" % [flat.size(), flat])
	for name: String in flat:
		var code := PictureTest.flat(name).code
		_check(code.length() > 200 and RegEx.create_from_string("(?m)^\\s*NORMAL(_MAP)? *=").search(code) == null, "%s has none" % name)
	for name: String in PictureTest.HOUSE:
		var v := PictureTest.room(name, Vector2i(64, 64))
		var shown := v.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.name != "Box")
		_check(shown.size() >= 1, "%s: %d pieces" % [name, shown.size()])
		v.free()


# Every part is really built and drawn, one after the other.
func _test_parts() -> void:
	var names := PictureTest.PARTS.map(func(p): return p[0])
	_check(names.size() >= 20 and PictureTest.names().size() > names.size(), "%d parts" % names.size())
	var t := _again()
	t.start(names)
	var page := Page.new()
	page.test = t
	page.part_s = 0.0
	page.part_frames = 2
	root.add_child(page)
	page.place(Vector2(2400, 1080), 16.0, Rect2(90, 0, 2166, 1080))
	var ended := []
	page.done.connect(func(): ended.append(true))
	var end := Time.get_ticks_msec() + 60000
	while t.unfinished() and Time.get_ticks_msec() < end:
		await process_frame
	await process_frame
	var bad := names.filter(func(n): return t.result(n) != "fine" and not t.spared(n))
	_check(bad.is_empty(), "each is drawn (not: %s)" % [bad])
	_check(page.stage == null, "nothing of the last one is left")
	var copied := []
	page.put_on_clipboard = func(s: String) -> void: copied.append(s)
	_check(page.copy.visible and page.go_on.visible, "then the two buttons are there")
	page.copy.pressed.emit()
	_check(copied.size() == 1 and copied[0].contains("fine: "), "Copy takes the result")
	page.go_on.pressed.emit()
	_check(ended.size() == 1 and PictureTest.at_start({}, _file) == null, "Continue goes on to the game, and the test is over")
	page.free()


func _init() -> void:
	_file = OS.get_cache_dir().path_join("d1de_picture_test_%d.cfg" % OS.get_process_id())
	await process_frame
	_test_course()
	_test_start()
	_test_words()
	_test_short()
	_test_materials()
	_test_spared()
	await _test_parts()
	_check(float(RemakeDungeonLayer.light_map_enabled_set) == 0.0, "the dungeon's light map is off again")
	DirAccess.remove_absolute(_file)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails else 0)
