extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 153 (owner, 2026-12-29): Diablo's death does not end a single player game any more.
# What he leaves behind lies there, the hero goes on, a red portal opens; the films begin when he steps into it, with his
# game saved. The next difficulty is open then, and a new round begins with all he has. Runs on a hero of its own in a temp folder.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const HERO := "Victor"
const WARLOCK := 6
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2
const GOD := 4
const MAP := 36
const PULL := 37
const SKULL_LEVER := 28
enum {LEVER, PULLED_LEVER, CLOSED_GATE}      # map_marks.gd
const HERO_LEVEL := 19
const MONSTER_LIFE := 20          # id * 10000 + life; 0 kills it
const BRING := 28                 # a monster to the hero's side
const HERO_LIFE := 23
const CHECKPOINTS := 41           # all of this difficulty
const DIABLO := 110
const RED_PORTAL := 38          # MissileGraphicID::RedPortal
const KEY_ESC := 27
const DEATH := 6                  # MonsterMode
const MANA := 35
const LEVEL_SEED := 26            # seed * 100 + level, before he goes there
const THIN_WALL := 21             # dice of a level where a wall of one cell stands beside Diablo
const BLOOD_KNIGHT := 96          # a Warlock can bind it, and it does not teleport as the mages here do
const BIND := 52                  # the Warlock's skill

var _fails := 0
var bridge
var tmp := ""
var _save := -1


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


func _init() -> void:
	tmp = OS.get_cache_dir().path_join("d1de_diablo_end_%d" % OS.get_process_id())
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


# The hero as the menu lists him.
func _listed() -> Dictionary:
	_wait_until(func(): return int(bridge.get_menu_mode()) in [MENU_MAIN, MENU_HERO_SELECT], 20000)
	if int(bridge.get_menu_mode()) == MENU_MAIN:
		bridge.menu_select_single_player()
	_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000)
	for h: Dictionary in bridge.get_hero_list():
		if h["name"] == HERO:
			return h
	return {}


func _launch(difficulty: int, saved: bool) -> void:
	bridge.launch_hero_game(_save, difficulty, saved)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading() and _hero() != Vector2i.ZERO, 15000), "the game runs")
	OS.delay_msec(400)


func _go(level: int) -> void:
	bridge.dev_warp_to_level(level)
	_wait_until(func(): return not bridge.is_level_loading() and int(bridge.get_current_level()) == level and _hero() != Vector2i.ZERO, 15000)
	OS.delay_msec(400)


func _diablo() -> Dictionary:
	for m: Dictionary in bridge.get_active_monsters_data():
		if int(m["type"]) == DIABLO:
			return m
	return {}


func _portals() -> Array:
	return bridge.get_active_missiles().filter(func(m): return int(m["type"]) == RED_PORTAL)


# Where Diablo's body lies.
func _body() -> Vector2i:
	for c: Dictionary in bridge.get_active_corpses():
		if int(c["monster_type"]) == DIABLO:
			return Vector2i(c["tile_x"], c["tile_y"])
	return Vector2i(-1, -1)


# One of the level's own: what a dev command adds is of no level, and comes back unseen.
func _bind_one() -> bool:
	bridge.bind_spell_hotkey(BIND, 0, 0)
	bridge.dev_debug_command(MANA, 500)
	for m: Dictionary in bridge.get_active_monsters_data().filter(func(m): return int(m["type"]) == BLOOD_KNIGHT and m["name"] == "Blood Knight").slice(0, 6):
		var id := int(m["id"])
		bridge.dev_debug_command(BRING, id)
		bridge.dev_debug_command(MONSTER_LIFE, id * 10000 + 3)
		OS.delay_msec(100)
		for now: Dictionary in bridge.get_active_monsters_data().filter(func(n): return int(n["id"]) == id):
			bridge.cast_at_cell(0, Vector2i(now["pos_x"], now["pos_y"]))
		if _wait_until(func(): return not bridge.get_pact_state()["bound"].is_empty(), 1200):
			return true
	return false


