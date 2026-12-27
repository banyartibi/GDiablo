extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 116, the engine's half of test_floor_click.gd: a click with Shift strikes and
# casts from where the hero stands, a name on the floor is its item, and a Warlock's staff is as fast as the Monk's.
# needs-local: godot_d1_3d/bin

const MONK := 3
const ATTACK := 4
const CASTS := 9
const LEFT := 1
const RIGHT := 3
const SHIFT := 1 << 1
const WAYS := [Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0), Vector2i(0, -3), Vector2i(3, 3), Vector2i(-3, -3), Vector2i(4, 0), Vector2i(2, -2)]


func _init() -> void:
	match OS.get_environment("D1DE_TEST_PART"):
		"":
			var other := new_folder() + "_monk"
			DirAccess.make_dir_absolute(other)
			DirAccess.copy_absolute(HOME_DIR.path_join("diablo.ini"), other.path_join("diablo.ini"))
			var monk := beside("the Monk", other)
			_check(start(1), "a new Warlock in the Cathedral")
			dev(GOD, 0)
			_no_hidden_buttons()
			_no_menu_behind_the_menu()
			_map_is_under_him()
			_strikes_where_he_stands(true)
			_check(_ticks_of_a_blow() == 11, "a blow of his staff takes 11 ticks: the hit comes when the Monk's does (%d)" % _ticks)
			_name_is_its_item()
			_strikes_where_he_stands()      # the last: his walk may end on the stairs
			finished(monk)
			for at in [folder, other]:
				remove_folder(at)
		"the Monk":
			_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and bridge.create_hero(HERO, MONK), "a new Monk")
			_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
			_check(launch(false) and warp(1), "in the Cathedral")
			dev(GOD, 0)
			_check(_ticks_of_a_blow() == 12, "a blow of his staff takes 12 ticks (%d)" % _ticks)
	finish()


var _ticks := 0


func _mode() -> int:
	return int(bridge.get_read_gate_state()["pmode"])


func _place(cell: Vector2i) -> Vector2i:
	return bridge.map_world_to_screen(Vector2((cell.x - cell.y) * 32.0, (cell.x + cell.y) * 16.0 + 16.0))


func _click(cell: Vector2i, button: int, held := 0) -> void:
	var at := _place(cell)
	bridge.send_input(1, 0, 0, at.x, at.y)
	OS.delay_msec(120)
	bridge.send_input(2, button, 1 | held, at.x, at.y)
	bridge.send_input(2, button, held, at.x, at.y)


## Owner, 2026-12-27: "sometimes the menu comes up by itself, or a potion leaves the belt, though nobody clicked there; as if
## there were hidden buttons". There were: those of the panel of 1996 (its menu, map, quest, bag and book buttons, its belt and
## the plus of a new level), under the picture Godot draws. A click that comes to the engine is one on the world, everywhere.
func _no_hidden_buttons() -> void:
	var state := func() -> Dictionary:
		return {"menu": bridge.is_modal_active(), "panels": bridge.get_ui_panels(), "map": bridge.is_automap_active(), "speedbook": bridge.is_speedbook_open(),
			"hand": bridge.get_cursor_id(), "belt": bridge.get_belt_items().map(func(b): return b["name"])}
	_check(state.call()["belt"].any(func(name): return name != "") and not state.call()["menu"], "he has a potion in his belt")
	var middle: int = bridge.get_frame_width() / 2
	var high: int = bridge.get_frame_height()
	var found := _changed_by_clicks(state, Rect2i(middle - 320, high - 175, 640, 175))
	_check(found.is_empty(), "no click on the world opens a menu or a window or takes from the belt %s" % [found])
	_until(func(): return _mode() == 0, 3000)


