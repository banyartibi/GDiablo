extends "res://warlock_binding.gd"

# Engine-driven (run_tests.sh --all). Plan item 105, tasks 8 and 9: Drain Life, Demonic Fury, Trade Places, Blood Ritual and
# Doom Serpents; how often Blood Arrow hits deep down. Six games side by side, each in a process of its own.
# needs-local: godot_d1_3d/bin

const DOOM_SERPENTS := 16
const SERPENT_PICTURE := 14 # MissileGraphicID::DoomSerpents
const BLOOD_RITUAL := 17
const DRAIN_LIFE := 54
const DEMONIC_FURY := 55
const TRADE_PLACES := 56
const MAGMA_DEMON := 60
const FLAIL := 141 # in the engine's item table
const MACE_TYPE := 4


func _init() -> void:
	var part := OS.get_environment("D1DE_TEST_PART")
	if part == "":
		var first := new_folder()
		var games := {}
		for game in ["Drain Life", "Demonic Fury", "Trade Places", "Blood Ritual", "Doom Serpents", "Deep down"]:
			var place: String = first + "_" + game.replace(" ", "_")
			DirAccess.make_dir_absolute(place)
			DirAccess.copy_absolute(first.path_join("diablo.ini"), place.path_join("diablo.ini"))
			games[place] = beside(game, place)
		for place in games:
			finished(games[place])
			remove_folder(place)
		remove_folder(first)
	else:
		_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and bridge.create_hero(HERO, WARLOCK), "a new Warlock")
		_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
		_check(launch(false) and warp(1), "in the Cathedral")
		var spell: int = {"Drain Life": DRAIN_LIFE, "Demonic Fury": DEMONIC_FURY, "Trade Places": TRADE_PLACES, "Blood Ritual": BLOOD_RITUAL,
				"Doom Serpents": DOOM_SERPENTS, "Deep down": BLOOD_ARROW}[part]
		dev(LEARN, spell * 100 + 1)
		_says(spell)
		bridge.bind_spell_hotkey(spell, SPELL, 0)
		clear_the_room()
		match part:
			"Drain Life":
				_drains()
			"Demonic Fury":
				_rages()
			"Trade Places":
				_trades()
			"Blood Ritual":
				_gives_up()
			"Doom Serpents":
				_ring()
			"Deep down":
				_hits_deep_down()
	finish()


## Item 134 (owner, 2026-12-27): every card says what comes back to him as life.
func _says(spell: int) -> void:
	var note: String = bridge.get_spell_info(spell, SPELL).get("note", "")
	var numbers: Array = {DRAIN_LIFE: ["20%", "50%"], DEMONIC_FURY: ["11 ", "33%", "10%", "15%"], BLOOD_RITUAL: ["25%", "50%", " 2 "],
			DOOM_SERPENTS: ["8 ", "16 ", "24 ", "32 ", "10%", "50%"], BLOOD_ARROW: ["15%"], TRADE_PLACES: ["5%", "4%", "3%", "2%"]}.get(spell, [])
	_check(note.length() > 20 and numbers.all(func(n): return note.contains(n)), "its card says what it does and gives back: %s" % note)


func _raw() -> int:
	return bridge.get_player_hp_raw()


func _price(percent: int) -> int:
	return pact()["full_max_life"] * 64 * percent / 100


## What the missiles there are now are of his, for the picture (pact_spells.hpp PactLook).
func _looks() -> Array:
	return bridge.get_active_missiles().map(func(m): return m.get("pact", -1)).filter(func(look): return look != 0)


## One cast with so much life: what is left, in 1/64 points. The same as before when nothing was cast.
func _cast_with(life: int, cell: Vector2i) -> int:
	dev(HERO_LIFE, life)
	var before := _raw()
	bridge.cast_at_cell(0, cell)
	_until(func(): return _raw() != before, 1200)
	OS.delay_msec(120)
	return _raw()