func _things() -> Array:
	return bridge.get_active_items()


func _walk(cell: Vector2i, max_ms := 12000) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end and _hero() != cell and bridge.is_game_running():
		var next := _step_past_stairs(cell)
		bridge.walk_to_tile(next.x, next.y)
		_wait_until(func(): return _hero() == next, 600)
	return _hero() == cell


## Beside the stairs he goes step by step round them, as a player would: the shortest way may lead over them, and then he is gone.
func _step_past_stairs(to: Vector2i) -> Vector2i:
	var from := _hero()
	var stairs: Array = bridge.get_level_triggers().map(func(t): return Vector2i(t["x"], t["y"]))
	if not stairs.any(func(s): return _far(s, from) <= 2):
		return to
	var closed := {}
	for s: Vector2i in stairs:
		closed[s] = true
	for m: Dictionary in bridge.get_active_monsters_data():
		if not m["is_own"]:
			closed[Vector2i(m["pos_x"], m["pos_y"])] = true
	var steps := _steps_from(to, closed)
	var beside := range(9).map(func(i): return from + Vector2i(i % 3 - 1, i / 3 - 1)).filter(func(c): return c != from and steps.has(c))
	beside.sort_custom(func(a, b): return steps[a] < steps[b])
	return to if beside.is_empty() else beside[0]


func _bag() -> Array:
	return bridge.get_player_backpack().map(func(i): return str(i["name"]))


# The films, one after the other, each ended by a key.
func _skip_films() -> void:
	var end := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < end and not int(bridge.get_menu_mode()) in [MENU_MAIN, MENU_HERO_SELECT]:
		bridge.send_key_event(KEY_ESC, true)
		bridge.send_key_event(KEY_ESC, false)
		OS.delay_msec(200)


func _run() -> void:
	_listed()
	_check(bridge.create_hero(HERO, WARLOCK), "a new Warlock")
	OS.delay_msec(300)
	var h := _listed()
	_save = int(h["save_num"])
	_check(int(h.get("saved_difficulty", -9)) == -1 and int(h.get("open_difficulty", -9)) == 0, "he has no game yet, and only Normal is open (%s, %s)" % [h.get("saved_difficulty"), h.get("open_difficulty")])
	_launch(0, false)
	bridge.dev_debug_command(GOD, 0)
	bridge.dev_debug_command(HERO_LEVEL, 30)
	bridge.dev_debug_command(CHECKPOINTS, 1)
	_test_the_way()
	_check(_bind_one(), "a bound demon is with him")
	var place := _kill_diablo()
	_check(_body() == place, "his body lies where he fell (%s, %s)" % [_body(), place])
	var with_him: Dictionary = bridge.get_pact_state()
	var all: Array = bridge.get_active_monsters_data()
	var left := all.filter(func(m): return m["is_alive"] and int(m["mode"]) != DEATH and Vector2i(m["pos_x"], m["pos_y"]) != Vector2i(1, 0))
	_check(bool(with_him["demon_alive"]) and with_him["bound"].size() == 1 and left.map(func(m): return m["id"]).has(int(with_him["demon_id"])) and left.map(func(m): return m["id"]).has(int(with_him["bound"][0])), "the hero's demons do not die with Diablo (%s)" % [with_him["bound"]])
	_check(left.size() == 2, "all others do")
	var things := _things()
	_test_loot(place, things)
	_test_portal_waits(place, things)
	_test_leaving_the_level(things)
	if not _test_victory():
		return                    # what follows needs it
	_test_next_round()
	_test_dead_hero()
	_test_left_in_the_scene()


