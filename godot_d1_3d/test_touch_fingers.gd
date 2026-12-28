extends SceneTree

# Plan item 88, stage 2, task 3: every finger belongs to one part of the touch HUD; the joystick and the life and mana ring
# round it. Engine-free: a mock bridge, the real HudModel and PanelManager.

const TouchHud = preload("res://scripts/ui/touch/touch_hud.gd")
const TouchStick = preload("res://scripts/ui/touch/touch_stick.gd")
const TouchPart = preload("res://scripts/ui/touch/touch_part.gd")
const HudModel = preload("res://scripts/ui/hud_model.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")

const SCREEN := Vector2(2772, 1280)
const PX_MM := 17.6
const AXIS := 7
const PAD_ADDED := 8
const FULL := 32767

var _fails := 0
var engine_turn := true
var bridge: MockBridge
var hud: MockHud
var touch


class MockBridge extends RefCounted:
	var calls := []
	var vitals := [100, 100, 50, 50]

	func is_game_running() -> bool:
		return true

	func send_input(type: int, code: int, state: int, x: int, y: int) -> void:
		calls.append([type, code, state, x, y])

	func set_touch_controls(on: bool) -> void:
		calls.append(["touch", on])

	func set_ui_panels(_left: int, _right: int) -> void:
		pass

	func has_hover_item() -> bool:
		return false

	func get_level_triggers() -> Array:
		return []

	func is_item_label_highlight_enabled() -> bool:
		return true

	func get_touch_target() -> Dictionary:
		return {"kind": "none", "cell": Vector2i(-1, -1)}

	func has_held_item() -> bool:
		return true

	func get_game_tick() -> int:
		return 0

	func is_automap_active() -> bool:
		return false

	func get_map_level() -> Dictionary:
		return {}

	func get_map_state() -> Dictionary:
		return {}

	func touch_main(_pressed: bool) -> void:
		pass

	func get_player_hp() -> int:
		return vitals[0]

	func get_player_max_hp() -> int:
		return vitals[1]

	func get_player_mana() -> int:
		return vitals[2]

	func get_player_max_mana() -> int:
		return vitals[3]

	func take() -> Array:
		var out := calls
		calls = []
		return out


## What the touch HUD needs of hud_root.gd.
class MockLine extends Control:
	var min_font := 0
	var narrow := false


class MockHud extends Node:
	var model: Node
	var panels: Node
	var touch := false
	var touch_rect := Rect2()
	var message_line := MockLine.new()

	func _init() -> void:
		add_child(message_line)

	func send_key(_key: int) -> void:
		pass

	func set_touch(on: bool) -> void:
		touch = on


## A second part, to press while the stick is held.
class TestButton extends TouchPart:
	var calls := []

	func press(_p: Vector2) -> void:
		calls.append("press")

	func release(_p: Vector2) -> void:
		calls.append("release")

	func cancel() -> void:
		calls.append("cancel")


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _finger(index: int, at: Vector2, pressed: bool) -> bool:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = pressed
	return touch.handle(e)


func _drag(index: int, at: Vector2) -> bool:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	return touch.handle(e)


## The last value sent for each axis, as parts of the full way; Vector2.INF where nothing was sent.
func _axes() -> Vector2:
	var out := Vector2.INF
	for c in bridge.take():
		if c[0] is int and c[0] == AXIS:
			out[c[1]] = float(c[4]) / FULL
	return out


func _button(at: Vector2) -> TestButton:
	var b := TestButton.new()
	b.at = at
	b.radius = 80.0
	touch.add_part(b)
	return b


