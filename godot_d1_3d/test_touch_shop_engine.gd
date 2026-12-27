extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88, stage 3: the shops as lists of items and a deal in one step. The
# engine's own checks (money, room) and its own rows do the deal. Runs in Town on a temp copy of one test hero.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1: a level 50 sorcerer; a new game starts in Town
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2
const GOD := 4
const TALK := 8
const FULL_BAG := 9
const GIVE := 10
const STRIP := 11

const BAG := 1
const STASH := 3

const TOWN_PORTAL := 7   # SpellID::TownPortal
const GRISWOLD := 0
const PEPIN := 1
const ADRIA := 2
const CAIN := 3
const GILLIAN := 4
const WIRT := 5

# numbers in the engine's item table; a thousand times what is left of it may be added, a million for an unknown magic item
const GOLD := 0
const CLUB := 3
const STAFF_OF_MANA := 5
const CAP := 48
const CAPE := 54
const RAGS := 55
const BUCKLER := 71
const HEALING := 77
const RING := 156
const UNKNOWN := 1000000

var _fails := 0
var bridge


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(5)
	return cond.call()


# The queue is worked off once per engine frame: the action is over when the counter has moved past it.
func _do(action: Callable) -> void:
	var before: int = bridge.get_last_action_seq()
	action.call()
	_wait_until(func(): return bridge.get_last_action_seq() > before, 1000)
	OS.delay_msec(60)


func _hero(items: Array) -> void:
	_do(func(): bridge.dev_debug_command(STRIP, 0))
	for i in items.size():
		_do(func(): bridge.dev_debug_command(GIVE, items[i]))


# All that the hero has, by name, sorted: equal before and after means nothing was lost or doubled.
func _all() -> Array:
	var names: Array = bridge.get_player_equipment().map(func(i): return i["name"])
	names.append_array(bridge.get_player_backpack().map(func(i): return i["name"]))
	names.append_array(bridge.get_belt_items().filter(func(i): return int(i["count"]) > 0).map(func(i): return i["name"]))
	names.append_array(bridge.get_stash_items().map(func(i): return i["name"]))
	names.sort()
	return names


func _whole(before: Array, what: String) -> void:
	_check(_all() == before and not bridge.has_held_item(), "%s: nothing lost, nothing doubled, empty hand %s" % [what, "" if _all() == before else str([before, _all()])])


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_shop_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	for f in ["single_%d.hsv" % SAVE, "diablo.ini"]:
		DirAccess.copy_absolute(MPQ_DIR.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	for m in ["get_store_goods", "get_store_rev", "store_deal", "get_store_answer"]:
		_check(bridge.has_method(m), "the bridge has %s" % m)
	if _fails == 0:
		_run()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	quit(1 if _fails > 0 else 0)


func _run() -> void:
	bridge.init_engine(MPQ_DIR)
	_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 20000)
	bridge.menu_select_single_player()
	_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000)
	bridge.launch_hero_game(SAVE, 0, false)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading(), 15000), "the game runs")
	bridge.dev_debug_command(GOD, 0)
	OS.delay_msec(500)
	_test_no_money()
	_get_rich()
	_test_buy()
	_test_buy_fifth()
	_test_premium()
	_test_healer_and_witch()
	_test_sell()
	_test_repair()
	_test_recharge()
	_test_identify()
	_test_no_room()
	_test_index_outside()
	_test_wirt()
	bridge.quit_engine()


func _goods() -> Dictionary:
	return bridge.get_store_goods()


# All of it: the hero's and the stash's. (get_store_gold() is for an open list only.)
func _gold() -> int:
	return int(bridge.get_player_gold()) + int(bridge.get_stash_info()["gold"])


func _names() -> Array:
	return _goods().get("goods", []).map(func(g): return g["name"])


# To a townsman's list: the row of his menu that has the word.
func _open(who: int, word: String) -> bool:
	bridge.set_ui_panels(0, 0)
	_do(func(): bridge.dev_debug_command(TALK, who))
	_wait_until(func(): return not bridge.get_current_menu_items().is_empty(), 1500)
	var rows: Array = bridge.get_current_menu_items()
	for i in rows.size():
		if word in rows[i]["text"] and rows[i]["selectable"]:
			_do(func(): bridge.activate_modal_item(i))
			return true
	return false


func _deal(index: int) -> String:
	var before: int = bridge.get_store_rev().y
	_do(func(): bridge.store_deal(index))
	_wait_until(func(): return int(bridge.get_store_rev().y) > before, 1000)
	return bridge.get_store_answer()["answer"]


