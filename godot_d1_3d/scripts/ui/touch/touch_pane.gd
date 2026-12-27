extends Control

## What everything on the glass shares: sizes in millimetres, text that fits its place, gold frames.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const TEXT := 2.0          # mm: a line, a heading
const HEAD := 2.6
const LINE := 1.35         # from one line to the next, of the text's size
const HELD_FILL := Color(0.24, 0.17, 0.08, 0.95)
const LIT_FILL := Color(0.16, 0.12, 0.06, 0.95)
const FILL := Color(0.055, 0.055, 0.063, 0.90)

var mm := 17.6             # px per mm on the glass
var letters: Font = UiTheme.font()


func _init() -> void:
	focus_mode = Control.FOCUS_NONE


# In the game's language what stands there in English as a whole; a text with a number in it comes here ready (tr()).
func _in_language(text: String) -> String:
	return String(TranslationServer.translate(text)) if text != "" else text


## The size in px at which `text` is `size_mm` high, or as much lower as `width` asks for.
func text_px(text: String, size_mm: float, width := 0.0) -> int:
	text = _in_language(text)
	var px := maxi(roundi(size_mm * mm), 8)
	if width > 0.0:
		var wide := letters.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if wide > width:
			px = maxi(floori(px * width / wide), 6)
	return px


## `text` in lines that stand in `width` at their full size.
func wrapped(text: String, size_mm: float, width: float) -> Array[String]:
	var out: Array[String] = []
	var px := text_px("", size_mm)
	for word in _in_language(text).split(" ", false):
		var longer := word if out.is_empty() else out[-1] + " " + word
		if not out.is_empty() and letters.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
			out[-1] = longer
		else:
			out.append(word)
	return out


## One line; `at` is the middle of its left edge, or of its right one with HORIZONTAL_ALIGNMENT_RIGHT, or its centre.
func write(text: String, at: Vector2, size_mm: float, color: Color, width := 0.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	text = _in_language(text)
	var px := text_px(text, size_mm, width)
	var wide := letters.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var from := at + Vector2(0, px * 0.36)
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		from.x -= wide
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		from.x -= wide / 2.0
	draw_string(letters, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## `size` is the height of a line in millimetres; `centre` the middle of the text's capitals. With a dark edge, for text over the game.
func draw_text(text: String, centre: Vector2, size_mm: float, color: Color) -> void:
	text = _in_language(text)
	var px := maxi(roundi(size_mm * mm), 8)
	var width := letters.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var from := Vector2(centre.x - width / 2.0, centre.y + px * 0.36)
	draw_string_outline(letters, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(roundi(px * 0.22), 3), Color(0, 0, 0, 0.85))
	draw_string(letters, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func frame(rect: Rect2, lit := false, fill := FILL) -> void:
	var box := UiTheme.slot_style(lit)
	box.bg_color = fill
	box.shadow_size = 0
	box.set_corner_radius_all(roundi(0.6 * mm))
	box.set_border_width_all(maxi(roundi((0.18 if lit else 0.09) * mm), 1))
	draw_style_box(box, rect)


## A picture as large as the place allows, in its own shape.
func draw_fitted(tex: Texture2D, rect: Rect2, tint := Color.WHITE) -> void:
	if tex == null:
		return
	var s := tex.get_size()
	var k := minf(rect.size.x / s.x, rect.size.y / s.y)
	draw_texture_rect(tex, Rect2(rect.get_center() - s * k / 2.0, s * k), false, tint)
