extends "res://warlock_binding.gd"

# Engine-driven (run_tests.sh --all). Plan item 105, task 7: the Warlock binds weakened demons. When one can be bound, what it
# does for him, every way the bond ends, and a save in the middle of a fight. Games side by side, each in a process of its own.
# needs-local: godot_d1_3d/bin

const STRIKES := 4      # MonsterMode::MeleeAttack


func _init() -> void:
	var part := OS.get_environment("D1DE_TEST_PART")
	if part == "":
		var first := new_folder()
		var games := {}
		for game in ["one goat", "what it does", "level 15", "stairs", "the end", "spared", "presses", "older save"]:
			var there: String = first + "_" + game.replace(" ", "_")
			DirAccess.make_dir_absolute(there)
			DirAccess.copy_absolute(first.path_join("diablo.ini"), there.path_join("diablo.ini"))
			games[there] = beside(game, there)
		for there in games:
			finished(games[there])
			if there.ends_with("_stairs"):
				again("a new game", there)
			remove_folder(there)
		remove_folder(first)
	elif part == "a new game":
		_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and _until(func(): return not bridge.get_hero_list().is_empty(), 5000), "the hero of the stairs")
		_check(launch(false) and pact()["waiting"] == 0, "in a new game nobody waits for him %s" % [pact()])
	else:
		_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and bridge.create_hero(HERO, WARLOCK), "a new hero")
		_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
		_check(launch(false) and warp(1), "in the Cathedral")
		bridge.bind_spell_hotkey(BIND, SKILL, 0)
		clear_the_room()
		match part:
			"one goat":
				_one_goat()
			"what it does":
				_what_it_does()
			"level 15":
				_two()
			"stairs":
				_stairs()
			"the end":
				_the_end()
			"spared":
				_spared()
			"presses":
				_presses()
			"older save":
				_older_save()
	finish()


func _one_goat() -> void:
	dev(GOD, 0)
	var goat: int = spawn(FLESH_CLAN)[0]
	_check(not pact()["bindable"].has(goat), "at full life it is no candidate")
	bridge.cast_at_cell(0, at(monster(goat)))
	_check(_until(func(): return message() in ["This demon is still too strong", "Ez a démon még túl erős"], 2500), "too strong yet: %s" % message())
	_check(pact()["bound"].is_empty() and holds(20), "nothing happened")
	set_life(goat, 5)
	_check(_until(func(): return pact()["bindable"].has(goat), 200), "weak: a ring %s" % [pact()])
	_check(bind(goat), "bound")
	var p := pact()
	_check(p["bound"] == [goat] and p["bindable"].is_empty() and p["limit"] == 1 and holds(30), "it holds 10%% of his life, his own demon 20%% %s, %d" % [p, max_life()])
	_check(monster(goat)["is_own"] and bridge.get_target_monster_summary(goat)["is_own"], "it is his in the list and under the mouse")

	var second: int = spawn(FLESH_CLAN)[0]
	set_life(second, 3)
	_check(pact()["bindable"].is_empty(), "no free place: no ring under a second one")
	var life: int = bridge.get_player_hp_raw()
	for n in 6:
		set_life(second, 500)
		cast_on(second)
		if _until(func(): return message() in ["You cannot bind any more demons", "Több démont nem tudsz leigázni"], 900):
			break
	_check(message() in ["You cannot bind any more demons", "Több démont nem tudsz leigázni"], "he is told so: %s" % message())
	_check(pact()["bound"] == [goat] and holds(30) and bridge.get_player_hp_raw() >= life, "it cost nothing")
	set_life(second, 0)

	var zombie: int = spawn(ZOMBIE)[0]
	for n in 6:
		set_life(zombie, 500)
		dev(STONE, zombie)
		cast_on(zombie)
		if _until(func(): return message() in ["Only demons can be bound", "Csak démont lehet leigázni"], 900):
			break
	_check(message() in ["Only demons can be bound", "Csak démont lehet leigázni"], "a Zombie is no demon: %s" % message())

	clear_the_room()
	dev(GOD, 0)
	_check(let_go(goat) and holds(20), "Bind on it once more: his life is free %d" % max_life())
	_check(not monster(goat)["is_own"], "it is nobody's")
	life = bridge.get_player_hp_raw()
	set_life(goat, 500)                  # the hero's own demon goes for it at once: it shall not fall before it strikes
	var mine: int = pact()["demon_hp"]
	_check(_until(func(): return bridge.get_player_hp_raw() < life or pact()["demon_hp"] < mine, 30000), "and his enemy again: it strikes at him or at his demon")
	set_life(goat, 0)                    # its blows would break off his casts
	var fallen: Array = spawn(FALLEN_ONE)
	_check(_until(func(): return pact()["bindable"].has(fallen[0]), 300), "a fresh Fallen One needs no weakening %s" % [monster(fallen[0])])
	for n in 6:
		if not pact()["bound"].is_empty():
			break
		bridge.cast_at_nearest(0)
		OS.delay_msec(900)
	_check(pact()["bound"].size() == 1, "without aiming, Bind takes the nearest weak one %s" % [pact()])


