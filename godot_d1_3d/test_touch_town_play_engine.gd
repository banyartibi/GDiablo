extends "res://test_touch_play_engine.gd"

# Engine-driven (run_tests.sh --all). Plan item 88, stage 3, task 9: a visit to Town with fingers only - to the smith, sell,
# buy, put it on, have it mended; the stash; a spell onto a button; a point; drop a thing and take it up again. Only what
# the hero has at the start is given by command. Items and gold are counted all the way.
# needs-local: godot_d1_3d/bin (DiabloBridge)

const TouchButton = preload("res://scripts/ui/touch/touch_button.gd")

const GIVE := 10
const STRIP := 11
const POINTS := 14
const GRISWOLD := "Griswold"
const GILLIAN := "Gillian"

# numbers in the engine's item table; a thousand times what is left of it may be added
const GOLD := 0
const CLUB := 3
const CAPE := 54
const BUCKLER := 71
const HEALING := 77

const BODY := 0
const BAG := 1
const STASH := 3


func _init() -> void:
	_save = 50                  # BitiAutoTest_1; a new game of an old hero starts in Town


func _play() -> void:
	await _start(false)
	bridge.dev_debug_command(STRIP, 0)
	for it in [GOLD, GOLD, CLUB, CAPE, HEALING, BUCKLER + 3000]:
		bridge.dev_debug_command(GIVE, it)
	_check(await _until(func(): return _names() == ["Buckler", "Cape", "Club", "Gold", "Gold", "Potion of Healing"], 3.0), "the hero's things %s" % [_names()])
	await _sell()
	await _buy()
	await _mend()
	await _store()
	await _spell()
	await _point()
	await _drop()
	_end()


# --- fingers on the full screens -----------------------------------------------------------------------------------------

func _names() -> Array:
	var out: Array = bridge.get_player_backpack().map(func(i): return i["name"]) + bridge.get_player_equipment().map(func(i): return i["name"])
	out.append_array(bridge.get_belt_items().filter(func(i): return int(i["count"]) > 0).map(func(i): return i["name"]))
	out.sort()
	return out


func _gold() -> int:
	return bridge.get_player_gold()


func _touch(node: Control) -> void:
	await _tap(node.get_global_rect().get_center())
	await _wait(0.1)


# The button with that word on it, wherever it stands.
func _press(under: Node, word: String) -> bool:
	for b in under.find_children("*", "", true, false):
		if b is TouchButton and b.is_visible_in_tree() and b.text.begins_with(word):
			await _touch(b)
			return true
	return false


# A row with that word, scrolled into sight.
func _row(list: Control, word: String) -> int:
	for i in list.rows.size():
		if word in str(list.rows[i]["text"]):
			await _tap_row(list, i)
			return i
	return -1


func _tap_row(list: Control, i: int) -> void:
	var seen: Rect2 = list.get_global_rect()
	for k in 12:
		var way: float = list.row_rect(i).get_center().y - clampf(list.row_rect(i).get_center().y, seen.position.y + 40.0, seen.end.y - 40.0)
		if absf(way) < 1.0:
			break
		var from := seen.get_center()
		var to := from - Vector2(0, clampf(way + signf(way) * 60.0, -400.0, 400.0))
		var stood: float = list.row_rect(i).position.y
		_finger(3, from, true)
		for n in 6:
			await process_frame
			_drag(3, from.lerp(to, (n + 1) / 6.0))
		await _wait(0.15)
		_finger(3, to, false)
		await _wait(0.3)
		if absf(list.row_rect(i).position.y - stood) < 1.0:      # the list is at its end
			break
	await _tap(list.row_rect(i).get_center())
	await _wait(0.15)


func _cell_of(page: Control, from: int, name: String) -> Vector2:
	var grid = page.grids[from]
	for i in grid.items:
		if grid.items[i]["name"] == name:
			return grid.get_global_rect().position + grid.rect_of(i).get_center()
	return Vector2(-1, -1)


func _choose(page: Control, from: int, name: String) -> bool:
	if not await _until(func(): return _cell_of(page, from, name).x >= 0.0, 2.0):
		return false
	await _tap(_cell_of(page, from, name))
	return await _until(func(): return page.card.item.get("name", "") == name, 1.0)


