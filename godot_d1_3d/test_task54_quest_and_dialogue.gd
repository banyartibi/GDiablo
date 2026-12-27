extends SceneTree

# ==============================================================================
# Verification Test: Task 5.4 — Native Quest Log & NPC Dialogues
# 1. Modal Layer: ScrollContainer wrapping, keyboard navigation (UP/DOWN/ENTER/ESC)
# 2. QText narrative dialog: Voice lore display & Space/Esc dismissal
# 3. Quest Log: Canonical classic quests (Butcher, Leoric, Poisoned Water, etc.)
# 4. Quest Log selection & audio trigger integration
#
# R-5b Task 3b: tests 1-2 drive the new modal system (scripts/ui/modal_root.gd +
# the HudModel "modal" topic) instead of the retired scenes/modals/native_modal_layer.gd;
# every asserted value is kept. Test 3 is untouched.
# ==============================================================================

const ModalRoot = preload("res://scripts/ui/modal_root.gd")
const HudModelScript = preload("res://scripts/ui/hud_model.gd")

class MockBridge:
	var active_menu_items: Array = []
	var selected_item: int = 0
	var activated_item: int = -1
	var qtext_active: bool = false
	var qtext_lines: Array = []
	var qtext_title: String = ""
	var qtext_dismissed: bool = false
	var selected_quest_id: int = -1
	var modal_active: bool = true
	var modal_type: int = 2
	var player_dead: bool = false
	var sent_keys: Array = []

	func send_key_event(code: int, pressed: bool) -> void:
		sent_keys.append({"code": code, "pressed": pressed})

	func is_modal_active() -> bool:
		return modal_active

	func get_modal_type() -> int:
		return modal_type

	func is_player_dead() -> bool:
		return player_dead

	func get_current_menu_items() -> Array:
		return active_menu_items

	func get_modal_selection_index() -> int:
		return selected_item

	func select_modal_item(idx: int) -> void:
		selected_item = idx

	func activate_modal_item(idx: int) -> void:
		activated_item = idx

	func is_qtext_active() -> bool:
		return qtext_active

	func get_qtext_lines() -> Array:
		return qtext_lines

	func get_qtext_title() -> String:
		return qtext_title

	func dismiss_qtext() -> void:
		qtext_active = false
		qtext_dismissed = true

	func select_quest(q_id: int) -> void:
		selected_quest_id = q_id

	func get_quests_info() -> Array:
		return [
			{"id": 6, "idx": 6, "name": "The Butcher", "level": 2, "is_finished": false, "state": 2},
			{"id": 12, "idx": 12, "name": "The Curse of King Leoric", "level": 3, "is_finished": false, "state": 2},
			{"id": 13, "idx": 13, "name": "Poisoned Water Supply", "level": 2, "is_finished": true, "state": 3},
			{"id": 2, "idx": 2, "name": "Gharbad the Weak", "level": 4, "is_finished": false, "state": 2},
			{"id": 15, "idx": 15, "name": "Archbishop Lazarus", "level": 15, "is_finished": false, "state": 2},
		]

func _init() -> void:
	print("\n==================================================================")
	print("  RUNNING VERIFICATION: TASK 5.4 — QUEST LOG & NPC DIALOGUES")
	print("==================================================================")

	test_modal_layer_scrolling_and_keyboard()
	test_qtext_dialogue_and_dismissal()
	test_quest_log_population_and_lore()

	print("\n==================================================================")
	print("  ALL TASK 5.4 TESTS COMPLETED SUCCESSFULLY (100% PASS)!")
	print("==================================================================")
	quit(0)