func _what_it_does() -> void:
	var goat: int = spawn(FLESH_CLAN)[0]
	_check(bind(goat), "a goat is bound")
	dev(NO_DEMON, 0)                     # from here on every blow is the goat's
	set_life(goat, 1000)
	clear_the_room()
	dev(HERO_LIFE, 40)
	var life: int = bridge.get_player_hp_raw()
	var most := 0
	for n in 100:
		OS.delay_msec(100)
		most = maxi(most, away(monster(goat)))
	_check(bridge.get_player_hp_raw() >= life and most <= 10, "ten seconds with him: he is not hurt, it roams not far from him (%d cells at most)" % most)

	var zombie: int = spawn(ZOMBIE)[0]
	var before: int = bridge.get_player_xp()
	set_life(zombie, 0)
	_check(_until(func(): return bridge.get_player_xp() > before, 1000), "his own kill")
	var own_kill: int = bridge.get_player_xp() - before
	zombie = spawn(ZOMBIE)[0]
	dev(STONE, zombie)
	set_life(zombie, 60)
	dev(HERO_LIFE, 40)
	life = bridge.get_player_hp_raw()
	_check(_until(func(): return hp(zombie) < 55, 20000), "it hurts a Zombie")
	_check(_until(func(): return bridge.get_player_hp_raw() > life, 500), "and gives him life from it")
	before = bridge.get_player_xp()
	set_life(zombie, 1)
	# a new level in between makes a kill worth a tenth less
	_check(_until(func(): return monster(zombie).is_empty(), 15000) and bridge.get_player_xp() - before in [own_kill, own_kill * 9 / 10], "what it kills is his experience (%d, %d)" % [bridge.get_player_xp() - before, own_kill])

	bridge.bind_spell_hotkey(BLOOD_ARROW, SPELL, 1)
	set_life(goat, 30)
	for n in 5:
		dev(HERO_LIFE, 60)
		bridge.cast_at_cell(1, at(monster(goat)))
		OS.delay_msec(500)
	_check(hp(goat) >= 30 and pact()["bound"] == [goat], "his own arrows fly past it (%d)" % hp(goat))
	_follows(goat)


## It comes along on a walk, and out of a place without a way.
func _follows(goat: int) -> void:
	dev(GOD, 0)
	var gone := walk(12)
	_check(gone >= 12 and _until(func(): return away(monster(goat)) <= 4, 12000), "after a walk of %d cells he is at %s: it is beside him %s" % [gone, hero(), at(monster(goat))])


## Demons of the level itself, so that they are there after a load too; at least so many.
func _of_the_level(least: int) -> Array:    # not those clear_the_room() has just killed: they are still falling, and no save keeps them
	var out: Array = monsters().filter(func(m): return m["type"] in BINDABLE and not m["is_own"] and m["hp"] > 0).map(func(m): return m["id"])
	_check(out.size() >= least, "%d demons on the level" % out.size())
	return out


