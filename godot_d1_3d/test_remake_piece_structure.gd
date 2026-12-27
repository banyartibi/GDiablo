extends SceneTree

# RemakePieceStructure (spec 2026-12-13-remake-catacombs-design.md): structure from synthetic .min/.sol bytes, no
# game data. Pieces (0-based): 0 floor, 1 left-half wall (solid), 2 right-half wall (solid), 3 both halves
# (solid corner), 4 solid fill (no halves), 5 left half on a walkable piece (arch), 6 a one-row left half (fence).

const PS = preload("res://scripts/remake/dungeon/piece_structure.gd")
const Stairs = preload("res://scripts/remake/dungeon/stairs_kit.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const GRID := 112
const BLOCKS := 10

var _failed := false

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failed = true

# rows: [[left, right], ...] top row first, 5 rows for 10 blocks; the last row is the floor
func _piece(rows: Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(BLOCKS * 2)
	for r in rows.size():
		b.encode_u16(r * 4, int(rows[r][0]))
		b.encode_u16(r * 4 + 2, int(rows[r][1]))
	return b

func _data() -> Array:
	var floor_row := [7, 8]
	var pieces := [
		[[0, 0], [0, 0], [0, 0], [0, 0], floor_row],
		[[0, 0], [11, 0], [12, 0], [13, 0], floor_row],
		[[0, 0], [0, 21], [0, 22], [0, 23], floor_row],
		[[31, 32], [33, 34], [35, 36], [37, 38], floor_row],
		[[0, 0], [0, 0], [0, 0], [0, 0], [0, 0]],
		[[0, 0], [41, 0], [42 | 0x7000, 0], [43, 0], floor_row],   # high type bits do not count as tile data
		[[0, 0], [0, 0], [0, 0], [51, 0], floor_row],
	]
	var mn := PackedByteArray()
	for p in pieces:
		mn.append_array(_piece(p))
	var sol := PackedByteArray([0, 1, 1, 1, 1, 0, 1])
	return [mn, sol]

func _initialize() -> void:
	var d := _data()
	var h := PS.parse_min(d[0], BLOCKS)
	_check(h.size() == 14, "two heights per piece (%d)" % h.size())
	_check(h[2] == 3 and h[3] == 0 and h[5] == 3 and h[6] == 4 and h[7] == 4 and h[8] == 0 and h[13] == 0, "filled rows above the floor per half")
	_check(PS.parse_min(d[0], 7).is_empty(), "an odd block count is refused")
	# Caves liquids: a solid piece without halves that blocks neither light nor missiles (.sol == 1) is lava when asked
	var lsol := PackedByteArray([0, 1, 1, 1, 7, 0, 1])
	_check(PS.classify(4, h, PackedByteArray([0, 1, 1, 1, 1, 0, 1]), &"stone", &"lava")["floor"] == &"lava", "a light-passing solid fill piece is lava in the Caves")
	_check(PS.classify(4, h, lsol, &"stone", &"lava")["floor"] == &"void", "a fill piece that blocks light stays void")
	_check(PS.classify(4, h, PackedByteArray([0, 1, 1, 1, 1, 0, 1]))["floor"] == &"void", "without a liquid kind it stays void")
	var sol: PackedByteArray = d[1]
	var want := [
		[0, &"", &"", &"stone"], [1, &"wall", &"", &"stone"], [2, &"", &"wall", &"stone"], [3, &"wall", &"wall", &"stone"],
		[4, &"", &"", &"void"], [5, &"arch", &"", &"stone"], [6, &"fence", &"", &"stone"], [99, &"", &"", &"stone"]]
	for w in want:
		var c := PS.classify(int(w[0]), h, sol)
		_check(c["nw"] == w[1] and c["ne"] == w[2] and c["floor"] == w[3], "piece %d -> nw %s ne %s floor %s (got %s)" % [w[0], w[1], w[2], w[3], str(c)])

	# a small room: walls along x = 10 (nw) and y = 10 (ne), corner at (10, 10), a free pier at (14, 14),
	# an arch in the nw wall at (10, 13), fill around; stairs from the trigger table
	var grid := PackedInt32Array()
	grid.resize(GRID * GRID)
	grid.fill(4)
	for y in range(10, 17):
		for x in range(10, 17):
			grid[y * GRID + x] = 0
	for y in range(11, 17):
		grid[y * GRID + 10] = 1
	for x in range(11, 17):
		grid[10 * GRID + x] = 2
	grid[10 * GRID + 10] = 3
	grid[10 * GRID + 16] = 3   # the end of the ne run, drawn with both halves (a fill piece)
	grid[13 * GRID + 10] = 5
	grid[14 * GRID + 14] = 3
	grid[13 * GRID + 13] = 5   # a walkable piece with a filled half, no wall beside it
	grid[0] = -1
	var cells := PS.cell_structure(grid, h, sol, {Vector2i(12, 12): &"stairs_down"})
	var at := func(x: int, y: int) -> Dictionary: return cells[y * GRID + x]
	_check(at.call(10, 10)["nw"] == &"wall" and at.call(10, 10)["ne"] == &"wall", "the room corner keeps both walls (they run on)")
	_check(at.call(16, 10)["ne"] == &"wall" and at.call(16, 10)["nw"] == &"", "a both-halves cell on a wall running along x keeps only that wall (no stub)")
	_check(bool(at.call(14, 14)["column"]) and at.call(14, 14)["nw"] == &"", "a corner piece with no wall running on is a pier")
	_check(at.call(10, 13)["nw"] == &"arch", "a walkable piece with a filled half inside a wall run is an arch")
	_check(at.call(13, 13)["nw"] == &"", "a lone filled half on a walkable cell in the open is no arch")
	_check(at.call(12, 12)["floor"] == &"stairs_down", "stairs come from the trigger table")
	_check(at.call(0, 0)["floor"] == &"void" and at.call(30, 30)["floor"] == &"void", "outside the map and solid fill are void")

	# by construction the structure blocks exactly where the pieces are solid
	var solidity := PackedByteArray()
	solidity.resize(GRID * GRID)
	for i in grid.size():
		solidity[i] = 1 if (grid[i] < 0 or PS.is_solid(sol, grid[i])) else 0
	var bad := Builder.verify_walkability(cells, solidity)
	_check(bad.is_empty(), "the builder's walkability gate passes on the derived structure (%d mismatches)" % bad.size())
	_test_hell(h, sol)
	_test_hell_bones_side_by_side(h, sol)
	_test_things()
	_test_engine_sol()

	if _failed:
		print("FAILED: test_remake_piece_structure")
		quit(1)
	else:
		print("ALL PASS: test_remake_piece_structure")
		quit(0)

# Item 80 (owner 2026-12-16): Hell. In a floor at (10..30, 10..30) inside the lava: a wall run along y = 20 (ne,
# x 10..19) and one along x = 20 (nw, y 12..19) meeting at the convex corner piece (20, 20), which carries both halves;
# a lone pier at (15, 25), a lone fence at (25, 25) and a lone full wall at (25, 14).
func _test_hell(h: PackedByteArray, sol: PackedByteArray) -> void:
	var grid := PackedInt32Array()
	grid.resize(GRID * GRID)
	grid.fill(4)
	for y in range(10, 31):
		for x in range(10, 31):
			grid[y * GRID + x] = 0
	for x in range(10, 20):
		grid[20 * GRID + x] = 2
	for y in range(12, 20):
		grid[y * GRID + 20] = 1
	grid[20 * GRID + 20] = 3
	grid[25 * GRID + 15] = 3
	grid[25 * GRID + 25] = 6
	grid[14 * GRID + 25] = 1
	var cells := PS.cell_structure(grid, h, sol, {}, true, false, &"lava", true)
	var at := func(x: int, y: int) -> Dictionary: return cells[y * GRID + x]
	var bare := func(c: Dictionary) -> bool: return c.get("nw", &"") == &"" and c.get("ne", &"") == &"" and not bool(c.get("column", false))
	_check(int(at.call(15, 25).get("tusks", 0)) == 2 and bare.call(at.call(15, 25)), "Hell: a lone pier is a tall tusk cluster, not a totem")
	_check(int(at.call(25, 25).get("tusks", 0)) == 1 and bare.call(at.call(25, 25)), "Hell: a lone fence is a small tusk spike, not a wall piece")
	# item 92: a spike beside the stairs stood there as a column, because the stairs' own pieces were read as a wall
	var by_stairs := grid.duplicate()
	for x in range(25, 28):
		by_stairs[26 * GRID + x] = 1
	var alone := PS.cell_structure(by_stairs, h, sol, Stairs.floor_kinds([{"kind": "down", "cells": [Vector2i(25, 26), Vector2i(26, 26), Vector2i(27, 26)]}]), true, false, &"lava", true)
	_check(int((alone[25 * GRID + 25] as Dictionary).get("tusks", 0)) == 1, "Hell: a spike beside the stairs is a spike")
	_check(int(at.call(25, 14).get("tusks", 0)) == 2 and bare.call(at.call(25, 14)), "Hell: a lone full wall is a tall tusk cluster")
	_check(at.call(25, 25)["floor"] == &"stone" and at.call(15, 25)["floor"] == &"stone", "Hell: tusk cells keep their floor (not the lava flood)")
	_check(bare.call(at.call(20, 20)) and bool(at.call(20, 20).get("cap", false)), "Hell: the convex corner drops both one-cell overhangs and keeps a bone column on the junction")
	_check(at.call(19, 20)["ne"] == &"wall" and at.call(20, 19)["nw"] == &"wall", "Hell: the two runs still reach the corner")
	_check(bool(at.call(10, 20).get("cap", false)) and bool(at.call(20, 12).get("cap", false)), "Hell: each free wall end is capped by a bone column")
	_check(int(at.call(15, 20).get("tusks", 0)) == 0 and not bool(at.call(15, 20).get("cap", false)), "Hell: a wall cell inside a run stays a wall")
	var solidity := PackedByteArray()
	solidity.resize(GRID * GRID)
	for i in grid.size():
		solidity[i] = 1 if (grid[i] < 0 or PS.is_solid(sol, grid[i])) else 0
	var bad := Builder.verify_walkability(cells, solidity)
	_check(bad.is_empty(), "Hell: the walkability gate passes with tusks and trimmed corners (%d mismatches: %s)" % [bad.size(), str(bad.slice(0, 6))])
	# the Crypt (2026-12-23): the corner's overhangs go too, a square pier of the wall's own stone closes it
	var crypt := PS.cell_structure(grid, h, sol, {}, true, false, &"lava", false, true)
	var corner: Dictionary = crypt[20 * GRID + 20]
	_check(bare.call(corner) and corner.has("post") and not corner.has("cap"), "Crypt: the convex corner is a pier, no wall hangs over (%s)" % corner)
	_check((crypt[20 * GRID + 19] as Dictionary)["ne"] == &"wall" and (crypt[19 * GRID + 20] as Dictionary)["nw"] == &"wall", "Crypt: both runs still reach the corner")
	_check(Builder.verify_walkability(crypt, solidity).is_empty(), "Crypt: the pier blocks like the engine's piece")
	# the Catacombs (2026-12-23): every corner had two round columns, one of them a cell too far out; and a doorway is one only
	# between walls, not in a stub past the corner
	grid[21 * GRID + 20] = 5
	var tomb := PS.cell_structure(grid, h, sol, {}, true, true)
	corner = tomb[20 * GRID + 20]
	_check(bare.call(corner) and bool(corner.get("cap", false)), "Catacombs: the convex corner is one round column (%s)" % corner)
	_check((tomb[21 * GRID + 20] as Dictionary)["nw"] == &"" and not (tomb[21 * GRID + 20] as Dictionary).has("cap") and not (tomb[22 * GRID + 20] as Dictionary).has("cap") and not (tomb[20 * GRID + 21] as Dictionary).has("cap"),
		"Catacombs: no doorway and no column past the corner")
	grid[21 * GRID + 20] = 0
	for x in range(21, 26):   # the wall turns the other way: from the north to the east
		grid[20 * GRID + x] = 2
		grid[20 * GRID + 30 - x] = 0
	for x in range(10, 20):
		grid[20 * GRID + x] = 0
	for mark: String in ["cap", "post"]:
		var turn: Dictionary = PS.cell_structure(grid, h, sol, {}, true, mark == "cap", &"", false, mark == "post")[20 * GRID + 20]
		_check(turn["nw"] == &"" and turn["ne"] == &"wall" and turn.has(mark), "a corner that turns away has its %s too (%s)" % [mark, turn])
	grid[20 * GRID + 20] = 3
	for x in range(10, 26):
		grid[20 * GRID + x] = 2 if x < 20 else (3 if x == 20 else 0)
	# the other themes are untouched: no tusks, the corner keeps its walls
	var cat := PS.cell_structure(grid, h, sol)
	var any_tusks := false
	for c: Dictionary in cat:
		if int(c.get("tusks", 0)) > 0:
			any_tusks = true
	_check(not any_tusks and (cat[20 * GRID + 20] as Dictionary)["ne"] == &"wall", "outside Hell nothing becomes tusks and corners keep their walls")

# Plan item 131 (owner 2026-12-27, both looks of one place: "a few bones are walls in Hell"): the free-standing bones are pieces of their
# own (304, 308 tall, 314 small). Where two of them touch, or one a wall, the rule for lone pieces took them for a bit of wall.
func _test_hell_bones_side_by_side(h: PackedByteArray, sol: PackedByteArray) -> void:
	var heights := PackedByteArray()
	heights.resize(315 * 2)
	var solid := PackedByteArray()
	solid.resize(315)
	for real in [[0, 0], [1, 1], [2, 2], [3, 3], [4, 4], [304, 3], [308, 3], [314, 6]]:      # number -> which of this suite's shapes it has
		solid[real[0]] = sol[real[1]]
		for side in 2:
			heights[real[0] * 2 + side] = h[real[1] * 2 + side]
	var grid := PackedInt32Array()
	grid.resize(GRID * GRID)
	grid.fill(4)
	for y in range(10, 31):
		for x in range(10, 31):
			grid[y * GRID + x] = 0
	for x in range(10, 20):
		grid[20 * GRID + x] = 2                         # a wall
	var bones := {Vector2i(15, 14): 304, Vector2i(15, 15): 308, Vector2i(25, 25): 304, Vector2i(26, 25): 314, Vector2i(25, 26): 314,
			Vector2i(20, 20): 308, Vector2i(14, 21): 314}   # two in a column, three in a corner, one at the wall's end, one before it
	for c: Vector2i in bones:
		grid[c.y * GRID + c.x] = bones[c]
	var cells := PS.cell_structure(grid, heights, solid, {}, true, false, &"lava", true, false, PS.THINGS.get(&"hell", {}))
	var wrong := []
	for c: Vector2i in bones:
		var d: Dictionary = cells[c.y * GRID + c.x]
		if int(d.get("tusks", 0)) != (1 if bones[c] == 314 else 2) or d["nw"] != &"" or d["ne"] != &"" or d.get("column", false) or d["floor"] != &"stone":
			wrong.append([c, bones[c], d])
	_check(wrong.is_empty(), "Hell: bones are bones, whatever stands beside them %s" % [wrong])
	_check(range(10, 20).all(func(x): return cells[20 * GRID + x]["ne"] == &"wall") and bool(cells[20 * GRID + 20].get("cap", false)), "Hell: the wall beside them stays whole, with its column at the end")


# Item 82 (2026-12-21): DevilutionX corrects a few pieces right after loading a level's .sol (gendung.cpp
# LoadLevelSOLData); the raw MPQ file lacks those fixes. Hell's piece 210 is walkable to the engine, but the raw
# file marks it solid, so the Remake drew it as a one-cell lava pool and counted a walkability mismatch for it.
# Plan item 112 (owner 2026-12-27): a scaffold stands before a wall. The engine calls its cells solid, but the floor goes on under it
# and the wall behind it is a wall: the cells were drawn as nothing and the wall, with no walkable cell beside it, as buried rock.
func _test_things() -> void:
	var floor_row := [7, 8]
	var mn := PackedByteArray()
	for p in [[[0, 0], [0, 0], [0, 0], [0, 0], floor_row], [[0, 0], [11, 0], [12, 0], [13, 0], floor_row], [[0, 0], [0, 0], [0, 0], [0, 0], [0, 0]],
			[[0, 0], [11, 0], [12, 0], [13, 61], floor_row], [[0, 0], [11, 0], [12, 0], [13, 0], floor_row], [[0, 0], [0, 0], [0, 0], [0, 0], floor_row]]:
		mn.append_array(_piece(p))
	var h := PS.parse_min(mn, BLOCKS)
	var sol := PackedByteArray([0, 1, 1, 1, 1, 1])          # floor, wall, rock, a wall with the scaffold's top beside it, a wall with its middle, its feet
	var things := {3: {"ne": &""}, 4: {"wall_thing": &"scaffold"}, 5: PS.STANDS}
	var grid := PackedInt32Array()
	grid.resize(GRID * GRID)
	grid.fill(2)
	for y in range(10, 30):
		grid[y * GRID + 10] = 1
		for x in range(11, 20):
			grid[y * GRID + x] = 0
	grid[14 * GRID + 10] = 3
	grid[15 * GRID + 10] = 4
	for y in [15, 16, 17]:
		grid[y * GRID + 11] = 5
	var cells := PS.cell_structure(grid, h, sol, {}, true, true, &"", false, false, things)
	var at := func(x: int, y: int) -> Dictionary: return cells[y * GRID + x]
	var gaps := []
	for y in range(10, 30):
		var c: Dictionary = at.call(10, y)
		if c["nw"] != &"wall" or c["ne"] != &"" or c["floor"] != &"stone" or (y > 10 and c.get("cap", false)):
			gaps.append([y, c])
	_check(gaps.is_empty(), "the wall runs on behind a scaffold, with no column in it %s" % [gaps])
	_check(range(15, 18).all(func(y): return at.call(11, y)["floor"] == &"stone"), "the floor runs on under it")
	_check(at.call(10, 15).get("wall_thing", &"") == &"scaffold" and not at.call(10, 14).has("wall_thing"), "it stands at the wall's cell that says so")
	var solidity := PackedByteArray()
	solidity.resize(GRID * GRID)
	for i in grid.size():
		solidity[i] = 1 if PS.is_solid(sol, grid[i]) else 0
	_check(Builder.verify_walkability(cells, solidity).is_empty(), "the walkability gate passes")
	_check(at.call(5, 5)["floor"] == &"void" and at.call(9, 15)["floor"] == &"void", "the rock behind stays rock")
	var cata: Dictionary = PS.THINGS[&"catacombs"]
	for run: Array in [[417, 419, 413, 415], [421, 422, 425, 426]]:     # the two scaffolds' wall pieces, in their order along the wall
		_check(run.filter(func(p): return cata.get(p, {}).has("wall_thing")) == [run[1]], "one thing in every run of wall pieces %s" % [run])
	_check([414, 416, 420, 424, 427, 428].all(func(p): return cata.get(p, {}) == PS.STANDS), "all feet of both are known")


func _test_engine_sol() -> void:
	var raw := PackedByteArray()
	raw.resize(500)
	raw[210] = 1
	raw[142] = 1
	raw[300] = 1
	var hell := PS.engine_sol(&"hell", raw)
	_check(hell[210] == 0 and hell[300] == 1, "Hell: piece 210 is not solid, as the engine has it; other pieces unchanged")
	_check(raw[210] == 1, "engine_sol returns a copy (the raw table is untouched)")
	_check(PS.engine_sol(&"crypt", raw)[142] == 0, "Crypt: piece 142 is not solid, as the engine has it")
	_check(PS.engine_sol(&"caves", raw) == raw and PS.engine_sol(&"catacombs", raw) == raw and PS.engine_sol(&"hive", raw) == raw,
		"Caves, Catacombs and Hive: no corrections")
	var h2 := PackedByteArray()
	h2.resize(500 * 2)
	var c := PS.classify(210, h2, hell, &"stone", &"lava", true)
	_check(c["floor"] == &"stone", "Hell: piece 210 is plain floor, not a one-cell lava pool (got %s)" % str(c))
