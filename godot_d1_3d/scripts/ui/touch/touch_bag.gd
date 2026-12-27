extends "res://scripts/ui/touch/touch_page.gd"

## The bag: the hero with what he wears on the left, bag and belt on the right, the chosen item below. A tap only chooses;
## the buttons act and a drag moves, each one action of the engine's (controls/touch_items.h), which decides.

const Grid = preload("res://scripts/ui/touch/touch_item_grid.gd")
const Card = preload("res://scripts/ui/touch/touch_item_card.gd")

enum { BODY, BAG, BELT, STASH }       # the engine's ItemPlace

const RINGS := [1, 2]
const HAND_LEFT := 4
const HAND_RIGHT := 5
const DOLL_GAP := 1.0
const FIGURES := 14.0                 # mm for gold, armor and damage below the hero
const WAIT_MS := 1500
const ANSWERS := {"no_room": "No room in the bag", "no_floor": "No room on the floor", "cannot_wear": "You cannot use this yet",
	"busy": "Not in the middle of a fight move", "nothing": "That does not go there"}
## What a scroll, a skill or an oil waits for, by the engine's cursor_id; and its answer to an item it is plainly wasted on.
const ASKS := {2: "Choose an item to identify", 3: "Choose an item to repair", 4: "Choose a staff to recharge", 6: "Choose an item for the oil"}
const WASTED := {2: "There is nothing to identify on it", 3: "It needs no repair", 4: "That is no staff", 6: "It does nothing for that item"}
const STAFF := 10                     # ItemType
const INDESTRUCTIBLE := 255

var grids := {}                       # container -> TouchItemGrid
var card := Card.new()

var _equipment: Array = []
var _backpack: Array = []
var _belt: Array = []
var _gold := 0
var _info := {}
var _from := -1                       # the chosen item's container and place
var _index := -1
var _known := {}                      # container -> place -> what lay there last time
var _dirty := false
var _asked := -1                      # the engine's answers so far, as the button was pressed; -1: nothing is under way
var _asked_until := 0
var _choosing_ring := false
var _asks := 0                        # one of ASKS: a tap on an item is the choice, the only place where a tap acts
var _word := ""                       # instead of the question, after an item that will not do
var _answered := []                   # [container, place] given to the engine
var _answered_seq := 0
var _target := []                     # [container, place, fits] under the pulled item
var _target_from := [-1, -1]          # where it was taken from
var _pulled := Control.new()          # its picture, on top of everything
var _pulled_at := Vector2.ZERO
var _pulled_item := {}


func setup(p_bridge: Object, p_hud: Node) -> void:
	super(p_bridge, p_hud)
	topics = [&"inventory", &"character"]
	for container in _containers():
		var grid := Grid.new()
		grid.bridge = bridge
		grid.tapped.connect(_on_tapped.bind(container))
		grid.dragged.connect(_on_dragged.bind(container))
		grid.let_go.connect(_on_let_go.bind(container))
		grids[container] = grid
		add_child(grid)
	card.bridge = bridge
	card.pressed.connect(_on_action)
	add_child(card)
	_pulled.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pulled.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pulled.draw.connect(_draw_pulled)
	add_child(_pulled)
	hud.model.inventory_changed.connect(_on_inventory)
	hud.model.belt_changed.connect(_on_belt)
	hud.model.character_changed.connect(_on_character)
	hud.model.cursor_changed.connect(_on_cursor)


func _containers() -> Array:
	return [BODY, BAG, BELT]


# --- what the engine says ----------------------------------------------------------------------------------------------

func _on_inventory(equipment: Array, backpack: Array, gold: int) -> void:
	_equipment = equipment
	_backpack = backpack
	_gold = gold
	_dirty = true


func _on_belt(items: Array) -> void:
	_belt = []
	for it: Dictionary in items:
		if int(it.get("count", 0)) > 0:
			var here := it.duplicate()
			here["type"] = 0                 # the belt counts its kinds in its own way
			here["cell_x"] = int(it["slot"])
			here["cell_y"] = 0
			here["cell_w"] = 1
			here["cell_h"] = 1
			_belt.append(here)
	_dirty = true


func _on_character(info: Dictionary) -> void:
	_info = info
	queue_redraw()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _dirty:
		_dirty = false
		_fill()
		_follow()
		_show()
	if _asked >= 0:
		var answer: Dictionary = bridge.get_item_answer()
		if int(answer["seq"]) != _asked:
			_done(str(answer["answer"]))
		elif Time.get_ticks_msec() > _asked_until:
			_done("")
	if not _answered.is_empty() and _asks > 0 and int(bridge.get_last_action_seq()) > _answered_seq and int(bridge.get_cursor_id()) == _asks:
		_answered = []                       # the engine goes on asking
		_word = WASTED[_asks]
		_show()


