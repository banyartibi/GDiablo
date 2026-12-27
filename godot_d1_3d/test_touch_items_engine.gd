extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88, stage 3: items without a pointer. Putting on, taking off, dropping and
# moving are one engine action each; whatever happens, no item is lost or doubled and the hand is empty at the end.
# Every test starts with an empty hero and items given by number. Runs on a temp copy of one test hero.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1: a level 50 sorcerer; a new game starts in Town, where the stash is
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2
const GOD := 4
const TALK := 8
const GILLIAN := 4
const FULL_BAG := 9
const GIVE := 10
const STRIP := 11
const TEACH := 13

const BODY := 0
const BAG := 1
const BELT := 2
const STASH := 3
const HEAD := 0
const RING_LEFT := 1
const RING_RIGHT := 2
const NECK := 3
const HAND_LEFT := 4
const HAND_RIGHT := 5
const CHEST := 6

# numbers in the engine's item table
const GOLD := 0              # a pile of 1000
const CLUB := 3              # one hand, 1x3, nothing required
const BOVINE := 32           # armor, 2x3, strength 50
const STAFF := 36            # both hands, 2x3, nothing required
const CAP := 48              # 2x2
const SKULL_CAP := 49        # 2x2
const CAPE := 54             # 2x3
const RAGS := 55
const FULL_PLATE := 70       # strength 90
const BUCKLER := 71          # 2x2
const HEALING := 77          # 1x1
const MANA := 79
const RING := 156
const AMULET := 159
const IDENTIFY := 94
const SMITHS_OIL := 83       # restores durability

# cursors and skills
const HAND := 1
const ASKS_IDENTIFY := 2
const ASKS_REPAIR := 3
const ASKS_OIL := 6
const ITEM_REPAIR := 26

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
	for i in items.size(): # a ring has no durability: its running number stands there and tells it from the next one
		_do(func(): bridge.dev_debug_command(GIVE, items[i] + (1000 * (i + 1) if items[i] == RING else 0)))


func _bag(name: String) -> int:
	for i in bridge.get_player_backpack():
		if i["name"] == name:
			return int(i["cell_y"]) * 10 + int(i["cell_x"])
	return -1


func _worn(body: int) -> String:
	for i in bridge.get_player_equipment():
		if i["slot_id"] == body:
			return i["name"]
	return ""


func _belt(slot: int) -> String:
	return bridge.get_belt_items()[slot]["name"] if int(bridge.get_belt_items()[slot]["count"]) > 0 else ""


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


