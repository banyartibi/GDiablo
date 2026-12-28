extends "res://scripts/ui/touch/touch_dialog.gd"

## A question of the menus with Yes and No, or a few lines with one button.

const WIDE := 80.0                 # mm
const PAD := 2.5
const LINE_MM := 3.6
const BUTTON := 9.0

var title := ""
var lines: Array = []
var yes := Button_.new()
var no := Button_.new()

var _on_yes := Callable()
var _on_no := Callable()


func _init() -> void:
	super()
	for b in [no, yes]:
		add_child(b)
	no.pressed.connect(_say_no)
	yes.pressed.connect(_say_yes)
	leave_requested.connect(hide)


## `text`: its lines. Without `no_text` there is only one button. With `on_no` both do something, and only the X does nothing.
func ask(p_title: String, text: String, yes_text: String, no_text := "", on_yes := Callable(), on_no := Callable()) -> void:
	title = p_title
	lines = Array(text.split("\n"))
	yes.text = yes_text
	no.text = no_text
	no.visible = no_text != ""
	_on_yes = on_yes
	_on_no = on_no
	if area.has_area():
		_arrange()
	visible = true
	queue_redraw()


func _say_yes() -> void:
	hide()
	if _on_yes.is_valid():
		_on_yes.call()


func _say_no() -> void:
	hide()
	if _on_no.is_valid():
		_on_no.call()


# No is on the right, where the menus have Play: a second tap in the same place harms nobody.
func _arrange() -> void:
	box = _middle(WIDE, PAD * 3.0 + TITLE + lines.size() * LINE_MM + BUTTON)
	var room := Rect2(box.position.x + PAD * mm, box.end.y - (PAD + BUTTON) * mm, box.size.x - PAD * 2.0 * mm, BUTTON * mm)
	var half := (room.size.x - PAD * mm) / 2.0
	yes.put(Rect2(room.position, Vector2(half, room.size.y)) if no.visible else room, mm)
	no.put(Rect2(room.position + Vector2(half + PAD * mm, 0), Vector2(half, room.size.y)), mm)


func _draw() -> void:
	super()
	var middle := box.get_center().x
	write(title, Vector2(middle, box.position.y + (PAD + TITLE / 2.0) * mm), HEAD, UiTheme.GOLD_ACTIVE, box.size.x - 3.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
	for i in lines.size():
		write(lines[i], Vector2(middle, box.position.y + (PAD * 1.4 + TITLE + (i + 0.5) * LINE_MM) * mm), 2.2, UiTheme.TEXT, box.size.x - 3.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
