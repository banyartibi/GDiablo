extends "res://scripts/ui/touch/touch_dialog.gd"

## A speech, a book: the engine's lines, scrolled by the finger; a tap goes on. In place of the PC's qtext_panel.gd.

signal dismiss_requested

const List = preload("res://scripts/ui/touch/touch_list.gd")

const WIDE := 92.0                 # mm
const PAD := 2.0
const LINE_MM := 3.8
const FOOT := 4.0

var title := ""
var list := List.new()


func _init() -> void:
	super()
	list.plain = true
	list.centred = true
	list.row_mm = LINE_MM
	list.text_mm = 2.3
	list.tapped.connect(func(_i): dismiss_requested.emit())
	add_child(list)
	leave_requested.connect(dismiss_requested.emit)


func apply(p_title: String, lines: Array) -> void:
	var rows := lines.map(func(l): return {"text": str(l)})
	list.set_rows(rows, p_title != title or rows != list.rows)
	title = p_title
	if area.has_area():
		_arrange()
	queue_redraw()


# Beside the text it goes on as well.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		dismiss_requested.emit()


func _arrange() -> void:
	var above := TITLE + 1.5
	box = _middle(WIDE, PAD * 2.0 + above + list.rows.size() * LINE_MM + FOOT)
	list.put(box.grow_individual(-PAD * mm, -(PAD + above) * mm, -PAD * mm, -(PAD + FOOT) * mm), mm)


func _draw() -> void:
	super()
	var middle := box.get_center().x
	write(title, Vector2(middle, box.position.y + (PAD + TITLE / 2.0) * mm), HEAD, UiTheme.GOLD_ACTIVE, box.size.x - 3.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
	write("Tap to go on", Vector2(middle, box.end.y - 2.6 * mm), 1.8, DIM, 0.0, HORIZONTAL_ALIGNMENT_CENTER)
