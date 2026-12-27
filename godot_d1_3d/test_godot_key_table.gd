extends SceneTree

# Engine library needed (run_tests.sh --all). Plan item 87, Task 20: Godot's key codes become the engine's
# (SDL's numbers, which diablo.ini's key names and the engine's code stand for).
# needs-local: godot_d1_3d/bin

const SCANCODE := 1 << 30

# [Godot key, engine key]
const TABLE := [
	[KEY_A, 97], [KEY_M, 109], [KEY_Z, 122],
	[KEY_0, 48], [KEY_9, 57],
	[KEY_F1, SCANCODE | 58], [KEY_F12, SCANCODE | 69], [KEY_F13, SCANCODE | 104], [KEY_F24, SCANCODE | 115],
	[KEY_ESCAPE, 27], [KEY_ENTER, 13], [KEY_TAB, 9], [KEY_BACKTAB, 9], [KEY_SPACE, 32], [KEY_BACKSPACE, 8],
	[KEY_DELETE, 127], [KEY_INSERT, SCANCODE | 73], [KEY_HOME, SCANCODE | 74], [KEY_END, SCANCODE | 77],
	[KEY_PAGEUP, SCANCODE | 75], [KEY_PAGEDOWN, SCANCODE | 78],
	[KEY_RIGHT, SCANCODE | 79], [KEY_LEFT, SCANCODE | 80], [KEY_DOWN, SCANCODE | 81], [KEY_UP, SCANCODE | 82],
	[KEY_CTRL, SCANCODE | 224], [KEY_SHIFT, SCANCODE | 225], [KEY_ALT, SCANCODE | 226], [KEY_META, SCANCODE | 227],
	[KEY_CAPSLOCK, SCANCODE | 57], [KEY_PRINT, SCANCODE | 70], [KEY_SCROLLLOCK, SCANCODE | 71],
	[KEY_PAUSE, SCANCODE | 72], [KEY_NUMLOCK, SCANCODE | 83], [KEY_MENU, SCANCODE | 101],
	[KEY_KP_DIVIDE, SCANCODE | 84], [KEY_KP_MULTIPLY, SCANCODE | 85], [KEY_KP_SUBTRACT, SCANCODE | 86],
	[KEY_KP_ADD, SCANCODE | 87], [KEY_KP_ENTER, SCANCODE | 88], [KEY_KP_PERIOD, SCANCODE | 99],
	[KEY_KP_1, SCANCODE | 89], [KEY_KP_9, SCANCODE | 97], [KEY_KP_0, SCANCODE | 98],
	[KEY_QUOTELEFT, 96], [KEY_BRACKETLEFT, 91], [KEY_BRACKETRIGHT, 93], [KEY_BACKSLASH, 92], [KEY_SEMICOLON, 59],
	[KEY_APOSTROPHE, 39], [KEY_COMMA, 44], [KEY_PERIOD, 46], [KEY_SLASH, 47], [KEY_MINUS, 45], [KEY_EQUAL, 61],
]

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var bridge = ClassDB.instantiate("DiabloBridge")
	if bridge == null or not bridge.has_method("godot_to_host_key"):
		_check(false, "DiabloBridge.godot_to_host_key exists")
	else:
		for row in TABLE:
			var got: int = bridge.godot_to_host_key(row[0])
			_check(got == row[1], "%s -> %d (got %d)" % [OS.get_keycode_string(row[0]), row[1], got])
		# The HUD sends engine codes already: they pass unchanged.
		for code in [97, 27, SCANCODE | 58]:
			_check(bridge.godot_to_host_key(code) == code, "engine code %d stays" % code)
	print("RESULT: %d failed" % _fails)
	quit(1 if _fails > 0 else 0)
