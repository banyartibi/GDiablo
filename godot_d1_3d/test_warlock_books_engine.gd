extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 105, task 10: the Warlock's five books. They fall in his game in place of a
# part of the common ones, Adria has one in each stock, others can carry and stash them but not read them. The way of one
# book through the shared stash is gone twice, with Hellfire and with DIABDAT.MPQ alone, each in three processes.
# needs-local: godot_d1_3d/bin

const BOOKS := [168, 169, 170, 171, 172] # numbers in the engine's item table
const SPELLS := [54, 55, 56, 17, 16]
const NAMES := ["Drain Life", "Demonic Fury", "Trade Places", "Blood Ritual", "Doom Serpents"]
const NAMES_HU := ["Életszívás", "Démoni düh", "Helycsere", "Vérrituálé", "Végzetkígyók"]
const FROM_LEVEL := [2, 4, 7, 8, 13]
const DRAIN := 0
const FURY := 1
const WARRIOR := 0
const OTHER := "Aidan"
const TALK := 8
const FULL_BAG := 9
const ADRIA := 2
const GILLIAN := 4
const ENCHANTED := 30            # an enchanted shrine, with these dice
const BAG := 1
const STASH := 3
const SPELL := 1


func _init() -> void:
	var part := OS.get_environment("D1DE_TEST_PART")
	if part == "":
		var first := new_folder()
		var plain := new_folder(true)
		var rules := first + "_rules"
		DirAccess.make_dir_absolute(rules)
		DirAccess.copy_absolute(first.path_join("diablo.ini"), rules.path_join("diablo.ini"))
		var side := [beside("the dice", rules), beside("a Warlock's", first), beside("a Warlock's", plain)]
		side.map(finished)
		for next in ["a Warrior's", "a Warlock's again"]:
			[beside(next, first), beside(next, plain)].map(finished)
		for at in [rules, first, plain]:
			remove_folder(at)
	else:
		_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")), "the hero list")
		match part:
			"the dice":
				_check(_play(HERO, WARLOCK), "a new Warlock")
				_dice()
				_shrine()
			"a Warlock's":
				_check(_play(HERO, WARLOCK), "a new Warlock")
				_reads()
				_buys()
				_puts_away()
			"a Warrior's":
				_check(_play(OTHER, WARRIOR), "a new Warrior")
				_carries()
			"a Warlock's again":
				_check(_play(HERO, -1), "the Warlock again")
				_takes_back()
	finish()


## A new hero of this class, or with -1 the saved one of this name; in Town.
func _play(who: String, new_class: int) -> bool:
	var named := func(): return bridge.get_hero_list().filter(func(h): return h["name"] == who)
	if new_class >= 0 and not bridge.create_hero(who, new_class):
		return false
	_until(func(): return not named.call().is_empty(), 5000)
	if named.call().is_empty():
		return false
	bridge.launch_hero_game(int(named.call()[0]["save_num"]), 0, new_class < 0)
	return _in_game()


func _title(book: int) -> String:
	return "Könyv - " + NAMES_HU[book] if hungarian() else "Book of " + NAMES[book]


func _his_line() -> String:
	return "Csak boszorkánymesternek" if hungarian() else "Warlock only"


func _bag(book: int) -> Array:
	return bridge.get_player_backpack().filter(func(i): return i["name"] == _title(book))


func _level(book: int) -> int:
	return int(bridge.get_spell_info(SPELLS[book], SPELL).get("level", 0))


func _read(book: int) -> void:
	var it: Dictionary = _bag(book)[0]
	act(func(): bridge.use_inventory_slot(BAG, int(it["cell_y"]) * 10 + int(it["cell_x"])))
	OS.delay_msec(200)


