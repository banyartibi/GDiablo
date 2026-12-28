extends "res://scripts/ui/components/ui_stone_box.gd"
# The windows at the sides of the PC's picture: stone in a metal frame, the title on a plate in its middle, a close button,
# a carved line, and `content`, a VBox in a dark field (plan item 145). All of it is built once in _init(); subclasses add their
# children to `content`. The panel stops mouse events so clicks never reach the world behind it.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const UiScale = preload("res://scripts/ui/ui_scale.gd")
const StoneBox = preload("res://scripts/ui/components/ui_stone_box.gd")

const EDGE := 24.0               # from the window's edge to what is in it
const FIELD_ROOM := 10.0         # and from the field's

signal close_requested

var _title := ""

@export var title: String = "":
	set(value):
		_title = value
		if title_label != null:
			title_label.text = value
	get():
		return _title

var title_label: Label
var title_plate: Control
var close_button: Button
var content: VBoxContainer


## Two lines cut into the stone.
class Carve extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(0, 6)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var one := maxf(roundf(size.y / 6.0), 1.0)
		draw_rect(Rect2(-4.0 * one, 0, size.x + 8.0 * one, one), Color8(8, 7, 7))
		draw_rect(Rect2(-4.0 * one, one, size.x + 8.0 * one, maxf(floorf(one / 2.0), 1.0)), Color8(150, 141, 130))


func _init() -> void:
	super(WINDOW)
	keep_room(EDGE, 15.0, EDGE, 24.0)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.focus_mode = Control.FOCUS_NONE
	add_child(box)

	var row := Control.new()
	row.custom_minimum_size = Vector2(0, 27)
	row.focus_mode = Control.FOCUS_NONE
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(row)

	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(middle)
	title_plate = StoneBox.new(PLATE, 0.0)
	title_plate.keep_room(16.0, 1.0, 16.0, 0.0)
	title_plate.custom_minimum_size = Vector2(150, 27)
	title_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(title_plate)

	title_label = Label.new()
	title_label.text = _title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.add_theme_font_override("font", UiTheme.font())
	title_label.add_theme_font_size_override("font_size", 15)
	title_label.add_theme_constant_override("line_spacing", 0)
	title_label.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.focus_mode = Control.FOCUS_NONE
	title_plate.add_child(title_label)

	close_button = Button.new()
	close_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	close_button.offset_left = -24.0
	close_button.offset_right = 0.0
	close_button.offset_top = -12.0
	close_button.offset_bottom = 12.0
	close_button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.pressed.connect(_on_close_pressed)
	close_button.draw.connect(_draw_cross)
	row.add_child(close_button)
	_dress_close()

	box.add_child(Carve.new())

	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	content.focus_mode = Control.FOCUS_NONE
	if has_field():
		var field := StoneBox.new(FIELD, FIELD_ROOM)
		field.size_flags_vertical = Control.SIZE_EXPAND_FILL
		field.mouse_filter = Control.MOUSE_FILTER_PASS
		box.add_child(field)
		field.add_child(content)
	else:
		box.add_child(content)


## Whether its content lies in one dark field. A window that has none keeps all its words on plates of their own.
func has_field() -> bool:
	return true


## How wide a window of the PC is for so much content, in the pixels it was built in.
static func around(content_width: float) -> float:
	return content_width + 2.0 * (EDGE + FIELD_ROOM)


## The width its content has now.
func room() -> float:
	return custom_minimum_size.x - 2.0 * (EDGE + (FIELD_ROOM if has_field() else 0.0)) * UiScale.now(self)


func scaled_to(k: float) -> void:
	super(k)
	_dress_close()


func _dress_close() -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		close_button.add_theme_stylebox_override(state, StoneArt.nine("plaque", art_k * 0.6))
	close_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _draw_cross() -> void:
	var c := close_button.size / 2.0
	var r := close_button.size.x * 0.17
	var color := Color.WHITE if close_button.is_hovered() else UiTheme.TEXT
	for way in [Vector2(r, r), Vector2(r, -r)]:
		close_button.draw_line(c - way, c + way, color, maxf(close_button.size.x * 0.07, 1.5), true)


func _on_close_pressed() -> void:
	close_requested.emit()
