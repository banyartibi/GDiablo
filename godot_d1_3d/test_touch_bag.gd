extends "res://touch_test_kit.gd"

# Plan item 88, stage 3, task 4: the bag under the thumb. A tap only selects; the buttons act; a drag moves.

const TouchBag = preload("res://scripts/ui/touch/touch_bag.gd")
const HIS := ["Strikes both cells beside the enemy too, for 50% damage", "+70 damage from your Vitality", "15% of its damage comes back as life",
	"Demonic Fury applies to you too", "You can bind a demon at 50% of its life"]
const TouchItemCard = preload("res://scripts/ui/touch/touch_item_card.gd")

var bag


func _tests() -> void:
	bridge.equipment = [sword(0, {"name": "Sabre", "slot_id": 4, "curs_id": 100, "min_dam": 1, "max_dam": 8, "stats": "Damage: 1-8  Dur: 45/45"})]
	bridge.backpack = [sword(3), cape(5), potion(0)]
	bridge.belt = [potion(0, {"slot": 0, "type": 1, "count": 1}), item("Scroll of Identify", 0, {"slot": 2, "type": 8, "count": 1, "misc_id": 21, "curs_id": 13})]
	await _open(0, 1)
	bag = touch.sheet.pages[&"bag"]
	await _test_tap_selects()
	await _test_buttons()
	await _test_equip()
	await _test_answers()
	await _test_drop()
	await _test_use_goes_through_the_parity_path()
	await _test_ring_choice()
	await _test_drag()
	await _test_compare()
	await _test_selection_follows()
	await _test_belt_row()
	await _test_unusable_red()
	await _test_both_hands()
	await _test_shapes()


func _at(from: int, index: int) -> Vector2:
	var grid = bag.grids[from]
	return grid.get_global_rect().position + grid.rect_of(index).get_center()


func _place(from: int, index: int) -> Vector2:
	var grid = bag.grids[from]
	return grid.get_global_rect().position + grid.rects[index].get_center()


func _chosen() -> String:
	return bag.card.item.get("name", "")


func _words() -> Array:
	return _buttons(bag.card).map(func(b): return b.text)


func _test_tap_selects() -> void:
	_check(_chosen() == "" and _words().is_empty(), "nothing chosen at first, no buttons")
	await _tap(_at(BAG, 3))
	_check(_chosen() == "Short Sword" and bag.grids[BAG].chosen == 3, "a tap shows the sword on the card")
	_check(bridge.take().is_empty(), "and tells the engine nothing")
	await _tap(_place(BAG, 23))
	_check(_chosen() == "Short Sword", "its lowest cell is the sword as well")
	await _tap(_at(BODY, 4))
	_check(_chosen() == "Sabre" and bag.grids[BAG].chosen == -1 and bag.grids[BODY].chosen == 4, "then the one in his hand")
	await _tap(_place(BAG, 39))
	_check(_chosen() == "" and bridge.take().is_empty(), "a tap on an empty cell: nothing chosen")


func _test_buttons() -> void:
	var before := bridge.backpack
	var cases := {
		"a sword": [sword(0), ["Equip", "Drop"]], "a potion": [potion(0), ["Use", "Drop"]],
		"a scroll": [item("Scroll of Fire Wall", 0, {"misc_id": 22}), ["Read", "Drop"]], "a book": [item("Book of Firebolt", 0, {"misc_id": 24, "cell_w": 2, "cell_h": 2}), ["Read", "Drop"]],
		"an oil": [item("Oil of Skill", 0, {"misc_id": 35}), ["Use", "Drop"]], "gold": [item("Gold", 0, {"type": 11, "value": 900}), ["Split", "Drop"]],
		"one gold piece": [item("Gold", 0, {"type": 11, "value": 1}), ["Drop"]], "an ear": [item("Ear of Aidan", 0, {"misc_id": 43}), ["Drop"]],
	}
	for what in cases:
		bridge.backpack = [cases[what][0]]
		await _frames()
		await _tap(_at(BAG, 0))
		_check(_words() == cases[what][1], "%s: %s" % [what, _words()])
		await _tap(_place(BAG, 39))
	await _tap(_at(BODY, 4))
	_check(_words() == ["Take off", "Drop"], "worn: %s" % [_words()])
	bridge.backpack = before
	await _frames()


