extends RefCounted
class_name JoypadForwarder
## Forwards Godot gamepad events to the engine through bridge.send_input (types 6..9) and tracks what is held per device.

const TYPE_BUTTON := 6
const TYPE_AXIS := 7
const TYPE_ADDED := 8
const TYPE_REMOVED := 9

var _buttons: Dictionary = {}  # device -> {button: true}
var _axes: Dictionary = {}  # device -> {axis: true}


static func button_code(button: JoyButton) -> int:
	return int(button) if int(button) >= 0 and int(button) <= JOY_BUTTON_DPAD_RIGHT else -1


static func axis_value(axis: JoyAxis, v: float) -> int:
	if axis == JOY_AXIS_TRIGGER_LEFT or axis == JOY_AXIS_TRIGGER_RIGHT:
		return clampi(roundi(v * 32767.0), 0, 32767)
	return clampi(roundi(v * 32767.0), -32768, 32767)


static func layout_code(joy_name: String) -> int:
	var n := joy_name.to_lower()
	for key in ["xbox", "x-box", "xinput"]:
		if n.contains(key):
			return 1
	for key in ["playstation", "ps3", "ps4", "ps5", "dualsense", "dualshock", "sony"]:
		if n.contains(key):
			return 2
	for key in ["nintendo", "switch", "joy-con"]:
		if n.contains(key):
			return 3
	return 0


func forward(event: InputEvent, bridge: Object, modal_owns_input: bool) -> bool:
	if bridge == null:
		return false
	var is_button := event is InputEventJoypadButton
	var is_motion := event is InputEventJoypadMotion
	if not is_button and not is_motion:
		return false
	if modal_owns_input:
		release_held(bridge)
		return false
	if is_button:
		var be := event as InputEventJoypadButton
		var code := button_code(be.button_index)
		if code < 0:
			return false
		var held: Dictionary = _buttons.get(be.device, {})
		if be.pressed:
			held[code] = true
			_buttons[be.device] = held
		else:
			if not held.has(code):
				return false
			held.erase(code)
		bridge.send_input(TYPE_BUTTON, code, 1 if be.pressed else 0, be.device, 0)
		return true
	var me := event as InputEventJoypadMotion
	var axis := int(me.axis)
	if axis < 0 or axis > JOY_AXIS_TRIGGER_RIGHT:
		return false
	var value := axis_value(me.axis, me.axis_value)
	var axes: Dictionary = _axes.get(me.device, {})
	if value != 0:
		axes[axis] = true
		_axes[me.device] = axes
	else:
		axes.erase(axis)
	bridge.send_input(TYPE_AXIS, axis, 0, me.device, value)
	return true


func release_held(bridge: Object) -> void:
	for device in _buttons.keys():
		_release_device(int(device), bridge)
	for device in _axes.keys():
		_release_device(int(device), bridge)


func on_joy_connection_changed(device: int, connected: bool, bridge: Object) -> void:
	if bridge == null:
		return
	if connected:
		bridge.send_input(TYPE_ADDED, layout_code(Input.get_joy_name(device)), 0, device, 0)
		return
	_release_device(device, bridge)
	bridge.send_input(TYPE_REMOVED, 0, 0, device, 0)


# Release every button and zero every axis one device still holds, then forget them.
func _release_device(device: int, bridge: Object) -> void:
	var held_buttons: Dictionary = _buttons.get(device, {})
	for code in held_buttons.keys():
		bridge.send_input(TYPE_BUTTON, int(code), 0, device, 0)
	_buttons.erase(device)
	var held_axes: Dictionary = _axes.get(device, {})
	for axis in held_axes.keys():
		bridge.send_input(TYPE_AXIS, int(axis), 0, device, 0)
	_axes.erase(device)