func _initialize() -> void:
	bridge = MockBridge.new()
	hud = MockHud.new()
	hud.model = HudModel.new()
	hud.panels = PanelManager.new()
	hud.model.set_bridge(bridge)
	hud.panels.bridge = bridge
	touch = TouchHud.new()
	touch.setup(bridge, hud, func(): return engine_turn)
	touch.place(SCREEN, PX_MM, Rect2(Vector2.ZERO, SCREEN))
	_check(hud.touch, "the PC's bar goes")
	_check(bridge.take().any(func(c): return c[0] is int and c[0] == PAD_ADDED), "the engine is told of a pad")
	touch.tick()
	_check(["touch", true] in bridge.take(), "and that it finds its targets as for a pad")

	test_stick_axis()
	test_one_finger_one_part()
	test_two_thumbs()
	test_mouse_is_a_finger()
	test_panel_opens_while_held()
	test_ring()

	touch.free()
	hud.model.free()
	hud.panels.free()
	hud.free()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func test_stick_axis() -> void:
	var stick: TouchStick = touch.stick
	var c: Vector2 = stick.at
	var r: float = stick.radius
	_check(_finger(0, c, true), "a finger on the stick is taken")
	bridge.take()
	_drag(0, c + Vector2(r * 0.15, 0))
	_check(_axes() in [Vector2.INF, Vector2.ZERO], "within the dead zone of 0.2 nothing moves")
	_drag(0, c + Vector2(r * 0.6, 0))
	_check(_axes().distance_to(Vector2(0.6, 0)) < 0.01, "60 % to the right is 0.6")
	_drag(0, c + Vector2(0, -r))
	_check(_axes().distance_to(Vector2(0, -1)) < 0.01, "all the way at the edge")
	_check(_drag(0, c + Vector2(-r * 9, -r * 9)), "a finger that slid off still steers")
	_check(_axes().distance_to(Vector2(-1, -1).normalized()) < 0.01, "with full strength")
	_finger(0, c + Vector2(-r * 9, -r * 9), false)
	_check(_axes() == Vector2.ZERO, "let go, it stands")


func test_one_finger_one_part() -> void:
	var stick: TouchStick = touch.stick
	var b := _button(Vector2(2000, 900))
	_check(_finger(0, b.at, true), "a finger on the button is the button's")
	_drag(0, stick.at)
	_check(_axes() == Vector2.INF, "and stays its own when it slides over the stick")
	_check(_finger(1, b.at, true) and b.calls == ["press"], "a second finger on it does nothing")
	_finger(1, b.at, false)
	_check(b.calls == ["press"], "nor when it lifts")
	_finger(0, stick.at, false)
	_check(b.calls == ["press", "release"], "the first one's lifting is the button's")
	touch.world.visible = false
	touch.world.second.visible = false
	_check(not _finger(0, Vector2(1300, 500), true), "a finger on no part is left alone")
	touch.tick()
	touch.remove_part(b)


func test_two_thumbs() -> void:
	var stick: TouchStick = touch.stick
	var b := _button(Vector2(2000, 900))
	var third := _button(Vector2(1500, 900))
	_finger(0, stick.at + Vector2(stick.radius, 0), true)
	_check(_axes().distance_to(Vector2(1, 0)) < 0.01, "walking")
	_finger(1, b.at, true)
	_finger(2, third.at, true)
	_finger(1, b.at, false)
	_finger(2, third.at, false)
	_check(_axes() == Vector2.INF, "two other fingers leave the walk alone")
	_check(b.calls == ["press", "release"] and third.calls == ["press", "release"], "and do what they mean")
	_finger(0, stick.at, false)
	bridge.take()
	touch.remove_part(b)
	touch.remove_part(third)


func _mouse(at: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT, device := 0) -> bool:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = at
	e.pressed = pressed
	e.device = device
	return touch.handle(e)


func test_mouse_is_a_finger() -> void:
	var stick: TouchStick = touch.stick
	var button := _button(Vector2(1300, 300))
	_check(_mouse(button.at, true) and button.calls == ["press"], "on the PC the mouse is a finger")
	_check(_mouse(button.at, false) and button.calls == ["press", "release"], "that lifts")
	_mouse(stick.at, true)
	bridge.take()
	var move := InputEventMouseMotion.new()
	move.position = stick.at + Vector2(stick.radius, 0)
	_check(touch.handle(move) and _axes().distance_to(Vector2(1, 0)) < 0.01, "and slides")
	_mouse(stick.at, false)
	bridge.take()
	button.calls.clear()
	_check(_mouse(button.at, true, MOUSE_BUTTON_RIGHT) and button.calls.is_empty(), "its right button does nothing")
	_check(not _mouse(button.at, true, MOUSE_BUTTON_LEFT, InputEvent.DEVICE_ID_EMULATION) and button.calls.is_empty(), "the mouse Godot makes of a finger is none")
	_check(not _mouse(button.at, true, MOUSE_BUTTON_WHEEL_UP), "the wheel still zooms")
	touch.remove_part(button)


