extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 118: what an item gives the hero of light and what a far zoom adds do add up, and both
# are still there on the next level.
# needs-local: godot_d1_3d/bin

const WORN_LIGHT := 34            # dev command: the light radius of his items, 10 without any


func _init() -> void:
	_check(start(1), "a new Warlock in the Cathedral")
	dev(GOD, 0)
	var plain := _lit(10, 10)
	var ring := _lit(12, 10)
	var zoom := _lit(10, 13)
	var both := _lit(12, 13)
	_check(plain < ring and plain < zoom, "a ring lights more, a far zoom too (%d, %d, %d cells)" % [plain, ring, zoom])
	_check(both > ring and both > zoom, "both together more than either (%d)" % both)
	_check(_lit(12, 10) == ring, "zoomed back in the ring's light is left")
	_check(_lit(6, 10) < plain, "a curse takes light away")
	_check(_lit(10, 10) == plain, "and without anything it is as before")
	_lit(10, 15)
	_check(warp(2), "on to level 2")
	var there := _count()
	var full := _lit(10, 15)
	var small := _lit(10, 10)
	_check(absi(there - full) < absi(there - small) and full > small, "a new level begins with the zoom's light (%d cells; with it %d, without %d)" % [there, full, small])
	remove_folder(folder)
	finish()


func _lit(worn: int, zoom: int) -> int:
	dev(WORN_LIGHT, worn)
	bridge.set_zoom_vision_radius(zoom)
	OS.delay_msec(400)
	return _count()


func _count() -> int:
	return Array(bridge.get_dungeon_light_grid()).filter(func(v): return v < 15).size()
