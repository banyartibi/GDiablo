extends SceneTree

# R-5 new HUD: stash side panel (left 4), ground / hover item tooltips and the last old-HUD duties (Tab automap,
# targeting cancel) on the new root (plan 2026-12-06-r5-new-hud.md, Task 11). Engine-free.

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const StashPanel = preload("res://scripts/ui/panels/stash_panel.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

class MockBridge extends RefCounted:
	var calls: Array = []
	var engine_panels := Vector2i(0, 0)
	var hashes := PackedInt64Array([1, 2, 3, 4, 5, 6])
	var cursor := 1
	var hover := false
	var hover_info := {}
	var stash_items: Array = [
		{"slot_id": 15, "name": "Broad Sword", "curs_id": 0, "cell_x": 5, "cell_y": 1, "cell_w": 1, "cell_h": 3, "quality": 1, "can_use": true, "stats": "Damage: 8-16"},
	]
	func _c(n: String, a: Array = []) -> void: calls.append([n, a])
	func called(n: String) -> Array:
		return calls.filter(func(c): return c[0] == n)
	func is_game_running() -> bool: return true
	func is_engine_ready() -> bool: return true
	func is_text_input_active() -> bool: return false
	func set_ui_panels(l: int, r: int) -> void:
		_c("set_ui_panels", [l, r])
		engine_panels = Vector2i(l, r)
	func get_ui_panels() -> Vector2i: return engine_panels
	func get_hud_state_hashes() -> PackedInt64Array: return hashes
	func get_last_action_seq() -> int: return 1
	func get_inventory_version() -> int: return 1
	func get_player_backpack() -> Array: return []
	func get_player_equipment() -> Array: return []
	func get_player_gold() -> int: return 10
	func get_stash_info() -> Dictionary: return {"gold": 2500, "page": 3, "total_pages": 100}
	func get_stash_items() -> Array:
		_c("get_stash_items")
		return stash_items.duplicate(true)
	func stash_change_page(d: int) -> void: _c("stash_change_page", [d])
	func stash_withdraw_gold(g: int) -> void: _c("stash_withdraw_gold", [g])
	func gold_dialog_open_withdraw() -> void: _c("gold_dialog_open_withdraw")
	func click_stash_slot(i: int, s: bool = false, c: bool = false) -> void: _c("click_stash_slot", [i, s, c])
	func get_cursor_id() -> int: return cursor
	func cancel_targeting_cursor() -> void: _c("cancel_targeting_cursor")
	func has_hover_item() -> bool: return hover
	func get_hover_item_info() -> Dictionary:
		_c("get_hover_item_info")
		return hover_info.duplicate()
	func send_key_event(k: int, down: bool) -> void: _c("send_key_event", [k, down])
	func run_key_action(name_there: String, down: bool) -> bool:
		_c("run_key_action", [name_there, down])
		return true
	func get_character_info() -> Dictionary: return {"str_now": 10, "dex_now": 10, "mag_now": 10}
	func get_item_texture(_c: int): return null

func _count_children(n: Node) -> int:
	var c := 0
	for ch in n.get_children(true):
		c += 1 + _count_children(ch)
	return c

func _all_controls(n: Node) -> Array:
	var out: Array = []
	if n is Control:
		out.append(n)
	for ch in n.get_children():
		out.append_array(_all_controls(ch))
	return out

func _initialize() -> void:
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	var mb := MockBridge.new()
	hud.set_bridge(mb)
	hud.model.poll()
	var st = hud.stash_panel

	check("stash hidden and not fetched at start", not st.visible and mb.called("get_stash_items").is_empty())
	# the engine's stash object opens the stash: left 4 + inventory on the right
	mb.engine_panels = Vector2i(4, 1)
	hud.model.poll()
	hud.model.poll()
	check("stash opens left beside inventory when engine opens it", st.visible and hud.inventory_panel.visible and hud.panels.left == 4)
	check("stash fetched once", mb.called("get_stash_items").size() == 1)
	check("page label shows the bridge page as-is (1-based)", st.page_label.text == "Page 3 / 100" and st.gold_label.text.contains("2,500"))
	check("1x3 sword covers three cells", st.cell_owner[15] == 15 and st.cell_owner[25] == 15 and st.cell_owner[35] == 15 and st.cell_owner[45] == -1)

	var before := _count_children(st)
	st.apply({"gold": 0, "page": 1, "total_pages": 100}, [])
	check("page 1 shows Page 1", st.page_label.text == "Page 1 / 100")
	st.apply({"gold": 2500, "page": 3, "total_pages": 100}, mb.stash_items)
	check("page 3 shows Page 3", st.page_label.text == "Page 3 / 100")
	check("apply twice keeps child count", _count_children(st) == before)

	# R-5b Task 1: the shared theme must reach the panel (the «‹›» arrows rendered with Godot's default
	# chrome under pale-gold text = invisible), and every glyph in the panel must exist in the font.
	check("stash panel carries the shared theme", st.theme != null)
	# 2-arg lookup: the 1-arg get_theme_stylebox("normal") resolves the "Control" type in Godot 4.7,
	# not the Button's — probe-verified 2026-12-08 (the panel theme reaches its buttons correctly).
	var nsb: StyleBox = st.prev_button.get_theme_stylebox("normal", "Button")
	check("nav buttons use the dark theme chrome", nsb != null and nsb.bg_color == UiTheme.SLOT_FILL)
	var f := UiTheme.font()
	var glyphs_ok := true
	for c in _all_controls(st):
		if c is Button or c is Label:
			for ch in (c as Control).text:
				if not f.has_char(ch.unicode_at(0)):
					glyphs_ok = false
	check("every glyph in the stash panel exists in the font", glyphs_ok)

	# owner, 2026-12-30: the card follows the thing under the mouse
	var told := []
	st.item_hovered.connect(func(it, _at): told.append(it["name"]))
	st.cells[25].hovered.emit(true)
	var known: Array = mb.stash_items.duplicate(true)
	for it: Dictionary in known:
		it["name"] = "Known " + str(it["name"])
	st.apply({"gold": 2500, "page": 3, "total_pages": 100}, known)
	st.cells[25].hovered.emit(false)
	st.apply({"gold": 2500, "page": 3, "total_pages": 100}, mb.stash_items)
	check("a thing that changes under the mouse says so at once %s" % [told], told.size() == 2 and told[1] == "Known " + told[0])

	mb.calls.clear()
	st.prev_button.pressed.emit()
	st.next_button.pressed.emit()
	check("page arrows call stash_change_page(-1/+1)", mb.called("stash_change_page") == [["stash_change_page", [-1]], ["stash_change_page", [1]]])
	st.cells[25].pressed.emit(MOUSE_BUTTON_LEFT)
	check("cell click goes to click_stash_slot, no refetch", mb.called("click_stash_slot").size() == 1 and mb.called("get_stash_items").is_empty())
	st.cells[25].pressed.emit(MOUSE_BUTTON_RIGHT)
	var rc: Array = mb.called("click_stash_slot")
	check("right click transfers (ctrl-click) the item", rc.size() == 2 and rc[1][1] == [15, false, true])
	st.withdraw_button.pressed.emit()
	# R-5b decision 6: the button opens the typed-amount dialog instead of taking all the gold.
	check("withdraw opens the typed gold dialog", mb.called("gold_dialog_open_withdraw") == [["gold_dialog_open_withdraw", []]])
	mb.calls.clear()
	st.close_requested.emit()
	check("closing the stash panel closes the left side", mb.called("set_ui_panels").size() == 1 and mb.called("set_ui_panels")[0][1][0] == 0)

	# ground item tooltip and the engine's hover tooltip
	hud.show_ground_item_tooltip({"name": "Griswold's Edge", "quality": 2, "min_dam": 4, "max_dam": 12, "req_str": 40}, Vector2(400, 300))
	check("ground tooltip shows", hud.tooltip.visible and hud.tooltip.title_label.text == "Griswold's Edge" and hud.tooltip.stats_text().contains("4 - 12"))
	check("unmet requirement marked", hud.tooltip.stats_text().contains("(! Str: 40 !)"))
	hud.hide_ground_item_tooltip()
	check("ground tooltip hides", not hud.tooltip.visible)
	mb.hover = true
	mb.hover_info = {"name": "Potion of Healing", "quality": 0, "stats": "", "is_inventory": false, "is_monster": false}
	hud.model.poll()
	check("hovered ground item shows the tooltip", hud.tooltip.visible and hud.tooltip.title_label.text == "Potion of Healing")
	mb.hover = false
	hud.model.poll()
	check("tooltip hides when the hover ends", not hud.tooltip.visible)

	# Tab and targeting cancel (moved from the old HUD)
	mb.calls.clear()
	var tab := InputEventKey.new()
	tab.pressed = true
	tab.keycode = KEY_TAB
	hud._handle_key(tab)
	check("Tab asks the engine for the map", mb.called("run_key_action").size() == 1 and mb.called("run_key_action")[0][1] == ["Toggle Automap", true])
	var lit := func(): return [&"automap", &"inventory"].filter(func(b): return hud.bar.places[b].highlighted)
	hud.panels.set_right(0)      # the bag is still open beside the stash
	hud.map_is_shown(true)
	check("the bar's map button is lit while a map is shown", lit.call() == [&"automap"])
	hud.open_inventory()
	check("and stays lit when a window opens", lit.call() == [&"automap", &"inventory"])
	hud.panels.set_right(0)
	hud.map_is_shown(false)
	check("and is dark without one", lit.call() == [])
	mb.cursor = 2
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.pressed = true
	hud._handle_mouse(rmb)
	check("right click cancels a targeting cursor", mb.called("cancel_targeting_cursor").size() == 1)
	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	hud._handle_key(esc)
	check("Esc cancels a targeting cursor", mb.called("cancel_targeting_cursor").size() == 2)

	hud.queue_free()
	print("test_ui_stash: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
