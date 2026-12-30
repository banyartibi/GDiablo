extends SceneTree

# R-5 new HUD: spellbook side panel (left) and speedbook popup (plan 2026-12-06-r5-new-hud.md, Task 9). Engine-free.

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")

const CARD := "Binds a weakened demon. On empty ground: calls your own demon. On a bound one: lets it go. You can have 1 bound, 2 from level 15, 3 from level 30. While they live, your own demon locks 20% of your life and each bound one 10%. You get 5% of the damage of your blows back as life, and 10% of your demons'. You hold only staves, flails and two-handed unique weapons; half of your Vitality (now +17) counts towards what they need, but not towards what armor needs. Flail: You can bind a demon at 50% of its life."

const NOTE := "Serpents in a circle: 8 (16 from spell level 4, 24 from level 8, 32 from level 12). They fly through all enemies they strike. You get 10% of their damage back as life. One cast gives at most 50% of the life your demons leave you."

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
	var page := 0
	var hashes := PackedInt64Array([1, 2, 3, 4, 5, 6])
	var spells: Array = [
		{"id": 1, "type": 1, "name": "Firebolt", "mana_cost": 6, "hotkey": "F1"},
		{"id": 2, "type": 1, "name": "Healing", "mana_cost": 5, "hotkey": ""},
		{"id": 7, "type": 2, "name": "Town Portal", "mana_cost": 0, "hotkey": ""},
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
	func get_player_mana() -> int: return 20
	func get_player_max_mana() -> int: return 30
	func get_player_spell() -> int: return 1
	func get_player_spell_type() -> int: return 1
	func get_available_spells() -> Array: return spells.duplicate(true)
	func get_spell_book_page() -> int: return page
	func set_spell_book_page(p: int) -> void:
		_c("set_spell_book_page", [p])
	func get_spell_book_entries() -> Array:
		_c("get_spell_book_entries")
		if card != "":
			return [{"spell_id": 52, "spell_type": 0, "name": "Bind", "level": 0, "mana": 0, "life_cost": 0, "type_text": "Skill", "can_cast": true, "is_equipped": false, "detail": card}]
		if life_price > 0:
			return [{"spell_id": 53, "spell_type": 1, "name": "Blood Arrow", "level": 1, "mana": 0, "life_cost": life_price, "type_text": "Level 1", "can_cast": true, "is_equipped": false, "detail": "Damage: 6 - 11", "note": NOTE}]
		return [
			{"spell_id": 1, "spell_type": 1, "name": "Firebolt", "level": 3, "mana": 6, "type_text": "Spell", "can_cast": true, "is_equipped": true, "detail": "Damage 4-12"},
			{"spell_id": 2, "spell_type": 1, "name": "Healing", "level": 1, "mana": 5, "type_text": "Spell", "can_cast": false, "is_equipped": false, "detail": "Heals 10"},
		]
	var card := ""
	func get_spell_info(_id: int, type: int) -> Dictionary: return {"detail": card if type == 0 else "Damage: 6 - 11", "note": note}
	var note := ""
	var life_price := 0
	var pages := 5
	func get_spell_book_pages() -> int: return pages
	func select_spell_book_entry(id: int, t: int) -> void: _c("select_spell_book_entry", [id, t])
	func select_spell(id: int, t: int) -> void: _c("select_spell", [id, t])
	func bind_spell_hotkey(id: int, t: int, slot: int) -> void: _c("bind_spell_hotkey", [id, t, slot])
	func quick_cast_hotkey(i: int) -> void: _c("quick_cast_hotkey", [i])
	func get_spell_icon_texture(_a: int, _b: int): return null

func _key(hud, kc: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = kc
	hud._handle_key(ev)

func _last_panels(mb) -> Array:
	var c: Array = mb.called("set_ui_panels")
	return c[c.size() - 1][1] if not c.is_empty() else []

## A place without a spell asks for one (owner, 2026-12-28): its key, a click on it, the right button in the world.
func _empty_places(hud, mb) -> void:
	var book = hud.speedbook
	mb.spells = [{"id": 1, "type": 1, "name": "Firebolt", "mana_cost": 6, "hotkey": "F1"}, {"id": 2, "type": 1, "name": "Healing", "mana_cost": 5, "hotkey": ""}]
	hud.bar.apply_skills(1, 1, mb.spells)
	hud._on_skills_changed(1, 1, mb.spells)
	hud.bar.visible = true
	hud.bar.layout_for(Vector2(2560, 1440))
	mb.calls.clear()
	_key(hud, KEY_3)
	check("3 without a spell opens the Speedbook and casts nothing", book.visible and mb.called("quick_cast_hotkey").is_empty())
	check("it says for which place: %s" % book.heading.text, book.heading.text == "Choose skill 3")
	var place: Rect2 = hud.bar.places[&"quick_3"].get_global_rect()
	check("and stands over the bar, clear of the demons' sign %s %s" % [book.get_rect(), hud.bar.demons.get_rect()], book.position.x >= hud.bar.demons.get_rect().end.x and book.position.x <= place.end.x and book.get_rect().end.y <= place.position.y)
	var there: Vector2 = book.position
	check("the place it is for is lit, no other but the readied spell's", hud.bar.places[&"quick_3"].highlighted and hud.bar.places[&"quick_1"].highlighted and not hud.bar.places[&"quick_2"].highlighted and not hud.bar.places[&"quick_4"].highlighted)
	book.slots[1].pressed.emit(MOUSE_BUTTON_LEFT)
	check("a click on a spell puts it there: %s" % [mb.calls], mb.called("bind_spell_hotkey") == [["bind_spell_hotkey", [2, 1, 2]]] and not book.visible)
	check("the right button keeps its own", mb.called("select_spell").is_empty())
	check("and the light is out", not hud.bar.places[&"quick_3"].highlighted)
	mb.calls.clear()
	_key(hud, KEY_1)
	check("1 has a spell: it is cast", mb.called("quick_cast_hotkey") == [["quick_cast_hotkey", [0]]] and not book.visible)
	_key(hud, KEY_3)
	_key(hud, KEY_4)
	check("another empty one: the book is for that one now", book.visible and book.heading.text == "Choose skill 4")
	_key(hud, KEY_4)
	check("the same key again closes it", not book.visible)
	hud.bar.place_pressed.emit(&"quick_4", MOUSE_BUTTON_LEFT)
	check("a click on the empty place does the same", book.visible and book.heading.text == "Choose skill 4")
	hud.bar.place_pressed.emit(&"right", MOUSE_BUTTON_RIGHT)
	check("a right click on the right button's place: now for that", book.visible and book.heading.text == "Right mouse button")
	check("at the same spot for every place (owner): %s %s" % [there, book.position], book.position == there)
	mb.calls.clear()
	book.slots[1].pressed.emit(MOUSE_BUTTON_LEFT)
	check("which readies the spell and binds none", mb.called("select_spell") == [["select_spell", [2, 1]]] and mb.called("bind_spell_hotkey").is_empty())
	_key(hud, KEY_4)
	_key(hud, KEY_ESCAPE)
	_key(hud, KEY_S)
	check("S after that is for the right button again", book.visible and book.heading.text == "Right mouse button")
	_key(hud, KEY_S)
	_right_click(hud)
	check("the right button with a spell belongs to the world", not book.visible)
	hud.bar.apply_skills(-1, -1, mb.spells)
	_right_click(hud)
	check("without one it opens the book", book.visible and book.heading.text == "Right mouse button")
	book.close()
	check("the tip of an empty place says it: %s" % hud.bar.places[&"quick_4"].tooltip_text, "Choose skill 4" in hud.bar.places[&"quick_4"].tooltip_text)


func _right_click(hud) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ev.position = Vector2(900, 400)
	hud._unhandled_input(ev)


func _initialize() -> void:
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	var mb := MockBridge.new()
	hud.set_bridge(mb)
	hud.model.poll()
	var book = hud.spellbook_panel

	check("spellbook hidden at start and not fetched", not book.visible and mb.called("get_spell_book_entries").is_empty())
	_key(hud, KEY_C)
	_key(hud, KEY_B)
	check("B opens spellbook left and closes character", _last_panels(mb) == [3, 0] and book.visible and not hud.character_panel.visible)
	hud.model.poll()
	check("spellbook fetched once when shown", mb.called("get_spell_book_entries").size() == 1)
	check("entries shown", book.entry_rows[0].visible and book.entry_rows[1].visible and not book.entry_rows[2].visible)
	check("entry name and level", book.entry_names[0].text.contains("Firebolt") and book.entry_names[0].text.contains("3"))
	check("equipped entry highlighted", book.entry_rows[0].highlighted)
	check("uncastable entry dimmed", book.entry_rows[1].modulate.a < 0.9)
	hud.model.poll()
	check("no refetch while hash unchanged", mb.called("get_spell_book_entries").size() == 1)

	mb.calls.clear()
	book.page_buttons[2].pressed.emit()
	check("page tab calls set_spell_book_page", mb.called("set_spell_book_page") == [["set_spell_book_page", [2]]])
	book.entry_rows[1].pressed.emit(MOUSE_BUTTON_LEFT)
	check("entry click selects spell", mb.called("select_spell_book_entry") == [["select_spell_book_entry", [2, 1]]])
	mb.page = 2
	mb.hashes[3] = 77
	hud.model.poll()
	check("page change refetches and marks the tab", mb.called("get_spell_book_entries").size() == 1 and book.page_buttons[2].button_pressed)

	check("five page tabs", book.page_buttons.filter(func(b): return b.visible).size() == 5)
	mb.life_price = 2                    # the Warlock (item 105)
	mb.pages = 6
	mb.hashes[3] = 78
	hud.model.poll()
	check("his book has one page more", book.page_buttons.filter(func(b): return b.visible).size() == 6)
	check("a price in life", book.entry_rows[0].badge_label.text == "2" and book.entry_details[0].text.contains("2 life"))
	check("what comes back to him, on a line of its own", book.entry_details[0].text.ends_with("Damage: 6 - 11\n" + NOTE))
	check("in the colour of life", book.entry_rows[0].badge_label.get_theme_color("font_color") == book.UiTheme.LIFE_TEXT)
	mb.card = CARD
	mb.hashes[3] = 80
	hud.model.poll()
	await process_frame
	await process_frame
	var text: Label = book.entry_details[0]
	check("a skill's long text is all there, on several lines", text.text.contains(CARD) and text.get_line_count() >= 3 and text.get_visible_line_count() == text.get_line_count())
	check("and the panel stays as wide as it was", absf(book.size.x - book.WIDTH) < 2.0)
	mb.card = ""
	mb.life_price = 0
	mb.hashes[3] = 79
	hud.model.poll()
	check("and mana again in its own", book.entry_rows[0].badge_label.get_theme_color("font_color") == book.UiTheme.COUNT_TEXT)

	_key(hud, KEY_B)
	check("B again closes the spellbook", _last_panels(mb) == [0, 0] and not book.visible)

	# speedbook popup
	var sp = hud.speedbook
	check("speedbook starts hidden", not sp.visible)
	_key(hud, KEY_S)
	check("S toggles speedbook with one slot per available spell", sp.visible and sp.visible_slot_count() == 3)
	mb.calls.clear()
	sp.slots[1].hovered.emit(true)
	_key(hud, KEY_2)
	check("speedbook hover + 2 binds hotkey 1", mb.called("bind_spell_hotkey") == [["bind_spell_hotkey", [2, 1, 1]]] and mb.called("quick_cast_hotkey").is_empty())
	sp.slots[1].hovered.emit(false)
	mb.calls.clear()
	sp.slots[2].pressed.emit(MOUSE_BUTTON_LEFT)
	check("speedbook click selects and closes", mb.called("select_spell") == [["select_spell", [7, 2]]] and not sp.visible)
	mb.card = CARD
	mb.spells.append({"id": 52, "type": 0, "name": "Bind", "mana_cost": 0, "life_cost": 0, "hotkey": ""})
	_key(hud, KEY_S)
	sp.set_spells(mb.spells, 1, 1)
	var tip: String = sp.slots[3].tooltip_text
	check("a skill's tip has its text, in short lines", tip.replace("\n", " ").contains(CARD) and Array(tip.split("\n")).all(func(l): return l.length() <= 60))
	check("and no price", not tip.contains("Mana"))
	mb.note = NOTE
	sp.set_spells(mb.spells, 1, 1)
	var lines: PackedStringArray = sp.slots[0].tooltip_text.split("\n")
	check("a spell's tip: price, damage, then what comes back: %s" % [lines], lines.size() >= 4 and lines[1].contains("Mana") and lines[2] == "Damage: 6 - 11" and " ".join(lines.slice(3)) == NOTE)
	mb.note = ""
	mb.spells.pop_back()
	mb.card = ""
	_key(hud, KEY_S)
	_key(hud, KEY_S)
	_key(hud, KEY_S)
	check("S twice closes", not sp.visible)
	_key(hud, KEY_S)
	_key(hud, KEY_ESCAPE)
	check("Esc closes the speedbook", not sp.visible)
	mb.calls.clear()
	_key(hud, KEY_1)
	check("1 without the speedbook quick-casts", mb.called("quick_cast_hotkey") == [["quick_cast_hotkey", [0]]])

	await _empty_places(hud, mb)

	hud.queue_free()
	print("test_ui_spellbook: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
