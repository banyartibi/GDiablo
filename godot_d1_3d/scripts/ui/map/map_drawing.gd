extends Control

## The map (plan item 147), the small one and the big one: sharp lines of any size, drawn here from what the engine knows of the
## level. It stands still under the hero's mark: the level is drawn once, when he sees something new, and only moved while he
## walks.

const Shape = preload("res://scripts/ui/map/map_shape.gd")
const WayWords = preload("res://scripts/ui/way_words.gd")
const Marks = preload("res://scripts/ui/map/map_marks.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const DARK := Color(0.03, 0.022, 0.018)
const GROUND := Color(0.47, 0.37, 0.25)
const WATER := Color(0.15, 0.29, 0.40)
const WALL := Color(0.93, 0.83, 0.62)
const WALL_TOLD := Color(0.62, 0.66, 0.72)
const DOOR := Color(0.98, 0.62, 0.20)
const HERO := Color(1.0, 0.97, 0.88)
const OTHERS: Array[Color] = [Color(0.45, 0.80, 1.0), Color(0.55, 0.95, 0.55), Color(1.0, 0.70, 0.45), Color(0.90, 0.60, 1.0)]
const ITEM := Color(0.45, 0.68, 1.0)
## interface_mode: the ways that lead up or back.
const UP := [1, 2, 6, 7]
const CLOSE := 2.0               # places: he stands at the stairs, and their name would lie over him
const LIFT := 0.30               # how high a wall stands, of half a place's width

var half := 24.0:                # px: half the width of a place
	set(v):
		if v != half:
			half = v
			_level.queue_redraw()
var middle := Vector2.ZERO       # the place in the middle of this control
var ground_alpha := 0.42         # see strength()
var names := false               # the stairs say where they lead
var letter := 15                 # px; lines and marks are never thinner or smaller than what goes with it
var shapes_made := 0             # for the suite

var _level := Node2D.new()
var _marks := Node2D.new()
var _shape: Shape = null
var _seen := {}                  # the level as last shown
var _ways := []
var _others := []                # levers, a closed gate and the like (map_marks.gd)
var _players := []
var _items := PackedVector2Array()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	add_child(_level)
	add_child(_marks)
	_level.draw.connect(_draw_level)
	_marks.draw.connect(_draw_marks)


## How strong the floor is, and the lines on it (map_look.gd).
func strength(ground: float, lines: float) -> void:
	ground_alpha = ground / lines
	_level.modulate.a = lines
	_level.queue_redraw()


## Where the hero is, in a get_map_state().
static func own_place(state: Dictionary) -> Vector2:
	for p: Dictionary in state["players"]:
		if p["own"]:
			return p["at"]
	return state["middle"]


## From the bridge's get_map_level().
func show_level(level: Dictionary) -> void:
	if level == _seen:
		return
	_seen = level
	_shape = Shape.new(level["cells"], level.get("kind", 1))
	_ways = Shape.gather(level["ways"])
	_others = level.get("marks", [])
	shapes_made += 1
	_level.queue_redraw()


## From its get_map_state(). `follow`: the place in the middle, the hero's or where the player has moved the big map.
func show_state(state: Dictionary, follow: Vector2) -> void:
	middle = follow
	_players = state["players"]
	_items = state["items"]
	_level.position = on_screen(Vector2.ZERO)
	_marks.position = _level.position
	_marks.queue_redraw()


## A place in px from this control's corner.
func on_screen(place: Vector2) -> Vector2:
	return size / 2.0 + _px(place - middle)


func _px(place: Vector2) -> Vector2:
	return Vector2(place.x - place.y, (place.x + place.y) / 2.0) * half


## Where somebody looks, on the screen. `dir`: the engine's Direction, from the south round by the west.
static func way(dir: int) -> Vector2:
	var there: Vector2 = [Vector2(0, 1), Vector2(-1, 0.5), Vector2(-1, 0), Vector2(-1, -0.5), Vector2(0, -1), Vector2(1, -0.5), Vector2(1, 0), Vector2(1, 0.5)][posmod(dir, 8)]
	return there.normalized()


# --- the level -------------------------------------------------------------------------------------------------------

func _draw_level() -> void:
	if _shape == null:
		return
	var seen := func(at: Vector2i) -> float: return 1.0 if _shape.ends_well(at) else 0.0
	_draw_ground(_shape.ground + _shape.water + _shape.bridges, Color(GROUND, ground_alpha), seen)
	# the banks are soft: water is less at a corner where land meets it
	_draw_ground(_shape.water, Color(WATER, minf(ground_alpha * 1.9, 0.95)), _shape.wet)
	var thin := maxf(half * 0.075, letter * 0.09)
	var up := Vector2(0, -half * LIFT)
	var all := [[_shape.told, WALL_TOLD, 0.55], [_shape.walls, WALL, 1.0]]
	# their feet in the dark first, so that they stand out from any floor
	for kind: Array in all:
		for w: Array in kind[0]:
			_level.draw_line(_px(w[0]), _px(w[1]), Color(DARK, 0.75 * kind[2]), thin * 2.6, true)
	for kind: Array in all:
		var colour: Color = kind[1]
		var strong: float = kind[2]
		var foot := Color(colour, 0.10 * strong)
		var top := Color(colour, 0.42 * strong)
		for w: Array in _back_to_front(kind[0]):
			var a := _px(w[0])
			var b := _px(w[1])
			_level.draw_polygon(PackedVector2Array([a, b, b + up, a + up]), PackedColorArray([foot, foot, top, top]))
			_line(a + up, b + up, Color(colour, strong), thin)
	for g: Array in _shape.grates:
		_level.draw_dashed_line(_px(g[0]) + up, _px(g[1]) + up, Color(WALL, 0.8), thin, thin * 2.0, true, true)
	for c: Vector2 in _shape.columns:
		_column(_px(c), up, thin)
	for d: Array in _shape.doors:
		_door(_px(d[0]), _px(d[1]), up, thin)


static func _back_to_front(lines: Array) -> Array:
	var out := lines.duplicate()
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x + a[0].y < b[0].x + b[0].y)
	return out


