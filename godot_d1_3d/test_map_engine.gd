extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). The map (plan item 147): what the engine tells of it (get_map_level, get_map_state), and
# its key, which goes from nothing to the small map, to the big one and to nothing again. The drawing is test_map_drawing.gd.
# needs-local: godot_d1_3d/bin

const SIDE := 40
const NEAR := 0.75              # of a place of the map: a wall and the hero who stands before it
enum {TYPE, FLAGS, SEEN}
enum {VERTICAL = 2, HORIZONTAL = 3}
const PASSAGE := 0x3f           # doors, arches, grates
const MAP := "Toggle Automap"


func _init() -> void:
	_check(open_menu(new_folder()), "the game starts")
	_check(bridge.get_map_level().is_empty() and bridge.get_map_state().is_empty(), "no map in the menu")
	bridge.create_hero(HERO, WARLOCK)
	_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
	_check(launch(false), "a game")
	_key()
	_town()
	for level in [1, 5, 9, 13]:
		_check(warp(level), "level %d" % level)
		_level(level)
	_scroll()
	_phone()
	_kept()
	finish()


func _press() -> void:
	act(func(): bridge.run_key_action(MAP, true))
	bridge.run_key_action(MAP, false)


func _shown() -> Array:
	var s: Dictionary = bridge.get_map_state()
	return [s["small"], s["big"]]


func _key() -> void:
	_check(_shown() == [false, false], "at first there is no map")
	_press()
	_check(_shown() == [true, false] and not bridge.is_automap_active(), "the key: the small one")
	_press()
	_check(_shown() == [true, true] and bridge.is_automap_active(), "again: the big one")
	_press()
	_check(_shown() == [false, false] and not bridge.is_automap_active(), "and again: none")
	_press()
	_press()
	act(func(): bridge.run_key_action("Hide Info Screens", true))
	bridge.run_key_action("Hide Info Screens", false)
	_check(_shown() == [true, false], "Space closes the big one, the small one stays")
	_press()
	_press()


func _town() -> void:
	var level: Dictionary = bridge.get_map_level()
	_check(level["cells"].size() == SIDE * SIDE * 3, "a place of the map has three numbers: what, how, how well known")
	_check(level["words"].size() == 2 and level["words"][0] == "Town", "its words, in English too: %s" % [level["words"]])
	_check(level["ways"].any(func(w): return w["msg"] == 0), "the way down to level 1: %s" % [level["ways"]])


func _cell(cells: PackedByteArray, at: Vector2i) -> Array:
	var i := (at.y * SIDE + at.x) * 3
	return [cells[i], cells[i + 1], cells[i + 2]]


func _level(number: int) -> void:
	var level: Dictionary = bridge.get_map_level()
	var state: Dictionary = bridge.get_map_state()
	var cells: PackedByteArray = level["cells"]
	var me: Array = state["players"].filter(func(p): return p["own"])
	_check(state["players"].size() == 1 and me.size() == 1 and me[0]["at"] == state["middle"], "%d: the hero, in the middle" % number)
	var at := Vector2i((state["middle"] as Vector2).floor())
	_check(_cell(cells, at)[SEEN] > 0, "%d: he knows where he stands" % number)
	var known := 0
	for i in SIDE * SIDE:
		known += int(cells[i * 3 + SEEN] > 0)
	_check(known > 4 and known < SIDE * SIDE / 2, "%d: and not much more yet (%d)" % [number, known])
	# a wall of the map is where the level has one: its line runs through cells nobody can walk
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var first := 15 if number == 9 else 16
	var walls := 0
	var right := 0
	for y in SIDE:
		for x in SIDE:
			var c := _cell(cells, Vector2i(x, y))
			if c[SEEN] == 0 or c[FLAGS] & PASSAGE or not c[TYPE] in [VERTICAL, HORIZONTAL]:
				continue
			walls += 1
			right += int(solid[(first + 2 * y) * 112 + first + 2 * x] != 0)
	_check(walls == 0 or right >= walls * 0.9, "%d: the walls are where they are in the level (%d of %d)" % [number, right, walls])
	_check(level["ways"].all(func(w): return _near_known(cells, w["at"])), "%d: no stairs he has not seen: %s" % [number, level["ways"]])
	_check(level["words"][0].contains(str(number)), "%d: %s" % [number, level["words"]])


func _near_known(cells: PackedByteArray, at: Vector2) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if _cell(cells, (Vector2i(at.round()) + Vector2i(dx, dy)).clampi(0, SIDE - 1))[SEEN] > 0:
				return true
	return false


func _scroll() -> void:
	_press()
	_press()
	var before: Vector2 = bridge.get_map_state()["middle"]
	for i in 60:
		bridge.send_key_event(1073741904, true)           # the left arrow
		bridge.send_key_event(1073741904, false)
	_until(func(): return bridge.get_map_state()["middle"] != before, 1000)
	OS.delay_msec(500)
	var after: Vector2 = bridge.get_map_state()["middle"]
	_check(after.x < before.x and after.y > before.y, "the arrow keys move the big map: %s -> %s" % [before, after])
	_check(after.x >= -1.0 and after.y <= SIDE + 1.0, "but not off the level")
	var wide: int = bridge.get_map_state()["scale"]
	bridge.send_key_event(43, true)                        # +
	bridge.send_key_event(43, false)
	_check(_until(func(): return bridge.get_map_state()["scale"] > wide, 1000), "+ enlarges it")
	_press()
	_press()
	_press()
	_check(bridge.get_map_state()["middle"] == before, "opened again it stands over the hero")
	_press()


## A phone has the small map always; there the key, which a tap on it sends, opens and closes the big one.
func _phone() -> void:
	act(func(): bridge.set_touch_controls(true))
	_press()
	_check(bridge.is_automap_active(), "on a phone: at once the big one")
	_press()
	_check(not bridge.is_automap_active(), "and closed")
	act(func(): bridge.set_touch_controls(false))


func _kept() -> void:
	_check(_shown() == [false, false], "none again")
	_press()
	_check(save_and_load() and _shown() == [true, false], "a loaded game keeps the small map")
	_check(_until(func(): return "Small Map=1" in FileAccess.get_file_as_string(folder.path_join("diablo.ini")), 2000), "and the next start will")
