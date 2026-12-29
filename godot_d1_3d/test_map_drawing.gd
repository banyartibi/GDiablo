extends SceneTree

# Plan item 147: the map's shapes, made of what the engine tells (scripts/ui/map/map_shape.gd), and where they are drawn
# (map_drawing.gd). Engine-free.

const Shape = preload("res://scripts/ui/map/map_shape.gd")
const Marks = preload("res://scripts/ui/map/map_marks.gd")
const Drawing = preload("res://scripts/ui/map/map_drawing.gd")

const SIDE := 40
const T := Shape.Type
const F := Shape.Flag

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


## `places`: {Vector2i: [type, flags]}; all of them known.
func _cells(places: Dictionary) -> PackedByteArray:
	var cells := PackedByteArray()
	cells.resize(SIDE * SIDE * 3)
	for at: Vector2i in places:
		var i := (at.y * SIDE + at.x) * 3
		cells[i] = places[at][0]
		cells[i + 1] = places[at][1]
		cells[i + 2] = 4
	return cells


func _shape(places: Dictionary) -> Shape:
	return Shape.new(_cells(places))


func _initialize() -> void:
	_walls()
	_doors()
	_floor()
	_stairs()
	_other_marks()
	await _places()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _walls() -> void:
	var s := _shape({Vector2i(5, 3): [T.VERTICAL, 0], Vector2i(5, 4): [T.VERTICAL, 0], Vector2i(5, 5): [T.VERTICAL, 0]})
	_check(s.walls == [[Vector2(5, 3), Vector2(5, 6)]], "three walls behind each other are one line: %s" % [s.walls])
	s = _shape({Vector2i(5, 3): [T.CROSS, 0], Vector2i(6, 3): [T.HORIZONTAL, 0]})
	_check(s.walls.size() == 2 and [Vector2(5, 3), Vector2(7, 3)] in s.walls and [Vector2(5, 3), Vector2(5, 4)] in s.walls, "a corner: two lines from one point: %s" % [s.walls])
	s = _shape({Vector2i(5, 3): [T.CAVE_HORIZONTAL, 0], Vector2i(6, 4): [T.HORIZONTAL, 0], Vector2i(5, 5): [T.CAVE_VERTICAL, 0]})
	_check(s.walls.size() == 2 and [Vector2(5, 4), Vector2(7, 4)] in s.walls and [Vector2(6, 5), Vector2(6, 6)] in s.walls, "a cave's walls stand on the far edges: %s" % [s.walls])
	s = _shape({Vector2i(5, 3): [T.DIAMOND, 0], Vector2i(8, 8): [T.VERTICAL, F.VERTICAL_ARCH]})
	_check(s.walls.is_empty() and s.columns == [Vector2(5, 3), Vector2(8, 8)], "columns, and an arch is one with a way beside it: %s" % [s.columns])
	s = _shape({Vector2i(8, 8): [T.HORIZONTAL, F.HORIZONTAL_GRATE]})
	_check(s.grates == [[Vector2(8, 8), Vector2(9, 8)]] and s.walls.is_empty(), "a grate is a line of its own kind")
	s = _shape({Vector2i(8, 8): [T.CORNER, 0], Vector2i(9, 9): [T.NONE, 0]})
	_check(s.walls.is_empty() and s.columns.is_empty(), "corners and floor have no wall")


func _doors() -> void:
	var s := _shape({Vector2i(5, 3): [T.VERTICAL, F.VERTICAL_DOOR]})
	_check(s.doors == [[Vector2(5, 3.25), Vector2(5, 3.75)]], "a door in the middle of its wall: %s" % [s.doors])
	_check([Vector2(5, 3), Vector2(5, 3.25)] in s.walls and [Vector2(5, 3.75), Vector2(5, 4)] in s.walls, "with wall on both sides: %s" % [s.walls])
	s = Shape.new(_cells({Vector2i(5, 3): [T.HORIZONTAL, F.HORIZONTAL_DOOR]}), Shape.CATACOMBS)
	_check(s.doors == [[Vector2(4.75, 3), Vector2(5.25, 3)]] and s.walls == [[Vector2(5.25, 3), Vector2(6, 3)]], "in the Catacombs it stands at the corner: %s %s" % [s.doors, s.walls])