## One cast at it with 50 life: what he gained beside the price, and what it lost, both in 1/64 points.
func _drained(id: int, life: int) -> Array:
	set_life(id, life)
	var left := _cast_with(50, at(monster(id)))
	return [left - 50 * 64 + _price(3), (life - hp(id)) * 64]


func _drains() -> void:
	dev(HERO_LEVEL, 10) # so that no kill in here brings him a new level, and with it all of his life
	var known: Dictionary = bridge.get_spell_info(DRAIN_LIFE, SPELL)
	var least := 11 # six tenths of a Flash (19 - 35 with a tenth of 35 Vitality) at spell level 1 (owner, 2026-12-30: too strong early)
	var most := 21
	_check(known["life_cost"] == ceili(_price(3) / 64.0) and known["detail"].contains("%d - %d" % [least, most]), "what the book says %s" % [known])
	var own: Dictionary = monster(0)
	_check(_cast_with(50, at(own)) == 50 * 64, "nobody there but his own demon: no price")
	_check(message() in ["No enemy in sight", "Nincs ellenség a közelben"], "he is told why: %s" % message())
	_check(hp(0) == int(own["hp"]), "and it is not hurt")
	var far := {}
	for m in monsters():
		if far.is_empty() or away(m) > away(far):
			far = m
	_check(away(far) > 20 and _cast_with(50, at(far)) == 50 * 64 and hp(far["id"]) == int(far["hp"]), "nor one that he cannot see")
	dev(NO_DEMON, 0) # it would steal life too, and its share of his life would be missing
	_check(holds(0), "alone, with all of his life")

	var fallen: int = spawn(FALLEN_ONE)[0]
	dev(STONE, fallen)
	var seen := []
	for n in 5:
		seen.append(_drained(fallen, 100))
		if n == 0:
			_check(_looks() == [3], "the picture knows it as Drain Life: %s" % [_looks()])
	_check(seen.all(func(d): return d[1] >= least * 64 and d[1] <= (most + 1) * 64), "each cast hurts it at once: %s" % [seen])
	_check(seen.all(func(d): return absi(d[0] - d[1] / 5) <= 32), "a fifth of it is his: %s" % [seen])
	var last := _drained(fallen, 1)
	# it heals by 1/64 in every tick until the spell comes
	_check(hp(fallen) == 0 and last[0] >= 12 and last[0] <= 23, "one that had a single point gives a fifth of it: %s" % [last])

	var magma: int = spawn(MAGMA_DEMON)[0]
	dev(STONE, magma)
	var proof := _drained(magma, 100)
	_check(proof[1] >= least * 16 and proof[1] <= (most + 1) * 16 + 32 and absi(proof[0] - proof[1] / 5) <= 32, "a Magma Demon, immune to magic, loses and gives a quarter as much: %s" % [proof])
	set_life(magma, 0)
	var zombie: int = spawn(ZOMBIE)[0]
	dev(STONE, zombie)
	var dead := _drained(zombie, 100)
	_check(dead[1] >= least * 16 and dead[1] <= (most + 1) * 16 + 32 and absi(dead[0]) <= 10, "a Zombie, immune to magic, is hurt by a quarter, but what is dead has no life to give: %s" % [dead])
	set_life(zombie, 100)
	var beside_it := hero() + (hero() - at(monster(zombie))) * 3
	_cast_with(50, beside_it) # what it gives can be just the price
	_check(hp(zombie) < 100, "aimed beside it: the nearest one is taken")
	dev(HERO_LIFE, 90)
	set_life(zombie, 100)
	OS.delay_msec(300)
	bridge.cast_at_nearest(0)
	_check(_until(func(): return hp(zombie) < 100, 1500), "without aiming too")
	set_life(zombie, 0)

	var goat: int = spawn(FLESH_CLAN)[0]
	bridge.bind_spell_hotkey(BIND, SKILL, 0)
	_check(bind(goat), "a goat is his %s" % why)
	bridge.bind_spell_hotkey(DRAIN_LIFE, SPELL, 0)
	clear_the_room()
	_check(_cast_with(50, at(monster(goat))) == 50 * 64 and hp(goat) > 0, "nothing is taken from a bound one")