# What the map shows on the way to him, and what a lever says (plan item 153).
func _test_the_way() -> void:
	_go(15)
	bridge.dev_debug_command(MAP, 0)
	OS.delay_msec(200)
	_check(bridge.get_map_level()["marks"].is_empty(), "nothing is marked that he has not seen")
	bridge.dev_debug_command(MAP, 4)
	OS.delay_msec(200)
	_check(_marks(CLOSED_GATE).size() == 1, "the closed gate to Diablo is on the map (%s)" % [_marks(CLOSED_GATE)])
	_check(not bridge.get_map_level()["ways"].any(func(w): return int(w["msg"]) == 0), "it is no way yet")
	bridge.dev_debug_command(LEVEL_SEED, THIN_WALL * 100 + 16)
	_go(16)
	bridge.dev_debug_command(MAP, 4)
	OS.delay_msec(200)
	_check(_marks(LEVER).size() == 4 and _marks(PULLED_LEVER).is_empty(), "his four levers")
	var levers: Array = bridge.get_active_objects().filter(func(o): return int(o["type"]) == SKULL_LEVER)
	levers.sort_custom(func(a, b): return a["tile_x"] < b["tile_x"] or a["tile_x"] == b["tile_x"] and a["tile_y"] < b["tile_y"])
	var said := []
	for i in levers.size():
		var after: int = bridge.get_messages(0)["entries"].size()
		bridge.dev_debug_command(PULL, int(levers[i]["id"]))
		_wait_until(func(): return _marks(PULLED_LEVER).size() == i + 1, 3000)
		_wait_until(func(): return bridge.get_messages(0)["entries"].size() > after, 2000)
		said.append(str(bridge.get_messages(0)["entries"].back()["text"]))
	_check(_marks(PULLED_LEVER).size() == 4 and _marks(LEVER).is_empty(), "pulled, they look another way")
	_check(said.count("Another room has opened.") == 2 and said.count("One more lever opens the room.") == 1 and said.count("Diablo's room has opened!") == 1, "each says what it did: %s" % [said])


func _marks(kind: int) -> Array:
	return bridge.get_map_level()["marks"].filter(func(m): return int(m["kind"]) == kind)


## Kills Diablo beside the hero and waits for the end of his last seconds.
func _kill_diablo() -> Vector2i:
	_check(_wait_until(func(): return not _diablo().is_empty(), 5000), "Diablo is there")
	var place := Vector2i(_diablo()["pos_x"], _diablo()["pos_y"])
	bridge.dev_debug_command(BRING, int(_diablo()["id"]))
	_wait_until(func(): return _far(_hero(), Vector2i(_diablo()["pos_x"], _diablo()["pos_y"])) <= 2, 2000)
	place = Vector2i(_diablo()["pos_x"], _diablo()["pos_y"])
	bridge.dev_debug_command(MONSTER_LIFE, int(_diablo()["id"]) * 10000)
	OS.delay_msec(1000)
	_check(not _diablo().is_empty() and _portals().is_empty(), "he does not go at once")
	var start := Time.get_ticks_msec()
	_check(_wait_until(func(): return _diablo().is_empty(), 12000), "after his last seconds he is gone (%d ms)" % (Time.get_ticks_msec() - start))
	OS.delay_msec(1500)
	_check(bridge.is_game_running(), "and the game goes on")
	return place


func _test_loot(place: Vector2i, things: Array) -> void:
	var near := things.filter(func(i): return _far(Vector2i(i["tile_x"], i["tile_y"]), place) <= 6)
	print("  ", near.map(func(i): return i["name"]))
	_check(near.size() >= 7, "what he left lies there (%d things)" % near.size())
	var cells := near.map(func(i): return Vector2i(i["tile_x"], i["tile_y"]))
	_check(cells.filter(func(c): return cells.any(func(o): return o != c and _far(o, c) == 1)).size() <= 2, "each a little apart, so that the names can be read (%s)" % [cells])
	_check(near.any(func(i): return str(i["name"]).begins_with("Book of ")), "a book")
	_check(near.any(func(i): return "Elixir" in str(i["name"])), "an elixir")


