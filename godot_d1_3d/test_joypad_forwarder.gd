extends SceneTree

# Gamepad forwarding to the engine (plan item 87 stage 3). Engine-free: a mock bridge records every send_input call.

const Forwarder = preload("res://scripts/input/joypad_forwarder.gd")

var _fails := 0


class MockBridge extends RefCounted:
	var calls: Array = []

	func send_input(type: int, code: int, state: int, x: int, y: int) -> void:
		calls.append([type, code, state, x, y])


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _button(device: int, index: int, pressed: bool) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = index as JoyButton
	e.pressed = pressed
	return e


func _motion(device: int, axis: int, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis as JoyAxis
	e.axis_value = value
	return e


func _init() -> void:
	test_buttons_identity_0_to_14()
	test_button_past_dpad_is_ignored()
	test_axis_scale()
	test_layout_names()
	test_connect_sends_added_with_layout()
	test_disconnect_sends_removed()
	test_disconnect_releases_only_that_pads_buttons_and_sticks()
	test_modal_blocks_forwarding()
	test_modal_releases_held_first_and_late_release_is_not_sent_again()
	test_other_events_are_ignored()
	print("failures: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func test_buttons_identity_0_to_14() -> void:
	var ok := true
	for i in range(15):
		if Forwarder.button_code(i as JoyButton) != i:
			ok = false
	_check(ok, "button_code is the identity for 0..14")
	var f := Forwarder.new()
	var b := MockBridge.new()
	_check(f.forward(_button(0, 3, true), b, false), "button press is forwarded")
	_check(f.forward(_button(0, 3, false), b, false), "button release is forwarded")
	_check(b.calls == [[6, 3, 1, 0, 0], [6, 3, 0, 0, 0]], "button calls are exact: %s" % [b.calls])


func test_button_past_dpad_is_ignored() -> void:
	_check(Forwarder.button_code(15 as JoyButton) == -1, "button 15 has code -1")
	var f := Forwarder.new()
	var b := MockBridge.new()
	_check(not f.forward(_button(0, 15, true), b, false), "button 15 returns false")
	_check(b.calls.is_empty(), "button 15 sends nothing")
	_check(not f.forward(_motion(0, 6, 1.0), b, false), "axis 6 returns false")
	_check(b.calls.is_empty(), "axis 6 sends nothing")
	_check(not f.forward(_button(0, 3, true), null, false), "null bridge returns false")


func test_axis_scale() -> void:
	_check(Forwarder.axis_value(JOY_AXIS_LEFT_X, 1.0) == 32767, "stick 1.0 -> 32767")
	_check(Forwarder.axis_value(JOY_AXIS_LEFT_X, -1.0) == -32767, "stick -1.0 -> -32767")
	_check(Forwarder.axis_value(JOY_AXIS_LEFT_X, 0.0) == 0, "stick 0.0 -> 0")
	_check(Forwarder.axis_value(JOY_AXIS_TRIGGER_LEFT, 0.5) == 16384, "trigger 0.5 -> 16384")
	_check(Forwarder.axis_value(JOY_AXIS_TRIGGER_RIGHT, -0.2) == 0, "trigger -0.2 -> 0")
	var f := Forwarder.new()
	var b := MockBridge.new()
	_check(f.forward(_motion(2, 1, -1.0), b, false), "axis event is forwarded")
	_check(b.calls == [[7, 1, 0, 2, -32767]], "axis call is exact: %s" % [b.calls])


func test_layout_names() -> void:
	_check(Forwarder.layout_code("Xbox Series Controller") == 1, "Xbox Series -> 1")
	_check(Forwarder.layout_code("Microsoft X-Box 360 pad") == 1, "X-Box 360 -> 1")
	_check(Forwarder.layout_code("PS5 Controller") == 2, "PS5 -> 2")
	_check(Forwarder.layout_code("DualSense Wireless Controller") == 2, "DualSense -> 2")
	_check(Forwarder.layout_code("Sony Interactive Entertainment Wireless Controller") == 2, "Sony -> 2")
	_check(Forwarder.layout_code("Nintendo Switch Pro Controller") == 3, "Nintendo Switch -> 3")
	_check(Forwarder.layout_code("Generic USB Joystick") == 0, "generic -> 0")
	_check(Forwarder.layout_code("") == 0, "empty -> 0")


func test_connect_sends_added_with_layout() -> void:
	var f := Forwarder.new()
	var b := MockBridge.new()
	f.on_joy_connection_changed(7, true, b)
	_check(b.calls == [[8, 0, 0, 7, 0]], "connect sends type 8 layout 0 for an absent device: %s" % [b.calls])


func test_disconnect_sends_removed() -> void:
	var f := Forwarder.new()
	var b := MockBridge.new()
	f.on_joy_connection_changed(4, false, b)
	_check(b.calls == [[9, 0, 0, 4, 0]], "disconnect sends type 9: %s" % [b.calls])


func test_disconnect_releases_only_that_pads_buttons_and_sticks() -> void:
	var f := Forwarder.new()
	var b := MockBridge.new()
	f.forward(_button(0, 0, true), b, false)
	f.forward(_motion(0, 2, 0.5), b, false)
	f.forward(_button(1, 5, true), b, false)
	b.calls.clear()
	f.on_joy_connection_changed(0, false, b)
	_check(b.calls.size() == 3, "disconnect sends 3 calls: %s" % [b.calls])
	_check(b.calls.has([6, 0, 0, 0, 0]), "button of pad 0 released")
	_check(b.calls.has([7, 2, 0, 0, 0]), "axis of pad 0 zeroed")
	_check(b.calls.back() == [9, 0, 0, 0, 0], "removed comes last")
	b.calls.clear()
	f.release_held(b)
	_check(b.calls == [[6, 5, 0, 1, 0]], "pad 1 still holds its button: %s" % [b.calls])


func test_modal_blocks_forwarding() -> void:
	var f := Forwarder.new()
	var b := MockBridge.new()
	_check(not f.forward(_button(0, 0, true), b, true), "modal button returns false")
	_check(not f.forward(_motion(0, 0, 1.0), b, true), "modal axis returns false")
	_check(b.calls.is_empty(), "modal with nothing held sends nothing")


func test_modal_releases_held_first_and_late_release_is_not_sent_again() -> void:
	var f := Forwarder.new()
	var b := MockBridge.new()
	f.forward(_button(0, 1, true), b, false)
	f.forward(_motion(0, 3, 1.0), b, false)
	b.calls.clear()
	_check(not f.forward(_button(0, 2, true), b, true), "modal press returns false")
	_check(b.calls.size() == 2 and b.calls.has([6, 1, 0, 0, 0]) and b.calls.has([7, 3, 0, 0, 0]), "modal released held first: %s" % [b.calls])
	b.calls.clear()
	_check(not f.forward(_button(0, 1, false), b, false), "late release returns false")
	_check(b.calls.is_empty(), "late release sends nothing")
	f.release_held(b)
	_check(b.calls.is_empty(), "second release_held sends nothing")


func test_other_events_are_ignored() -> void:
	var f := Forwarder.new()
	var b := MockBridge.new()
	var k := InputEventKey.new()
	k.keycode = KEY_A
	k.pressed = true
	_check(not f.forward(k, b, false), "key event returns false")
	_check(b.calls.is_empty(), "key event sends nothing")