var _came := 0 # what came to him as life while _blows() counted, in 1/64 points

## Blows of his demon on it in ten seconds: what each of them took.
func _blows(id: int) -> Array:
	var blows := []
	var life := hp(id)
	var his := _raw()
	_came = 0
	var end := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < end:
		var now := hp(id)
		if life - now > 5:
			blows.append(life - now)
		if now > 0:
			life = now
		_came += maxi(_raw() - his, 0)
		his = _raw()
		if his > 50 * 64: # never full: what does not fit would be missing
			dev(HERO_LIFE, 20)
		OS.delay_msec(10)
	return blows


func _fury() -> int:
	return int(pact()["fury"])


func _rages() -> void:
	dev(HERO_LEVEL, 30) # it hits nearly always then, for 16 to 42
	OS.delay_msec(300)
	_check(_fury() == 0, "calm at first")
	var zombie: int = spawn(ZOMBIE)[0]
	dev(STONE, zombie)
	set_life(zombie, 9999)
	_until(func(): return hp(zombie) < 9950, 5000)
	var total := func(blows: Array) -> int: return blows.reduce(func(a, b): return a + b, 0)
	dev(HERO_LIFE, 20)
	var calm := _blows(zombie)
	var part: float = _came / 64.0 / total.call(calm)
	_check(part > 0.085 and part < 0.115, "a tenth of what it does comes to him: %.3f" % part)
	set_life(zombie, 9999)
	dev(HERO_LIFE, 40)
	var before := _raw()
	bridge.cast_at_cell(0, hero() + Vector2i(1, 0))
	_check(_until(func(): return _fury() > 0, 1500), "Demonic Fury")
	_check(_until(func(): return _looks() == [4], 300), "a burst on his demon: %s" % [_looks()])
	_check(_fury() > 200 and _fury() <= 220, "eleven seconds at level 1 (%d ticks)" % _fury())
	var price := _price(8)
	_check(before - _raw() > price - 64 * 8 and _raw() < before, "for 8%% of his life (%d of %d)" % [before - _raw(), price])
	dev(HERO_LIFE, 20)
	var wild := _blows(zombie)
	part = _came / 64.0 / total.call(wild)
	_check(part > 0.13 and part < 0.165, "in its fury 15%% (owner, 2026-12-27): %.3f" % part)
	print("PASS: calm ", calm, " wild ", wild)
	_check(wild.size() >= calm.size() * 1.3 and calm.size() >= 8, "it strikes oftener: %d times instead of %d" % [wild.size(), calm.size()])
	_check(calm.min() >= 15 and calm.max() <= 43 and wild.min() >= 21 and wild.max() > 43 and wild.max() <= 56, "and a third harder at spell level 1: %d to %d" % [wild.min(), wild.max()])
	_check(_until(func(): return _fury() == 0, 3000), "then it is over")

	set_life(zombie, 0)
	dev(HERO_LIFE, 100)
	var cast := func() -> void:
		bridge.cast_at_cell(0, hero() + Vector2i(1, 0))
	cast.call()
	_until(func(): return _fury() > 0, 1500)
	_until(func(): return _fury() < 170, 4000)
	cast.call()
	_check(_until(func(): return _fury() > 200, 1500) and _fury() <= 220, "cast again: it starts anew and does not add up (%d)" % _fury())
	_check(warp(2) and _fury() == 0, "it ends with the level")
	clear_the_room()
	dev(NO_DEMON, 0)
	_check(_cast_with(100, hero() + Vector2i(1, 0)) == 6400 and _fury() == 0, "without a demon: no price")
	_check(message() in ["You have no demon here", "Nincs itt démonod"], "he is told why: %s" % message())
	# with a flail in his hands it is on him too, so he needs no demon for it (item 152)
	dev(GIVE, FLAIL)
	_check(_until(func(): return bridge.get_player_backpack().any(func(i): return int(i["type"]) == MACE_TYPE), 2000), "a flail in his bag")
	for it in bridge.get_player_backpack():
		if int(it["type"]) == MACE_TYPE:
			act(func(): bridge.equip_item(int(it["cell_y"]) * 10 + int(it["cell_x"])))
	_check(int(worn(HAND_LEFT).get("type", 0)) == MACE_TYPE, "and in his hands")
	_check(not pact()["fury_on_him"], "calm")
	_cast_with(100, hero() + Vector2i(1, 0))
	_check(_until(func(): return _fury() > 0 and pact()["fury_on_him"], 1500), "with a flail he rages without a demon too: %d" % _fury())


