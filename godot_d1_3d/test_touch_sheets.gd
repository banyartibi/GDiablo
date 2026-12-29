extends "res://touch_test_kit.gd"

# Plan item 88, stage 3, task 5: character, spellbook and quests under the thumb.

const Icons = preload("res://scripts/ui/icon_provider.gd")


const CARD := "Binds a weakened demon. On empty ground: calls your own demon. On a bound one: lets it go. You can have 1 bound, 2 from level 15, 3 from level 30. While they live, your own demon locks 20% of your life and each bound one 10%. You get 5% of the damage of your blows back as life, and 10% of your demons'. You hold only staves, flails and two-handed unique weapons; half of your Vitality (now +17) counts towards what they need, but not towards what armor needs. Flail: You can bind a demon at 50% of its life."


func _tests() -> void:
	await _test_character()
	await _test_points()
	await _test_spells()
	await _test_spell_to_slot()
	await _test_long_card()
	await _test_quests()
	await _test_list_scrolls()
	await _test_shapes()


func _test_character() -> void:
	bridge.info["to_hit"] = 71
	await _open(PanelManager.LEFT_CHARACTER, 0)
	var page = touch.sheet.pages[&"hero"]
	_check(page.visible and page.head == ["Aidan", "Level 7 Warrior"], "who he is: %s" % [page.head])
	_check(page.experience == "9,000 / 12,000", "his experience (%s)" % page.experience)
	_check(page.attributes == [["Strength", "45", "40"], ["Magic", "10", ""], ["Dexterity", "20", ""], ["Vitality", "30", ""]], "four attributes, the base where it differs: %s" % [page.attributes])
	_check(page.values == [["Damage", "4-12"], ["To hit", "71%"], ["Armor", "25"], ["Life", "80 / 90"], ["Mana", "5 / 10"], ["Resist magic", "0%"], ["Resist fire", "10%"], ["Resist lightning", "0%"]],
		"the rest as the PC's sheet has it: %s" % [page.values])
	bridge.pact = {"held_life": 24, "limit": 2, "demon_id": 0, "demon_hp": 15, "demon_max_hp": 20, "demon_name": "Hellspawn", "demon_alive": true,
		"demon_to_hit": 51, "demon_dmg_min": 2, "demon_dmg_max": 6, "demon_armor": 6, "bound_ones": [{"name": "Fallen One", "hp": 3, "max_hp": 4}]}
	await _frames()
	_check(page.values.size() == 8 and page.demons == [["Hellspawn", "15 / 20"], ["Damage", "2-6"], ["To hit", "51%"], ["Armor", "6"], ["Bound demons", "1 / 2"], ["Fallen One", "3 / 4"]], "a Warlock's demons below: %s" % [page.demons])
	bridge.pact = {}
	await _frames()
	_check(page.demons.is_empty(), "nobody else has them")


func _test_points() -> void:
	var page = touch.sheet.pages[&"hero"]
	_check(page.plus.all(func(b): return not b.visible), "no plus without points")
	bridge.info["stat_pts"] = 5
	bridge.info["mag_base"] = 50
	await _frames()
	_check(page.plus.all(func(b): return b.visible) and page.plus.map(func(b): return b.enabled) == [true, false, true, true], "with points four, grey where the class has its maximum")
	await _tap(page.plus[2].get_global_rect().get_center())
	_check(bridge.take() == [["point", 2]], "one press, one point")
	await _tap(page.plus[1].get_global_rect().get_center())
	_check(bridge.take().is_empty(), "the grey one does nothing")
	_check(touch.hero.marked, "the fight screen's button has its mark")
	bridge.info["stat_pts"] = 0
	await _frames()
	_check(page.plus.all(func(b): return not b.visible), "all given, all gone")


func _spell(id: int, type: int, name: String, mana := 0, hotkey := "") -> Dictionary:
	return {"id": id, "type": type, "name": name, "mana_cost": mana, "hotkey": hotkey}


func _test_spells() -> void:
	bridge.spells = [_spell(26, 0, "Staff Recharge"), _spell(1, 1, "Firebolt", 6, "F1"), _spell(2, 1, "Healing", 5), _spell(7, 2, "Town Portal"), _spell(3, 3, "Lightning")]
	bridge.seq += 1
	await _open(PanelManager.LEFT_SPELLBOOK, 0)
	var page = touch.sheet.pages[&"book"]
	var cells: Array = page.cells.filter(func(c): return c.visible)
	_check(cells.size() == 5 and cells.all(func(c): return c.size.x >= 9.0 * PX_MM - 0.5), "every spell, skill, scroll and charge, 9 mm each")
	await _tap(cells[1].get_global_rect().get_center())
	_check(page.lines == ["Level 3", "6 mana", "Damage: 4-9"] and page.chosen == [1, 1], "a tap says level, mana and damage (%s)" % [page.lines])
	_check(bridge.take().is_empty(), "and does nothing else")
	await _tap(cells[3].get_global_rect().get_center())
	_check(page.lines == ["2 Scrolls"], "a scroll: how many (%s)" % [page.lines])