func _bag() -> Control:
	if touch.sheet.page != &"bag" or not touch.sheet.visible:
		await _tap(touch.bag.at)
	await _until(func(): return touch.sheet.visible and touch.sheet.page == &"bag", 2.0)
	await _wait(0.2)
	return touch.sheet.pages[&"bag"]


func _cross() -> void:
	await _touch(touch.sheet.close)
	await _until(func(): return not touch.sheet.visible, 1.0)
	await _wait(0.2)


# The left thumb brings him near, a tap on the townsman does the rest.
func _visit(name: String) -> bool:
	var who := func() -> Dictionary: return bridge.get_active_monsters_data().filter(func(m): return str(m["name"]).begins_with(name))[0]
	var near := {}
	for x in range(-3, 4):
		for y in range(-3, 4):
			near[_cell(who.call()) + Vector2i(x, y)] = true
	await _steer(func(): return near, func(): return near.has(_hero()), 25.0)
	await _wait(0.4)
	await _tap(_on_screen(_cell(who.call())) - Vector2(0, 20.0 * touch.world._zoom_of(game.native_25d_instance)))
	return await _until(func(): return touch.rows.is_visible_in_tree(), 8.0)


func _goodbye() -> void:
	for i in 4:
		if not bridge.is_modal_active():
			break
		touch.back()
		await _wait(0.4)


# --- the visit -----------------------------------------------------------------------------------------------------------

func _sell() -> void:
	_check(await _visit(GRISWOLD), "to the smith, and he speaks")
	await _row(touch.rows.list, "Sell")
	_check(await _until(func(): return touch.shop.is_visible_in_tree(), 2.0), "his list of what I have")
	var before := _gold()
	await _row(touch.shop.list, "Club")
	await _touch(touch.shop.button)
	_check(await _until(func(): return not "Club" in _names(), 2.0) and _gold() > before, "the club is sold: %d, then %d gold" % [before, _gold()])
	touch.back()
	await _until(func(): return touch.rows.is_visible_in_tree(), 2.0)


func _buy() -> void:
	await _row(touch.rows.list, "basic")
	await _until(func(): return touch.shop.is_visible_in_tree(), 2.0)
	var pick := -1
	for i in touch.shop._goods.size():
		var it: Dictionary = touch.shop._goods[i]
		if int(it["price"]) <= _gold() and bool(it.get("can_use", true)) and str(it.get("place", "")) in ["head", "body", "hand", "hands"] and not str(it["name"]) in _names():     # a second cape would be taken for the first
			pick = i
			break
	_check(pick >= 0, "something the hero can pay and wear")
	if pick < 0:
		return
	var good: Dictionary = touch.shop._goods[pick]
	var name: String = good["name"]
	var before := _gold()
	await _tap_row(touch.shop.list, pick)
	await _touch(touch.shop.button)
	_check(await _until(func(): return name in _names(), 2.0) and _gold() == before - int(good["price"]), "%s for %d: %d, then %d gold" % [name, good["price"], before, _gold()])
	await _goodbye()
	var bag := await _bag()
	if bridge.get_player_equipment().any(func(i): return i["name"] == name):       # with nothing in its place he wears it at once
		await _choose(bag, BODY, name)
		await _press(bag.card, "Take off")
	_check(await _choose(bag, BAG, name), "it is in the bag")
	await _press(bag.card, "Equip")
	_check(await _until(func(): return bridge.get_player_equipment().any(func(i): return i["name"] == name), 2.0), "and then on the hero")
	await _choose(bag, BAG, "Buckler")
	await _press(bag.card, "Equip")
	_check(await _until(func(): return bridge.get_player_equipment().any(func(i): return i["name"] == "Buckler"), 2.0), "the old buckler too %s" % [_names()])
	await _cross()


