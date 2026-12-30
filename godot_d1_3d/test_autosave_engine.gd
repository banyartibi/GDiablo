extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 160 (owner, 2026-12-30): beside the hero's own save the game keeps a second one, a hero of
# its own called <name>_autosave: at a new level of the hero, on another level of the dungeon, every so many minutes. The save that is
# played is never written, nor is the stash that all heroes share.
# needs-local: godot_d1_3d/bin

const EngineSetting = preload("res://scripts/ui/engine_setting.gd")
const HeroSaves = preload("res://scenes/menu/remake/hero_saves.gd")
const BAG := 1
const STASH := 3
const TALK := 8
const GILLIAN := 4
const CAP := 48
const HEALING := 77
const TAKE_GOLD := 12
const GIVE_GOLD := 9
const SECOND := HERO + "_autosave"

var _seen := 0


func _init() -> void:
	match OS.get_environment("D1DE_TEST_PART"):
		"list":
			_list()
		"minutes":
			_minutes()
			remove_folder(folder)
		_:
			var minutes := beside("minutes", "")      # it only waits
			_play()
			again("list", folder)
			remove_folder(folder)
			finished(minutes)
	finish()


func _play() -> void:
	_check(start(0), "a new Warlock in Town")
	_switched_off()
	_new_level_of_the_hero()
	_new_level_of_the_dungeon()
	_not_dead_and_not_with_a_thing_in_hand()
	_stash_goes_along()
	_played_on()
	bridge.quit_engine()
	bridge.free()
	bridge = null


## Leaving saves and stops the world behind the menu: Esc, and it goes on.
func save() -> bool:
	var ok := super()
	bridge.send_key_event(4194305, true)
	bridge.send_key_event(4194305, false)
	OS.delay_msec(300)
	return ok


func _file(number: int) -> String:
	return folder.path_join("single_%d.hsv" % number)


func _sum(path: String) -> String:
	return FileAccess.get_md5(path) if FileAccess.file_exists(path) else "none"


func _set_interval(minutes: String) -> void:
	var it = EngineSetting.find(bridge, "Gameplay", "Autosave Interval")
	bridge.set_setting_list(int(it["cat_id"]), int(it["id"]), Array(it["list_options"]).find(minutes))


func _shown() -> String:
	return EngineSetting.find(bridge, "Gameplay", "Autosave Interval")["list_options"].reduce(func(a, b): return a + " " + b)


## The hero gains a level; waits until this file is another one.
func _rises(level: int, number: int, max_ms := 4000) -> bool:
	var was := _sum(_file(number))
	dev(HERO_LEVEL, level)
	var ok := _until(func(): return _sum(_file(number)) != was and not FileAccess.file_exists(_file(number) + ".new"), max_ms)
	OS.delay_msec(100)
	return ok


func _load(number: int) -> bool:
	bridge.dev_load_save_slot(number)
	OS.delay_msec(700)
	return _in_game()


func _switched_off() -> void:
	var it = EngineSetting.find(bridge, "Gameplay", "Autosave")
	_check(it != null and int(it["type"]) == 0 and not it["bool_val"], "a switch, off at first")
	_check(_shown() == "0 1 3 5 10 30", "the minutes: %s" % _shown())
	_check(save(), "his own save")
	dev(HERO_LEVEL, 2)
	OS.delay_msec(800)
	_check(not FileAccess.file_exists(_file(1)), "off: a new level makes no second save")


func _new_level_of_the_hero() -> void:
	_set_interval("0")
	EngineSetting.set_bool(bridge, "Gameplay", "Autosave", true)
	OS.delay_msec(500)
	_check(not FileAccess.file_exists(_file(1)), "switched on: what was before does not count")
	var own := _sum(_file(0))
	_check(_rises(3, 1), "a new level of the hero: a second save")
	var messages: Dictionary = bridge.get_messages(0)
	_check(str(messages).contains("Autosaved") or hungarian(), "a line says so")
	_check(_sum(_file(0)) == own, "his own save is the same file, byte for byte")


func _new_level_of_the_dungeon() -> void:
	var was := _sum(_file(1))
	_check(warp(1) and _until(func(): return _sum(_file(1)) != was, 4000), "another level of the dungeon")
	_check(_load(1), "the second save can be played")
	_check(info()["name"] == SECOND and int(info()["level"]) == 3 and bridge.get_current_level() == 1, "%s, level %d, in the Cathedral" % [info()["name"], int(info()["level"])])
	was = _sum(_file(1))
	OS.delay_msec(500)
	_check(_sum(_file(1)) == was and not FileAccess.file_exists(_file(2)), "a load is no arrival")
	_check(_load(0) and info()["name"] == HERO and int(info()["level"]) == 1 and bridge.get_current_level() == 0, "his own save is where he left it: level %d, in Town" % int(info()["level"]))


func _not_dead_and_not_with_a_thing_in_hand() -> void:
	dev(STRIP, 0)
	dev(GIVE, CAP)
	_pick_up()
	_check(not _rises(4, 1, 1200), "nothing is saved while a thing hangs on the mouse")
	var was := _sum(_file(1))
	act(func(): bridge.click_inventory_slot(BAG, 0))
	_check(_until(func(): return _sum(_file(1)) != was, 3000) and bridge.get_player_backpack().size() == 1, "it is back in the bag: now it is saved")
	_pick_up()
	dev(HERO_LEVEL, 5)
	was = _sum(_file(1))
	dev(HERO_LIFE, 0)
	_check(_until(func(): return bridge.is_player_dead(), 3000) and not _until(func(): return _sum(_file(1)) != was, 1200), "a dead hero is not saved")
	_check(_load(0), "again from his own save")


