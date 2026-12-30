extends SceneTree

# R-5b Task 3a — the new modal system (modal_root + row-menu/qtext/options/gold panels + the
# HudModel "modal" topic), engine-free. It keeps every value test_task54_quest_and_dialogue.gd
# tests 1-2 assert today (9-row Griswold list, scroll minimums, UP/DOWN/ENTER/ESC-goodbye flow,
# 5-item game menu with ESC forwarding, "The Butcher" qtext with SPACE dismissal) so the Task 3b
# rewrite of that suite finds the same numbers against the new nodes.

const ModalRoot = preload("res://scripts/ui/modal_root.gd")
const HudModelScript = preload("res://scripts/ui/hud_model.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

# The 9-item Griswold list from test_task54 (values kept for the Task 3b rewrite).
const STORE_ITEMS := [
	{"text": "Blacksmith's Store", "selectable": false},
	{"text": "Short Sword", "selectable": true, "enabled": true, "price": 120},
	{"text": "Broad Sword", "selectable": true, "enabled": true, "price": 350},
	{"text": "Buckler", "selectable": true, "enabled": true, "price": 90},
	{"text": "Small Shield", "selectable": true, "enabled": true, "price": 180},
	{"text": "Leather Armor", "selectable": true, "enabled": true, "price": 300},
	{"text": "Hard Leather", "selectable": true, "enabled": true, "price": 450},
	{"text": "Repair item", "selectable": true, "enabled": true, "price": 0},
	{"text": "Say goodbye", "selectable": true, "enabled": true, "price": 0},
]
const GAME_MENU_ITEMS := [
	{"text": "Save Game", "selectable": true, "enabled": true},
	{"text": "Options", "selectable": true, "enabled": true},
	{"text": "New Game", "selectable": true, "enabled": true},
	{"text": "Restart In Town", "selectable": true, "enabled": true},
	{"text": "Quit Game", "selectable": true, "enabled": true},
]
const QTEXT_TITLE := "The Butcher"
const QTEXT_LINES := [
	"Please, listen to me...",
	"The Archbishop Lazarus, he led us down here...",
	"It was a trap! The Butcher... came upon us!",
]

class MockBridge:
	# --- settable modal state ---
	var modal_active := true
	var modal_type := 2
	var player_dead := false
	var hellfire := false
	var items: Array = []
	var sel := -1
	var store_gold := -1
	var store_page := {}        # {first, max} while a shop list has more items than fit
	var qtext_active := false
	var qtext_lines: Array = []
	var qtext_title := ""
	var gold_info: Dictionary = {"open": false, "kind": 0, "max": 0, "value": 0}
	# --- recorded interactions ---
	var sent_keys: Array = []
	var activated_item := -1
	var selected_item := -1
	var qtext_dismissed := false
	var calls: Array = []       # mutation log, in order
	var read_counts := {}       # getter -> call count (data rule: panels never read)

	func is_game_running() -> bool: return true
	# reads
	func is_modal_active() -> bool: return modal_active
	func get_modal_type() -> int: return modal_type
	func is_player_dead() -> bool: return player_dead
	func is_hellfire() -> bool: return hellfire
	func is_qtext_active() -> bool: return qtext_active
	func get_qtext_title() -> String: return qtext_title
	func get_qtext_lines() -> Array: return qtext_lines
	func get_current_menu_items() -> Array:
		read_counts["get_current_menu_items"] = int(read_counts.get("get_current_menu_items", 0)) + 1
		return items
	func get_modal_selection_index() -> int: return sel
	func get_store_gold() -> int: return store_gold
	func get_store_page() -> Dictionary: return store_page
	func get_gold_dialog_info() -> Dictionary:
		read_counts["get_gold_dialog_info"] = int(read_counts.get("get_gold_dialog_info", 0)) + 1
		return gold_info
	# mutations
	func scroll_store(items_on: int) -> void:
		calls.append("scroll_store:%d" % items_on)
	func select_modal_item(idx: int) -> void:
		selected_item = idx
		calls.append("select_modal_item:%d" % idx)
	func activate_modal_item(idx: int) -> void:
		activated_item = idx
		calls.append("activate_modal_item:%d" % idx)
	func dismiss_qtext() -> void:
		qtext_active = false
		qtext_dismissed = true
		calls.append("dismiss_qtext")
	func send_key_event(code: int, pressed: bool) -> void:
		sent_keys.append({"code": code, "pressed": pressed})
		calls.append("send_key_event")
	func gold_dialog_set_value(v: int) -> void:
		calls.append("gold_dialog_set_value:%d" % v)
	func gold_dialog_confirm() -> void:
		calls.append("gold_dialog_confirm")
	func gold_dialog_cancel() -> void:
		calls.append("gold_dialog_cancel")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

var mock = null
var model = null
var modal = null
var root_node = null

func _initialize() -> void:
	print("\n== test_ui_modal_root (R-5b Task 3a: modal system, unwired) ==")
	root_node = Node.new()
	get_root().add_child(root_node)
	mock = MockBridge.new()
	model = HudModelScript.new()
	root_node.add_child(model)
	model.set_bridge(mock)
	modal = ModalRoot.new()
	root_node.add_child(modal)
	modal.set_bridge(mock, model)

	test_routes()
	test_prices_and_death()
	test_row_keys()
	test_store_pages()
	test_qtext_keys()
	test_options_flow()
	test_options_flow_b_and_cap()
	test_gold_keys()
	test_gold_buttons_and_clamp()
	test_data_rule()

	print("test_ui_modal_root: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)

# --- helpers ---

func poll() -> void:
	model.poll()

func key(kc: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = kc
	modal._unhandled_key_input(ev)

func press_row(idx: int) -> void:
	(modal.row_menu_panel.row_controls[idx] as Button).pressed.emit()

func find_label_text(n: Node, want: String) -> Label:
	if n is Label and (n as Label).text == want:
		return n
	for c in n.get_children():
		var found := find_label_text(c, want)
		if found != null:
			return found
	return null

# --- 1. routes ---

func test_routes() -> void:
	print("\n[routes] store / game menu / qtext / gold / hidden")
	# Store (mtype 2) with the 9-item Griswold list.
	mock.modal_active = true
	mock.modal_type = 2
	mock.items = STORE_ITEMS.duplicate(true)
	mock.sel = 0
	mock.store_gold = 2500
	poll()
	check("store: modal visible", modal.visible)
	check("store: row panel visible", modal.row_menu_panel.visible)
	check("store: qtext hidden", not modal.qtext_panel.visible)
	check("store: gold hidden", not modal.gold_dialog_panel.visible)
	check("store: options hidden", not modal.options_panel.visible)
	check("store: 9 row controls built", modal.row_menu_panel.row_controls.size() == 9)
	check("store: scroll min >= 360 (9 rows)", modal.row_menu_panel.rows_scroll.custom_minimum_size.y >= 360.0)
	check("store: scroll follows focus", modal.row_menu_panel.rows_scroll.follow_focus)
	check("store: scroll holds the rows container", modal.row_menu_panel.rows_scroll.get_child(0) == modal.row_menu_panel.rows_container)
	check("store: gold label shows 'Your Gold: 2,500'", modal.row_menu_panel.gold_label.visible and modal.row_menu_panel.gold_label.text == "Your Gold: 2,500")
	var shop_rows = load("res://scripts/ui/panels/row_menu_panel.gd").new()
	root_node.add_child(shop_rows)
	shop_rows.apply({"mtype": 2, "store_gold": 5, "sel": 0, "items": [{"text": "Bronze Bow of readiness", "price": 40}, {"text": "quick attack", "selectable": false, "power": true},
		{"text": "Damage: 1-4", "selectable": false}]})
	check("store: what an item's magic adds is blue", shop_rows.row_controls.slice(1).map(func(l): return l.get_theme_color("font_color") == shop_rows.ItemTooltip.COLOR_MAGIC) == [true, false])
	shop_rows.queue_free()
	check("store: talk title empty (header row carries the speaker)", modal.row_menu_panel.title_label.text == "")

	# Game menu (mtype 1, 5 items incl. Quit Game).
	mock.modal_type = 1
	mock.items = GAME_MENU_ITEMS.duplicate(true)
	mock.store_gold = -1
	poll()
	check("menu: 5 row controls", modal.row_menu_panel.row_controls.size() == 5)
	check("menu: scroll min >= 200", modal.row_menu_panel.rows_scroll.custom_minimum_size.y >= 200.0)
	var texts_ok := true
	for i in range(5):
		var b := modal.row_menu_panel.row_controls[i] as Button
		if b == null or b.text != GAME_MENU_ITEMS[i]["text"]:
			texts_ok = false
	check("menu: button texts match the engine items", texts_ok)
	check("menu: title 'Game Menu'", modal.row_menu_panel.title_label.text == "Game Menu")
	check("menu: gold label hidden without a store", not modal.row_menu_panel.gold_label.visible)

	# qtext route.
	mock.modal_type = 2
	mock.items = []
	mock.qtext_active = true
	mock.qtext_title = QTEXT_TITLE
	mock.qtext_lines = QTEXT_LINES.duplicate()
	poll()
	check("qtext: panel visible", modal.qtext_panel.visible)
	check("qtext: rows hidden", not modal.row_menu_panel.visible)
	check("qtext: gold hidden", not modal.gold_dialog_panel.visible)
	check("qtext: title 'The Butcher'", modal.qtext_panel.title_label.text == "The Butcher")
	check("qtext: Lazarus line in the body", "Lazarus" in modal.qtext_panel.body_label.text)

	# Gold split route (kind 1, max 5000) — the engine's plural prompt (control.cpp ngettext).
	mock.qtext_active = false
	mock.gold_info = {"open": true, "kind": 1, "max": 5000, "value": 0}
	poll()
	check("gold: panel visible", modal.gold_dialog_panel.visible)
	check("gold: rows hidden", not modal.row_menu_panel.visible)
	check("gold: split prompt (plural)", modal.gold_dialog_panel.prompt_label.text == "You have 5,000 gold pieces. How many do you want to remove?")

	# Gold withdraw route (kind 2) — stash.cpp:712's exact string.
	mock.gold_info = {"open": true, "kind": 2, "max": 9000, "value": 0}
	poll()
	check("gold: withdraw prompt", modal.gold_dialog_panel.prompt_label.text == "How many gold pieces do you want to withdraw?")

	# Inactive: everything hides.
	mock.gold_info = {"open": false, "kind": 0, "max": 0, "value": 0}
	mock.modal_active = false
	poll()
	check("inactive: modal hidden", not modal.visible)
	check("inactive: all panels hidden",
		not modal.row_menu_panel.visible and not modal.qtext_panel.visible
		and not modal.gold_dialog_panel.visible and not modal.options_panel.visible)

	# Review Focus: a modal that is active but has no route (zero items) never blocks the world.
	mock.modal_active = true
	mock.items = []
	mock.sel = -1
	poll()
	check("no-route modal: everything hidden",
		not modal.visible and not modal.row_menu_panel.visible
		and not modal.qtext_panel.visible and not modal.gold_dialog_panel.visible
		and not modal.options_panel.visible)

	# Restore the store route for the following sections.
	mock.items = STORE_ITEMS.duplicate(true)
	mock.sel = 1
	mock.store_gold = 2500
	poll()

# --- 2. prices, disabled rows, death styling ---

func test_prices_and_death() -> void:
	print("\n[prices/death] suffixes, disabled rows, death titles")
	var rows = modal.row_menu_panel.row_controls
	var price_row := rows[1] as Button
	var price_lbl := find_label_text(price_row, "120 Gold")
	check("price: '120 Gold' label exists in the row", price_lbl != null)
	check("price: suffix right-aligned", price_lbl != null and price_lbl.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT)
	var repair := rows[7] as Button
	check("price 0: plain button text, no suffix", repair != null and repair.text == "Repair item")

	# A disabled row.
	var mixed := STORE_ITEMS.duplicate(true)
	mixed[2]["enabled"] = false
	mock.items = mixed
	poll()
	var dis := modal.row_menu_panel.row_controls[2] as Button
	check("disabled: row button disabled", dis != null and dis.disabled)

	# Death: transparent panel + HELLFIRE / DIABLO title.
	mock.items = [{"text": "Yes", "selectable": true, "enabled": true}, {"text": "Cancel", "selectable": true, "enabled": true}]
	mock.player_dead = true
	mock.hellfire = true
	poll()
	check("death: title HELLFIRE", modal.row_menu_panel.title_label.text == "HELLFIRE")
	check("death: panel style transparent", modal.row_menu_panel.has_theme_stylebox_override("panel")
		and modal.row_menu_panel.get_theme_stylebox("panel", "PanelContainer") is StyleBoxEmpty)
	mock.hellfire = false
	poll()
	check("death: title DIABLO without hellfire", modal.row_menu_panel.title_label.text == "DIABLO")
	mock.player_dead = false
	mock.items = STORE_ITEMS.duplicate(true)
	mock.sel = 3
	poll()
	var sel_btn := modal.row_menu_panel.row_controls[3] as Button
	var other_btn := modal.row_menu_panel.row_controls[4] as Button
	check("selection: selected row carries the selected stylebox", sel_btn != null and sel_btn.has_theme_stylebox_override("normal"))
	check("selection: other rows do not", other_btn != null and not other_btn.has_theme_stylebox_override("normal"))
	var sb := sel_btn.get_theme_stylebox("normal", "Button")
	check("selection: stylebox matches UiTheme.button_selected_style()",
		sb != null and sb.bg_color == UiTheme.button_selected_style().bg_color and sb.border_color == UiTheme.GOLD_ACTIVE)
	# owner, 2026-12-30: one hardly saw which row he was on; a frame alone does not do it
	var plain := other_btn.get_theme_stylebox("normal", "Button") as StyleBoxFlat
	var lit := func(c: Color) -> float: return c.get_luminance() * c.a
	check("selection: its ground is lit, not only its frame (%.3f, others %.3f)" % [lit.call(sb.bg_color), lit.call(plain.bg_color)],
		lit.call(sb.bg_color) > lit.call(plain.bg_color) + 0.12 and sb.border_width_left >= 5)
	check("selection: the same with the mouse on it", sel_btn.get_theme_stylebox("hover", "Button").bg_color == sb.bg_color
		and sel_btn.get_theme_stylebox("pressed", "Button").bg_color == sb.bg_color)

# --- 3. row keyboard navigation (test_task54 values) ---

func test_row_keys() -> void:
	print("\n[keys] UP/DOWN/ENTER/ESC on rows, game-menu ESC forward")
	mock.sel = 1
	poll()
	key(KEY_DOWN)
	check("DOWN advances the selection (1 -> 2)", mock.selected_item == 2)
	key(KEY_UP)
	check("UP returns the selection (2 -> 1)", mock.selected_item == 1)
	key(KEY_ENTER)
	check("ENTER activates the selected row", mock.activated_item == 1)
	mock.activated_item = -1
	key(KEY_SPACE)
	check("SPACE activates the selected row", mock.activated_item == 1)
	mock.activated_item = -1
	key(KEY_ESCAPE)
	check("ESC activates 'Say goodbye' (idx 8)", mock.activated_item == 8)

	# Wrap-around at both ends.
	mock.sel = 8
	poll()
	key(KEY_DOWN)
	check("DOWN wraps from the last row to the first", mock.selected_item == 1)
	mock.sel = 1
	poll()
	key(KEY_UP)
	check("UP wraps from the first row to the last", mock.selected_item == 8)

	# Game menu: ESC must never activate Quit Game; it forwards the key pair instead.
	mock.modal_type = 1
	mock.items = GAME_MENU_ITEMS.duplicate(true)
	mock.sel = 0
	mock.activated_item = -1
	mock.sent_keys.clear()
	poll()
	key(KEY_ESCAPE)
	check("game menu: ESC never activates Quit Game (item 4)", mock.activated_item != 4)
	check("game menu: ESC forwards exactly 2 key events", mock.sent_keys.size() == 2)
	check("game menu: ESC press forwarded first",
		mock.sent_keys.size() == 2 and mock.sent_keys[0]["code"] == KEY_ESCAPE and mock.sent_keys[0]["pressed"] == true)
	check("game menu: ESC release forwarded second",
		mock.sent_keys.size() == 2 and mock.sent_keys[1]["code"] == KEY_ESCAPE and mock.sent_keys[1]["pressed"] == false)
	# Restore the store route.
	mock.modal_type = 2
	mock.items = STORE_ITEMS.duplicate(true)
	mock.sel = 1
	poll()

# --- 4. qtext keys ---

func test_qtext_keys() -> void:
	print("\n[keys] qtext dismissal")
	mock.items = []
	mock.qtext_active = true
	mock.qtext_title = QTEXT_TITLE
	mock.qtext_lines = QTEXT_LINES.duplicate()
	poll()
	key(KEY_SPACE)
	check("qtext: SPACE dismisses", mock.qtext_dismissed)
	mock.qtext_active = true
	mock.qtext_dismissed = false
	poll()
	key(KEY_ESCAPE)
	check("qtext: ESC dismisses", mock.qtext_dismissed)
	mock.qtext_active = true
	mock.qtext_dismissed = false
	poll()
	key(KEY_ENTER)
	check("qtext: ENTER dismisses", mock.qtext_dismissed)
	mock.qtext_active = false
	mock.items = STORE_ITEMS.duplicate(true)
	mock.sel = 1
	poll()

# --- 5. options panel: open via the Options row, keys swallowed, ESC/Close ---

func test_options_flow() -> void:
	print("\n[options] open via row, swallow keys, close")
	mock.modal_type = 1
	mock.items = GAME_MENU_ITEMS.duplicate(true)
	mock.sel = 1
	poll()
	press_row(1) # the "Options" row
	check("options: panel visible after activating the row", modal.options_panel.visible)
	check("options: row panel hidden", not modal.row_menu_panel.visible)
	check("options: is_open true", modal.options_panel.is_open)
	check("options: row selection aligned to Options", mock.selected_item == 1)
	mock.activated_item = -1
	key(KEY_ENTER)
	check("options: keys are swallowed while open (no row activation)", mock.activated_item == -1)
	key(KEY_ESCAPE)
	check("options: ESC closes (no 'Previous Menu' in the menu)", not modal.options_panel.visible)
	check("options: row panel visible again", modal.row_menu_panel.visible)
	check("options: is_open false after close", not modal.options_panel.is_open)
	press_row(1)
	check("options: reopens", modal.options_panel.visible)
	modal.options_panel.close_button.pressed.emit()
	check("options: Close button closes", not modal.options_panel.visible)

# --- 6. flow B (the engine's own options screen) + the close cap ---

func test_options_flow_b_and_cap() -> void:
	print("\n[options] flow B auto-open, Previous Menu round-trip, 60-poll cap")
	mock.modal_type = 1
	mock.items = [
		{"text": "Save Game", "selectable": true, "enabled": true},
		{"text": "Options", "selectable": true, "enabled": true},
		{"text": "Previous Menu", "selectable": true, "enabled": true},
		{"text": "Quit Game", "selectable": true, "enabled": true},
	]
	mock.sel = 0
	poll()
	check("flow B: options auto-open when the engine shows 'Previous Menu'", modal.options_panel.visible)
	check("flow B: is_open true", modal.options_panel.is_open)
	mock.activated_item = -1
	key(KEY_ESCAPE)
	check("flow B: ESC activates the 'Previous Menu' row (idx 2)", mock.activated_item == 2)
	check("flow B: panel stays visible while the engine switches screens", modal.options_panel.visible)
	# The engine leaves its options screen: the item disappears from the menu.
	mock.items = [
		{"text": "Save Game", "selectable": true, "enabled": true},
		{"text": "Options", "selectable": true, "enabled": true},
		{"text": "Quit Game", "selectable": true, "enabled": true},
	]
	poll()
	check("flow B: finalize once 'Previous Menu' is gone", not modal.options_panel.visible)
	check("flow B: row panel back after finalize", modal.row_menu_panel.visible)

	# Cap: the engine never removes the item — the 60-poll timeout finalizes anyway.
	mock.items = [
		{"text": "Save Game", "selectable": true, "enabled": true},
		{"text": "Options", "selectable": true, "enabled": true},
		{"text": "Previous Menu", "selectable": true, "enabled": true},
	]
	poll()
	check("cap: auto-open again", modal.options_panel.visible)
	key(KEY_ESCAPE)
	for i in range(61):
		modal._process(0.016)
	check("cap: finalize after 60 frames even with 'Previous Menu' present", not modal.options_panel.visible)
	# Back to the plain game menu for later sections.
	mock.items = GAME_MENU_ITEMS.duplicate(true)
	mock.sel = 0
	poll()

# --- 7. gold dialog keys ---

func test_gold_keys() -> void:
	print("\n[gold] digits, backspace, ENTER/Esc, 10-char cap")
	mock.modal_type = 0
	mock.items = []
	mock.gold_info = {"open": true, "kind": 1, "max": 5000, "value": 0}
	poll()
	check("gold: panel visible", modal.gold_dialog_panel.visible)
	for d in [1, 2, 3]:
		key(KEY_0 + d)
	check("gold: digits append to the input", modal.gold_dialog_panel.current_text() == "123")
	key(KEY_BACKSPACE)
	check("gold: backspace removes the last digit", modal.gold_dialog_panel.current_text() == "12")
	mock.calls.clear()
	key(KEY_ENTER)
	check("gold: ENTER pushes set_value(12) then confirm",
		mock.calls.size() >= 2 and mock.calls[0] == "gold_dialog_set_value:12" and mock.calls[1] == "gold_dialog_confirm")
	mock.calls.clear()
	key(KEY_ESCAPE)
	check("gold: ESC pushes cancel", mock.calls == ["gold_dialog_cancel"])
	# 10-character cap (max high enough that the clamped display is the raw text).
	mock.gold_info = {"open": true, "kind": 1, "max": 9999999999, "value": 0}
	poll()
	for i in range(11):
		key(KEY_9)
	check("gold: input capped at 10 characters", modal.gold_dialog_panel.current_text().length() == 10)
	mock.gold_info = {"open": true, "kind": 1, "max": 5000, "value": 0}
	poll()

# --- 8. gold buttons + clamping ---

func test_gold_buttons_and_clamp() -> void:
	print("\n[gold] buttons and max clamping")
	mock.gold_info = {"open": true, "kind": 1, "max": 5000, "value": 0}
	poll()
	modal.gold_dialog_panel.append_digit(9)
	modal.gold_dialog_panel.append_digit(9)
	modal.gold_dialog_panel.append_digit(9)
	modal.gold_dialog_panel.append_digit(9)
	modal.gold_dialog_panel.append_digit(9)
	check("clamp: 99999 displays clamped to the max (5000)", modal.gold_dialog_panel.current_text() == "5000")
	mock.calls.clear()
	modal.gold_dialog_panel.confirm_button.pressed.emit()
	check("clamp: confirm pushes the clamped value",
		mock.calls.size() >= 2 and mock.calls[0] == "gold_dialog_set_value:5000" and mock.calls[1] == "gold_dialog_confirm")
	mock.calls.clear()
	modal.gold_dialog_panel.cancel_button.pressed.emit()
	check("gold: Cancel button pushes cancel", mock.calls == ["gold_dialog_cancel"])
	# Singular prompt parity (control.cpp ngettext).
	mock.gold_info = {"open": true, "kind": 1, "max": 1, "value": 0}
	poll()
	check("gold: singular prompt for 1 piece", modal.gold_dialog_panel.prompt_label.text == "You have 1 gold piece. How many do you want to remove?")
	# Close the gold route.
	mock.gold_info = {"open": false, "kind": 0, "max": 0, "value": 0}
	mock.modal_type = 2
	mock.items = STORE_ITEMS.duplicate(true)
	mock.sel = 1
	poll()

# --- store lists longer than a page (final review of plan item 90) ---

func wheel(button: int) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	modal.row_menu_panel._gui_input(ev)

func test_store_pages() -> void:
	print("\n[store pages] a list of ten items, four at a time")
	mock.modal_active = true
	mock.modal_type = 2
	mock.items = [{"text": "I have these items for sale:", "enabled": true, "selectable": false}]
	for n in ["Dagger", "Club", "Cap", "Buckler"]:
		mock.items.append({"text": n, "enabled": true, "selectable": true, "price": 60})
		mock.items.append({"text": "Damage: 1-4  Dur: 16/16", "enabled": true, "selectable": false})
	mock.items.append({"text": "Back", "enabled": true, "selectable": true})
	mock.store_gold = 900
	var bar = modal.row_menu_panel.page_bar
	mock.sel = 7
	mock.store_page = {"first": 3, "max": 6}
	poll()
	check("pages: the bar shows where the list is", bar.visible and modal.row_menu_panel.page_label.text == "4 - 7 of 10")
	var steps := [
		["Down on the last item moves the list on", 7, KEY_DOWN, ["scroll_store:1"]],
		["Down between items only selects", 1, KEY_DOWN, ["select_modal_item:3"]],
		["Up on the first item moves it back", 1, KEY_UP, ["scroll_store:-1"]],
		["Page Down moves a page on", 3, KEY_PAGEDOWN, ["scroll_store:4"]],
		["Page Up moves a page back", 3, KEY_PAGEUP, ["scroll_store:-4"]],
	]
	for s in steps:
		mock.sel = -1   # the mock does not follow a selection as the engine does
		poll()
		mock.sel = s[1]
		poll()
		mock.calls.clear()
		key(s[2])
		check("pages: %s (%s)" % [s[0], mock.calls], mock.calls == s[3])
	mock.calls.clear()
	wheel(MOUSE_BUTTON_WHEEL_DOWN)
	wheel(MOUSE_BUTTON_WHEEL_UP)
	modal.row_menu_panel.next_button.pressed.emit()
	modal.row_menu_panel.previous_button.pressed.emit()
	check("pages: the wheel moves one item, the buttons a page (%s)" % [mock.calls],
		mock.calls == ["scroll_store:1", "scroll_store:-1", "scroll_store:4", "scroll_store:-4"])
	mock.sel = 7
	mock.store_page = {"first": 6, "max": 6}
	poll()
	mock.calls.clear()
	key(KEY_DOWN)
	check("pages: at the end Down goes to Back (%s)" % [mock.calls], mock.calls == ["select_modal_item:9"])
	check("pages: and there is nothing further", modal.row_menu_panel.next_button.disabled and not modal.row_menu_panel.previous_button.disabled)
	mock.sel = 1
	mock.store_page = {"first": 0, "max": 6}
	poll()
	mock.calls.clear()
	key(KEY_UP)
	check("pages: at the start Up goes round to Back (%s)" % [mock.calls], mock.calls == ["select_modal_item:9"])
	mock.store_page = {"first": 0, "max": 0}
	poll()
	mock.calls.clear()
	key(KEY_PAGEDOWN)
	wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check("pages: a short list has no bar and does not move", not bar.visible and mock.calls.is_empty())
	mock.store_page = {}
	mock.items = STORE_ITEMS.duplicate(true)
	mock.sel = 0
	mock.store_gold = -1
	poll()

# --- 9. data rule: panels never read; only HudModel.poll reads ---

func test_data_rule() -> void:
	print("\n[data rule] panel interactions make no bridge reads")
	mock.read_counts.clear()
	mock.calls.clear()
	key(KEY_DOWN)                                   # row navigation -> select_modal_item
	press_row(1)                                    # row press -> activate_modal_item
	modal.gold_dialog_panel.append_digit(5)         # panel-local mutation
	check("data rule: no bridge reads from panel interactions", mock.read_counts.is_empty())
	var mutations_only := true
	for c in mock.calls:
		if not (c == "dismiss_qtext" or c.begins_with("select_modal_item:") or c.begins_with("activate_modal_item:")
				or c.begins_with("gold_dialog_set_value:") or c == "gold_dialog_confirm" or c == "gold_dialog_cancel"):
			mutations_only = false
	check("data rule: the call log holds mutations only", mutations_only)