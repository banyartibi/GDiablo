extends "res://warlock_binding.gd"

# Engine-driven (run_tests.sh --all). Plan item 121: his demons hunt. They go for enemies as far as his screen shows, not only for
# those close to him; without one they roam around him and look for some; when he walks on, they come along. His own demon and a
# bound one, in games side by side, each in a process of its own.
# needs-local: godot_d1_3d/bin

const SCAVENGER := 16
const FAR := 11                   # cells between him and those they hunt


func _init() -> void:
	var part := OS.get_environment("D1DE_TEST_PART")
	if part == "":
		var first := new_folder()
		var games := {}
		for game in ["far ones", "nobody there"]:
			var there: String = first + "_" + game.replace(" ", "_")
			DirAccess.make_dir_absolute(there)
			DirAccess.copy_absolute(first.path_join("diablo.ini"), there.path_join("diablo.ini"))
			set_option(there, "Speed", "50") # ticks in a second, 20 in the common game
			games[there] = beside(game, there)
		for there in games:
			finished(games[there])
			remove_folder(there)
		remove_folder(first)
	else:
		_check(open_menu(OS.get_environment("D1DE_TEST_FOLDER")) and bridge.create_hero(HERO, WARLOCK), "a new hero")
		_until(func(): return not bridge.get_hero_list().is_empty(), 5000)
		_check(launch(false), "in Town")
		dev(LEVEL_SEED, 1 * 100 + 1)     # always the same rooms
		_check(warp(1), "in the Cathedral")
		bridge.bind_spell_hotkey(BIND, SKILL, 0)
		dev(GOD, 0)
		clear_the_room(200)
		var goat: int = spawn(FLESH_CLAN)[0]
		_check(bind(goat), "a goat is bound %s" % why)
		set_life(goat, 1000)
		if part == "far ones":
			_far_ones(goat)
		else:
			_nobody_there(goat)
	finish()


func _his(goat: int) -> Array:
	return [0, goat]


func _far_ones(goat: int) -> void:
	var enemies := spawn(SCAVENGER, 2)
	for z in enemies:
		dev(STONE, z)
		set_life(z, 9000)
	var way := way_of(FAR)
	_check(not way.is_empty() and go(way), "he walks %d cells away: %s, he at %s" % [FAR, way, hero()])
	OS.delay_msec(3000)
	var near := {0: 0, goat: 0}          # looks at which it stood beside one of them
	var before: int = enemies.reduce(func(sum, z): return sum + hp(z), 0)
	for n in 50:
		OS.delay_msec(100)
		for id: int in _his(goat):
			if enemies.any(func(z): return steps(at(monster(id)), at(monster(z))) < 2):
				near[id] += 1
	var lost: int = before - enemies.reduce(func(sum, z): return sum + hp(z), 0)
	_check(enemies.all(func(z): return away(monster(z)) >= FAR - 2), "they are %s cells from him" % [enemies.map(func(z): return away(monster(z)))])
	_check(near[0] >= 40 and near[goat] >= 40 and lost > 0, "his own demon and the goat stay at them all the same: %s of 50 looks, %d damage" % [near.values(), lost])
	for z in enemies:
		set_life(z, 0)
	_check(_until(func(): return _his(goat).all(func(id): return away(monster(id)) <= 8), 8000), "when they are dead, both come back to him %s" % [_his(goat).map(func(id): return away(monster(id)))])


func _nobody_there(goat: int) -> void:
	var cells := {0: {}, goat: {}}
	var most := {0: 0, goat: 0}
	for n in 200:
		OS.delay_msec(100)
		for id: int in _his(goat):
			var m := monster(id)
			cells[id][at(m)] = true
			most[id] = maxi(most[id], away(m))
	for id: int in _his(goat):
		_check(cells[id].size() >= 12 and most[id] >= 4 and most[id] <= 10, "%s roams: %d cells in twenty seconds, at most %d from him" % ["his own" if id == 0 else "the goat", cells[id].size(), most[id]])
	var home := hero()
	var way := way_of(16)
	_check(go(way) and _until(func(): return _his(goat).all(func(id): return away(monster(id)) <= 8), 6000), "he walks from %s to %s: both come along %s" % [home, hero(), _his(goat).map(func(id): return at(monster(id)))])


## Cell by cell, as a finger steers him: one command alone can end after a step.
func go(way: Array) -> bool:
	for cell: Vector2i in way:
		for n in 3:
			bridge.walk_to_tile(cell.x, cell.y)
			if _until(func(): return hero() == cell, 700):
				break
	return not way.is_empty() and hero() == way.back()


## The way over the floor, no doors, from where he stands to a cell so many steps away, which he sees from there.
func way_of(cells: int) -> Array:
	var ground: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var home := hero()
	var before := {home: home}
	var open := [home]
	while not open.is_empty():
		var cell: Vector2i = open.pop_front()
		if steps(home, cell) == cells:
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
