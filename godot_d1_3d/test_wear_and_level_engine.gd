extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 116. Owner, 2026-12-27: "there is no sound for a new level", and "an armour I
# wore was gone; I think its durability ran out, but there was no sound and no sign". The engine tells of both, and the
# townsmen's names are whole in Hungarian.
# needs-local: godot_d1_3d/bin

const STAFF := 4             # INVLOC_HAND_LEFT
const SET_DURABILITY := 31   # place * 1000 + durability
const WEAR := 32
const EXPERIENCE := 33
const LEVEL_UP := "sounds/level_up.wav"
const BROKE := "sounds/item_broke.wav"


func _init() -> void:
	match OS.get_environment("D1DE_TEST_PART"):
		"":
			var other := new_folder() + "_hu"
			DirAccess.make_dir_absolute(other)
			var ini := FileAccess.get_file_as_string(HOME_DIR.path_join("diablo.ini"))
			FileAccess.open(other.path_join("diablo.ini"), FileAccess.WRITE).store_string(RegEx.create_from_string("(?m)^Code=.*$").sub(ini, "Code=hu"))
			var names := beside("in Hungarian", other)
			_check(start(1), "a new Warlock in the Cathedral")
			dev(GOD, 0)
			_a_new_level()
			_worn_out()
			finished(names)
			for at in [folder, other]:
				remove_folder(at)
		"in Hungarian":
			_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and bridge.create_hero(HERO, WARLOCK), "a new Warlock")
			_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
			_check(launch(false) and hungarian(), "in a Hungarian Town")
			var names: Array = bridge.get_active_monsters_data().map(func(m): return m["name"])
			_check(names.any(func(n): return "Kovács" in n or "kovács" in n) and not names.any(func(n): return "Ã" in n), "the townsmen's names are whole: %s" % [names])
	finish()


## The sounds since the last call.
func _sounds() -> Array:
	return bridge.poll_audio_events().map(func(e): return str(e["path"]))


func _said() -> String:
	return str(bridge.get_messages(0))


func _a_new_level() -> void:
	_sounds()
	dev(EXPERIENCE, 100)
	_check(info()["level"] == 1 and LEVEL_UP not in _sounds(), "some experience makes no sound")
	dev(EXPERIENCE, 6000)
	var level: int = info()["level"]
	_check(level >= 3 and _sounds().count(LEVEL_UP) == 1, "two levels at once sound once (level %d)" % level)


func _worn_out() -> void:
	var staff: String = worn(STAFF)["name"]
	_check(bridge.get_player_durability_warnings().is_empty(), "a good staff is no news")
	dev(SET_DURABILITY, STAFF * 1000 + 6)
	dev(WEAR, STAFF)
	var worn_out: Array = bridge.get_player_durability_warnings()
	_check(worn_out.size() == 1 and worn_out[0]["curs_id"] == worn(STAFF)["curs_id"] and worn_out[0]["durability"] == 5, "with 5 left the HUD shows it, with its picture %s" % [worn_out])
	_check("Nearly worn out: " + staff in _said(), "and a line says so")
	dev(SET_DURABILITY, STAFF * 1000 + 1)
	_sounds()
	dev(WEAR, STAFF)
	_check(worn(STAFF).is_empty() and _sounds().count(BROKE) == 1, "it breaks with a sound")
	_check("Broken: " + staff in _said(), "and with a word: %s" % _said().left(300))
