extends SceneTree

# Plan item 88, stage 2, task 7: tapping what is meant in the world, zoom with two fingers. Engine-free.

const TouchHud = preload("res://scripts/ui/touch/touch_hud.gd")
const HudModel = preload("res://scripts/ui/hud_model.gd")
const TouchWorld = preload("res://scripts/ui/touch/touch_world.gd")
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

	func is_item_label_highlight_enabled() -> bool:
		return true

	func get_touch_target() -> Dictionary:
		asked += 1
		return {"kind": kind, "cell": Vector2i(-1, -1)}

	var monsters := []
	var items := []
	var objects := []
	var ways := []
	var missiles := []
	var held := false
	var light := PackedByteArray()

	func _init() -> void:
		light.resize(112 * 112)

	func get_dungeon_light_grid() -> PackedByteArray:
		return light

	func get_active_monsters_data() -> Array:
		return monsters

	func get_active_items() -> Array:
		return items

	func get_active_objects() -> Array:
		return objects

	func get_level_triggers() -> Array:
		return ways

	func get_active_missiles() -> Array:
		return missiles

	func has_held_item() -> bool:
		return held

	func interact_with_monster(id: int) -> void:
		calls.append(["monster", id])

	func talk_to_towner(id: int) -> void:
		calls.append(["talk", id])

	func interact_with_item(id: int, x: int, y: int) -> void:
		calls.append(["item", id, x, y])

	func interact_with_object(id: int, x: int, y: int) -> void:
		calls.append(["object", id, x, y])

	func walk_to_tile(x: int, y: int) -> void:
		calls.append(["walk", x, y])

	func use_smart_potion(kind: int) -> void:
		calls.append(["drink", kind])

	func use_smart_town_portal() -> void:
		calls.append(["portal"])

	func get_game_tick() -> int:
		return 0

	func is_automap_active() -> bool:
		return false

	func get_map_level() -> Dictionary:
		return {}

	func get_map_state() -> Dictionary:
		return {}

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
	var camera := Node2D.new()
	var zoom := 1.0
	var item_label_scale := 1.0
	var label_room = null
	var item_nodes := {}
	var town := false

	func _init() -> void:
		add_child(world_root)
		add_child(camera)

	func set_zoom(z: float) -> void:
		zoom = z

	func camera_zoom() -> float:
		return zoom

	func is_town_level() -> bool:
		return town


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


# Where a cell's floor is on the screen.
func _at(x: int, y: int) -> Vector2:
	return (Vector2((x - y) * 32.0, (x + y) * 16.0 + 16.0) - view.camera.position) * view.zoom + SCREEN / 2.0


func _tap(at: Vector2) -> Array:
	bridge.take()
	_finger(1, at, true)
	_after(40)
	_finger(1, at, false)
	return bridge.take()


func _clear() -> void:
	bridge.monsters = []
	bridge.items = []
	bridge.objects = []
	bridge.ways = []
	bridge.missiles = []


func _monster(id: int, x: float, y: float, type := 3, seen := true) -> Dictionary:
	return {"id": id, "pos_x": x, "pos_y": y, "type": type, "is_alive": true, "is_visible": seen}


func _initialize() -> void:
	bridge = MockBridge.new()
	hud = MockHud.new()
	hud.model = HudModel.new()
	hud.panels = PanelManager.new()
	hud.model.set_bridge(bridge)
	hud.panels.bridge = bridge
	view = MockView.new()
	view.camera.position = Vector2((HERO.x - HERO.y) * 32.0, (HERO.x + HERO.y) * 16.0)
	touch = TouchHud.new()
	touch.clock = func(): return now_ms
	touch.setup(bridge, hud, func(): return true, func(): return view)
	touch.place(SCREEN, PX_MM, Rect2(Vector2.ZERO, SCREEN))
	_model()
	touch.tick()
	_check(view.zoom == 2.0 and view.item_label_scale > 1.0, "the camera stands closer, labels are larger")

	test_start_zoom()
	test_bare_floor()
	test_nearest_wins()
	test_label()
	test_label_room()
	test_each_kind()
	test_unlit()
	test_pinch()

	touch.free()
	view.free()
	hud.model.free()
	hud.panels.free()
	hud.free()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func test_start_zoom() -> void:
	_check(is_equal_approx(TouchWorld.start_zoom(Vector2(1280, 720)), 1.15), "a small screen shows as much of the level")
	_check(is_equal_approx(TouchWorld.start_zoom(Vector2(2048, 1536)), 2.4), "and so does a tablet")
	_check(TouchWorld.start_zoom(Vector2(3840, 2160)) == 2.5, "high-resolution screens keep their starting zoom")
	_check(TouchWorld.start_zoom(Vector2(800, 480)) == TouchWorld.ZOOM.x, "within what two fingers can do")