func _test_equip() -> void:
	await _tap(_at(BAG, 5))
	await _press(bag.card, "Equip")
	_check(bridge.take() == [["equip", 5, -1]], "Equip puts it on")
	_check(not _button(bag.card, "Equip").enabled, "until the engine has answered it waits")
	await _press(bag.card, "Equip")
	_check(bridge.take().is_empty(), "a second tap is one too many")
	bridge.reply()
	await _frames()
	_check(_button(bag.card, "Equip").enabled, "then it is ready again")
	await _tap(_at(BODY, 4))
	await _press(bag.card, "Take off")
	_check(bridge.take() == [["take_off", 4]], "Take off")
	bridge.reply()
	await _frames()


func _test_answers() -> void:
	await _tap(_at(BAG, 5))
	for answer in ["no_room", "no_floor", "cannot_wear", "busy"]:
		await _press(bag.card, "Equip")
		bridge.reply(answer)
		await _frames()
		_check(bag.card.message != "", "%s: \"%s\"" % [answer, bag.card.message])
	await _tap(_at(BAG, 3))
	_check(bag.card.message == "", "the next tap takes the word away")
	bridge.take()


func _test_drop() -> void:
	await _tap(_at(BAG, 3))
	await _press(bag.card, "Drop")
	_check(bridge.take() == [["drop", BAG, 3]], "Drop lays it on the floor")
	bridge.reply()
	bridge.backpack = bridge.backpack.filter(func(i): return i["name"] != "Short Sword")
	await _frames()
	_check(_chosen() == "" and _words().is_empty(), "gone, nothing is chosen")
	bridge.backpack.append(sword(3))
	await _frames()


# The HUD's own use_inventory_item(): shadow check and native handover stay in one place.
func _test_use_goes_through_the_parity_path() -> void:
	await _tap(_at(BAG, 0))
	await _press(bag.card, "Use")
	_check(bridge.take() == [["use", 1, 0]], "Use on a potion")


func _test_ring_choice() -> void:
	var before := bridge.backpack
	bridge.backpack = [ring(9)]
	await _frames()
	await _tap(_at(BAG, 9))
	await _press(bag.card, "Equip")
	_check(bridge.take() == [["equip", 9, -1]], "a free hand: put on")
	bridge.reply()
	bridge.equipment.append_array([ring(0, {"slot_id": 1}), ring(0, {"slot_id": 2, "name": "Ring of Magic", "quality": 1})])
	await _frames()
	await _tap(_at(BAG, 9))
	await _press(bag.card, "Equip")
	_check(bridge.take().is_empty() and bag.grids[BODY].marks.keys() == [1, 2], "two worn: both places light up")
	await _tap(_at(BODY, 2))
	_check(bridge.take() == [["equip", 9, 2]] and bag.grids[BODY].marks.is_empty(), "a tap on one decides")
	bridge.reply()
	await _frames()
	await _tap(_at(BAG, 9))
	await _press(bag.card, "Equip")
	await _tap(_place(BAG, 39))
	_check(bridge.take().is_empty() and bag.grids[BODY].marks.is_empty(), "a tap elsewhere calls it off")
	bridge.equipment = bridge.equipment.slice(0, 1)
	bridge.backpack = before
	await _frames()