func _dice() -> void:
	_until(func(): return bridge.dev_class_rules() != "", 60000)
	var now: Dictionary = JSON.parse_string(bridge.dev_class_rules())
	for game in ["diablo", "hellfire"]:
		for level in [1, 4, 8, 15]:
			var key := "warlock/books/%s/%d" % [game, level]
			var rolled: Array = now.get(key, [])
			var his := rolled.map(func(n): return BOOKS.find(int(n) / 100)).filter(func(b): return b >= 0)
			var may := range(5).filter(func(b): return FROM_LEVEL[b] <= level)
			var kinds := range(5).filter(func(b): return his.has(b))
			_check(rolled.size() == 300 and (his.size() >= 70 and his.size() <= 130 if level > 1 else his.is_empty()), "%s, level %d: %d of %d books are his" % [game, level, his.size(), rolled.size()])
			_check(kinds == may, "%s, level %d: of these kinds %s" % [game, level, kinds.map(func(b): return NAMES[b])])
			_check(rolled.all(func(n): return BOOKS.find(int(n) / 100) < 0 or SPELLS[BOOKS.find(int(n) / 100)] == int(n) % 100), "%s, level %d: each with its spell" % [game, level])
		_check(now.get("warlock/books/%s/monster" % game, []).any(func(n): return BOOKS.has(int(n) / 100)), "%s: monsters drop them too" % game)
		for level in [6, 16]:
			var stocks: Array = now.get("warlock/stock/%s/%d" % [game, level], [])
			_check(stocks.size() == 40 and stocks.all(func(n): return BOOKS.has(int(n))), "%s: Adria has one of his in each of %d stocks" % [game, stocks.size()])
			var kinds := range(5).filter(func(b): return stocks.has(float(BOOKS[b])))
			_check(kinds == range(5).filter(func(b): return FROM_LEVEL[b] <= level), "%s, stock %d: %s" % [game, level, kinds.map(func(b): return NAMES[b])])
		_check(now.get("warlock/rebuilt/%s" % game, []) == [1.0, 1.0, 1.0, 1.0, 1.0], "%s: dropped or bought, each is the same book when a Warrior's game builds it from its seed" % game)
	_check(now.get("warlock/others_books", []) == [0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "the six others can read none of them")


## The enchanted shrine takes a level from one spell and gives one to each other. His own count too, and Blood Arrow never leaves him.
func _shrine() -> void:
	var known := func() -> Array: return [53, 54, 16].map(func(s): return int(bridge.get_spell_info(s, SPELL).get("level", 0)))
	var ways := [[1, 4, 3], [2, 2, 3], [2, 4, 1]]
	var lost := [0, 0, 0]
	var wrong := []
	for dice in 12:
		for s in [5301, 5403, 1602]:
			dev(LEARN, s)
		dev(ENCHANTED, dice)
		OS.delay_msec(100)
		var after: Array = known.call()
		if ways.has(after):
			lost[ways.find(after)] += 1
		else:
			wrong.append(after)
	_check(wrong.is_empty() and not lost.has(0), "the enchanted shrine takes from one of his spells and gives to the others: %s %s" % [lost, wrong])


func _reads() -> void:
	for n in 2:
		dev(GIVE, BOOKS[DRAIN])
	_check(_bag(DRAIN).size() == 2, "two books in the bag: %s" % [bridge.get_player_backpack().map(func(i): return i["name"])])
	if _bag(DRAIN).size() != 2:
		return
	_check(_bag(DRAIN)[0]["can_use"] and _his_line() in str(_bag(DRAIN)[0]["stats"]), "he can read it, and it says that nobody else can: %s" % _bag(DRAIN)[0]["stats"])
	_check(_bag(DRAIN)[0]["curs_id"] == 241, "his books have a picture of their own (%d)" % _bag(DRAIN)[0]["curs_id"])
	_check(_level(DRAIN) == 0, "he does not know the spell")
	_read(DRAIN)
	_check(_level(DRAIN) == 1 and _bag(DRAIN).size() == 1, "read: level %d" % _level(DRAIN))
	_read(DRAIN)
	_check(_level(DRAIN) == 2 and _bag(DRAIN).is_empty(), "read again: level %d" % _level(DRAIN))
	dev(GIVE, BOOKS[FURY])
	_check(save_and_load() and _level(DRAIN) == 2, "saved and loaded: level %d" % _level(DRAIN))
	_check(_bag(FURY).size() == 1 and _bag(FURY)[0]["can_use"], "and the unread one is still in the bag")


## To a townsman's list: the row of his menu that has the word.
func _open(who: int, word: String) -> bool:
	bridge.set_ui_panels(0, 0)
	dev(TALK, who)
	_until(func(): return not bridge.get_current_menu_items().is_empty(), 1500)
	var rows: Array = bridge.get_current_menu_items()
	for i in rows.size():
		if word in rows[i]["text"] and rows[i]["selectable"]:
			act(func(): bridge.activate_modal_item(i))
			return true
	return false


func _his_goods() -> Array:
	var titles := range(5).map(_title)
	return bridge.get_store_goods().get("goods", []).filter(func(g): return titles.has(g["name"]))


func _buys() -> void:
	dev(FULL_BAG, 0)
	for cell in [0, 1, 10, 11]: # room for the book, two cells by two
		act(func(): bridge.drop_item(BAG, cell))
	_check(_open(ADRIA, "ásár" if hungarian() else "uy"), "Adria's goods")
	var his := _his_goods()
	_check(his.size() == 1 and his[0]["affordable"] and int(his[0]["price"]) >= 2500, "one of them is his: %s" % [his.map(func(g): return [g["name"], g["price"]])])
	if his.size() != 1:
		return
	act(func(): bridge.store_deal(bridge.get_store_goods()["goods"].map(func(g): return g["name"]).find(his[0]["name"])))
	OS.delay_msec(200)
	_check(_his_goods().is_empty() and bridge.get_player_backpack().any(func(i): return i["name"] == his[0]["name"] and i["can_use"]), "bought (%s)" % bridge.get_store_answer().get("answer", ""))


func _open_stash() -> void:
	_open(GILLIAN, "árol" if hungarian() else "torage")
	_check(_until(bridge.is_stash_open, 1500), "the stash is open")
	OS.delay_msec(200)


func _stashed(book: int) -> Array:
	return bridge.get_stash_items().filter(func(i): return i["name"] == _title(book))


func _to_stash(book: int) -> void:
	var it: Dictionary = _bag(book)[0]
	act(func(): bridge.move_item(BAG, int(it["cell_y"]) * 10 + int(it["cell_x"]), STASH, -1))


func _from_stash(book: int) -> void:
	var it: Dictionary = _stashed(book)[0]
	act(func(): bridge.move_item(STASH, int(it["cell_y"]) * 10 + int(it["cell_x"]), BAG, -1))


func _puts_away() -> void:
	dev(STRIP, 0)
	dev(GIVE, BOOKS[FURY])
	_open_stash()
	_to_stash(FURY)
	_check(_bag(FURY).is_empty() and _stashed(FURY).size() == 1 and save(), "his book lies in the shared stash")


func _carries() -> void:
	_open_stash()
	_check(_stashed(FURY).size() == 1, "the book is there under its name: %s" % [bridge.get_stash_items().map(func(i): return i["name"])])
	if _stashed(FURY).size() != 1:
		return
	_check(not _stashed(FURY)[0]["can_use"] and _his_line() in str(_stashed(FURY)[0]["stats"]), "not for him: %s" % _stashed(FURY)[0]["stats"])
	_from_stash(FURY)
	_check(_bag(FURY).size() == 1 and not _bag(FURY)[0]["can_use"], "he can carry it")
	bridge.close_stash()
	_read(FURY)
	_check(_bag(FURY).size() == 1 and _level(FURY) == 0, "reading does nothing")
	_check(save_and_load(OTHER) and _bag(FURY).size() == 1 and not _bag(FURY)[0]["can_use"], "saved and loaded: he still has it")
	if _bag(FURY).is_empty():
		return
	_open_stash()
	_to_stash(FURY)
	_check(_stashed(FURY).size() == 1 and save(), "and puts it back")


func _takes_back() -> void:
	_check(_level(DRAIN) == 2 and _level(FURY) == 0, "Drain Life at level 2, Demonic Fury unknown")
	_open_stash()
	_check(_stashed(FURY).size() == 1 and _stashed(FURY)[0]["can_use"], "his book, and he can read it")
	if _stashed(FURY).is_empty():
		return
	_from_stash(FURY)
	bridge.close_stash()
	_read(FURY)
	_check(_level(FURY) == 1 and _bag(FURY).is_empty(), "read: level %d" % _level(FURY))
