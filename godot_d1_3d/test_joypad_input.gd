extends SceneTree

# Plan item 87, Tasks 15-16: a gamepad event reaches the engine or Godot's own ui_* actions, never both.
# Engine-free: a mock bridge, the real JoypadInput node and real focused buttons.

const JoypadInput = preload("res://scripts/input/joypad_input.gd")
const DEVICE := 3

var _fails := 0
var _engine_turn := true


class MockBridge extends RefCounted:
	var calls := []

	func send_input(type: int, code: int, state: int, x: int, y: int) -> void:
		calls.append([type, code, state, x, y])


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _push_button(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = DEVICE
	event.button_index = button
	event.pressed = pressed
	event.pressure = 1.0 if pressed else 0.0
	root.push_input(event)


func _push_axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = DEVICE
	event.axis = axis
	event.axis_value = value
	root.push_input(event)


func _initialize() -> void:
	# Whatever this Godot version binds by default: A confirms.
	var confirm := InputEventJoypadButton.new()
	confirm.device = -1
	confirm.button_index = JOY_BUTTON_A
	InputMap.action_add_event("ui_accept", confirm)

	var bridge := MockBridge.new()
	var pads := JoypadInput.new()
	pads.setup(bridge, func() -> bool: return _engine_turn)
	root.add_child(pads)
	var box := VBoxContainer.new()
	root.add_child(box)
	var first := Button.new()
	var second := Button.new()
	box.add_child(first)
	box.add_child(second)
	var pressed := [0]
	first.pressed.connect(func(): pressed[0] += 1)
	await process_frame
	first.grab_focus()
	bridge.calls.clear() # pads connected to this machine were announced

	_push_button(JOY_BUTTON_A, true)
	_push_button(JOY_BUTTON_A, false)
	_push_button(JOY_BUTTON_DPAD_DOWN, true)
	_push_button(JOY_BUTTON_DPAD_DOWN, false)
	_check(bridge.calls == [[6, 0, 1, DEVICE, 0], [6, 0, 0, DEVICE, 0], [6, 12, 1, DEVICE, 0], [6, 12, 0, DEVICE, 0]],
			"in the game a press reaches the engine once")
	_check(pressed[0] == 0, "and does not press the focused button")
	_check(first.has_focus(), "nor move the focus")

	# A panel opens while the stick and a button are held.
	_push_axis(JOY_AXIS_LEFT_X, 1.0)
	_push_button(JOY_BUTTON_START, true)
	bridge.calls.clear()
	_engine_turn = false
	await process_frame
	await process_frame
	_check(bridge.calls.size() == 2 and bridge.calls.has([7, 0, 0, DEVICE, 0]) and bridge.calls.has([6, 6, 0, DEVICE, 0]),
			"what is held is released when a panel opens")

	bridge.calls.clear()
	_push_button(JOY_BUTTON_A, true)
	_push_button(JOY_BUTTON_A, false)
	_check(bridge.calls.is_empty(), "on a panel or in the menu nothing reaches the engine")
	_check(pressed[0] == 1, "there the pad presses the focused button")

	Input.joy_connection_changed.emit(DEVICE, true)
	Input.joy_connection_changed.emit(DEVICE, false)
	_check(bridge.calls == [[8, 0, 0, DEVICE, 0], [9, 0, 0, DEVICE, 0]], "connecting and removing a pad is reported")

	print("joypad input: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
