extends PanelContainer
## R-5b quest narrative speech (qtext) dialog: the engine-resolved title, the wrapped lore body
## and the Continue button — ported from scenes/modals/native_modal_layer.gd before its retirement
## in Task 3b. Dismissal (Space / Esc / Enter) is routed by modal_root; the button emits a signal.
##
## Data rule: never reads the bridge; apply(title, lines) receives everything.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

signal dismiss_requested

var bridge = null
var title_label: Label
var body_label: Label

func set_bridge(b) -> void:
	bridge = b

func _init() -> void:
	name = "QTextPanel"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	add_theme_stylebox_override("panel", UiTheme.panel_style())

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("v_separation", 14)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(vbox)

	title_label = Label.new()
	title_label.custom_minimum_size = Vector2(400, 36)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.add_theme_font_override("font", UiTheme.font())
	title_label.add_theme_font_size_override("font_size", 20)
	title_label.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(title_label)

	var separator := ColorRect.new()
	separator.color = UiTheme.GOLD
	separator.custom_minimum_size = Vector2(0, 1)
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(separator)

	body_label = Label.new()
	body_label.name = "QTextLabel"
	body_label.custom_minimum_size = Vector2(480, 160)
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	body_label.add_theme_font_override("font", UiTheme.font())
	body_label.add_theme_font_size_override("font_size", 16)
	body_label.add_theme_color_override("font_color", UiTheme.COUNT_TEXT)
	body_label.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(body_label)

	var continue_button := Button.new()
	continue_button.name = "QTextButton"
	continue_button.text = "Continue [Space / Esc]"
	continue_button.custom_minimum_size = Vector2(240, 38)
	continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	continue_button.focus_mode = Control.FOCUS_NONE
	continue_button.mouse_filter = Control.MOUSE_FILTER_STOP
	continue_button.add_theme_font_size_override("font_size", 16)
	continue_button.pressed.connect(func(): dismiss_requested.emit())
	vbox.add_child(continue_button)

func apply(title: String, lines: Array) -> void:
	title_label.text = title if not title.is_empty() else "Dialogue"
	body_label.text = "\n".join(lines)