# How many steps each cell within 20 is away on foot.
func _steps_from(cell: Vector2i, closed := {}, most := 40) -> Dictionary:
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var steps := {cell: 0}
	var edge := [cell]
	for n in range(1, most + 1):
		var next := []
		for at: Vector2i in edge:
			for x in range(-1, 2):
				for y in range(-1, 2):
					var to := at + Vector2i(x, y)
					var open := func(c: Vector2i) -> bool: return Rect2i(0, 0, 112, 112).has_point(c) and not closed.has(c) and not solid[c.y * 112 + c.x] in [0, 2]
					if not steps.has(to) and open.call(to) and open.call(Vector2i(at.x, to.y)) and open.call(Vector2i(to.x, at.y)):
						steps[to] = n
						next.append(to)
		edge = next
	return steps


func _test_portal_waits(place: Vector2i, things: Array) -> void:
	_check(_portals().size() == 1, "one red portal is open (%d)" % _portals().size())
	if _portals().is_empty():
		return
	var gate := Vector2i(_portals()[0]["tile_x"], _portals()[0]["tile_y"])
	var steps := _steps_from(place)
	var near_him := things.filter(func(i): return _far(Vector2i(i["tile_x"], i["tile_y"]), place) <= 6)      # a dead knight leaves something too
	_check(steps.get(gate, 99) <= 12, "a short walk from him, not behind a wall (%s steps)" % steps.get(gate, "no"))
	_check(near_him.all(func(i): return steps.get(Vector2i(i["tile_x"], i["tile_y"]), 99) <= 8), "as is all that he left (%s)" % [near_him.map(func(i): return steps.get(Vector2i(i["tile_x"], i["tile_y"]), 99))])
	_check(things.all(func(i): return _far(Vector2i(i["tile_x"], i["tile_y"]), gate) >= 2) and _far(gate, place) >= 4, "it stands apart from what lies there (%s from %s)" % [gate, place])


## Town and back, as with a scroll: all is as he left it.
func _test_leaving_the_level(things: Array) -> void:
	_go(0)
	_check(_portals().is_empty(), "no red portal in Town")
	_go(16)
	for m: Dictionary in bridge.get_active_monsters_data().filter(func(m): return int(m["type"]) == BLOOD_KNIGHT):
		bridge.dev_debug_command(MONSTER_LIFE, int(m["id"]) * 10000)      # the bond ended as he left, and it would stand in his way
	_check(_wait_until(func(): return _portals().size() == 1, 2000), "back again the portal is there (%d)" % _portals().size())
	_check(_diablo().is_empty() and _things().size() >= things.size(), "and what lay there (%d of %d)" % [_things().size(), things.size()])
	_check(_body() != Vector2i(-1, -1), "his body too")


func _enter_portal() -> void:
	_wait_until(func(): return not _portals().is_empty(), 2000)
	var gate := Vector2i(_portals()[0]["tile_x"], _portals()[0]["tile_y"])
	if _hero() == gate:
		_walk(gate + Vector2i(1, 1))
	_check(_walk(gate, 8000) or not bridge.is_game_running(), "he walks to the portal")


func _test_victory() -> bool:
	var file := tmp.path_join(Array(DirAccess.get_files_at(tmp)).filter(func(f): return f.begins_with("single_"))[0])
	var before := FileAccess.get_md5(file)
	_enter_portal()
	var ended := _wait_until(func(): return not bridge.is_game_running(), 5000)
	_check(ended, "in the portal the game ends")
	if not ended:
		return false
	_skip_films()
	var h := _listed()
	_check(FileAccess.get_md5(file) != before, "the hero's file has changed")
	_check(bool(h["has_saved"]) and int(h["saved_difficulty"]) == 0 and int(h["open_difficulty"]) == 1, "Nightmare is open to him (%s, %s)" % [h["saved_difficulty"], h["open_difficulty"]])
	_launch(0, true)
	_check(int(bridge.get_current_level()) == 16 and _portals().size() == 1, "his game goes on beside the portal (level %d)" % bridge.get_current_level())
	_check(_body() != Vector2i(-1, -1), "and Diablo's body lies there")
	OS.delay_msec(1500)
	_check(bridge.is_game_running(), "which does not take him again at once")
	bridge.dev_debug_command(GOD, 0)
	bridge.set_touch_controls(true)
	var gate := Vector2i(_portals()[0]["tile_x"], _portals()[0]["tile_y"])
	_walk(gate + Vector2i(1, 1))
	_check(_wait_until(func(): return bridge.get_touch_target()["kind"] == "stairs" and bridge.get_touch_target()["cell"] == gate, 2000), "the phone's button is for the portal (%s)" % bridge.get_touch_target())
	_check(_wait_until(func(): return bridge.get_hover_item_info().get("name", "") == "Red Portal", 1000), "which has its name (%s)" % [bridge.get_hover_item_info()])
	bridge.touch_main(true)
	bridge.touch_main(false)
	_check(_wait_until(func(): return not bridge.is_game_running(), 8000), "only when he comes back to it, here with that button")
	bridge.set_touch_controls(false)
	_skip_films()
	_listed()
	return true


