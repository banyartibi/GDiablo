extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 155 (owner, 2026-12-30): a stone circle on every level that takes the hero to the others
# he has found. Runs on a hero of its own in a temp folder. Where the circles stand on thousands of levels: dev command 40.
# needs-local: godot_d1_3d/bin

const EngineSetting = preload("res://scripts/ui/engine_setting.gd")

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const HERO := "Wayfarer"
const WARRIOR := 0
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2
const IN_TOWN := Vector2i(60, 44)
const TOWN_PORTAL := 7
const GOD := 4
const HERO_LEVEL := 19
const SPELL_LEVEL := 24           # spell * 100 + level
const MANA := 35
const MONSTER_LIFE := 20
const OPEN_ALL := 41              # 0: none
const HAND_PORTAL := 42           # 0 a scroll, else a staff with so many charges
const HAND_LEFT := 4
enum {CHECKPOINT = 5, SLEEPING_CHECKPOINT}      # map_marks.gd

var _fails := 0
var bridge
var tmp := ""
var _save := -1


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(5)
	return cond.call()


func _init() -> void:
	tmp = OS.get_cache_dir().path_join("d1de_checkpoints_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join("diablo.ini"), tmp.path_join("diablo.ini"))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	_run()
	bridge.quit_engine()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	quit(1 if _fails > 0 else 0)


func _hero() -> Vector2i:
	return bridge.get_player_tile_pos()


func _far(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _listed() -> Dictionary:
	_until(func(): return int(bridge.get_menu_mode()) in [MENU_MAIN, MENU_HERO_SELECT], 20000)
	if int(bridge.get_menu_mode()) == MENU_MAIN:
		bridge.menu_select_single_player()
	_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000)
	for h: Dictionary in bridge.get_hero_list():
		if h["name"] == HERO:
			return h
	return {}


func _launch(saved: bool) -> void:
	bridge.launch_hero_game(_save, 0, saved)
	_check(_until(func(): return bridge.is_game_running() and not bridge.is_level_loading() and _hero() != Vector2i.ZERO, 15000), "the game runs")
	OS.delay_msec(400)
	bridge.dev_debug_command(GOD, 0)


func _there(level: int, max_ms := 15000) -> bool:
	var ok := _until(func(): return not bridge.is_level_loading() and int(bridge.get_current_level()) == level and _hero() != Vector2i.ZERO, max_ms)
	OS.delay_msec(300)
	return ok


func _go(level: int) -> void:
	bridge.dev_warp_to_level(level)
	_there(level)


func _leave() -> void:
	bridge.save_on_leave()
	OS.delay_msec(1200)
	_until(func(): return bridge.get_current_menu_items().any(func(r): return r["text"] == "New Game"), 3000)
	bridge.activate_modal_item(bridge.get_current_menu_items().map(func(r): return r["text"]).find("New Game"))
	_check(_until(func(): return not bridge.is_game_running() and int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 8000), "back in the hero choice")


## Without a mouse the engine takes one step for each call.
func _walk(cell: Vector2i, near := 0, max_ms := 15000) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end and _far(_hero(), cell) > near:
		_step_to(cell)
	return _far(_hero(), cell) <= near


func _step_to(cell: Vector2i) -> void:
	var was := _hero()
	bridge.walk_to_tile(cell.x, cell.y)
	_until(func(): return _hero() != was or _is_open(), 700)


func _is_open() -> bool:
	return bool(bridge.get_checkpoint().get("open", false))


func _cell() -> Vector2i:
	return bridge.get_checkpoint().get("cell", Vector2i(-1, -1))


## How many steps each cell is away from this one on foot.
func _steps_from(cell: Vector2i) -> Dictionary:
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var open := func(c: Vector2i) -> bool: return Rect2i(0, 0, 112, 112).has_point(c) and not solid[c.y * 112 + c.x] in [0, 2]
	var steps := {cell: 0}
	var edge := [cell]
	while not edge.is_empty():
		var next := []
		for at: Vector2i in edge:
			for n in 9:
				var to := at + Vector2i(n % 3 - 1, n / 3 - 1)
				if not steps.has(to) and open.call(to) and open.call(Vector2i(at.x, to.y)) and open.call(Vector2i(to.x, at.y)):
					steps[to] = steps[at] + 1
					next.append(to)
		edge = next
	return steps


## As a click on the circle does it. One from afar finds no way: he goes there in parts, as a player would.
func _ask_for_list() -> bool:
	var steps := _steps_from(_cell())
	while steps.get(_hero(), 0) > 14:
		var next := _hero()
		for i in 12:
			for n in 9:
				var to: Vector2i = next + Vector2i(n % 3 - 1, n / 3 - 1)
				if steps.get(to, 999) < steps[next]:
					next = to
					break
		if not _walk(next, 1, 9000):
			return false
	var end := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < end and not _is_open():
		_step_to(_cell())
	return _is_open()


func _travel(level: int) -> bool:
	return _ask_for_list() and _set_out(level)


func _set_out(level: int) -> bool:
	bridge.travel_to_checkpoint(level)
	return _there(level, 6000)


func _found() -> Array:
	return bridge.get_checkpoint_list()["ways"].filter(func(w): return w["active"]).map(func(w): return int(w["level"]))


func _price() -> String:
	return bridge.get_checkpoint_list()["price"]


func _marks(kind: int) -> Array:
	return bridge.get_map_level()["marks"].filter(func(m): return int(m["kind"]) == kind)


## Nobody is in the way.
func _alone() -> void:
	for m: Dictionary in bridge.get_active_monsters_data():
		bridge.dev_debug_command(MONSTER_LIFE, int(m["id"]) * 10000)
	OS.delay_msec(1200)


func _run() -> void:
	_listed()
	_check(EngineSetting.find(bridge, "Game", "Checkpoint System")["bool_val"] and not EngineSetting.find(bridge, "Game", "Checkpoint Free to Use")["bool_val"], "at first the system is on, and it costs something")
	_check(bridge.create_hero(HERO, WARRIOR), "a new Warrior")
	OS.delay_msec(300)
	_save = int(_listed()["save_num"])
	_launch(false)
	_town()
	_prices()
	_waking()
	_list_rules()
	_with_the_big_button()
	_where_none_is()
	_kept()
	_switches()


func _town() -> void:
	var c: Dictionary = bridge.get_checkpoint()
	_check(c.get("level") == 0 and _cell() == IN_TOWN and c["active"] and not c["open"], "the town's is active from the start: %s" % c)
	var list: Dictionary = bridge.get_checkpoint_list()
	_check(list["ways"].size() == (24 if bridge.is_hellfire() else 16), "one for each level but Diablo's: %d" % list["ways"].size())
	_check(not list["ways"].any(func(w): return int(w["level"]) == 16) and _found() == [0], "nothing else is found")
	_check(_ask_for_list(), "he walks there, and the list opens")
	_check(_far(_hero(), IN_TOWN) <= 1, "on the stone")
	bridge.travel_to_checkpoint(1)
	OS.delay_msec(500)
	_check(int(bridge.get_current_level()) == 0, "to one he has not found he cannot go")


func _prices() -> void:
	bridge.dev_debug_command(OPEN_ALL, 1)
	OS.delay_msec(100)
	_check(_price() == "missing", "a Warrior without Town Portal has nothing to pay with")
	bridge.travel_to_checkpoint(1)
	OS.delay_msec(600)
	_check(int(bridge.get_current_level()) == 0 and _is_open(), "and stays")

	bridge.dev_debug_command(HAND_PORTAL, 0)
	bridge.dev_debug_command(HAND_PORTAL, 0)
	OS.delay_msec(100)
	var list: Dictionary = bridge.get_checkpoint_list()
	_check(list["price"] == "scroll" and int(list["left"]) == 2, "with scrolls it costs one: %s %s" % [list["price"], list["left"]])
	_check(_set_out(1), "he is on level 1")
	_check(_hero() == _cell() and not _is_open(), "on its circle, with the list shut (%s, %s)" % [_hero(), _cell()])
	_check(int(bridge.get_checkpoint_list()["left"]) == 1, "a scroll is gone")

	bridge.dev_debug_command(HAND_PORTAL, 5)
	OS.delay_msec(100)
	list = bridge.get_checkpoint_list()
	_check(list["price"] == "charge" and int(list["left"]) == 5, "a staff's charge goes before a scroll: %s %s" % [list["price"], list["left"]])
	_check(_travel(2), "he is on level 2")
	list = bridge.get_checkpoint_list()
	_check(list["price"] == "charge" and int(list["left"]) == 4, "a charge is gone: %s" % list["left"])

	bridge.dev_debug_command(SPELL_LEVEL, TOWN_PORTAL * 100 + 1)
	bridge.dev_debug_command(MANA, 100)
	OS.delay_msec(100)
	list = bridge.get_checkpoint_list()
	var amount := int(list["amount"])
	_check(list["price"] == "mana" and amount > 10 and int(list["left"]) == 100, "who knows the spell pays with mana, before all else: %s" % amount)
	bridge.dev_debug_command(GOD, 0)      # who is one pays no mana
	_check(_travel(5), "he is on level 5")
	bridge.dev_debug_command(GOD, 0)
	_check(absi(int(bridge.get_player_mana()) - (100 - amount)) <= 1, "the mana is gone: %s" % bridge.get_player_mana())
	bridge.dev_debug_command(MANA, 3)
	OS.delay_msec(100)
	_check(_price() == "charge", "without enough mana a charge pays again")
	bridge.dev_debug_command(MANA, 900)
	OS.delay_msec(100)


func _waking() -> void:
	_alone()
	bridge.dev_debug_command(OPEN_ALL, 0)
	OS.delay_msec(100)
	var c := _cell()
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var stairs: Array = bridge.get_level_triggers().map(func(t): return _far(c, Vector2i(t["x"], t["y"])))
	_check(stairs.min() >= 8, "it stands far from the stairs: %s" % [stairs])
	var floor_free := true
	for x in range(-1, 2):
		for y in range(-1, 2):
			floor_free = floor_free and not solid[(c.y + y) * 112 + c.x + x] in [0, 2]
	_check(floor_free, "on free floor")
	var beside: Array = [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4), Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0), Vector2i(0, -3)].filter(func(v): return not solid[(c.y + v.y) * 112 + c.x + v.x] in [0, 2])
	_check(beside.any(func(v): return _walk(c + v, 0, 2500)), "he walks off it")
	bridge.dev_debug_command(OPEN_ALL, 0)
	OS.delay_msec(200)
	_check(not bridge.get_checkpoint()["active"] and _found() == [0], "it sleeps")
	_check(_marks(SLEEPING_CHECKPOINT).size() == 1 and _marks(CHECKPOINT).is_empty(), "the map says so")
	var said: int = bridge.get_messages(0)["entries"].size()
	var edge := c + Vector2i(signi(_hero().x - c.x), signi(_hero().y - c.y))
	_check(_walk(edge), "he steps on its edge")
	_check(_until(func(): return bridge.get_checkpoint()["active"], 1000), "it wakes")
	_check(_found() == [0, 5], "and stands in the list: %s" % [_found()])
	_check(_until(func(): return bridge.get_messages(0)["entries"].size() > said, 1000) and str(bridge.get_messages(0)["entries"].back()["text"]) in ["Checkpoint found", "Checkpoint megtalálva"], "he is told")
	_check(_marks(CHECKPOINT).size() == 1 and _marks(SLEEPING_CHECKPOINT).is_empty(), "the map knows it")
	OS.delay_msec(400)
	_check(not _is_open(), "who only passes gets no list")