func _test_spell_to_slot() -> void:
	var page = touch.sheet.pages[&"book"]
	_check(page.places.size() == 5 and page.places[0].picture == Icons.spell_icon(bridge, 1, 1) and page.places[1].picture == null, "the five skills as the fight screen has them")
	await _tap(page.cells[2].get_global_rect().get_center())
	_check(page.places.all(func(p): return p.lit), "with a spell chosen they light up")
	await _tap(page.places[3].get_global_rect().get_center())
	_check(bridge.take() == [["bind", 2, 1, 3]], "spell, then place: bound")
	bridge.info_extra = {"life_cost": 2, "mana": 0}
	page._show()
	_check(page.lines == ["Level 3", "2 life", "Damage: 4-9"], "a price in life (%s)" % [page.lines])
	bridge.info_extra = {"life_cost": 2, "mana": 0, "note": "You get 15% of its damage back as life."}
	page._show()
	_check(" ".join(page.lines) == "Level 3 2 life Damage: 4-9 You get 15% of its damage back as life." and page.lines[2] == "Damage: 4-9", "what comes back, under its damage (%s)" % [page.lines])
	bridge.info_extra = {"type_text": "Skill", "mana": 0, "detail": CARD}
	page._show()
	var wide: float = page.layout["left"].size.x
	_check(" ".join(page.lines) == "Skill " + CARD and page.lines.size() >= 5, "a skill's long text on several lines (%s)" % [page.lines])
	_check(page.lines.all(func(l): return page.letters.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, page.text_px(l, page.TEXT)).x <= wide), "each as wide as its place at most")
	bridge.info_extra = {}
	bridge.spells[2]["hotkey"] = "F4"
	bridge.seq += 1
	await _frames()
	_check(page.places[3].picture != null and touch.skills[3].spell.get("name", "") == "Healing", "the place and the fight screen show it")
	bridge.ready = [7, 2]
	bridge.seq += 1
	await _frames()
	_check(page.places[4].picture == Icons.spell_icon(bridge, 7, 2) and touch.skills[4].spell.get("name", "") == "Town Portal", "the fifth is the right mouse button's")
	bridge.spells = bridge.spells.slice(0, 2)
	bridge.seq += 1
	await _frames()
	_check(page.chosen.is_empty() and page.lines.is_empty() and page.places.all(func(p): return not p.lit), "a spell he no longer has is not chosen any more")
	await _tap(page.places[2].get_global_rect().get_center())
	_check(bridge.take().is_empty(), "a place without a spell: nothing")


# Owner, 2026-12-27 (0.2.5 on his phone): Bind's words ran on over "Skills" and the places, and no finger moved them.
func _test_long_card() -> void:
	bridge.spells = [_spell(26, 0, "Bind"), _spell(1, 1, "Firebolt", 6, "F1")]
	bridge.seq += 1
	for shape in [[Vector2(2000, 923), 14.4], [Vector2(1920, 1080), 17.4], [Vector2(2048, 1536), 10.4], [SCREEN, PX_MM]]:
		await _glass(shape[0], shape[1])
		await _open(PanelManager.LEFT_SPELLBOOK, 0)
		var page = touch.sheet.pages[&"book"]
		bridge.info_extra = {"type_text": "Skill", "mana": 0, "detail": " ".join([CARD, CARD, CARD, CARD])}
		await _tap(page.cells[0].get_global_rect().get_center())
		var words = page.words
		var box: Rect2 = words.get_global_rect()
		_check(words.visible and words.rows.map(func(r): return r["text"]) == page.lines, "%s: the words are a list" % shape[0])
		_check(box.end.y <= page.places[0].get_global_rect().position.y - 4.0 * shape[1] and touch.sheet.layout["left"].encloses(box), "%s: it ends above the places and their heading" % shape[0])
		var own: Array = page.places.map(func(p): return p.get_global_rect())
		_check(own.all(func(r): return r.size.x >= 6.5 * shape[1] and touch.sheet.layout["left"].encloses(r)) and range(1, 5).all(func(i): return not own[i].intersects(own[i - 1])), "%s: five places of %.1f mm" % [shape[0], own[0].size.x / shape[1]])
		_check(page.lines.all(func(l): return page.letters.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, page.text_px(l, page.TEXT)).x <= box.size.x - 2.5 * shape[1]), "%s: no line is made smaller to fit" % shape[0])
		var last: int = words.rows.size() - 1
		_check(words.row_rect(last).end.y > box.end.y, "%s: four times the card is more than fits" % shape[0])
		await _pull(box.get_center(), box.get_center() - Vector2(0, 400 * shape[1]))
		_finger(box.get_center() - Vector2(0, 400 * shape[1]), false)
		await _frames(20)
		_check(words.row_rect(last).end.y <= box.end.y + 1.0, "%s: the finger brings its end" % shape[0])
		bridge.seq += 1
		await _frames()
		_check(words.scrolled > 0.0, "%s: and it stays there when the engine tells its spells again" % shape[0])
		bridge.info_extra = {}
		await _tap(page.cells[1].get_global_rect().get_center())
		_check(words.scrolled == 0.0 and words.row_rect(words.rows.size() - 1).end.y <= words.get_global_rect().end.y, "%s: a short one begins at its top and is whole" % shape[0])
	bridge.spells = []
	bridge.seq += 1
	await _frames()
	_check(not touch.sheet.pages[&"book"].words.visible, "no spell, no words")


