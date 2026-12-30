extends PanelContainer
## R-5b row-menu modal dialog — store, talk, game menu and death restart, in the new HUD style
## (UiTheme chrome). Ported from scenes/modals/native_modal_layer.gd before its retirement
## in Task 3b; the values test_task54 asserts (9-row Griswold list, scroll minimums, button texts)
## are kept here.
##
## Data rule: this panel never reads the bridge. apply(payload) receives everything HudModel.poll
## collected; `bridge` is held only for mutations (select_modal_item on hover/selection).

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const ItemTooltip = preload("res://scripts/ui/components/ui_item_tooltip.gd")
const UiScale = preload("res://scripts/ui/ui_scale.gd")

signal row_pressed(idx: int)
signal row_hovered(idx: int)
signal page_scrolled(items_on: int)

var bridge = null
var title_label: Label
var gold_label: Label
# Owner 2026-12-09: with a scroll bar the store list was too narrow; 480 -> 620, and every row stops ROWS_BAR_ROOM
# short of the right edge so the bar never covers it.
const ROWS_W := 620.0
const ROWS_BAR_ROOM := 28.0
var rows_scroll: ScrollContainer
var rows_container: VBoxContainer
var row_controls: Array = []
# A shop list shows PAGE_ITEMS items at a time; the engine holds the rest. The bar says where the list is.
const PAGE_ITEMS := 4
var page_bar: HBoxContainer
var page_label: Label
var previous_button: Button
var next_button: Button
var _page_first := 0
var _page_max := 0

var _death_style := StyleBoxEmpty.new()
var _panel_style := UiTheme.panel_style()
var _dead := false

func set_bridge(b) -> void:
	bridge = b

func _init() -> void:
	name = "RowMenuPanel"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	add_theme_stylebox_override("panel", _panel_style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("v_separation", 12)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(vbox)

	title_label = Label.new()
	title_label.custom_minimum_size = Vector2(400, 36)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.add_theme_font_override("font", UiTheme.font())
	title_label.add_theme_font_size_override("font_size", 20)
	title_label.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(title_label)

	var separator := ColorRect.new()
	separator.color = UiTheme.GOLD
	separator.custom_minimum_size = Vector2(0, 1)
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(separator)

	gold_label = Label.new()
	gold_label.custom_minimum_size = Vector2(400, 24)
	gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gold_label.add_theme_font_override("font", UiTheme.font())
	gold_label.add_theme_font_size_override("font_size", 15)
	gold_label.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	gold_label.visible = false
	gold_label.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(gold_label)

	# The rows live in a ScrollContainer so long menus (stores, the quest list) stay reachable
	# with the wheel and never overflow the screen (test_task54's >= 360 / >= 200 minimums).
	rows_scroll = ScrollContainer.new()
	rows_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows_scroll.custom_minimum_size = Vector2(ROWS_W, 42)
	rows_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	rows_scroll.follow_focus = true
	rows_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(rows_scroll)

	rows_container = VBoxContainer.new()
	rows_container.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN   # rows keep their ROWS_W - ROWS_BAR_ROOM width: the bar has its own strip
	rows_container.add_theme_constant_override("v_separation", 8)
	rows_container.mouse_filter = Control.MOUSE_FILTER_PASS
	rows_scroll.add_child(rows_container)

	page_bar = HBoxContainer.new()
	page_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	page_bar.add_theme_constant_override("separation", 18)
	page_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	page_bar.visible = false
	vbox.add_child(page_bar)
	previous_button = _page_button("Previous", -PAGE_ITEMS)
	page_label = Label.new()
	page_label.custom_minimum_size = Vector2(140, 0)
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_label.add_theme_font_override("font", UiTheme.font())
	page_label.add_theme_font_size_override("font_size", 14)
	page_label.add_theme_color_override("font_color", UiTheme.KEY_TEXT)
	page_bar.add_child(page_label)
	next_button = _page_button("Next", PAGE_ITEMS)

func _page_button(text: String, items_on: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(120, 34)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(page_scrolled.emit.bind(items_on))
	page_bar.add_child(b)
	return b

## True while the list has more items than its page shows.
func has_pages() -> bool:
	return _page_max > 0

func can_scroll(items_on: int) -> bool:
	return has_pages() and (_page_first < _page_max if items_on > 0 else _page_first > 0)

# The rows' own scroll container takes the wheel first; at its end the list moves on.
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	var on := 0
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		on = 1
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
		on = -1
	if on != 0 and can_scroll(on):
		page_scrolled.emit(on)

func _apply_page(page: Dictionary) -> void:
	_page_first = int(page.get("first", 0))
	_page_max = int(page.get("max", 0))
	page_bar.visible = has_pages()
	page_label.text = tr("%d - %d of %d") % [_page_first + 1, _page_first + PAGE_ITEMS, _page_max + PAGE_ITEMS]
	previous_button.disabled = not can_scroll(-1)
	next_button.disabled = not can_scroll(1)

func apply(payload: Dictionary) -> void:
	_apply_chrome(bool(payload.get("dead", false)), bool(payload.get("hellfire", false)), int(payload.get("mtype", 0)))
	var store_gold := int(payload.get("store_gold", -1))
	if store_gold >= 0:
		gold_label.visible = true
		gold_label.text = tr("Your Gold: %s") % _format_number(store_gold)
	else:
		gold_label.visible = false
	_apply_page(payload.get("page", {}))
	_build_rows(payload.get("items", []), int(payload.get("sel", -1)))

## Title and panel chrome (ported from the old _set_title/_build_rows): the death screen keeps its
## own styling and yields visually to the engine's death overlay; talk menus (mtype 2) leave the
## title empty — the engine's first non-selectable row carries the speaker (the payload has no
## talker field and this panel must not read get_qtext_title).
func _apply_chrome(dead: bool, hellfire: bool, mtype: int) -> void:
	_dead = dead
	if dead:
		title_label.text = "HELLFIRE" if hellfire else "DIABLO"
		UiScale.put(title_label, &"font_size", 34)
		title_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.12, 1.0))
		add_theme_stylebox_override("panel", _death_style)
	else:
		title_label.text = "Game Menu" if mtype == 1 else ""
		UiScale.put(title_label, &"font_size", 20)
		title_label.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
		add_theme_stylebox_override("panel", _panel_style)