func _on_shown() -> void:
	super()
	if visible:
		_dirty = true
	else:
		_stop_pulling()
		_forget()


func _fill() -> void:
	if layout.is_empty():
		return
	var cell: float = layout["cell"]
	grids[BAG].set_items(_backpack, 10, 4, cell)
	grids[BELT].set_items(_belt, 8, 1, cell)
	if grids.has(BODY):
		var worn := {}
		for it: Dictionary in _equipment:
			worn[int(it["slot_id"])] = it
		var both: bool = not worn.has(HAND_RIGHT) and str(worn.get(HAND_LEFT, {}).get("place", "")) == "hands"
		grids[BODY].set_slots(_doll(), worn, {HAND_RIGHT: HAND_LEFT} if both else {})
	if _pulled_item and _item_at(_target_from[0], _target_from[1]).is_empty():
		_stop_pulling()
	queue_redraw()


func _item_at(from: int, index: int) -> Dictionary:
	return grids[from].items.get(index, {}) if grids.has(from) else {}


# --- the chosen item ---------------------------------------------------------------------------------------------------

# What makes it this item and no other, wear and names learnt aside.
static func _mark(it: Dictionary) -> Array:
	return [it.get("curs_id", 0), it.get("quality", 0), it.get("min_dam", 0), it.get("max_dam", 0), it.get("ac", 0), it.get("max_durability", 0), it.get("misc_id", 0)]


# After a change: the choice stays on its item, goes where the item went, or ends.
func _follow() -> void:
	var now := {}
	for from in grids:
		now[from] = {}
		for index in grids[from].items:
			now[from][index] = _mark(grids[from].items[index])
	if _from >= 0:
		var was = _known.get(_from, {}).get(_index)
		var here = now[_from].get(_index)
		if here == null or here[0] != was[0]:
			var to := []
			for from in now:
				for index in now[from]:
					if now[from][index] == was and _known.get(from, {}).get(index) != was:
						to.append([from, index])
			if to.size() == 1:
				_from = to[0][0]
				_index = to[0][1]
			else:
				_forget()
	_known = now


func _forget() -> void:
	_from = -1
	_index = -1
	_choosing_ring = false
	card.message = ""


func _choose(from: int, index: int) -> void:
	_forget()
	if not _item_at(from, index).is_empty():
		_from = from
		_index = index
	_show()


func _show() -> void:
	for from in grids:
		grids[from].chosen = _index if from == _from else -1
		if _pulled_item.is_empty():
			grids[from].marks = _marks_of_asked(from)
	if _asks > 0:
		card.message = _word if _word != "" else ASKS[_asks]
		card.show_item({}, {}, [[&"cancel", "Cancel", true]])
		return
	if _choosing_ring and grids.has(BODY):
		grids[BODY].marks = {1: true, 2: true}
	var it := _item_at(_from, _index)
	card.show_item(it, Card.worn_like(it, _equipment) if _from != BODY else {}, _actions(it) if not it.is_empty() else _idle_actions())


# [action, text, enabled] for the item's buttons.
func _actions(it: Dictionary) -> Array:
	var ready := _asked < 0
	var out := []
	var misc := int(it.get("misc_id", 0))
	if _from == BODY:
		out.append([&"take_off", "Take off", ready])
	elif int(it.get("type", 0)) == Card.GOLD_TYPE:
		if int(it.get("value", 0)) > 1:
			out.append([&"split", "Split", ready])
	elif str(it.get("place", "")) != "":
		out.append([&"equip", "Equip", ready and bool(it.get("can_use", true))])
	elif misc in [21, 22, 24]:
		out.append([&"use", "Read", ready and bool(it.get("can_use", true))])
	elif misc != 43:                      # an ear
		out.append([&"use", "Use", ready and bool(it.get("can_use", true))])
	out.append_array(_more_actions(it, ready))
	return out


## The buttons while no item is chosen.
func _idle_actions() -> Array:
	return []


func _more_actions(_it: Dictionary, ready: bool) -> Array:
	return [[&"drop", "Drop", ready]]


func _on_action(action: StringName) -> void:
	if action == &"cancel":
		bridge.cancel_targeting_cursor()
		return
	var it := _item_at(_from, _index)
	if it.is_empty():
		return
	card.message = ""
	match action:
		&"equip":
			var rings := RINGS.filter(func(b): return not _item_at(BODY, b).is_empty())
			if str(it["place"]) == "ring" and rings.size() == RINGS.size():
				_choosing_ring = true
				card.message = "Tap the ring it takes the place of"
				_show()
			else:
				_ask(bridge.equip_item.bind(_index, -1))
		&"take_off":
			_ask(bridge.take_off.bind(_index))
		&"drop":
			_ask(bridge.drop_item.bind(_from, _index))
		&"use", &"split":
			if _from == BELT:
				hud.use_belt_item(_index)
			else:
				hud.use_inventory_item(1, _index, it)


