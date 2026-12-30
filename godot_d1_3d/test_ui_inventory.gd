extends SceneTree

# R-5 new HUD: side panel, item tooltip, inventory panel and the model's inventory topic (plan
# 2026-12-06-r5-new-hud.md, Task 7). Engine-free.

const HudModel = preload("res://scripts/ui/hud_model.gd")
const InventoryPanel = preload("res://scripts/ui/panels/inventory_panel.gd")
const UiItemTooltip = preload("res://scripts/ui/components/ui_item_tooltip.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")
const UiSidePanel = preload("res://scripts/ui/components/ui_side_panel.gd")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

class MockBridge extends RefCounted:
	var calls: Array = []
	var hashes := PackedInt64Array([11, 22, 33, 44, 55, 66])
	var backpack: Array = [
		{"slot_id": 0, "name": "Short Bow", "curs_id": 0, "cell_x": 2, "cell_y": 0, "cell_w": 2, "cell_h": 3, "quality": 0, "can_use": true, "stats": "Damage: 1-4"},
		{"slot_id": 1, "name": "Potion of Healing", "type": 1, "curs_id": 0, "cell_x": 5, "cell_y": 0, "cell_w": 1, "cell_h": 1, "quality": 0, "can_use": true, "stats": ""},
	]
	var equipment: Array = [{"slot_id": 0, "name": "Cap", "curs_id": 0, "quality": 1, "can_use": true, "stats": "Armor: 3"}]
	var backpack_calls := 0
	var cursor := 1
	func _c(n: String, a: Array = []) -> void: calls.append([n, a])
	func called(n: String) -> Array:
		return calls.filter(func(c): return c[0] == n)
	func is_game_running() -> bool: return true
	func get_hud_state_hashes() -> PackedInt64Array: return hashes
	func get_inventory_version() -> int: return 1
	func get_last_action_seq() -> int: return 1
	func get_player_backpack() -> Array:
		backpack_calls += 1
		return backpack.duplicate(true)
	func get_player_equipment() -> Array: return equipment.duplicate(true)
	func get_player_gold() -> int: return 1234
	func get_belt_items() -> Array: return []
	func get_cursor_id() -> int: return cursor
	func click_inventory_slot(t: int, i: int, s: bool = false, c: bool = false) -> void: _c("click_inventory_slot", [t, i, s, c])
	func use_inventory_slot(t: int, i: int) -> void: _c("use_inventory_slot", [t, i])
	func cancel_targeting_cursor() -> void: _c("cancel_targeting_cursor")
	func get_item_texture(_c: int): return null

class MockHud extends Node:
	var used: Array = []
	func use_inventory_item(slot_type: int, idx: int, item: Dictionary) -> void:
		used.append([slot_type, idx, item.get("name", "")])