func _answer() -> String:
	return bridge.get_item_answer()["answer"]


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_items_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	for f in ["single_%d.hsv" % SAVE, "diablo.ini"]:
		DirAccess.copy_absolute(MPQ_DIR.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	for m in ["equip_item", "take_off", "drop_item", "move_item", "stow_held_item", "get_item_answer", "use_cursor_on_item", "get_cursor_spell"]:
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
	_test_right_click_does_not_double()
	_test_fields()
	_test_equip_swaps()
	_test_equip_in_a_full_bag()
	_test_equip_two_handed()
	_test_equip_ring()
	_test_cannot_wear()
	_test_take_off()
	_test_move()
	_test_belt()
	_test_split_gold()
	_test_stash()
	_test_drop()
	_test_asked_for_an_item()
	bridge.quit_engine()


func _test_right_click_does_not_double() -> void:
	_hero([CAP])
	var before := _all()
	_check(_bag("Cap") >= 0 and _worn(HEAD) == "", "a helmet in the bag, none on the head")
	_do(func(): bridge.use_inventory_slot(1, _bag("Cap")))
	_check(_worn(HEAD) == "Cap", "a right click puts it on")
	_whole(before, "right click")
	_do(func(): bridge.dev_debug_command(GIVE, SKULL_CAP))
	before = _all()
	_do(func(): bridge.use_inventory_slot(1, _bag("Skull Cap")))
	_check(_worn(HEAD) == "Skull Cap" and _bag("Cap") >= 0, "with one worn a right click swaps them")
	_whole(before, "right click, swap")


func _test_fields() -> void:
	_hero([CLUB, STAFF, CAP, CAPE, RING, AMULET, HEALING])
	var by_name := {}
	for i in bridge.get_player_backpack():
		by_name[i["name"]] = i
	_check([by_name["Club"]["min_dam"], by_name["Club"]["max_dam"], by_name["Club"]["ac"]] == [1, 6, 0], "the damage of a club")
	_check(int(by_name["Cape"]["ac"]) >= 1 and int(by_name["Cape"]["max_dam"]) == 0, "the armor of a cape")
	var places := ["Club", "Short Staff", "Cap", "Cape", "Ring", "Amulet", "Potion of Healing"].map(func(n): return by_name[n]["place"])
	_check(places == ["hand", "hands", "head", "body", "ring", "neck", ""], "where each is worn: %s" % [places])


func _test_equip_swaps() -> void:
	_hero([CAPE])
	_do(func(): bridge.equip_item(_bag("Cape")))
	_check(_worn(CHEST) == "Cape" and _answer() == "", "a cape is put on")
	_do(func(): bridge.dev_debug_command(GIVE, RAGS))
	var before := _all()
	var cell := _bag("Rags")
	_do(func(): bridge.equip_item(cell))
	_check(_worn(CHEST) == "Rags" and _bag("Cape") == cell, "rags for the cape, the cape lies where the rags were (%d, %d)" % [cell, _bag("Cape")])
	_whole(before, "swap")


# The place of the item itself counts: no free cell is needed for a swap of the same size.
func _test_equip_in_a_full_bag() -> void:
	_hero([CAP])
	_do(func(): bridge.equip_item(_bag("Cap")))
	_do(func(): bridge.dev_debug_command(GIVE, SKULL_CAP))
	_do(func(): bridge.dev_debug_command(FULL_BAG, 0))
	var before := _all()
	_do(func(): bridge.equip_item(_bag("Skull Cap")))
	_check(_worn(HEAD) == "Skull Cap" and _bag("Cap") >= 0, "a swap in a full bag")
	_whole(before, "swap in a full bag")


func _test_equip_two_handed() -> void:
	_hero([CLUB, BUCKLER])
	_do(func(): bridge.equip_item(_bag("Club")))
	_do(func(): bridge.equip_item(_bag("Buckler")))
	_check(_worn(HAND_LEFT) == "Club" and _worn(HAND_RIGHT) == "Buckler", "club left, buckler right")
	_do(func(): bridge.dev_debug_command(GIVE, STAFF))
	var before := _all()
	_do(func(): bridge.equip_item(_bag("Short Staff")))
	_check(_worn(HAND_LEFT) == "Short Staff" and _worn(HAND_RIGHT) == "" and _bag("Club") >= 0 and _bag("Buckler") >= 0, "a staff for both of them")
	_whole(before, "both hands")
	_do(func(): bridge.equip_item(_bag("Buckler")))
	_check(_worn(HAND_LEFT) == "" and _worn(HAND_RIGHT) == "Buckler" and _bag("Short Staff") >= 0, "a buckler ends the staff")
	_whole(before, "one hand for both")
	_do(func(): bridge.equip_item(_bag("Club")))
	_do(func(): bridge.dev_debug_command(FULL_BAG, 0))
	before = _all()
	_do(func(): bridge.equip_item(_bag("Short Staff")))
	_check(_worn(HAND_LEFT) == "Club" and _worn(HAND_RIGHT) == "Buckler" and _answer() == "no_room", "with no room for both nothing changes (%s)" % _answer())
	_whole(before, "both hands, no room")


func _test_equip_ring() -> void:
	_hero([RING, RING, CAP, AMULET])
	_do(func(): bridge.equip_item(_bag("Ring")))
	_do(func(): bridge.equip_item(_bag("Ring")))
	_check(_worn(RING_LEFT) == "Ring" and _worn(RING_RIGHT) == "Ring", "two rings on two hands")
	_do(func(): bridge.dev_debug_command(GIVE, RING + 9000))
	var before := _all()
	_do(func(): bridge.equip_item(_bag("Ring")))
	_check(_answer() == "which" and _bag("Ring") >= 0, "a third one asks which (%s)" % _answer())
	_whole(before, "third ring")
	for body in [RING_LEFT, RING_RIGHT]:
		var marks := _ring_marks()
		_do(func(): bridge.equip_item(_bag("Ring"), body))
		var now := _ring_marks()
		_check(now[body] == marks[0] and now[0] == marks[body], "it changes places with ring %d" % body)
		_whole(before, "ring %d" % body)
	_do(func(): bridge.equip_item(_bag("Amulet"), RING_LEFT))
	_check(_worn(NECK) == "Amulet" or _bag("Amulet") >= 0, "an amulet is no ring")
	_whole(before, "amulet")


# The three plain rings, told apart by their durability: [in the bag, left, right].
func _ring_marks() -> Array:
	var marks := [0, 0, 0]
	for i in bridge.get_player_equipment():
		if i["slot_id"] in [RING_LEFT, RING_RIGHT]:
			marks[i["slot_id"]] = i["durability"]
	for i in bridge.get_player_backpack():
		if i["name"] == "Ring":
			marks[0] = i["durability"]
	return marks


func _test_cannot_wear() -> void:
	_hero([CAPE])
	_do(func(): bridge.equip_item(_bag("Cape")))
	_do(func(): bridge.dev_debug_command(GIVE, FULL_PLATE))
	var before := _all()
	var cell := _bag("Full Plate Mail")
	_do(func(): bridge.equip_item(cell))
	_check(_worn(CHEST) == "Cape" and _bag("Full Plate Mail") == cell and _answer() == "cannot_wear", "too weak for a full plate (%s)" % _answer())
	_whole(before, "cannot wear")
	_do(func(): bridge.dev_debug_command(GIVE, HEALING))
	before = _all()
	_do(func(): bridge.equip_item(_bag("Potion of Healing")))
	_whole(before, "a potion is not worn")
	_do(func(): bridge.equip_item(39 if _bag("Potion of Healing") != 39 else 0))
	_whole(before, "an empty cell")


func _test_take_off() -> void:
	_hero([CAPE])
	_do(func(): bridge.equip_item(_bag("Cape")))
	var before := _all()
	_do(func(): bridge.take_off(CHEST))
	_check(_worn(CHEST) == "" and _bag("Cape") >= 0, "a cape is taken off")
	_whole(before, "take off")
	_do(func(): bridge.equip_item(_bag("Cape")))
	_do(func(): bridge.dev_debug_command(FULL_BAG, 0))
	before = _all()
	_do(func(): bridge.take_off(CHEST))
	_check(_worn(CHEST) == "Cape" and _answer() == "no_room", "not into a full bag (%s)" % _answer())
	_whole(before, "take off, no room")
	_do(func(): bridge.take_off(HEAD))
	_whole(before, "nothing on the head")


func _test_move() -> void:
	_hero([CAPE, HEALING])
	var before := _all()
	_do(func(): bridge.move_item(BAG, _bag("Cape"), BAG, 14))
	_check(_bag("Cape") == 14, "a 2x3 item to cell 14 (%d)" % _bag("Cape"))
	_do(func(): bridge.move_item(BAG, 14, BAG, 15))
	_check(_bag("Cape") == 15, "one cell on, over itself (%d)" % _bag("Cape"))
	_do(func(): bridge.move_item(BAG, _bag("Potion of Healing"), BAG, 0))
	_do(func(): bridge.move_item(BAG, 15, BAG, 0))
	_check(_bag("Cape") == 0 and _bag("Potion of Healing") == 15, "onto a potion: they change places (%d, %d)" % [_bag("Cape"), _bag("Potion of Healing")])
	_do(func(): bridge.move_item(BAG, 0, BAG, 39))
	_check(_bag("Cape") == 18, "over the edge it is pushed back in (%d)" % _bag("Cape"))
	_whole(before, "moves in the bag")
	_do(func(): bridge.move_item(BAG, 18, BODY, CHEST))
	_check(_worn(CHEST) == "Cape", "dragged onto the body")
	_do(func(): bridge.move_item(BODY, CHEST, BAG, 4))
	_check(_worn(CHEST) == "" and _bag("Cape") == 4, "and back to a cell")
	_do(func(): bridge.move_item(BAG, 4, BODY, HEAD))
	_check(_worn(HEAD) == "" and _bag("Cape") == 4, "a cape is no hat")
	_whole(before, "moves to the body")
	_do(func(): bridge.dev_debug_command(GIVE, RAGS))
	_do(func(): bridge.equip_item(_bag("Rags")))
	before = _all()
	_do(func(): bridge.move_item(BODY, CHEST, BAG, _bag("Cape")))
	_check(_worn(CHEST) == "Cape" and _bag("Rags") == 4, "worn rags on a cape in the bag: the cape is worn")
	_whole(before, "body for bag")
	_hero([CLUB, CLUB, CAPE])
	_do(func(): bridge.move_item(BAG, _bag("Cape"), BAG, 8))
	_do(func(): bridge.move_item(BAG, _bag("Club"), BAG, 0))
	_do(func(): bridge.move_item(BAG, _bag_last("Club"), BAG, 1))
	before = _all()
	_do(func(): bridge.move_item(BAG, 8, BAG, 0))
	_check(_bag("Cape") == 8, "onto two items at once: nothing changes (%d)" % _bag("Cape"))
	_whole(before, "onto two items")


func _bag_last(name: String) -> int:
	var cell := -1
	for i in bridge.get_player_backpack():
		if i["name"] == name:
			cell = maxi(cell, int(i["cell_y"]) * 10 + int(i["cell_x"]))
	return cell


func _test_belt() -> void:
	_hero([HEALING, MANA, CAP])
	var before := _all()
	_do(func(): bridge.move_item(BAG, _bag("Potion of Healing"), BELT, 3))
	_check(_belt(3) == "Potion of Healing", "a potion into the belt")
	_check(String(bridge.get_belt_items()[3].get("stats", "")) != "" or int(bridge.get_belt_items()[3].get("curs_id", 0)) > 0, "the belt says what the bag says")
	_do(func(): bridge.move_item(BAG, _bag("Potion of Mana"), BELT, 3))
	_check(_belt(3) == "Potion of Mana" and _bag("Potion of Healing") >= 0, "onto another: they change places")
	_do(func(): bridge.move_item(BELT, 3, BELT, 0))
	_check(_belt(0) == "Potion of Mana" and _belt(3) == "", "inside the belt")
	_do(func(): bridge.move_item(BELT, 0, BAG, 0))
	_check(_belt(0) == "" and _bag("Potion of Mana") == 0, "and back into the bag")
	_do(func(): bridge.move_item(BAG, _bag("Cap"), BELT, 5))
	_check(_belt(5) == "" and _bag("Cap") >= 0, "a cap does not fit the belt")
	_whole(before, "belt")


func _test_split_gold() -> void:
	_hero([GOLD])
	var gold: int = bridge.get_player_gold()
	var piles: Array = bridge.get_player_backpack()
	var pile: Dictionary = piles[0]
	var cell := int(pile["cell_y"]) * 10 + int(pile["cell_x"])
	_do(func(): bridge.use_inventory_slot(1, cell))
	_check(_wait_until(func(): return bridge.get_gold_dialog_info().get("open", false), 1000), "using gold asks how much")
	_do(func(): bridge.gold_dialog_set_value(100))
	_do(bridge.gold_dialog_confirm)
	_check(bridge.has_held_item(), "a hundred in the hand")
	_do(func(): bridge.stow_held_item(false))
	var now: Array = bridge.get_player_backpack()
	_check(not bridge.has_held_item() and now.size() == piles.size() + 1, "a pile more in the bag (%d, %d)" % [piles.size(), now.size()])
	_check(int(bridge.get_player_gold()) == gold and now.any(func(i): return int(i["value"]) == 100), "the same sum (%d, %d)" % [gold, bridge.get_player_gold()])
	# No cell for a new pile: the hundred goes back where it came from.
	_hero([GOLD])
	_do(func(): bridge.dev_debug_command(FULL_BAG, 0))
	gold = bridge.get_player_gold()
	var count: int = bridge.get_player_backpack().size()
	_do(func(): bridge.use_inventory_slot(1, _bag("Gold")))
	_wait_until(func(): return bridge.get_gold_dialog_info().get("open", false), 1000)
	_do(func(): bridge.gold_dialog_set_value(100))
	_do(bridge.gold_dialog_confirm)
	_check(bridge.has_held_item(), "a hundred in the hand, the bag full")
	_do(func(): bridge.stow_held_item(false))
	_check(_answer() == "no_room" and not bridge.has_held_item(), "no room for a pile, but an empty hand (%s)" % _answer())
	_check(int(bridge.get_player_gold()) == gold and bridge.get_player_backpack().size() == count, "and no coin lost (%d, %d)" % [gold, bridge.get_player_gold()])


func _test_stash() -> void:
	_hero([CAPE, CAP, HEALING])
	_do(func(): bridge.move_item(BAG, _bag("Cap"), STASH, 0))
	_check(_bag("Cap") >= 0, "a closed stash takes nothing")
	_open_stash()
	_check(_wait_until(bridge.is_stash_open, 1500), "the stash is open")
	OS.delay_msec(200)
	var before := _all()
	_do(func(): bridge.move_item(BAG, _bag("Cap"), STASH, 45))
	_check(_stash("Cap") == 45, "a cap to cell 45 of the stash (%d)" % _stash("Cap"))
	_do(func(): bridge.move_item(BAG, _bag("Cape"), STASH, 45))
	_check(_stash("Cape") == 45 and _bag("Cap") >= 0, "a cape onto it: the cap comes back into the bag")
	_do(func(): bridge.move_item(STASH, 45, STASH, 99))
	_check(_stash("Cape") == 78, "pushed back in at the edge (%d)" % _stash("Cape"))
	_do(func(): bridge.move_item(STASH, 78, BAG, -1))
	_check(_stash("Cape") == -1 and _bag("Cape") >= 0, "to the first free place of the bag")
	_do(func(): bridge.move_item(BAG, _bag("Potion of Healing"), STASH, -1))
	_check(_stash("Potion of Healing") >= 0, "to the first free place of the stash")
	_whole(before, "stash")
	_do(func(): bridge.move_item(STASH, _stash("Potion of Healing"), BAG, -1))
	_do(func(): bridge.dev_debug_command(FULL_BAG, 0))
	var gold: int = int(bridge.get_player_gold()) + int(bridge.get_stash_info()["gold"])
	_do(func(): bridge.move_item(BAG, 39, STASH, -1))
	_check(int(bridge.get_player_gold()) + int(bridge.get_stash_info()["gold"]) == gold and int(bridge.get_stash_info()["gold"]) > 0, "a pile of gold goes into the stash, the sum stays")
	bridge.set_ui_panels(0, 0)
	_wait_until(func(): return not bridge.is_stash_open(), 1500)


func _open_stash() -> void:
	bridge.dev_debug_command(TALK, GILLIAN)
	_wait_until(func(): return not bridge.get_current_menu_items().is_empty(), 1500)
	var rows: Array = bridge.get_current_menu_items().map(func(r): return r["text"])
	bridge.activate_modal_item(rows.find(rows.filter(func(t): return "torage" in t or "tash" in t)[0]) if rows.any(func(t): return "torage" in t or "tash" in t) else 0)


func _stash(name: String) -> int:
	for i in bridge.get_stash_items():
		if i["name"] == name:
			return int(i["cell_y"]) * 10 + int(i["cell_x"])
	return -1


func _floor(name: String) -> Array:
	return bridge.get_active_items().filter(func(i): return i["name"] == name)


func _test_drop() -> void:
	_hero([CAPE, CAP])
	_do(func(): bridge.equip_item(_bag("Cap")))
	_do(func(): bridge.drop_item(BAG, _bag("Cape")))
	_check(_wait_until(func(): return _floor("Cape").size() == 1, 2000) and _bag("Cape") == -1, "a cape lies on the floor")
	var at := Vector2i(_floor("Cape")[0]["tile_x"], _floor("Cape")[0]["tile_y"]) - Vector2i(bridge.get_player_tile_pos()) if not _floor("Cape").is_empty() else Vector2i(99, 99)
	_check(maxi(absi(at.x), absi(at.y)) <= 1, "beside the hero")
	_do(func(): bridge.drop_item(BODY, HEAD))
	_check(_wait_until(func(): return _floor("Cap").size() == 1, 2000) and _worn(HEAD) == "", "and a worn cap")
	_check(not bridge.has_held_item(), "with an empty hand")
	_do(func(): bridge.dev_debug_command(FULL_BAG, 0))
	var left := 40
	for i in 12:
		var piles: Array = bridge.get_player_backpack()
		if piles.size() == left - i:
			_do(func(): bridge.drop_item(BAG, int(piles[0]["cell_y"]) * 10 + int(piles[0]["cell_x"])))
			OS.delay_msec(150)
	_check(_answer() == "no_floor", "at last there is no floor left (%s)" % _answer())
	var before := _all()
	_do(func(): bridge.drop_item(BAG, _bag("Gold")))
	_whole(before, "no floor")


func _asked(cursor: int) -> bool:
	return _wait_until(func(): return bridge.get_cursor_id() == cursor, 3000)


func _wear(name: String) -> Vector2i:
	for i in bridge.get_player_backpack():
		if i["name"] == name:
			return Vector2i(int(i["durability"]), int(i["max_durability"]))
	return Vector2i(-1, -1)


# Identify, repair and oil: the engine asks, the bag answers with a place.
func _test_asked_for_an_item() -> void:
	bridge.set_touch_controls(true)
	_hero([CLUB + 1000 * 5, IDENTIFY, SMITHS_OIL, HEALING])
	_do(func(): bridge.use_cursor_on_item(BAG, _bag("Club")))
	_check(not bridge.has_held_item() and _bag("Club") >= 0, "without a question a place is no answer, nothing is taken up")
	_do(func(): bridge.use_inventory_slot(1, _bag("Scroll of Identify")))
	_check(_asked(ASKS_IDENTIFY), "a scroll of identify asks which (%d)" % bridge.get_cursor_id())
	_do(func(): bridge.use_cursor_on_item(BAG, 39))
	_do(func(): bridge.use_cursor_on_item(BODY, 77))
	_do(func(): bridge.use_cursor_on_item(9, 0))
	_check(bridge.get_cursor_id() == ASKS_IDENTIFY, "an empty cell or a place that is none: it goes on asking")
	_do(func(): bridge.use_cursor_on_item(BAG, _bag("Club")))
	_check(_asked(HAND) and not bridge.has_held_item() and _bag("Club") >= 0, "a club is an answer, the hand stays empty")
	_do(func(): bridge.use_inventory_slot(1, _bag("Blacksmith Oil")))
	_check(_asked(ASKS_OIL), "oil asks (%d)" % bridge.get_cursor_id())
	_do(func(): bridge.use_cursor_on_item(BAG, _bag("Potion of Healing")))
	_check(bridge.get_cursor_id() == ASKS_OIL, "a potion takes no oil, it goes on asking")
	var before := _wear("Club")
	_do(func(): bridge.use_cursor_on_item(BAG, _bag("Club")))
	_check(_asked(HAND) and _wear("Club").x > before.x, "a club does (%s, %s)" % [before, _wear("Club")])
	_do(func(): bridge.dev_debug_command(TEACH, ITEM_REPAIR))
	bridge.bind_spell_hotkey(ITEM_REPAIR, 0, 0)
	_do(func(): bridge.cast_at_nearest(0))
	_check(_asked(ASKS_REPAIR), "the skill Item Repair asks (%d)" % bridge.get_cursor_id())
	_do(func(): bridge.use_cursor_on_item(BAG, _bag("Club")))
	_check(_asked(HAND) and _wear("Club").x == _wear("Club").y, "and repairs (%s)" % _wear("Club"))