func select_row(idx: int) -> void:
	if bridge != null and bridge.has_method("select_modal_item"):
		bridge.select_modal_item(idx)
	ensure_row_visible(idx)

func ensure_row_visible(idx: int) -> void:
	if rows_scroll != null and idx >= 0 and idx < row_controls.size():
		var ctrl := row_controls[idx] as Control
		if ctrl != null:
			rows_scroll.ensure_control_visible(ctrl)

func _build_rows(items: Array, sel: int) -> void:
	for c in row_controls:
		c.queue_free()
	row_controls.clear()

	var visible_idx := 0
	var is_first_row := true
	for d in items:
		var item_idx := visible_idx
		visible_idx += 1
		var text := str(d.get("text", ""))
		var enabled := bool(d.get("enabled", true))
		var selectable := bool(d.get("selectable", true))
		var price := int(d.get("price", 0))

		if not selectable:
			# A first non-selectable row identical to the title repeats it — skip.
			if is_first_row and text.strip_edges() == title_label.text.strip_edges():
				is_first_row = false
				continue
			is_first_row = false
			# Header or prompt (e.g. "The Town Elder", "Would you like to:").
			var lbl := Label.new()
			lbl.name = "HeaderLabel"
			lbl.text = text
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			# Owner 2026-12-09: an item's stat line ("Armor: 3  Dur: 12/12, no required attributes") was wider than
			# the list, widened it past the scroll bar and the bar slid over the rows. It wraps instead.
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.custom_minimum_size = Vector2(ROWS_W - ROWS_BAR_ROOM, 0)
			lbl.add_theme_font_override("font", UiTheme.font())
			lbl.add_theme_color_override("font_color", ItemTooltip.COLOR_MAGIC if d.get("power", false) else UiTheme.KEY_TEXT)
			lbl.add_theme_font_size_override("font_size", 14)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rows_container.add_child(lbl)
			row_controls.append(lbl)
		else:
			is_first_row = false
			var btn := Button.new()
			btn.name = "MenuItem_%d" % item_idx
			btn.custom_minimum_size = Vector2(ROWS_W - ROWS_BAR_ROOM, 42)
			btn.mouse_filter = Control.MOUSE_FILTER_STOP
			btn.focus_mode = Control.FOCUS_NONE
			# --- styling (death keeps the old screen's look; the rest is the shared theme) ---
			if _dead:
				btn.add_theme_stylebox_override("normal", _death_style)
				btn.add_theme_stylebox_override("hover", _death_style)
				btn.add_theme_stylebox_override("pressed", _death_style)
				btn.add_theme_stylebox_override("disabled", _death_style)
				btn.add_theme_font_size_override("font_size", 20)
			else:
				btn.add_theme_font_size_override("font_size", 16)
				if not enabled:
					btn.disabled = true
					btn.add_theme_color_override("font_color", Color(0.42, 0.42, 0.45, 1.0))
					btn.add_theme_color_override("font_disabled_color", Color(0.35, 0.35, 0.38, 1.0))
				else:
					btn.add_theme_color_override("font_color", UiTheme.TEXT)
					btn.add_theme_color_override("font_hover_color", UiTheme.GOLD_ACTIVE)
					if item_idx == sel:
						var lit := UiTheme.button_selected_style()
						for state: String in ["normal", "hover", "pressed"]:        # the mouse lies on it most of the time
							btn.add_theme_stylebox_override(state, lit)
						btn.add_theme_color_override("font_color", Color.WHITE)
						btn.add_theme_color_override("font_hover_color", Color.WHITE)
			btn.pressed.connect(row_pressed.emit.bind(item_idx))
			btn.mouse_entered.connect(row_hovered.emit.bind(item_idx))
			# --- text / price layout ---
			if _dead:
				btn.text = ("⛤  %s  ⛤" % text.to_upper()) if (item_idx == sel and enabled) else text.to_upper()
				if not enabled:
					btn.disabled = true
					btn.add_theme_color_override("font_disabled_color", Color(0.42, 0.36, 0.30, 0.7))
			elif price > 0:
				# Store rows: the name expands, the price sits right-aligned as "N Gold".
				btn.text = ""
				var hbox := HBoxContainer.new()
				hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				hbox.offset_left = 16
				hbox.offset_right = -16
				hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var name_lbl := Label.new()
				name_lbl.text = text
				name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				name_lbl.add_theme_font_size_override("font_size", 15)
				if not enabled:
					name_lbl.add_theme_color_override("font_color", Color(0.42, 0.42, 0.45, 1.0))
				elif item_idx == sel:
					name_lbl.add_theme_color_override("font_color", Color.WHITE)
				else:
					name_lbl.add_theme_color_override("font_color", UiTheme.TEXT)
				hbox.add_child(name_lbl)
				var price_lbl := Label.new()
				price_lbl.text = tr("%s Gold") % _format_number(price)
				price_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				price_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				price_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				price_lbl.add_theme_font_size_override("font_size", 15)
				price_lbl.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE if enabled else Color(0.5, 0.45, 0.3, 1.0))
				hbox.add_child(price_lbl)
				btn.add_child(hbox)
			else:
				btn.text = text
			rows_container.add_child(btn)
			row_controls.append(btn)

	# Scroll height: the sum of the row heights so tall menus scroll instead of overflowing
	# (the old layer's formula, kept so test_task54's minimums hold).
	var target_h := 0.0
	for ctrl in row_controls:
		if ctrl is Control:
			var ch := (ctrl as Control).custom_minimum_size.y
			if ch <= 0.0:
				ch = 42.0
			target_h += ch + 8.0 # v_separation
	if target_h > 0.0:
		target_h -= 8.0 # no trailing separation
	UiScale.put(rows_scroll, &"minimum", Vector2(ROWS_W, clampf(target_h, 42.0, 360.0)))
	UiScale.fit(self, float(get_meta(UiScale.FACTOR, 1.0)))      # the new rows

## Thousands separators, as the engine's FormatInteger (and the old layer) draw them.
func _format_number(n: int) -> String:
	var s := str(n)
	var res := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		res = s[i] + res
		cnt += 1
		if cnt % 3 == 0 and i > 0:
			res = "," + res
	return res