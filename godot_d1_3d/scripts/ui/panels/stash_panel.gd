extends "res://scripts/ui/components/ui_side_panel.gd"
# R-5 new HUD: the stash side panel — page navigation, the 10x10 stash grid with one overlay
# TextureRect per cell (multi-cell items draw across their footprint) and the withdraw-gold row.
# Data arrives from HudModel (stash_changed -> apply()); every click is a queued bridge action, and
# apply() never reads the bridge and is never called from a click. All nodes are built once in
# _init(); apply() only swaps properties.

const UiSlot = preload("res://scripts/ui/components/ui_slot.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")

const CELL := 30.0
const GRID := 10

signal item_hovered(item: Dictionary, at: Vector2)
signal item_unhovered

var model = null
var bridge = null

var cells: Array = []            # 100 UiSlots, index y*10+x
var cell_owner: Array = []       # 100 ints: -1, else the top-left cell index of the covering item
var cell_items: Dictionary = {}  # top-left cell index -> item Dictionary
var overlays: Array = []         # 100 TextureRects, one per possible top-left cell, children of grid

var page_label: Label
var gold_label: Label
var prev_button: Button
var next_button: Button
var prev10_button: Button
var next10_button: Button
var withdraw_button: Button

var stash_gold := 0
var apply_count := 0

func _init() -> void:
	super()   # builds the side panel frame (title row, content box) first
	title = "Stash"
	custom_minimum_size = Vector2(GRID * CELL + (GRID - 1) * 2.0 + 28.0, 0.0)

	for i in 100:
		cell_owner.append(-1)

	# Page navigation row.
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 4)
	nav.focus_mode = Control.FOCUS_NONE
	content.add_child(nav)

	prev10_button = _make_nav_button("«")
	prev10_button.pressed.connect(_page.bind(-10))
	nav.add_child(prev10_button)

	prev_button = _make_nav_button("‹")
	prev_button.pressed.connect(_page.bind(-1))
	nav.add_child(prev_button)

	page_label = Label.new()
	page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_label.add_theme_font_override("font", UiTheme.font())
	page_label.add_theme_font_size_override("font_size", 14)
	page_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_label.focus_mode = Control.FOCUS_NONE
	nav.add_child(page_label)

	next_button = _make_nav_button("›")
	next_button.pressed.connect(_page.bind(1))
	nav.add_child(next_button)

	next10_button = _make_nav_button("»")
	next10_button.pressed.connect(_page.bind(10))
	nav.add_child(next10_button)

	_build_grid()

	# Bottom row: stash gold + withdraw.
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 6)
	bottom.focus_mode = Control.FOCUS_NONE
	content.add_child(bottom)

	gold_label = Label.new()
	gold_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gold_label.add_theme_font_override("font", UiTheme.font())
	gold_label.add_theme_font_size_override("font_size", 14)
	gold_label.add_theme_color_override("font_color", UiTheme.COUNT_TEXT)
	gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_label.focus_mode = Control.FOCUS_NONE
	bottom.add_child(gold_label)

	withdraw_button = Button.new()
	withdraw_button.text = "Withdraw gold"
	withdraw_button.add_theme_color_override("font_color", UiTheme.TEXT)
	withdraw_button.focus_mode = Control.FOCUS_NONE
	withdraw_button.pressed.connect(_withdraw)
	bottom.add_child(withdraw_button)

	visibility_changed.connect(_on_visibility_changed)

func _make_nav_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(32, 28)
	btn.add_theme_color_override("font_color", UiTheme.TEXT)
	# The arrows draw in DejaVu Sans (the UI font's first fallback, ui_font_fallbacks.gd), all four alike.
	btn.add_theme_font_override("font", _arrow_font())
	btn.focus_mode = Control.FOCUS_NONE
	return btn

static var _arrow_font_cache: SystemFont = null
static func _arrow_font() -> SystemFont:
	if _arrow_font_cache == null:
		_arrow_font_cache = SystemFont.new()
		_arrow_font_cache.font_names = PackedStringArray(["DejaVu Sans"])
	return _arrow_font_cache

func _build_grid() -> void:
	var grid := Control.new()
	var gw := GRID * CELL + (GRID - 1) * 2.0
	grid.custom_minimum_size = Vector2(gw, gw)
	grid.focus_mode = Control.FOCUS_NONE
	content.add_child(grid)

	for cy in GRID:
		for cx in GRID:
			var i: int = cy * GRID + cx
			var slot := UiSlot.new()
			slot.custom_minimum_size = Vector2(CELL, CELL)
			slot.position = Vector2(cx * (CELL + 2.0), cy * (CELL + 2.0))
			slot.size = Vector2(CELL, CELL)
			slot.pressed.connect(_on_cell_pressed.bind(i))
			slot.hovered.connect(_on_cell_hovered.bind(i))
			grid.add_child(slot)
			cells.append(slot)

	# Overlays come after the cells so they draw on top of them.
	for i in 100:
		var ov := TextureRect.new()
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ov.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ov.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ov.visible = false
		ov.focus_mode = Control.FOCUS_NONE
		grid.add_child(ov)
		overlays.append(ov)

