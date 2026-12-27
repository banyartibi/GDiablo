extends SceneTree

# Plan item 87, Task 13 follow-up: the engine's videos (intro, Lazarus, ending) are seen, not only heard. Neither the
# main menu nor the Definitive view shows the engine's picture, so VideoScreen covers them while a video plays.
# Engine-free: a mock bridge.

const VideoScreen = preload("res://scripts/ui/video_screen.gd")
const W := 8
const H := 4

var _fails := 0


class MockBridge extends RefCounted:
	var playing := false
	var frame_id := 7
	var color := Color.RED
	var keys := []
	var clicks := []
	var fetched := 0

	func is_video_playing() -> bool:
		return playing

	func get_frame_id() -> int:
		return frame_id

	func get_frame_width() -> int:
		return W

	func get_frame_height() -> int:
		return H

	func get_frame_bytes() -> PackedByteArray:
		fetched += 1
		var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
		img.fill(color)
		return img.get_data()

	func send_key_event(keycode: int, pressed: bool) -> void:
		keys.append([keycode, pressed])

	func send_input(type: int, code: int, state: int, x: int, y: int) -> void:
		clicks.append([type, code, state, x, y])


# Stands for the menu and the HUD below: it must get nothing while a video plays.
class Below extends Node:
	var got := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey or event is InputEventMouseButton:
			got += 1


class OldBridge extends RefCounted:
	pass


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(keycode: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = pressed
	root.push_input(ev)


func _click(pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = root.get_visible_rect().size * 0.5
	ev.pressed = pressed
	root.push_input(ev, true)


func _shown(screen: Object) -> Color:
	return screen.picture.texture.get_image().get_pixel(1, 1) if screen.picture.texture != null else Color.TRANSPARENT


func _initialize() -> void:
	var bridge := MockBridge.new()
	var below := Below.new()
	root.add_child(below)
	var screen = VideoScreen.new()
	screen.setup(bridge)
	root.add_child(screen)
	await _frames(2)
	_check(not screen.visible, "hidden while no video plays")
	_key(KEY_A, true)
	await _frames(1)
	_check(below.got == 1 and bridge.keys.is_empty(), "input passes through while hidden")

	bridge.playing = true
	await _frames(2)
	_check(screen.visible, "covers the screen while a video plays")
	_check(_shown(screen) == Color.TRANSPARENT, "black until the video's first picture, not the last game frame")
	bridge.frame_id += 1
	bridge.color = Color.GREEN
	await _frames(2)
	_check(_shown(screen).is_equal_approx(Color.GREEN), "shows the engine's picture")
	bridge.frame_id += 1
	await _frames(4)
	_check(bridge.fetched == 2, "and each following one once (%d)" % bridge.fetched) # headless Godot does not update textures
	_check(screen.layer > 140, "above the menu (130) and the loading screen (140)")

	below.got = 0
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	_click(true)
	_click(false)
	await _frames(1)
	_check(bridge.keys == [[KEY_ESCAPE, true], [KEY_ESCAPE, false]], "keys go to the engine, which decides what skips")
	_check(bridge.clicks == [[2, 1, 1, W / 2, H / 2], [2, 1, 0, W / 2, H / 2]], "so do clicks, in the engine's pixels")
	_check(below.got == 0, "and nothing below gets them (%d)" % below.got)

	bridge.playing = false
	await _frames(1)
	_check(screen.visible, "stays for a moment, so nothing flashes between two videos")
	await create_timer(0.4).timeout
	_check(not screen.visible and screen.picture.texture == null, "then goes, without its last picture")

	screen.setup(OldBridge.new())
	await _frames(2)
	_check(not screen.visible, "a bridge without videos is ignored")

	var src := FileAccess.get_file_as_string("res://scripts/bridge_receiver.gd")
	_check(src.contains("ui/video_screen.gd"), "bridge_receiver creates it")
	print("video screen: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
