extends "res://scripts/ui/touch/touch_dialog.gd"

## How much gold: a slider, one by one with minus and plus. For a split of a pile and for gold out of the stash. In place
## of the PC's gold_dialog_panel.gd.

signal confirm_requested
signal cancel_requested

const Card = preload("res://scripts/ui/touch/touch_item_card.gd")

const WIDE := 84.0                 # mm
const HIGH := 38.0
const PAD := 2.5
const BUTTON := 9.0
const KNOB := 2.2                  # its radius
const WITHDRAW := 2                # the engine's kind

var value := 1

var _kind := 0
var _max := 1
var _fresh := true                 # the next amount is a new question
var _sliding := false
var _less := Button_.new()
var _more := Button_.new()
var _yes := Button_.new()
var _drop := Button_.new()


func _init() -> void:
	super()
	_less.glyph = "minus"
	_more.glyph = "plus"
	_drop.text = "Drop"
	_less.pressed.connect(func(): _set_value(value - 1))
	_more.pressed.connect(func(): _set_value(value + 1))
	_yes.pressed.connect(_confirm.bind(false))
	_drop.pressed.connect(_confirm.bind(true))
	for b: Button_ in [_less, _more, _yes, _drop]:
		add_child(b)
	leave_requested.connect(cancel_requested.emit)
	visibility_changed.connect(func(): _sliding = false; _fresh = _fresh or not visible)


func apply(info: Dictionary) -> void:
	if _fresh or int(info.get("max", 1)) != _max or int(info.get("kind", 1)) != _kind:
		_fresh = false
		_kind = int(info.get("kind", 1))
		_max = maxi(int(info.get("max", 1)), 1)
		_set_value(_max if _kind == WITHDRAW else _max / 2)
	_yes.text = "Take out" if _kind == WITHDRAW else "Split"
	_drop.visible = _kind != WITHDRAW
	if area.has_area():
		_arrange()


func current_text() -> String:
	return str(value)


func append_digit(d: int) -> void:
	_set_value(value * 10 + d)


func backspace() -> void:
	_set_value(value / 10)


func _set_value(v: int) -> void:
	value = clampi(v, 1, _max)
	queue_redraw()


# The engine takes the amount onto the hand; from there it goes at once into the bag or on the floor.
func _confirm(on_floor: bool) -> void:
	confirm_requested.emit()
	if _kind != WITHDRAW:
		bridge.stow_held_item(on_floor)


## Where a finger moves the slider.
func rail() -> Rect2:
	return Rect2(_less.position.x + _less.size.x + (KNOB + 1.0) * mm, _less.position.y, _more.position.x - _less.position.x - _less.size.x - (KNOB + 1.0) * 2.0 * mm, _less.size.y)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_sliding = event.pressed and rail().grow_individual((KNOB + 0.5) * mm, 0, (KNOB + 0.5) * mm, 0).has_point(event.position)
	if _sliding and event is InputEventMouse:
		var part := clampf((event.position.x - rail().position.x) / rail().size.x, 0.0, 1.0)
		var step := 1
		while _max / step > 300:                                            # round sums on a long rail
			step *= 10 if step == 1 or step == 100 else 5
		_set_value(_max if part >= 1.0 else roundi(part * _max / step) * step)


func _arrange() -> void:
	box = _middle(WIDE, HIGH)
	var inside := box.grow(-PAD * mm)
	var side := Vector2.ONE * BUTTON * mm
	var y := inside.end.y - (BUTTON * 2.0 + 2.0) * mm
	_less.put(Rect2(Vector2(inside.position.x, y), side), mm)
	_more.put(Rect2(Vector2(inside.end.x - side.x, y), side), mm)
	var wide := (inside.size.x - 2.0 * mm) / 2.0
	_yes.put(Rect2(inside.position.x if _drop.visible else inside.get_center().x - wide / 2.0, inside.end.y - side.y, wide, side.y), mm)
	_drop.put(Rect2(inside.end.x - wide, inside.end.y - side.y, wide, side.y), mm)
	queue_redraw()


func _draw() -> void:
	super()
	var middle := box.get_center().x
	write(tr("How much of %s gold?") % Card.number(_max), Vector2(middle, box.position.y + 4.2 * mm), TEXT, DIM, box.size.x - 4.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
	write(Card.number(value), Vector2(middle, box.position.y + 9.8 * mm), 4.2, UiTheme.GOLD_ACTIVE, box.size.x - 4.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
	var r := rail()
	var y := r.get_center().y
	var at := r.position.x + r.size.x * (float(value) / _max if _max > 1 else 1.0)
	draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(UiTheme.GOLD, 0.4), 0.7 * mm)
	draw_line(Vector2(r.position.x, y), Vector2(at, y), UiTheme.GOLD, 0.7 * mm)
	draw_circle(Vector2(at, y), KNOB * mm, UiTheme.GOLD_ACTIVE, true, -1.0, true)
	draw_circle(Vector2(at, y), (KNOB - 0.6) * mm, Color(0.24, 0.17, 0.08), true, -1.0, true)