func test_panel_opens_while_held() -> void:
	var stick: TouchStick = touch.stick
	var b := _button(Vector2(2000, 900))
	var right := stick.at + Vector2(stick.radius, 0)
	var stops := {
		"a panel of ours": [func(): hud.panels.set_right(PanelManager.RIGHT_INVENTORY), func(): hud.panels.close_all()],
		"a menu": [func(): engine_turn = false, func(): engine_turn = true],
		"the hero's death": [func(): _vitals(0, 100, 50, 50), func(): _vitals(100, 100, 50, 50)],
	}
	for why in stops:
		b.calls.clear()
		_finger(0, right, true)
		_finger(1, b.at, true)
		bridge.take()
		stops[why][0].call()
		touch.tick()
		_check(_axes() == Vector2.ZERO, "%s stops the hero" % why)
		_check(b.calls == ["press", "cancel"], "and lets go of the button without its action (%s)" % str(b.calls))
		_check(not stick.visible, "the controls are gone")
		stops[why][1].call()
		touch.tick()
		_check(stick.visible, "and back after it")
		_check(_drag(0, right + Vector2(0, 50)) and _axes() == Vector2.INF, "the old finger does nothing any more")
		_finger(0, right, false)
		_finger(1, b.at, false)
		_check(_axes() == Vector2.INF and b.calls == ["press", "cancel"], "nor when it lifts")
		_finger(0, right, true)
		_check(_axes().distance_to(Vector2(1, 0)) < 0.01, "put down again it steers")
		_finger(0, right, false)

	_finger(0, right, true)
	bridge.take()
	touch.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_axes() == Vector2.ZERO, "leaving the app stops the hero")
	_check(_finger(0, right, true) and _axes().distance_to(Vector2(1, 0)) < 0.01, "a finger whose lifting was never told can come again")
	_finger(0, right, false)
	bridge.take()
	touch.remove_part(b)


func _vitals(hp: int, max_hp: int, mana: int, max_mana: int) -> void:
	bridge.vitals = [hp, max_hp, mana, max_mana]
	hud.model.poll()


func test_ring() -> void:
	var stick: TouchStick = touch.stick
	var top := -PI / 2.0
	var gap := TouchStick.RING_GAP
	var half := PI - 2.0 * gap
	_vitals(50, 200, 30, 40)
	_check(stick.life_text() == "50 / 200" and stick.mana_text() == "30 / 40", "the numbers")
	_check(stick.life_arc().is_equal_approx(Vector2(top - gap - half * 0.25, top - gap)), "a quarter of the life: the upper quarter of the left arc")
	_check(stick.mana_arc().is_equal_approx(Vector2(top + gap, top + gap + half * 0.75)), "three quarters of the mana: on the right, from the top")
	_vitals(200, 200, 0, 40)
	_check(is_equal_approx(stick.life_arc().x, top - gap - half), "full: down to the bottom")
	_check(is_equal_approx(stick.mana_arc().y, stick.mana_arc().x), "none: nothing")
	_vitals(250, 200, 0, 0)
	_check(is_equal_approx(stick.life_arc().x, top - gap - half) and is_equal_approx(stick.mana_arc().y, stick.mana_arc().x), "more than full, and a hero without mana")
	stick.set_vitals(60, 60, 0, 0)
	stick.set_held(0.25)
	_check(is_equal_approx(stick.life_arc().x, top - gap - half * 0.75), "a locked quarter: his full life ends above it")
	_check(stick.held_arc().is_equal_approx(Vector2(top - gap - half, top - gap - half * 0.75)), "and the quarter lies at the bottom")
	stick.set_held(0.0)
	_check(is_equal_approx(stick.held_arc().x, stick.held_arc().y), "nothing locked: nothing there")