func _test_drag() -> void:
	var from := _at(BAG, 3)
	await _pull(from, from + Vector2(1.5, 0) * PX_MM)
	_check(not bag.dragging(), "a trembling thumb is no drag")
	_finger(from, false)
	await _frames()
	_check(_chosen() == "Short Sword", "it is a tap")
	await _pull(from, _place(BAG, 18))
	_check(bag.dragging() and bag.grids[BAG].marks.keys() == [8, 18, 28] and bag.grids[BAG].marks.values() == [true, true, true], "the three cells under it light up green (%s)" % bag.grids[BAG].marks)
	_check(bridge.take().is_empty(), "nothing is sent yet")
	_finger(_place(BAG, 18), false)
	await _frames()
	_check(bridge.take() == [["move", BAG, 3, BAG, 8]] and not bag.dragging() and bag.grids[BAG].marks.is_empty(), "let go: one move")
	bridge.reply()
	await _pull(from, _place(BAG, 38))
	_check(bag.grids[BAG].marks.keys() == [18, 28, 38], "over the edge it is pushed back in")
	_finger(_place(BAG, 38), false)
	bridge.take()
	bridge.reply()
	await _frames()
	from = _at(BAG, 5)
	await _pull(from, _at(BODY, 6))
	_check(bag.grids[BODY].marks == {6: true}, "a cape on the chest: green")
	_finger(_at(BODY, 6), false)
	await _frames()
	_check(bridge.take() == [["move", BAG, 5, BODY, 6]], "it is put on")
	bridge.reply()
	await _pull(from, _at(BODY, 0))
	_check(bag.grids[BODY].marks == {0: false}, "on the head: red")
	_finger(_at(BODY, 0), false)
	await _frames()
	_check(bridge.take().is_empty(), "and nothing happens")
	await _pull(from, bag.card.get_global_rect().get_center())
	_finger(bag.card.get_global_rect().get_center(), false)
	await _frames()
	_check(bridge.take().is_empty() and not bag.dragging(), "let go outside: nothing")
	await _pull(from, _place(BELT, 4))
	_check(bag.grids[BELT].marks == {4: false}, "a cape does not go on the belt")
	_finger(_place(BELT, 4), false)
	await _pull(_at(BAG, 0), _place(BELT, 4))
	_check(bag.grids[BELT].marks == {4: true}, "a potion does")
	hud.panels.close_all()
	await _frames()
	_finger(_place(BELT, 4), false)
	await _frames()
	_check(not bag.dragging() and not bridge.take().any(func(c): return c[0] == "move"), "the sheet closes in the middle: nothing moves")
	await _open(0, 1)
	_check(not bag.dragging(), "and nothing hangs on the finger")


func _test_compare() -> void:
	bridge.backpack = [sword(0, {"min_dam": 4, "max_dam": 11, "stats": "Damage: 4-11  Dur: 45/45"}), sword(1, {"min_dam": 1, "max_dam": 4, "stats": "Damage: 1-4  Dur: 16/16"}),
		cape(2), sword(4, {"quality": 1, "is_identified": false, "stats": "Damage: 4-11  Dur: 45/45\nNot Identified", "min_dam": 4, "max_dam": 11}),
		item("Buckler", 5, {"type": 5, "place": "hand", "ac": 3, "cell_w": 2, "cell_h": 2, "stats": "Armor: 3  Dur: 16/16"})]
	await _frames()
	var card = bag.card
	await _tap(_at(BAG, 0))
	_check(card.worn.get("name", "") == "Sabre" and card.compared == ["worn 1-8", 1], "4-11 against 1-8: better (%s)" % [card.compared])
	await _tap(_at(BAG, 1))
	_check(card.compared == ["worn 1-8", -1], "1-4: worse")
	await _tap(_at(BAG, 2))
	_check(card.worn.is_empty() and card.compared.is_empty(), "no armor worn: nothing to compare")
	await _tap(_at(BAG, 5))
	_check(card.worn.is_empty(), "a shield is not compared with a sword")
	await _tap(_at(BAG, 4))
	_check(card.compared == ["worn 1-8", 1] and "Not Identified" in card.lines, "unknown: its base values, and it says so")
	await _tap(_at(BODY, 4))
	_check(card.worn.is_empty(), "the worn one is not compared with itself")
	_check(TouchItemCard.lines_of(sword(0)) == ["Damage: 2-6", "Durability: 24/24", "Required: 18 str"], "the lines as in the sketch (%s)" % [TouchItemCard.lines_of(sword(0))])
	_check(TouchItemCard.colours_of(sword(0, {"stats": "Damage: 2-12\nhis alone", "class_lines": ["his alone"]}), TouchItemCard.UiTheme.TEXT) == [TouchItemCard.UiTheme.TEXT, TouchItemCard.Tooltip.COLOR_CLASS], "what a thing does for this hero alone is orange")
	_check(TouchItemCard.colours_of(sword(0, {"stats": "Damage: 2-6\nquick attack", "powers": ["quick attack"]}), TouchItemCard.UiTheme.TEXT) == [TouchItemCard.UiTheme.TEXT, TouchItemCard.Tooltip.COLOR_MAGIC],
		"what its magic adds is blue")
	_check(TouchItemCard.lines_of(potion(0)).size() == 1 and not "Click" in TouchItemCard.lines_of(potion(0))[0], "a potion says what it does, not what to click")


