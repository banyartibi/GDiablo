extends Control
## R-5b modal system root: routes the HudModel "modal" topic to exactly one of the four centered
## dialogs (row menu, qtext, options, gold) and ports the old modal layer's keyboard handling and
## options state machine (native_modal_layer.gd _process :997-1104, _unhandled_key_input
## :1105-1186, options :406-450) before its retirement in Task 3b.
##
## Signals drive everything — there are NO bridge reads here or in the panels (the data rule:
## reads happen only in HudModel.poll); `bridge` is held for mutations only. The only per-frame
## work is the options-close poll cap.
##
## ROUTE_* values must equal hud_model.gd's MODAL_ROUTE_* constants (both files carry the note).

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const UiScale = preload("res://scripts/ui/ui_scale.gd")
const RowMenuPanel = preload("res://scripts/ui/panels/row_menu_panel.gd")
const QTextPanel = preload("res://scripts/ui/panels/qtext_panel.gd")
const OptionsPanel = preload("res://scripts/ui/panels/options_panel.gd")
const GoldDialogPanel = preload("res://scripts/ui/panels/gold_dialog_panel.gd")

const ROUTE_NONE := 0
const ROUTE_ROW_MENU := 1
const ROUTE_QTEXT := 2
const ROUTE_GOLD := 3

const OPTIONS_CLOSE_POLL_CAP := 60   # frames to wait for the engine to leave its own options screen

var bridge = null
var model = null
var brightness_host = null     # bridge_receiver.gd, for the options

var row_menu_panel = null
var qtext_panel = null
var options_panel = null
var gold_dialog_panel = null
var shop_panel = null          # the phone's; on the PC a shop's list is rows

var current_route := ROUTE_NONE
var current_payload := {}
var current_goods := {}        # HudModel's store_changed
var current_items: Array = []
var current_sel := -1

var _options_open := false
var _options_closing := false   # waiting for the engine to leave its own options screen (flow B)
var _closing_frames := 0

func set_bridge(b, m) -> void:
	bridge = b
	model = m
	if model != null:
		model.want(&"modal", true)
		if not model.modal_changed.is_connected(_on_modal_changed):
			model.modal_changed.connect(_on_modal_changed)
		_listen_for_goods()
	_forward_bridge()

func set_brightness_host(host) -> void:
	brightness_host = host
	if options_panel != null:
		options_panel.set_brightness_host(host)

func _init() -> void:
	# Built in _init like the other HUD UI (ui_side_panel, hud_root): the engine-free suites add
	# this node under a SceneTree script root, where _ready never fires.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE   # the panels stop mouse themselves; the root never blocks the world
	if theme == null:
		theme = UiTheme.make_theme()             # Task 1's lesson: buttons need the shared chrome to stay visible
	visible = false

	row_menu_panel = RowMenuPanel.new()
	row_menu_panel.visible = false
	row_menu_panel.row_pressed.connect(_on_row_pressed)
	row_menu_panel.row_hovered.connect(_on_row_hovered)
	row_menu_panel.page_scrolled.connect(_on_page_scrolled)
	add_child(row_menu_panel)

	qtext_panel = QTextPanel.new()
	qtext_panel.visible = false
	qtext_panel.dismiss_requested.connect(_on_qtext_dismiss)
	add_child(qtext_panel)

	options_panel = OptionsPanel.new()          # hidden in its own _init
	options_panel.close_requested.connect(_on_options_close_requested)
	add_child(options_panel)

	gold_dialog_panel = GoldDialogPanel.new()
	gold_dialog_panel.visible = false
	gold_dialog_panel.confirm_requested.connect(_on_gold_confirm)
	gold_dialog_panel.cancel_requested.connect(_on_gold_cancel)
	add_child(gold_dialog_panel)
	resized.connect(_fit_panels)

	_forward_bridge()

# The PC's panels grow with the picture; the phone's have their own measure.
func _fit_panels() -> void:
	if shop_panel == null:
		for panel: Control in [row_menu_panel, qtext_panel, options_panel, gold_dialog_panel]:
			UiScale.fit(panel, UiScale.of(size))