func test_bare_floor() -> void:
	_clear()
	_check(_tap(_at(52, 60)).is_empty(), "bare floor: nothing, so a slipped thumb walks nowhere")
	bridge.monsters = [_monster(1, 46, 60)]
	_check(_tap(_at(52, 60)).is_empty(), "nor with a monster six cells away")
	bridge.monsters = [_monster(1, 52, 60)]
	bridge.held = true
	_check(_tap(_at(52, 60)).is_empty(), "with an item in the hand the tap is for that")
	bridge.held = false


func test_nearest_wins() -> void:
	_clear()
	bridge.monsters = [_monster(1, 50, 57), _monster(2, 52, 58)]
	_check(_tap(_at(52, 58) + Vector2(1.5, -1.0) * PX_MM) == [["monster", 2]], "the nearer of two")
	_check(_tap(_at(52, 58) + Vector2(0, -80)) == [["monster", 2]], "his chest and head are he")
	bridge.monsters = [_monster(1, 52, 58)]
	bridge.items = [{"id": 7, "tile_x": 52, "tile_y": 58}]
	bridge.objects = [{"id": 3, "tile_x": 52, "tile_y": 58, "selectable": true}]
	_check(_tap(_at(52, 58)) == [["monster", 1]], "at one place a monster comes first")
	bridge.monsters[0]["is_own"] = true
	_check(not _tap(_at(52, 58)).any(func(c): return c[0] == "monster"), "one that fights for him is nothing to strike")
	bridge.monsters[0]["is_own"] = false
	bridge.monsters = []
	_check(_tap(_at(52, 58)) == [["item", 7, 52, 58]], "then an item")
	bridge.items = []
	_check(_tap(_at(52, 58)) == [["object", 3, 52, 58]], "then the rest")
	bridge.monsters = [_monster(1, 52, 58)]
	bridge.monsters[0]["is_alive"] = false
	_check(_tap(_at(52, 58)) == [["object", 3, 52, 58]], "a dead one is none")


func test_label() -> void:
	_clear()
	bridge.items = [{"id": 7, "tile_x": 53, "tile_y": 56}]
	var node := Node2D.new()
	node.position = Vector2((53 - 56) * 32.0, (53 + 56) * 16.0 + 16.0)
	var label := Label.new()
	label.name = "Label"
	label.scale = Vector2(0.5, 0.5)
	label.size = Vector2(300, 44)
	label.position = Vector2(-75, -60)
	node.add_child(label)
	view.world_root.add_child(node)
	view.item_nodes = {7: node}
	var corner: Vector2 = _at(53, 56) + Vector2(70, -58) * view.zoom      # right end of the label, far from the item
	_check(_tap(corner) == [["item", 7, 53, 56]], "a tap on the label's end picks its item up")
	label.visible = false
	_check(_tap(corner + Vector2(6, -3) * PX_MM).is_empty(), "with no label shown there is none to tap")
	# on a phone the label lies on the screen itself (screen_names.gd)
	node.remove_child(label)
	label.scale = Vector2.ONE
	label.position = SCREEN / 2.0 + (node.position + Vector2(-75, -60) - view.camera.position) * view.zoom
	label.visible = true
	node.set_meta(&"label", label)
	_check(_tap(corner) == [["item", 7, 53, 56]], "a phone's labels lie on the screen itself: tapped there just the same")
	label.position.x -= 800.0
	_check(_tap(corner).is_empty(), "and only where they are")
	label.free()
	node.remove_meta(&"label")
	view.item_nodes = {}


