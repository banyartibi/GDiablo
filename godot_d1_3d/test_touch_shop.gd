extends "res://touch_test_kit.gd"

# Plan item 88, stage 3, task 7: the stash and the townsmen's lists under the thumb.

const LIST_ROWS := ["-I have these items for sale:", "Dagger", "Buckler", "Back"]

var chosen_deals := 0


func _tests() -> void:
	await _test_stash_both_ways()
	await _test_stash_drag()
	await _test_stash_pages()
	await _test_stash_gold()
	await _test_topics_after_the_stash()
	await _test_shop_tap_selects()
	await _test_shop_button()
	await _test_answers()
	await _test_list_shrinks()
	await _test_identified()
	await _test_back_to_the_townsman()
	await _test_shapes()


func _gold(cell: int, value: int) -> Dictionary:
	return item("Gold", cell, {"type": 11, "curs_id": 4, "value": value})


func _at(page: Node, container: int, index: int) -> Vector2:
	var grid = page.grids[container]
	return grid.get_global_rect().position + grid.rect_of(index).get_center()


func _test_stash_both_ways() -> void:
	bridge.backpack = [cape(0), potion(2), _gold(30, 1500), _gold(31, 200)]
	bridge.stash = [sword(0), potion(5)]
	bridge.stash_info = {"page": 1, "total_pages": 100, "gold": 5000}
	bridge.belt = [potion(0, {"slot": 3, "count": 1})]
	bridge.seq += 1
	await _open(PanelManager.LEFT_STASH, PanelManager.RIGHT_INVENTORY)
	var page = touch.sheet.pages[&"stash"]
	_check(page.visible and page.grids.keys() == [BAG, BELT, STASH], "stash, bag and belt on one screen")
	_check(page.grids[STASH].columns == 10 and page.grids[STASH].rows == 10 and page.grids[STASH].items.keys() == [0, 5], "ten by ten with what lies there")
	await _tap(_at(page, BAG, 0))
	_check(_buttons(page.card).map(func(b): return b.text) == ["To the stash", "Drop"], "from the bag: %s" % [_buttons(page.card).map(func(b): return b.text)])
	await _press(page, "To the stash")
	_check(bridge.take() == [["move", BAG, 0, STASH, -1]], "one move, where it fits is the engine's")
	bridge.reply()
	await _frames()
	await _tap(_at(page, STASH, 0))
	await _press(page, "To the bag")
	_check(bridge.take() == [["move", STASH, 0, BAG, -1]], "and back")
	bridge.reply("no_room")
	await _frames()
	_check(page.card.message == "No room in the bag", "the engine's no (%s)" % page.card.message)
	await _tap(_at(page, BELT, 3))
	await _press(page, "To the stash")
	_check(bridge.take() == [["move", BELT, 3, STASH, -1]], "from the belt too")
	bridge.reply()
	await _frames()


func _test_stash_drag() -> void:
	var page = touch.sheet.pages[&"stash"]
	var grid = page.grids[BAG]
	var to: Vector2 = grid.get_global_rect().position + Vector2(4.5, 1.5) * grid.cell
	await _pull(_at(page, STASH, 0), to)
	_check(page.dragging(), "it hangs on the finger")
	_finger(to, false)
	await _frames()
	_check(bridge.take() == [["move", STASH, 0, BAG, 4]], "a sword pulled into the bag, its middle under the finger")
	bridge.reply()
	await _frames()
	var stash = page.grids[STASH]
	to = stash.get_global_rect().position + Vector2(8.5, 9.5) * stash.cell
	await _pull(_at(page, STASH, 5), to)
	_finger(to, false)
	await _frames()
	_check(bridge.take() == [["move", STASH, 5, STASH, 98]], "and about within the stash")
	bridge.reply()
	await _frames()


func _test_stash_pages() -> void:
	var page = touch.sheet.pages[&"stash"]
	_check(page.turn.map(func(b): return b.enabled) == [false, false, true, true], "on the first page only on")
	await _tap(page.turn[2].get_global_rect().get_center())
	_check(bridge.take() == [["page", 1]], "one on")
	await _tap(page.turn[3].get_global_rect().get_center())
	_check(bridge.take() == [["page", 10]], "ten on")
	await _tap(_at(page, STASH, 5))
	_check(not page.card.item.is_empty(), "a potion chosen on the page")
	bridge.stash_info["page"] = 2
	bridge.stash = [potion(7)]
	bridge.seq += 1
	await _frames()
	_check(page.card.item.is_empty(), "another page, another choice")
	_check(page.turn.all(func(b): return b.enabled) == false and page.turn[1].enabled and not page.turn[0].enabled, "back by one, not by ten")
	await _tap(_at(page, BAG, 2))
	bridge.stash_info["page"] = 100
	bridge.seq += 1
	await _frames()
	_check(not page.card.item.is_empty() and page.turn.map(func(b): return b.enabled) == [true, true, false, false], "the last page; a choice in the bag stays")
	bridge.stash_info["page"] = 1


