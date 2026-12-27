extends "res://scripts/ui/touch/touch_pane.gd"

## The common ground of what the engine asks or tells: a frame in the middle of the glass, a cross at the full screens' place.
## modal_root.gd shows them in place of the PC's panels and sends what they answer.

signal leave_requested             # the cross: what Esc does

const Button_ = preload("res://scripts/ui/touch/touch_button.gd")

const GLASS := Color(0.015, 0.015, 0.02, 0.45)
const PANEL := Color(0.035, 0.035, 0.042, 0.95)
const DIM := Color("9a8f78")
const TITLE := 4.2                 # mm for a line of the title

var bridge: Object = null
var area := Rect2()                # what the thumbs and the glass leave
var box := Rect2()                 # the frame
var close := Button_.new()


func _init() -> void:
	super()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	close.glyph = "cross"
	close.round_one = true
	close.pressed.connect(leave_requested.emit)
	add_child(close)


func set_bridge(p_bridge: Object) -> void:
	bridge = p_bridge


## `layout`: TouchLayout.sheet() without tabs.
func place(layout: Dictionary) -> void:
	mm = layout["mm"]
	area = layout["left"].merge(layout["right"])
	var r: float = layout["close"]["r"]
	close.put(Rect2(layout["close"]["at"] - Vector2.ONE * r, Vector2.ONE * r * 2.0), mm)
	_arrange()
	queue_redraw()


## Sets `box` and the children's places.
func _arrange() -> void:
	pass


## A box in the middle, `wide` x `high` mm or what there is of it beside the cross.
func _middle(wide: float, high: float) -> Rect2:
	var s := Vector2(minf(wide * mm, area.size.x - (close.size.x + mm) * 2.0), minf(high * mm, area.size.y))
	return Rect2(area.get_center() - s / 2.0, s)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GLASS)
	frame(box, false, PANEL)