## Other panels for the engine's rows, speeches and gold questions: the phone's (scripts/ui/touch/). They take the same
## apply() calls and answer with the same signals; `leave_requested` is their cross. `shop` shows a townsman's whole list,
## `options` stands for options_panel.gd.
func use_panels(rows: Control, text: Control, gold: Control, shop: Control, options: Control) -> void:
	for old: Control in [row_menu_panel, qtext_panel, gold_dialog_panel, options_panel]:
		old.queue_free()
	row_menu_panel = rows
	qtext_panel = text
	gold_dialog_panel = gold
	shop_panel = shop
	options_panel = options
	options.close_requested.connect(_on_options_close_requested)
	rows.row_pressed.connect(_on_row_pressed)
	rows.leave_requested.connect(_leave_rows)
	text.dismiss_requested.connect(_on_qtext_dismiss)
	gold.confirm_requested.connect(_on_gold_confirm)
	gold.cancel_requested.connect(_on_gold_cancel)
	shop.dealt.connect(func(index: int): bridge.store_deal(index))
	shop.leave_requested.connect(_leave_rows)
	for panel: Control in [rows, text, gold, shop, options]:
		panel.visible = false
		add_child(panel)
	_listen_for_goods()
	_forward_bridge()

# Only the phone's shop asks for whole lists. The panels come before the bridge or after it.
func _listen_for_goods() -> void:
	if shop_panel != null and model != null:
		model.want(&"store", true)
		if not model.store_changed.is_connected(_on_store_changed):
			model.store_changed.connect(_on_store_changed)

## set_bridge may run before or after _ready; the panels need the bridge for their mutations.
func _forward_bridge() -> void:
	for panel in [row_menu_panel, qtext_panel, options_panel, gold_dialog_panel]:
		if panel != null and panel.has_method("set_bridge"):
			panel.set_bridge(bridge)

# --- routing (signal-driven; no polling) ---

func _on_modal_changed(kind: int, payload: Dictionary) -> void:
	if _options_closing:
		# Flow B: keep the panel up until the engine actually left its own options screen.
		_store(kind, payload)
		if not (kind == ROUTE_ROW_MENU and _items_contain(payload.get("items", []), "Previous Menu")):
			_finalize_options_close()
		return
	if _options_open:
		# The options panel stays up across menu updates; the route applies when it closes.
		_store(kind, payload)
		return
	_store(kind, payload)
	_apply_route()
	# Flow B: a FRESH payload with the engine's own options screen up (mtype 1 + "Previous Menu")
	# opens the native panel. Checked here, not in _apply_route, so the close cap's finalize
	# (which re-applies the stored route) stays closed until the menu items actually change —
	# the old layer re-opened immediately and could loop the user through 60-frame waits.
	if current_route == ROUTE_ROW_MENU and not _options_open \
			and int(current_payload.get("mtype", 0)) == 1 and _items_contain(current_items, "Previous Menu"):
		_open_options()

func _on_store_changed(goods: Dictionary) -> void:
	current_goods = goods
	if current_route == ROUTE_ROW_MENU and visible and not _options_open and not _options_closing:
		_apply_route()

func _store(kind: int, payload: Dictionary) -> void:
	current_route = kind
	current_payload = payload
	if kind == ROUTE_ROW_MENU:
		current_items = payload.get("items", [])
		current_sel = int(payload.get("sel", -1))

func _apply_route() -> void:
	var trading: bool = shop_panel != null and current_route == ROUTE_ROW_MENU and not current_goods.is_empty() and not current_items.is_empty()
	if shop_panel != null:
		if trading:
			shop_panel.apply(current_goods, str(current_items[0].get("text", "")), int(current_payload.get("store_gold", 0)))
		shop_panel.visible = trading
	row_menu_panel.visible = false
	qtext_panel.visible = false
	gold_dialog_panel.visible = false
	options_panel.visible = false
	match current_route:
		ROUTE_ROW_MENU:
			if (current_payload.get("items", []) as Array).is_empty():
				# Review Focus: a modal with no rows (an engine-internal state) never blocks the
				# world — everything stays hidden, exactly like the old layer's item_count == 0.
				_reset_options_state()
				visible = false
				return
			if not trading:
				row_menu_panel.apply(current_payload)
				row_menu_panel.visible = true
			visible = true
		ROUTE_QTEXT:
			qtext_panel.apply(str(current_payload.get("title", "")), current_payload.get("lines", []))
			qtext_panel.visible = true
			visible = true
		ROUTE_GOLD:
			gold_dialog_panel.apply(current_payload)
			gold_dialog_panel.visible = true
			visible = true
		_:
			_reset_options_state()
			visible = false

