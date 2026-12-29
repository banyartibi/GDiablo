extends "res://scripts/ui/touch/touch_pane.gd"

## A button of the full screens: a gold frame with a word, a shape or a picture. It acts when the finger lifts on it.

signal pressed

const Glyphs = preload("res://scripts/ui/touch/touch_glyphs.gd")

var text := "":
	set(v):
		if v != text:
			text = v
			queue_redraw()
var glyph := ""                # of TouchGlyphs
var picture: Texture2D = null
var lit := false:              # the open tab, the chosen place
	set(v):
		if v != lit:
			lit = v
			queue_redraw()
var enabled := true:
	set(v):
		if v != enabled:
			enabled = v
			queue_redraw()
var locked := false:           # grey, with a padlock; a tap still acts, to say why
	set(v):
		if v != locked:
			locked = v
			queue_redraw()
var round_one := false
var text_mm := 2.4

var _held := false


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	visibility_changed.connect(_let_go)


func put(rect: Rect2, px_mm: float) -> void:
	mm = px_mm
	position = rect.position
	size = rect.size
	queue_redraw()


func _let_go() -> void:
	_held = false
	queue_redraw()


# Godot forgets which control the mouse was pressed on when the window gets the focus from that very press; then the release
# never comes to the button (item 149: the first click on the X of a window without the focus did nothing).
func _input(event: InputEvent) -> void:
	if _held and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_late_release.call_deferred(Rect2(Vector2.ZERO, size).has_point(make_input_local(event).position))


func _late_release(on_it: bool) -> void:
	if _held:
		_let_go()
		if on_it:
			pressed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		var was := _held
		_held = event.pressed and enabled
		queue_redraw()
		if was and not event.pressed and Rect2(Vector2.ZERO, size).has_point(event.position):
			pressed.emit()


func _draw() -> void:
	var dim := 1.0 if enabled and not locked else 0.4
	var all := Rect2(Vector2.ZERO, size)
	var fill := HELD_FILL if _held else (LIT_FILL if lit else FILL)
	if round_one:
		draw_circle(all.get_center(), size.x / 2.0, fill, true, -1.0, true)
		draw_arc(all.get_center(), size.x / 2.0, 0.0, TAU, 48, UiTheme.GOLD_ACTIVE if _held else UiTheme.GOLD, 0.15 * mm, true)
	else:
		frame(all, lit or _held, fill)
	var room := all.grow(-0.8 * mm)
	if picture != null:
		draw_fitted(picture, room, Color(1, 1, 1, dim))
	elif glyph != "":
		Glyphs.draw(self, glyph, all.get_center(), minf(size.x, size.y) * 0.29, dim)
	if locked:
		var lock := 1.7 * mm
		Glyphs.draw(self, "lock", Vector2(room.position.x + lock * 0.6, all.get_center().y), lock * 0.62, 0.9)
		room = room.grow_side(SIDE_LEFT, -lock * 1.4)
		write(text, room.get_center(), text_mm, Color(UiTheme.TEXT, dim), room.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	elif text != "":
		write(text, all.get_center(), text_mm, Color(UiTheme.GOLD_ACTIVE if lit else UiTheme.TEXT, dim), room.size.x, HORIZONTAL_ALIGNMENT_CENTER)
