extends "res://warlock_binding.gd"

# Engine-driven (run_tests.sh --all). Plan item 149: Blizzard's free demo alone, out of its installer, from the menu to its
# last level: the Warrior, and the Warlock in the Warrior's pictures with all of his spells. Two games side by side.
# needs-local: godot_d1_3d/bin scratch/shareware/dl/diablosw.exe

const GamePaths = preload("res://scripts/platform/game_paths.gd")
const Demo = preload("res://scripts/platform/game_demo.gd")
static var INSTALLER := (OS.get_environment("D1DE_TEST_REPO") if OS.has_feature("template") else ProjectSettings.globalize_path("res://..")).path_join("scratch/shareware/dl/diablosw.exe")
const OTHER_NAME := "\u00c1rv\u00edz demo.bin"
const DOOM_SERPENTS := 16
const BLOOD_RITUAL := 17
const DRAIN_LIFE := 54
const DEMONIC_FURY := 55
const TRADE_PLACES := 56

var complaint := ""


func _complaint() -> String:
	complaint += bridge.take_fatal_error()
	return complaint


func _init() -> void:
	var part := OS.get_environment("D1DE_TEST_PART")
	if part.begins_with("Restrict"):
		_restrict(part == "RestrictPlain")
		finish()
		return
	if part != "":
		_play(OS.get_environment("D1DE_TEST_FOLDER"), 0 if part == "Warrior" else WARLOCK)
		finish()
		return
	var first := OS.get_cache_dir().path_join("d1de_demo_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(first)
	var demo = Demo.new()
	demo.target = first
	var start := Time.get_ticks_msec()
	_check(demo.unpack(INSTALLER, demo.sources[0][1]) == "" and Array(DirAccess.get_files_at(first)) == ["spawn.mpq"], "the demo's data comes out of Blizzard's installer (%d ms)" % (Time.get_ticks_msec() - start))
	demo.free()
	DirAccess.rename_absolute(first.path_join("spawn.mpq"), first.path_join(OTHER_NAME))
	var games := {}
	for who in ["Warrior", "Warlock"]:
		games[first + "_" + who] = beside(who, first + "_" + who)
	for whole in ["RestrictPlain", "RestrictHellfire"]:
		games[first + "_" + whole] = beside(whole, first + "_" + whole)
	for place in games:
		finished(games[place])
		remove_folder(place)
	remove_folder(first)
	finish()


func _play(at: String, hero_class: int) -> void:
	DirAccess.make_dir_recursive_absolute(at)
	# the file stays in another folder under another name; the engine is told where
	GamePaths.places_file = at.path_join("places.cfg")
	GamePaths.remember("spawn.mpq", at.get_slice("_W", 0).path_join(OTHER_NAME))
	_check(GamePaths.only_demo(at) and GamePaths.can_start(at), "the demo is enough to start")
	GamePaths.tell_engine(at)
	OS.set_environment("D1DE_SAVE_DIR", at)
	OS.set_environment("D1DE_CONFIG_DIR", at)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(at)
	_check(_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 20000), "the menu comes: %s" % _complaint())
	_check(range(8).filter(func(c): return bridge.is_class_allowed(c)) == [0, WARLOCK] and not bridge.is_hellfire(), "plain Diablo with the Warrior and the Warlock")
	bridge.menu_select_single_player()
	_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000)
	_check(not bridge.create_hero("Moreina", 1) and bridge.create_hero(HERO, hero_class), "no Rogue, but a hero of class %d" % hero_class)
	_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
	_check(launch(false), "in Town: %s" % _complaint())
	if hero_class == WARLOCK:
		_cast_everything()
	dev(GOD, 0)
	_check(warp(2), "level 2, the last one: %s" % _complaint())
	_check(save() and FileAccess.file_exists(at.path_join("spawn_0.sv")), "leaving saves the demo's kind of file")
	_check(load_last(), "and it loads again")
	_check(_complaint() == "", "no complaint")


