extends Panel
# R-5 new HUD: one belt/action slot. All children are built once in _init();
# the setters only swap properties and styleboxes, never add or free nodes.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

signal pressed(button_index: int)
signal hovered(inside: bool)

var icon_rect: TextureRect
var key_label: Label
var count_label: Label
var badge_label: Label
var highlighted := false
var usable := true
var change_count := 0   # real changes only: unchanged values return early (a theme override re-set relayouts)

var _sb_plain: StyleBoxFlat
var _sb_highlight: StyleBoxFlat

func _init() -> void:
	custom_minimum_size = Vector2(28, 28)   # HUD_SCALE 0.7 (2026-12-09): 32 px slots at 720p must not be clamped up
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_sb_plain = UiTheme.slot_style(false)
	_sb_highlight = UiTheme.slot_style(true)
	add_theme_stylebox_override("panel", _sb_plain)

	icon_rect = TextureRect.new()
	icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_rect.offset_left = 3.0
	icon_rect.offset_top = 3.0
	icon_rect.offset_right = -3.0
	icon_rect.offset_bottom = -3.0
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon_rect)

	key_label = _make_label(UiTheme.KEY_TEXT, 11)
	key_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	key_label.offset_left = 3.0
	key_label.offset_top = 2.0
	key_label.offset_right = 30.0
	key_label.offset_bottom = 16.0
	add_child(key_label)

	count_label = _make_label(UiTheme.COUNT_TEXT, 12)
	count_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	count_label.offset_left = -30.0
	count_label.offset_top = -16.0
	count_label.offset_right = -4.0
	count_label.offset_bottom = -2.0
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_label.visible = false
	add_child(count_label)

	badge_label = _make_label(UiTheme.COUNT_TEXT, 10)
	badge_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge_label.offset_left = -20.0
	badge_label.offset_top = 2.0
	badge_label.offset_right = -4.0
	badge_label.offset_bottom = 14.0
	badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge_label.visible = false
	add_child(badge_label)

func _make_label(color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", UiTheme.font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func set_icon(tex: Texture2D) -> void:
	if icon_rect.texture == tex and icon_rect.visible == (tex != null):
		return
	change_count += 1
	icon_rect.texture = tex
	icon_rect.visible = tex != null

func set_key_label(text: String) -> void:
	if key_label.text == text and key_label.visible == (text != ""):
		return
	change_count += 1
	key_label.text = text
	key_label.visible = text != ""

func set_count(n: int) -> void:
	var t := str(n) if n > 0 else ""
	if count_label.visible == (n > 0) and (n <= 0 or count_label.text == t):
		return
	change_count += 1
	count_label.visible = n > 0
	if n > 0:
		count_label.text = t

func set_badge(text: String) -> void:
	if badge_label.visible == (text != "") and (text == "" or badge_label.text == text):
		return
	change_count += 1
	badge_label.visible = text != ""
	if text != "":
		badge_label.text = text

## What a spell costs, as get_available_spells() and the spellbook give it: mana, or a Warlock's life (item 105).
func set_price(mana: int, life: int) -> void:
	set_badge(str(maxi(life, mana)) if maxi(life, mana) > 0 else "")
	badge_label.add_theme_color_override("font_color", UiTheme.LIFE_TEXT if life > 0 else UiTheme.COUNT_TEXT)

func set_highlight(on: bool) -> void:
	if highlighted == on:
		return
	change_count += 1
	highlighted = on
	add_theme_stylebox_override("panel", _sb_highlight if on else _sb_plain)

func set_usable(on: bool) -> void:
	if usable == on:
		return
	change_count += 1
	usable = on
	icon_rect.modulate = Color(1, 1, 1) if on else Color(1, 0.35, 0.35)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		pressed.emit((event as InputEventMouseButton).button_index)
		accept_event()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		hovered.emit(true)
	elif what == NOTIFICATION_MOUSE_EXIT:
		hovered.emit(false)