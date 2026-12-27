extends "res://scripts/ui/touch/touch_part.gd"

## The big button, bottom right. The engine decides what it does (get_touch_target): strike the enemy near, held on and
## on; else talk, open, pick up, take the stairs. Its picture says which.

const Glyphs = preload("res://scripts/ui/touch/touch_glyphs.gd")

const GLYPHS := {"none": "sword", "attack": "sword", "talk": "bubble", "open": "door", "pickup": "bag", "stairs": "steps"}
const ASK_MS := 100

var kind := "none"
var cell := Vector2i(-1, -1)   # of what it would act on
var clock := Callable()

var _bridge: Object = null
var _held := false
var _asked := -ASK_MS


func setup(bridge: Object) -> void:
	_bridge = bridge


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
	draw_glass(_held)
	draw_ring(at, radius * 0.86, Color(RIM, 0.35), 0.12 * mm)
	Glyphs.draw(self, GLYPHS[kind], at, radius * 0.60, 0.45 if kind == "none" else 1.0)
