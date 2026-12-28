extends SceneTree

# Plan item 137: in Chinese, Japanese and Korean the engine has no letters for the words on its map (the level, the
# difficulty). map_words.gd writes them where the engine would, whatever the screen's shape.

const MapWords = preload("res://scripts/ui/map_words.gd")

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var words := MapWords.new()
	root.add_child(words)
	words.put([], Vector2(1280, 720), Vector2(2560, 1440))
	_check(not words.visible, "nothing to write: the engine does it")
	words.put(["タウン", "難易度 通常"], Vector2(1280, 720), Vector2(2560, 1440))
	_check(words.visible and words.text == "タウン\n難易度 通常", "both lines")
	_check(words.position == Vector2(16, 16) and words.get_theme_font_size("font_size") == 28, "twice as large on a screen twice as large: %s %d" % [words.position, words.get_theme_font_size("font_size")])
	words.put(["タウン"], Vector2(1280, 720), Vector2(3200, 1440))
	_check(words.position == Vector2(16 + 320, 16), "on a wider screen it stays on the map's picture, which is in the middle: %s" % words.position)
	var changes := [0]
	words.theme_changed.connect(func(): changes[0] += 1)
	words.put(["タウン"], Vector2(1280, 720), Vector2(3200, 1440))
	_check(changes[0] == 0, "the same again costs nothing")
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
