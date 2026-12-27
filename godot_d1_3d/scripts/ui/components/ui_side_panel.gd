extends PanelContainer
# R-5 new HUD: shared side panel frame (title row + close button + gold separator + content VBox).
# All chrome is built once in _init(); subclasses add their children to `content`. The panel stops
# mouse events so clicks never reach the world behind it.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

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
var close_button: Button
var content: VBoxContainer

func _init() -> void:
	add_theme_stylebox_override("panel", UiTheme.panel_style())
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.focus_mode = Control.FOCUS_NONE
	add_child(box)

	var row := HBoxContainer.new()
	row.focus_mode = Control.FOCUS_NONE
	box.add_child(row)

	title_label = Label.new()
	title_label.text = _title
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_override("font", UiTheme.font())
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.focus_mode = Control.FOCUS_NONE
	row.add_child(title_label)

	close_button = Button.new()
	close_button.text = "✕"
	close_button.flat = true
	close_button.custom_minimum_size = Vector2(28, 28)
	close_button.add_theme_color_override("font_color", UiTheme.TEXT)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.pressed.connect(_on_close_pressed)
	row.add_child(close_button)

	var separator := ColorRect.new()
	separator.color = UiTheme.GOLD
	separator.custom_minimum_size = Vector2(0, 1)
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	separator.focus_mode = Control.FOCUS_NONE
	box.add_child(separator)

	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	content.focus_mode = Control.FOCUS_NONE
	box.add_child(content)

func _on_close_pressed() -> void:
	close_requested.emit()