func _mend() -> void:
	var wear := func() -> int:
		for i in bridge.get_player_equipment():
			if i["name"] == "Buckler":
				return int(i["max_durability"]) - int(i["durability"])
		return -1
	_check(wear.call() > 0, "the buckler is worn out by %d" % wear.call())
	_check(await _visit(GRISWOLD), "to the smith again")
	await _row(touch.rows.list, "Repair")
	await _until(func(): return touch.shop.is_visible_in_tree(), 2.0)
	var before := _gold()
	await _row(touch.shop.list, "Buckler")
	await _touch(touch.shop.button)
	_check(await _until(func(): return wear.call() == 0, 2.0) and _gold() < before, "mended: %d, then %d gold" % [before, _gold()])
	await _goodbye()


func _store() -> void:
	_check(await _visit(GILLIAN), "to Gillian")
	await _row(touch.rows.list, "torage")
	_check(await _until(func(): return touch.sheet.visible and touch.sheet.page == &"stash", 3.0), "her stash")
	await _wait(0.3)
	var stash: Control = touch.sheet.pages[&"stash"]
	var before := _names()
	await _choose(stash, BAG, "Cape")
	await _press(stash.card, "To the stash")
	_check(await _until(func(): return not "Cape" in _names() and bridge.get_stash_items().any(func(i): return i["name"] == "Cape"), 2.0), "the cape goes in")
	await _choose(stash, STASH, "Cape")
	await _press(stash.card, "To the bag")
	_check(await _until(func(): return _names() == before and not bridge.get_stash_items().any(func(i): return i["name"] == "Cape"), 2.0), "and comes out %s" % [_names()])
	await _cross()


func _spell() -> void:
	await _tap(touch.hero.at)
	await _until(func(): return touch.sheet.visible, 2.0)
	await _touch(touch.sheet.tabs[2])
	var book: Control = touch.sheet.pages[&"book"]
	_check(await _until(func(): return book.is_visible_in_tree() and not book.cells.is_empty(), 2.0), "the spellbook")
	await _touch(book.cells[1])
	var spell: Array = book.chosen.duplicate()
	await _touch(book.places[3])
	_check(await _until(func(): return not spell.is_empty() and [int(touch.skills[3].spell.get("id", -1)), int(touch.skills[3].spell.get("type", -1))] == spell, 2.0), "a spell onto the fourth button %s" % [spell])


func _point() -> void:
	bridge.dev_debug_command(POINTS, 1)
	var info := func() -> Dictionary: return bridge.get_character_info()
	await _until(func(): return int(info.call()["stat_pts"]) > 0, 2.0)
	await _touch(touch.sheet.tabs[1])
	var page: Control = touch.sheet.pages[&"hero"]
	await _until(func(): return page.is_visible_in_tree() and page.plus.any(func(b): return b.is_visible_in_tree() and b.enabled), 2.0)
	var before: Dictionary = info.call()
	var keys := ["str_base", "mag_base", "dex_base", "vit_base"]
	for i in 4:
		if page.plus[i].is_visible_in_tree() and page.plus[i].enabled:
			await _touch(page.plus[i])
			_check(await _until(func(): return int(info.call()[keys[i]]) == int(before[keys[i]]) + 1, 2.0) and int(info.call()["stat_pts"]) == int(before["stat_pts"]) - 1, "one point, one press (%s)" % keys[i])
			await _cross()
			return
	_check(false, "a point to give (%d)" % int(before["stat_pts"]))
	await _cross()


func _drop() -> void:
	var before := _names()
	var gold := _gold()
	var bag := await _bag()
	await _choose(bag, BAG, "Cape")
	await _press(bag.card, "Drop")
	var lies := func() -> Array: return bridge.get_active_items().filter(func(i): return i["name"] == "Cape")
	_check(await _until(func(): return lies.call().size() == 1 and not "Cape" in _names(), 3.0), "the cape lies on the floor")
	await _cross()
	await _tap(_on_screen(Vector2i(lies.call()[0]["tile_x"], lies.call()[0]["tile_y"])))
	_check(await _until(func(): return lies.call().is_empty() and "Cape" in _names(), 5.0), "a tap, and he takes it up again")
	_check(_names() == before and _gold() == gold and not bridge.has_held_item(), "at the end everything is there, the hand is empty %s, %d gold" % [_names(), _gold()])
