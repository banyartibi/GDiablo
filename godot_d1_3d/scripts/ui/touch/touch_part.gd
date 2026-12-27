extends "res://scripts/ui/touch/touch_pane.gd"

## One part of the touch HUD: a circle on the glass that one finger at a time can hold. TouchFingers gives it the finger;
## it draws itself in screen coordinates and only when something changed.

const GLASS_IN := Color(0.03, 0.03, 0.04, 0.42)
const GLASS_OUT := Color(0.10, 0.09, 0.08, 0.62)
const HELD_IN := Color(0.42, 0.31, 0.14, 0.60)
const HELD_OUT := Color(0.24, 0.17, 0.08, 0.72)
const RIM := Color(0.839, 0.667, 0.376, 0.70)
const DISC_PX := 128

var at := Vector2.ZERO
var radius := 0.0
var reach := 1.1           # a finger just beside it still means it
var shares := false        # a second finger on it goes on to the next part, instead of doing nothing

static var _discs := {}


func _init() -> void:
	super()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The place from TouchLayout.make().
func put(circle: Dictionary, px_mm: float) -> void:
	at = circle["at"]
	radius = circle["r"]
	mm = px_mm
	queue_redraw()


func hit(p: Vector2) -> bool:
	return p.distance_to(at) <= radius * reach


func press(_p: Vector2) -> void:
	pass


func drag(_p: Vector2) -> void:
	pass


func release(_p: Vector2) -> void:
	pass


## The finger is taken away (a panel, a menu, death): let go of everything, do nothing.
func cancel() -> void:
	pass


## Once a frame while it is shown.
func tick() -> void:
	pass


# --- drawing ---------------------------------------------------------------------------------------------------------

## A round picture running from one colour in the middle to another at the edge.
static func disc(inner: Color, outer: Color) -> Texture2D:
	var key := [inner, outer]
	if not _discs.has(key):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.72, 0.975, 1.0])
		g.colors = PackedColorArray([inner, inner.lerp(outer, 0.5), outer, Color(outer, 0.0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = DISC_PX
		t.height = DISC_PX
		_discs[key] = t
	return _discs[key]


func draw_disc(centre: Vector2, r: float, inner: Color, outer: Color) -> void:
	draw_texture_rect(disc(inner, outer), Rect2(centre - Vector2.ONE * r, Vector2.ONE * r * 2.0), false)


func draw_ring(centre: Vector2, r: float, color: Color, width: float) -> void:
	draw_arc(centre, r, 0.0, TAU, 72, color, width, true)


## A small number on its own dark ground, for a count or a price on a button's edge.
func draw_badge(text: String, centre: Vector2, color: Color) -> void:
	var half := Vector2(0.75 + 0.62 * text.length(), 1.25) * mm
	draw_circle(centre - Vector2(half.x - half.y, 0), half.y, Color(0.03, 0.03, 0.04, 0.85))
	draw_circle(centre + Vector2(half.x - half.y, 0), half.y, Color(0.03, 0.03, 0.04, 0.85))
	draw_rect(Rect2(centre - Vector2(half.x - half.y, half.y), Vector2(half.x - half.y, half.y) * 2.0), Color(0.03, 0.03, 0.04, 0.85))
	draw_text(text, centre, 1.9, color)


func draw_round_picture(tex: Texture2D, centre: Vector2, r: float, tint: Color) -> void:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 40:
		var way := Vector2.from_angle(TAU / 40.0 * i)
		points.append(centre + way * r)
		uvs.append(Vector2(0.5, 0.5) + way * 0.42)      # the square frame of our pictures stays outside
	draw_colored_polygon(points, tint, uvs, tex)


## The dark glass with a thin gold rim that every round control is made of.
func draw_glass(held: bool) -> void:
	draw_disc(at, radius, HELD_IN if held else GLASS_IN, HELD_OUT if held else GLASS_OUT)
	draw_ring(at, radius - 0.1 * mm, UiTheme.GOLD_ACTIVE if held else RIM, 0.22 * mm)
