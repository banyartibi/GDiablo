extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 162 (owner, 2026-12-30: "one must always click a little beside it"): put down with the
# mouse, a thing comes to lie under its picture, which hangs on the mouse by its middle. The real bag and the real stash, clicked
# at places all over their cells.
# needs-local: godot_d1_3d/bin

const HudModel = preload("res://scripts/ui/hud_model.gd")
const InventoryPanel = preload("res://scripts/ui/panels/inventory_panel.gd")
const StashPanel = preload("res://scripts/ui/panels/stash_panel.gd")
const TALK := 8
const GILLIAN := 4
const THINGS := [77, 38, 3, 48, 4]      # the engine's list: a potion, a dagger, a club, a cap, a short bow

var _wrong: Array[String] = []
var _tried := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(start(0), "a new Warlock in Town")
	var model = HudModel.new()
	root.add_child(model)
	model.set_bridge(bridge)
	var bag = InventoryPanel.new()
	root.add_child(bag)
	bag.bind(model, bridge, null)
	var stash = StashPanel.new()
	root.add_child(stash)
	stash.bind(model, bridge)
	await process_frame
	var sizes := []
	for number: int in THINGS:
		_empty_hand()
		dev(GIVE, number)
		var thing: Dictionary = bridge.get_player_backpack()[0]
		sizes.append(Vector2i(thing["cell_w"], thing["cell_h"]))
		_take_up(thing)
		_over_the_grid(bag, false, Vector2i(10, 4), sizes[-1])
	_check(sizes == [Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(2, 2), Vector2i(2, 3)], "things of these sizes: %s" % [sizes])
	_check(_tried == 180 and _wrong.is_empty(), "the bag: %d clicks, %d wrong %s" % [_tried, _wrong.size(), _wrong.slice(0, 4)])
	_tried = 0
	_wrong.clear()
	_open_stash()
	for i in THINGS.size():
		_empty_hand()
		dev(GIVE, THINGS[i])
		_take_up(bridge.get_player_backpack()[0])
		_over_the_grid(stash, true, Vector2i(10, 10), sizes[i])
	_check(_tried == 180 and _wrong.is_empty(), "the stash: %d clicks, %d wrong %s" % [_tried, _wrong.size(), _wrong.slice(0, 4)])
	model.queue_free()
	bag.queue_free()
	stash.queue_free()
	await process_frame
	remove_folder(folder)
	finish()


func _empty_hand() -> void:
	if bridge.has_held_item():
		act(func(): bridge.drop_held_item())
	dev(STRIP, 0)


func _take_up(thing: Dictionary) -> void:
	_quick(func(): bridge.click_inventory_slot(1, thing["cell_y"] * 10 + thing["cell_x"]))


func _quick(action: Callable) -> void:
	var before: int = bridge.get_last_action_seq()
	action.call()
	_until(func(): return bridge.get_last_action_seq() > before, 1000)


## Puts it down with a click at 3 x 3 places of cells here and there, and takes it up again where it lies.
func _over_the_grid(panel, in_stash: bool, grid: Vector2i, size: Vector2i) -> void:
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(4, 1), Vector2i(5, 2), grid - Vector2i.ONE]:
		for n in 9:
			var part := (Vector2(n % 3, n / 3) + Vector2(0.5, 0.5)) / 3.0
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			var slot: Control = panel.cells[cell.y * grid.x + cell.x]
			press.position = slot.size * part
			_quick(func(): slot._gui_input(press))
			_tried += 1
			var there: Array = bridge.get_stash_items() if in_stash else bridge.get_player_backpack()
			if there.size() != 1 or bridge.has_held_item():
				_wrong.append("%s at %s+%s: %d things lie there" % [size, cell, part, there.size()])
				continue
			var at := Vector2i(there[0]["cell_x"], there[0]["cell_y"])
			var best := (Vector2(cell) + part - Vector2(size) / 2.0).clamp(Vector2.ZERO, Vector2(grid - size))
			if absf(at.x - best.x) > 0.51 or absf(at.y - best.y) > 0.51:
				_wrong.append("%s at %s+%s lies at %s" % [size, cell, part, at])
			_quick(func():
				if in_stash:
					bridge.click_stash_slot(at.y * 10 + at.x)
				else:
					bridge.click_inventory_slot(1, at.y * 10 + at.x))


func _open_stash() -> void:
	dev(TALK, GILLIAN)
	_until(func(): return not bridge.get_current_menu_items().is_empty(), 1500)
	var rows: Array = bridge.get_current_menu_items()
	for i in rows.size():
		if ("árol" if hungarian() else "torage") in str(rows[i]["text"]) and rows[i]["selectable"]:
			act(func(): bridge.activate_modal_item(i))
			break
	_check(_until(bridge.is_stash_open, 1500), "the stash is open")
	OS.delay_msec(200)
