extends "res://scripts/ui/touch/touch_part.gd"

## The engine's automap round the hero, top right. A tap opens the big map; with that open a tap beside the controls
## closes it again. The engine paints a new picture on every request, so it is asked four times a second, and not in a frame
## that has a step of the engine to work out as well (plan item 88).

const TAB := 9               # SDL's code; the PC's key for the big map
const ASK_MS := 250
const LATE_MS := 60          # frames as long as the engine's steps leave no other
const ENGINE_WIDE := 184     # how much of the engine's map it shows, in its pixels

var box := Rect2()
var picture: Texture2D = null
var big := false             # the big map is open
var clock := Callable()
var send_key := Callable()

var _bridge: Object = null
var _asked := -ASK_MS
var _step := -1


func setup(bridge: Object) -> void:
	_bridge = bridge


func fit(p_box: Rect2, px_mm: float) -> void:
	box = p_box
	mm = px_mm
	queue_redraw()


func hit(p: Vector2) -> bool:
	return big or box.has_point(p)       # it is asked last: every control comes first


func release(p: Vector2) -> void:
	if big or box.has_point(p):
		send_key.call(TAB)


func tick() -> void:
	if _bridge.is_automap_active() != big:
		big = not big
		queue_redraw()
	var now: int = clock.call()
	var step: int = _bridge.get_game_tick()
	var stepped := step != _step
	_step = step
	if big or now - _asked < ASK_MS + (LATE_MS if stepped else 0):
		return
	_asked = now
	var fresh: Texture2D = _bridge.get_minimap_texture(Vector2i(ENGINE_WIDE, roundi(ENGINE_WIDE * box.size.y / box.size.x)))
	if fresh != null:
		picture = fresh
		queue_redraw()


func _draw() -> void:
	draw_rect(box, Color(0.02, 0.02, 0.025, 0.62))
	if picture != null and not big:
		# The engine's lines are one of its pixels thin: a second time, a little lower, they can be seen on a phone.
		var px := box.size.x / picture.get_width()
		draw_texture_rect(picture, box, false)
		draw_texture_rect_region(picture, Rect2(box.position + Vector2(0, px * 0.6), box.size - Vector2(0, px * 0.6)), Rect2(0, 0, picture.get_width(), picture.get_height() - 0.6))
	draw_rect(box, RIM, false, 0.22 * mm)
	draw_rect(box.grow(-0.45 * mm), Color(RIM, 0.25), false, 0.10 * mm)
