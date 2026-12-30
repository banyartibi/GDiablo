extends "res://scripts/ui/touch/touch_dialog.gd"

## The list of the checkpoints (plan item 155): at the left edge, one line for each level, and the finger scrolls it; below it what
## the way costs. In place of the PC's checkpoint_panel.gd. What was not found yet is grey and takes no tap.

signal chosen(level: int)

const Words = preload("res://scripts/ui/checkpoint_words.gd")
const TouchList = preload("res://scripts/ui/touch/touch_list.gd")

const PART := 0.25                 # of the glass: the game stays in sight
const WIDEST := 46.0               # mm
const PAD := 1.5
const PRICE_LINE := 3.0                  # of the price
const FOUND := Color(0.72, 0.87, 1.0)
const SHORT := Color(1.0, 0.42, 0.32)

var ways := TouchList.new()

var list := {}
var _rows: Array = []              # of Words.rows()
var _glass := Rect2()
var _price: Array[String] = []


func _init() -> void:
	super()
	ways.text_mm = 2.5
	ways.tapped.connect(func(i: int): chosen.emit(int(_rows[i]["level"])))
	add_child(ways)


func place(layout: Dictionary) -> void:
	_glass = layout["glass"]
	super(layout)


## {} hides it.
func apply(p_list: Dictionary) -> void:
	var is_new := list.is_empty()
	list = p_list
	visible = not list.is_empty()
	if not visible:
		return
	_rows = Words.rows(list)
	ways.set_rows(_rows.map(_row), is_new)
	ways.chosen = Words.here(_rows)
	if area.has_area():
		_arrange()
	if is_new and ways.chosen >= 0:
		ways.show_row(mini(ways.chosen + 2, _rows.size() - 1))
	queue_redraw()


func _row(way: Dictionary) -> Dictionary:
	if way["here"]:                    # bright; the engine takes nobody to where he is
		return {"text": way["text"], "colour": UiTheme.GOLD_ACTIVE}
	return {"text": way["text"], "colour": FOUND if way["active"] else UiTheme.TEXT, "off": not Words.can_go(list, way)}


func _arrange() -> void:
	if list.is_empty():
		return
	box = Rect2(_glass.position, Vector2(minf(_glass.size.x * PART, WIDEST * mm), _glass.size.y)).grow_individual(-mm, -mm, 0, -mm)
	_price = []
	for part in Words.price(list).replace(" (", "\n(").replace("（", "\n（").split("\n"):     # how many are left stands in one line
		_price.append_array(wrapped(part, TEXT, box.size.x - PAD * 2.0 * mm))
	var foot := (_price.size() * PRICE_LINE + PAD) * mm
	ways.put(Rect2(box.position + Vector2(PAD, PAD + TITLE) * mm, box.size - Vector2(PAD * 2.0 * mm, (PAD * 2.0 + TITLE) * mm + foot)), mm)
	close.position = Vector2(box.end.x + mm, box.position.y)


func _draw() -> void:
	frame(box, false, PANEL)
	var middle := box.get_center().x
	write("Checkpoints", Vector2(middle, box.position.y + (PAD + TITLE * 0.4) * mm), HEAD, UiTheme.GOLD_ACTIVE, box.size.x - PAD * 2.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
	for i in _price.size():
		write(_price[i], Vector2(middle, box.end.y - (PAD + (_price.size() - i - 0.5) * PRICE_LINE) * mm), TEXT, SHORT if list.get("price", "") == Words.MISSING else UiTheme.TEXT, box.size.x - PAD * 2.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
