extends SceneTree

# Engine-free. What a click on the game means besides its place (plan item 116): Shift goes with it (strike or cast from
# where the hero stands), and a name on the floor is its item. The engine's half: test_floor_click_engine.gd.

const View := preload("res://scripts/native_25d_view.gd")

var _fails := 0


class Bridge extends Node:
	var calls: Array = []
	var held := false
	func is_game_running() -> bool: return true
	func is_modal_active() -> bool: return false
	func is_text_input_active() -> bool: return false
	func has_held_item() -> bool: return held
	func drop_held_item() -> void: calls.append(["drop"])
	func get_cursor_id() -> int: return 1
	func map_world_to_screen(p: Vector2) -> Vector2i: return Vector2i(p)
	func send_input(type: int, code: int, state: int, _x: int, _y: int) -> void: calls.append([type, code, state])
	func set_item_label_under_mouse(id: int) -> void: calls.append(["name", id])
	func take() -> Array:
		var out := calls
		calls = []
		return out


func check(what: String, ok: bool) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _init() -> void:
	_run.call_deferred()


func _button(at: Vector2, button := MOUSE_BUTTON_LEFT, pressed := true, shift := false, ctrl := false) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.position = at
	ev.button_index = button
	ev.pressed = pressed
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	return ev


func _move(at: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	return ev


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var middle := root.get_visible_rect().size / 2.0
	var view = View.new()
	view.set_process(false)
	root.add_child(view)
	view.set_process(false)
	var camera := Camera2D.new()
	view.add_child(camera)
	view.camera = camera
	camera.zoom = Vector2(2, 2)
	camera.position = Vector2(1000, 3000)
	var b := Bridge.new()
	root.add_child(b)
	view.diablo_bridge = b
	view.is_active = true
	view._init_bridge_caps()

	var floor_at := middle + Vector2(-300, 100)
	view.handle_input(_button(floor_at))
	check("a plain click brings nothing with it", [2, 1, 1] in b.take())
	view.handle_input(_button(floor_at, MOUSE_BUTTON_LEFT, true, true))
	check("Shift goes with a click", [2, 1, 1 | 2] in b.take())
	view.handle_input(_button(floor_at, MOUSE_BUTTON_RIGHT, true, true))
	check("and with the skill's", [2, 3, 1 | 2] in b.take())
	view.handle_input(_button(floor_at, MOUSE_BUTTON_LEFT, false, true, true))
	check("and with the release", [2, 1, 2 | 4] in b.take())

	# item 5 in the middle, its name 60 px above it
	var node := Node2D.new()
	node.position = camera.position
	var label := Label.new()
	label.name = "Label"
	label.scale = Vector2(0.5, 0.5)
	label.size = Vector2(200, 40)
	label.position = Vector2(-50, -50)
	label.set_meta(&"at", Vector2(-50, -50))
	node.add_child(label)
	view.add_child(node)
	view.item_nodes[5] = node
	view._snap_item_labels()
	var on_name := middle + Vector2(60, -80)
	b.take()
	view.handle_input(_move(on_name))
	check("the mouse on a name is on its item", b.take()[0] == ["name", 5])
	view.handle_input(_move(on_name + Vector2(5, 0)))
	check("which is said once", b.take() == [[1, 0, 0]])
	view.handle_input(_move(floor_at))
	check("and taken back beside it", ["name", -1] in b.take())
	view.handle_input(_button(on_name))
	var said := b.take()
	check("a click there says the item first", said.find(["name", 5]) == 0 and said.find([2, 1, 1]) == 1)
	camera.position += Vector2(200, 0)
	view._snap_item_labels()
	view.tell_label_under_mouse()
	check("the name that goes away under a still mouse is left", b.take() == [["name", -1]])
	camera.position -= Vector2(200, 0)
	view._snap_item_labels()
	view.tell_label_under_mouse()
	b.take()
	label.visible = false
	view.tell_label_under_mouse()
	check("a name that is not shown is none", b.take() == [["name", -1]])
	label.visible = true
	view.tell_label_under_mouse()
	b.take()
	node.visible = false
	view.tell_label_under_mouse()
	check("nor is one whose item is gone", b.take() == [["name", -1]])
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