func _get_rich() -> void:
	_hero([])
	_do(func(): bridge.dev_debug_command(FULL_BAG, 0))
	_open(GILLIAN, "torage")
	_wait_until(bridge.is_stash_open, 1500)
	for cell in 40:
		_do(func(): bridge.move_item(BAG, cell, STASH, -1))
	_check(_gold() >= 100000, "rich: %d" % _gold())


func _test_no_money() -> void:
	_hero([])
	_check(_goods().is_empty(), "no list, no goods")
	_check(_open(GRISWOLD, "basic"), "Griswold has basic items")
	var before := _names()
	_check(_goods().get("kind", "") == "buy" and before.size() > 4, "his list has them all, not four (%d)" % before.size())
	_check(_goods()["goods"].all(func(g): return not g["affordable"] and int(g["price"]) > 0), "each with a price, none for a beggar")
	_check(_deal(0) == "no_money" and _all().is_empty(), "no gold, no deal")
	_check(_names() == before, "and the list is still there")


# Buys goods[index] and checks what became of money, item and list. Returns the list as it was.
func _buys(index: int, what: String) -> Array:
	var goods: Array = _goods()["goods"]
	var item: Dictionary = goods[index]
	var gold := _gold()
	var had := _all()
	var answer := _deal(index)
	had.append(item["name"])
	had.sort()
	var spent := gold - _gold()
	_check(answer == "done" and spent == int(item["price"]), "%s: %s for %d (%s, %d)" % [what, item["name"], item["price"], answer, spent])
	_check(_all().filter(func(n): return n != "Gold") == had.filter(func(n): return n != "Gold"), "%s: the hero has it" % what)
	return goods.map(func(g): return g["name"])


func _test_buy() -> void:
	_hero([])
	_open(GRISWOLD, "basic")
	var before := _buys(0, "the first")
	_check(_names() == before.slice(1), "it is off the list")


func _test_buy_fifth() -> void:
	_hero([])
	_open(GRISWOLD, "basic")
	var before := _buys(4, "the fifth, not on the engine's first page")
	before.remove_at(4)
	_check(_names() == before, "that very one is off the list")
	before = _buys(_names().size() - 1, "the last")
	_check(_names() == before.slice(0, -1), "and the last one too")


func _test_premium() -> void:
	_hero([])
	if not _open(GRISWOLD, "premium") or _goods().is_empty():
		_check(false, "Griswold has premium items")
		return
	_test_powers()
	_test_clicks_beside()
	_buys(_names().size() - 1, "the last premium item")
	_check(_goods().get("kind", "") == "buy", "the list is still open")


## Owner, 2026-12-27: "as if there were hidden buttons". A click beside the shop's window reached the rows the engine once had.
func _test_clicks_beside() -> void:
	var state := func() -> Array: return [_goods().get("kind", ""), _names(), _gold(), bridge.get_current_menu_items().map(func(r): return r["text"]), bridge.is_modal_active()]
	var before: Array = state.call()
	for y in range(0, bridge.get_frame_height(), 12):
		for x in range(20, bridge.get_frame_width(), 60):
			bridge.send_input(1, 0, 0, x, y)
			bridge.send_input(2, 1, 1, x, y)
			bridge.send_input(2, 1, 0, x, y)
		OS.delay_msec(60)
		if state.call() != before:
			break
	_check(state.call() == before, "a click beside the window does nothing in the shop %s" % ["" if state.call() == before else str(state.call()).left(300)])


## What a prefix or a suffix adds is told apart from the rest: on the phone's card and in the PC's list.
func _test_powers() -> void:
	var goods: Array = _goods()["goods"]
	_check(goods.all(func(g): return int(g["quality"]) == 1 and not g["powers"].is_empty() and Array(g["powers"]).all(func(p): return p in g["stats"].split("\n"))),
		"every premium item has its powers among its lines %s" % [goods.map(func(g): return g["powers"])])
	var rows: Array = bridge.get_current_menu_items()
	var blue := rows.filter(func(r): return r["power"]).map(func(r): return r["text"])
	_check(blue.size() >= 2 and Array(goods[0]["powers"]).all(func(p): return p in blue[0]), "and a line of its own in the PC's list %s" % [blue])


