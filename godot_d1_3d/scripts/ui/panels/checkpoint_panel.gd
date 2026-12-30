extends "res://scripts/ui/components/ui_side_panel.gd"

## The list of the checkpoints on the PC (plan item 155): at the left edge, one line for each level, and it scrolls. What was not
## found yet stands there grey; the last line says what the way costs. A pad chooses with the focus.

signal chosen(level: int)

const Words = preload("res://scripts/ui/checkpoint_words.gd")

const WIDE := 280.0 + 2.0 * (EDGE + FIELD_ROOM)
const ROW := 36.0
const BLUE := Color(0.45, 0.74, 1.0)
const GREY := Color(0.47, 0.45, 0.42)
const SHORT := Color(1.0, 0.42, 0.32)

var scroll := ScrollContainer.new()

var _list := {}
var _rows := VBoxContainer.new()
var _price := Label.new()
var _ways := {}              # level -> its button


func _init() -> void:
	super()
	name = "CheckpointPanel"
	title = "Checkpoints"
	visible = false
	theme = UiTheme.make_theme()
	mouse_force_pass_scroll_events = false   # the wheel at the end of the list is not for the game behind it
	content.add_theme_constant_override("separation", 10)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_NONE
	scroll.follow_focus = true
	content.add_child(scroll)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 5)
	scroll.add_child(_rows)
	_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_price.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_price.add_theme_font_size_override("font_size", 15)
	content.add_child(_price)


## {} hides it.
func apply(list: Dictionary) -> void:
	_list = list
	if list.is_empty():
		visible = false
		return
	var rows := Words.rows(list)
	if rows.map(func(way): return int(way["level"])) != _ways.keys():
		_build(rows)
	for way: Dictionary in rows:
		_show(_ways[int(way["level"])], way)
	_price.text = Words.price(list)
	_price.add_theme_color_override("font_color", SHORT if list["price"] == Words.MISSING else UiTheme.TEXT)
	if not visible:
		visible = true
		_show_here.call_deferred()


## The line of the place where he stands is in sight when the list opens.
func _show_here() -> void:
	if is_inside_tree():
		await get_tree().process_frame       # the lines have their places then
	for button: Button in _ways.values():
		if button.get_meta(&"state", "") == "here":
			scroll.scroll_vertical = int(button.position.y + button.size.y / 2.0 - scroll.size.y / 2.0)


func _build(rows: Array) -> void:
	_ways.clear()
	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for way: Dictionary in rows:
		if way["first"]:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 3)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_rows.add_child(gap)
		var button := _button()
		_ways[int(way["level"])] = button
		_rows.add_child(button)
	UiScale.fit(self, UiScale.now(self))       # what is new is as large as the rest


func _button() -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, ROW)
	button.mouse_filter = Control.MOUSE_FILTER_PASS                # the wheel is the list's
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_stylebox_override("focus", UiTheme.button_selected_style())
	button.pressed.connect(func(): chosen.emit(int(button.get_meta(&"level"))))
	return button


# Found: bright, with a blue edge. Here: gold, and no way. Not found: grey.
func _show(button: Button, way: Dictionary) -> void:
	button.set_meta(&"level", int(way["level"]))
	button.text = way["text"]
	button.disabled = not Words.can_go(_list, way)
	button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
	var state := "here" if way["here"] else ("found" if way["active"] else "unknown")
	if button.get_meta(&"state", "") == state:
		return
	button.set_meta(&"state", state)
	if state == "here":
		button.add_theme_stylebox_override("disabled", UiTheme.button_selected_style())
		button.add_theme_color_override("font_disabled_color", UiTheme.GOLD_ACTIVE)
		return
	var plate := UiTheme.slot_style(false)
	plate.border_color = Color(BLUE, 0.75) if state == "found" else Color(GREY, 0.35)
	if state == "unknown":
		plate.bg_color = Color(plate.bg_color, 0.35)
	button.add_theme_stylebox_override("normal", plate)
	button.add_theme_stylebox_override("disabled", plate)
	button.add_theme_color_override("font_disabled_color", Color(UiTheme.TEXT, 0.75) if state == "found" else Color(GREY, 0.7))


# The pad's first touch takes the focus into the list, B leaves it. The keys stay the game's.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if event.is_action_pressed(&"ui_cancel"):
		close_requested.emit()
		get_viewport().set_input_as_handled()
		return
	var now := get_viewport().gui_get_focus_owner()
	if now != null and is_ancestor_of(now):
		return
	for button: Button in _ways.values():
		if not button.disabled:
			button.grab_focus()
			get_viewport().set_input_as_handled()
			return