# The buttons wait until the engine has answered, so that two quick taps are one.
func _ask(act: Callable) -> void:
	_choosing_ring = false
	card.message = ""
	_asked = int(bridge.get_item_answer()["seq"])
	_asked_until = Time.get_ticks_msec() + WAIT_MS
	act.call()
	_show()


func _done(answer: String) -> void:
	_asked = -1
	if answer == "which" and grids.has(BODY):
		_choosing_ring = true
		card.message = "Tap the ring it takes the place of"
	else:
		card.message = ANSWERS.get(answer, "")
	_show()


func _on_tapped(index: int, from: int) -> void:
	if _asks > 0:
		_answer(from, index)
	elif _choosing_ring and from == BODY and index in RINGS:
		_ask(bridge.equip_item.bind(_index, index))
	else:
		_choose(from, index)


# --- an item for a scroll, a skill or an oil -----------------------------------------------------------------------------

func _on_cursor(id: int) -> void:
	var was := _answered
	_answered = []
	_word = ""
	_asks = id if ASKS.has(id) else 0
	_stop_pulling()
	_forget()
	if _asks == 0 and not was.is_empty():
		_choose(was[0], was[1])              # what has become of it
	else:
		_show()


func _answer(from: int, index: int) -> void:
	var it := _item_at(from, index)
	if it.is_empty() or not _answered.is_empty():
		return
	if from == BELT or not _helps(it):
		_word = WASTED[_asks]
	else:
		_word = ""
		_answered = [from, index]
		_answered_seq = int(bridge.get_last_action_seq())
		bridge.use_cursor_on_item(from, index)
	_show()


# Whether it may do something for the item. The engine takes any and the scroll is gone; an oil it refuses by itself.
func _helps(it: Dictionary) -> bool:
	match _asks:
		2:
			return int(it.get("quality", 0)) > 0 and not bool(it.get("is_identified", true))
		3:
			return int(it.get("max_durability", 0)) in range(1, INDESTRUCTIBLE) and int(it["durability"]) < int(it["max_durability"])
		4:
			return int(it.get("type", 0)) == STAFF
	return true


# With an oil nothing is marked: which items it is for only the engine knows.
func _marks_of_asked(from: int) -> Dictionary:
	var marks := {}
	if _asks > 0 and _asks != 6 and from != BELT:
		for index in grids[from].items:
			if _helps(grids[from].items[index]):
				for place in _covers(from, index, grids[from].items[index]):
					marks[place] = true
	return marks


# --- pulling an item ---------------------------------------------------------------------------------------------------

func dragging() -> bool:
	return not _pulled_item.is_empty()


func _on_dragged(index: int, at: Vector2, from: int) -> void:
	if _asks > 0:
		return
	if _pulled_item.is_empty():
		_pulled_item = _item_at(from, index)
		if _pulled_item.is_empty():
			return
		_target_from = [from, index]
		_choose(from, index)
		grids[from].lifted = index
	_pulled_at = at
	_target = _under(at)
	for container in grids:
		var marks := {}
		if not _target.is_empty() and _target[0] == container:
			for place in _covers(container, _target[1], _pulled_item):
				marks[place] = _target[2]
		grids[container].marks = marks
	_pulled.queue_redraw()


func _on_let_go(_place: int, _at: Vector2, _container: int) -> void:
	if _pulled_item.is_empty():
		return
	var from: int = _target_from[0]
	var index: int = _target_from[1]
	var to := _target
	_stop_pulling()
	if not to.is_empty() and to[2] and not (to[0] == from and to[1] == index):
		_ask(bridge.move_item.bind(from, index, to[0], to[1]))


func _stop_pulling() -> void:
	_pulled_item = {}
	_target = []
	for container in grids:
		grids[container].lifted = -1
		grids[container].marks = {}
	_pulled.queue_redraw()


# [container, place, fits] for the pulled item with its middle at a point of the screen.
func _under(at: Vector2) -> Array:
	for container in grids:
		var grid: Grid = grids[container]
		var place := grid.origin_for(at, _cells(container, _pulled_item))
		if place >= 0:
			return [container, place, _fits(container, place)]
	return []


static func _cells(container: int, it: Dictionary) -> Vector2i:
	return Vector2i.ONE if container in [BODY, BELT] else Vector2i(int(it["cell_w"]), int(it["cell_h"]))


func _covers(container: int, place: int, it: Dictionary) -> Array:
	var out := []
	var cells := _cells(container, it)
	for y in cells.y:
		for x in cells.x:
			out.append(place + y * grids[container].columns + x)
	return out