## Both sides of it: where he is, and where it is.
func _places() -> Array:
	return [hero(), at(monster(0))]


func _trades() -> void:
	var traded := 0
	var wrong := []
	for n in 50:
		if n % 10 == 9:
			walk(2)
		_until(func(): return bridge.get_player_continuous_pos()["mode"] == 0 and monster(0).get("mode", -1) == 0, 2000)
		dev(HERO_LIFE, 70) # 72 are free: his demon locks 18 of 90
		var before := _places()
		bridge.cast_at_cell(0, before[0] + Vector2i(1, 0))
		# it roams: until the spell comes it may have gone on for a step or two
		if _until(func(): return hero() != before[0] and steps(hero(), before[1]) <= 3, 1500) and _until(func(): return steps(_places()[1], before[0]) <= 3, 300):
			traded += 1
			if n == 0:
				_check(_until(func(): return _looks() == [5, 5], 300), "a burst on each side: %s" % [_looks()])
		else:
			wrong.append([before, _places(), message()])
	_check(traded == 50, "fifty times beside the stairs they have changed places: %d %s" % [traded, wrong])
	_check(70 * 64 - _raw() == _price(5), "for 5%% of his life (%d)" % (70 * 64 - _raw()))
	# the price is what its level changes (owner, 2026-12-28)
	for step in [[4, 4], [8, 3], [12, 2]]:
		dev(LEARN, TRADE_PLACES * 100 + step[0])
		_until(func(): return bridge.get_player_continuous_pos()["mode"] == 0 and monster(0).get("mode", -1) == 0, 2000)
		dev(HERO_LIFE, 70)
		var here := hero()
		bridge.cast_at_cell(0, here + Vector2i(1, 0))
		_check(_until(func(): return hero() != here, 1500) and 70 * 64 - _raw() == _price(step[1]), "at spell level %d for %d%%" % step)
	_check(walk(4) >= 4, "he can walk on")
	# it roams, and in the middle of a step it holds two cells: the count is taken with the game's time stopped, and it standing
	for n in 40:
		bridge.set_game_logic_hold(true)
		OS.delay_msec(120)
		if monster(0).get("mode", -1) == 0:
			break
		bridge.set_game_logic_hold(false)
		OS.delay_msec(130)
	_check(monster(0).get("mode", -1) == 0, "it stands while its cells are counted (mode %d)" % monster(0).get("mode", -1))
	_until(func(): return bridge.dev_class_rules() != "", 60000)
	bridge.set_game_logic_hold(false)
	var cells: Array = Array(JSON.parse_string(bridge.dev_class_rules()).get("warlock/cells", [])).map(func(v): return int(v))
	_check(cells == [1, 1, 1, 1], "each of them stands on one cell of the map, where he and it say %s" % [cells])
	dev(NO_DEMON, 0)
	var here := hero()
	_check(_cast_with(80, here + Vector2i(1, 0)) == 80 * 64 and hero() == here, "with a dead demon: no price, no step")
	_check(message() in ["Your own demon is not here", "Nincs itt a saját démonod"], "he is told why: %s" % message())


