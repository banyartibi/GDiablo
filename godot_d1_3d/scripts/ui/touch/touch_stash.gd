extends "res://scripts/ui/touch/touch_bag.gd"

## The stash: its page on the left, bag and belt on the right, the chosen item below them. Bought and found things go to and
## fro by a button or a drag; gold in one go, or as much as the engine's question is told.

const Button_ = preload("res://scripts/ui/touch/touch_button.gd")

const TURNS := [-10, -1, 1, 10]
const TURN := 7.0                     # mm

var turn: Array[Button_] = []

var _stash: Array = []
var _stash_info := {"page": 1, "total_pages": 1, "gold": 0}
var _gold_from := 0.0
var _gold_to := 0.0


func setup(p_bridge: Object, p_hud: Node) -> void:
	super(p_bridge, p_hud)
	topics = [&"inventory", &"stash"]
	card.hint = "Tap an item, or pull it over"
	for by in TURNS:
		var b := Button_.new()
		b.text = "%+d" % by if absi(by) > 1 else ""
		b.glyph = "" if absi(by) > 1 else ("right" if by > 0 else "left")
		b.pressed.connect(func(): bridge.stash_change_page(by))
		turn.append(b)
		add_child(b)
	hud.model.stash_changed.connect(_on_stash)


func _containers() -> Array:
	return [BAG, BELT, STASH]


func _on_stash(info: Dictionary, items: Array) -> void:
	if int(info.get("page", 1)) != int(_stash_info.get("page", 1)) and _from == STASH:
		_forget()
	_stash_info = info
	_stash = items
	for i in TURNS.size():
		var to: int = int(info.get("page", 1)) + TURNS[i]
		turn[i].enabled = to >= 1 and to <= int(info.get("total_pages", 1))
	_dirty = true


func _fill() -> void:
	if not layout.is_empty():
		grids[STASH].set_items(_stash, 10, 10, layout["stash_cell"])
	super()


func _actions(it: Dictionary) -> Array:
	var ready := _asked < 0
	if _from == STASH:
		return [[&"to_bag", "To the bag", ready]]
	var out := [[&"to_stash", "To the stash", ready]]
	if int(it.get("type", 0)) == Card.GOLD_TYPE and int(it.get("value", 0)) > 1:
		out.append([&"split", "Split", ready])
	else:
		out.append([&"drop", "Drop", ready])
	return out


func _idle_actions() -> Array:
	return [[&"withdraw", "Take gold", int(_stash_info.get("gold", 0)) > 0], [&"deposit", "Store gold", _asked < 0 and not _piles().is_empty()]]


func _piles() -> Array:
	return grids[BAG].items.keys().filter(func(i): return int(grids[BAG].items[i].get("type", 0)) == Card.GOLD_TYPE)


func _on_action(action: StringName) -> void:
	match action:
		&"to_bag":
			_ask(bridge.move_item.bind(STASH, _index, BAG, -1))
		&"to_stash":
			_ask(bridge.move_item.bind(_from, _index, STASH, -1))
		&"withdraw":
			bridge.gold_dialog_open_withdraw()
		&"deposit":
			var piles := _piles()
			_ask(func():
				for pile in piles:
					bridge.move_item(BAG, pile, STASH, -1))
		_:
			super(action)


func _arrange() -> void:
	grids[STASH].position = layout["stash"]
	var y: float = layout["left"].position.y + float(layout["pad"]) * 0.5
	var side := Vector2.ONE * minf(TURN * mm, float(layout["stash"].y) - y - 0.5 * mm)
	var x: float = layout["stash"].x
	var end: float = x + float(layout["stash_cell"]) * 10.0
	for i in 4:
		turn[i].put(Rect2(Vector2(x + i * (side.x + 0.5 * mm) if i < 2 else x + i * (side.x + 0.5 * mm) + 12.0 * mm, y), side), mm)
	_gold_from = turn[3].position.x + side.x + mm
	_gold_to = end
	super()


func _draw_left() -> void:
	var y := turn[0].position.y + turn[0].size.y / 2.0
	write("%d / %d" % [_stash_info.get("page", 1), _stash_info.get("total_pages", 1)], Vector2((turn[1].position.x + turn[1].size.x + turn[2].position.x) / 2.0, y), TEXT, UiTheme.TEXT, 11.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
	write(tr("%s gold") % Card.number(int(_stash_info.get("gold", 0))), Vector2(_gold_to, y), TEXT, UiTheme.COUNT_TEXT, _gold_to - _gold_from, HORIZONTAL_ALIGNMENT_RIGHT)
	var belt: Grid = grids[BELT]
	write(tr("%s gold") % Card.number(_gold), belt.position + Vector2(belt.size.x + 1.5 * mm, belt.size.y * 0.78), 1.8, UiTheme.COUNT_TEXT, float(layout["right"].end.x) - belt.position.x - belt.size.x - 2.5 * mm)