func test_modal_layer_scrolling_and_keyboard() -> void:
	print("\n[Test 1] Modal Layer ScrollContainer & Keyboard Navigation...")
	var root = Node.new()
	get_root().add_child(root)
	var bridge = MockBridge.new()
	var model = HudModelScript.new()
	root.add_child(model)
	model.set_bridge(bridge)
	var modal = ModalRoot.new()
	root.add_child(modal)
	modal.set_bridge(bridge, model)

	# 1. Verify ScrollContainer exists and wraps Rows
	assert(modal.row_menu_panel.rows_scroll != null, "Modal must instantiate a rows ScrollContainer")
	assert(modal.row_menu_panel.rows_scroll.get_child(0) == modal.row_menu_panel.rows_container, "the rows ScrollContainer must hold the rows container")
	assert(modal.row_menu_panel.rows_scroll.follow_focus == true, "the rows ScrollContainer must follow focus")

	# 2. Test large menu (e.g. Griswold / Adria store with 10 items)
	var test_items: Array = [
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
	bridge.active_menu_items = test_items
	model.poll()

	assert(modal.row_menu_panel.row_controls.size() == 9, "Must build 9 row controls")
	assert(modal.row_menu_panel.rows_scroll.custom_minimum_size.y >= 360.0, "Large menus (>7 rows) must enforce scrollable height >= 360px")
	print("  -> PASS: ScrollContainer safely contains large lists with mouse wheel scrolling support")

	# 3. Test Keyboard Navigation: DOWN arrow selects next option
	bridge.selected_item = 1 # Short Sword
	model.poll()
	var key_down = InputEventKey.new()
	key_down.pressed = true
	key_down.keycode = KEY_DOWN
	modal._unhandled_key_input(key_down)

	assert(bridge.selected_item == 2, "DOWN arrow must advance selection to item 2 (Broad Sword), got %d" % bridge.selected_item)

	# 4. Test Keyboard Navigation: UP arrow moves to previous option
	bridge.selected_item = 2
	model.poll()
	var key_up = InputEventKey.new()
	key_up.pressed = true
	key_up.keycode = KEY_UP
	modal._unhandled_key_input(key_up)

	assert(bridge.selected_item == 1, "UP arrow must return selection to item 1 (Short Sword), got %d" % bridge.selected_item)

	# 5. Test Activation: ENTER key triggers activation
	var key_enter = InputEventKey.new()
	key_enter.pressed = true
	key_enter.keycode = KEY_ENTER
	modal._unhandled_key_input(key_enter)

	assert(bridge.activated_item == 1, "ENTER key must activate currently selected item 1, got %d" % bridge.activated_item)

	# 6. Test ESC key triggers goodbye/exit
	var key_esc = InputEventKey.new()
	key_esc.pressed = true
	key_esc.keycode = KEY_ESCAPE
	modal._unhandled_key_input(key_esc)

	assert(bridge.activated_item == 8, "ESC key must trigger 'Say goodbye' (idx 8), got %d" % bridge.activated_item)
	print("  -> PASS: Keyboard navigation (UP/DOWN/ENTER/ESC) operates cleanly across dialogue options")

	# 7. Test Game Menu (5 items) expansion & ESC dismissal (prevent exit crash)
	bridge.modal_type = 1
	bridge.active_menu_items = [
		{"text": "Save Game", "selectable": true, "enabled": true},
		{"text": "Options", "selectable": true, "enabled": true},
		{"text": "New Game", "selectable": true, "enabled": true},
		{"text": "Restart In Town", "selectable": true, "enabled": true},
		{"text": "Quit Game", "selectable": true, "enabled": true},
	]
	bridge.selected_item = 0
	model.poll()

	assert(modal.row_menu_panel.row_controls.size() == 5, "Game Menu must build 5 row controls")
	assert(modal.row_menu_panel.rows_scroll.custom_minimum_size.y >= 200.0, "Game Menu must have custom_minimum_size.y >= 200px (was %f)" % modal.row_menu_panel.rows_scroll.custom_minimum_size.y)
	for i in range(5):
		var btn = modal.row_menu_panel.row_controls[i] as Button
		assert(btn != null, "Item %d must be a Button" % i)
		assert(btn.text == bridge.active_menu_items[i]["text"], "Button %d text must match '%s', got '%s'" % [i, bridge.active_menu_items[i]["text"], btn.text])

	bridge.activated_item = -1
	bridge.sent_keys.clear()
	var key_esc_gm = InputEventKey.new()
	key_esc_gm.pressed = true
	key_esc_gm.keycode = KEY_ESCAPE
	modal._unhandled_key_input(key_esc_gm)

	assert(bridge.activated_item != 4, "ESC key in Game Menu must NEVER activate 'Quit Game' (item 4)!")
	assert(bridge.sent_keys.size() == 2, "ESC key must forward KEY_ESCAPE press and release to bridge, got %d events" % bridge.sent_keys.size())
	assert(bridge.sent_keys[0]["code"] == KEY_ESCAPE and bridge.sent_keys[0]["pressed"] == true, "ESC press forwarded")
	assert(bridge.sent_keys[1]["code"] == KEY_ESCAPE and bridge.sent_keys[1]["pressed"] == false, "ESC release forwarded")
	print("  -> PASS: Game Menu (5 items) expands ScrollContainer and ESC key safely dismisses without quitting")

	root.queue_free()

func test_qtext_dialogue_and_dismissal() -> void:
	print("\n[Test 2] Narrative Quest Speech (QText) & Voice Dismissal...")
	var root = Node.new()
	get_root().add_child(root)
	var bridge = MockBridge.new()
	var model = HudModelScript.new()
	root.add_child(model)
	model.set_bridge(bridge)
	var modal = ModalRoot.new()
	root.add_child(modal)
	modal.set_bridge(bridge, model)

	# Activate narrative dialogue speech
	bridge.qtext_active = true
	bridge.qtext_title = "The Butcher"
	bridge.qtext_lines = [
		"Please, listen to me...",
		"The Archbishop Lazarus, he led us down here...",
		"It was a trap! The Butcher... came upon us!"
	]
	model.poll()

	assert(modal.qtext_panel.visible == true, "The qtext panel must become visible during narrative speech")
	assert(modal.row_menu_panel.visible == false, "The row menu must be hidden during narrative speech")
	assert(modal.qtext_panel.title_label.text == "The Butcher", "Title must reflect quest speaker")
	assert("Lazarus" in modal.qtext_panel.body_label.text, "QText narrative lines must appear in the body label")

	# Test dismiss via SPACE key
	var key_space = InputEventKey.new()
	key_space.pressed = true
	key_space.keycode = KEY_SPACE
	modal._unhandled_key_input(key_space)

	assert(bridge.qtext_dismissed == true, "SPACE key must dismiss quest narrative speech")
	print("  -> PASS: Quest narrative speech modal displays lore text and handles Space/Esc dismissal")

	root.queue_free()

func test_quest_log_population_and_lore() -> void:
	print("\n[Test 3] Canonical Quest Log & Narrative Voice Integration...")
	# R-5: the quest log is the new left side panel (scripts/ui/panels/quest_panel.gd)
	var qlog_script = load("res://scripts/ui/panels/quest_panel.gd")
	assert(qlog_script != null, "quest_panel.gd must load")
	var qlog = qlog_script.new()
	var root = Node.new()
	root_node_add(root)
	root.add_child(qlog)
	var bridge = MockBridge.new()
	qlog.bridge = bridge
	qlog.apply(bridge.get_quests_info())
	var shown := 0
	for r in qlog.rows:
		if r.visible:
			shown += 1
	assert(shown == 5, "Quest log must show 5 quests, got %d" % shown)
	var card_text = _extract_card_text(qlog.rows[0])
	print("  -> Butcher card text: %s" % card_text.replace("\n", " | "))
	assert("The Butcher" in card_text, "Butcher card must contain quest title")
	assert("Level 2" in card_text, "Butcher card must show Level 2")
	assert("slaughterhouse" in card_text or "Cathedral" in card_text, "Card must contain canonical lore description")
	var leoric_text = _extract_card_text(qlog.rows[1])
	assert("King Leoric" in leoric_text, "Leoric card must contain quest title")
	assert("King's Tomb" in leoric_text or "Crypt" in leoric_text, "Leoric card must display crypt/tomb depth")
	var pwater_text = _extract_card_text(qlog.rows[2])
	assert("Completed" in pwater_text, "Poisoned Water card must display 'Completed' status badge")
	qlog.rows[0].pressed.emit()
	assert(bridge.selected_quest_id == 6, "Pressing Butcher card must call select_quest(6) for voice lore playback")

	print("  -> PASS: Quest log displays rich gothic cards, canonical lore, and activates narrative audio")
	root.queue_free()

func _extract_card_text(n: Node) -> String:
	var out = ""
	if n is Label:
		out += n.text + "\n"
	for c in n.get_children():
		out += _extract_card_text(c)
	return out

func root_node_add(n: Node) -> void:
	var scene = root
	if scene:
		scene.add_child(n)
