extends "res://scripts/ui/touch/touch_pane.gd"

## The chosen item: its picture, its lines, how it does beside what is worn in the same place, and its buttons.

signal pressed(action: StringName)

const GameLanguage = preload("res://scripts/ui/game_language.gd")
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
var _colours: Array = []         # of `lines`
var _worn_colours: Array = []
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
	worn = _without_his(p_worn)
	lines = lines_of(item)
	_worn_lines = lines_of(worn)
	_colours = colours_of(item, UiTheme.TEXT)
	_worn_colours = colours_of(worn, DIM)
	compared = compare(item, worn)
	red_lines = red_lines_of(item)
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
		return [GameLanguage.say("%s gold") % number(int(it.get("value", 0)))]
	var out := []
	var needs := []
	for line in Tooltip.format_stats(str(it.get("stats", ""))).split("\n", false):
		if line.begins_with("Required "):
			var parts := line.trim_prefix("Required ").split(": ")
			needs.append("%s %s" % [parts[-1], NEEDS.get(parts[0], parts[0])])
		else:
			out.append("Durability: " + line.trim_prefix("Dur: ") if line.begins_with("Dur: ") else line)
	if out.is_empty() and Tooltip.ABOUT.has(int(it.get("misc_id", 0))):
		out.append(Tooltip.ABOUT[int(it["misc_id"])])
	if not needs.is_empty():
		out.append("Required: " + ", ".join(needs))
	return out


## In the game's language. "Required: 18 str, 20 dex" has words after its colon too.
static func said(line: String) -> String:
	var out := GameLanguage.line(line)
	if line.begins_with("Required: "):
		for need in NEEDS.values():
			out = out.replace(" " + need, " " + GameLanguage.say(need))
	return out


## What is in the way of using it: attributes he lacks, or his class.
static func red_lines_of(it: Dictionary) -> Array:
	if it.is_empty() or bool(it.get("can_use", true)):
		return []
	var refused := str(it.get("refused", ""))
	return lines_of(it).filter(func(l): return (refused != "" and l == refused) or (l.begins_with("Required: ") and not bool(it.get("needs_met", false))))


## The colour of each line: red for what he lacks, blue for what its magic adds, orange for what it does for this hero alone.
static func colours_of(it: Dictionary, usual: Color) -> Array:
	var powers: Array = Array(it.get("powers", []))
	var his: Array = Array(it.get("class_lines", []))
	var red := red_lines_of(it)
	var dimmed := 0.4 if usual == DIM else 0.0
	return lines_of(it).map(func(l): return RED if l in red else Tooltip.COLOR_MAGIC.lerp(DIM, dimmed) if l in powers else Tooltip.COLOR_CLASS.lerp(DIM, dimmed) if l in his else usual)


## Damage or armor against the worn one's. Magic powers are not added up.
static func compare(it: Dictionary, p_worn: Dictionary) -> Array:
	if it.is_empty() or p_worn.is_empty():
		return []
	if int(it.get("max_dam", 0)) > 0:
		var now := int(it["min_dam"]) + int(it["max_dam"])
		var then := int(p_worn.get("min_dam", 0)) + int(p_worn.get("max_dam", 0))
		return [GameLanguage.say("worn %d-%d") % [p_worn.get("min_dam", 0), p_worn.get("max_dam", 0)], signi(now - then)]
	if int(it.get("ac", 0)) > 0:
		return [GameLanguage.say("worn %d") % int(p_worn.get("ac", 0)), signi(int(it["ac"]) - int(p_worn.get("ac", 0)))]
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
	var high := minf(TEXT * mm, room / LINE / maxi(maxi(lines.size(), _worn_lines.size()), 1))
	while high > 1.0 * mm and columns().any(func(c): return rows(c, high).size() * high * LINE > room):
		high -= 0.05 * mm
	return high


## The worn thing beside another one needs only what can be compared.
static func _without_his(it: Dictionary) -> Dictionary:
	var his: Array = Array(it.get("class_lines", []))
	if his.is_empty():
		return it
	var out := it.duplicate()
	out["stats"] = "\n".join(Array(str(it["stats"]).split("\n")).filter(func(l): return not l in his))
	out["class_lines"] = []
	return out


## What is written beside each other: the item, and the worn one where there is room. One that does much for this hero alone has it all.
func columns() -> Array[Dictionary]:
	var room := _text_rect()
	var beside := not worn.is_empty() and room.size.x >= SECOND * mm and Array(item.get("class_lines", [])).is_empty()
	var first := Rect2(room.position, Vector2(room.size.x * 0.54 if beside else room.size.x, room.size.y))
	var out: Array[Dictionary] = [{"of": item, "rect": first, "lines": lines, "colours": _colours}]
	if beside:
		var at := first.end.x + 1.5 * mm
		out.append({"of": worn, "rect": Rect2(at, room.position.y, room.end.x - at, room.size.y), "lines": _worn_lines, "colours": _worn_colours})
	return out


## [text, colour] for each row of a column. What a thing does for this hero alone is long: it goes on, any other line is one row.
func rows(column: Dictionary, high: float) -> Array:
	var his: Array = Array(column["of"].get("class_lines", []))
	var out := []
	for i in column["lines"].size():
		var line: String = column["lines"][i]
		for part: String in wrapped(said(line), high / mm, column["rect"].size.x) if line in his else [said(line)]:
			out.append([part, column["colours"][i]])
	return out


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
	var beside := columns()
	_column(beside[0], str(item.get("name", "")), colour_of(item), compared)
	if beside.size() > 1:
		var second: Rect2 = beside[1]["rect"]
		draw_line(second.position - Vector2(0.75 * mm, 0), Vector2(second.position.x - 0.75 * mm, second.end.y), Color(UiTheme.GOLD, 0.3), maxf(0.08 * mm, 1.0))
		_column(beside[1], tr("Worn: %s") % worn.get("name", ""), colour_of(worn).lerp(DIM, 0.4), [])
	if message != "":
		write(message, Vector2(room.position.x, room.end.y - TEXT * LINE * mm / 2.0), TEXT, WORSE, room.size.x)


func _column(column: Dictionary, head: String, head_colour: Color, against: Array) -> void:
	var room: Rect2 = column["rect"]
	write(head, room.position + Vector2(0, HEAD * LINE * mm / 2.0), HEAD, head_colour, room.size.x)
	var high := line_px()
	var at := room.position + Vector2(0, (HEAD * LINE * mm) + high * LINE / 2.0)
	var text := rows(column, high)
	for i in text.size():
		var line: String = text[i][0]
		var width := room.size.x
		if i == 0 and not against.is_empty():
			var more: String = "  " + against[0]
			var wide := UiTheme.font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, text_px(line, high / mm)).x
			write(more, at + Vector2(wide, 0), high / mm, [WORSE, DIM, BETTER][int(against[1]) + 1], room.size.x - wide)
			width = wide + 1.0
		write(line, at, high / mm, text[i][1], width)
		at.y += high * LINE
