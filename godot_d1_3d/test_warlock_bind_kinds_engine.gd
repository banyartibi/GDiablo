extends "res://warlock_binding.gd"

# Engine-driven (run_tests.sh --all). Plan item 105, task 7: which monsters a Warlock can bind, that every family fights for him
# with its own attacks and never hurts him, and that every random level has one he can bind, while other heroes' levels stay
# what they were. Games side by side, each in a process of its own.
# needs-local: godot_d1_3d/bin

const SORCERER := 2
const SCAVENGER := 16
const SUCCUBUS := 101
const LAIR := "lair.json"
## One of every way to fight: monster type -> its name in the report.
const FAMILIES := {
	4: "Fallen One", 29: "Hidden", 34: "Flesh Clan", 42: "Flesh Clan archer", 41: "Familiar", 52: "Overlord", 60: "Magma Demon", 64: "Horned Demon",
	76: "Red Storm", 81: "Winged-Demon", 85: "Slayer", 89: "Cave Viper", 93: "Black Knight", 101: "Succubus", 105: "Counselor",
	106: "Magistrate", 107: "Cabalist", 108: "Advocate", 80: "Devil Kin Brute", 117: "Hork Spawn", 119: "Necromorb",
	127: "Firebat", 130: "Crypt Demon", 131: "Hellbat"}


func _init() -> void:
	var part := OS.get_environment("D1DE_TEST_PART")
	if part == "":
		var first := new_folder()
		var games := {}
		for game in ["rules", "families 0", "families 1", "families 2", "families 3", "families 4", "families 5", "levels, Warlock", "levels, Sorcerer"]:
			var there: String = first + "_" + game.replace(" ", "_").replace(",", "")
			DirAccess.make_dir_absolute(there)
			DirAccess.copy_absolute(first.path_join("diablo.ini"), there.path_join("diablo.ini"))
			set_option(there, "Speed", "50") # ticks in a second, 20 in the common game
			set_option(there, "Randomize Quests", "0") # else the second a game begins in chooses them, and with them who stands on a level
			games[there] = beside(game, there)
		var lairs := []
		for there in games:
			finished(games[there])
			if FileAccess.file_exists(there.path_join(LAIR)):
				lairs.append(JSON.parse_string(FileAccess.get_file_as_string(there.path_join(LAIR))))
				DirAccess.remove_absolute(there.path_join(LAIR))
			remove_folder(there)
		remove_folder(first)
		_compare(lairs)
	else:
		var sorcerer := part.ends_with("Sorcerer")
		_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and bridge.create_hero(HERO, SORCERER if sorcerer else WARLOCK), "a new hero")
		_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
		_check(launch(false), "in Town")
		if part == "rules":
			_rules()
		elif part.begins_with("families"):
			_families(int(part.right(1)))
		else:
			_levels(sorcerer)
	finish()


func _all_rules() -> Dictionary:
	var out := [""]
	_until(func():
		out[0] = bridge.dev_class_rules()
		return out[0] != "", 60000)
	return JSON.parse_string(out[0])


