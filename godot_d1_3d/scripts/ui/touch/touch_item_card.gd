extends "res://scripts/ui/touch/touch_pane.gd"

## The chosen item: its picture, its lines, how it does beside what is worn in the same place, and its buttons.

signal pressed(action: StringName)

const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const Tooltip = preload("res://scripts/ui/components/ui_item_tooltip.gd")

const GOLD_TYPE := 11
const BUTTON := Vector2(19.0, 8.5)      # mm
const NARROW_BUTTON := 16.0
const PICTURE := 11.0
const SECOND := 50.0       # this many mm for text: the worn item's lines beside
const BETTER := Color("86c26b")
const WORSE := Color("e0705a")
const DIM := Color("9a8f78")
const RED := Color("e0705a")
## Where on the body an item may go, by the bridge's "place".
const PLACES := {"head": [0], "ring": [1, 2], "neck": [3], "hand": [4, 5], "hands": [4, 5], "body": [6]}
const TALL_PICTURE := 17.0       # above the words
const NEEDS := {"Strength": "str", "Magic": "mag", "Dexterity": "dex"}
## What the engine's text leaves out, by the engine's _iMiscId.
const ABOUT := {
	2: "Restores all life", 3: "Restores part of your life", 6: "Restores part of your mana", 7: "Restores all mana", 10: "Raises strength for good",
	11: "Raises magic for good", 12: "Raises dexterity for good", 13: "Raises vitality for good", 18: "Restores part of life and mana", 19: "Restores all life and mana",
	21: "Casts its spell once", 22: "Casts its spell once", 24: "Teaches its spell", 31: "Raises a weapon's chance to hit", 32: "Greatly raises a weapon's chance to hit",
	33: "Raises a weapon's damage", 34: "Greatly raises a weapon's damage, not a bow's", 35: "Lowers what an item asks for", 36: "Restores part of an item's durability",
	37: "Raises an item's durability", 38: "Makes an item indestructible", 39: "Raises armor", 40: "Greatly raises armor", 44: "Raises all attributes for good",
	47: "A trap of fire", 48: "A trap of lightning", 49: "A trap of much lightning", 50: "A trap of much fire", 51: "A trap that turns to stone",
}

var bridge: Object = null
var item := {}
var worn := {}
var lines: Array = []
var red_lines: Array = []
var compared: Array = []         # [text, 1 better | 0 the same | -1 worse]
var tall := false                # the picture above the words
var hint := "Tap an item"        # without one
var message := "":               # why something was not done, or what to do next
	set(v):
		if v != message:
			message = v
			queue_redraw()

var _worn_lines: Array = []
var _buttons: Array[Button_] = []


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP


func put(rect: Rect2, px_mm: float) -> void:
	mm = px_mm
	position = rect.position
	size = rect.size
	_arrange()
	queue_redraw()


## `buttons`: [action, text, enabled] each.
func show_item(p_item: Dictionary, p_worn: Dictionary, buttons: Array) -> void:
	item = p_item
	worn = p_worn
	lines = lines_of(item)
	_worn_lines = lines_of(worn)
	compared = compare(item, worn)
	red_lines = lines.filter(func(l): return l.begins_with("Required: ")) if not item.is_empty() and not bool(item.get("can_use", true)) else []
	while _buttons.size() < buttons.size():
		var b := Button_.new()
		b.pressed.connect(_on_pressed.bind(_buttons.size()))
		_buttons.append(b)
		add_child(b)
	for i in _buttons.size():
		_buttons[i].visible = i < buttons.size()
		if i < buttons.size():
			_buttons[i].set_meta(&"action", buttons[i][0])
			_buttons[i].text = buttons[i][1]
			_buttons[i].enabled = buttons[i][2]
	_arrange()
	queue_redraw()


func _on_pressed(i: int) -> void:
	pressed.emit(_buttons[i].get_meta(&"action"))


# --- what it says ------------------------------------------------------------------------------------------------------

static func lines_of(it: Dictionary) -> Array:
	if it.is_empty():
		return []
	if int(it.get("type", 0)) == GOLD_TYPE:
		return ["%s gold" % number(int(it.get("value", 0)))]
	var out := []
	var needs := []
	for line in Tooltip.format_stats(str(it.get("stats", ""))).split("\n", false):
		if line.begins_with("Required "):
			var parts := line.trim_prefix("Required ").split(": ")
			needs.append("%s %s" % [parts[-1], NEEDS.get(parts[0], parts[0])])
		else:
			out.append("Durability: " + line.trim_prefix("Dur: ") if line.begins_with("Dur: ") else line)
	if out.is_empty() and ABOUT.has(int(it.get("misc_id", 0))):
		out.append(ABOUT[int(it["misc_id"])])
	if not needs.is_empty():
		out.append("Required: " + ", ".join(needs))
	return out


## Damage or armor against the worn one's. Magic powers are not added up.
static func compare(it: Dictionary, p_worn: Dictionary) -> Array:
	if it.is_empty() or p_worn.is_empty():
		return []
	if int(it.get("max_dam", 0)) > 0:
		var now := int(it["min_dam"]) + int(it["max_dam"])
		var then := int(p_worn.get("min_dam", 0)) + int(p_worn.get("max_dam", 0))
		return ["worn %d-%d" % [p_worn.get("min_dam", 0), p_worn.get("max_dam", 0)], signi(now - then)]
	if int(it.get("ac", 0)) > 0:
		return ["worn %d" % int(p_worn.get("ac", 0)), signi(int(it["ac"]) - int(p_worn.get("ac", 0)))]
	return []


