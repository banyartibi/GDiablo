extends "res://touch_test_kit.gd"

# Plan item 88, stage 4, task 5: a video on the phone - a tap only shows how to skip it, holding skips - and Android's Back.

const VideoScreen = preload("res://scripts/ui/video_screen.gd")

var screen
var engine := Engine_.new()


class Engine_ extends RefCounted:
	var playing := false
	var keys := []
	var clicks := []
	func is_video_playing() -> bool: return playing
	func get_language_code() -> String: return "en"
	func get_frame_id() -> int: return 7
	func get_frame_width() -> int: return 8
	func get_frame_height() -> int: return 4
	func get_frame_bytes() -> PackedByteArray: return PackedByteArray()
	func send_key_event(key: int, down: bool) -> void: keys.append([key, down])
	func send_input(type: int, code: int, state: int, x: int, y: int) -> void: clicks.append([type, code, state, x, y])


func _tests() -> void:
	screen = VideoScreen.new()
	screen.setup(engine)
	screen.use_fingers(touch.video)
	root.add_child(screen)
	root.move_child(screen, 0)     # as in the game: the HUD is asked first
	await _test_tap_shows_hint()
	await _test_let_go_early()
	await _test_hold_skips()
	await _test_two_in_a_row()
	await _test_thumb_on_the_stick()
	await _test_back()
	await _test_pc_unchanged()


func _play(on: bool) -> void:
	engine.playing = on
	engine.keys.clear()
	engine.clicks.clear()
	await _frames(2)
	if not on:
		await create_timer(0.25).timeout


func _test_tap_shows_hint() -> void:
	print("-- a tap")
	await _play(true)
	_check(screen.visible and touch.video.is_visible_in_tree() and touch.video.hint == "", "a video plays, no words over it")
	await _tap(SCREEN * Vector2(0.3, 0.5))
	_check(touch.video.hint == "Hold to skip" and engine.playing and engine.keys == [] and engine.clicks == [], "a tap says how, and the video runs on")
	await create_timer(1.2).timeout
	_check(touch.video.hint != "", "to be read in peace")
	await create_timer(1.1).timeout
	_check(touch.video.hint == "", "after two seconds it is gone")
	await _play(false)


func _test_let_go_early() -> void:
	print("-- let go early")
	await _play(true)
	_finger(SCREEN / 2, true)
	await create_timer(0.35).timeout
	_check(touch.video.held() > 0.25 and touch.video.held() < 0.85, "the ring is half way round: %.2f" % touch.video.held())
	_finger(SCREEN / 2, false)
	await create_timer(0.6).timeout
	_check(engine.keys == [] and touch.video.held() == 0.0, "nothing is skipped")
	await _play(false)


func _test_hold_skips() -> void:
	print("-- held")
	await _play(true)
	_finger(SCREEN / 2, true)
	await create_timer(0.6).timeout
	_check(engine.keys == [], "not yet")
	await create_timer(0.6).timeout
	_check(engine.keys == [[KEY_ESCAPE, true], [KEY_ESCAPE, false]], "one Esc after 0.7 s: %s" % [engine.keys])
	await create_timer(0.9).timeout
	_check(engine.keys.size() == 2, "and only one, however long it is held")
	_finger(SCREEN / 2, false)
	await _play(false)
	_check(not touch.video.is_visible_in_tree() and touch.video.hint == "", "nothing of it stays over the game")


func _test_two_in_a_row() -> void:
	print("-- the ending: one after the other")
	await _play(true)
	_finger(SCREEN / 2, true)
	await create_timer(0.9).timeout
	_check(engine.keys.size() == 2, "the first is skipped")
	await create_timer(0.9).timeout
	_check(engine.keys.size() == 2, "the next one is not, with the same finger still down")
	_finger(SCREEN / 2, false)
	_finger(SCREEN / 2, true)
	await create_timer(0.9).timeout
	_check(engine.keys.size() == 4, "but with the next hold")
	_finger(SCREEN / 2, false)
	await _play(false)


func _held() -> bool:
	return touch.fingers._held.values().any(func(part): return part != null)


# Lazarus speaks while the hero walks: the thumb is on the stick, and lifts during the video.
func _test_thumb_on_the_stick() -> void:
	print("-- the thumb on the stick")
	touch.tick()
	var at: Vector2 = touch.stick.at
	_finger(at, true)
	await _frames()
	_check(_held(), "the stick has a finger")
	await _play(true)
	_check(not _held(), "the video takes it away")
	_finger(at, false)
	_finger(at, true)
	await _frames()
	_check(not _held() and touch.video.hint != "", "during it the glass belongs to the video")
	_finger(at, false)
	await _play(false)


func _test_back() -> void:
	print("-- Back")
	await _play(true)
	bridge.take()
	touch.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames()
	_check(engine.keys == [[KEY_ESCAPE, true], [KEY_ESCAPE, false]] and bridge.take() == [], "Back skips the video and does nothing else")
	await _play(false)
	hud.panels.show_both(PanelManager.LEFT_NONE, PanelManager.RIGHT_INVENTORY)
	await _frames()
	touch.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames()
	_check(not hud.panels.any_open() and engine.keys == [], "without a video it closes what is open")


func _test_pc_unchanged() -> void:
	print("-- the PC")
	screen.queue_free()
	await _frames()
	touch.visible = false
	touch.set_process_input(false)
	screen = VideoScreen.new()
	screen.setup(engine)
	root.add_child(screen)
	await _play(true)
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = pressed
		root.push_input(key)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = SCREEN / 2
		click.pressed = pressed
		root.push_input(click, true)
	await _frames()
	_check(engine.keys == [[KEY_SPACE, true], [KEY_SPACE, false]] and engine.clicks == [[2, 1, 1, 4, 2], [2, 1, 0, 4, 2]], "a key and a click go to the engine at once")
	await _play(false)
