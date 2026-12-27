extends "res://scripts/ui/touch/touch_pane.gd"

## A list of rows that the finger scrolls: quests, a townsman's words, his goods. A tap on a row is a tap only while the
## finger stays where it came down.

signal tapped(index: int)

const Tooltip = preload("res://scripts/ui/components/ui_item_tooltip.gd")

const ROW := 8.0           # mm
const PULL := 2.0
const BRAKE := 5.0         # how soon a thrown list stops, per second
const DIM := Color("9a8f78")
const RED := Color("e0705a")

## {"text"} and what else a row has: "right" (text at its right edge), "right_red", "picture", "colour", "heading" (no button), "off" (a choice that is none now), "dim".
var rows: Array = []
var chosen := -1:
	set(v):
		if v != chosen:
			chosen = v
			queue_redraw()
var row_mm := ROW
var plain := false         # rows without frames, for text: a tap is one wherever it lands
var text_mm := TEXT
var right_mm := TEXT
var centred := false
var scrolled := 0.0        # px

var _down := -1
var _down_at := Vector2.ZERO
var _last := Vector2.ZERO
var _pulling := false
var _speed := 0.0          # px a second


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	set_process(false)
	visibility_changed.connect(func(): _down = -1; _pulling = false; _speed = 0.0)


func put(rect: Rect2, px_mm: float) -> void:
	mm = px_mm
	position = rect.position
	size = rect.size
	_scroll_to(scrolled)
	queue_redraw()


## `top`: from the first row on, as a new list; else the place stays.
func set_rows(p_rows: Array, top := false) -> void:
	rows = p_rows
	_scroll_to(0.0 if top else scrolled)
	queue_redraw()


## Where a row is on the screen, seen or not.
func row_rect(i: int) -> Rect2:
	return Rect2(get_global_rect().position + Vector2(0, i * row_mm * mm - scrolled), Vector2(size.x, row_mm * mm))


func _scroll_to(to: float) -> void:
	scrolled = clampf(to, 0.0, maxf(rows.size() * row_mm * mm - size.y, 0.0))
	queue_redraw()


## Scrolls no further than it takes to see the row.
func show_row(i: int) -> void:
	var top := i * row_mm * mm
	_scroll_to(clampf(scrolled, top + row_mm * mm - size.y, top))


func _row_at(y: float) -> int:
	var i := floori((y + scrolled) / (row_mm * mm))
	return i if i >= 0 and i < rows.size() else -1


func _is_choice(i: int) -> bool:
	return not bool(rows[i].get("heading", false)) and not bool(rows[i].get("off", false))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			_down = _row_at(event.position.y)
			_down_at = event.position
			_last = event.position
			_pulling = absf(_speed) > 0.0      # a finger on a thrown list stops it, no more
			_speed = 0.0
			set_process(false)
			queue_redraw()
		else:
			var i := _down
			_down = -1
			queue_redraw()
			if _pulling:
				_pulling = false
				set_process(absf(_speed) > 0.0)
			elif Rect2(Vector2.ZERO, size).has_point(event.position) and (plain or (i >= 0 and _is_choice(i))):
				tapped.emit(i)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll_to(scrolled + (row_mm * mm if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -row_mm * mm))
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if not _pulling and event.position.distance_to(_down_at) > PULL * mm:
			_pulling = true
			_last = event.position
			queue_redraw()
		elif _pulling:
			_scroll_to(scrolled + _last.y - event.position.y)
			_speed = -event.velocity.y
			_last = event.position


func _process(delta: float) -> void:
	var before := scrolled
	_scroll_to(scrolled + _speed * delta)
	_speed *= exp(-BRAKE * delta)
	if scrolled == before or absf(_speed) < 4.0 * mm:
		_speed = 0.0
		set_process(false)


func _draw() -> void:
	var high := row_mm * mm
	for i in rows.size():
		var box := Rect2(0, i * high - scrolled, size.x, high)
		if box.end.y < 0.0 or box.position.y > size.y:
			continue
		_draw_row(rows[i], box.grow_individual(0, -0.35 * mm, 0, -0.35 * mm), i == chosen, i == _down and not _pulling and _is_choice(i))
	if rows.size() * high > size.y + 1.0:
		var bar := size.y * size.y / (rows.size() * high)
		draw_rect(Rect2(size.x - 0.5 * mm, scrolled / (rows.size() * high) * size.y, 0.4 * mm, bar), Color(UiTheme.GOLD, 0.8))


func _draw_row(row: Dictionary, box: Rect2, lit: bool, held: bool) -> void:
	var heading := bool(row.get("heading", false))
	var colour: Color = row.get("colour", UiTheme.GOLD_ACTIVE if heading else UiTheme.TEXT)
	if bool(row.get("dim", false)) or bool(row.get("off", false)):
		colour = colour.lerp(DIM, 0.6)
	if not heading and not plain:
		frame(box.grow_individual(0, 0, -1.0 * mm, 0), lit or held, HELD_FILL if held else (LIT_FILL if lit else FILL))
	var left := box.position.x + (0.0 if plain else 1.5 * mm)
	var right := box.end.x - 2.5 * mm
	var y := box.get_center().y
	if row.has("picture"):
		draw_fitted(row["picture"], Rect2(left - 0.7 * mm, box.position.y + 0.4 * mm, box.size.y, box.size.y - 0.8 * mm))
		left += box.size.y + 0.5 * mm
	if row.has("right"):
		var text := str(row["right"])
		var px := text_px(text, right_mm)
		write(text, Vector2(right, y), right_mm, RED if bool(row.get("right_red", false)) else UiTheme.COUNT_TEXT, 0.0, HORIZONTAL_ALIGNMENT_RIGHT)
		right -= UiTheme.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 1.5 * mm
	if centred and not row.has("right"):
		write(str(row.get("text", "")), Vector2((left + right) / 2.0, y), text_mm, colour, right - left, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		write(str(row.get("text", "")), Vector2(left, y), text_mm, colour, right - left)