func _line(a: Vector2, b: Vector2, colour: Color, wide: float) -> void:
	_level.draw_line(a, b, colour, wide, true)
	for end: Vector2 in [a, b]:
		_level.draw_circle(end, wide * 0.5, colour, true, -1.0, true)


func _column(at: Vector2, up: Vector2, thin: float) -> void:
	var r := maxf(half * 0.11, 1.6)
	var foot := PackedVector2Array([at + Vector2(-r, 0), at + Vector2(0, r * 0.5), at + Vector2(r, 0), at + Vector2(r, 0) + up, at + Vector2(0, -r * 0.5) + up, at + Vector2(-r, 0) + up])
	_level.draw_colored_polygon(foot, Color(WALL, 0.45))
	_level.draw_colored_polygon(PackedVector2Array([at + Vector2(-r, 0) + up, at + Vector2(0, r * 0.5) + up, at + Vector2(r, 0) + up, at + Vector2(0, -r * 0.5) + up]), WALL)
	_level.draw_line(at + Vector2(-r, 0), at + Vector2(0, r * 0.5), Color(DARK, 0.6), thin * 0.6, true)
	_level.draw_line(at + Vector2(0, r * 0.5), at + Vector2(r, 0), Color(DARK, 0.6), thin * 0.6, true)


func _door(a: Vector2, b: Vector2, up: Vector2, thin: float) -> void:
	_level.draw_colored_polygon(PackedVector2Array([a, b, b + up, a + up]), Color(DOOR, 0.62))
	_line(a + up, b + up, DOOR, thin * 1.2)
	_level.draw_line(a, b, Color(DARK, 0.7), thin, true)