func _items_contain(items: Array, text: String) -> bool:
	for d in items:
		if str(d.get("text", "")) == text:
			return true
	return false

func _process(_delta: float) -> void:
	# The options-close poll cap: if the engine never removes "Previous Menu", finalize anyway
	# (the old layer's 60-frame timeout).
	if _options_closing:
		_closing_frames += 1
		if _closing_frames > OPTIONS_CLOSE_POLL_CAP:
			_finalize_options_close()

# --- options panel state machine (ported from native_modal_layer.gd :406-450) ---

func _open_options() -> void:
	if _options_open or _options_closing:
		return
	options_panel.refresh_values()
	_options_open = true
	_options_closing = false
	_closing_frames = 0
	row_menu_panel.visible = false
	options_panel.is_open = true
	options_panel.visible = true
	visible = true

func _close_options() -> void:
	if not (_options_open or _options_closing):
		return
	var prev_idx := -1
	for i in range(current_items.size()):
		if str(current_items[i].get("text", "")) == "Previous Menu":
			prev_idx = i
			break
	if prev_idx >= 0:
		# Keyboard flow: the engine is on its own options screen. Ask it to go back and keep the
		# panel visible until the menu actually switches (async engine thread).
		if bridge != null and bridge.has_method("activate_modal_item"):
			bridge.activate_modal_item(prev_idx)
		_options_open = false
		_options_closing = true
		_closing_frames = 0
	else:
		_finalize_options_close()

func _finalize_options_close() -> void:
	if brightness_host != null and brightness_host.has_method("save_picture"):
		brightness_host.save_picture()
	_options_open = false
	_options_closing = false
	_closing_frames = 0
	options_panel.is_open = false
	options_panel.visible = false
	_apply_route()

func _reset_options_state() -> void:
	_options_open = false
	_options_closing = false
	_closing_frames = 0
	if options_panel != null:
		options_panel.is_open = false
		options_panel.visible = false

func _on_options_close_requested() -> void:
	_close_options()

# --- row menu interactions ---

func _on_row_pressed(idx: int) -> void:
	var text := ""
	if idx >= 0 and idx < current_items.size():
		text = str(current_items[idx].get("text", ""))
	if text == "Options":
		# Intercept the engine's Options row: align the selection, then open the native panel.
		# (The old layer let keyboard ENTER round-trip through the engine's own options screen
		# via flow B; the native panel IS the options UI in Definitive, so both paths open here.)
		if bridge != null and bridge.has_method("select_modal_item"):
			bridge.select_modal_item(idx)
		current_sel = idx
		_open_options()
	elif bridge != null and bridge.has_method("activate_modal_item"):
		bridge.activate_modal_item(idx)

func _on_row_hovered(idx: int) -> void:
	if bridge != null and bridge.has_method("select_modal_item"):
		bridge.select_modal_item(idx)

func _on_page_scrolled(items_on: int) -> void:
	if bridge != null and bridge.has_method("scroll_store"):
		bridge.scroll_store(items_on)

# Page Up / Page Down, and Up / Down past the first or last item of the page (the row after the items is Back).
func _handle_page_key(kc: int, pos: int, rows: int) -> bool:
	var on := 0
	if kc == KEY_PAGEDOWN:
		on = RowMenuPanel.PAGE_ITEMS
	elif kc == KEY_PAGEUP:
		on = -RowMenuPanel.PAGE_ITEMS
	elif kc == KEY_DOWN and pos == rows - 2:
		on = 1
	elif kc == KEY_UP and pos == 0:
		on = -1
	if on == 0 or not row_menu_panel.can_scroll(on):
		return false
	_on_page_scrolled(on)
	return true

func _select_row(idx: int) -> void:
	current_sel = idx
	row_menu_panel.select_row(idx)

# --- qtext / gold interactions (mutations only) ---

func _on_qtext_dismiss() -> void:
	if bridge != null and bridge.has_method("dismiss_qtext"):
		bridge.dismiss_qtext()

