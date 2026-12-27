extends "res://scripts/ui/touch/touch_part.gd"

## The joystick, bottom left: it feeds the engine's own gamepad play, so the hero walks as with a pad. Round it a ring,
## life on the left and mana on the right; what is left is counted from the top, away from the hand.

const Forwarder = preload("res://scripts/input/joypad_forwarder.gd")

const DEVICE := 90         # far above any real pad's number
const DEAD_ZONE := 0.2
const RING_GAP := 0.07     # between the two halves, radians
const KNOB_R := 0.40       # part of the stick's radius
const KNOB_WAY := 0.62

const RING_EMPTY := Color(0.02, 0.02, 0.025, 0.72)
const RING_LOCKED := Color(0.27, 0.22, 0.20, 0.95)
const RING_LOCKED_EDGE := Color(0.70, 0.10, 0.05, 1.0)

var ring_radius := 0.0     # its outer edge
var bare := false:         # only the ring: a real pad is in use
	set(on):
		if on != bare:
			bare = on
			queue_redraw()

var _bridge: Object = null
var _forwarder := Forwarder.new()
var _lean := Vector2.ZERO
var _held := false
var _life := Vector2i(0, 0)    # now, at most
var _mana := Vector2i(0, 0)
var _held_part := 0.0          # of his whole life, what a Warlock's demons lock (item 105)


func setup(bridge: Object) -> void:
	_bridge = bridge
	reach = 1.3
	_forwarder.on_joy_connection_changed(DEVICE, true, _bridge)


func hit(p: Vector2) -> bool:
	return not bare and super.hit(p)


func press(p: Vector2) -> void:
	_held = true
	_steer(p)


func drag(p: Vector2) -> void:
	_steer(p)


func release(_p: Vector2) -> void:
	cancel()


func cancel() -> void:
	_held = false
	_steer(at)
	_forwarder.release_held(_bridge)


func _steer(p: Vector2) -> void:
	_lean = ((p - at) / radius).limit_length(1.0) if radius > 0.0 else Vector2.ZERO
	if _lean.length() < DEAD_ZONE:
		_lean = Vector2.ZERO
	_send_axis(JOY_AXIS_LEFT_X, _lean.x)
	_send_axis(JOY_AXIS_LEFT_Y, _lean.y)
	queue_redraw()


func _send_axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = DEVICE
	e.axis = axis
	e.axis_value = value
	_forwarder.forward(e, _bridge, false)


# --- the ring --------------------------------------------------------------------------------------------------------

func set_vitals(hp: int, max_hp: int, mana: int, max_mana: int) -> void:
	_life = Vector2i(maxi(hp, 0), max_hp)
	_mana = Vector2i(maxi(mana, 0), max_mana)
	queue_redraw()


func set_held(part: float) -> void:
	_held_part = clampf(part, 0.0, 1.0)
	queue_redraw()


func life_text() -> String:
	return "%d / %d" % [_life.x, _life.y]


func mana_text() -> String:
	return "%d / %d" % [_mana.x, _mana.y]


## From and to, in the angles of draw_arc(): clockwise from the right.
func life_arc() -> Vector2:
	var top := -PI / 2.0 - RING_GAP
	return Vector2(top - (PI - 2.0 * RING_GAP) * _part(_life) * (1.0 - _held_part), top)


## The locked part, at the bottom, where his full life would end.
func held_arc() -> Vector2:
	var bottom := -PI / 2.0 - RING_GAP - (PI - 2.0 * RING_GAP)
	return Vector2(bottom, bottom + (PI - 2.0 * RING_GAP) * _held_part)


func mana_arc() -> Vector2:
	var top := -PI / 2.0 + RING_GAP
	return Vector2(top, top + (PI - 2.0 * RING_GAP) * _part(_mana))


static func _part(v: Vector2i) -> float:
	return clampf(float(v.x) / v.y, 0.0, 1.0) if v.y > 0 else 0.0


func _draw() -> void:
	if not bare:
		draw_disc(at, radius, GLASS_IN, GLASS_OUT)
	for i in 0 if bare else 8:
		var way := Vector2.from_angle(TAU / 8.0 * i)
		var tip := at + way * radius * 0.90
		var side := way.orthogonal() * radius * (0.055 if i % 2 == 0 else 0.035)
		var back := way * radius * (0.085 if i % 2 == 0 else 0.055)
		draw_colored_polygon(PackedVector2Array([tip, tip - back + side, tip - back - side]), Color(RIM, 0.55))

	var width := ring_radius - radius
	var middle := radius + width / 2.0
	var half := PI - 2.0 * RING_GAP
	draw_arc(at, middle, life_arc().y - half, life_arc().y, 48, RING_EMPTY, width * 0.86, true)
	draw_arc(at, middle, mana_arc().x, mana_arc().x + half, 48, RING_EMPTY, width * 0.86, true)
	if _held_part > 0.0:
		draw_arc(at, middle, held_arc().x, held_arc().y, 32, RING_LOCKED, width * 0.80, true)
		draw_arc(at, middle, held_arc().y - 0.02, held_arc().y + 0.01, 4, RING_LOCKED_EDGE, width * 0.86, true)
	_draw_liquid(life_arc(), middle, width, UiTheme.LIFE_BOTTOM, UiTheme.LIFE_TOP)
	_draw_liquid(mana_arc(), middle, width, UiTheme.MANA_BOTTOM, UiTheme.MANA_TOP)
	draw_ring(at, radius, RIM, 0.18 * mm)
	draw_ring(at, ring_radius, RIM, 0.22 * mm)

	if not bare:
		_draw_knob()
	var line := at.y - ring_radius - 1.6 * mm
	draw_text(life_text(), Vector2(at.x - ring_radius * 0.55, line), 1.9, UiTheme.LIFE_TOP.lerp(Color.WHITE, 0.55))
	draw_text(mana_text(), Vector2(at.x + ring_radius * 0.55, line), 1.9, UiTheme.MANA_TOP.lerp(Color.WHITE, 0.55))


func _draw_knob() -> void:
	draw_disc(at + _lean * radius * KNOB_WAY, radius * KNOB_R, Color(0.80, 0.63, 0.34, 0.95) if _held else Color(0.62, 0.48, 0.26, 0.85), Color(0.23, 0.16, 0.08, 0.95))
	draw_ring(at + _lean * radius * KNOB_WAY, radius * KNOB_R, UiTheme.GOLD_ACTIVE if _held else RIM, 0.18 * mm)


# A dark body with a lighter line inside, as light in a glass tube.
func _draw_liquid(arc: Vector2, r: float, width: float, dark: Color, light: Color) -> void:
	if arc.y - arc.x < 0.005:
		return
	draw_arc(at, r, arc.x, arc.y, 48, dark.lerp(light, 0.45), width * 0.80, true)
	draw_arc(at, r + width * 0.08, arc.x, arc.y, 48, light, width * 0.44, true)
	draw_arc(at, r + width * 0.18, arc.x, arc.y, 48, Color(light.lerp(Color.WHITE, 0.45), 0.65), width * 0.12, true)