func _pick_up() -> void:
	var it: Dictionary = bridge.get_player_backpack()[0]
	act(func(): bridge.click_inventory_slot(BAG, int(it["cell_y"]) * 10 + int(it["cell_x"])))
	_check(bridge.get_player_backpack().is_empty() and bridge.has_held_item(), "the cap hangs on the mouse")


func _open_stash() -> void:
	bridge.set_ui_panels(0, 0)
	dev(TALK, GILLIAN)
	_until(func(): return not bridge.get_current_menu_items().is_empty(), 1500)
	var rows: Array = bridge.get_current_menu_items()
	for i in rows.size():
		if ("árol" if hungarian() else "torage") in str(rows[i]["text"]) and rows[i]["selectable"]:
			act(func(): bridge.activate_modal_item(i))
			break
	_check(_until(bridge.is_stash_open, 1500), "the stash is open")
	OS.delay_msec(200)


func _names(things: Array) -> Array:
	var names := things.map(func(i): return i["name"])
	names.sort()
	return names


func _move(from: int, thing: Dictionary, to: int) -> void:
	act(func(): bridge.move_item(from, int(thing["cell_y"]) * 10 + int(thing["cell_x"]), to, -1))


func _stash_goes_along() -> void:
	var file := folder.path_join("stash.hsv")
	dev(STRIP, 0)
	dev(GIVE, CAP)
	_open_stash()
	_move(BAG, bridge.get_player_backpack()[0], STASH)
	var cap := _names(bridge.get_stash_items())
	bridge.close_stash()
	_check(cap.size() == 1 and bridge.get_player_backpack().is_empty() and save(), "his own save, a cap in the stash: %s" % [cap])
	dev(GIVE, HEALING)
	var potion := _names(bridge.get_player_backpack())
	_check(potion.size() == 1 and potion != cap, "a potion in the bag: %s" % [potion])
	_open_stash()
	_move(BAG, bridge.get_player_backpack()[0], STASH)
	_move(STASH, bridge.get_stash_items().filter(func(i): return i["name"] == cap[0])[0], BAG)
	_check(_names(bridge.get_stash_items()) == potion and _names(bridge.get_player_backpack()) == cap, "changed for one another")
	bridge.close_stash()
	var written := _sum(file)
	_check(_rises(6, 1) and _sum(file) == written, "an autosave: the stash's file is the same")
	_check(_load(1) and _names(bridge.get_player_backpack()) == cap and _stashed() == potion, "in the second save he has the cap, and the potion lies in the stash: %s %s" % [_names(bridge.get_player_backpack()), _stashed()])
	_check(_load(0) and bridge.get_player_backpack().is_empty() and _stashed() == cap, "in his own the cap lies in the stash: %s" % [_stashed()])


func _stashed() -> Array:
	_open_stash()
	var names := _names(bridge.get_stash_items())
	bridge.close_stash()
	return names


## Whoever plays the second save has a hero of his own from its first save on.
func _played_on() -> void:
	_check(_load(1) and info()["name"] == SECOND, "the second save is played")
	var was := _sum(_file(1))
	_check(_rises(8, 2) and _sum(_file(1)) == was, "its autosave is a third one, and it is not touched itself")
	_check(save(), "it is saved as a hero is")
	was = _sum(_file(1))
	_check(_load(2) and info()["name"] == HERO + "_autosave2" and int(info()["level"]) == 8, "the third is called %s" % info()["name"])
	_check(_load(0) and _rises(2, 3) and _sum(_file(1)) == was, "an autosave of the first hero leaves it alone now and gets a place of its own")
	_check(_load(3) and info()["name"] == HERO + "_autosave3" and int(info()["level"]) == 2, "called %s" % info()["name"])


func _minutes() -> void:
	_check(start(0) and save(), "another new Warlock, saved")
	_set_interval("1")
	EngineSetting.set_bool(bridge, "Gameplay", "Autosave", true)
	var from := Time.get_ticks_msec()
	_check(not _until(func(): return FileAccess.file_exists(_file(1)), 50000), "every minute: not before")
	_check(_until(func(): return FileAccess.file_exists(_file(1)), 14000), "after %.1f seconds" % ((Time.get_ticks_msec() - from) / 1000.0))


## The choice of heroes, in a process of its own.
func _list() -> void:
	_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")), "the choice of heroes")
	var owner := func() -> Dictionary:
		var of := {}
		for h: Dictionary in bridge.get_hero_list():
			of[h["name"]] = int(h["autosave_of"])
		return of
	_check(owner.call() == {HERO: -1, SECOND: -1, HERO + "_autosave2": 1, HERO + "_autosave3": 0}, "whose each is: %s" % [owner.call()])
	var order := HeroSaves.allowed(bridge, bridge.get_hero_list()).map(func(h): return h["name"])
	_check(order == [HERO, HERO + "_autosave3", SECOND, HERO + "_autosave2"], "each autosave after its hero: %s" % [order])
	_check(bridge.delete_hero(0), "the first hero is deleted")
	OS.delay_msec(300)
	_check(owner.call() == {SECOND: -1, HERO + "_autosave2": 1, HERO + "_autosave3": -1}, "his autosave stays, as a hero of its own: %s" % [owner.call()])
	_check(bridge.create_hero(HERO, WARLOCK), "a new one with his name")
	OS.delay_msec(300)
	_check(owner.call() == {HERO: -1, SECOND: -1, HERO + "_autosave2": 1, HERO + "_autosave3": -1}, "gets a free place, and nobody belongs to him: %s" % [owner.call()])
