extends SceneTree

# Plan item 88, stage 2, task 6: the minimap and the big map. Engine-free: a mock bridge.

const TouchHud = preload("res://scripts/ui/touch/touch_hud.gd")
const HudModel = preload("res://scripts/ui/hud_model.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")

const SCREEN := Vector2(2772, 1280)
const PX_MM := 17.6
const HERO := Vector2i(50, 60)

var _fails := 0
var bridge: MockBridge
var hud: MockHud
var view: MockView
var touch
var now_ms := 1000


class MockBridge extends RefCounted:
	var calls := []
	var kind := "none"
	var asked := 0
	var mana := 50
	var seq := 0
	var spells := [
		{"id": 1, "type": 1, "name": "Firebolt", "mana_cost": 6, "hotkey": "F1"},
		{"id": 14, "type": 1, "name": "Teleport", "mana_cost": 35, "hotkey": "F2"},
		{"id": 7, "type": 2, "name": "Town Portal", "mana_cost": 0, "hotkey": "F3"},
		{"id": 6, "type": 1, "name": "Fire Wall", "mana_cost": 20, "hotkey": ""},
	]

	func is_game_running() -> bool:
		return true

	func send_input(_type: int, _code: int, _state: int, _x: int, _y: int) -> void:
		pass

	func set_touch_controls(_on: bool) -> void:
		pass

	func set_ui_panels(_left: int, _right: int) -> void:
		pass

	func get_player_hp() -> int:
		return 100

	func get_player_max_hp() -> int:
		return 100

	func get_player_mana() -> int:
		return mana

	func get_player_max_mana() -> int:
		return 100

	func get_last_action_seq() -> int:
		return seq

	func get_available_spells() -> Array:
		return spells.duplicate(true)

	func get_player_continuous_pos() -> Dictionary:
		return {"tile_x": HERO.x, "tile_y": HERO.y}

	func has_hover_item() -> bool:
		return false

	func get_level_triggers() -> Array:
		return []

	func is_item_label_highlight_enabled() -> bool:
		return true

	func get_touch_target() -> Dictionary:
		asked += 1
		return {"kind": kind, "cell": Vector2i(-1, -1)}

	var maps := 0
	var states := 0
	var step := 0
	var map_there := true
	var big_map := false

	func get_map_level() -> Dictionary:
		maps += 1
		var cells := PackedByteArray()
		cells.resize(40 * 40 * 3)
		return {"level": 1, "kind": 1, "cells": cells, "words": ["Level: 1", "Difficulty: Normal"], "ways": []} if map_there else {}

	func get_map_state() -> Dictionary:
		states += 1
		var own := {"at": Vector2(HERO) / 2.0, "dir": 0, "id": 0, "own": true}
		return {"big": big_map, "small": false, "scale": 50, "middle": own["at"], "players": [own], "items": PackedVector2Array()} if map_there else {}

	func get_game_tick() -> int:
		return step

	func has_held_item() -> bool:
		return true

	func is_automap_active() -> bool:
		return big_map

	func use_smart_potion(kind: int) -> void:
		calls.append(["drink", kind])

	func use_smart_town_portal() -> void:
		calls.append(["portal"])

	func touch_main(pressed: bool) -> void:
		calls.append(["main", pressed])

	func cast_at_nearest(slot: int) -> void:
		calls.append(["nearest", slot])

	func cast_at_cell(slot: int, cell: Vector2i) -> void:
		calls.append(["cell", slot, cell])

	func bind_spell_hotkey(id: int, type: int, slot: int) -> void:
		calls.append(["bind", id, type, slot])

	func take() -> Array:
		var out := calls
		calls = []
		return out


class MockLine extends Control:
	var min_font := 0
	var narrow := false


class MockHud extends Node:
	var model: Node
	var panels: Node

	var keys := []
	var message_line := MockLine.new()
	var touch_rect := Rect2()

	func _init() -> void:
		add_child(message_line)

	func set_touch(_on: bool) -> void:
		pass

	func send_key(key: int) -> void:
		keys.append(key)


