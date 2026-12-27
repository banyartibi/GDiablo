extends Node2D

## Where a dragged skill would go: a ring on the floor, in the view's 2D world, so it lies under both looks' heroes and
## monsters at the same place. Own drawing (Rule #12).

const GLOW := Color(1.0, 0.72, 0.30)

var cell := Vector2i.ZERO

var _from := Vector2.ZERO    # the hero's feet, from here


static func feet(c: Vector2) -> Vector2:
	return Vector2((c.x - c.y) * 32.0, (c.x + c.y) * 16.0 + 16.0)


func _init() -> void:
	visible = false
	z_index = 12               # over what stands there, under the labels
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED   # seen in the dark too
	material = m


func show_at(p_cell: Vector2i, hero: Vector2) -> void:
	cell = p_cell
	position = feet(Vector2(cell))
	_from = feet(hero) - position
	visible = true
	queue_redraw()


func _draw() -> void:
	var way := -_from
	if way.length() > 40.0:
		var side := way.normalized().orthogonal() * 2.2
		var tip := Vector2(1, 0.5) * _from.normalized() * 24.0
		var start := _from + way.normalized() * 22.0
		draw_polygon(PackedVector2Array([start - side, start + side, tip + side, tip - side]),
				PackedColorArray([Color(GLOW, 0.0), Color(GLOW, 0.0), Color(GLOW, 0.55), Color(GLOW, 0.55)]))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, 27.0, Color(GLOW, 0.16))
	draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 48, Color(0, 0, 0, 0.45), 6.0, true)
	draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 48, Color(GLOW, 0.95), 2.6, true)
	for i in 4:
		var turn := TAU / 4.0 * i
		draw_arc(Vector2.ZERO, 19.0, turn - 0.35, turn + 0.35, 10, Color(GLOW, 0.75), 2.2, true)
	draw_circle(Vector2.ZERO, 3.2, Color(GLOW, 0.95))