func _on_gold_confirm() -> void:
	if bridge == null:
		return
	var v: int = gold_dialog_panel.current_text().to_int()
	if bridge.has_method("gold_dialog_set_value"):
		bridge.gold_dialog_set_value(v)
	if bridge.has_method("gold_dialog_confirm"):
		bridge.gold_dialog_confirm()

func _on_gold_cancel() -> void:
	if bridge != null and bridge.has_method("gold_dialog_cancel"):
		bridge.gold_dialog_cancel()

# --- keyboard (ported from native_modal_layer.gd :1105-1186, same order; gold keys added) ---

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var vp := get_viewport()
		if _options_open or _options_closing:
			# Swallow every key while the options panel is open/closing so the engine's menu
			# (and e.g. "Quit Game") can't be triggered by accident.
			if vp:
				vp.set_input_as_handled()
			if event.keycode == KEY_ESCAPE:
				_close_options()
			return
		var kc: int = event.keycode
		if current_route == ROUTE_GOLD and gold_dialog_panel.visible:
			if kc >= KEY_0 and kc <= KEY_9:
				gold_dialog_panel.append_digit(kc - KEY_0)
			elif kc >= KEY_KP_0 and kc <= KEY_KP_9:
				gold_dialog_panel.append_digit(kc - KEY_KP_0)
			elif kc == KEY_BACKSPACE:
				gold_dialog_panel.backspace()
			elif kc == KEY_ENTER or kc == KEY_KP_ENTER:
				_on_gold_confirm()
			elif kc == KEY_ESCAPE:
				_on_gold_cancel()
			if vp:
				vp.set_input_as_handled()   # the typed dialog owns the keyboard while it is up
			return
		if current_route == ROUTE_QTEXT and qtext_panel.visible:
			if kc == KEY_SPACE or kc == KEY_ESCAPE or kc == KEY_ENTER or kc == KEY_KP_ENTER:
				_on_qtext_dismiss()
				if vp:
					vp.set_input_as_handled()
			return
		if shop_panel != null and shop_panel.visible:
			if kc == KEY_ESCAPE:
				_leave_rows()
				if vp:
					vp.set_input_as_handled()
			return
		if current_route == ROUTE_ROW_MENU and row_menu_panel.visible:
			_handle_row_key(kc, vp)

func _handle_row_key(kc: int, vp: Viewport) -> void:
	var selectable_indices: Array[int] = []
	for idx in range(current_items.size()):
		if bool(current_items[idx].get("selectable", true)) and bool(current_items[idx].get("enabled", true)):
			selectable_indices.append(idx)
	if selectable_indices.is_empty():
		return

	var cur_pos := selectable_indices.find(current_sel)
	if _handle_page_key(kc, cur_pos, selectable_indices.size()):
		if vp:
			vp.set_input_as_handled()
		return

	if kc == KEY_UP:
		if vp:
			vp.set_input_as_handled()
		var up_pos := (cur_pos - 1 + selectable_indices.size()) % selectable_indices.size() if cur_pos >= 0 else selectable_indices.size() - 1
		_select_row(selectable_indices[up_pos])
	elif kc == KEY_DOWN:
		if vp:
			vp.set_input_as_handled()
		var down_pos := (cur_pos + 1) % selectable_indices.size() if cur_pos >= 0 else 0
		_select_row(selectable_indices[down_pos])
	elif kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_SPACE:
		if vp:
			vp.set_input_as_handled()
		if cur_pos >= 0:
			_on_row_pressed(current_sel)
		else:
			_on_row_pressed(selectable_indices[0])
	elif kc == KEY_ESCAPE:
		if vp:
			vp.set_input_as_handled()
		_leave_rows()

## Esc on the rows: the one that says goodbye, or the engine's own Esc.
func _leave_rows() -> void:
	for idx in range(current_items.size()):
		var text := str(current_items[idx].get("text", "")).to_lower()
		if bool(current_items[idx].get("selectable", true)) and ("goodbye" in text or "cancel" in text or "previous" in text or "back" in text):
			_on_row_pressed(idx)
			return
	# No exit row: forward Esc to the engine so it dismisses the menu safely (game menu closes, other modals cancel) -
	# never activate a row, which would hit "Quit Game".
	if bridge != null and bridge.has_method("send_key_event"):
		bridge.send_key_event(KEY_ESCAPE, true)
		bridge.send_key_event(KEY_ESCAPE, false)