func _test_stash_gold() -> void:
	var page = touch.sheet.pages[&"stash"]
	await _tap(_at(page, BAG, 19))
	_check(page.card.item.is_empty(), "an empty place ends the choice")
	bridge.take()
	await _press(page, "Take gold")
	_check(bridge.take() == [["withdraw"]], "the engine asks how much")
	await _press(page, "Store gold")
	_check(bridge.take() == [["move", BAG, 30, STASH, -1], ["move", BAG, 31, STASH, -1]], "every pile goes")
	bridge.reply()
	bridge.stash_info["gold"] = 0
	bridge.backpack = [cape(0), potion(2)]
	bridge.seq += 1
	await _frames()
	_check(not _button(page, "Take gold").enabled and not _button(page, "Store gold").enabled, "nothing there, nothing to press")


# One wish per topic: the page that goes must not take it from the page that comes.
func _test_topics_after_the_stash() -> void:
	await _open(0, PanelManager.RIGHT_INVENTORY)
	_check(hud.model.wants(&"inventory") and not hud.model.wants(&"stash"), "from the stash to the bag: the bag hears of its items")
	await _open(PanelManager.LEFT_CHARACTER, 0)
	await _open(0, PanelManager.RIGHT_INVENTORY)
	_check(hud.model.wants(&"character"), "from the hero to the bag: armor and damage go on")
	hud.panels.close_all()
	await _frames()
	_check(not hud.model.wants(&"inventory") and not hud.model.wants(&"character"), "closed, nothing is asked for")


func _good(it: Dictionary, price: int, affordable := true, worn := false) -> Dictionary:
	it["price"] = price
	it["affordable"] = affordable
	it["worn"] = worn
	return it


func _list(kind: String, goods: Array, rows := LIST_ROWS) -> void:
	bridge.deals += 1
	bridge.goods = {"kind": kind, "goods": goods, "deal": bridge.deals}
	bridge.modal = true
	bridge.modal_type = 2
	bridge.rows = rows.map(func(t): return {"text": t.trim_prefix("-"), "enabled": true, "selectable": not t.begins_with("-"), "price": 0})
	await _frames()
	bridge.take()


func _row(i: int) -> void:
	await _tap(touch.shop.list.row_rect(i).get_center())


func _wares() -> Array:
	return [_good(sword(0, {"name": "Dagger", "min_dam": 1, "max_dam": 4}), 60), _good(sword(0, {"name": "Sabre", "min_dam": 1, "max_dam": 8, "quality": 1}), 1250), _good(cape(0), 99000, false)]


func _test_shop_tap_selects() -> void:
	bridge.equipment = [sword(0, {"slot_id": 4})]
	bridge.seq += 1
	await _list("buy", _wares())
	var shop = touch.shop
	_check(shop.is_visible_in_tree() and not touch.rows.is_visible_in_tree(), "a list of goods is no list of words")
	_check(shop.title == "I have these items for sale:", "the townsman's own words above")
	_check(shop.list.rows.map(func(r): return r["text"]) == ["Dagger", "Sabre", "Cape"] and shop.list.rows.map(func(r): return r["right"]) == ["60", "1,250", "99,000"], "all of them with their prices")
	_check(shop.list.rows.map(func(r): return r["right_red"]) == [false, false, true], "red: too dear")
	_check(not shop.button.visible, "no button before a choice")
	await _row(1)
	_check(bridge.take().is_empty(), "a tap sends nothing")
	_check(shop.card.item["name"] == "Sabre" and shop.card.worn["name"] == "Short Sword", "it shows the thing beside the worn one")
	_check(shop.button.visible and shop.button.text == "Buy 1,250", "and a button with the price (%s)" % shop.button.text)


func _press_button() -> void:
	await _tap(touch.shop.button.get_global_rect().get_center())


# The engine has done it: what is left, and its word on it.
func _dealt(answer: String, goods: Array, it := {}) -> void:
	bridge.deal_answer = {"answer": answer}
	if not it.is_empty():
		bridge.deal_answer["item"] = it
	bridge.deals += 1
	bridge.goods["goods"] = goods
	bridge.goods["deal"] = bridge.deals
	await _frames()


func _wait() -> void:
	touch.shop.clock = func(): return Time.get_ticks_msec() + 1000 * chosen_deals
	chosen_deals += 1
	touch.shop.clock = func(): return Time.get_ticks_msec() + 1000 * chosen_deals
	await _frames()


func _test_shop_button() -> void:
	var shop = touch.shop
	await _press_button()
	await _press_button()
	_check(bridge.take() == [["deal", 1]], "two quick taps buy once")
	_check(not shop.button.enabled, "grey until the engine has answered")
	await _dealt("done", [_wares()[0], _wares()[2]])
	await _press_button()
	_check(bridge.take().is_empty(), "and a moment longer: a third tap is not for the next thing")
	await _wait()
	_check(shop.button.enabled, "then it is ready again")


