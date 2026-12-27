extends "res://scripts/ui/touch/touch_pane.gd"

## Places with items in them: the cells of bag, belt and stash, or the places on the hero's body. A tap on an item covers
## all its cells; past two millimetres the finger pulls it. What that means is the page's business.

signal tapped(index: int)                       # a place, or the top left cell of the item there
signal dragged(index: int, at: Vector2)         # at: on the screen
signal let_go(index: int, at: Vector2)

const IconProvider = preload("res://scripts/ui/icon_provider.gd")

const PULL := 2.0          # mm
const SLOP := 1.0          # mm beside a place still mean it
const FILLS := [Color(0.10, 0.10, 0.11, 0.9), Color(0.08, 0.12, 0.24, 0.9), Color(0.26, 0.20, 0.06, 0.9)]     # by quality: plain, magic, unique
const RED := Color(0.32, 0.05, 0.05, 0.9)
const FITS := Color(0.12, 0.42, 0.14, 0.9)
const FITS_NOT := Color(0.50, 0.08, 0.08, 0.9)

var bridge: Object = null
var rects: Array[Rect2] = []
var items := {}             # place (top left cell) -> item
var shades := {}            # place -> place of the item that fills it too (a two-handed weapon): drawn in grey, the finger means the item
var columns := 0            # 0: the body's places
var rows := 0
var cell := 0.0
var chosen := -1:
	set(v):
		if v != chosen:
			chosen = v
			queue_redraw()
var marks := {}:            # place -> fits
	set(v):
		if v != marks:
			marks = v
			queue_redraw()
var lifted := -1:           # the item the finger pulls: a shadow of it stays
	set(v):
		if v != lifted:
			lifted = v
			queue_redraw()

var _owner := {}            # cell -> place of the item over it
var _down := -1
var _down_at := Vector2.ZERO
var _pulling := false


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	visibility_changed.connect(_forget_finger)


func set_items(list: Array, p_columns: int, p_rows: int, cell_px: float) -> void:
	if p_columns != columns or p_rows != rows or cell_px != cell:
		columns = p_columns
		rows = p_rows
		cell = cell_px
		rects.clear()
		for i in columns * rows:
			rects.append(Rect2(Vector2(i % columns, i / columns) * cell, Vector2.ONE * cell))
		size = Vector2(columns, rows) * cell
	items.clear()
	_owner.clear()
	for it: Dictionary in list:
		var origin := int(it["cell_y"]) * columns + int(it["cell_x"])
		items[origin] = it
		for y in int(it["cell_h"]):
			for x in int(it["cell_w"]):
				_owner[origin + y * columns + x] = origin
	queue_redraw()


## The body: places of different sizes, items by the engine's number of the place.
func set_slots(places: Array[Rect2], by_slot: Dictionary, p_shades := {}) -> void:
	rects = places
	items = by_slot
	shades = p_shades
	_owner = shades.duplicate()
	for i in items:
		_owner[i] = i
	queue_redraw()


func owner_of(index: int) -> int:
	return _owner.get(index, -1)


func rect_of(index: int) -> Rect2:
	if columns > 0 and items.has(index):
		return Rect2(rects[index].position, Vector2(int(items[index]["cell_w"]), int(items[index]["cell_h"])) * cell)
	return rects[index]


## The place under a point of the screen, or -1.
func place_at(at: Vector2) -> int:
	var p := at - get_global_rect().position
	if columns > 0:
		var c := Vector2i((p / cell).floor())
		return c.y * columns + c.x if Rect2i(0, 0, columns, rows).has_point(c) else -1
	for i in rects.size():
		if rects[i].grow(SLOP * mm).has_point(p):
			return i
	return -1


## The top left cell for something of `cells` cells held by its middle at a point of the screen; pushed in from the edge. -1: not here.
func origin_for(at: Vector2, cells: Vector2i) -> int:
	if place_at(at) < 0:
		return -1
	if columns == 0:
		return place_at(at)
	var p := (at - get_global_rect().position) / cell - Vector2(cells) / 2.0
	var c := Vector2i(p.round()).clamp(Vector2i.ZERO, Vector2i(columns, rows) - cells)
	return c.y * columns + c.x


func is_red(index: int) -> bool:
	return items.has(index) and not bool(items[index].get("can_use", true))


func _forget_finger() -> void:
	_down = -1
	_pulling = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		var at: Vector2 = get_global_transform() * event.position
		if event.pressed:
			_down = place_at(at)
			_down_at = at
			_pulling = false
		elif _down >= 0:
			var it := owner_of(_down)
			var pulled := _pulling
			_forget_finger()
			if pulled:
				let_go.emit(it, at)
			else:
				tapped.emit(it if it >= 0 else place_at(at))
	elif event is InputEventMouseMotion and _down >= 0 and owner_of(_down) >= 0:
		var at: Vector2 = get_global_transform() * event.position
		_pulling = _pulling or at.distance_to(_down_at) > PULL * mm
		if _pulling:
			dragged.emit(owner_of(_down), at)


func _draw() -> void:
	for i in rects.size():
		var fill := FILL
		if marks.has(i):
			fill = FITS if marks[i] else FITS_NOT
		frame(rects[i].grow(-0.12 * mm), marks.has(i) and columns == 0, fill)
	for i: int in shades:
		draw_fitted(IconProvider.grey(IconProvider.item_icon(bridge, items[shades[i]])), rects[i].grow(-0.57 * mm), Color(1, 1, 1, 0.25) if shades[i] == lifted else Color.WHITE)
	for i: int in items:
		var it: Dictionary = items[i]
		var box := rect_of(i).grow(-0.12 * mm)
		var red := is_red(i)
		if not marks.has(i):
			frame(box, i == chosen, HELD_FILL if i == chosen else (RED if red else FILLS[clampi(int(it.get("quality", 0)), 0, 2)]))
		draw_fitted(IconProvider.item_icon(bridge, it), box.grow(-0.45 * mm), Color(1, 1, 1, 0.25) if i == lifted else (Color(1, 0.45, 0.45) if red else Color.WHITE))