func _floor() -> void:
	var s := _shape({Vector2i(5, 3): [T.NONE, 0], Vector2i(6, 3): [T.VERTICAL, F.DIRT], Vector2i(9, 9): [T.RIVER, 0]})
	_check(s.ground == [Vector2i(5, 3)], "floor is what is known and not solid rock: %s" % [s.ground])
	_check(s.water == [Vector2i(9, 9)], "and water is water")
	_check(s.wet(Vector2i(9, 9)) > 0.0 and s.wet(Vector2i(9, 9)) < 0.5 and s.wet(Vector2i(5, 3)) == 0.0, "less of it at its bank")
	_check(_shape({}).ground.is_empty(), "what is not known is not there")
	s = _shape({Vector2i(5, 3): [T.VERTICAL, 0], Vector2i(6, 3): [T.NONE, 0], Vector2i(5, 4): [T.NONE, 0], Vector2i(6, 4): [T.NONE, 0]})
	_check(s.ends_well(Vector2i(6, 4)) and s.ends_well(Vector2i(5, 3)) and s.ends_well(Vector2i(5, 4)), "the floor reaches a wall and the next place")
	var rock := _shape({Vector2i(5, 3): [T.NONE, 0], Vector2i(6, 3): [T.NONE, F.DIRT], Vector2i(5, 4): [T.NONE, 0], Vector2i(6, 4): [T.NONE, 0]})
	_check(not rock.ends_well(Vector2i(6, 4)), "and where solid rock begins without a wall")
	_check(not s.ends_well(Vector2i(7, 4)) and not s.ends_well(Vector2i(6, 3)), "and fades where he has not seen on")
	var one := PackedByteArray([0, 0, 0])
	_check(Shape.new(one).ground.is_empty(), "too few numbers: nothing")


func _stairs() -> void:
	var ways := [{"at": Vector2(5.5, 3.0), "msg": 0}, {"at": Vector2(6.0, 3.0), "msg": 0}, {"at": Vector2(6.5, 3.0), "msg": 0}, {"at": Vector2(20, 20), "msg": 1},
		{"at": Vector2(30, 30), "msg": 0}]
	var found := Shape.gather(ways)
	_check(found.size() == 3 and found[0]["at"] == Vector2(6.0, 3.0), "one mark for the cells of one stair: %s" % [found])


## Where things are drawn: the hero in the middle, east to the right and down.
func _places() -> void:
	var map := Drawing.new()
	root.add_child(map)
	map.size = Vector2(800, 600)
	map.half = 20.0
	map.middle = Vector2(10, 10)
	_check(map.on_screen(Vector2(10, 10)) == Vector2(400, 300), "the middle is in the middle")
	_check(map.on_screen(Vector2(11, 10)) == Vector2(420, 310) and map.on_screen(Vector2(10, 11)) == Vector2(380, 310), "x runs down to the right, y down to the left")
	_check(Drawing.way(0) == Vector2(0, 1) and Drawing.way(4) == Vector2(0, -1) and Drawing.way(6) == Vector2(1, 0), "south is down, north up, east right")
	var made := map.shapes_made
	map.show_level({"level": 1, "cells": _cells({Vector2i(5, 3): [T.NONE, 0]}), "words": [], "ways": []})
	_check(map.shapes_made == made + 1, "a level is worked out")
	map.show_level({"level": 1, "cells": _cells({Vector2i(5, 3): [T.NONE, 0]}), "words": [], "ways": []})
	_check(map.shapes_made == made + 1, "and not again while he sees nothing new")
	map.show_level({"level": 1, "cells": _cells({Vector2i(5, 3): [T.NONE, 0], Vector2i(5, 4): [T.NONE, 0]}), "words": [], "ways": []})
	_check(map.shapes_made == made + 2, "but when he does")
	map.show_level({"level": 16, "cells": _cells({Vector2i(5, 3): [T.NONE, 0]}), "words": [], "ways": [], "marks": [{"at": Vector2(5, 3), "kind": Marks.Kind.LEVER}]})
	made = map.shapes_made
	map.show_level({"level": 16, "cells": _cells({Vector2i(5, 3): [T.NONE, 0]}), "words": [], "ways": [], "marks": [{"at": Vector2(5, 3), "kind": Marks.Kind.PULLED_LEVER}]})
	_check(map.shapes_made == made + 1, "a lever that he pulls changes the map")
	map.names = true
	for i in 3:
		await process_frame
	map.free()


## What else is on the map (plan item 153): every kind has its sign, and a name but the lever with which nothing is left to do.
func _other_marks() -> void:
	_check(Marks.Kind.values().filter(func(k): return Marks.of(k) == "") == [Marks.Kind.PULLED_LEVER], "all have a name but a pulled lever")
	_check(Marks.colour(Marks.Kind.LEVER) != Marks.colour(Marks.Kind.PULLED_LEVER), "which also looks another way")