func _bind_one(type: int) -> int:
	var id: int = spawn(type)[0]
	bridge.bind_spell_hotkey(BIND, SKILL, 0)
	_check(bind(id), "bound %s" % why)
	bridge.bind_spell_hotkey(BLOOD_RITUAL, SPELL, 0)
	return id


func _gives_up() -> void:
	_check(_cast_with(50, hero() + Vector2i(1, 0)) == 50 * 64 and hp(0) > 0, "nobody bound: no price, and his own demon is never the one")
	_check(message() in ["You have no bound demon", "Nincs leigázott démonod"], "he is told why: %s" % message())
	dev(NO_DEMON, 0) # its blows would be counted too
	var goat := _bind_one(FLESH_CLAN)
	_check(holds(10), "it holds 10% of his life")

	# Zombies on the cells round about; the goat stands still beside him too
	set_life(goat, 4000) # it is weak when it is bound, and they strike it until they stand still
	dev(STONE, goat)
	OS.delay_msec(600) # a step it had begun
	var zombies: Array = spawn(ZOMBIE, 14)
	for id in zombies:
		dev(STONE, id)
		set_life(id, 300)
	set_life(goat, 40)
	dev(HERO_LIFE, 50)
	var where_it_stood := at(monster(goat))
	var price := _price(3)
	bridge.cast_at_cell(0, where_it_stood)
	_check(_until(func(): return pact()["bound"].is_empty(), 2000), "the goat is given up")
	_check(_until(func(): return _looks() == [6], 300), "with a burst of its own: %s" % [_looks()])
	OS.delay_msec(150)
	_check(hp(goat) == 0, "and dead")
	_circle(zombies, where_it_stood, 2)
	_check(holds(0), "what it held is his again (%d of %d)" % [max_life(), pact()["full_max_life"]])
	var gained := _raw() - 50 * 64 + price
	_check(gained >= 10 * 64 and gained <= 12 * 64, "a quarter of its life is his too (%d; a last blow of the goat gives a little more)" % gained)
	_check(_cast_with(50, hero() + Vector2i(1, 0)) == 50 * 64, "a second time there is nobody: no price")
	for id in zombies:
		set_life(id, 0)

	# deep in the book it reaches farther, and no cast gives him more than half of his life (owner, 2026-12-28)
	clear_the_room()
	goat = _bind_one(FLESH_CLAN)
	set_life(goat, 4000)
	dev(STONE, goat)
	OS.delay_msec(600)
	zombies = spawn(ZOMBIE, 14)
	for id in zombies:
		dev(STONE, id)
		set_life(id, 300)
	dev(LEARN, BLOOD_RITUAL * 100 + 15)
	_check(bridge.get_spell_info(BLOOD_RITUAL, SPELL).get("note", "").contains("within 4 cells"), "its card says 4 cells at spell level 15")
	set_life(goat, 4000)
	dev(HERO_LIFE, 10)
	where_it_stood = at(monster(goat))
	bridge.cast_at_cell(0, where_it_stood)
	_check(_until(func(): return pact()["bound"].is_empty(), 2000), "a mighty one is given up")
	_check(_until(func(): return bridge.get_active_missiles().any(func(m): return m.get("pact", 0) == 6 and m.get("reach", 0) == 4), 300), "and the picture knows how far it reaches")
	OS.delay_msec(300)
	_circle(zombies, where_it_stood, 4)
	gained = _raw() - 10 * 64 + price
	_check(absi(gained - max_life() * 32) <= 64, "a quarter of its 4000 would be 1000: he gets half of his %d, %.1f" % [max_life(), gained / 64.0])
	dev(LEARN, BLOOD_RITUAL * 100 + 1)
	for id in zombies:
		set_life(id, 0)

	dev(HERO_LEVEL, 15)
	clear_the_room()
	var two := [_bind_one(FLESH_CLAN), _bind_one(FLESH_CLAN)]
	_check(holds(20), "two of them hold 20%")
	for id in two: # they roam: else the other one can be nearer to that place when the spell comes
		dev(STONE, id)
	OS.delay_msec(1000) # a step they had begun
	var where := two.map(func(id): return at(monster(id)))
	OS.delay_msec(500)
	_check(two.map(func(id): return at(monster(id))) == where and where[0] != where[1], "both stand %s" % [where])
	var aim := at(monster(two[1]))
	bridge.cast_at_cell(0, aim)
	_check(_until(func(): return pact()["bound"].size() == 1, 2000), "one cast, one demon")
	OS.delay_msec(800)
	_check(pact()["bound"] == [two[0]] and holds(10) and hp(two[0]) > 0, "the one he aimed at, and the other one is not hurt %s" % [pact()])
	_check(save_and_load() and pact()["bound"].size() == 1 and holds(10), "saved and loaded: the other one is still his")


