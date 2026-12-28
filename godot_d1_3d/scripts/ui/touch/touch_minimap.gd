extends "res://scripts/ui/touch/touch_part.gd"

## The map round the hero, top right (map_drawing.gd, as on the PC). A tap opens the big map; with that open a tap beside the
## controls closes it again. What he has seen of the level is asked four times a second, and not in a frame that has a step of
## the engine to work out as well (plan item 88); where he is, in every picture.

const Drawing = preload("res://scripts/ui/map/map_drawing.gd")
const MapLook = preload("res://scripts/ui/map/map_look.gd")

const TAB := 9               # SDL's code; the PC's key for the big map
const ASK_MS := 250
const LATE_MS := 60          # frames as long as the engine's steps leave no other
const ACROSS := 8.0          # places of the map, from its left to its right
const INSET := 0.5           # mm: the two lines round it

var box := Rect2()
var drawing := Drawing.new()
var big := false             # the big map is open
var clock := Callable()
var send_key := Callable()

var _bridge: Object = null
var _asked := -ASK_MS
var _step := -1
var _clear := -1


func _init() -> void:
	super()
	add_child(drawing)


func setup(bridge: Object) -> void:
	_bridge = bridge


func fit(p_box: Rect2, px_mm: float) -> void:
	box = p_box
	mm = px_mm
	drawing.position = box.position + Vector2(INSET, INSET) * mm
	drawing.size = box.size - Vector2(INSET, INSET) * 2.0 * mm
	drawing.half = drawing.size.x / ACROSS / 2.0
	drawing.letter = roundi(1.4 * mm)
	queue_redraw()


func hit(p: Vector2) -> bool:
	return big or box.has_point(p)       # it is asked last: every control comes first


func release(p: Vector2) -> void:
	if big or box.has_point(p):
		send_key.call(TAB)


func tick() -> void:
	if _clear != MapLook.clear:
		_clear = MapLook.clear
		drawing.strength(MapLook.small_ground(), MapLook.lines())
		queue_redraw()
	var now: int = clock.call()
	var step: int = _bridge.get_game_tick()
	var stepped := step != _step
	_step = step
	var state: Dictionary = _bridge.get_map_state()
	if state.is_empty():
		return                           # between two levels the last picture stays
	big = state["big"]
	drawing.visible = not big
	if big:
		return
	if now - _asked >= ASK_MS + (LATE_MS if stepped else 0):
		_asked = now
		var level: Dictionary = _bridge.get_map_level()
		if not level.is_empty():
			drawing.show_level(level)
	drawing.show_state(state, Drawing.own_place(state))


func _draw() -> void:
	draw_rect(box, Color(0.02, 0.02, 0.025, 0.78 * MapLook.backing()))
	draw_rect(box, RIM, false, 0.22 * mm)
	draw_rect(box.grow(-0.45 * mm), Color(RIM, 0.25), false, 0.10 * mm)
