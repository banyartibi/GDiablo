extends Node

## The last node of a frame to have its turn: by now everybody has asked the engine what they want to know. The engine's thread
## waits for this and makes its step in the rest of the frame, so that none of them has to wait for it (plan item 88,
## DevilutionX/Source/engine/dx.cpp).

var bridge: Object = null


func _init() -> void:
	name = "FrameEnd"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1 << 20


func _process(_delta: float) -> void:
	if is_instance_valid(bridge):
		bridge.frame_read()
