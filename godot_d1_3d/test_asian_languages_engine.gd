extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Japanese, Korean and Chinese without DevilutionX's fonts.mpq (plan item 137): the engine
# has no pictures of their letters, so it counts their widths, and the game writes them with the system's fonts.
# needs-local: godot_d1_3d/bin

const NAMES := {"ja": "日本語", "ko": "한국어", "zh_CN": "汉语", "zh_TW": "漢語"}
const LINE := 543 / 30         # letters: the width the engine breaks a speech at, in its size


func _init() -> void:
	_check(not FileAccess.file_exists(HOME_DIR.path_join("fonts.mpq")), "there is no fonts.mpq here, or this tests nothing")
	var at := new_folder()
	var ini := FileAccess.get_file_as_string(at.path_join("diablo.ini"))
	FileAccess.open(at.path_join("diablo.ini"), FileAccess.WRITE).store_string(RegEx.create_from_string("(?m)^Code=.*").sub(ini, "Code=ja"))
	_check(open_menu(at), "the game starts")
	_check(bridge.get_language_code() == "ja", "in Japanese, as its settings say (%s)" % bridge.get_language_code())
	var row := _language()
	_check(NAMES.values().all(func(n): return n in row["list_options"]), "all four can be chosen: %s" % [row["list_options"]])
	bridge.create_hero(HERO, WARLOCK)
	_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
	_check(launch(false), "a game")
	for code: String in NAMES:
		row = _language()
		bridge.set_setting_list(row["category_id"], row["id"], row["list_options"].find(NAMES[code]))
		_check(_until(func(): return bridge.get_language_code() == code, 2000), "%s can be chosen in the game" % code)
		_speech(code)
		_map(code)
	row = _language()
	bridge.set_setting_list(row["category_id"], row["id"], row["list_options"].find("English"))
	_until(func(): return bridge.get_language_code() == "en", 2000)
	_check(bridge.get_map_level()["words"] == ["Town", "Difficulty: Normal"], "and in English again: %s" % [bridge.get_map_level()["words"]])
	finish()


func _language() -> Dictionary:
	for c in bridge.get_settings_categories():
		for e in bridge.get_settings_entries(c["id"]):
			if e["key"] == "Code":
				return e
	return {}


func _speech(code: String) -> void:
	act(func(): bridge.select_quest(1))
	_check(_until(bridge.is_qtext_active, 2000), "%s: a speech" % code)
	var lines: Array = bridge.get_qtext_lines()
	var letters := lines.map(func(l): return RegEx.create_from_string("[\\x{1100}-\\x{11ff}\\x{3000}-\\x{ffef}]").search_all(l).size())
	_check(letters.max() <= LINE and letters.max() >= LINE - 4, "%s: its lines are as long as the panel is wide: %s letters" % [code, letters])
	act(func(): bridge.dismiss_qtext())
	_until(func(): return not bridge.is_qtext_active(), 2000)


func _map(code: String) -> void:
	var words: Array = bridge.get_map_level()["words"]
	_check(words.size() == 2 and not "".join(words).contains("?"), "%s: the map's words: %s" % [code, words])