# What the engine will most likely say; it has the last word.
func _fits(container: int, place: int) -> bool:
	if container == BODY:
		return bool(_pulled_item.get("can_use", true)) and place in Card.PLACES.get(str(_pulled_item.get("place", "")), [])
	if container == BELT:
		var misc := int(_pulled_item.get("misc_id", 0))
		return misc > 0 and (misc <= 22 or misc in range(47, 52)) and _pulled_item["cell_w"] == 1 and _pulled_item["cell_h"] == 1
	var others := {}
	for c in _covers(container, place, _pulled_item):
		var there: int = grids[container].owner_of(c)
		if there >= 0 and not (container == _target_from[0] and there == _target_from[1]):
			others[there] = true
	return others.size() <= 1


func _draw_pulled() -> void:
	if _pulled_item.is_empty():
		return
	var s := Vector2(int(_pulled_item["cell_w"]), int(_pulled_item["cell_h"])) * float(layout["cell"])
	var tex: Texture2D = Grid.IconProvider.item_icon(bridge, _pulled_item)
	if tex != null:
		var k := minf(s.x / tex.get_width(), s.y / tex.get_height())
		_pulled.draw_texture_rect(tex, Rect2(_pulled_at - tex.get_size() * k / 2.0, tex.get_size() * k), false, Color(1, 1, 1, 0.9))


# --- places ------------------------------------------------------------------------------------------------------------

func _arrange() -> void:
	var cell: float = layout["cell"]
	var gap: float = layout["gap"]
	var pad: float = layout["pad"]
	var right: Rect2 = layout["right"]
	for container in grids:
		grids[container].mm = mm
	grids[BAG].position = layout["grid"]
	grids[BELT].position = layout["grid"] + Vector2(0, cell * 4.0 + gap)
	if grids.has(BODY):
		grids[BODY].position = layout["left"].position
		grids[BODY].size = layout["left"].size
	var top: float = grids[BELT].position.y + cell + gap
	card.put(Rect2(right.position.x + pad, top, right.size.x - pad * 2.0, right.end.y - pad - top), mm)
	_fill()


# Head on top, the amulet beside it; hands left and right of the chest, the rings below the hands. In the engine's order.
func _doll() -> Array[Rect2]:
	var room: Vector2 = layout["left"].size
	var gap := DOLL_GAP * mm
	var c := minf(minf((room.x - float(layout["pad"]) * 2.0 - gap * 2.0) / 6.0, (room.y - FIGURES * mm - gap * 3.0) / 6.0), 8.0 * mm)
	var middle := room.x / 2.0
	var top := gap
	var hands := top + c * 2.0 + gap
	var below := hands + c * 3.0 + gap
	var left := middle - c * 3.0 - gap
	var right := middle + c + gap
	return [
		Rect2(middle - c, top, c * 2.0, c * 2.0), Rect2(left + c / 2.0, below, c, c), Rect2(right + c / 2.0, below, c, c), Rect2(right + c / 2.0, top + c / 2.0, c, c),
		Rect2(left, hands, c * 2.0, c * 3.0), Rect2(right, hands, c * 2.0, c * 3.0), Rect2(middle - c, hands, c * 2.0, c * 3.0),
	]


func _draw() -> void:
	if layout.is_empty():
		return
	var belt: Grid = grids[BELT]
	write("Belt", belt.position + Vector2(belt.size.x + 1.5 * mm, belt.size.y / 2.0), TEXT, Card.DIM, float(layout["cell"]) * 1.6)
	_draw_left()


func _draw_left() -> void:
	var left: Rect2 = layout["left"]
	var y := left.end.y - FIGURES * mm
	var centre := left.get_center().x
	write("Gold", Vector2(centre, y + 1.7 * mm), TEXT, Card.DIM, 0.0, HORIZONTAL_ALIGNMENT_CENTER)
	write(Card.number(_gold), Vector2(centre, y + 5.2 * mm), 3.2, UiTheme.TEXT, left.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if not _info.is_empty():
		var half := left.size.x / 2.0 - 2.0 * mm
		write(tr("Armor %d") % int(_info.get("armor", 0)), Vector2(left.position.x + left.size.x * 0.26, y + 10.6 * mm), TEXT, UiTheme.TEXT, half, HORIZONTAL_ALIGNMENT_CENTER)
		write(tr("Damage %d-%d") % [_info.get("dmg_min", 0), _info.get("dmg_max", 0)], Vector2(left.position.x + left.size.x * 0.72, y + 10.6 * mm), TEXT, UiTheme.TEXT, half, HORIZONTAL_ALIGNMENT_CENTER)
