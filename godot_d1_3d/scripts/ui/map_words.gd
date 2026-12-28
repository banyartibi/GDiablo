extends Label

## The level's name and the difficulty on the big map, in the languages whose letters the engine does not have (plan item 137).

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const CORNER := 8.0                # where the engine writes them, px of its own picture
const LETTER := 14.0

var _at := []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))


## `words`: the bridge's get_automap_words(). `map`: the size of the engine's picture, which stands in the middle of `screen`.
func put(words: Array, map: Vector2, screen: Vector2) -> void:
	visible = not words.is_empty()
	if not visible or _at == [words, map, screen]:
		return
	_at = [words.duplicate(), map, screen]
	var k := minf(screen.x / map.x, screen.y / map.y)
	text = "\n".join(words)
	add_theme_font_size_override("font_size", roundi(LETTER * k))
	add_theme_constant_override("outline_size", roundi(3.0 * k))
	position = (screen - map * k) / 2.0 + Vector2(CORNER, CORNER) * k