## What the hero wears where this would go: a weapon for a weapon, a shield for a shield. A ring has nothing to compare.
static func worn_like(it: Dictionary, equipment: Array) -> Dictionary:
	var place: String = it.get("place", "")
	if place == "" or place == "ring" or place == "neck":
		return {}
	var weapon := int(it.get("max_dam", 0)) > 0
	for w: Dictionary in equipment:
		if int(w["slot_id"]) in PLACES[place] and (int(w.get("max_dam", 0)) > 0) == weapon:
			return w
	return {}


## 12480 -> "12,480"
static func number(n: int) -> String:
	var s := str(n)
	for i in range(s.length() - 3, 0, -3):
		s = s.insert(i, ",")
	return s


static func colour_of(it: Dictionary) -> Color:
	return [UiTheme.TEXT, Tooltip.COLOR_MAGIC, Tooltip.COLOR_UNIQUE][clampi(int(it.get("quality", 0)), 0, 2)]


# --- where it stands ---------------------------------------------------------------------------------------------------

func _narrow() -> bool:
	return size.x < 80.0 * mm


func _arrange() -> void:
	var b := Vector2(NARROW_BUTTON if _narrow() else BUTTON.x, BUTTON.y) * mm
	for i in _buttons.size():
		_buttons[i].put(Rect2(Vector2(size.x - b.x - 1.0 * mm, 1.0 * mm + i * (b.y + 1.0 * mm)), b), mm)


# The room for words, between picture and buttons.
func _text_rect() -> Rect2:
	if tall:
		return Rect2(1.5 * mm, (_tall_picture() + 2.5) * mm, size.x - 3.0 * mm, size.y - (_tall_picture() + 3.5) * mm)
	var left := (1.0 if _narrow() else PICTURE + 2.5) * mm
	var right := size.x - (1.5 * mm)
	if not _buttons.is_empty() and _buttons[0].visible:
		right = _buttons[0].position.x - 1.5 * mm
	return Rect2(left, 1.0 * mm, right - left, size.y - 2.0 * mm)


func _tall_picture() -> float:
	return minf(TALL_PICTURE, size.y / mm * 0.45)


## The height of the item's lines: the usual one, or as much less as many lines ask for.
func line_px() -> float:
	var room := _text_rect().size.y - HEAD * LINE * mm - (TEXT * LINE * mm if message != "" else 0.0)
	return minf(TEXT * mm, room / LINE / maxi(maxi(lines.size(), _worn_lines.size()), 1))


func _draw() -> void:
	frame(Rect2(Vector2.ZERO, size))
	var room := _text_rect()
	if item.is_empty():
		write(message if message != "" else hint, Vector2(room.position.x + room.size.x / 2.0, size.y / 2.0), TEXT, UiTheme.TEXT if message != "" else DIM, room.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if tall:
		draw_fitted(IconProvider.item_icon(bridge, item), Rect2(1.5 * mm, 1.5 * mm, size.x - 3.0 * mm, _tall_picture() * mm))
	elif not _narrow():
		draw_fitted(IconProvider.item_icon(bridge, item), Rect2(1.5 * mm, 1.5 * mm, PICTURE * mm, size.y - 3.0 * mm))
	var beside := not worn.is_empty() and room.size.x >= SECOND * mm
	var column := Rect2(room.position, Vector2(room.size.x * 0.54 if beside else room.size.x, room.size.y))
	_column(column, str(item.get("name", "")), colour_of(item), lines, UiTheme.TEXT, compared)
	if beside:
		var second := Rect2(Vector2(column.end.x + 1.5 * mm, room.position.y), Vector2(room.end.x - column.end.x - 1.5 * mm, room.size.y))
		draw_line(second.position - Vector2(0.75 * mm, 0), Vector2(second.position.x - 0.75 * mm, second.end.y), Color(UiTheme.GOLD, 0.3), maxf(0.08 * mm, 1.0))
		_column(second, "Worn: " + str(worn.get("name", "")), colour_of(worn).lerp(DIM, 0.4), _worn_lines, DIM, [])
	if message != "":
		write(message, Vector2(room.position.x, room.end.y - TEXT * LINE * mm / 2.0), TEXT, WORSE, room.size.x)


func _column(room: Rect2, head: String, head_colour: Color, text: Array, colour: Color, against: Array) -> void:
	write(head, room.position + Vector2(0, HEAD * LINE * mm / 2.0), HEAD, head_colour, room.size.x)
	var high := line_px()
	var at := room.position + Vector2(0, (HEAD * LINE * mm) + high * LINE / 2.0)
	for i in text.size():
		var line: String = text[i]
		var width := room.size.x
		if i == 0 and not against.is_empty():
			var more: String = "  " + against[0]
			var wide := UiTheme.font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, text_px(line, high / mm)).x
			write(more, at + Vector2(wide, 0), high / mm, [WORSE, DIM, BETTER][int(against[1]) + 1], room.size.x - wide)
			width = wide + 1.0
		write(line, at, high / mm, RED if line in red_lines else colour, width)
		at.y += high * LINE
