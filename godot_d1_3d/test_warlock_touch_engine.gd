extends "res://test_touch_play_engine.gd"

# Engine-driven (run_tests.sh --all). Plan item 105, task 14: a Warlock played with fingers only - his spells in the touch
# spellbook, two put on skill buttons, an arrow aimed by the thumb and paid with life, a weak demon bound by Bind.

const WARLOCK := 6
const BIND := 52
const ARROW := 53
const FALLEN_ONE := 4
# dev commands (warlock_play.gd, warlock_binding.gd)
const MONSTER_LIFE := 20
const HERO_LIFE := 23
const LEARN := 24
const SPAWN_TYPE := 27
const STONE := 29


func _start(_saved: bool) -> void:
	await process_frame
	await process_frame
	bridge = game.diablo_bridge
	await _until(func(): return bridge.is_engine_ready() and int(bridge.get_menu_mode()) == MENU_MAIN, 20.0)
	bridge.menu_select_single_player()
	await _until(func(): return int(bridge.get_menu_mode()) == 2, 10.0)
	bridge.create_hero("Mordan", WARLOCK)
	var his := func() -> Array: return bridge.get_hero_list().filter(func(h): return h["name"] == "Mordan")
	await _until(func(): return not his.call().is_empty(), 10.0)
	bridge.launch_hero_game(int(his.call()[0]["save_num"]), 0, false)
	touch = game.touch_hud
	_check(await _until(func(): return bridge.is_game_running() and not bridge.is_level_loading() and touch.main.visible, 25.0), "a new Warlock's game runs, the controls are there")
	bridge.dev_warp_to_level(1)
	_check(await _until(func(): return bridge.get_current_level() == 1 and not bridge.is_level_loading(), 25.0), "in the Cathedral")
	await _wait(1.0)


func _play() -> void:
	await _start(false)
	await _spellbook()
	await _arrow()
	await _bind_one()
	_end()


func _slot_of(spell: int) -> int:
	for i in touch.skills.size():
		if int(touch.skills[i].spell.get("id", 0)) == spell:
			return i
	return -1


func _spellbook() -> void:
	bridge.dev_debug_command(LEARN, ARROW * 100 + 3)
	var page = touch.sheet.pages[&"book"]
	var tab: int = touch.sheet.TABS.map(func(t): return t[0]).find(&"book")
	for n in 4:                          # on a busy machine a tap can come before the sheet has its size
		if not touch.sheet.is_visible_in_tree():
			await _tap(touch.hero.at)
			await _until(func(): return touch.sheet.is_visible_in_tree(), 3.0)
		await _wait(0.2)
		await _tap(touch.sheet.tabs[tab].get_global_rect().get_center())
		if await _until(func(): return page.is_visible_in_tree(), 2.0):
			break
	_check(await _until(func(): return page.is_visible_in_tree() and page._spells.any(func(s): return int(s["id"]) == ARROW), 4.0), "the spellbook by touch shows Blood Arrow")
	for spell in [ARROW, BIND]:
		var i: int = page._spells.map(func(s): return int(s["id"])).find(spell)
		await _tap(page.cells[i].get_global_rect().get_center())
		_check(await _until(func(): return not page.chosen.is_empty() and page.chosen[0] == spell, 2.0), "a tap chooses spell %d: %s" % [spell, page.lines])
		if spell == ARROW:
			_check(page.lines.any(func(l): return str(l).ends_with(" life")), "its price is life")
		await _tap(page.places[0 if spell == ARROW else 1].get_global_rect().get_center())
	_check(await _until(func(): return _slot_of(ARROW) == 0 and _slot_of(BIND) == 1, 3.0), "both are on skill buttons")
	touch.back()
	_check(await _until(func(): return touch.stick.is_visible_in_tree(), 3.0), "back in the game")


func _enemy(type: int) -> Dictionary:
	var before := _monsters().map(func(m): return m["id"])
	bridge.dev_debug_command(SPAWN_TYPE, type + 1000)
	var fresh := func() -> Array: return _monsters().filter(func(m): return int(m["type"]) == type and not before.has(m["id"]))
	await _until(func(): return not fresh.call().is_empty(), 4.0)
	return {} if fresh.call().is_empty() else fresh.call()[0]


func _life_of(id: int) -> int:
	var own := _monsters().filter(func(m): return m["id"] == id)
	return int(own[0]["hp"]) if not own.is_empty() else 0


## The thumb pulls the button towards the enemy and lets go: the arrow flies and costs life, not mana.
func _arrow() -> void:
	var m: Dictionary = await _enemy(0)
	bridge.dev_debug_command(MONSTER_LIFE, int(m["id"]) * 10000 + 500)
	bridge.dev_debug_command(STONE, int(m["id"]))
	bridge.dev_debug_command(HERO_LIFE, 60)
	await _until(func(): return _life_of(m["id"]) == 500, 2.0)
	var hp: int = bridge.get_player_hp()
	var mana: int = bridge.get_player_mana()
	var d := _cell(m) - _hero()
	var way: Vector2 = Vector2(d.x - d.y, (d.x + d.y) * 0.5).normalized() * 6.0 * touch.layout["mm"]
	var at: Vector2 = touch.skills[0].at
	_finger(1, at, true)
	await process_frame
	_drag(1, at + way)
	await _wait(0.2)
	_check(touch.aim_mark.visible, "aiming Blood Arrow shows where")
	_finger(1, at + way, false)
	_check(await _until(func(): return bridge.get_active_missiles().any(func(f): return int(f.get("pact", 0)) == 1), 2.0), "let go: the arrow flies")
	_check(bridge.get_player_hp() < hp and bridge.get_player_mana() >= mana, "paid with life (%d, then %d), not with mana" % [hp, bridge.get_player_hp()])
	bridge.dev_debug_command(MONSTER_LIFE, int(m["id"]) * 10000)
	await _wait(0.4)


## A tap on the button takes the nearest: a weak demon wears the ring, and is his afterwards.
func _bind_one() -> void:
	bridge.dev_debug_command(HERO_LIFE, 60)
	var m: Dictionary = await _enemy(FALLEN_ONE)
	var id: int = m["id"]
	var his := func() -> bool: return bridge.get_pact_state()["bound"].has(id)
	var ring := false
	for n in 12:
		if his.call() or _life_of(id) == 0:
			break
		bridge.dev_debug_command(MONSTER_LIFE, id * 10000 + 3)
		ring = await _until(func(): return bridge.get_pact_state()["bindable"].has(id), 1.0) or ring
		await _tap(touch.skills[1].at)
		await _until(his, 1.0)
	_check(ring, "the weak demon can be bound, and is marked")
	_check(his.call(), "a tap on Bind: it is his (%s, \"%s\")" % [bridge.get_pact_state()["bound"], bridge.get_messages(0).get("screen_text", "")])
