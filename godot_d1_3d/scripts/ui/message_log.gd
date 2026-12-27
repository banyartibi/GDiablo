extends "res://scripts/ui/components/ui_side_panel.gd"
# The message log on M (plan item 90, stage 2): what the game said in this session, newest first, screen messages and
# player lines alike, so a shrine's text can be read again. It hears the entries from message_line.gd. The engine does
# not know this panel, so PanelManager does not hold it.

const MAX_ENTRIES := 100
const EMPTY_TEXT := "No messages yet"
const KIND_PLAYER := 1
const WIDTH := 460.0

var _entries: Array = []   # [kind, text], oldest first
var _session := -1
var _text: RichTextLabel


func _init() -> void:
	super()
	name = "MessageLog"
	title = "Messages"
	visible = false
	custom_minimum_size = Vector2(WIDTH, 0)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = false
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.focus_mode = Control.FOCUS_NONE
	_text.add_theme_font_override("normal_font", UiTheme.font())
	_text.add_theme_font_size_override("normal_font_size", 14)
	_text.add_theme_constant_override("paragraph_separation", 6)
	content.add_child(_text)
	close_requested.connect(close)


func toggle() -> void:
	visible = not visible
	if visible:
		refresh()


func close() -> void:
	visible = false


func add_entries(session: int, entries: Array) -> void:
	if session != _session:
		_session = session
		_entries.clear()
	for entry in entries:
		_entries.append([int(entry["kind"]), str(entry["text"])])
	if _entries.size() > MAX_ENTRIES:
		_entries = _entries.slice(-MAX_ENTRIES)
	if visible:
		refresh()


## Newest first.
func texts() -> PackedStringArray:
	var out := PackedStringArray(_entries.map(func(e): return e[1]))
	out.reverse()
	return out


func shown_text() -> String:
	return _text.get_parsed_text()


func refresh() -> void:
	_text.clear()
	if _entries.is_empty():
		_add(EMPTY_TEXT, Color(0.6, 0.6, 0.6))
		return
	for i in range(_entries.size() - 1, -1, -1):
		_add(_entries[i][1], UiTheme.TEXT if _entries[i][0] == KIND_PLAYER else UiTheme.GOLD_ACTIVE)
		if i > 0:
			_text.newline()


func _add(text: String, color: Color) -> void:
	_text.push_color(color)
	_text.add_text(text)
	_text.pop()
