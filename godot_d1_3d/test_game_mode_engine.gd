extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 149: with all of Hellfire's files there, "Game Mode" in the settings decides at
# the start what is played, and the settings show what runs. Three starts side by side, one for each value in diablo.ini.
# needs-local: godot_d1_3d/bin

const STARTS := {"0": true, "1": true, "2": false}     # Game= (nothing chosen yet, Hellfire, Diablo) -> Hellfire runs
const NIGHTMARE := 1


func _init() -> void:
	var part := OS.get_environment("D1DE_TEST_PART")
	if part == "listed":
		_listed_again(OS.get_environment("D1DE_TEST_FOLDER"))
	elif part != "":
		_start(part)
	else:
		var games := STARTS.keys().map(func(value): return beside(value, ""))
		for game in games:
			finished(game)
	finish()


func _start(value: String) -> void:
	var at := new_folder()
	var path := at.path_join("diablo.ini")
	var ini := FileAccess.get_file_as_string(path)
	for line in {"Game": value, "Shareware": "0", "Test Bard": "0", "Test Barbarian": "0"}.keys():
		ini = RegEx.create_from_string("(?m)^%s=\\d+" % line).sub(ini, "%s=%s" % [line, {"Game": value}.get(line, "0")], true)
	FileAccess.open(path, FileAccess.WRITE).store_string(ini)
	_check(open_menu(at), "Game=%s: the menu comes" % value)
	var hellfire: bool = STARTS[value]
	_check(bridge.is_hellfire() == hellfire, "Hellfire runs: %s" % bridge.is_hellfire())
	_check(_classes() == ([0, 1, 2, 3, 6] if hellfire else [0, 1, 2, 6]), "its classes: %s" % [_classes()])
	_check(_shown() == ("Hellfire" if hellfire else "Diablo"), "the settings say %s" % _shown())
	_check(bridge.create_hero(HERO, 0), "a hero")
	_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
	bridge.launch_hero_game(int(bridge.get_hero_list()[0]["save_num"]), NIGHTMARE, false)
	_check(_in_game() and save(), "he plays, and is saved")
	_check(FileAccess.file_exists(at.path_join("single_0.hsv" if hellfire else "single_0.sv")), "as a hero of that game")
	bridge.quit_engine()
	bridge = null
	again("listed", at)
	remove_folder(at)


## The next start. The list reads the difficulty in the saved game itself, whose parts are longer in Hellfire (plan item 153).
func _listed_again(at: String) -> void:
	_check(open_menu(at) and _until(func(): return not bridge.get_hero_list().is_empty(), 5000), "he is in the list")
	_check(int(bridge.get_hero_list()[0]["saved_difficulty"]) == NIGHTMARE, "with a saved game of Nightmare (%s)" % bridge.get_hero_list()[0]["saved_difficulty"])


func _classes() -> Array:
	return range(8).filter(func(c): return bridge.is_class_allowed(c))


func _shown() -> String:
	for category in bridge.get_settings_categories():
		for entry in bridge.get_settings_entries(int(category["id"])):
			if entry["key"] == "Game":
				return ["Diablo", "Hellfire"][int(entry["list_index"])]
	return "nothing"