func _two() -> void:
	dev(HERO_LEVEL, 15)
	dev(GOD, 0)
	var them := []
	for id in _of_the_level(2):
		if them.size() == 2:
			break
		set_life(id, 3)                 # his others spare a weak one for three seconds: when his casts miss that long, they kill it
		dev(BRING, id)
		if bind(id):
			them.append(id)
	var sorted := func(list: Array) -> Array: return list.map(func(v): return int(v)).filter(func(v): return v >= 0)
	_check(pact()["limit"] == 2 and pact()["bound"].size() == 2, "at level 15 two are his %s" % [pact()])
	var held := max_life()
	_check(holds(40), "with his own demon they hold 40%% (%d)" % held)
	for id in them:
		set_life(id, 500)
	var zombie: int = spawn(ZOMBIE)[0]
	set_life(zombie, 5000)
	OS.delay_msec(1500)
	_check(save_and_load(), "saved and loaded in the fight")
	_check(sorted.call(pact()["bound"]) == sorted.call(them) and max_life() == held, "the same two, the same life %s %d" % [pact(), max_life()])
	_check(them.all(func(id): return monster(id).get("is_own", false)), "both his")
	dev(NO_DEMON, 0)
	set_life(zombie, 0)
	zombie = spawn(ZOMBIE)[0]
	dev(STONE, zombie)
	set_life(zombie, 5000)
	var struck := {}
	_until(func():
		for id in them:
			if monster(id).get("mode") == MELEE:
				struck[id] = true
		return struck.size() == 2, 25000)
	_until(func(): return hp(zombie) < 5000, 5000)
	_check(struck.size() == 2 and hp(zombie) < 5000, "both still fight for him %s, %d" % [struck.keys(), hp(zombie)])

	dev(NO_PACT_FILE, 1)
	_check(save_and_load() and pact()["bound"].is_empty(), "a save without his part: nobody is bound")
	_check(monsters().all(func(m): return not m["is_own"] or m["type"] in OWN_DEMON), "and nobody else's fights for him")
	dev(NO_PACT_FILE, 0)


## Plan item 163: they stay on their level when he leaves it, and are his again when he comes back.
func _stairs() -> void:
	dev(GOD, 0)
	var id := _one_of_the_level()
	_check(id >= 0 and holds(30), "bound on level 1")
	_check(warp(2) and pact()["bound"].is_empty() and holds(20), "level 2: it stayed behind, his life is free %d" % max_life())
	_check(monsters().all(func(m): return not m["is_own"] or m["type"] in OWN_DEMON), "nobody came along but his own")
	var other := _one_of_the_level()
	_check(other >= 0 and holds(30), "on level 2 he binds another one")
	_back_to(1, id, "back up")
	_back_to(2, other, "and down again: there it is the other one")
	_check(warp(0) and pact()["bound"].is_empty() and holds(20), "in Town he is without them")
	_check(save_and_load(), "saved there and loaded")
	_back_to(1, id, "from Town, after loading")
	_check(let_go(id) and warp(0) and warp(1) and not monster(id).is_empty(), "let go, to Town and back")
	_check(not monster(id)["is_own"] and pact()["bound"].is_empty() and holds(20), "it is an enemy: he had let it go")
	_check(warp(0) and save(), "saved while only the one of level 2 waits")
	var before: int = bridge.get_last_action_seq()
	bridge.dev_load_save_slot(int(bridge.get_hero_list()[0]["save_num"]))
	_until(func(): return bridge.get_last_action_seq() > before, 5000)
	OS.delay_msec(500)
	_check(_in_game() and pact()["waiting"] == 1, "loaded: one waits for him %s" % [pact()])
	_back_to(2, other, "the save knows of the other one")
	set_life(other, 0)
	_check(_until(func(): return pact()["bound"].is_empty(), 3000) and warp(1) and warp(2) and pact()["bound"].is_empty() and holds(20), "a dead one does not come back")


## Bound, or -1: one of them may die before, in a fight with his own demon or one that was on its way.
func _one_of_the_level() -> int:
	for id in _of_the_level(1).slice(0, 5):
		set_life(id, 3)                 # weak before his own demon sees it
		dev(BRING, id)
		if bind(id):
			return id
	return -1


func _back_to(level: int, id: int, what: String) -> void:
	_check(warp(level) and pact()["bound"] == [id] and holds(30), "%s: it is his %s %d" % [what, pact(), max_life()])
	_check(monster(id).get("is_own", false) and away(monster(id)) <= 3, "%s: beside him, %s" % [what, monster(id)])


func _free(why: String) -> void:
	_check(_until(func(): return pact()["bound"].is_empty(), 1000) and holds(20 if pact()["demon_hp"] > 0 else 0), "%s: nobody is bound, his life is free %s %d" % [why, pact()["bound"], max_life()])


