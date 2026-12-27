extends "res://scripts/ui/components/ui_side_panel.gd"
# R-5 new HUD: the inventory side panel — paperdoll equipment slots + the 10x4 backpack grid with
# one overlay TextureRect per cell so multi-cell items draw across their footprint. Data arrives
# from HudModel (inventory_changed -> apply()); every click is a queued bridge action, and apply()
# never reads the bridge and is never called from a click. All nodes are built once in _init();
# apply() only swaps properties.

const UiSlot = preload("res://scripts/ui/components/ui_slot.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")

const EQUIP_NAMES := ["Head", "Left ring", "Right ring", "Amulet", "Left hand", "Right hand", "Chest"]
const HAND_LEFT := 4
const HAND_RIGHT := 5
const CELL := 34.0

signal item_hovered(item: Dictionary, at: Vector2)
signal item_unhovered

var model = null
var bridge = null
var hud = null

var equip_slots: Array = []      # 7 UiSlots, index == EQUIP_NAMES order
var equip_items: Array = []      # 7 Dictionaries, {} when the slot is empty
var cells: Array = []            # 40 UiSlots, index y*10+x
var cell_owner: Array = []       # 40 ints: -1, else the top-left cell index of the covering item
var cell_items: Dictionary = {}  # top-left cell index -> item Dictionary
var overlays: Array = []         # 40 TextureRects, one per possible top-left cell, children of grid

var gold_label: Label
var apply_count := 0

func _init() -> void:
	super()   # builds the side panel frame (title row, content box) first
	title = "Inventory"
	custom_minimum_size = Vector2(10.0 * CELL + 9.0 * 2.0 + 28.0, 0.0)

	for i in 7:
		equip_slots.append(null)
		equip_items.append({})
	for i in 40:
		cell_owner.append(-1)

	_build_paperdoll()
	_build_grid()

	gold_label = Label.new()
	gold_label.add_theme_font_override("font", UiTheme.font())
	gold_label.add_theme_font_size_override("font_size", 14)
	gold_label.add_theme_color_override("font_color", UiTheme.COUNT_TEXT)
	gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_label.focus_mode = Control.FOCUS_NONE
	content.add_child(gold_label)

	visibility_changed.connect(_on_visibility_changed)

func _build_paperdoll() -> void:
	var doll := Control.new()
	var doll_w := 10.0 * CELL + 18.0
	var doll_h := 3.0 * CELL * 1.6
	doll.custom_minimum_size = Vector2(doll_w, doll_h)
	doll.focus_mode = Control.FOCUS_NONE
	content.add_child(doll)

	var w2 := 2.0 * CELL
	var h3 := 3.0 * CELL
	var head_x := (doll_w - w2) * 0.5

	# Hands and chest first, the head last so it layers over the chest's top edge (paperdoll look).
	_add_equip_slot(doll, 4, 10.0, 0.0, w2, h3)                        # Left hand, 2x3
	_add_equip_slot(doll, 5, doll_w - w2 - 10.0, 0.0, w2, h3)          # Right hand, 2x3
	_add_equip_slot(doll, 6, head_x, doll_h - h3, w2, h3)              # Chest, 2x3, centre
	_add_equip_slot(doll, 1, 10.0, h3 + 6.0, CELL, CELL)               # Left ring under the left hand
	_add_equip_slot(doll, 2, doll_w - CELL - 10.0, h3 + 6.0, CELL, CELL)  # Right ring under the right hand
	_add_equip_slot(doll, 0, head_x, 0.0, w2, w2)                      # Head, 2x2, top centre
	_add_equip_slot(doll, 3, head_x + w2 + 8.0, 8.0, CELL, CELL)       # Amulet, right of the head

func _add_equip_slot(parent: Control, index: int, x: float, y: float, w: float, h: float) -> void:
	var slot := UiSlot.new()
	slot.custom_minimum_size = Vector2(w, h)
	slot.position = Vector2(x, y)
	slot.size = Vector2(w, h)
	slot.set_key_label("")
	slot.tooltip_text = EQUIP_NAMES[index]
	slot.pressed.connect(_on_equip_pressed.bind(index))
	slot.hovered.connect(_on_equip_hovered.bind(index))
	parent.add_child(slot)
	equip_slots[index] = slot