# Names stay out from under the controls, wherever these are after the screen has changed its shape.
func test_label_room() -> void:
	var stick := Rect2(touch.stick.at - Vector2(100, 20), Vector2(200, 40))
	_check(view.label_room != null and not view.label_room.stays(stick), "the view knows where the controls are")
	touch.place(Vector2(2048, 1536), 10.4, Rect2())
	_check(view.label_room.stays(Rect2(900, 700, 200, 40)) and not view.label_room.stays(Rect2(touch.main.at - Vector2(100, 20), Vector2(200, 40))), "and on another screen where they are there")
	touch.place(SCREEN, PX_MM, Rect2(Vector2.ZERO, SCREEN))
	_check(not view.label_room.stays(stick), "and back")


func test_each_kind() -> void:
	_clear()
	bridge.objects = [{"id": 3, "tile_x": 52, "tile_y": 58, "selectable": true}]
	_check(_tap(_at(52, 58)) == [["object", 3, 52, 58]], "a door or a chest is opened")
	bridge.objects[0]["selectable"] = false
	_check(_tap(_at(52, 58)).is_empty(), "an empty one is left alone")
	bridge.ways = [{"x": 52, "y": 58}]
	_check(_tap(_at(52, 58)) == [["walk", 52, 58]], "stairs are walked to")
	_clear()
	bridge.missiles = [{"type": 30, "tile_x": 52, "tile_y": 58}, {"type": TouchWorld.PORTALS[0], "tile_x": 48, "tile_y": 58}]
	_check(_tap(_at(48, 58)) == [["walk", 48, 58]], "so is a portal")
	_check(_tap(_at(52, 58)).is_empty(), "but no fireball")
	_clear()
	view.town = true
	bridge.monsters = [_monster(4, 52, 58, 1003)]
	_check(_tap(_at(52, 58)) == [["talk", 4]], "a townsman is talked to")
	view.town = false


func test_unlit() -> void:
	_clear()
	bridge.monsters = [_monster(1, 52, 58, 3, false)]
	_check(_tap(_at(52, 58)).is_empty(), "a monster nobody sees cannot be tapped")
	bridge.monsters = []
	bridge.objects = [{"id": 3, "tile_x": 52, "tile_y": 58, "selectable": true}]
	bridge.light[58 * 112 + 52] = 15
	_check(_tap(_at(52, 58)).is_empty(), "nor a chest in the dark")
	bridge.light[58 * 112 + 52] = 0


func test_pinch() -> void:
	_clear()
	bridge.monsters = [_monster(1, 52, 58)]
	var a := _at(52, 58)
	var b := a + Vector2(400, 0)
	bridge.take()
	_finger(1, a, true)
	_finger(2, b, true)
	_drag(2, a + Vector2(480, 0))
	_check(absf(view.zoom - 2.4) < 0.03, "fingers apart by a fifth: closer by a fifth (%.2f)" % view.zoom)
	_drag(2, a + Vector2(2000, 0))
	_check(view.zoom == 5.0, "pinch stops at 5x")
	_drag(2, a + Vector2(40, 0))
	_check(view.zoom == TouchWorld.ZOOM.x, "at least 1.0")
	_finger(2, a + Vector2(40, 0), false)
	_finger(1, a, false)
	_check(bridge.take().is_empty(), "and lifting them taps nothing")
	view.zoom = 2.0
	_finger(1, a, true)
	_drag(1, a + Vector2(6, 0) * PX_MM)
	_finger(1, a, false)
	_check(bridge.take().is_empty(), "a finger that wandered off is no tap either")
	_check(_tap(a) == [["monster", 1]], "then all is as before")
	_finger(0, touch.stick.at, true)
	_check(_tap(a) == [["monster", 1]], "a tap while the other thumb walks")
	_finger(0, touch.stick.at, false)