func _test_answers() -> void:
	var shop = touch.shop
	await _list("buy", _wares())
	await _row(2)
	await _press_button()
	_check(bridge.take() == [["deal", 2]], "too dear: the engine says so, not the button")
	await _dealt("no_money", _wares())
	_check(shop.card.message == "Not enough gold", "no money (%s)" % shop.card.message)
	await _wait()
	await _press_button()
	await _dealt("no_room", _wares())
	_check(shop.card.message == "No room in the bag", "no room (%s)" % shop.card.message)
	await _row(0)
	_check(shop.card.message == "", "another choice, no more of that")
	bridge.take()
	await _wait()


func _test_list_shrinks() -> void:
	var shop = touch.shop
	for kind in [["sell", "Sell for 30"], ["repair", "Repair 30"], ["recharge", "Recharge 30"]]:
		await _list(kind[0], [_good(sword(0, {"slot_id": 4}), 30, true, true), _good(potion(0), 25)])
		await _wait()
		await _row(0)
		_check(shop.button.text == kind[1] and shop.list.rows[0]["text"] == "Short Sword (worn)", "%s, %s" % [shop.button.text, shop.list.rows[0]["text"]])
		await _press_button()
		_check(bridge.take() == [["deal", 0]], "%s one" % kind[0])
		await _dealt("done", [_good(potion(0), 25)])
		_check(shop.card.item["name"] == "Potion of Healing" and bridge.take().is_empty(), "the next one is chosen, not dealt with")
		await _wait()
		await _press_button()
		await _dealt("done", [])
		_check(shop.card.item.is_empty() and not shop.button.visible and shop.list.rows.is_empty(), "the last one gone, no button")
		bridge.take()


func _test_identified() -> void:
	var shop = touch.shop
	await _list("identify", [_good(ring(0, {"name": "Ring", "quality": 1, "is_identified": false}), 100), _good(cape(0, {"is_identified": false}), 100)])
	await _wait()
	await _row(0)
	_check(shop.button.text == "Identify 100", "Cain's price")
	await _press_button()
	bridge.take()
	await _dealt("done", [_good(cape(0, {"is_identified": false}), 100)], ring(0, {"name": "Ring of Strength", "quality": 1, "stats": "+5 to strength"}))
	_check(shop.card.item["name"] == "Ring of Strength" and "+5 to strength" in shop.card.lines, "it shows what the ring is")
	_check(not shop.button.visible and shop.list.chosen == -1, "without a button, nothing else chosen")
	await _wait()
	await _row(0)
	_check(shop.card.item["name"] == "Cape" and shop.button.visible, "until the next choice")


func _test_back_to_the_townsman() -> void:
	bridge.take()
	await _tap(touch.shop.close.get_global_rect().get_center())
	_check(bridge.take() == [["row", 3]], "the cross is his Back row")
	touch.back()
	await _frames()
	_check(bridge.take() == [["row", 3]], "the back key too")
	bridge.goods = {}
	bridge.rows = [{"text": "Welcome", "enabled": false, "selectable": false, "price": 0}, {"text": "Leave", "enabled": true, "selectable": true, "price": 0}]
	await _frames()
	_check(not touch.shop.is_visible_in_tree() and touch.rows.is_visible_in_tree(), "back at his words")
	bridge.goods = {"kind": "sell", "goods": [], "deal": 0}
	bridge.deals += 1
	await _frames()
	_check(touch.shop.is_visible_in_tree(), "a list that comes a moment after the words is shown all the same")
	bridge.goods = {}
	bridge.modal = false
	await _frames()
	_check(not touch.shop.is_visible_in_tree() and touch.stick.is_visible_in_tree(), "and out into the town")


func _test_shapes() -> void:
	for shape in [[Vector2(1920, 1080), 17.4], [Vector2(2520, 1080), 16.0], [Vector2(2048, 1536), 10.4], [Vector2(1280, 720), 11.5], [SCREEN, PX_MM]]:
		await _glass(shape[0], shape[1])
		var bad := []
		await _open(PanelManager.LEFT_STASH, PanelManager.RIGHT_INVENTORY)
		var page = touch.sheet.pages[&"stash"]
		var l: Dictionary = page.layout
		var parts := _buttons(page).map(func(b): return b.get_global_rect())
		parts.append(page.grids[STASH].get_global_rect())
		parts.append(page.grids[BAG].get_global_rect())
		parts.append(page.grids[BELT].get_global_rect())
		for i in parts.size():
			if not l["left"].grow(1).encloses(parts[i]) and not l["right"].grow(1).encloses(parts[i]):
				bad.append(["outside", i, parts[i]])
			for j in range(i + 1, parts.size()):
				if parts[i].grow(-1).intersects(parts[j]):
					bad.append([i, j])
		hud.panels.close_all()
		await _frames()
		await _list("buy", _wares())
		await _row(0)
		var shop = touch.shop
		for r in [shop.list.get_global_rect(), shop.card.get_global_rect(), shop.button.get_global_rect()]:
			if not shop.left.grow(1).encloses(r) and not shop.right.grow(1).encloses(r) or r.intersects(shop.close.get_global_rect()):
				bad.append(["shop", r])
		_check(bad.is_empty(), "%s: all of it on the glass (%s)" % [shape[0], bad.slice(0, 4)])
		bridge.goods = {}
		bridge.modal = false
		await _frames()