class MockView extends Node2D:
	var world_root := Node2D.new()
	var item_label_scale := 1.0
	var label_room = null

	func set_zoom(_z: float) -> void:
		pass

	func _init() -> void:
		add_child(world_root)


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _finger(index: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = pressed
	touch.handle(e)


func _drag(index: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	touch.handle(e)


func _after(ms: int) -> void:
	now_ms += ms
	touch.tick()


func _model() -> void:
	bridge.seq += 1
	hud.model.poll()


func _tap(at: Vector2) -> void:
	_finger(1, at, true)
	_after(40)
	_finger(1, at, false)


func _initialize() -> void:
	bridge = MockBridge.new()
	hud = MockHud.new()
	hud.model = HudModel.new()
	hud.panels = PanelManager.new()
	hud.model.set_bridge(bridge)
	hud.panels.bridge = bridge
	view = MockView.new()
	touch = TouchHud.new()
	touch.clock = func(): return now_ms
	touch.setup(bridge, hud, func(): return true, func(): return view)
	touch.place(SCREEN, PX_MM, Rect2(Vector2.ZERO, SCREEN))
	_model()
	touch.tick()

	test_rate()
	test_tap_opens_big_map()
	test_big_map_closes()

	touch.free()
	view.free()
	hud.model.free()
	hud.panels.free()
	hud.free()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _seconds(s: float) -> void:
	for i in int(s * 60.0):
		_after(17)


func test_rate() -> void:
	bridge.maps = 0
	_seconds(2.0)
	_check(bridge.maps >= 7 and bridge.maps <= 9, "a new picture at most four times a second (%d in 2 s)" % bridge.maps)
	var box: Rect2 = touch.minimap.box
	var drawing: Control = touch.minimap.drawing
	_check(box.encloses(Rect2(drawing.position, drawing.size)) and drawing.size.x > box.size.x * 0.9, "it is drawn in its place")
	_check(drawing.shapes_made == 1 and drawing.middle == Vector2(HERO) / 2.0, "the level once, the hero in the middle")
	bridge.states = 0
	_seconds(0.5)
	_check(bridge.states >= 29, "he moves on it in every picture (%d in half a second)" % bridge.states)
	# painting it takes as long as a small frame: not in the one that has the engine's step to work out as well
	bridge.maps = 0
	var in_step := 0
	for i in 363:                          # its quarter of a second falls on each of the three frames of a step in turn
		var new_step := (i + i / 121) % 3 == 0
		bridge.step += int(new_step)
		var before: int = bridge.maps
		_after(17)
		in_step += int(new_step and bridge.maps > before)
	_check(in_step == 0 and bridge.maps >= 20, "never in a frame with a step of the engine (%d of %d)" % [in_step, bridge.maps])
	bridge.maps = 0
	for i in 40:
		bridge.step += 1
		_after(50)
	_check(bridge.maps >= 5, "unless every frame has one (%d in 2 s)" % bridge.maps)
	bridge.map_there = false
	_seconds(0.5)
	_check(touch.minimap.drawing.visible and touch.minimap.drawing.shapes_made > 0, "between two levels the last one stays")
	bridge.map_there = true
	hud.panels.set_right(PanelManager.RIGHT_INVENTORY)
	touch.tick()
	bridge.maps = 0
	_seconds(1.0)
	_check(bridge.maps == 0, "nothing is asked while it is hidden")
	hud.panels.close_all()
	touch.tick()


func test_tap_opens_big_map() -> void:
	var middle: Vector2 = touch.minimap.box.get_center()
	_finger(1, middle, true)
	_check(hud.keys.is_empty(), "not before the finger lifts")
	_finger(1, middle, false)
	_check(hud.keys == [9], "a tap is the PC's Tab")
	hud.keys.clear()
	bridge.big_map = true
	touch.tick()
	bridge.maps = 0
	_seconds(1.0)
	_check(bridge.maps == 0 and not touch.minimap.drawing.visible, "with the big map open the small one rests")


func test_big_map_closes() -> void:
	_tap(touch.stick.at)
	_tap(touch.main.at)
	_check(hud.keys.is_empty(), "with the big map open one can walk and fight on")
	bridge.take()
	_tap(Vector2(1300, 600))
	_check(hud.keys == [9], "a tap beside the controls closes it")
	hud.keys.clear()
	_tap(touch.minimap.box.get_center())
	_check(hud.keys == [9], "so does one on the small map")
	hud.keys.clear()
	bridge.big_map = false
	touch.tick()
	_check(not touch.fingers.down(1, Vector2(1300, 600)) or hud.keys.is_empty(), "closed, a tap there no longer means the map")
	touch.fingers.up(1, Vector2(1300, 600))
	_check(hud.keys.is_empty(), "really")
