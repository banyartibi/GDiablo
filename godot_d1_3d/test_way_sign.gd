extends SceneTree

# "Up to level 13" and the other ways (plan item 108): the engine's words stand over the way itself, not where the mouse
# happens to lie, and no name covers the frame rate in the corner. The phone's sign: test_touch_status.gd. Engine-free.

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const View := preload("res://scripts/native_25d_view.gd")

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS: " if cond else "  FAIL: ") + what)
	if not cond:
		_fails += 1


class MockBridge extends RefCounted:
	var info := {}
	var target := {}
	func is_game_running() -> bool: return true
	func is_engine_ready() -> bool: return true
	func get_hud_state_hashes() -> PackedInt64Array: return PackedInt64Array([1, 2, 3, 4, 5, 6])
	func get_ui_panels() -> Vector2i: return Vector2i.ZERO
	func has_hover_item() -> bool: return not info.is_empty()
	func get_hover_item_info() -> Dictionary: return info.duplicate()
	func get_cursor_target() -> Dictionary: return target
	func says(text: String, cell: Vector2i, item := -1) -> void:
		info = {"name": text, "stats": "", "quality": 0, "is_inventory": false, "is_monster": false} if text != "" else {}
		target = {"item": item, "monster": -1, "object": -1, "player": -1, "x": cell.x, "y": cell.y}


# Cell (40, 40) is in the middle of the screen while `camera` is zero.
class MockView extends RefCounted:
	var camera := Vector2.ZERO
	var middle := Vector2.ZERO
	func camera_zoom() -> float: return 1.5
	func screen_of_cell(cell: Vector2) -> Vector2:
		return middle + (cell - Vector2(40, 40)) * 60.0 - camera


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	var bridge := MockBridge.new()
	var view := MockView.new()
	view.middle = root.get_visible_rect().size / 2.0
	hud.set_bridge(bridge)
	hud.view = func(): return view
	var tip: Control = hud.tooltip
	var mouse := root.get_mouse_position()
	print("  the mouse lies at %s, the middle is %s" % [mouse, view.middle])

	bridge.says("Up to level 13", Vector2i(41, 40))
	hud._process(0.016)
	var stairs := view.screen_of_cell(Vector2(41, 40))
	var box := tip.get_global_rect()
	_ok(tip.visible and tip.title_label.text == "Up to level 13", "the engine's words show")
	_ok(absf(box.get_center().x - stairs.x) < 2.0 and box.end.y < stairs.y and box.end.y > stairs.y - 150.0, "over the stairs (%s, stairs at %s)" % [box, stairs])
	view.camera = Vector2(30, 12)
	hud._process(0.016)
	_ok(tip.global_position.distance_to(box.position - Vector2(30, 12)) < 2.0, "and go with them when the camera moves (%s)" % (tip.global_position - box.position))
	view.camera = Vector2.ZERO
	bridge.says("Short Bow", Vector2i(39, 41), 7)
	hud._process(0.016)
	_ok(absf(tip.get_global_rect().get_center().x - view.screen_of_cell(Vector2(39, 41)).x) < 2.0, "a thing a pad chose: over the thing, not at a mouse far away")
	view.middle = mouse + Vector2(60, 60)
	bridge.says("Long Bow", Vector2i(39, 39), 8)          # its cell is where the mouse is
	hud._process(0.016)
	_ok(absf(tip.get_global_rect().get_center().x - maxf(mouse.x, 12.0 + tip.size.x / 2.0)) < 2.0, "a thing under the mouse: at the mouse, as ever (%s)" % tip.get_global_rect())
	bridge.says("", Vector2i.ZERO)
	hud._process(0.016)
	_ok(not tip.visible, "gone with the engine's words")

	var line := Rect2(40, 75, 90, 26)
	tip.keep_off = func(): return [Rect2(40, 40, 200, 30), line]
	for at in [Vector2(70, 60), Vector2(70, 130), Vector2(0, 0), Vector2(-20, -6)]:
		tip.show_item({"name": "Up to level 13"}, at)
		_ok(not tip.get_global_rect().intersects(line) and not tip.get_global_rect().intersects(Rect2(40, 40, 200, 30)), "asked for at %s it does not cover the lines in the corner (%s)" % [at, tip.get_global_rect()])
	tip.show_item({"name": "Potion of Healing"}, Vector2(900, 500))
	_ok(absf(tip.get_global_rect().get_center().x - 920.0) < 2.0 and absf(tip.get_global_rect().end.y - 490.0) < 2.0, "elsewhere it stands where it did")
	hud.free()

	# The real view: the place of a cell is the one its own reading of the mouse answers with.
	var real := View.new()
	real.set_process(false)
	root.add_child(real)
	real.set_process(false)
	real.camera = Camera2D.new()
	real.add_child(real.camera)
	real.camera.position = Vector2(500, 900)
	real.camera.zoom = Vector2(1.7, 1.7)
	var p: Vector2 = real.screen_of_cell(Vector2(50, 33))
	_ok(real.get_world_mouse_position(p).distance_to(Vector2((50 - 33) * 32.0, (50 + 33) * 16.0 + 16.0)) < 0.1, "the view's screen_of_cell()")
	real.free()

	print("RESULT: %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