func bind(m, b) -> void:
	model = m
	bridge = b
	model.stash_changed.connect(apply)
	model.want(&"stash", visible)

func _on_visibility_changed() -> void:
	if model != null:
		model.want(&"stash", visible)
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
	overlays[top].position = Vector2(top % GRID, top / GRID) * (CELL + 2.0) * _k
	overlays[top].size = (room * (CELL + 2.0) - Vector2(2.0, 2.0)) * _k

func apply(info: Dictionary, items: Array) -> void:
	apply_count += 1

	# Page and gold header. The bridge reports the page 1-based (render_bridge.cpp GetStashInfo:
	# Stash.GetPage() + 1); the label shows it as-is — adding 1 here double-incremented it ("Page 101 / 100").
	var page: int = int(info.get("page", 0))
	var total: int = int(info.get("total_pages", 1))
	stash_gold = int(info.get("gold", 0))
	page_label.text = tr("Page %d / %d") % [page, total]
	gold_label.text = tr("Gold") + ": " + _fmt(stash_gold)
	withdraw_button.disabled = stash_gold <= 0

	# Grid: map every covered cell to its item's top-left cell, then position one overlay
	# per item across its footprint.
	for i in 100:
		cell_owner[i] = -1
	cell_items.clear()
	for ov in overlays:
		ov.visible = false
	for it_v in items:
		var it: Dictionary = it_v
		var cx: int = int(it.get("cell_x", 0))
		var cy: int = int(it.get("cell_y", 0))
		var cw: int = int(it.get("cell_w", 1))
		var ch: int = int(it.get("cell_h", 1))
		var top: int = cy * GRID + cx
		if top < 0 or top >= 100 or cw <= 0 or ch <= 0:
			continue
		cell_items[top] = it
		for yy in range(ch):
			for xx in range(cw):
				var col: int = cx + xx
				if col >= GRID:
					continue
				var c: int = (cy + yy) * GRID + col
				if c >= 0 and c < 100:
					cell_owner[c] = top
		var overlay: TextureRect = overlays[top]
		var tex: Texture2D = IconProvider.item_icon(bridge, it)
		overlay.texture = tex
		_place(top)
		overlay.modulate = Color(1, 1, 1) if bool(it.get("can_use", true)) else Color(1, 0.35, 0.35)
		overlay.visible = tex != null

	# Cell tint follows the covering item's quality; nothing is highlighted here.
	for i in 100:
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

func _page(d: int) -> void:
	# Queued bridge action only; the model re-delivers via stash_changed. No refresh here.
	if bridge != null and bridge.has_method("stash_change_page"):
		bridge.stash_change_page(d)

func _withdraw() -> void:
	if stash_gold <= 0 or bridge == null:
		return
	if bridge.has_method("gold_dialog_open_withdraw"):
		# R-5b decision 6: the typed-amount dialog — Enter confirms, Esc cancels, and the engine
		# clamps the amount to the stash's gold (GoldWithdrawSetInputValue).
		bridge.gold_dialog_open_withdraw()
	elif bridge.has_method("stash_withdraw_gold"):
		bridge.stash_withdraw_gold(stash_gold) # old-.so safety: the take-all path stays reachable

func _targeting() -> bool:
	if bridge == null or not bridge.has_method("get_cursor_id"):
		return false
	var cid: int = int(bridge.get_cursor_id())
	return cid > 1 and cid < 12

func _on_cell_pressed(button: int, i: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		if bridge != null and bridge.has_method("click_stash_slot"):
			bridge.click_stash_slot(i, Input.is_key_pressed(KEY_SHIFT), Input.is_key_pressed(KEY_CTRL))
		return
	if button == MOUSE_BUTTON_RIGHT:
		if _targeting():
			if bridge != null and bridge.has_method("cancel_targeting_cursor"):
				bridge.cancel_targeting_cursor()
			return
		var top: int = int(cell_owner[i])
		if top >= 0 and bridge != null and bridge.has_method("click_stash_slot"):
			# Quick transfer to the backpack, as the old stash panel did.
			bridge.click_stash_slot(top, false, true)

func _on_cell_hovered(inside: bool, i: int) -> void:
	var top: int = int(cell_owner[i])
	if inside and top >= 0:
		item_hovered.emit(cell_items[top], cells[i].global_position)
	else:
		item_unhovered.emit()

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