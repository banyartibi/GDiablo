extends SceneTree

# SDL-free core, plan item 87, Task 10: a fatal engine error reaches the player as a Godot dialog (it used to be an
# SDL message box or a dialog inside the engine's own picture). Engine-free: a mock bridge, and the source text of
# bridge_receiver.gd for the wiring.

const FatalErrorWatch = preload("res://scripts/ui/fatal_error_watch.gd")

var _fails := 0


class MockBridge extends RefCounted:
	var message := ""

	func take_fatal_error() -> String:
		var m := message
		message = ""
		return m


class OldBridge extends RefCounted:
	pass


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _dialogs(watch: Node) -> Array:
	return watch.get_children().filter(func(c): return c is AcceptDialog)


func _initialize() -> void:
	var bridge := MockBridge.new()
	var watch = FatalErrorWatch.new()
	watch.bridge = bridge
	root.add_child(watch)

	_check(not watch.poll() and _dialogs(watch).is_empty(), "no error, no dialog")

	bridge.message = "x"
	_check(watch.poll(), "poll() reports the error")
	_check(_dialogs(watch).size() == 1 and _dialogs(watch)[0].dialog_text == "x", "one dialog with the engine's text")

	bridge.message = "a second error"
	_check(watch.poll() and _dialogs(watch).size() == 1, "still one dialog while it is up")

	# After OK the receiver goes on: it quits if the engine asked for it. Some errors are not the end (a language
	# without fonts.mpq falls back to English), and then the game continues.
	_dialogs(watch)[0].confirmed.emit()
	await process_frame
	_check(_dialogs(watch).is_empty(), "OK closes the dialog")
	_check(watch.poll() and _dialogs(watch)[0].dialog_text == "a second error", "the next error gets its own dialog")
	_dialogs(watch)[0].canceled.emit()
	await process_frame
	_check(not watch.poll() and _dialogs(watch).is_empty(), "closing it works like OK, and the game goes on")

	var old = FatalErrorWatch.new()
	old.bridge = OldBridge.new()
	_check(not old.poll(), "a bridge without take_fatal_error() is ignored")
	old.free()

	# The receiver looks for an error once more after it sees the quit request: the engine stores the error first and
	# asks to quit second, so polling only at the start of the frame could miss it and quit without a word.
	var src := FileAccess.get_file_as_string("res://scripts/bridge_receiver.gd")
	var body := src.substr(src.find("func _process_body("))
	var quit_seen := body.find("is_quit_requested()")
	var first_poll := body.find("fatal_error_watch.poll()")
	var second_poll := body.find("fatal_error_watch.poll()", quit_seen)
	_check(first_poll >= 0 and first_poll < quit_seen, "bridge_receiver polls at the start of the frame")
	_check(second_poll > quit_seen and second_poll < body.find("get_tree().quit()", quit_seen), "and again before it quits")

	print("fatal error dialog: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
