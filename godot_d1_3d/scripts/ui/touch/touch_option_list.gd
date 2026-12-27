extends "res://scripts/ui/touch/touch_list.gd"

## A list whose rows have a control: {"kind": "switch", "slider" or "choice", "value"} and for a slider "min", "max", "label"
## (its value in words). Along a slider the finger moves it, up and down it scrolls the list. "off" rows show a "note".

signal slid(index: int, value: int)
signal let_go(index: int)

const SWITCH := Vector2(14.0, 7.0)     # mm
const KNOB := 7.0
const LABEL := 17.0                    # room for a slider's value
const TRACK_FROM := 0.4                # of the row's width
const ON := Color("7d6027")
const OFF := Color("24222a")
const KNOB_ON := Color("f0dcaa")
const KNOB_OFF := Color("8b8578")
const GRIP := Color("c9a45c")

const Glyphs = preload("res://scripts/ui/touch/touch_glyphs.gd")

var _slider := -1
var _sliding := false


func _init() -> void:
	super()
	row_mm = 9.0
	text_mm = 2.6
	right_mm = 2.3
	visibility_changed.connect(func(): _slider = -1; _sliding = false)


## The way of a slider's knob, on the screen.
func track(i: int) -> Rect2:
	var row := row_rect(i)
	var from := row.size.x * TRACK_FROM + KNOB / 2.0 * mm
	return Rect2(row.position.x + from, row.position.y, row.size.x - from - (LABEL + KNOB / 2.0 + 1.0) * mm, row.size.y)


## Its middle, on the screen.
func knob(i: int) -> Vector2:
	var way := track(i)
	return Vector2(way.position.x + way.size.x * inverse_lerp(rows[i]["min"], rows[i]["max"], rows[i]["value"]), way.get_center().y)


func _is_choice(i: int) -> bool:
	return super(i) and str(rows[i].get("kind", "")) != "slider"


func _slide_to(x: float) -> void:
	var way := track(_slider)
	var value := roundi(lerpf(rows[_slider]["min"], rows[_slider]["max"], clampf((x + get_global_rect().position.x - way.position.x) / way.size.x, 0.0, 1.0)))
	if value != int(rows[_slider]["value"]):
		slid.emit(_slider, value)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _slider >= 0:
		var way: Vector2 = event.position - _down_at
		if not _sliding and way.length() > PULL * mm:
			if absf(way.x) >= absf(way.y):
				_sliding = true
			else:
				_slider = -1
		if _sliding:
			accept_event()
			_slide_to(event.position.x)
		if _slider >= 0:
			return
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _slider >= 0:
		accept_event()
		_slide_to(event.position.x)          # where it was let go, or a tap on the way
		let_go.emit(_slider)
		_slider = -1
		_sliding = false
		_down = -1
		queue_redraw()
		return
	super(event)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not _pulling and _down >= 0:
		var row: Dictionary = rows[_down]
		if str(row.get("kind", "")) == "slider" and not bool(row.get("off", false)):
			if track(_down).grow_individual(KNOB / 2.0 * mm, 0, KNOB / 2.0 * mm, 0).has_point(event.position + get_global_rect().position):
				_slider = _down


func _draw_row(row: Dictionary, box: Rect2, lit: bool, held: bool) -> void:
	if not row.has("kind"):
		super(row, box, lit, held)
		return
	var kind := str(row["kind"])
	var off := bool(row.get("off", false))
	frame(box.grow_individual(0, 0, -1.0 * mm, 0), held, HELD_FILL if held else FILL)
	var left := box.position.x + 1.5 * mm
	var right := box.end.x - 2.5 * mm
	var middle := box.get_center().y
	var room := right - left
	if off:
		write(str(row.get("note", "")), Vector2(right, middle), right_mm, DIM, room * 0.5, HORIZONTAL_ALIGNMENT_RIGHT)
		room *= 0.48
	elif kind == "switch":
		_draw_switch(Vector2(right - SWITCH.x / 2.0 * mm, middle), bool(row["value"]))
		room -= (SWITCH.x + 2.0) * mm
	elif kind == "slider":
		_draw_slider(rows.find(row), str(row["label"]), right)
		room = box.size.x * TRACK_FROM - 2.5 * mm
	else:
		Glyphs.draw(self, "right", Vector2(right - 1.0 * mm, middle), 1.5 * mm, 0.8)
		write(str(row["value"]), Vector2(right - 4.0 * mm, middle), right_mm, UiTheme.COUNT_TEXT, room * 0.55, HORIZONTAL_ALIGNMENT_RIGHT)
		room *= 0.38
	write(str(row["text"]), Vector2(left, middle), text_mm, UiTheme.TEXT.lerp(DIM, 0.6) if off else UiTheme.TEXT, room)


func _draw_switch(at: Vector2, on: bool) -> void:
	var all := Rect2(at - SWITCH / 2.0 * mm, SWITCH * mm)
	var style := StyleBoxFlat.new()
	style.bg_color = ON if on else OFF
	style.border_color = UiTheme.GOLD_ACTIVE if on else UiTheme.GOLD.darkened(0.3)
	style.set_border_width_all(maxi(roundi(0.14 * mm), 1))
	style.set_corner_radius_all(roundi(SWITCH.y / 2.0 * mm))
	draw_style_box(style, all)
	var r := SWITCH.y / 2.0 * mm
	draw_circle(Vector2(all.end.x - r if on else all.position.x + r, at.y), r - 0.7 * mm, KNOB_ON if on else KNOB_OFF, true, -1.0, true)


func _draw_slider(i: int, label: String, right: float) -> void:
	var here := get_global_rect().position
	var way := track(i)
	var from := Vector2(way.position.x, way.get_center().y) - here
	var at := knob(i) - here
	draw_line(from, Vector2(way.end.x - here.x, from.y), OFF.lightened(0.12), 1.4 * mm, true)
	draw_line(from, at, UiTheme.GOLD_ACTIVE, 1.4 * mm, true)
	draw_circle(at, KNOB / 2.0 * mm, KNOB_ON if _sliding and i == _slider else GRIP, true, -1.0, true)
	write(label, Vector2(right, at.y), right_mm, UiTheme.COUNT_TEXT, (LABEL - 2.0) * mm, HORIZONTAL_ALIGNMENT_RIGHT)
