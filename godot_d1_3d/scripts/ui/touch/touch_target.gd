extends "res://scripts/ui/touch/touch_part.gd"

## The line at the top while a scroll or a skill waits for a place in the world: what is asked, and a button to call it off.
## What waits for an item asks in the bag (touch_bag.gd).

## By the engine's cursor_id. "%s": the spell.
const ASKS := {5: "Tap what to disarm", 7: "Tap an item, a door or a monster", 8: "Tap another hero", 9: "%s: tap where", 10: "Tap another hero"}
const SIZE := Vector2(64.0, 8.5)       # mm
const CANCEL := 16.0
const EDGE := 2.5

var text := ""
var rect := Rect2()
var cancel_rect := Rect2()
var act := Callable()

var _held := false


## Between the screen's left edge and the minimap, in the middle of the screen where it fits.
func fit(screen: Vector2, px_mm: float, map: Rect2) -> void:
	mm = px_mm
	var left := EDGE * mm
	var right := map.position.x - EDGE * mm
	var wide := minf(SIZE.x * mm, right - left)
	rect = Rect2(clampf((screen.x - wide) / 2.0, left, right - wide), map.position.y, wide, SIZE.y * mm)
	cancel_rect = Rect2(rect.end.x - (CANCEL + 0.6) * mm, rect.position.y + 0.6 * mm, CANCEL * mm, rect.size.y - 1.2 * mm)
	queue_redraw()


func ask(p_text: String) -> void:
	text = p_text
	queue_redraw()


func hit(p: Vector2) -> bool:
	return rect.has_point(p)


func press(p: Vector2) -> void:
	_held = cancel_rect.has_point(p)
	queue_redraw()


func release(p: Vector2) -> void:
	var meant := _held and cancel_rect.has_point(p)
	cancel()
	if meant:
		act.call()


func cancel() -> void:
	_held = false
	queue_redraw()


func _draw() -> void:
	frame(rect)
	frame(cancel_rect, _held, HELD_FILL if _held else FILL)
	write("Cancel", cancel_rect.get_center(), 2.2, UiTheme.TEXT, cancel_rect.size.x - mm, HORIZONTAL_ALIGNMENT_CENTER)
	var room := cancel_rect.position.x - rect.position.x
	write(text, Vector2(rect.position.x + room / 2.0, rect.get_center().y), 2.4, UiTheme.GOLD_ACTIVE, room - 3.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