func _list_rules() -> void:
	bridge.travel_to_checkpoint(0)
	OS.delay_msec(500)
	_check(int(bridge.get_current_level()) == 5, "without the list he goes nowhere")
	_check(_ask_for_list(), "asked for, it opens")
	bridge.close_checkpoint_list()
	_check(_until(func(): return not _is_open(), 1000), "and closes")
	_check(_ask_for_list(), "again")
	for v: Vector2i in [Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0), Vector2i(0, -3)]:
		if _walk(_cell() + v, 0, 2500):
			break
	_check(not _is_open(), "it closes when he walks off")


func _with_the_big_button() -> void:
	bridge.set_touch_controls(true)
	_walk(_cell(), 2)
	_check(_until(func(): return bridge.get_touch_target()["kind"] == "stairs" and bridge.get_touch_target()["cell"] == _cell(), 2000), "the phone's button is for it: %s" % bridge.get_touch_target())
	bridge.touch_main(true)
	bridge.touch_main(false)
	_check(_until(_is_open, 6000), "and opens the list")
	bridge.set_touch_controls(false)
	_check(_set_out(0), "he is in the town")
	_check(_far(_hero(), IN_TOWN) <= 1, "on its circle: %s" % _hero())


func _where_none_is() -> void:
	_go(16)
	_check(bridge.get_checkpoint().is_empty(), "Diablo's level has none: Lazarus opens the way there")
	for level: int in [24, 20] if bridge.is_hellfire() else []:
		_go(level)
		_check(not bridge.get_checkpoint().is_empty(), "level %d has one" % level)
	_go(5)
	_check(bridge.get_checkpoint()["active"], "the one he has woken stays awake")