## The game menu is Godot's as well: a click beside it must not reach the rows the engine once had there.
func _no_menu_behind_the_menu() -> void:
	_escape()
	if not _until(func(): return bridge.is_modal_active(), 1000):
		_check(false, "the menu opens")
		return
	var rows := func() -> Dictionary: return {"open": bridge.is_modal_active(), "rows": bridge.get_current_menu_items().map(func(r): return r["text"]), "game": bridge.is_game_running()}
	var found := _changed_by_clicks(rows, Rect2i(0, 0, bridge.get_frame_width(), bridge.get_frame_height()), Vector2i(64, 22))
	_check(found.is_empty(), "a click beside the menu does nothing in it %s" % [found])
	_escape()
	_check(_until(func(): return not bridge.is_modal_active(), 1000), "and it closes")


func _escape() -> void:
	var key: int = bridge.godot_to_host_key(KEY_ESCAPE)
	bridge.send_input(3, key, 1, 0, 0)
	bridge.send_input(3, key, 0, 0, 0)


## What clicks all over a part of the engine's picture change in a state: {} for nothing. With Shift, so he stays there.
func _changed_by_clicks(state: Callable, where: Rect2i, step := Vector2i(24, 13)) -> Dictionary:
	var first: Dictionary = state.call()
	var found := {}
	for y in range(where.position.y, where.end.y, step.y):
		for x in range(where.position.x, where.end.x, step.x):
			for button in [LEFT, RIGHT]:
				bridge.send_input(1, 0, 0, x, y)
				bridge.send_input(2, button, 1 | SHIFT, x, y)
				bridge.send_input(2, button, SHIFT, x, y)
			OS.delay_msec(9)
		OS.delay_msec(110)
		var now: Dictionary = state.call()
		for what in now:
			if now[what] != first[what] and not found.has(what):
				found[what] = [now[what], "in the row at %d" % y]
	return found


## Owner, 2026-12-27: "when I open the map the arrow should be right under the hero, or on him, but it is off". Godot keeps his
## feet in the middle of the picture; the engine drew the map around the middle of what the panel of 1996 left free. The arrow
## is what changes on the map when he turns.
func _map_is_under_him() -> void:
	bridge.run_key_action("Toggle Automap", true)
	bridge.run_key_action("Toggle Automap", false)
	if not _until(func(): return bridge.is_automap_active(), 1000):
		_check(false, "the map opens")
		return
	var seen := []
	for way in [Vector2i(-3, -3), Vector2i(3, 3)]:
		_click(hero() + way, LEFT, SHIFT)
		_until(func(): return _mode() == ATTACK, 600)
		_until(func(): return _mode() == 0, 2000)
		seen.append(bridge.get_automap_texture().get_image())
	var arrow := Rect2i()
	for y in seen[0].get_height():
		for x in seen[0].get_width():
			if seen[0].get_pixel(x, y) != seen[1].get_pixel(x, y):
				arrow = arrow.merge(Rect2i(x, y, 1, 1)) if arrow.has_area() else Rect2i(x, y, 1, 1)
	var off := Vector2(arrow.get_center()) - Vector2(seen[0].get_size()) / 2.0
	_check(arrow.has_area() and arrow.size.x < 40 and arrow.size.y < 40, "his arrow turns with him %s" % arrow)
	_check(absf(off.x) <= 4.0 and absf(off.y) <= 6.0, "and is in the middle of the picture, where he stands (off by %s)" % off)
	act(func(): bridge.run_key_action("Toggle Automap", true))
	bridge.run_key_action("Toggle Automap", false)


## `panels`: with the bag and the character sheet open, whose places of 1996 the engine once took for its own.
func _strikes_where_he_stands(panels := false) -> void:
	var from := hero()
	act(func(): bridge.set_ui_panels(1 if panels else 0, 1 if panels else 0))
	var no_blow := []
	var no_cast := []
	for way in WAYS:
		_click(from + way, LEFT, SHIFT)
		if not _until(func(): return _mode() == ATTACK, 400):
			no_blow.append([way, _place(from + way)])
		_until(func(): return _mode() == 0, 2000)
		_click(from + way, RIGHT, SHIFT)
		if not _until(func(): return _mode() == CASTS, 400):
			no_cast.append([way, _place(from + way)])
		_until(func(): return _mode() == 0, 2000)
	var how := "with the panels open " if panels else ""
	_check(no_blow.is_empty(), "%sShift and a click strikes, whatever is there %s" % [how, no_blow])
	_check(no_cast.is_empty(), "%sShift and the other button casts %s" % [how, no_cast])
	_check(hero() == from, "and he has not moved")
	if panels:
		act(func(): bridge.set_ui_panels(0, 0))
		return
	var walked := false
	for way in WAYS:
		_click(from + way, LEFT)
		walked = walked or _until(func(): return hero() != from, 600)
	_check(walked, "without Shift he walks there")
	_until(func(): return _mode() == 0, 3000)


