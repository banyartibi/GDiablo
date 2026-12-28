extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88, stage 2, task 8: the whole game played with fingers only - to a monster
# and kill it, a potion from the floor, a drink, an aimed spell, the big map, the stairs. On a temp copy of one test hero.
# test_touch_town_play_engine.gd extends it.

const MENU_MAIN := 1
const DARK := 15

var _fails := 0
var game
var touch
var bridge
var _save := 51                 # BitiAutoTest_2: Cathedral, level 2, a level 50 sorcerer
var _save_dir := ""


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_save_dir = OS.get_cache_dir().path_join("d1de_touch_play_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_save_dir)
	var home := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
	for file in ["single_%d.hsv" % _save, "diablo.ini"]:
		DirAccess.copy_absolute(home.path_join(file), _save_dir.path_join(file))
	OS.set_environment("D1DE_SAVE_DIR", _save_dir)
	OS.set_environment("D1DE_CONFIG_DIR", _save_dir)
	OS.set_environment("D1DE_TOUCH", "1")
	OS.set_environment("D1DE_SKIP_INTRO", "1")
	OS.set_environment("D1DE_DEV_WARP", "1")         # for dying
	root.size = Vector2i(2772, 1280)
	game = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(game)
	_play()


func _finger(i: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(i: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = at
	Input.parse_input_event(e)


func _tap(at: Vector2) -> void:
	_finger(3, at, true)
	await _wait(0.06)
	_finger(3, at, false)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _hero() -> Vector2i:
	var p: Dictionary = bridge.get_player_continuous_pos()
	return Vector2i(p["tile_x"], p["tile_y"])


static func _far(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _monsters() -> Array:
	return bridge.get_active_monsters_data().filter(func(m): return m["is_alive"])


func _cell(m: Dictionary) -> Vector2i:
	return Vector2i(roundi(m["pos_x"]), roundi(m["pos_y"]))


## The first step of the shortest way round the walls to any of the goals.
func _step(goals: Dictionary) -> Vector2i:
	var grid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var from := _hero()
	var things := {}          # barrels, chests: not in the grid of the walls
	for o in bridge.get_active_objects():
		if o["solid"]:
			things[Vector2i(o["tile_x"], o["tile_y"])] = true
	var shut := func(c: Vector2i) -> bool: return grid[c.y * 112 + c.x] in [0, 2] or things.has(c)
	var first := {from: Vector2i.ZERO}
	var queue: Array[Vector2i] = [from]
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var n := c + d
			if first.has(n) or not Rect2i(0, 0, 112, 112).has_point(n) or shut.call(n):
				continue
			if d.x != 0 and d.y != 0 and (shut.call(Vector2i(n.x, c.y)) or shut.call(Vector2i(c.x, n.y))):
				continue
			first[n] = d if c == from else first[c]
			if goals.has(n):
				return first[n]
			queue.append(n)
	return Vector2i.ZERO


## The left thumb steers until `there` says so.
func _steer(goals: Callable, there: Callable, seconds: float) -> bool:
	_finger(0, touch.stick.at, true)
	var ok: bool = await _until(func() -> bool:
		if there.call():
			return true
		var step := _step(goals.call())
		_drag(0, touch.stick.at + Vector2(step.x - step.y, step.x + step.y).normalized() * touch.stick.radius)
		return false, seconds)
	_finger(0, touch.stick.at, false)
	return ok


func _on_screen(cell: Vector2i) -> Vector2:
	return touch.world._on_screen(game.native_25d_instance, Vector2((cell.x - cell.y) * 32.0, (cell.x + cell.y) * 16.0 + 16.0))


func _start(saved: bool) -> void:
	await process_frame
	await process_frame
	bridge = game.diablo_bridge
	await _until(func(): return bridge.is_engine_ready() and int(bridge.get_menu_mode()) == MENU_MAIN, 20.0)
	bridge.menu_select_single_player()
	await _wait(0.8)
	bridge.launch_hero_game(_save, 0, saved)
	touch = game.touch_hud
	_check(await _until(func(): return bridge.is_game_running() and not bridge.is_level_loading() and touch.main.visible, 25.0), "the game runs, the controls are there")
	_check(not game.hud.bar.visible and touch.stick.life_text() != "0 / 0", "in the bar's place, with the hero's life (%s)" % touch.stick.life_text())
	await _wait(1.0)


func _play() -> void:
	await _start(true)
	var start := _hero()
	await _pick_up()
	await _drink()
	await _cast()
	await _name_tag()
	await _map()
	await _kill()
	await _stairs(start)
	await _die()
	_end()


# There is no way round the choices after death, so they have to come by themselves and answer to a finger.
func _die() -> void:
	var asked := Time.get_ticks_msec()
	bridge.dev_debug_command(15, -2000)
	# a long limit: the new level is still being built, 4.4 s of it on a busy machine
	_check(await _until(func(): return touch.rows.is_visible_in_tree(), 25.0), "he dies, the choices come by themselves (%.1f s)" % ((Time.get_ticks_msec() - asked) / 1000.0))
	var words: Array = touch.rows.list.rows.map(func(r): return str(r["text"]))
	_check(not touch.rows.close.visible and not touch.stick.is_visible_in_tree(), "only they are left: %s" % [words])
	touch.back()
	await _wait(0.5)
	_check(touch.rows.is_visible_in_tree(), "back does not lead round them")
	await _tap(touch.rows.list.row_rect(words.find("Load Game")).get_center())
	_check(await _until(func(): return int(bridge.get_player_hp()) > 0 and touch.stick.is_visible_in_tree() and not bridge.is_level_loading(), 25.0), "Load Game: he lives, at %s" % _hero())
	await _wait(1.0)
	_check(bridge.get_loading_level().x == -1, "and nothing is on its way any more (%s)" % bridge.get_loading_level())
	# owner, 2026-12-24: once more, and now New Game: the loading screen came over the heroes and stayed
	bridge.dev_debug_command(15, -2000)
	_check(await _until(func(): return touch.rows.is_visible_in_tree(), 25.0), "he dies again")
	await _wait(0.4)
	words = touch.rows.list.rows.map(func(r): return str(r["text"]))
	await _tap(touch.rows.list.row_rect(words.find("New Game")).get_center())
	_check(await _until(func(): return int(bridge.get_menu_mode()) == 2, 10.0), "New Game: the engine waits for a hero")
	await _wait(1.0)
	_check(game.main_menu_instance.visible and not game.loading_layer.visible, "and the menu is to be seen")


func _end() -> void:
	bridge.quit_engine()
	for file in DirAccess.get_files_at(_save_dir):
		DirAccess.remove_absolute(_save_dir.path_join(file))
	DirAccess.remove_absolute(_save_dir)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _pick_up() -> void:
	var light: PackedByteArray = bridge.get_dungeon_light_grid()
	var lit := func(i: Dictionary) -> bool: return light[i["tile_y"] * 112 + i["tile_x"]] < DARK
	var items: Array = bridge.get_active_items().filter(func(i): return _far(_hero(), Vector2i(i["tile_x"], i["tile_y"])) < 14 and lit.call(i))
	if items.is_empty():
		_check(false, "an item in sight of the start")
		return
	items.sort_custom(func(a, b): return _far(_hero(), Vector2i(a["tile_x"], a["tile_y"])) < _far(_hero(), Vector2i(b["tile_x"], b["tile_y"])))
	var cell := Vector2i(items[0]["tile_x"], items[0]["tile_y"])
	var gone := func() -> bool: return not bridge.get_active_items().any(func(i): return Vector2i(i["tile_x"], i["tile_y"]) == cell)
	await _tap(_on_screen(cell))
	_check(await _until(gone, 8.0), "a tap on the %s: the hero goes and takes it" % items[0]["name"])


func _drink() -> void:
	var had: int = touch.rejuv.count
	await _tap(touch.rejuv.at)
	_check(await _until(func(): return touch.rejuv.count == had - 1, 2.0), "a drink: %d, then %d" % [had, touch.rejuv.count])


func _cast() -> void:
	bridge.bind_spell_hotkey(1, 1, 4)
	_check(await _until(func(): return int(touch.skills[4].spell.get("id", 0)) == 1, 2.0), "a spell on the fifth place is on the fifth button")
	var mana: int = bridge.get_player_mana()
	var skill = touch.skills[4]
	var at: Vector2 = skill.at
	_finger(1, at, true)
	await process_frame
	_drag(1, at + Vector2(-6.0, -3.0) * touch.layout["mm"])
	await _wait(0.2)
	_check(touch.aim_mark.visible, "aiming shows where")
	_finger(1, at + Vector2(-6.0, -3.0) * touch.layout["mm"], false)
	_check(await _until(func(): return bridge.get_player_mana() < mana, 2.0), "let go: the bolt flies, mana %d, then %d" % [mana, bridge.get_player_mana()])
	_check(not touch.aim_mark.visible, "the mark is gone")


# Plan item 110: the tag beside the portal turns the engine's own switch, the one in the options.
func _name_tag() -> void:
	var on: bool = bridge.is_item_label_highlight_enabled()
	for want in [not on, on]:
		await _tap(touch.names.at)
		_check(await _until(func(): return bridge.is_item_label_highlight_enabled() == want, 2.0), "a tap on the tag: the names of the things on the floor are %s" % ("on" if want else "off"))


func _map() -> void:
	await _tap(touch.minimap.box.get_center())
	_check(await _until(bridge.is_automap_active, 2.0), "a tap on the small map opens the big one")
	_check(touch.minimap.drawing.shapes_made > 0, "the small one had its picture")
	await _wait(0.2)
	await _tap(touch.minimap.box.get_center())
	_check(await _until(func(): return not bridge.is_automap_active(), 2.0), "and closes it")


func _kill() -> void:
	var goals := func() -> Dictionary:
		var out := {}
		for m in _monsters():
			out[_cell(m)] = true
		return out
	var beside := func() -> bool: return _monsters().any(func(m): return _far(_hero(), _cell(m)) <= 1)
	var before := _monsters().size()
	var killed := func() -> bool: return _monsters().size() < before
	for i in 6:
		if killed.call():
			break
		await _steer(goals, func(): return beside.call() or killed.call(), 15.0)
		_finger(1, touch.main.at, true)
		await _until(func(): return killed.call() or not beside.call(), 6.0)
		_finger(1, touch.main.at, false)
	_check(killed.call(), "walked to a monster and beat it with the main button")


# The thumb leaves the stick as soon as the button shows the stairs, and presses while the hero still walks. Not once he
# stands on the start: with slow frames he is a step past it by then, beside a barrel, and the button opens that instead
# (2026-12-25: red 16 of 16 on a busy machine). An enemy that has come near is struck first, as the button wants it.
func _stairs(start: Vector2i) -> void:
	var away := func() -> bool: return bridge.is_level_loading() or bridge.get_current_level() != 2
	var target := func() -> String: return bridge.get_touch_target()["kind"]
	var presses := 0
	var said := ""
	for i in 8:
		if away.call():
			break
		await _steer(func(): return {start: true}, func(): return target.call() == "stairs" or _hero() == start or away.call(), 8.0)
		var kind: String = target.call()
		print("[WAY] %d: hero %s, start %s, button %s, life %s, near: %s" % [i, _hero(), start, kind, touch.stick.life_text(),
			_monsters().filter(func(m): return _far(_hero(), _cell(m)) <= 5).map(func(m): return "%s %s" % [m["name"], _cell(m)])])
		if kind == "stairs":
			presses += 1
			await _until(func(): return touch.way.visible or away.call(), 0.5)
			said = touch.way.text if touch.way.visible else "nothing"
		_finger(1, touch.main.at, true)
		await _until(func(): return away.call() or (kind != "stairs" and target.call() == "stairs"), 1.5)
		_finger(1, touch.main.at, false)
	_check(await _until(func(): return bridge.get_current_level() != 2 and not bridge.is_level_loading(), 20.0), "back to the stairs, up them with the main button (level %d)" % bridge.get_current_level())
	_check(said == "Up to level 1", "with the stairs on the button the glass says where they lead (%s)" % said)
	_check(presses == 1, "at the first press, though the thumb has only just left the stick (%d)" % presses)