func _test_quests() -> void:
	bridge.quests = [{"idx": 6, "name": "The Butcher", "is_finished": true, "level": 2}, {"idx": 12, "name": "The Curse of King Leoric", "is_finished": false, "level": 3}, {"idx": 13, "name": "Poisoned Water Supply", "is_finished": false, "level": 2}]
	await _open(PanelManager.LEFT_QUESTS, 0)
	var page = touch.sheet.pages[&"quests"]
	_check(page.list.rows.map(func(r): return r["text"]) == ["Open", "The Curse of King Leoric", "Poisoned Water Supply", "Done", "The Butcher"], "open ones first, done ones apart: %s" % [page.list.rows.map(func(r): return r["text"])])
	_check(page.quest.is_empty() and _button(page, "Hear it again") == null, "nothing chosen yet")
	await _tap(page.list.row_rect(1).get_center())
	_check(page.quest.get("name", "") == "The Curse of King Leoric" and "Skeleton King" in page.story, "a tap shows it on the right")
	_check(bridge.take().is_empty(), "the engine does not start to speak")
	await _press(page, "Hear it again")
	_check(bridge.take() == [["quest", 12]], "it does on its own button")
	await _tap(page.list.row_rect(0).get_center())
	_check(page.quest.get("name", "") == "The Curse of King Leoric", "a heading is no quest")
	bridge.quests = []
	await _frames()
	_check(page.quest.is_empty() and page.list.rows.is_empty(), "no quests, nothing chosen")


# The list under every long page: a pull scrolls and is no tap.
func _test_list_scrolls() -> void:
	bridge.quests = range(24).map(func(i): return {"idx": i, "name": "Quest %d" % i, "is_finished": false, "level": 1})
	await _frames()
	var list = touch.sheet.pages[&"quests"].list
	var middle: Vector2 = list.get_global_rect().get_center()
	await _pull(middle, middle - Vector2(0, 20 * PX_MM))
	_check(absf(list.scrolled - 18.0 * PX_MM) < 2.5 * PX_MM, "it goes with the finger (%.1f mm)" % (list.scrolled / PX_MM))
	_finger(middle - Vector2(0, 20 * PX_MM), false)
	await _frames()
	_check(touch.sheet.pages[&"quests"].quest.is_empty(), "a pull chooses nothing")
	await _pull(middle, middle + Vector2(0, 90 * PX_MM))
	_finger(middle + Vector2(0, 90 * PX_MM), false)
	await _frames(20)
	_check(list.scrolled == 0.0, "not above the first one")
	for i in 12:
		await _pull(middle, middle - Vector2(0, 25 * PX_MM))
		_finger(middle - Vector2(0, 25 * PX_MM), false)
	await _frames(20)
	_check(absf(list.scrolled - (list.rows.size() * 8.0 * PX_MM - list.size.y)) < 2.0, "nor below the last one")
	await _tap(list.get_global_rect().get_center())
	_check(not touch.sheet.pages[&"quests"].quest.is_empty(), "and then a tap finds the row that is there")


func _test_shapes() -> void:
	bridge.info["stat_pts"] = 5
	bridge.spells = range(1, 45).map(func(i): return _spell(i % 36 + 1, 1 + i / 37, "Spell %d" % i, i, "F%d" % i if i < 5 else ""))
	bridge.seq += 1
	for shape in [[Vector2(1920, 1080), 17.4], [Vector2(2520, 1080), 16.0], [Vector2(2048, 1536), 10.4], [SCREEN, PX_MM]]:
		await _glass(shape[0], shape[1])
		var bad := []
		for panel in [[PanelManager.LEFT_CHARACTER, &"hero"], [PanelManager.LEFT_SPELLBOOK, &"book"], [PanelManager.LEFT_QUESTS, &"quests"]]:
			await _open(panel[0], 0)
			var page = touch.sheet.pages[panel[1]]
			var all := _buttons(page).map(func(b): return b.get_global_rect())
			for i in all.size():
				if not touch.sheet.layout["left"].grow(1).encloses(all[i]) and not touch.sheet.layout["right"].grow(1).encloses(all[i]):
					bad.append([panel[1], "outside", i])
				if all[i].intersects(touch.sheet.close.get_global_rect()):
					bad.append([panel[1], "under the cross", i])
				for j in range(i + 1, all.size()):
					if all[i].grow(-1).intersects(all[j]):
						bad.append([panel[1], i, j])
			if panel[1] == &"book":
				_check(all.size() == 49, "44 spells and 5 places")
		_check(bad.is_empty(), "%s: every button whole and alone (%s)" % [shape[0], bad.slice(0, 5)])