func _the_end() -> void:
	dev(GOD, 0)
	var goat: int = spawn(FLESH_CLAN)[0]
	_check(bind(goat), "bound")
	spawn(FLESH_CLAN_ARCHER, 4)
	var xp: int = bridge.get_player_xp()
	for n in 60:
		if monster(goat).is_empty():
			break
		set_life(goat, 1)
		OS.delay_msec(500)
	_check(monster(goat).is_empty(), "other monsters kill it")
	_free("dead")
	clear_the_room()

	goat = spawn(FLESH_CLAN)[0]
	_check(bind(goat), "another one")
	var zombie: int = spawn(ZOMBIE)[0]
	dev(NO_DEMON, 0)
	dev(STONE, zombie)
	set_life(zombie, 9000)
	set_life(goat, 1000)
	_check(_until(func(): return hp(zombie) < 9000, 15000), "it fights")
	_until(func(): return monster(goat).get("mode") == MELEE, 3000)
	_check(let_go(goat), "let go in the middle of it")
	_check(pact()["bound"].is_empty() and holds(0), "his life is free %d" % max_life())
	OS.delay_msec(500)
	var left := hp(zombie)
	OS.delay_msec(3000)
	_check(hp(zombie) >= left, "it leaves the Zombie alone (%d, %d)" % [left, hp(zombie)])
	clear_the_room()

	dev(HERO_LEVEL, 30)
	OS.delay_msec(300)
	var things: int = bridge.get_active_items().size()
	xp = bridge.get_player_xp()
	var dead := 0
	for n in 12:
		var id: int = spawn(FLESH_CLAN)[0]
		if bind(id):
			set_life(id, 0)
			dead += 1
			OS.delay_msec(100)
	_check(dead == 12 and bridge.get_active_items().size() == things, "%d of his die: nothing falls (%d, %d)" % [dead, things, bridge.get_active_items().size()])
	_check(bridge.get_player_xp() == xp, "and no experience (%d)" % (bridge.get_player_xp() - xp))
	_check(pact()["bound"].is_empty() and max_life() == int(pact()["full_max_life"]), "his whole life is free")


## His own demon does not kill what he may want to bind: for three seconds it strikes the others only.
func _spared() -> void:
	dev(GOD, 0)
	var zombie: int = spawn(ZOMBIE)[0]
	dev(STONE, zombie)
	set_life(zombie, 9000)
	_check(_until(func(): return hp(zombie) < 9000, 15000), "his demon strikes a Zombie")
	var fallen: int = spawn(FALLEN_ONE)[0]
	var life := hp(fallen)
	var tick: int = bridge.get_game_tick()
	var before := hp(zombie)
	var spared := true
	while bridge.get_game_tick() < tick + 50:
		spared = spared and hp(fallen) >= life
		OS.delay_msec(10)
	_check(spared and pact()["bindable"].has(fallen), "a weak Fallen One beside it is left alone for two and a half seconds")
	_check(hp(zombie) < before, "while the Zombie is hit (%d, %d)" % [before, hp(zombie)])
	set_life(zombie, 0)
	_check(_until(func(): return monster(fallen).is_empty(), 20000), "then it is prey like any other")
	fallen = spawn(FALLEN_ONE)[0]
	tick = bridge.get_game_tick()
	spared = true
	while bridge.get_game_tick() < tick + 50:
		spared = spared and hp(fallen) > 0
		OS.delay_msec(10)
	_check(spared, "alone too")
	set_life(fallen, 0)
	var begun := 0
	var killed := 0
	for n in 6:
		var goat: int = spawn(FLESH_CLAN)[0]
		var own: int = pact()["demon_id"]
		if _until(func(): return int(monster(own).get("mode", 0)) == STRIKES and maxi(absi(at(monster(own)).x - at(monster(goat)).x), absi(at(monster(own)).y - at(monster(goat)).y)) <= 1, 6000):
			begun += 1
			set_life(goat, 3)
			tick = bridge.get_game_tick()
			_until(func(): return bridge.get_game_tick() > tick + 20 or hp(goat) <= 0, 3000)
			killed += int(hp(goat) <= 0)
		set_life(goat, 0)
		OS.delay_msec(300)
	_check(begun >= 4 and killed == 0, "a blow that had begun before the goat was weak does not take it from him (%d of %d killed)" % [killed, begun])