## The belt lies in the bag (plan item 145): its eight places with their keys, and nothing worn covers another thing.
func _belt(inv) -> void:
	var worn: Array = inv.equip_slots.map(func(s): return s.get_rect())
	var belt: Array = inv.belt_slots.map(func(s): return s.get_rect())
	check("eight places %s" % [belt], belt.size() == 8)
	var all: Array = worn + belt + [Rect2(inv.grid.position, inv.grid.size), inv.gold_plate.get_rect()]
	var hit := []
	for a in all.size():
		if not Rect2(Vector2.ZERO, inv.board.custom_minimum_size).encloses(all[a]):
			hit.append(all[a])
		for b in range(a + 1, all.size()):
			if all[a].grow(3.0).intersects(all[b].grow(3.0)):
				hit.append([a, b, all[a], all[b]])
	check("no two places meet, and all are in the bag %s" % [hit], hit.is_empty())
	inv.apply_belt([{"name": "Potion of Healing", "type": 1, "count": 2, "can_use": true}, {}, {"name": "Scroll of Identify", "type": 8, "count": 1, "can_use": true}])
	check("a potion with its number", inv.belt_slots[0].icon != null and inv.belt_slots[0].count_label.text == "2" and inv.belt_slots[0].count_label.visible)
	check("an empty place", inv.belt_slots[1].icon == null and inv.belt_slots[7].icon == null)
	check("what a click does: %s" % inv.belt_slots[2].tooltip_text, "Read Scroll" in inv.belt_slots[2].tooltip_text and "Move" in inv.belt_slots[2].tooltip_text and "[F3]" in inv.belt_slots[2].tooltip_text)
	check("each has its key under it", inv.belt_keys.map(func(l): return l.text) == ["F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8"])
	var clicks := []
	inv.belt_slot_pressed.connect(func(i, button, shift): clicks.append([i, button, shift]))
	inv.belt_slots[2].pressed.emit(MOUSE_BUTTON_RIGHT)
	inv.belt_slots[7].pressed.emit(MOUSE_BUTTON_LEFT)
	check("a click is told with its place %s" % [clicks], clicks == [[2, MOUSE_BUTTON_RIGHT, false], [7, MOUSE_BUTTON_LEFT, false]])
	KeyMap.path = "user://test_ui_inventory_keys.cfg"
	KeyMap.set_key("belt_1", KEY_BACKSPACE)
	inv.place_items(1.0)
	check("another key: %s" % inv.belt_keys[0].text, inv.belt_keys[0].text == "Bsp" and "[%s]" % KeyMap.short("belt_1") in inv.belt_slots[0].tooltip_text)
	KeyMap.reset()
	DirAccess.remove_absolute(KeyMap.path)
	KeyMap.path = KeyMap.PATH
	inv.place_items(1.0)


# Owner, 2026-12-30: a thing just identified kept its old words until the mouse had left it and come back.
func _card_follows(inv, mb, model) -> void:
	inv.visible = true
	model.want(&"inventory", true)
	var told := []
	var gone := [0]
	inv.item_hovered.connect(func(it, _at): told.append(it["stats"]))
	inv.item_unhovered.connect(func(): gone[0] += 1)
	inv.cells[13].hovered.emit(true)
	mb.backpack[0]["stats"] = "Damage: 1-4\nchance to hit: +4%"
	mb.hashes[0] = 15
	model.poll()
	check("identified under the mouse, it says so at once %s" % [told], told == ["Damage: 1-4", "Damage: 1-4\nchance to hit: +4%"])
	var bow: Dictionary = mb.backpack.pop_front()
	gone[0] = 0
	mb.hashes[0] = 16
	model.poll()
	check("taken up, its card goes", gone[0] == 1 and told.size() == 2)
	mb.backpack.push_front(bow)
	inv.cells[13].hovered.emit(false)
	told.clear()
	mb.hashes[0] = 17
	model.poll()
	check("with the mouse elsewhere nothing comes up", told.is_empty())
	inv.equip_slots[0].hovered.emit(true)
	mb.equipment[0]["stats"] = "Armor: 3\nMagic +5"
	mb.hashes[0] = 18
	model.poll()
	check("the same for what he wears %s" % [told], told == ["Armor: 3", "Armor: 3\nMagic +5"])
	inv.equip_slots[0].hovered.emit(false)


func _count_children(n: Node) -> int:
	var c := 0
	for ch in n.get_children(true):
		c += 1 + _count_children(ch)
	return c

## (how colourful, how bright) a picture is.
func _colour(t: Texture2D) -> Vector2:
	var im := t.get_image()
	var sum := Vector2.ZERO
	var weight := 0.0
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			sum += Vector2(maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)), c.get_luminance()) * c.a
			weight += c.a
	return sum / maxf(weight, 1.0)


