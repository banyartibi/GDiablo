extends "res://scripts/ui/touch/touch_dialog.gd"

## A townsman's choices, the pause menu and the choices after death: the engine's rows as large buttons. In place of the
## PC's row_menu_panel.gd.

signal row_pressed(index: int)

const List = preload("res://scripts/ui/touch/touch_list.gd")
const Card = preload("res://scripts/ui/touch/touch_item_card.gd")

const WIDE := 76.0                 # mm
const PAD := 1.5
const FIRE := Color(1.0, 0.45, 0.12)

var title: Array = []
var list := List.new()

var _dead := false
var _index: Array = []             # row -> the engine's row


func _init() -> void:
	super()
	list.centred = true
	list.text_mm = 2.6
	list.tapped.connect(func(i: int): row_pressed.emit(_index[i]))
	add_child(list)


func apply(payload: Dictionary) -> void:
	_dead = bool(payload.get("dead", false))
	close.visible = not _dead
	var talk := int(payload.get("mtype", 0)) == 2
	title = []
	if _dead:
		title = ["HELLFIRE" if bool(payload.get("hellfire", false)) else "DIABLO"]
	elif not talk:
		title = ["Game Menu"]
	var rows := []
	_index = []
	var items: Array = payload.get("items", [])
	for i in items.size():
		var text := str(items[i].get("text", ""))
		var price := int(items[i].get("price", 0))
		if bool(items[i].get("selectable", true)) or not talk:
			var row := {"text": text}
			if price > 0:
				row["right"] = tr("%s gold") % Card.number(price)
			if not bool(items[i].get("enabled", true)):
				row["off"] = true
			rows.append(row)
			_index.append(i)
		else:
			if price > 0:
				text += "  -  " + tr("%s gold") % Card.number(price)
			if rows.is_empty():
				title.append(text)
			elif bool(rows[-1].get("heading", false)):
				rows[-1]["text"] += " " + text.strip_edges()        # one sentence over several of the engine's lines
			else:
				rows.append({"text": text, "heading": true})
				_index.append(i)
	var same := rows.map(func(r): return r["text"]) == list.rows.map(func(r): return r["text"])
	list.set_rows(rows, not same)
	if area.has_area():
		_arrange()
	queue_redraw()


## A keyboard's or a pad's row.
func select_row(index: int) -> void:
	list.chosen = _index.find(index)
	bridge.select_modal_item(index)


func can_scroll(_on: int) -> bool:
	return false


func _arrange() -> void:
	var above := title.size() * TITLE + PAD
	box = _middle(WIDE, PAD * 2.0 + above + list.rows.size() * List.ROW)
	list.put(box.grow_individual(-PAD * mm, -(PAD + above) * mm, -PAD * mm, -PAD * mm), mm)


func _draw() -> void:
	super()
	for i in title.size():
		var question: bool = i > 0 and str(title[i]).ends_with(":")
		write(title[i], Vector2(box.get_center().x, box.position.y + (PAD + (i + 0.5) * TITLE) * mm), TEXT if question else HEAD,
			FIRE if _dead else (DIM if question else UiTheme.GOLD_ACTIVE), box.size.x - 3.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
