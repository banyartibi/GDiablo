extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 151: the stick held one way takes the hero over the planks to the Caves, round the
# rocks at both ends of them, in Town; held against a long wall of rocks he stays, and somebody in his way is not walked round.
# needs-local: godot_d1_3d/bin

const PAD := 91
const ADDED := 8
const AXIS := 7
const FULL := 32767
const GRISWOLD := Vector2i(62, 63)
# from the start to the river: how far one command of the path finder goes
const ON_THE_WAY := [Vector2i(60, 64), Vector2i(52, 65), Vector2i(44, 61), Vector2i(36, 59), Vector2i(30, 63), Vector2i(26, 67)]


func _cell() -> Vector2i:
	var p: Dictionary = bridge.get_player_continuous_pos()
	return Vector2i(int(p["tile_x"]), int(p["tile_y"]))


func _walk(to: Vector2i, near := 1) -> bool:
	return _until(func() -> bool:
		var at := _cell()
		if maxi(absi(at.x - to.x), absi(at.y - to.y)) <= near:
			return true
		bridge.walk_to_tile(to.x, to.y)
		OS.delay_msec(120)
		return false, 9000)


func _stick(way: Vector2i) -> void:
	bridge.send_input(AXIS, 0, 0, PAD, way.x * FULL)
	bridge.send_input(AXIS, 1, 0, PAD, way.y * FULL)


# Up and right on the screen is y - 1.
func _stays(at: Vector2i, what: String) -> void:
	var there := _walk(at, 0)
	OS.delay_msec(300)
	_stick(Vector2i(1, -1))
	OS.delay_msec(900)
	_check(there and _cell() == at, "%s: from %s to %s" % [what, at, _cell()])
	_stick(Vector2i.ZERO)
	OS.delay_msec(200)


func _init() -> void:
	_check(start(0), "a new hero in Town")
	bridge.set_speed(50)
	bridge.send_input(ADDED, 0, 0, PAD, 0)
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var free := func(x: int, y: int) -> bool: return solid[y * 112 + x] == 1
	_check(free.call(24, 69) and free.call(25, 69) and not free.call(25, 68) and not free.call(22, 69), "the planks at 24..25, 69 with the river beside and a rock behind them")
	var came := _walk(Vector2i(68, 61))
	_stays(GRISWOLD + Vector2i(0, 1), "in front of a towner he stays and does not walk round them")
	for to in ON_THE_WAY:
		came = came and _walk(to)
		if to == Vector2i(36, 59):
			_stays(to, "pushed against the middle of a wall he stays")
	came = came and _walk(Vector2i(26, 68), 0)
	_check(came, "he stands at the river, one cell beside the planks: %s" % _cell())
	_stick(Vector2i(-1, -1))                       # up and left on the screen: along the planks
	var over := _until(func(): return _cell().x <= 19, 6000)
	_check(over, "the stick held one way takes him over the river and past the rocks: %s" % _cell())
	_stick(Vector2i.ZERO)
	OS.delay_msec(400)
	_stick(Vector2i(1, 1))                         # and back
	_check(_until(func(): return _cell().x >= 27, 6000), "and back over it: %s" % _cell())
	_stick(Vector2i.ZERO)
	remove_folder(folder)
	finish()