func _rules() -> void:
	var all := _all_rules()
	var now := func(key: String) -> Array: return Array(all.get(key, [])).map(func(v): return int(v))
	_check(now.call("warlock/bindable") == Array(BINDABLE), "what he can bind: %s" % [now.call("warlock/bindable")])
	_check(now.call("sorcerer/bindable") == [], "a Sorcerer nothing")
	_check(now.call("warlock/bind_refused") == [1, 1, 1, 1, 1], "never one with a name, one that talks, one in stone, one he cannot see, one that is already his %s" % [now.call("warlock/bind_refused")])
	# life lost: by his demon under his own Fireball, by him under its arrow and its claws; by a Zombie under its arrow
	_check(now.call("warlock/harmless") == [0, 0, 0, 1, 0], "he and what he has bound do not hurt each other, nor does his Stone Curse take it %s" % [now.call("warlock/harmless")])
	# the same sixty blows with triple damage to demons, in percent of those without: Fallen One, Devil Kin Brute, Necromorb, Firebat, Horned Demon, Flesh Clan, Scavenger
	_check(now.call("warlock/triple") == [300, 300, 300, 300, 300, 300, 100], "to a Warlock the Fallen, the Necromorb, the Firebat and the Horned Demon are demons too %s" % [now.call("warlock/triple")])
	_check(now.call("warrior/triple") == [100, 100, 100, 100, 100, 300, 100], "to a Warrior they are animals %s" % [now.call("warrior/triple")])
	_check(now.call("warlock/demon_armour") == [1, 1, 0], "armour against demons helps against them (Fallen One, Flesh Clan, Scavenger) %s" % [now.call("warlock/demon_armour")])
	_check(now.call("warrior/demon_armour") == [0, 1, 0], "a Warrior's does not %s" % [now.call("warrior/demon_armour")])
	var least := []
	for level in range(1, 25):
		least.append(now.call("warlock/kinds_to_bind/%d" % level).min())
	_check(least.size() == 24 and not least.has(null) and least.min() >= 1, "forty throws of every level: each has a kind he can bind (fewest: %s)" % [least])
	_check(now.call("sorcerer/kinds_added") == [0], "a Sorcerer's levels get none %s" % [now.call("sorcerer/kinds_added")])


## Each fights beside him for up to 20 seconds of the game against two that stand still, so only it could hurt him. Then it
## goes where he goes.
func _families(sixth: int) -> void:
	dev(LEVEL_SEED, 1 * 100 + 1)         # always the same rooms
	_check(warp(1), "in the Cathedral")
	bridge.bind_spell_hotkey(BIND, SKILL, 0)
	dev(NO_DEMON, 0)
	dev(GOD, 0)                          # but not while they fight
	clear_the_room(200)
	var way := _way()
	_check(not way.is_empty() and _go(way), "a way to walk: %s, he at %s" % [way, hero()])
	var back := way.duplicate()
	back.reverse()
	_go(back)
	var n := -1
	for type: int in FAMILIES:
		n += 1
		if n % 6 != sixth:
			continue
		clear_the_room()
		var whom := ZOMBIE if type == SUCCUBUS else SCAVENGER # her magic hurts what is immune to it too, by a quarter (owner, 2026-12-30)
		var enemies := _targets(whom)
		var id: int = spawn(type)[0]
		if not bind(id):
			_check(false, "%s: %s" % [FAMILIES[type], why])
			continue
		set_life(id, 1000)
		dev(HERO_LIFE, 40)
		dev(GOD, 0)
		if not enemies.all(func(z): return hp(z) > 0): # with the hero's immortality what is thrown kills at once
			for z in enemies:
				set_life(z, 0)
			enemies = _targets(whom)
		var lost := 0
		var before: int = bridge.get_player_hp_raw()
		var struck := 0
		var until := Time.get_ticks_msec() + 8000
		while Time.get_ticks_msec() < until and not (struck > 0 and Time.get_ticks_msec() > until - 5000):
			OS.delay_msec(20)
			var life: int = bridge.get_player_hp_raw()
			lost += maxi(before - life, 0)
			before = life
			struck = enemies.reduce(func(sum, z): return sum + 9000 - hp(z), 0)
		_check(struck > 0 and lost == 0 and monster(id).get("is_own", false), "%s: %d damage, he lost %d (it at %s, they at %s, he at %s)" % [FAMILIES[type], struck, lost, at(monster(id)), enemies.map(func(z): return at(monster(z))), hero()])
		for z in enemies:
			set_life(z, 0)
		var ends := []                   # it cannot be near both without a walk
		for walk: Array in [way, back]:
			# he stops at every cell, and then it may stroll off again: beside him once in the second half of the way, or at its end
			_go(walk.slice(0, walk.size() / 2))
			_beside = Vector2i.ZERO
			_follower = id
			if _go(walk.slice(walk.size() / 2)) and (_beside != Vector2i.ZERO or _until(func(): return away(monster(id)) <= 3, 5000)):
				ends.append(_beside if _beside != Vector2i.ZERO else at(monster(id)))
			_follower = -1
		_check(ends.size() == 2, "%s goes with him: beside him at %s; he at %s, it at %s" % [FAMILIES[type], ends, hero(), at(monster(id))])
		dev(GOD, 0)
		set_life(id, 0)
		OS.delay_msec(100)