## The whole game with "Restrict to Shareware" on, as the player sets it in the menu: the demo's classes, saves and levels.
func _restrict(plain: bool) -> void:
	var at := new_folder(plain)
	_write_options(at, {"Shareware": 0, "Game": 2 if plain else 1, "Test Bard": 1, "Test Barbarian": 1, "Warlock Class": 1})
	_check(open_menu(at) and bridge.is_hellfire() != plain, "the whole game, Hellfire %s" % (not plain))
	var allowed := func() -> Array: return range(8).filter(func(c): return bridge.is_class_allowed(c))
	var all: Array = allowed.call()
	_check(all == ([0, 1, 2, WARLOCK] if plain else [0, 1, 2, 3, 4, 5, WARLOCK]), "all of its classes: %s" % [all])
	_check(_switch("Shareware", true), "the switch is there")
	var fewer: Array = allowed.call()
	_check(fewer == [0, WARLOCK], "on: the Warrior and the Warlock: %s" % [fewer])
	_check([1, 2, 3, 4, 5].all(func(c): return not bridge.create_hero("Moreina", c)), "no other can be made either")
	_check(_switch("Warlock Class", false) and allowed.call() == [0], "the Warlock only where he is switched on: %s" % [allowed.call()])
	_switch("Warlock Class", true)
	_switch("Shareware", false)
	_check(allowed.call() == all, "off: all again")
	_switch("Shareware", true)
	_check(bridge.create_hero(HERO, 0), "a Warrior")
	_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
	_check(launch(false) and warp(2), "on level 2")
	dev(GOD, 0)
	var end := _stairs_down()
	_check(end == "stopped", "no way to level 3: %s" % end)
	_check(save() and Array(DirAccess.get_files_at(at)).any(func(f): return f.begins_with("spawn_")) and not Array(DirAccess.get_files_at(at)).any(func(f): return f.begins_with("single_")), "saved as the demo's: %s" % [DirAccess.get_files_at(at)])
	remove_folder(at)


## He goes onto the stairs down: "stopped" with the engine's word about it, or the level he comes to.
func _stairs_down() -> String:
	for way in bridge.get_level_triggers():
		if int(way["msg"]) == 0:
			var to := Vector2i(way["x"], way["y"])
			dev(LEARN, 23 * 100 + 5)
			bridge.bind_spell_hotkey(23, SPELL, 0)
			bridge.cast_at_cell(0, to)
			_until(func(): return hero().distance_to(to) < 3.0, 3000)
			var said := func() -> bool: return str(bridge.get_messages(0)).contains("shareware")
			for n in 8:
				bridge.walk_to_tile(to.x, to.y)
				if _until(func(): return said.call() or bridge.get_current_level() != 2, 1000):
					break
			return "stopped" if said.call() and bridge.get_current_level() == 2 else "level %d, he at %s, stairs %s" % [bridge.get_current_level(), hero(), to]
	return "no stairs"


## In the lines where they stand: they are in more than one section.
func _write_options(at: String, values: Dictionary) -> void:
	var path := at.path_join("diablo.ini")
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for n in lines.size():
		var key := lines[n].get_slice("=", 0)
		if values.has(key):
			lines[n] = "%s=%d" % [key, values[key]]
	FileAccess.open(path, FileAccess.WRITE).store_string("\n".join(lines))


func _switch(key: String, on: bool) -> bool:
	for category in bridge.get_settings_categories():
		for entry in bridge.get_settings_entries(int(category["id"])):
			if entry["key"] == key:
				bridge.set_setting_bool(int(category["id"]), int(entry["id"]), on)
				return true
	return false


func _cast_everything() -> void:
	_check(warp(1), "in the Cathedral")
	_check(pact()["alive"] if pact().has("alive") else holds(20), "his own demon is with him: %s" % [pact()])
	for spell in [BLOOD_ARROW, DRAIN_LIFE, DEMONIC_FURY, TRADE_PLACES, BLOOD_RITUAL, DOOM_SERPENTS]:
		dev(LEARN, spell * 100 + 1)
	clear_the_room()
	for spell in [BLOOD_ARROW, DRAIN_LIFE, DOOM_SERPENTS]:
		var it: int = spawn(ZOMBIE)[0]
		dev(STONE, it)
		dev(HERO_LIFE, 60)
		bridge.bind_spell_hotkey(spell, SPELL, 0)
		var hurt := false
		for n in 6:
			set_life(it, 500)
			cast_on(it)
			hurt = hurt or _until(func(): return hp(it) < 500, 1500)
		_check(hurt, "spell %d hurts" % spell)
		set_life(it, 0)
	dev(HERO_LIFE, 60)
	bridge.bind_spell_hotkey(DEMONIC_FURY, SPELL, 0)
	bridge.cast_at_cell(0, hero() + Vector2i(1, 0))
	_check(_until(func(): return int(pact()["fury"]) > 0, 1500), "Demonic Fury")
	var fallen: int = spawn(FALLEN_ONE)[0]
	bridge.bind_spell_hotkey(BIND, SKILL, 0)
	_check(bind(fallen), "a Fallen One is his %s" % why)
	dev(HERO_LIFE, 60)
	var before := hero()
	bridge.bind_spell_hotkey(TRADE_PLACES, SPELL, 0)
	cast_on(fallen)
	_check(_until(func(): return hero() != before, 1500), "Trade Places")
	dev(HERO_LIFE, 60)
	bridge.bind_spell_hotkey(BLOOD_RITUAL, SPELL, 0)
	cast_on(fallen)
	_check(_until(func(): return not pact()["bound"].has(fallen), 2500), "Blood Ritual")
	dev(HERO_LEVEL, 16)
	_check(warp(2) and warp(1) and _complaint() == "", "a demon of level 16 keeps the shape that the demo has")