func _test_healer_and_witch() -> void:
	_hero([])
	_open(PEPIN, "uy")
	var before := _buys(0, "a potion")
	_check(_names() == before, "Pepin never runs out of the first one")
	_open(ADRIA, "uy")
	# scrolls only (13 is the common one's picture): some days she has a book or a staff of it too
	var portal: Array = _goods()["goods"].filter(func(g): return g["spell_id"] == TOWN_PORTAL and g["curs_id"] in [13, 242])
	_check(portal.size() >= 1 and portal.all(func(g): return g["curs_id"] == 242), "the scroll of Town Portal has a picture of its own")
	_check(_goods()["goods"].all(func(g): return g["curs_id"] != 242 or g["spell_id"] == TOWN_PORTAL), "and no other scroll has it")
	_buys(3, "at the witch's")


func _test_sell() -> void:
	_hero([CLUB, CAP, CAPE, BUCKLER, RAGS, HEALING])
	_open(GRISWOLD, "ell")
	_check(_goods().get("kind", "") == "sell" and _names().size() == 5, "Griswold wants five of six (%s)" % [_names()])
	for index in [4, 0]:
		var name: String = _names()[index]
		var gold := _gold()
		var price: int = _goods()["goods"][index]["price"]
		_check(_deal(index) == "done" and _gold() == gold + price, "%s sold for %d" % [name, price])
		_check(not name in _all() and not name in _names(), "it is gone")
	_check(_names().size() == 3, "three are left")
	for i in 3:
		_deal(0)
	_check(_goods().get("kind", "") == "sell" and _names().is_empty(), "at last he wants nothing more")


func _test_repair() -> void:
	_hero([CAP + 3000, CLUB])
	_open(GRISWOLD, "epair")
	_check(_goods().get("kind", "") == "repair" and _names() == ["Cap"], "only what is worn out (%s)" % [_names()])
	_check(not _goods()["goods"][0]["worn"], "it is in the bag")
	_check(_deal(0) == "done", "repaired")
	var cap: Dictionary = bridge.get_player_backpack().filter(func(i): return i["name"] == "Cap")[0]
	_check(int(cap["durability"]) == int(cap["max_durability"]), "as good as new (%d of %d)" % [cap["durability"], cap["max_durability"]])
	_hero([CAP + 3000])
	_do(func(): bridge.use_inventory_slot(2, 0))
	_open(GRISWOLD, "epair")
	_check(_names() == ["Cap"] and _goods()["goods"][0]["worn"], "a worn one says so")
	_check(_deal(0) == "done" and int(bridge.get_player_equipment()[0]["durability"]) > 3, "and is repaired as well")


func _test_recharge() -> void:
	_hero([STAFF_OF_MANA + 2000])
	_open(ADRIA, "echarge")
	_check(_goods().get("kind", "") == "recharge" and _names().size() == 1, "a staff with two charges left")
	_check(_deal(0) == "done" and _names().is_empty(), "recharged")


func _test_identify() -> void:
	_hero([CAP + UNKNOWN, CAPE])
	_open(CAIN, "dentify")
	_check(_goods().get("kind", "") == "identify" and _names().size() == 1, "one unknown item (%s)" % [_names()])
	_check(int(_goods()["goods"][0]["price"]) == 100, "a hundred gold")
	_check(_deal(0) == "done", "identified")
	var item: Dictionary = bridge.get_store_answer().get("item", {})
	_check(item.get("is_identified", false) and "trength" in String(item.get("stats", "")), "and it says what it is (%s)" % [item.get("stats", "").replace("\n", ", ")])
	_check(_goods().get("kind", "") == "identify" and _names().is_empty(), "the list is open again, with nothing left")


func _test_no_room() -> void:
	_hero([])
	_do(func(): bridge.dev_debug_command(FULL_BAG, 0))
	_open(PEPIN, "uy")
	var before := _names()
	for i in 8: # the belt takes the first ones
		_deal(0)
	var all := _all()
	_check(_deal(0) == "no_room" and _all() == all and _names() == before, "a full bag and belt buy nothing (%s)" % bridge.get_store_answer()["answer"])


func _test_index_outside() -> void:
	_hero([])
	_open(GRISWOLD, "basic")
	var before := _names()
	for index in [-1, before.size(), 99]:
		_check(_deal(index) == "nothing" and _all().is_empty() and _names() == before, "index %d is no deal" % index)


func _test_wirt() -> void:
	_hero([GOLD])
	_check(_open(WIRT, "What have you got"), "Wirt has something")
	_check(_goods().get("kind", "") == "buy" and _names().size() == 1, "one item (%s)" % [_names()])
	if _names().size() == 1:
		_buys(0, "Wirt's item")
		_check(_goods().is_empty() and not bridge.get_current_menu_items().is_empty(), "then he only talks")