## Those that stood within the reach lost a sixth of their 300 life, the others nothing: Zombies are immune to magic, others would lose a third.
func _circle(zombies: Array, middle: Vector2i, reach: int) -> void:
	var there := zombies.filter(func(id): return hp(id) > 0)
	var in_it := there.filter(func(id): return steps(at(monster(id)), middle) <= reach)
	var out := there.filter(func(id): return steps(at(monster(id)), middle) > reach)
	_check(there.size() == zombies.size() and in_it.size() >= 4 and in_it.all(func(id): return hp(id) == 250), "%d within %d cells lose a sixth: %s" % [in_it.size(), reach, in_it.map(hp)])
	_check(out.all(func(id): return hp(id) == 300), "%d farther off lose nothing: %s" % [out.size(), out.map(hp)])
	if reach == 2:
		_check(not out.is_empty(), "and there are such")


func _serpents() -> int:
	return bridge.get_active_missiles().filter(func(m): return m["type"] == SERPENT_PICTURE).size()


## Doom Serpents go out in a circle, as the bolts of Nova do (owner, 2026-12-28).
func _ring() -> void:
	dev(NO_DEMON, 0)
	var known: Dictionary = bridge.get_spell_info(DOOM_SERPENTS, SPELL)
	_check(known["life_cost"] == 4, "4%% of his life %s" % [known])
	_check(known["detail"].contains(" - "), "what they do: %s" % known["detail"])
	# more of them with the spell's level, for a higher price
	for step in [[1, 8, 4], [4, 16, 6], [8, 24, 8], [12, 32, 10]]:
		dev(LEARN, DOOM_SERPENTS * 100 + step[0])
		_gone()
		dev(HERO_LIFE, 80)
		var before := _raw()
		var here := hero()
		bridge.cast_at_cell(0, here + Vector2i(1, 1))
		var most := [0]
		var ways := {}
		_until(func():
			var flying: Array = bridge.get_active_missiles().filter(func(m): return m["type"] == SERPENT_PICTURE)
			most[0] = maxi(most[0], flying.size())
			for m in flying:
				var way := Vector2(int(m["tile_x"]) - here.x, int(m["tile_y"]) - here.y)
				if way.length() >= 1.0:
					ways[roundi(way.angle() / (PI / 4.0)) & 7] = true
			return most[0] == step[1] and ways.size() == 8, 2500)
		_check(most[0] == step[1] and ways.size() == 8, "%d at spell level %d, to all eight sides (%d, %d)" % [step[1], step[0], most[0], ways.size()])
		_check(before - _raw() == _price(step[2]), "for %d%% of his life" % step[2])
	_check(_gone(), "at the walls they end")

	# they fly through whom they strike: a crowd round him is struck in one cast, and a tenth of it is his
	dev(LEARN, DOOM_SERPENTS * 100 + 6)
	var crowd: Array = spawn(FALLEN_ONE, 14)
	for id in crowd:
		dev(STONE, id)
	OS.delay_msec(600)
	var hurt := {}
	for n in 3: # each can miss as every spell can
		for id in crowd:
			set_life(id, 900)
		dev(HERO_LIFE, 20)
		var before := _raw()
		bridge.cast_at_nearest(0)
		_until(func(): return _serpents() > 0, 1500)
		_gone()
		var lost: Array = crowd.map(func(id): return 900 - hp(id))
		var all: int = lost.reduce(func(a, b): return a + b, 0)
		var back := (_raw() - before + _price(6)) / 64.0
		_check(all > 0 and absf(back - minf(all / 10.0, max_life() / 2.0)) < 1.5, "%.1f of %d come back" % [back, all])
		for i in crowd.size():
			if lost[i] > 5:
				hurt[steps(at(monster(crowd[i])), hero())] = hurt.get(steps(at(monster(crowd[i])), hero()), 0) + 1
	_check(hurt.get(1, 0) >= 5 and hurt.get(2, 0) >= 1, "those beside him and those behind them (cells off: how often): %s" % hurt)

	# half of his life is the most that one cast gives
	dev(LEARN, DOOM_SERPENTS * 100 + 16)
	for id in crowd:
		set_life(id, 9000)
	dev(HERO_LIFE, 20)
	var had := _raw()
	bridge.cast_at_nearest(0)
	_until(func(): return _serpents() > 0, 1500)
	_gone()
	var total: int = crowd.map(func(id): return 9000 - hp(id)).reduce(func(a, b): return a + b, 0)
	var got := (_raw() - had + _price(10)) / 64.0
	_check(total / 10.0 > max_life() / 2.0 and absf(got - max_life() / 2.0) <= 1.0, "a tenth of %d would be more than half of his %d: he gets %.1f" % [total, max_life(), got])
	for id in crowd:
		set_life(id, 0)

	dev(LEARN, DOOM_SERPENTS * 100 + 6)
	var zombie: int = spawn(ZOMBIE)[0]
	dev(STONE, zombie)
	set_life(zombie, 300)
	dev(HERO_LIFE, 80)
	bridge.cast_at_nearest(0)
	_check(_until(func(): return hp(zombie) < 299, 5000), "a Zombie, immune to magic, is hurt (%d)" % hp(zombie))
	set_life(zombie, 0)
	_gone()

	dev(HERO_LIFE, 80)
	bridge.cast_at_cell(0, hero() + Vector2i(1, 1))
	_until(func(): return _serpents() > 0, 1500)
	_check(save_and_load(), "saved and loaded while they fly")
	_check(_gone(), "they end there too")