## The floor in one piece. `strong`: how much of the colour a corner has, so that it can fade within a place.
func _draw_ground(places: Array[Vector2i], colour: Color, strong: Callable) -> void:
	if places.is_empty():
		return
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	var order := PackedInt32Array()
	for p in places:
		var first := points.size()
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var at := p + corner
			points.append(_px(at))
			colours.append(Color(colour, colour.a * strong.call(at)))
		order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	RenderingServer.canvas_item_add_triangle_array(_level.get_canvas_item(), order, points, colours)


# --- what stands on it -----------------------------------------------------------------------------------------------

func _draw_marks() -> void:
	for m: Dictionary in _others:
		Marks.draw(_marks, m["kind"], _px(m["at"]), _plate())
		_name(m["at"], Marks.of(m["kind"]))
	for w: Dictionary in _ways:
		_draw_way(w)
	for i in _items:
		var at := _px(i)
		var r := maxf(half * 0.16, 2.5)
		_marks.draw_colored_polygon(PackedVector2Array([at + Vector2(-r, 0), at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r)]), ITEM)
	for p: Dictionary in _players:
		if not p["own"]:
			_draw_player(p, OTHERS[p["id"] % OTHERS.size()])
	for p: Dictionary in _players:
		if p["own"]:
			_draw_player(p, HERO)


func _draw_player(p: Dictionary, colour: Color) -> void:
	var at := _px(p["at"])
	var on := way(p["dir"])
	var aside := on.orthogonal()
	var far := clampf(half * 0.62, letter * 0.6, letter * 1.5)
	var arrow := func(k: float) -> PackedVector2Array:
		return PackedVector2Array([at + on * far * k, at - on * far * 0.62 * k + aside * far * 0.58 * k, at - on * far * 0.28 * k, at - on * far * 0.62 * k - aside * far * 0.58 * k])
	_marks.draw_circle(at, far * 1.25, Color(DARK, 0.35), true, -1.0, true)
	_smooth(arrow.call(1.28), Color(DARK, 0.95))
	_smooth(arrow.call(0.92), colour)


## A filled shape without stairs at its edges.
func _smooth(points: PackedVector2Array, colour: Color) -> void:
	_marks.draw_colored_polygon(points, colour)
	points.append(points[0])
	_marks.draw_polyline(points, colour, 1.0, true)


## The radius of a sign's plate, in px.
func _plate() -> float:
	return clampf(half * 0.46, letter * 0.55, letter * 1.15)


## The stairs: a round plate with an arrow, down or up.
func _draw_way(w: Dictionary) -> void:
	var at := _px(w["at"])
	var r := _plate()
	var down := -1.0 if int(w["msg"]) in UP else 1.0
	_marks.draw_circle(at, r + 1.5, Color(DARK, 0.9), true, -1.0, true)
	_marks.draw_circle(at, r, Color(0.20, 0.13, 0.07), true, -1.0, true)
	_marks.draw_arc(at, r, 0.0, TAU, 32, UiTheme.GOLD_ACTIVE, maxf(r * 0.16, 1.2), true)
	for step: float in [-0.22, 0.28]:
		var tip := at + Vector2(0, (step + 0.18) * r * down)
		var arm := Vector2(r * 0.42, -r * 0.36 * down)
		_marks.draw_polyline(PackedVector2Array([tip + Vector2(-arm.x, arm.y), tip, tip + arm]), UiTheme.GOLD_ACTIVE, maxf(r * 0.18, 1.3), true)
	_name(w["at"], WayWords.of(int(_seen.get("level", 0)), w))


## Under its sign, unless the hero stands there.
func _name(place: Vector2, text: String) -> void:
	if not names or text == "" or _players.any(func(p): return p["own"] and p["at"].distance_to(place) < CLOSE):
		return
	var font := UiTheme.font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letter).x
	var from := (_px(place) + Vector2(-wide / 2.0, _plate() + letter * 1.15)).round()
	_marks.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, maxi(letter / 3, 3), Color(DARK, 0.9))
	_marks.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, UiTheme.TEXT)
