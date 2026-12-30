extends "res://scripts/ui/components/ui_side_panel.gd"
# The bag (plan item 145): what he wears, the 10x4 cells with one picture for each thing that lies there, the belt with its keys
# and the gold. Data arrives from HudModel (inventory_changed -> apply(), belt_changed -> apply_belt()); every click is a queued
# bridge action, and apply() never reads the bridge and is never called from a click. All nodes are built once in _init(); apply()
# only swaps properties. On the light stone nothing is written: each word has a plate of its own.

const UiSlot = preload("res://scripts/ui/components/ui_slot.gd")
const UiThing = preload("res://scripts/ui/components/ui_thing.gd")
const UiPicture = preload("res://scripts/ui/components/ui_picture.gd")
const UiLetters = preload("res://scripts/ui/ui_letters.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const HeldThing = preload("res://scripts/ui/held_thing.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")

const EQUIP_NAMES := ["Head", "Left ring", "Right ring", "Amulet", "Left hand", "Right hand", "Chest"]
const HAND_LEFT := 4
const HAND_RIGHT := 5
const CELL := 35.0
const PITCH := CELL + 2.0
const COLS := 10
const ROWS := 4
## Where the things he wears stand, in the order of EQUIP_NAMES.
const WORN := [Rect2(149, 0, 70, 70), Rect2(32.5, 134, 35, 35), Rect2(300.5, 134, 35, 35), Rect2(230, 0, 35, 35),
	Rect2(15, 18, 70, 105), Rect2(283, 18, 70, 105), Rect2(149, 81, 70, 105)]
const WIDTH := COLS * PITCH - 2.0
const LINE_Y := 195.0            # cut into the stone between what he wears and what he carries
const GRID_Y := 206.0
const BELT := 8
const BELT_Y := 372.0
const BELT_PITCH := 46.25
const KEY := Vector2(34, 13)     # the plate with a belt place's key
const GOLD_CURS := 18           # a heap of it
const GOLD := Rect2(WIDTH / 2.0 - 81.0, 431, 162, 25)

signal item_hovered(item: Dictionary, at: Vector2)
signal item_unhovered
signal belt_slot_pressed(idx: int, button: int, shift: bool)

var model = null
var bridge = null
var hud = null

var board: Control               # all of it, in the places above
var grid: Control
var equip_slots: Array = []      # 7 UiSlots, index == EQUIP_NAMES order
var equip_items: Array = []      # 7 Dictionaries, {} when the slot is empty
var cells: Array = []            # 40 UiSlots, index y*10+x
var cell_owner: Array = []       # 40 ints: -1, else the top-left cell index of the covering item
var cell_items: Dictionary = {}  # top-left cell index -> item Dictionary
var overlays: Array = []         # 40 UiThings, one per possible top-left cell, children of grid
var belt_slots: Array = []       # 8 UiSlots
var belt_keys: Array = []        # and the Labels under them

var gold_plate: Control
var gold_label: Label
var gold_picture: UiPicture
var apply_count := 0

var _belt: Array = []            # what was applied last, to say it again with other keys


func has_field() -> bool:
	return false


func _init() -> void:
	super()   # builds the frame (title row, content box) first
	title = "Inventory"
	custom_minimum_size = Vector2(WIDTH + 2.0 * EDGE, 0.0)
	for i in 7:
		equip_slots.append(null)
		equip_items.append({})
	for i in COLS * ROWS:
		cell_owner.append(-1)

	board = Control.new()
	board.custom_minimum_size = Vector2(WIDTH, GOLD.end.y)
	board.focus_mode = Control.FOCUS_NONE
	board.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(board)
	for i in 7:
		equip_slots[i] = _framed(WORN[i])
		equip_slots[i].icon_rect.trim = true
		equip_slots[i].tooltip_text = EQUIP_NAMES[i]
		equip_slots[i].pressed.connect(_on_equip_pressed.bind(i))
		equip_slots[i].hovered.connect(_on_equip_hovered.bind(i))
	var line := Carve.new()
	_put(line, Rect2(0, LINE_Y, WIDTH, 6))
	_build_grid()
	_build_belt()
	_build_gold()
	place_items(1.0)
	visibility_changed.connect(_on_visibility_changed)


func _put(c: Control, r: Rect2) -> void:
	board.add_child(c)
	c.position = r.position
	c.size = r.size


func _framed(r: Rect2) -> UiSlot:
	var slot := UiSlot.new()
	slot.into_stone()
	slot.inset(3.0)
	slot.fit_stone(1.0 / BUILT, true)
	slot.set_key_label("")
	_put(slot, r)
	return slot


func _build_grid() -> void:
	grid = StoneBox.new(FIELD, 0.0)
	_put(grid, Rect2(0, GRID_Y, WIDTH, ROWS * PITCH - 2.0))
	var inside := Control.new()          # the field is a container; the cells have places of their own
	grid.add_child(inside)
	for i in COLS * ROWS:
		var slot := UiSlot.new()
		slot.into_cell()
		slot.position = Vector2(i % COLS, i / COLS) * PITCH
		slot.size = Vector2(CELL, CELL)
		slot.pressed.connect(_on_cell_pressed.bind(i))
		slot.hovered.connect(_on_cell_hovered.bind(i))
		inside.add_child(slot)
		cells.append(slot)
	for i in COLS * ROWS:                # after the cells, so they draw on top of them
		var thing := UiThing.new()
		inside.add_child(thing)
		overlays.append(thing)


func _build_belt() -> void:
	var from := (WIDTH - (BELT - 1) * BELT_PITCH - CELL) / 2.0
	for i in BELT:
		var r := Rect2(from + i * BELT_PITCH, BELT_Y, CELL, CELL)
		var slot := _framed(r)
		slot.icon_rect.trim = true
		slot.pressed.connect(func(button: int): belt_slot_pressed.emit(i, button, Input.is_key_pressed(KEY_SHIFT)))
		slot.hovered.connect(_on_belt_hovered.bind(i))
		belt_slots.append(slot)
		var plate := StoneBox.new(PLATE, 0.0)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.fine = 0.5
		_put(plate, Rect2(r.get_center().x - KEY.x / 2.0, r.end.y + 5.5, KEY.x, KEY.y))
		belt_keys.append(_word(UiTheme.KEY_TEXT))


func _build_gold() -> void:
	gold_plate = StoneBox.new(PLATE, 0.0)
	gold_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(gold_plate, GOLD)
	gold_picture = UiPicture.new()
	gold_picture.trim = true
	_put(gold_picture, Rect2(GOLD.position.x + 12.0, GOLD.position.y + 5.0, 24, 15))
	gold_label = _word(UiTheme.COUNT_TEXT)


func _word(color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", UiTheme.font())
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.focus_mode = Control.FOCUS_NONE
	board.add_child(l)
	return l


func bind(m, b, h) -> void:
	model = m
	bridge = b
	hud = h
	model.inventory_changed.connect(apply)
	model.belt_changed.connect(apply_belt)
	model.want(&"inventory", is_visible_in_tree() or visible)

func _on_visibility_changed() -> void:
	if model != null:
		model.want(&"inventory", visible)
	if not visible:
		_over = [&"", -1]
		item_unhovered.emit()

var _k := 1.0          # ui_scale.gd's factor

## Puts the pictures of the things over their cells and every word in its place, `k` times as large as they were built.
func place_items(k: float) -> void:
	_k = k
	for top: int in cell_items:
		_place(top)
	_say_keys()
	_write_gold()

func _place(top: int) -> void:
	var it: Dictionary = cell_items[top]
	var from := Vector2(top % COLS, top / COLS) * PITCH
	var to := from + Vector2(int(it.get("cell_w", 1)), int(it.get("cell_h", 1))) * PITCH - Vector2(2.0, 2.0)
	overlays[top].position = (from * _k).round()
	overlays[top].size = (to * _k).round() - overlays[top].position

## The room of a thing's picture in the bag (UiThing leaves two pixels round it).
func picture_size(cells_w: int, cells_h: int) -> Vector2:
	return ((Vector2(cells_w, cells_h) * PITCH - Vector2(2.0, 2.0)) * _k).round() - Vector2(4.0, 4.0)

var _keys_shown := -1  # KeyMap.revision

## The places of the belt say the keys the player has set.
func follow_keys() -> void:
	if _keys_shown != KeyMap.revision:
		_say_keys()

func _say_keys() -> void:
	KeyMap.keys("")                  # they may still be unread
	_keys_shown = KeyMap.revision
	for i in BELT:
		var r: Rect2 = belt_slots[i].get_rect()
		belt_keys[i].text = KeyMap.on_plate("belt_%d" % (i + 1))
		UiLetters.write(belt_keys[i], Vector2(r.get_center().x, r.end.y + (5.5 + KEY.y / 2.0) * _k), 9.2 * _k, (KEY.x - 5.0) * _k)
	apply_belt(_belt)

func _write_gold() -> void:
	UiLetters.write(gold_label, Vector2(GOLD.get_center().x + 14.0, GOLD.get_center().y) * _k, 11.25 * _k, (GOLD.size.x - 56.0) * _k)


# --- the belt ----------------------------------------------------------------------------------------------------------------

func apply_belt(items: Array) -> void:
	_belt = items
	for i in BELT:
		var item: Dictionary = items[i] if i < items.size() and items[i] is Dictionary else {}
		var slot: UiSlot = belt_slots[i]
		var tex: Texture2D = IconProvider.belt_icon(bridge, item, i) if not item.is_empty() else null
		slot.set_icon(tex)
		var count := int(item.get("count", 0)) if tex != null else 0
		slot.set_count(count if count > 1 else 0)
		slot.count_label.add_theme_constant_override("outline_size", maxi(roundi(4.0 * _k), 3))
		UiLetters.write(slot.count_label, slot.size - Vector2(2.0, 6.5) * _k, 10.5 * _k, 0.0, HORIZONTAL_ALIGNMENT_RIGHT)
		slot.set_usable(bool(item.get("can_use", true)))
		var key := KeyMap.short("belt_%d" % (i + 1))
		if tex != null:
			slot.tooltip_text = "%s\n%s" % [str(item.get("name", "")), belt_action(item)]
			if key != "":
				slot.tooltip_text += "\n" + tr("[%s] Hotkey") % key
		else:
			slot.tooltip_text = KeyMap.title("belt_%d" % (i + 1)) + KeyMap.behind("belt_%d" % (i + 1))
	if _over[0] == &"belt":
		_tell_again()

## What a click on a thing in the belt does while the bag is open.
func belt_action(item: Dictionary) -> String:
	var type := int(item.get("type", 0))
	if type == 8:
		return tr("[LMB] Move\n[RMB] Read Scroll")
	if type == 9:
		return tr("[LMB] Move\n[RMB] Apply Oil")
	if type == 10 or "rune" in str(item.get("name", "")).to_lower():
		return tr("[LMB] Move\n[RMB] Inscribe Rune")
	return tr("[LMB] Move\n[RMB] Drink")

## A two-handed weapon is seen in the other hand's place too, in grey (owner, 2026-12-27).
func _in_both_hands() -> bool:
	return equip_items[HAND_RIGHT].is_empty() and str(equip_items[HAND_LEFT].get("place", "")) == "hands"

func apply(equipment: Array, backpack: Array, gold: int) -> void:
	apply_count += 1

	# Equipment: slot_id indexes equip_items/equip_slots directly.
	equip_items.clear()
	for i in 7:
		equip_items.append({})
	for it_v in equipment:
		var it: Dictionary = it_v
		var s: int = int(it.get("slot_id", -1))
		if s >= 0 and s < 7:
			equip_items[s] = it
	for i in 7:
		var eq: Dictionary = equip_items[i]
		var icon: Texture2D = null
		if not eq.is_empty():
			icon = IconProvider.item_icon(bridge, eq)
		equip_slots[i].set_icon(icon)
		equip_slots[i].set_usable(bool(eq.get("can_use", true)))
	if _in_both_hands():
		equip_slots[HAND_RIGHT].set_icon(IconProvider.grey(equip_slots[HAND_LEFT].icon))

	# Backpack: map every covered cell to its item's top-left cell, then position one overlay
	# per item across its footprint.
	for i in COLS * ROWS:
		cell_owner[i] = -1
	cell_items.clear()
	for ov in overlays:
		ov.visible = false
	for it_v in backpack:
		var it: Dictionary = it_v
		var cx: int = int(it.get("cell_x", 0))
		var cy: int = int(it.get("cell_y", 0))
		var cw: int = int(it.get("cell_w", 1))
		var ch: int = int(it.get("cell_h", 1))
		var top: int = cy * COLS + cx
		if top < 0 or top >= COLS * ROWS or cw <= 0 or ch <= 0:
			continue
		cell_items[top] = it
		for yy in range(ch):
			for xx in range(cw):
				var col: int = cx + xx
				if col >= COLS:
					continue
				var c: int = (cy + yy) * COLS + col
				if c >= 0 and c < COLS * ROWS:
					cell_owner[c] = top
		overlays[top].show_item(it, IconProvider.item_icon(bridge, it))
		_place(top)

	gold_picture.icon = IconProvider.item_icon(bridge, {"curs_id": GOLD_CURS})
	gold_label.text = tr("Gold") + ": " + _fmt(gold)
	_write_gold()
	_tell_again()

## Thousands separators: 1234 -> "1,234".
static func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	var digits := 0
	for i in range(s.length() - 1, -1, -1):
		var ch := s[i]
		if ch >= "0" and ch <= "9":
			digits += 1
		out = ch + out
		if digits > 0 and digits % 3 == 0 and i > 0:
			out = "," + out
	return out

func _targeting() -> bool:
	if bridge == null or not bridge.has_method("get_cursor_id"):
		return false
	var cid: int = int(bridge.get_cursor_id())
	return cid > 1 and cid < 12

func _on_cell_pressed(button: int, i: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		if bridge != null and bridge.has_method("click_inventory_slot"):
			var held := HeldThing.cells(bridge)
			if held != Vector2i.ZERO:
				var at := HeldThing.middle(HeldThing.corner(HeldThing.place_of(cells[i], cells[0], cells[COLS + 1]), held, Vector2i(COLS, ROWS)), held)
				i = at.y * COLS + at.x
			bridge.click_inventory_slot(1, i, Input.is_key_pressed(KEY_SHIFT), Input.is_key_pressed(KEY_CTRL))
		return
	if button == MOUSE_BUTTON_RIGHT:
		if _targeting():
			if bridge != null and bridge.has_method("cancel_targeting_cursor"):
				bridge.cancel_targeting_cursor()
			return
		var top: int = int(cell_owner[i])
		if top >= 0 and hud != null and hud.has_method("use_inventory_item"):
			hud.use_inventory_item(1, top, cell_items[top])

func _on_equip_pressed(button: int, i: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		if bridge != null and bridge.has_method("click_inventory_slot"):
			bridge.click_inventory_slot(0, i, Input.is_key_pressed(KEY_SHIFT), Input.is_key_pressed(KEY_CTRL))
	elif button == MOUSE_BUTTON_RIGHT:
		if _targeting():
			if bridge != null and bridge.has_method("cancel_targeting_cursor"):
				bridge.cancel_targeting_cursor()
			return
		var eq: Dictionary = equip_items[i]
		if not eq.is_empty() and hud != null and hud.has_method("use_inventory_item"):
			hud.use_inventory_item(0, i, eq)

# The slot under the mouse: when what lies in it changes there (identified, taken up, put down), its card is shown again.
var _over := [&"", -1]

func _is_over(inside: bool, where: StringName, i: int) -> void:
	if inside:
		_over = [where, i]
	elif _over == [where, i]:
		_over = [&"", -1]

func _tell_again() -> void:
	match _over[0]:
		&"cell": _on_cell_hovered(true, _over[1])
		&"worn": _on_equip_hovered(true, _over[1])
		&"belt": _on_belt_hovered(true, _over[1])

func _on_cell_hovered(inside: bool, i: int) -> void:
	_is_over(inside, &"cell", i)
	var top: int = int(cell_owner[i])
	if inside and top >= 0:
		item_hovered.emit(cell_items[top], cells[i].global_position)
	else:
		item_unhovered.emit()

func _on_equip_hovered(inside: bool, i: int) -> void:
	_is_over(inside, &"worn", i)
	var eq: Dictionary = equip_items[HAND_LEFT if i == HAND_RIGHT and _in_both_hands() else i]
	if inside and not eq.is_empty():
		item_hovered.emit(eq, equip_slots[i].global_position)
	else:
		item_unhovered.emit()

func _on_belt_hovered(inside: bool, i: int) -> void:
	_is_over(inside, &"belt", i)
	var item: Dictionary = _belt[i] if i < _belt.size() and _belt[i] is Dictionary else {}
	if inside and str(item.get("stats", "")) != "":
		item_hovered.emit(item, belt_slots[i].global_position)
	else:
		item_unhovered.emit()