# Review focus 2: things change while the bag is open.
func _test_selection_follows() -> void:
	bridge.backpack = [sword(0), cape(2), potion(9), potion(19)]
	await _frames()
	await _tap(_at(BAG, 0))
	bridge.backpack = [sword(7), cape(2), potion(9), potion(19)]
	await _frames()
	_check(_chosen() == "Short Sword" and bag.grids[BAG].chosen == 7, "moved, the choice goes with it")
	bridge.backpack = [cape(2), potion(9), potion(19)]
	bridge.equipment = [sword(0, {"slot_id": 4})]
	await _frames()
	_check(bag.grids[BODY].chosen == 4 and _words() == ["Take off", "Drop"], "put on, it is chosen in his hand")
	await _tap(_at(BAG, 9))
	bridge.backpack = [cape(2), potion(19)]
	await _frames()
	_check(_chosen() == "", "drunk: the other potion is not chosen instead")
	await _tap(_at(BAG, 2))
	bridge.backpack = [sword(2)]
	await _frames()
	_check(_chosen() == "", "another thing in its place is not chosen either")
	bridge.backpack = [cape(2)]
	await _frames()
	await _tap(_at(BAG, 2))
	bridge.backpack = [cape(2, {"durability": 3, "stats": "Armor: 3  Dur: 3/12"})]
	await _frames()
	_check(_chosen() == "Cape" and "Durability: 3/12" in bag.card.lines, "worn down, it is the same cape with new lines")


func _test_belt_row() -> void:
	_check(bag.grids[BELT].items.keys() == [0, 2], "the belt's things lie in their places")
	await _tap(_at(BELT, 2))
	_check(_chosen() == "Scroll of Identify" and _words() == ["Read", "Drop"], "a scroll on the belt can be read or dropped")
	await _press(bag.card, "Drop")
	_check(bridge.take() == [["drop", BELT, 2]], "dropped from the belt")
	bridge.reply()
	await _tap(_at(BELT, 0))
	await _press(bag.card, "Use")
	_check(bridge.take() == [["use_belt", 0]], "drunk from the belt")
	await _pull(_at(BELT, 0), _place(BAG, 39))
	_finger(_place(BAG, 39), false)
	await _frames()
	_check(bridge.take() == [["move", BELT, 0, BAG, 39]], "and pulled into the bag")
	bridge.reply()


func _test_unusable_red() -> void:
	bridge.backpack = [sword(0, {"name": "Great Sword", "place": "hands", "can_use": false, "stats": "Damage: 10-20  Dur: 100/100\nRequired Strength: 75"})]
	await _frames()
	_check(bag.grids[BAG].is_red(0), "what he cannot use is red in the bag")
	await _tap(_at(BAG, 0))
	_check(not _button(bag.card, "Equip").enabled and bag.card.red_lines == ["Required: 75 str"], "Equip is grey, the reason is red (%s)" % [bag.card.red_lines])
	# Item 152: the attributes are there, only the class is in the way. The red line is that one.
	var refused := sword(0, {"can_use": false, "needs_met": true, "refused": "The Warlock cannot hold this", "stats": "The Warlock cannot hold this\nDamage: 2-6\nRequired Strength: 18"})
	_check(TouchItemCard.red_lines_of(refused) == ["The Warlock cannot hold this"], "red is what is in the way (%s)" % [TouchItemCard.red_lines_of(refused)])
	refused["needs_met"] = false
	_check(TouchItemCard.red_lines_of(refused) == ["The Warlock cannot hold this", "Required: 18 str"], "both, if both are (%s)" % [TouchItemCard.red_lines_of(refused)])
	await _tap(_button(bag.card, "Equip").get_global_rect().get_center())
	_check(bridge.take().is_empty(), "and does nothing")


