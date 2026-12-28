extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88, stage 2: the engine's part of the touch controls, in the Cathedral.
# One main button (what does it do now, does it do that, does holding it go on), a skill at the nearest enemy or at a cell,
# the picture for the minimap. Runs on a temp copy of one test hero.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 51 # BitiAutoTest_2: Cathedral, level 2, a level 50 sorcerer
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2
const GOD := 4
const MONSTER_LIFE := 20          # id * 10000 + life; 0 kills it
const STONE := 29                 # it stands still from now on, but can be hit
const FULL_BAG := 9
const GIVE := 10
const TAKE_GOLD := 12
const SCROLL_OF_PORTAL := 98
const TEACH := 13
const TRAP_DISARM := 28
const CURSOR_DISARM := 5
const SCROLL_OF_TELEPORT := 112
const CURSOR_HAND := 1
const CURSOR_TELEPORT := 9
const FIREBOLT_GRAPHIC := 1
const FIREBOLT := 1
const CHAIN_LIGHTNING := 14
const LIGHTNING_GRAPHIC := 3
const SPELL := 1            # SpellType::Spell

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


func _hero() -> Vector2i:
	return bridge.get_player_tile_pos()


func _far(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _kind() -> String:
	return bridge.get_touch_target()["kind"]


func _walk_beside(cell: Vector2i, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end and _far(_hero(), cell) > 1:
		var step := (_hero() - cell).sign()
		bridge.walk_to_tile(cell.x + step.x, cell.y + step.y)
		_wait_until(func(): return _far(_hero(), cell) <= 1, 700)
	OS.delay_msec(300)
	return _far(_hero(), cell) <= 1


func _alive() -> Array:
	return bridge.get_active_monsters_data().filter(func(m): return m["is_alive"])


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_touch_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	for f in ["single_%d.hsv" % SAVE, "diablo.ini"]:
		DirAccess.copy_absolute(MPQ_DIR.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	for m in ["set_touch_controls", "touch_main", "get_touch_target", "cast_at_nearest", "cast_at_cell", "talk_to_towner", "get_minimap_texture", "use_cursor_at"]:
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
	bridge.launch_hero_game(SAVE, 0, true)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading(), 15000), "the game runs")
	bridge.dev_debug_command(GOD, 0)
	bridge.set_touch_controls(true)
	OS.delay_msec(500)
	var start := _hero()
	_test_minimap()
	_test_pick_up()
	_test_pick_up(true)
	_test_open()
	_test_attack()
	_test_casts()
	_test_targets()
	_test_disarm()
	_test_stairs(start)
	bridge.quit_engine()


func _test_minimap() -> void:
	var map: ImageTexture = bridge.get_minimap_texture(Vector2i(184, 136))
	_check(map != null and Vector2i(map.get_size()) == Vector2i(184, 136), "the minimap has the size asked for")
	var img := map.get_image() if map != null else Image.create(1, 1, false, Image.FORMAT_RGBA8)
	var lines := 0
	for y in img.get_height():
		for x in img.get_width():
			lines += int(img.get_pixel(x, y).a > 0.5)
	_check(lines > 100, "with the walls the hero has seen (%d points)" % lines)
	_check(lines > 0 and img.get_region(Rect2i(76, 52, 32, 32)).get_used_rect().has_area(), "and his arrow in the middle")
	_check(not bridge.is_automap_active(), "the big map stays closed")


# An item out of the bag at the hero's feet, then back into the bag.
func _test_pick_up(full := false) -> void:
	var item: Dictionary = bridge.get_player_backpack()[0]
	bridge.set_ui_panels(0, 1)
	OS.delay_msec(300)
	bridge.click_inventory_slot(1, int(item["cell_y"]) * 10 + int(item["cell_x"]))
	_check(_wait_until(bridge.has_held_item, 1500), "%s in the hand" % item["name"])
	bridge.drop_held_item()
	bridge.set_ui_panels(0, 0)
	_check(_wait_until(func(): return _kind() == "pickup", 2500), "beside an item the button picks it up (%s)" % _kind())
	if full:
		bridge.dev_debug_command(FULL_BAG, 0)
		_check(_wait_until(func(): return _kind() == "stairs", 1500), "with no room for it the button does what is next to it (%s)" % _kind())
		return
	var cell: Vector2i = bridge.get_touch_target()["cell"]
	bridge.touch_main(true)
	bridge.touch_main(false)
	_check(_wait_until(func(): return not bridge.get_active_items().any(func(i): return Vector2i(i["tile_x"], i["tile_y"]) == cell), 2500), "and it is gone from the floor")


func _test_open() -> void:
	var things: Array = bridge.get_active_objects().filter(func(o): return o["selectable"] and _far(_hero(), Vector2i(o["tile_x"], o["tile_y"])) < 9)
	things.sort_custom(func(a, b): return _far(_hero(), Vector2i(a["tile_x"], a["tile_y"])) < _far(_hero(), Vector2i(b["tile_x"], b["tile_y"])))
	for o: Dictionary in things:
		var cell := Vector2i(o["tile_x"], o["tile_y"])
		if _walk_beside(cell, 4000) and _wait_until(func(): return _kind() == "open", 500):
			var target: Vector2i = bridge.get_touch_target()["cell"]
			var id: int = bridge.get_active_objects().filter(func(x): return Vector2i(x["tile_x"], x["tile_y"]) == target)[0]["id"]
			bridge.touch_main(true)
			bridge.touch_main(false)
			_check(_wait_until(func(): return bridge.get_active_objects().any(func(x): return x["id"] == id and (x["is_open"] or x["is_broken"] or not x["selectable"])), 2500),
				"beside a %s the button opens it" % o["category"])
			return
	_check(false, "something to open near the start (%d things)" % things.size())


func _test_attack() -> void:
	var near := _alive()
	near.sort_custom(func(a, b): return _far(_hero(), Vector2i(a["pos_x"], a["pos_y"])) < _far(_hero(), Vector2i(b["pos_x"], b["pos_y"])))
	for m: Dictionary in near.slice(0, 12):
		if _kind() == "attack":
			break
		_walk_beside(Vector2i(m["pos_x"], m["pos_y"]), 2500)
	_check(_kind() == "attack", "an enemy near: the button attacks (%s)" % _kind())
	var alive := _alive().size()
	bridge.touch_main(true)
	_check(_wait_until(func(): return _alive().size() < alive, 10000), "held, it kills")
	_check(_wait_until(func(): return _alive().size() < alive - 1, 15000), "and goes on with the next")
	bridge.touch_main(false)
	OS.delay_msec(1200)
	var acts := {}
	for i in 40:
		acts[bridge.get_player_continuous_pos()["action"]] = true
		OS.delay_msec(20)
	_check(not acts.has("ATTACK") and not acts.has("RATTACK"), "let go, he stops (%s)" % str(acts.keys()))


# Missiles by the hero's hand: where the first one is heading, in cells.
var _bolts := 0                  # seen by the last _shot(), also one that hit before it had flown a cell

func _shot(cast: Callable) -> Vector2:
	_bolts = 0
	_wait_until(func(): return not bridge.get_active_missiles().any(func(m): return m["type"] == FIREBOLT_GRAPHIC), 4000)
	cast.call()
	var from := Vector2.INF
	var end := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < end:
		for m: Dictionary in bridge.get_active_missiles().filter(func(m): return m["type"] == FIREBOLT_GRAPHIC):   # not a skeleton's arrow
			if from == Vector2.INF:
				_bolts += 1
				from = Vector2(m["pos_x"], m["pos_y"])
			elif Vector2(m["pos_x"], m["pos_y"]).distance_to(from) > 40.0:     # by its kind, not its id: that is a place in the list, and an arrow that ends moves it
				return _cells(Vector2(m["pos_x"], m["pos_y"]) - from).normalized()
		OS.delay_msec(3)
	return Vector2.ZERO


# from the view's 2D world to cells
func _cells(p: Vector2) -> Vector2:
	return Vector2(p.x / 64.0 + p.y / 32.0, p.y / 32.0 - p.x / 64.0)


func _test_casts() -> void:
	bridge.bind_spell_hotkey(FIREBOLT, SPELL, 0)
	bridge.bind_spell_hotkey(CHAIN_LIGHTNING, SPELL, 1)
	bridge.select_spell(CHAIN_LIGHTNING, SPELL)
	for m in _alive():       # a bolt at one that stands beside the hero ends before it can be seen
		if _far(_hero(), Vector2i(m["pos_x"], m["pos_y"])) <= 2:
			bridge.dev_debug_command(MONSTER_LIFE, m["id"] * 10000)
		else:
			bridge.dev_debug_command(STONE, m["id"])
	OS.delay_msec(200)
	var hero := _hero()
	for dir in [Vector2i(5, 0), Vector2i(0, 5), Vector2i(-5, 0), Vector2i(0, -5)]:
		var way := _shot(bridge.cast_at_cell.bind(0, hero + dir))
		if way != Vector2.ZERO:
			_check(way.dot(Vector2(dir).normalized()) > 0.9, "aimed at a cell %s it flies there (%s)" % [dir, way])
			break
	var mana: int = bridge.get_player_mana()
	bridge.cast_at_nearest(3)
	OS.delay_msec(400)
	_check(bridge.get_player_mana() >= mana, "an empty slot casts nothing")
	bridge.cast_at_cell(0, Vector2i(-3, 500))
	OS.delay_msec(400)
	_check(bridge.get_player_mana() >= mana, "nor does a cell off the map")
	var bolt: Dictionary = bridge.get_spell_info(FIREBOLT, SPELL)
	_check(bolt["name"] == "Firebolt" and bolt["type_text"].begins_with("Level ") and bolt["detail"].begins_with("Damage: ") and int(bolt["mana"]) > 0, "what a firebolt does, whatever page the book shows: %s" % [bolt])
	hero = _hero()
	var enemies := _alive().filter(func(m): return m["is_visible"]).map(func(m): return Vector2(m["pos_x"], m["pos_y"]) - Vector2(hero))
	var way := _shot(bridge.cast_at_nearest.bind(0))
	_check(way != Vector2.ZERO and _hero() == hero, "at the nearest: a firebolt, though Chain Lightning is the readied spell (%d seen, enemies at %s, he does %s, hero moved %s, mana %d)" % [_bolts, enemies, bridge.get_player_continuous_pos()["action"], _hero() - hero, bridge.get_player_mana()])
	if not enemies.is_empty():
		_check(enemies.any(func(e): return way.dot(e.normalized()) > 0.85), "towards an enemy (%s, %d in sight)" % [way, enemies.size()])
	_test_fifth_place()


# Owner, 2026-12-28: the phone's fifth skill is the spell of the PC's right mouse button, one and the same.
func _test_fifth_place() -> void:
	var ready := func() -> Array: return [int(bridge.get_player_spell()), int(bridge.get_player_spell_type())]
	_check(ready.call() == [CHAIN_LIGHTNING, SPELL], "Chain Lightning is on the right button")
	bridge.bind_spell_hotkey(FIREBOLT, SPELL, 4)
	_check(_wait_until(func(): return ready.call() == [FIREBOLT, SPELL], 1000), "put on the fifth place, Firebolt is (%s)" % [ready.call()])
	var bolt: Array = bridge.get_available_spells().filter(func(s): return s["id"] == FIREBOLT and s["type"] == SPELL)
	_check(bolt.size() == 1 and bolt[0]["hotkey"] == "F1", "and still on key 1")
	var flies := func(graphic: int) -> bool: return bridge.get_active_missiles().any(func(m): return m["type"] == graphic)
	_wait_until(func(): return not flies.call(FIREBOLT_GRAPHIC), 4000)
	bridge.cast_at_nearest(4)
	_check(_wait_until(flies.bind(FIREBOLT_GRAPHIC), 3000), "the fifth button casts it")
	bridge.select_spell(CHAIN_LIGHTNING, SPELL)
	_wait_until(func(): return ready.call() == [CHAIN_LIGHTNING, SPELL], 1000)
	OS.delay_msec(600)
	bridge.cast_at_cell(4, _hero() + Vector2i(3, 0))
	_check(_wait_until(flies.bind(LIGHTNING_GRAPHIC), 3000), "chosen for the right button, Chain Lightning is on the fifth too")
	OS.delay_msec(1500)


func _use(item: int, name: String) -> void:
	bridge.dev_debug_command(GIVE, item)
	_wait_until(func(): return bridge.get_player_backpack().any(func(i): return i["name"] == name), 1000)
	for i: Dictionary in bridge.get_player_backpack():
		if i["name"] == name:
			bridge.use_inventory_slot(1, int(i["cell_y"]) * 10 + int(i["cell_x"]))
			return


func _has(name: String) -> bool:
	return bridge.get_player_backpack().any(func(i): return i["name"] == name)


# A scroll that wants a target waits for the tap that names it; no pointer lies about to take one from.
func _test_targets() -> void:
	bridge.dev_debug_command(TAKE_GOLD, 0) # _test_pick_up() filled the bag with it
	_use(SCROLL_OF_TELEPORT, "Scroll of Teleport")
	_check(_wait_until(func(): return bridge.get_cursor_id() == CURSOR_TELEPORT, 1500), "a scroll of teleport asks where (%d)" % bridge.get_cursor_id())
	var hero := _hero()
	OS.delay_msec(500)
	_check(_hero() == hero and _has("Scroll of Teleport"), "until then nothing happens")
	bridge.cancel_targeting_cursor()
	_check(_wait_until(func(): return bridge.get_cursor_id() == CURSOR_HAND, 1000) and _has("Scroll of Teleport"), "called off, the scroll is still there")
	for i: Dictionary in bridge.get_player_backpack().filter(func(i): return i["name"] == "Scroll of Teleport"):
		bridge.use_inventory_slot(1, int(i["cell_y"]) * 10 + int(i["cell_x"]))
	_wait_until(func(): return bridge.get_cursor_id() == CURSOR_TELEPORT, 1500)
	bridge.use_cursor_at(Vector2i(-3, 500))
	OS.delay_msec(200)
	_check(bridge.get_cursor_id() == CURSOR_TELEPORT, "a cell off the map is no answer")
	hero = _hero()
	var there := hero + Vector2i(5, 0)
	bridge.use_cursor_at(there)
	_check(_wait_until(func(): return _far(_hero(), hero) >= 2, 3000) and _far(_hero(), there) < _far(hero, there), "a tap on %s takes him there (%s)" % [there, _hero()])
	_check(bridge.get_cursor_id() == CURSOR_HAND and not _has("Scroll of Teleport"), "the scroll is used up")
	_use(SCROLL_OF_PORTAL, "Scroll of Town Portal")
	_check(_wait_until(func(): return not _has("Scroll of Town Portal"), 3000) and bridge.get_cursor_id() == CURSOR_HAND, "a town portal opens beside him, it asks nothing")


# Another class's skill. Without a pointer nothing lies under it: it waits for the finger, and does not give up.
func _test_disarm() -> void:
	bridge.dev_debug_command(TEACH, TRAP_DISARM)
	bridge.bind_spell_hotkey(TRAP_DISARM, 0, 3)
	OS.delay_msec(200)
	bridge.cast_at_nearest(3)
	_check(_wait_until(func(): return bridge.get_cursor_id() == CURSOR_DISARM, 2000), "Trap Disarm asks which (%d)" % bridge.get_cursor_id())
	OS.delay_msec(400)
	_check(bridge.get_cursor_id() == CURSOR_DISARM, "until it is told")
	bridge.cancel_targeting_cursor()
	_check(_wait_until(func(): return bridge.get_cursor_id() == CURSOR_HAND, 1000), "or called off")
	var hero := _hero()
	var things: Array = bridge.get_active_objects().filter(func(o): return o["selectable"])
	things.sort_custom(func(a, b): return _far(Vector2i(a["tile_x"], a["tile_y"]), hero) < _far(Vector2i(b["tile_x"], b["tile_y"]), hero))
	_check(not things.is_empty(), "something to try it on")
	if things.is_empty():
		return
	var it: Dictionary = things[0]
	bridge.cast_at_nearest(3)
	_wait_until(func(): return bridge.get_cursor_id() == CURSOR_DISARM, 2000)
	bridge.interact_with_object(int(it["id"]), int(it["tile_x"]), int(it["tile_y"]))
	_check(_wait_until(func(): return bridge.get_cursor_id() == CURSOR_HAND, 15000), "he goes to the thing he is shown (%s from %s) and tries" % [Vector2i(it["tile_x"], it["tile_y"]), hero])
	_check(_far(_hero(), Vector2i(it["tile_x"], it["tile_y"])) <= 2, "beside it (%s)" % _hero())


func _test_stairs(start: Vector2i) -> void:
	var way: Array = bridge.get_level_triggers().filter(func(t): return _far(Vector2i(t["x"], t["y"]), start) <= 3)
	_check(not way.is_empty(), "stairs beside the start")
	var end := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < end and _far(_hero(), start) > 0:
		bridge.walk_to_tile(start.x, start.y)
		_wait_until(func(): return _hero() == start, 800)
	var pressed := false
	end = Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < end and not bridge.is_level_loading():
		if _kind() == "attack":      # an enemy near comes first
			bridge.touch_main(true)
			_wait_until(func(): return _kind() != "attack", 5000)
			bridge.touch_main(false)
		elif _kind() in ["stairs", "pickup", "open"]:
			pressed = _kind() == "stairs"
			bridge.touch_main(true)
			bridge.touch_main(false)
			_wait_until(bridge.is_level_loading, 2000)
		else:
			bridge.walk_to_tile(start.x, start.y)
			OS.delay_msec(300)
	_check(pressed, "beside the stairs the button takes them")
	_check(_wait_until(func(): return bridge.get_current_level() != 2, 8000), "and he is on another level")
	_wait_until(func(): return not bridge.is_level_loading(), 15000)     # the engine does not stop in the middle of a load
