extends "res://scripts/ui/touch/touch_part.gd"

## A round button that does one thing: a potion, the town portal, the names on the floor, the menu, the bag, the hero.

const Glyphs = preload("res://scripts/ui/touch/touch_glyphs.gd")

var picture: Texture2D = null
var glyph := ""              # of TouchGlyphs, instead of a picture
var count := 0
var usable := true
var marked := false          # a golden dot: something waits there
var at_once := false         # as the finger comes down (potions), not when it lifts
var act := Callable()

var _held := false


func show_count(p_count: int, p_usable: bool) -> void:
	count = p_count
	usable = p_usable
	queue_redraw()


func show_glyph(name_: String) -> void:
	if name_ != glyph:
		glyph = name_
		queue_redraw()


func mark(on: bool) -> void:
	marked = on
	queue_redraw()


func press(_p: Vector2) -> void:
	_set_held(true)
	if at_once and usable:
		act.call()


func release(p: Vector2) -> void:
	_set_held(false)
	if not at_once and usable and hit(p):
		act.call()


func cancel() -> void:
	_set_held(false)


func _set_held(on: bool) -> void:
	_held = on
	queue_redraw()


func _draw() -> void:
	draw_glass(_held and usable)
	if picture != null:
		var s := radius * 1.45
		draw_texture_rect(picture, Rect2(at - Vector2.ONE * s / 2.0, Vector2.ONE * s), false, Color.WHITE if usable else Color(0.45, 0.45, 0.5, 0.45))
	elif glyph != "":
		Glyphs.draw(self, glyph, at, radius * 0.56, 1.0 if usable else 0.4)
	if count > 0:
		draw_badge(str(count), at + Vector2(0.62, 0.70) * radius, UiTheme.COUNT_TEXT)
	if marked:
		draw_circle(at + Vector2(0.70, -0.70) * radius, 1.15 * mm, Color(0.05, 0.03, 0.02, 0.9))
		draw_circle(at + Vector2(0.70, -0.70) * radius, 0.85 * mm, UiTheme.GOLD_ACTIVE)