## Once more on a bound one lets it go; that has to be meant: he aimed at one that was his already.
func _presses() -> void:
	dev(GOD, 0)
	_stays_his("two quick presses on a monster", func(goat: int):
		cast_on(goat)
		OS.delay_msec(200)
		cast_on(goat))
	_stays_his("two quick taps without aiming", func(_goat: int):
		bridge.cast_at_nearest(0)
		OS.delay_msec(200)
		bridge.cast_at_nearest(0))
	bridge.select_spell(BIND, SKILL)
	OS.delay_msec(200)
	_stays_his("the button held on it", func(goat: int):
		var feet: Vector2i = at(monster(goat))
		var mouse: Vector2i = bridge.map_world_to_screen(Vector2((feet.x - feet.y) * 32.0, (feet.x + feet.y) * 16.0 - 20.0))
		bridge.send_input(1, 0, 0, mouse.x, mouse.y)
		OS.delay_msec(150)
		bridge.send_input(2, 3, 1, mouse.x, mouse.y))
	bridge.send_input(2, 3, 0, 0, 0)

	dev(SPAWN_TYPE, FLESH_CLAN + 3000)   # into the places of the dead, whose enemies were monsters
	var tick: int = bridge.get_game_tick()
	_check(_until(func(): return bridge.get_game_tick() > tick + 5, 2000), "new monsters come: the game goes on")
	if _fails > 0:
		return
	clear_the_room()
	var goat := -1
	for n in 5:                          # his own demon can be quicker
		goat = spawn(FLESH_CLAN)[0]
		if bind(goat):
			break
	_check(pact()["bound"] == [goat], "one is bound %s" % why)
	for n in 8:
		dev(BRING, goat)
		bridge.cast_at_nearest(0)
		OS.delay_msec(700)
	_check(pact()["bound"] == [goat], "taps with nobody else to bind do not let it go")
	dev(NO_DEMON, 0)
	for n in 6:
		bridge.cast_at_nearest(0)
		if _until(func(): return pact()["demon_hp"] > 0, 900):
			break
	_check(pact()["demon_hp"] > 0 and pact()["bound"] == [goat], "they call his own demon back %s" % [pact()])
	_check(let_go(goat), "aimed at, it goes")


## `how` binds a weak goat, or without aiming whoever is nearest; a moment later that one still has to be his.
func _stays_his(what: String, how: Callable) -> void:
	clear_the_room()
	var goat: int = spawn(FLESH_CLAN)[0]
	for n in 12:
		if monster(goat).is_empty():        # his own demon was quicker
			goat = spawn(FLESH_CLAN)[0]
		set_life(goat, 3)
		how.call(goat)
		if _until(func(): return not pact()["bound"].is_empty(), 900):
			break
		bridge.send_input(2, 3, 0, 0, 0)
	var his: Array = pact()["bound"]
	var lost := _until(func(): return pact()["bound"] != his, 2000)
	_check(his.size() == 1 and not lost, "%s: bound %s, and still his two seconds later (%s)" % [what, his, not lost])
	for id in his + [goat]:
		set_life(id, 0)
	_until(func(): return pact()["bound"].is_empty(), 1000)


## "Load Game" in a running game: his life is the one of the save, whoever is bound now.
func _older_save() -> void:
	dev(HERO_LEVEL, 15)
	dev(GOD, 0)
	var them := _of_the_level(2).slice(0, 2)
	dev(HERO_LIFE, max_life() - 2)
	_check(save_and_load() and holds(20), "saved with nobody bound")
	var life: int = bridge.get_player_hp_raw()
	_bind_all(them)
	_check(max_life() * 64 < life, "two bound: now he cannot have the life of the save")
	_check(load_last() and pact()["bound"].is_empty() and holds(20), "loaded")
	_check(bridge.get_player_hp_raw() == life, "the life of the save (%d, %d)" % [bridge.get_player_hp_raw(), life])

	_bind_all(them)
	dev(HERO_LIFE, 30)
	_check(save_and_load() and pact()["bound"].size() == 2, "saved with two bound")
	life = bridge.get_player_hp_raw()
	_check(life == 30 * 64, "with 30 points (%d)" % life)
	for id in them:
		_check(let_go(id), "one is free")
	_check(load_last() and pact()["bound"].size() == 2 and holds(40), "loaded")
	_check(bridge.get_player_hp_raw() == life, "again the life of the save (%d, %d)" % [bridge.get_player_hp_raw(), life])


func _bind_all(them: Array) -> void:
	for id in them:
		set_life(id, 3)
		dev(BRING, id)
		_check(bind(id), "%d is bound %s" % [id, why])