func _test_next_round() -> void:
	_launch(1, false)
	_check(int(bridge.get_current_level()) == 0, "a new round begins in Town")
	bridge.dev_debug_command(GOD, 0)
	var level: Variant = bridge.get_character_info()["level"]
	_check(int(level) == 30, "with the hero as he was (level %s)" % level)
	_check(bridge.get_checkpoint_list()["ways"].filter(func(w): return w["active"]).size() == 1, "each difficulty has checkpoints of its own to find")
	_go(16)
	_wait_until(func(): return not _diablo().is_empty(), 5000)
	_check(int(_diablo().get("max_hp", 0)) > 4000, "Diablo is Nightmare's (%s life)" % _diablo().get("max_hp"))
	_check(_portals().is_empty(), "and no portal is open")
	var h := {}
	bridge.save_on_leave()
	OS.delay_msec(1200)
	_to_menu()
	h = _listed()
	_check(int(h["saved_difficulty"]) == 1 and int(h["open_difficulty"]) == 1, "his saved game is Nightmare's now (%s, %s)" % [h["saved_difficulty"], h["open_difficulty"]])


# The game menu is open since the save.
func _to_menu() -> void:
	_wait_until(func(): return bridge.get_current_menu_items().any(func(r): return r["text"] == "New Game"), 3000)
	bridge.activate_modal_item(bridge.get_current_menu_items().map(func(r): return r["text"]).find("New Game"))
	_check(_wait_until(func(): return not bridge.is_game_running() and int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 8000), "back in the hero choice")


# Diablo dies, but the hero falls in the same moment: the end of 1996 with its films, and the victory counts all the same.
func _test_dead_hero() -> void:
	_launch(1, true)
	_check(int(_diablo().get("max_hp", 0)) > 4000, "his Nightmare goes on where he left it")
	bridge.dev_debug_command(MONSTER_LIFE, int(_diablo()["id"]) * 10000)
	OS.delay_msec(300)
	bridge.dev_debug_command(HERO_LIFE, 0)
	_check(_wait_until(func(): return not bridge.is_game_running(), 12000), "the game ends by itself")
	_skip_films()
	var h := _listed()
	_check(int(h["saved_difficulty"]) == 1 and int(h["open_difficulty"]) == 2, "and Hell is open to him (%s, %s)" % [h["saved_difficulty"], h["open_difficulty"]])
	_launch(1, true)
	_check(not _diablo().is_empty() and int(_diablo()["hp"]) > 0, "in his saved game Diablo still lives")


# The app is left while Diablo dies (a phone), and the game goes on from there later.
func _test_left_in_the_scene() -> void:
	bridge.dev_debug_command(GOD, 0)
	bridge.dev_debug_command(MONSTER_LIFE, int(_diablo()["id"]) * 10000)
	OS.delay_msec(1200)
	bridge.save_on_leave()
	OS.delay_msec(1200)
	_to_menu()
	_listed()
	_launch(1, true)
	_check(_wait_until(func(): return _diablo().is_empty(), 12000) and _wait_until(func(): return _portals().size() == 1, 3000), "saved in his last seconds, the scene goes on after loading, and the portal opens")
	_check(_body() != Vector2i(-1, -1) and _things().size() >= 7, "with the body and what he leaves (%d things)" % _things().size())