func _build_grid() -> void:
	var grid := Control.new()
	grid.custom_minimum_size = Vector2(10.0 * CELL + 9.0 * 2.0, 4.0 * CELL + 3.0 * 2.0)
	grid.focus_mode = Control.FOCUS_NONE
	content.add_child(grid)

	for cy in 4:
		for cx in 10:
			var i: int = cy * 10 + cx
			var slot := UiSlot.new()
			slot.custom_minimum_size = Vector2(CELL, CELL)
			slot.position = Vector2(cx * (CELL + 2.0), cy * (CELL + 2.0))
			slot.size = Vector2(CELL, CELL)
			slot.pressed.connect(_on_cell_pressed.bind(i))
			slot.hovered.connect(_on_cell_hovered.bind(i))
			grid.add_child(slot)
			cells.append(slot)

	# Overlays come after the cells so they draw on top of them.
	for i in 40:
		var ov := TextureRect.new()
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ov.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ov.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ov.visible = false
		ov.focus_mode = Control.FOCUS_NONE
		grid.add_child(ov)
		overlays.append(ov)

func bind(m, b, h) -> void:
	model = m
	bridge = b
	hud = h
	model.inventory_changed.connect(apply)
	model.want(&"inventory", is_visible_in_tree() or visible)

func _on_visibility_changed() -> void:
	if model != null:
		model.want(&"inventory", visible)
	if not visible:
		item_unhovered.emit()

var _k := 1.0          # ui_scale.gd's factor

## Puts the pictures of the things over their cells, `k` times as large as they were built.
func place_items(k: float) -> void:
	_k = k
	for top: int in cell_items:
		_place(top)

func _place(top: int) -> void:
	var it: Dictionary = cell_items[top]
	var room := Vector2(int(it.get("cell_w", 1)), int(it.get("cell_h", 1)))
	overlays[top].position = Vector2(top % 10, top / 10) * (CELL + 2.0) * _k
	overlays[top].size = (room * (CELL + 2.0) - Vector2(2.0, 2.0)) * _k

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
		equip_slots[HAND_RIGHT].set_icon(IconProvider.grey(equip_slots[HAND_LEFT].icon_rect.texture))

	# Backpack: map every covered cell to its item's top-left cell, then position one overlay
	# per item across its footprint.
	for i in 40:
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
		var top: int = cy * 10 + cx
		if top < 0 or top >= 40 or cw <= 0 or ch <= 0:
			continue
		cell_items[top] = it
		for yy in range(ch):
			for xx in range(cw):
				var col: int = cx + xx
				if col >= 10:
					continue
				var c: int = (cy + yy) * 10 + col
				if c >= 0 and c < 40:
					cell_owner[c] = top
		var overlay: TextureRect = overlays[top]
		var tex: Texture2D = IconProvider.item_icon(bridge, it)
		overlay.texture = tex
		_place(top)
		overlay.modulate = Color(1, 1, 1) if bool(it.get("can_use", true)) else Color(1, 0.35, 0.35)
		overlay.visible = tex != null

	# Cell tint follows the covering item's quality; nothing is highlighted here.
	for i in 40:
		cells[i].set_highlight(false)
		var tint := Color(1, 1, 1)
		var owner_idx: int = int(cell_owner[i])
		if owner_idx >= 0 and cell_items.has(owner_idx):
			var owner_item: Dictionary = cell_items[owner_idx]
			var q: int = int(owner_item.get("quality", 0))
			if q == 1:
				tint = Color(0.75, 0.85, 1.0)
			elif q == 2:
				tint = Color(1.0, 0.92, 0.7)
		cells[i].modulate = tint

	gold_label.text = tr("Gold") + ": " + _fmt(gold)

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

func _on_cell_hovered(inside: bool, i: int) -> void:
	var top: int = int(cell_owner[i])
	if inside and top >= 0:
		item_hovered.emit(cell_items[top], cells[i].global_position)
	else:
		item_unhovered.emit()

func _on_equip_hovered(inside: bool, i: int) -> void:
	var eq: Dictionary = equip_items[HAND_LEFT if i == HAND_RIGHT and _in_both_hands() else i]
	if inside and not eq.is_empty():
		item_hovered.emit(eq, equip_slots[i].global_position)
	else:
		item_unhovered.emit()