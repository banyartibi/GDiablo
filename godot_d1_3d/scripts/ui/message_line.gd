extends Control
# What the game says (plan item 90, stage 2): the engine's screen message (shrines, "Game saved", mana, staff) in the
# upper middle of the picture, and the player lines (game info, stash warnings) small at the lower left. The engine
# keeps the queue and its timing (engine/message_queue.hpp); while it cannot be read (loading, saving), what is on
# screen stays and runs out by the time it had left. The log (message_log.gd) listens to entries_added.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const POLL_SECONDS := 0.1
const MAX_PLAYER_LINES := 8
const PLAYER_LINE_SECONDS := 10.0
const KIND_PLAYER := 1
const ABOVE_HUD := 12.0
const EDGE := 16.0
const PADDING := Vector2(18, 10)

## New log entries of both kinds, oldest first; also with an empty array when a new session starts.
signal entries_added(session: int, entries: Array)

var bridge = null
var screen_box: Panel
var screen_label: Label
var player_labels: Array = []   # the newest line is the last one
var _player_lines: Array = []   # [text, seconds left], oldest first
var min_font := 0               # on a phone the pixels are small
var narrow := false             # on a phone the text takes all the room between the thumbs
var _free := Rect2(0, 0, 1920, 1080)
var _screen_id := 0
var _screen_left := 0.0
var _session := -1
var _last_id := 0
var _until_poll := 0.0


func _init() -> void:
	name = "MessageLine"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	screen_box = Panel.new()
	screen_box.add_theme_stylebox_override("panel", UiTheme.panel_style())
	screen_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_box.focus_mode = Control.FOCUS_NONE
	screen_box.visible = false
	add_child(screen_box)
	screen_label = _make_label(UiTheme.GOLD_ACTIVE)
	screen_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen_box.add_child(screen_label)
	var shade := StyleBoxFlat.new()
	shade.bg_color = Color(0, 0, 0, 0.45)
	shade.content_margin_left = 6.0
	shade.content_margin_right = 6.0
	for i in range(MAX_PLAYER_LINES):
		var label := _make_label(UiTheme.TEXT)
		label.add_theme_stylebox_override("normal", shade)
		label.visible = false
		player_labels.append(label)
		add_child(label)


func _make_label(color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", UiTheme.font())
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_constant_override("line_spacing", 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = true   # else its minimum height, taken at another width, overrules the size _fit() gives it
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.focus_mode = Control.FOCUS_NONE
	return label


func set_bridge(b) -> void:
	bridge = b if b != null and b.has_method("get_messages") else null


## The part of the picture without the HUD bar and the open side panels.
func layout(free_rect: Rect2) -> void:
	if free_rect == _free:
		return
	_free = free_rect
	_place_screen_message()
	_place_player_lines()


func poll(delta: float) -> void:
	_screen_left -= delta
	if screen_box.visible and _screen_left <= 0.0:
		screen_box.visible = false
	var count := _player_lines.size()
	for line in _player_lines:
		line[1] -= delta
	_player_lines = _player_lines.filter(func(line): return line[1] > 0.0)
	var changed := _player_lines.size() != count

	_until_poll -= delta
	if bridge != null and _until_poll <= 0.0:
		_until_poll = POLL_SECONDS
		var said: Dictionary = bridge.get_messages(_last_id)
		if not said.is_empty():
			changed = _take(said) or changed
	if changed:
		_place_player_lines()


# Returns whether the player lines changed.
func _take(said: Dictionary) -> bool:
	var changed := false
	var session := int(said.get("session", 0))
	var entries: Array = said.get("entries", [])
	var new_session := session != _session
	if new_session:
		_session = session
		changed = not _player_lines.is_empty()
		_player_lines.clear()
	for entry in entries:
		_last_id = maxi(_last_id, int(entry["id"]))
		var left := PLAYER_LINE_SECONDS - int(entry["age_ms"]) / 1000.0
		if int(entry["kind"]) == KIND_PLAYER and left > 0.0:
			_player_lines.append([str(entry["text"]), left])
			changed = true
	while _player_lines.size() > MAX_PLAYER_LINES:
		_player_lines.pop_front()
	if new_session or not entries.is_empty():
		entries_added.emit(session, entries)

	var id := int(said.get("screen_id", 0))
	_screen_left = int(said.get("screen_left_ms", 0)) / 1000.0
	if id != _screen_id:
		_screen_id = id
		screen_label.text = str(said.get("screen_text", ""))
		screen_box.visible = id != 0
		_place_screen_message()
	elif id != 0 and _screen_left > 0.0:
		screen_box.visible = true
	return changed


## Out of the game: nothing stays on screen.
func clear() -> void:
	screen_box.visible = false
	_screen_id = 0
	if not _player_lines.is_empty():
		_player_lines.clear()
		_place_player_lines()


func player_texts() -> PackedStringArray:
	return PackedStringArray(_player_lines.map(func(line): return line[0]))


# Sizes the label for its text, at most `max_width` wide, and returns the size.
func _fit(label: Label, font_size: int, max_width: float) -> Vector2:
	var box := label.get_theme_stylebox("normal")
	var margins := box.get_minimum_size() if box else Vector2.ZERO
	label.add_theme_font_size_override("font_size", font_size)
	var text_width := UiTheme.font().get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var width := minf(ceilf(text_width) + 4.0, floorf(max_width) - margins.x)
	label.size = Vector2(width + margins.x, 0)
	# The label's own line height: with the symbol fallbacks it is half as high again as the text the font measures.
	label.size.y = label.get_line_count() * label.get_line_height() + margins.y
	return label.size


func _place_screen_message() -> void:
	if not screen_box.visible:
		return
	var text := _fit(screen_label, maxi(clampi(roundi(_free.size.y / 36.0), 16, 40), min_font * 5 / 4), _free.size.x * (1.0 if narrow else 0.6) - 2.0 * PADDING.x)
	screen_label.position = PADDING
	screen_box.size = text + 2.0 * PADDING
	var pos := Vector2(_free.get_center().x, _free.position.y + _free.size.y * 0.22) - screen_box.size * 0.5
	pos.y = clampf(pos.y, _free.position.y, maxf(_free.position.y, _free.end.y - screen_box.size.y))
	screen_box.position = pos


func _place_player_lines() -> void:
	var font_size := maxi(clampi(roundi(_free.size.y / 52.0), 13, 28), min_font)
	var bottom := _free.end.y - ABOVE_HUD
	for i in range(MAX_PLAYER_LINES):
		var label: Label = player_labels[MAX_PLAYER_LINES - 1 - i]
		var idx := _player_lines.size() - 1 - i
		label.visible = false
		if idx < 0:
			continue
		label.text = _player_lines[idx][0]
		var s := _fit(label, font_size, minf(_free.size.x - 2.0 * EDGE if narrow else _free.size.x * 0.45, 40.0 * font_size))
		bottom -= s.y
		if bottom < _free.position.y:
			bottom = -INF   # no room for this one nor for the older ones
			continue
		label.position = Vector2(_free.position.x + EDGE, bottom)
		label.visible = true
