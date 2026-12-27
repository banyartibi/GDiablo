extends Control
# R-5 new HUD: top-centre enemy health bar. Everything is built once in _init();
# apply() only swaps properties and queues a redraw, never adds or frees nodes.

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

var name_label: Label
var sub_label: Label
var hp_label: Label
var ratio: float = 0.0

var _fill_color := Color("c4282a")
var _box: VBoxContainer
var _bar_rect: Control

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false

	name_label = _make_label(18, UiTheme.TEXT)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box = VBoxContainer.new()
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 0)
	_box.add_child(name_label)

	sub_label = _make_label(12, UiTheme.KEY_TEXT)
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(sub_label)

	_bar_rect = Control.new()
	_bar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_rect.custom_minimum_size = Vector2(0, 14)
	_bar_rect.draw.connect(_draw_bar)
	_box.add_child(_bar_rect)

	hp_label = _make_label(11, UiTheme.COUNT_TEXT)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar_rect.add_child(hp_label)

	add_child(_box)

func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", UiTheme.font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.focus_mode = Control.FOCUS_NONE
	return label

func _draw_bar() -> void:
	if _bar_rect == null:
		return
	var w := _bar_rect.size.x
	var h := _bar_rect.size.y
	if w < 2.0 or h < 2.0:
		return
	# background
	_bar_rect.draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0, 0, 0, 0.55))
	# fill
	if ratio > 0.0:
		_bar_rect.draw_rect(Rect2(Vector2.ZERO, Vector2(w * ratio, h)), _fill_color)
	# 1 px gold border
	_bar_rect.draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), UiTheme.GOLD, false, 1.0)

func apply(summary: Dictionary) -> void:
	if summary.is_empty() or not summary.get("has_target", false):
		visible = false
		return
	visible = true
	name_label.text = str(summary.get("name", "Monster"))
	var hp := int(summary.get("hp", 0))
	var mx := maxi(1, int(summary.get("max_hp", 1)))
	ratio = clampf(float(hp) / float(mx), 0.0, 1.0)
	hp_label.text = "%d%%" % int(round(ratio * 100))
	var sub := tr(str(summary.get("class_name", "")))
	var immunes = summary.get("immunes", "")
	if immunes != null and not str(immunes).is_empty():
		sub += "  " + tr("Immune: ") + GameLanguage.all(str(immunes))
	sub_label.text = sub
	if bool(summary.get("is_own", false)):
		name_label.add_theme_color_override("font_color", UiTheme.OWN_DEMON)
	elif bool(summary.get("is_unique", false)):
		name_label.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	elif bool(summary.get("is_champion", false)):
		name_label.add_theme_color_override("font_color", Color("8fb0ff"))
	else:
		name_label.add_theme_color_override("font_color", UiTheme.TEXT)
	_bar_rect.queue_redraw()