func _gone() -> bool:
	return _until(func(): return bridge.get_active_missiles().is_empty(), 8000)


## Half of his Vitality counts for the chance to hit (owner, 2026-12-27): about two arrows in three instead of one in twenty.
func _hits_deep_down() -> void:
	_check(warp(13), "level 13")
	dev(HERO_LEVEL, 20)
	for n in int(info()["stat_pts"]):
		act(func(): bridge.add_attribute_point(3))
	_check(info()["vit_now"] == 130, "all his points in Vitality: %s" % info()["vit_now"])
	dev(NO_DEMON, 0)
	var others: Array = monsters().filter(func(m): return not m["is_own"])
	clear_the_room(60)
	var prey: int = spawn(int(others[0]["type"]))[0]
	var shots := 0
	var hits := 0
	for n in 60: # a blow of its can stop a cast
		dev(HERO_LIFE, 9999)
		set_life(prey, 400)
		bridge.cast_at_nearest(0)
		var flies := func() -> bool: return bridge.get_active_missiles().any(func(m): return m.get("pact", 0) > 0)
		if _until(flies, 500):
			shots += 1
			_until(func(): return not flies.call(), 1500)
			if hp(prey) < 399:
				hits += 1
		if shots == 24:
			break
	_check(shots == 24 and hits >= 8, "%d of %d arrows hit a %s on level 13 (%s Vitality)" % [hits, shots, others[0]["name"], info()["vit_now"]])