## The ticks of one blow into the air, from its first to the hero standing again: the middle one of five, as one that is seen
## a tick late looks shorter.
func _ticks_of_a_blow() -> int:
	var all := []
	for n in 5:
		_until(func(): return _mode() == 0, 3000)
		_click(hero() + WAYS[n], LEFT, SHIFT)
		if not _until(func(): return _mode() == ATTACK, 600):
			continue
		var tick: int = bridge.get_game_tick()
		_until(func(): return _mode() != ATTACK, 3000)
		all.append(int(bridge.get_game_tick()) - tick)
	all.sort()
	_ticks = all[all.size() / 2] if not all.is_empty() else 0
	return _ticks


func _items() -> Array:
	return bridge.get_active_items()


func _name_is_its_item() -> void:
	dev(GIVE, 25)
	var bag: Array = bridge.get_player_backpack()
	_check(not bag.is_empty(), "he has something in his bag")
	if bag.is_empty():
		return
	var before := _items().map(func(i): return i["id"])
	for n in 20:      # not while a monster's blow has him, or his own
		if bridge.has_held_item():
			break
		act(func(): bridge.click_inventory_slot(1, int(bag[-1]["cell_y"]) * 10 + int(bag[-1]["cell_x"])))
	act(func(): bridge.drop_held_item())
	_until(func(): return _items().size() > before.size(), 2000)
	var fallen := _items().filter(func(i): return i["id"] not in before)
	_check(fallen.size() == 1, "it lies on the floor %s" % [[fallen, bridge.has_held_item(), hero(), bag[-1]["name"]]])
	if fallen.size() != 1:
		return
	var id: int = fallen[0]["id"]
	walk(4)
	if not bridge.has_method("set_item_label_under_mouse"):
		_check(false, "the engine can be told of the name under the mouse")
		return
	_check(bridge.is_item_label_highlight_enabled(), "names are shown")
	# far from the item, where only its name could be
	var sky: Vector2i = bridge.map_world_to_screen(Vector2((hero().x - hero().y) * 32.0 + 300.0, (hero().x + hero().y) * 16.0 - 150.0))
	bridge.send_input(1, 0, 0, sky.x, sky.y)
	OS.delay_msec(200)
	_check(bridge.get_cursor_target()["item"] != id, "the mouse is not on it")
	bridge.set_item_label_under_mouse(id)
	_check(_until(func(): return bridge.get_cursor_target()["item"] == id and bridge.get_cursor_target()["label"], 500), "on its name it is the thing under the mouse %s" % [bridge.get_cursor_target()])
	bridge.set_item_label_under_mouse(-1)
	_check(_until(func(): return bridge.get_cursor_target()["item"] != id, 500), "beside the name no more")
	bridge.set_item_label_under_mouse(9999)
	OS.delay_msec(100)
	_check(not bridge.get_cursor_target()["label"], "a number that is no item is none")
	# both in one go, as a quick hand does it
	bridge.set_item_label_under_mouse(id)
	bridge.send_input(2, LEFT, 1, sky.x, sky.y)
	bridge.send_input(2, LEFT, 0, sky.x, sky.y)
	_check(_until(func(): return not _items().any(func(i): return i["id"] == id), 6000), "a click on the name takes it")
	OS.delay_msec(200)
	_check(not bridge.get_cursor_target()["label"], "and then there is no name left to be on")
