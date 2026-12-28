extends "res://scripts/ui/touch/touch_part.gd"

## The big button: a quarter of a circle in the bottom right corner, `at` is the corner. The engine decides what it does (get_touch_target): strike the enemy near, held on and
## on; else talk, open, pick up, take the stairs. Its picture says which.

const Glyphs = preload("res://scripts/ui/touch/touch_glyphs.gd")

const GLYPHS := {"none": "sword", "attack": "sword", "talk": "bubble", "open": "door", "pickup": "bag", "stairs": "steps"}
const ASK_MS := 100
const ROUND := 1.6             # mm, its three corners
const OPEN_IN := Color(0.05, 0.045, 0.04, 0.50)       # more to be seen through than the small buttons: it covers a piece of the world
const OPEN_OUT := Color(0.08, 0.07, 0.06, 0.30)

var kind := "none"
var cell := Vector2i(-1, -1)   # of what it would act on
var clock := Callable()
var shape := PackedVector2Array()       # its outline

var _bridge: Object = null
var _held := false
var _asked := -ASK_MS


func setup(bridge: Object) -> void:
	_bridge = bridge


func put(circle: Dictionary, px_mm: float) -> void:
	super(circle, px_mm)
	reach = 1.0            # a finger between it and the skills is nobody's
	shape = _quarter(radius)


## The middle of the largest circle within the quarter.
func middle() -> Vector2:
	return at - Vector2.ONE * radius * (sqrt(2.0) - 1.0)


func _quarter(r: float) -> PackedVector2Array:
	var points := PackedVector2Array([at])
	for i in 33:
		points.append(at + Vector2.from_angle(PI + PI / 2.0 * i / 32.0) * r)
	var smaller := Geometry2D.offset_polygon(points, -ROUND * mm, Geometry2D.JOIN_ROUND)
	var whole := Geometry2D.offset_polygon(smaller[0], ROUND * mm, Geometry2D.JOIN_ROUND) if not smaller.is_empty() else []
	return whole[0] if not whole.is_empty() else points


func press(_p: Vector2) -> void:
	_set_held(true)


func release(_p: Vector2) -> void:
	_set_held(false)


func cancel() -> void:
	_set_held(false)


func _set_held(on: bool) -> void:
	_held = on
	_bridge.touch_main(on)
	queue_redraw()


func tick() -> void:
	var now: int = clock.call()
	if now - _asked < ASK_MS:
		return
	_asked = now
	var target: Dictionary = _bridge.get_touch_target()
	cell = target["cell"]
	var k: String = target["kind"]
	if k != kind:
		kind = k
		queue_redraw()


func _draw() -> void:
	if shape.is_empty():
		return
	var uvs := PackedVector2Array()
	for p in shape:
		uvs.append(Vector2(0.5, 0.5) + (p - at) / radius * 0.48)       # the disc's last hundredths fade away
	draw_colored_polygon(shape, Color.WHITE, uvs, disc(Color(HELD_IN, 0.5) if _held else OPEN_IN, Color(HELD_OUT, 0.5) if _held else OPEN_OUT))
	var rim := shape.duplicate()
	rim.append(shape[0])
	draw_polyline(rim, UiTheme.GOLD_ACTIVE if _held else RIM, 0.22 * mm, true)
	Glyphs.draw(self, GLYPHS[kind], middle(), radius * 0.24, 0.45 if kind == "none" else 1.0)