var _follower := -1        # watched while he walks: where it was last beside him
var _beside := Vector2i.ZERO


## Cell by cell, as a finger steers him: one command alone can end after a step.
func _go(way: Array) -> bool:
	for cell: Vector2i in way:
		for n in 3:
			bridge.walk_to_tile(cell.x, cell.y)
			if _until(func():
				if _follower >= 0 and away(monster(_follower)) <= 3:
					_beside = at(monster(_follower))
				return hero() == cell, 700):
				break
	return hero() == way.back()


## The way over the floor, no doors, from where he stands to a cell eight steps away.
func _way() -> Array:
	var ground: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var home := hero()
	var before := {home: home}
	var open := [home]
	while not open.is_empty():
		var cell: Vector2i = open.pop_front()
		if steps(home, cell) == 8:
			var way := [cell]
			while way[0] != home:
				way.push_front(before[way[0]])
			return way
		for side: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next := cell + side
			if not before.has(next) and ground[next.y * 112 + next.x] == 1: # floor
				before[next] = cell
				open.append(next)
	return []


## Two that stand still. Scavengers, for a Zombie is immune to magic.
func _targets(kind := SCAVENGER) -> Array:
	var out := spawn(kind, 2)
	for z in out:
		dev(STONE, z)
		set_life(z, 9000)
	return out


## Two levels whose dice gave nothing to bind, seen by him and by a Sorcerer.
func _levels(sorcerer: bool) -> void:
	var all := _all_rules()
	var out := {}
	for level in [3, 20]:
		var seeds: Array = all.get("warlock/bare_seeds/%d" % level, [])
		_check(not seeds.is_empty(), "level %d: a throw without a demon, %s" % [level, seeds])
		if seeds.is_empty():
			continue
		dev(LEVEL_SEED, int(seeds[0]) * 100 + level)
		_check(warp(level), "level %d" % level)
		out[str(level)] = _lair()
		if not sorcerer:
			var kinds: Array = _lair().map(func(m): return m[0]).filter(func(t): return t in BINDABLE)
			_check(warp(level + 1) and warp(level) and _lair().map(func(m): return m[0]).filter(func(t): return t in BINDABLE) == kinds, "they are there the second time too %s" % [kinds])
	FileAccess.open(OS.get_environment("D1DE_TEST_FOLDER").path_join(LAIR), FileAccess.WRITE).store_string(JSON.stringify(out))


func _lair() -> Array:
	var them := monsters().filter(func(m): return m["id"] > 3).map(func(m): return [m["type"], m["pos_x"], m["pos_y"]])
	them.sort()
	return them


## One that has seen its hero may have taken a step until the list was read.
func _same(some: Array, others: Array) -> bool:
	var left := others.duplicate()
	for m: Array in some:
		var i := left.find_custom(func(o): return o[0] == m[0] and maxf(absf(o[1] - m[1]), absf(o[2] - m[2])) <= 2.0)
		if i < 0:
			return false
		left.remove_at(i)
	return left.is_empty()


func _compare(lairs: Array) -> void:
	_check(lairs.size() == 2, "both lists")
	if lairs.size() != 2:
		return
	for level: String in lairs[0]:
		var his: Array = lairs[0][level]
		var theirs: Array = lairs[1].get(level, [])
		var pack := his.filter(func(m): return int(m[0]) in BINDABLE)
		var rest := his.filter(func(m): return not int(m[0]) in BINDABLE)
		_check(theirs.size() > 10 and theirs.all(func(m): return not int(m[0]) in BINDABLE), "level %s: nothing to bind for a Sorcerer among %d" % [level, theirs.size()])
		_check(_same(rest, theirs), "level %s: the same monsters in the same places (%d, %d)" % [level, rest.size(), theirs.size()])
		_check(pack.size() in [4, 5, 6] and pack.all(func(m): return m[0] == pack[0][0]), "level %s: and a pack of one kind for the Warlock %s" % [level, pack])
