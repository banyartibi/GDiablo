extends "res://warlock_play.gd"

# What the suites about bound demons share (plan item 105, task 7): bringing monsters to the hero, and binding one.

const BIND := 52
const BLOOD_ARROW := 53
const SKILL := 0
const SPELL := 1

# more dev commands
const LEVEL_SEED := 26            # seed * 100 + level, before he goes there
const SPAWN_TYPE := 27            # monster type + 1000 * how many + WEAK
const WEAK := 1000000             # three points of life
const BRING := 28                 # a monster of the level to his side, awake
const STONE := 29                 # it stands still from now on, but can be hit

const ZOMBIE := 0
const FALLEN_ONE := 4
const FLESH_CLAN := 34
const FLESH_CLAN_ARCHER := 42
const OWN_DEMON := [138, 139, 140]
## Every monster type he can bind, by its number in the engine's table.
const BINDABLE: Array[int] = [4, 5, 6, 7, 12, 13, 14, 15, 29, 30, 31, 32, 34, 35, 36, 37, 41, 42, 43, 44, 45, 52, 53, 54, 55, 60, 61, 62, 63, 64, 65, 66, 67, 76, 77, 78, 79, 80,
		81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 101, 102, 103, 104, 105, 106, 107, 108, 112, 116, 117, 119, 127, 130, 131, 134, 135, 136]
const MELEE := 4                  # MonsterMode

var why := "" # the last bind() did not work


func pact() -> Dictionary:
	return bridge.get_pact_state()


func monsters() -> Array:
	return bridge.get_active_monsters_data().filter(func(m): return m["is_alive"] and at(m) != Vector2i(1, 0))


func at(m: Dictionary) -> Vector2i:
	return Vector2i(m.get("pos_x", 0), m.get("pos_y", 0))


func away(m: Dictionary) -> int:
	var d := (at(m) - hero()).abs()
	return maxi(d.x, d.y)


func monster(id: int) -> Dictionary:
	for m in monsters():
		if m["id"] == id:
			return m
	return {}


func hp(id: int) -> int:
	return int(monster(id).get("hp", 0))


func max_life() -> int:
	return int(info()["max_hp"])


## His demons hold so many percent of his whole life: 20 his own, 10 every bound one (owner, 2026-12-27).
func holds(percent: int) -> bool:
	var whole: int = pact()["full_max_life"]
	return absf(max_life() - whole * (100 - percent) / 100.0) <= 1.0


func set_life(id: int, points: int) -> void:
	dev(MONSTER_LIFE, id * 10000 + points)


## New ones beside him: their numbers. While he is immortal (GOD), what his own demon throws kills at once: then others come.
func spawn(type: int, count := 1) -> Array:
	for n in 12:
		var before := monsters().map(func(m): return m["id"])
		dev(SPAWN_TYPE, type + 1000 * count)
		var there := func() -> Array: return monsters().map(func(m): return m["id"]).filter(func(id): return not before.has(id))
		if _until(func(): return there.call().size() >= count, 1000):
			return there.call().slice(0, count)
	return []


## Nobody but his own is left near him.
func clear_the_room(cells := 25) -> void:
	for m in monsters():
		if not m["is_own"] and away(m) < cells:
			set_life(m["id"], 0)
	OS.delay_msec(200)


func cast_on(id: int) -> void:
	var m := monster(id)
	if not m.is_empty():
		bridge.cast_at_cell(0, at(m))


## Weakens it and uses Bind on it until it is his: it moves, so a cast can miss.
func bind(id: int, life := 3) -> bool:
	for n in 12:
		if monster(id).is_empty():
			break
		if life > 0:
			set_life(id, life)
		cast_on(id)
		if _until(func(): return pact()["bound"].has(id), 900):
			return true
	why = ("not bound: %s, he said \"%s\", his life %d, %s" % [monster(id), message(), int(info()["hp"]), pact()])
	return false


func let_go(id: int) -> bool:
	for n in 12:
		cast_on(id)
		if _until(func(): return not pact()["bound"].has(id), 900):
			return true
	return false


func message() -> String:
	return bridge.get_messages(0).get("screen_text", "")