func _kept() -> void:
	var c := _cell()
	_leave()
	_listed()
	_launch(true)
	_check(int(bridge.get_current_level()) == 5 and _cell() == c and bridge.get_checkpoint()["active"] and _found() == [0, 5], "in his saved game all is as it was: %s %s" % [bridge.get_checkpoint(), _found()])
	_leave()
	_listed()
	_launch(false)
	_check(int(bridge.get_current_level()) == 0 and _found() == [0, 5], "a new game on the same difficulty keeps them: %s" % [_found()])
	_check(_ask_for_list() and _set_out(5) and _hero() == _cell(), "and he can go there at once")


func _switches() -> void:
	_leave()
	_listed()
	_check(EngineSetting.set_bool(bridge, "Game", "Checkpoint Free to Use", true), "free to use")
	_launch(true)
	var mana: int = bridge.get_player_mana()
	_check(_price() == "free" and _travel(0) and int(bridge.get_player_mana()) == mana, "it costs nothing")
	_leave()
	_listed()
	EngineSetting.set_bool(bridge, "Game", "Checkpoint System", false)
	_launch(true)
	_check(bridge.get_checkpoint().is_empty() and bridge.get_checkpoint_list()["ways"].is_empty(), "without the system the town has none")
	_go(1)
	_check(bridge.get_checkpoint().is_empty() and _marks(CHECKPOINT).is_empty() and _marks(SLEEPING_CHECKPOINT).is_empty(), "nor has a level")
	_leave()
	_listed()
	EngineSetting.set_bool(bridge, "Game", "Checkpoint System", true)
	_launch(true)
	_check(_found() == [0, 5], "and what he had found is not lost by that: %s" % [_found()])