func _initialize() -> void:
	var mb := MockBridge.new()
	var model = HudModel.new()
	root.add_child(model)
	model.set_bridge(mb)
	var hud := MockHud.new()
	root.add_child(hud)
	var inv = InventoryPanel.new()
	root.add_child(inv)
	inv.bind(model, mb, hud)

	check("inventory panel is a side panel", inv is PanelContainer and inv.has_signal("close_requested"))
	check("7 equipment slots and 40 cells", inv.equip_slots.size() == 7 and inv.cells.size() == 40)

	# hidden panel fetches nothing; showing it fetches once
	inv.visible = false
	for i in range(10):
		model.poll()
	check("hidden panel fetches nothing", mb.backpack_calls == 0)
	inv.visible = true
	model.poll()
	model.poll()
	check("shown panel fetches once", mb.backpack_calls == 1)
	check("apply ran once", inv.apply_count == 1)

	# 2x3 item covers six cells, potion one
	var covered := true
	for c in [2, 3, 12, 13, 22, 23]:
		if inv.cell_owner[c] != 2:
			covered = false
	check("2x3 item covers six cells", covered and inv.cell_owner[4] == -1 and inv.cell_owner[32] == -1)
	check("1x1 item covers its cell", inv.cell_owner[5] == 5)
	check("gold label", inv.gold_label.text.contains("1,234"))
	check("equipment slot 0 has the cap", inv.equip_items[0].get("name", "") == "Cap")

	var before := _count_children(inv)
	inv.apply(mb.equipment, mb.backpack, 99)
	inv.apply([], [], 0)
	inv.apply(mb.equipment, mb.backpack, 1234)
	check("apply twice keeps child count", _count_children(inv) == before)

	# Review Focus 5: two clicks in one frame push two actions and no rebuild
	var applies: int = inv.apply_count
	var inv_signals := [0]
	model.inventory_changed.connect(func(_e, _b, _g): inv_signals[0] += 1)
	inv.cells[5].pressed.emit(MOUSE_BUTTON_LEFT)
	inv.cells[5].pressed.emit(MOUSE_BUTTON_LEFT)
	check("double click pushes two actions", mb.called("click_inventory_slot").size() == 2)
	check("no rebuild until hash changes", inv.apply_count == applies)
	model.poll()
	check("no signal while the hash is unchanged", inv_signals[0] == 0)
	mb.hashes[0] = 12
	mb.backpack[1]["cell_x"] = 6
	model.poll()
	check("hash change emits inventory_changed once", inv_signals[0] == 1 and inv.apply_count == applies + 1)
	check("moved potion follows the data", inv.cell_owner[6] == 6 and inv.cell_owner[5] == -1)

	# right click uses through the HUD (native handover lives there), equipment left click
	inv.cells[13].pressed.emit(MOUSE_BUTTON_RIGHT)
	check("right click on an item uses it via the HUD", hud.used.size() == 1 and hud.used[0][0] == 1 and hud.used[0][2] == "Short Bow")
	inv.equip_slots[0].pressed.emit(MOUSE_BUTTON_LEFT)
	var eq_clicks: Array = mb.called("click_inventory_slot").filter(func(c): return c[1][0] == 0)
	check("equipment left click", eq_clicks.size() == 1 and eq_clicks[0][1][1] == 0)
	mb.cursor = 2
	mb.calls.clear()
	inv.cells[13].pressed.emit(MOUSE_BUTTON_RIGHT)
	check("right click while targeting cancels instead of using", mb.called("cancel_targeting_cursor").size() == 1 and hud.used.size() == 1)
	mb.cursor = 1

	# owner, 2026-12-27: a two-handed weapon is drawn in the other hand's place too, in grey
	var worn: Array = mb.equipment
	mb.equipment = [{"slot_id": 4, "name": "Great Sword", "curs_id": 110, "quality": 0, "place": "hands", "can_use": true, "stats": ""}]
	mb.hashes[0] = 13
	model.poll()
	var shade: Texture2D = inv.equip_slots[5].icon_rect.texture
	var own: Texture2D = inv.equip_slots[4].icon_rect.texture
	check("a two-handed weapon is seen in both hands", shade != null and own != null and shade != own and inv.equip_slots[5].icon_rect.visible)
	check("the second is grey and darker %s %s" % [_colour(shade), _colour(own)], shade != null and _colour(shade).x < 0.02 and _colour(own).x > 0.02 and _colour(shade).y < _colour(own).y * 0.8)
	var told := []
	inv.item_hovered.connect(func(it, _at): told.append(it["name"]))
	inv.equip_slots[5].hovered.emit(true)
	check("the mouse on it tells of the weapon", told == ["Great Sword"])
	mb.equipment[0]["place"] = "hand"
	mb.hashes[0] = 14
	model.poll()
	check("a one-handed one leaves the other place empty", not inv.equip_slots[5].icon_rect.visible and inv.equip_slots[4].icon_rect.visible)
	mb.equipment = worn
	_card_follows(inv, mb, model)

	_belt(inv)

	# tooltip
	var tip = UiItemTooltip.new()
	root.add_child(tip)
	tip.show_item({"name": "Cap of the Owl", "quality": 1, "stats": "Armor: 3\nMagic +5", "can_use": true}, Vector2(100, 100))
	check("tooltip shows name and stats", tip.visible and tip.title_label.text == "Cap of the Owl" and tip.stats_text().contains("Magic +5"))
	check("magic name is blue", tip.title_label.get_theme_color("font_color").b > 0.8)
	# owner, 2026-12-27: what a prefix, a suffix or a unique item's nature adds must stand out
	var blues := func() -> Array: return tip.stat_labels.filter(func(l): return l.visible and l.get_theme_color("font_color") == tip.COLOR_MAGIC).map(func(l): return l.text)
	tip.show_item({"name": "Bronze Bow of readiness", "quality": 1, "stats": "Damage: 1-4  Dur: 18/30\nchance to hit: +4%\nquick attack\nRequired Dexterity: 20",
		"powers": ["chance to hit: +4%", "quick attack"], "can_use": true}, Vector2(100, 100))
	check("its powers are blue, nothing else: %s" % [blues.call()], blues.call() == ["chance to hit: +4%", "quick attack"] and tip.stats_text().split("\n").size() == 5)
	tip.show_item({"name": "Flail", "quality": 0, "stats": "Damage: 2-12  Dur: 32/32\nhis alone", "class_lines": ["his alone"], "can_use": true}, Vector2(100, 100))
	check("what a thing does for this hero alone is orange", tip.stat_labels.filter(func(l): return l.visible and l.get_theme_color("font_color") == tip.COLOR_CLASS).map(func(l): return l.text) == ["his alone"])
	var long := "Demonic Fury applies to you too with a flail: faster blows, 50% more damage, 20% of it comes back as life"
	tip.show_item({"name": "Flail", "quality": 0, "stats": "Damage: 2-12\n" + long, "class_lines": [long], "can_use": true}, Vector2(100, 100))
	check("a long line is broken, not the card made wide: %s" % [tip.size], tip.size.x <= tip.WIDEST + 40.0 and tip.stats_text().replace("\n", " ") == "Damage: 2-12 " + long)
	tip.show_ground_item({"name": "Short Bow", "min_dam": 1, "max_dam": 4, "magic_desc": "+10 to Strength | Steals 20% Life", "value": 40}, {}, Vector2(100, 100))
	check("on the floor too: %s" % [blues.call()], blues.call() == ["• +10 to Strength", "• Steals 20% Life"])
	tip.show_item({"name": "Cap", "quality": 0, "stats": "Armor: 3", "can_use": true}, Vector2(100, 100))
	check("a plain item has none left over", blues.call().is_empty())
	tip.hide_item()
	check("tooltip hides", not tip.visible)
	tip.show_item({"name": "Potion of Healing", "type": 1, "stats": "", "quality": 0, "can_use": true}, Vector2.ZERO)
	check("potion without stats gets the use hint", tip.stats_text().contains("Drink"))

	var sp = UiSidePanel.new()
	sp.title = "Test"
	root.add_child(sp)
	var closed := [false]
	sp.close_requested.connect(func(): closed[0] = true)
	sp.close_button.pressed.emit()
	check("side panel close button", closed[0] and sp.title_label.text == "Test")

	print("test_ui_inventory: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