# Owner, 2026-12-27: a two-handed weapon is drawn in the other hand's place too, in grey.
func _test_both_hands() -> void:
	var worn: Array = bridge.equipment
	var great := sword(0, {"name": "Great Sword", "slot_id": 4, "place": "hands", "curs_id": 110})
	bridge.equipment = [great]
	await _frames()
	var body = bag.grids[BODY]
	_check(body.shades == {5: 4} and body.items.keys() == [4], "a two-handed sword fills both places (%s)" % [body.shades])
	await _tap(_place(BODY, 5))
	_check(_chosen() == "Great Sword" and body.chosen == 4, "a tap on its shade is a tap on it")
	bridge.equipment = [sword(0, {"name": "Sabre", "slot_id": 4, "place": "hand"})]
	await _frames()
	_check(body.shades.is_empty(), "a one-handed one leaves the other free")
	bridge.equipment = worn
	await _frames()


# Review focus 5: on the smallest and the widest screen every button and every line has room.
func _test_shapes() -> void:
	bridge.backpack = [sword(0, {"quality": 2, "name": "The Executioner's Blade", "stats": "Damage: 10-20  Dur: 200/200\nUnique Item\n+150% damage\n-10 to hit points\nlight radius -10%\nhigh durability\nRequired Strength: 60\nRequired Dexterity: 40"})]
	await _frames()
	for shape in [[Vector2(1920, 1080), 17.4], [Vector2(2520, 1080), 16.0], [Vector2(2048, 1536), 10.4], [SCREEN, PX_MM]]:
		await _glass(shape[0], shape[1])
		await _tap(_place(BAG, 39))
		await _tap(_at(BAG, 0))
		var mm: float = touch.sheet.mm
		var right: Rect2 = touch.sheet.layout["right"]
		var parts: Array = [bag.grids[BAG], bag.grids[BELT], bag.card]
		_check(parts.all(func(p): return right.grow(1).encloses(p.get_global_rect())), "%s: bag, belt and card inside their panel" % shape[0])
		var bad := []
		for i in parts.size():
			for j in range(i + 1, parts.size()):
				if parts[i].get_global_rect().grow(-1).intersects(parts[j].get_global_rect()):
					bad.append([i, j])
		for g in 7:
			for h in range(g + 1, 7):
				if bag.grids[BODY].rects[g].grow(-1).intersects(bag.grids[BODY].rects[h]):
					bad.append(["slot", g, h])
		_check(bad.is_empty() and touch.sheet.layout["left"].encloses(bag.grids[BODY].get_global_rect()), "%s: nothing over another thing (%s)" % [shape[0], bad])
		var buttons := _buttons(bag.card)
		_check(buttons.size() == 2 and buttons.all(func(b): return b.size.y >= 8.4 * mm and bag.card.get_global_rect().encloses(b.get_global_rect())), "%s: both buttons whole, 8.5 mm high" % shape[0])
		_check(bag.card.line_px() >= 1.35 * mm, "%s: the lines are %.1f mm high" % [shape[0], bag.card.line_px() / mm])
		# a Warlock's flail (item 152) has long lines: each on as many rows as it needs, none written smaller than the rest
		var short: Dictionary = bag.card.item
		var flail := sword(0, {"name": "Flail", "stats": "Damage: 2-12  Dur: 36/36\n%s\nRequired Strength: 30" % "\n".join(HIS), "class_lines": HIS})
		var card: Object = bag.card
		card.show_item(flail, short, [["move", "Equip", true], ["drop", "Drop", true]])
		var high: float = card.line_px()
		var column: Dictionary = card.columns()[0]
		var rows: Array = card.rows(column, high)
		_check(" ".join(rows.map(func(r): return r[0])).contains(" ".join(HIS)) and rows.all(func(r): return card.text_px(r[0], high / mm, column["rect"].size.x) == card.text_px(r[0], high / mm)), "%s: no line of the flail is made smaller %s" % [shape[0], rows])
		_check(high >= 1.35 * mm, "%s: and they are %.2f mm high" % [shape[0], high / mm])
		card.show_item(short, flail, [["move", "Equip", true], ["drop", "Drop", true]])
		_check(card.columns().all(func(c): return not c["lines"].any(func(l): return l in HIS)), "%s: worn, beside another thing, it has only what can be compared" % shape[0])
