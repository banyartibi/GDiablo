extends Node
class_name JoypadInput

## Routes gamepads: to the engine while it is the engine's turn, otherwise to Godot's own ui_* actions. An event the
## engine got is marked handled, so a press in the game never also presses a focused button.

const Forwarder = preload("res://scripts/input/joypad_forwarder.gd")

var _forwarder := Forwarder.new()
var _bridge: Object = null
var _engine_turn := Callable()


## `engine_turn` returns true while the engine takes the pads: in the game or during a video, with no panel open.
func setup(bridge: Object, engine_turn: Callable) -> void:
	_bridge = bridge
	_engine_turn = engine_turn


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	for device in Input.get_connected_joypads():
		_on_joy_connection_changed(device, true)


func _process(_delta: float) -> void:
	# A panel opened or the game ended with the stick held: the hero must not walk on behind it.
	if not _engine_turn.call():
		_forwarder.release_held(_bridge)


func _input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if _forwarder.forward(event, _bridge, not _engine_turn.call()):
		get_viewport().set_input_as_handled()


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	_forwarder.on_joy_connection_changed(device, connected, _bridge)
