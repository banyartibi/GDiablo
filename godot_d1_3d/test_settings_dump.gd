@tool
extends SceneTree

# Engine-driven (run_tests.sh --all). SDL-free core, plan item 87, Task 1.
# needs-local: godot_d1_3d/bin
#
# Two modes:
# - D1DE_SETTINGS_DUMP=<file> (used by scripts/sdl_baseline.sh, which also sets D1DE_CONFIG_DIR): boots the
#   engine and writes every settings category, entry and value as sorted JSON to <file>. The baseline and every
#   later comparison read diablo.ini from that folder, never the player's own.
# - Otherwise (the suite): proves that D1DE_CONFIG_DIR is honoured. It copies the live diablo.ini into a temporary
#   folder with Graphics / "Show FPS" flipped, boots with D1DE_CONFIG_DIR pointing there, and expects the engine to
#   report the flipped value. The live diablo.ini is only read.

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	quit(1)

func _boot() -> Object:
	var bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	var waited := 0
	while not bridge.is_engine_ready() and waited < 500:
		OS.delay_msec(20)
		waited += 1
	if not bridge.is_engine_ready():
		return null
	return bridge

func _settings(bridge: Object) -> Array:
	var cats: Array = []
	for cat in bridge.get_settings_categories():
		var entries: Array = []
		for e in bridge.get_settings_entries(int(cat.get("id", 0))):
			entries.append(e)
		cats.append({"category": cat, "entries": entries})
	return cats

func _entry_bool(cats: Array, cat_name: String, entry_name: String) -> int:
	for c in cats:
		if str(c["category"].get("name", "")) != cat_name:
			continue
		for e in c["entries"]:
			if str(e.get("name", "")) == entry_name:
				return 1 if bool(e.get("bool_val", false)) else 0
	return -1

func _flip_show_fps(text: String) -> Dictionary:
	var lines := text.split("\n")
	var section := ""
	for i in lines.size():
		var line := lines[i].strip_edges()
		if line.begins_with("[") and line.ends_with("]"):
			section = line.substr(1, line.length() - 2)
		elif section == "Graphics" and line.begins_with("Show FPS="):
			var was := int(line.get_slice("=", 1))
			lines[i] = "Show FPS=%d" % (1 - was)
			return {"text": "\n".join(lines), "expected": 1 - was}
	return {}

func _init() -> void:
	var dump_path := OS.get_environment("D1DE_SETTINGS_DUMP")
	if dump_path != "":
		var bridge := _boot()
		if bridge == null:
			_fail("engine not ready")
			return
		var f := FileAccess.open(dump_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(_settings(bridge), "\t", true) + "\n")
		f.close()
		print("PASS: settings written to %s" % dump_path)
		quit(0)
		return

	print("--- D1DE_CONFIG_DIR: the engine reads diablo.ini from the given folder ---")
	var live := FileAccess.get_file_as_string(MPQ_DIR + "/diablo.ini")
	if live == "":
		_fail("no live diablo.ini to copy")
		return
	var flipped := _flip_show_fps(live)
	if flipped.is_empty():
		_fail("no Graphics / Show FPS line in the live diablo.ini")
		return
	var tmp := OS.get_cache_dir() + "/d1de_config_dir_test"
	DirAccess.make_dir_recursive_absolute(tmp)
	var out := FileAccess.open(tmp + "/diablo.ini", FileAccess.WRITE)
	var speed := RegEx.create_from_string("(?m)^Speed=\\d+")
	out.store_string(speed.sub(flipped["text"], "Speed=25"))
	out.close()
	OS.set_environment("D1DE_CONFIG_DIR", tmp)

	var bridge := _boot()
	if bridge == null:
		_fail("engine not ready")
		return
	var got := _entry_bool(_settings(bridge), "Graphics", "Show FPS")
	print("show_fps expected=%d got=%d" % [int(flipped["expected"]), got])
	if got != int(flipped["expected"]):
		_fail("the engine did not read diablo.ini from D1DE_CONFIG_DIR")
		return
	if FileAccess.get_file_as_string(MPQ_DIR + "/diablo.ini") != live:
		_fail("the live diablo.ini changed")
		return
	print("PASS: D1DE_CONFIG_DIR honoured, live diablo.ini untouched")

	print("--- the switches of the Bard, the Barbarian and the Warlock: found by key, at once in force, kept in diablo.ini ---")
	for extra in [["Test Bard", 4], ["Test Barbarian", 5], ["Warlock Class", 6]]:
		for on in [false, true]:
			var found := false
			for c in _settings(bridge):
				for e in c["entries"]:
					if str(e.get("key", "")) == extra[0]:
						found = true
						bridge.set_setting_bool(int(e["category_id"]), int(e["id"]), on)
			bridge.save_settings()
			var line := "%s=%d" % [extra[0], int(on)]
			if not found or bridge.is_class_allowed(extra[1]) != (on and (bridge.is_hellfire() or extra[1] == 6)) or not line in FileAccess.get_file_as_string(tmp + "/diablo.ini"):
				_fail("%s (found by key: %s, class allowed: %s)" % [line, found, bridge.is_class_allowed(extra[1])])
				return
	if FileAccess.get_file_as_string(MPQ_DIR + "/diablo.ini") != live:
		_fail("the live diablo.ini changed")
		return
	print("PASS: the three classes switched off and on")

	print("--- the phone's options in the main menu ---")
	var fixed := {}
	for c in _settings(bridge):
		for e in c["entries"]:
			fixed[str(e["key"])] = e.get("fixed_in_game")
	if [fixed.get("Test Bard"), fixed.get("Randomize Quests"), fixed.get("Code"), fixed.get("Run in Town"), fixed.get("Show FPS")] != [true, true, true, false, false]:
		_fail("what a running game does not let change: %s" % [fixed])
		return
	print("PASS: the engine tells what a running game does not let change")
	if bridge.get_speed() != 25:
		_fail("the speed kept from last time is 25, before the first game it says %d" % bridge.get_speed())
		return
	for want in [[-640, -960, 35], [-320, -480, 45]]:
		bridge.set_music_volume(want[0])
		bridge.set_sound_volume(want[1])
		bridge.set_speed(want[2])
		var got_now := []
		for i in 100:
			OS.delay_msec(20)
			got_now = [bridge.get_music_volume(), bridge.get_sound_volume(), bridge.get_speed()]
			if got_now == want:
				break
		bridge.save_settings()
		var ini := FileAccess.get_file_as_string(tmp + "/diablo.ini")
		if got_now != want or not ("Music Volume=%d" % want[0]) in ini or not ("Sound Volume=%d" % want[1]) in ini or not ("Speed=%d" % want[2]) in ini:
			_fail("music, sound and speed set outside a game: wanted %s, got %s" % [want, got_now])
			return
	print("PASS: music, sound and speed can be set outside a game and are kept")
	quit(0)
