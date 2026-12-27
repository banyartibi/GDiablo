extends SceneTree

# Remake Cathedral Task 5: level reader and megatile structure table. Engine-free.

const RemakeCathedralReader = preload("res://scripts/remake/dungeon/cathedral_reader.gd")
const RemakeCathedralTiles = preload("res://scripts/remake/dungeon/cathedral_tiles.gd")
const RemakeCathedralLevelBuilder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")

const FIXTURES := ["1-2588", "1-743271966", "2-1383137027", "3-844660068", "4-609325643", "4-902156014"]

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _u16(v: int) -> PackedByteArray:
	return PackedByteArray([v & 0xFF, (v >> 8) & 0xFF])

# Synthetic til: megatile 1 = pieces (10, 11, 12, 13), megatile 2 = (20, 21, 22, 23).
func _synthetic_til() -> PackedInt32Array:
	var b := PackedByteArray()
	for v in [10, 11, 12, 13, 20, 21, 22, 23]:
		b.append_array(_u16(v))
	return RemakeCathedralReader.parse_til(b)

func _grid_with(til: PackedInt32Array, ids: PackedInt32Array) -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(112 * 112)
	for j in 40:
		for i in 40:
			var id := ids[j * 40 + i]
			if id == 0:
				continue
			for q in 4:
				g[(16 + 2 * j + (q >> 1)) * 112 + 16 + 2 * i + (q & 1)] = til[(id - 1) * 4 + q]
	return g

func _test_til_and_dun() -> void:
	var til := _synthetic_til()
	if til != PackedInt32Array([10, 11, 12, 13, 20, 21, 22, 23]):
		_fail("parse_til: %s" % [til])
	var b := PackedByteArray()
	for v in [2, 2, 5, 0, 7, 300, 99]:  # 2x2 tiles, then a stray trailing word that must be ignored
		b.append_array(_u16(v))
	var dun := RemakeCathedralReader.parse_dun(b)
	if dun["size"] != Vector2i(2, 2) or dun["tiles"] != PackedInt32Array([5, 0, 7, 300]):
		_fail("parse_dun: %s" % [dun])
	if not _failed:
		print("  PASS: parse_til / parse_dun")

func _test_decode() -> void:
	var til := _synthetic_til()
	var ids := PackedInt32Array()
	ids.resize(1600)
	ids[0] = 1
	ids[41] = 2
	ids[1599] = 2
	var grid := _grid_with(til, ids)
	var got := RemakeCathedralReader.decode_megatiles(grid, til)
	if got != ids:
		_fail("decode_megatiles does not round-trip")
	# Tie: two rows match 3 of 4, the first wins; a better row later beats an earlier worse one.
	var til2 := PackedInt32Array([1, 2, 3, 9, 1, 2, 8, 4, 1, 2, 3, 4])
	var g2 := PackedInt32Array()
	g2.resize(112 * 112)
	g2[16 * 112 + 16] = 1
	g2[16 * 112 + 17] = 2
	g2[17 * 112 + 16] = 3
	g2[17 * 112 + 17] = 4
	if RemakeCathedralReader.decode_megatiles(g2, til2)[0] != 3:
		_fail("an exact row (3) must win")
	til2[8 + 3] = 7
	if RemakeCathedralReader.decode_megatiles(g2, til2)[0] != 1:
		_fail("a 3-of-4 tie keeps the first row")
	til2[0 + 3] = 9
	til2[4 + 3] = 4
	til2[4 + 2] = 3
	if RemakeCathedralReader.decode_megatiles(g2, til2)[0] != 2:
		_fail("the row with most matches must beat an earlier worse one")
	# One piece of block (1, 1) altered: previous keeps the id, without it the 3-of-4 match still finds it.
	grid[(16 + 2) * 112 + 16 + 2 + 1] = 999
	if RemakeCathedralReader.decode_megatiles(grid, til, ids)[41] != 2:
		_fail("an altered block with previous must keep the previous id")
	if RemakeCathedralReader.decode_megatiles(grid, til)[41] != 2:
		_fail("an altered block without previous must fall back to the 3-of-4 match")
	grid[(16 + 2) * 112 + 16 + 2] = 998
	if RemakeCathedralReader.decode_megatiles(grid, til)[41] != 0:
		_fail("a block matching 2 of 4 must decode to 0")
	if not _failed:
		print("  PASS: decode_megatiles")

func _pure_floor(c: Dictionary) -> bool:
	return String(c.get("nw", &"")) == "" and String(c.get("ne", &"")) == "" and not bool(c.get("column", false)) and not c.has("post")

func _test_table_shape() -> void:
	var kinds_w := ["", "wall", "arch", "door", "wall_tall", "fence"]
	var kinds_f := ["stone", "blood", "dirt", "void", "stairs_down", "stairs_up"]
	for id in RemakeCathedralTiles.CELL:
		var quads: Array = RemakeCathedralTiles.CELL[id]
		if quads.size() != 4:
			_fail("row %d has %d quadrants" % [id, quads.size()])
			continue
		for qd in quads:
			var q: Dictionary = qd
			if not (String(q["nw"]) in kinds_w and String(q["ne"]) in kinds_w and String(q["floor"]) in kinds_f and q["column"] is bool):
				_fail("row %d has a bad quadrant %s" % [id, q])
	# Edge semantics: a V-wall is the x-min edge (nw) of its first and third quadrant; an H-wall the y-min edge.
	var vw: Array = RemakeCathedralTiles.CELL[1]
	var hw: Array = RemakeCathedralTiles.CELL[2]
	if vw[0]["nw"] != &"wall" or vw[2]["nw"] != &"wall" or vw[0]["ne"] != &"" or vw[1]["nw"] != &"":
		_fail("VWall must carry nw walls on q0 and q2 only")
	if hw[0]["ne"] != &"wall" or hw[1]["ne"] != &"wall" or hw[0]["nw"] != &"" or hw[2]["ne"] != &"":
		_fail("HWall must carry ne walls on q0 and q1 only")
	if RemakeCathedralTiles.CELL[88][1]["ne"] != &"wall_tall" or RemakeCathedralTiles.CELL[91][0]["ne"] != &"wall_tall":
		_fail("the Butcher 4-row pieces (180, 185) must give wall_tall")
	if not _failed:
		print("  PASS: table shape and edge semantics")

func id_count_void(mega: PackedInt32Array) -> int:
	return mega.count(22)

func _test_fixtures() -> void:
	var ok := true
	for name in FIXTURES:
		var mega := RemakeCathedralReader.fixture_megatiles(name)
		if mega.size() != 1600:
			_fail("fixture %s unreadable (%d)" % [name, mega.size()])
			continue
		var cells := RemakeCathedralReader.cell_structure(mega)
		if cells.size() != 112 * 112:
			_fail("cell_structure size %d" % cells.size())
		var walkable := 0
		var solid := 0
		for j in 40:
			for i in 40:
				var id := mega[j * 40 + i]
				if id == 0:
					continue
				if not RemakeCathedralTiles.has_row(id):
					_fail("fixture %s: megatile %d has no CELL row" % [name, id])
					ok = false
					continue
				# Walkability cross-check: a wall megatile (Tile enum) never reads as four pure-floor cells.
				var pure := true
				for q in 4:
					var c: Dictionary = cells[(16 + 2 * j + (q >> 1)) * 112 + 16 + 2 * i + (q & 1)]
					pure = pure and _pure_floor(c)
				if id in RemakeCathedralTiles.WALL_IDS and pure:
					_fail("fixture %s: wall megatile %d at (%d, %d) is pure floor" % [name, id, i, j])
					ok = false
				# Void is solid (the Dirt fill), any other floor kind is walkable.
				for q in 4:
					var c2: Dictionary = cells[(16 + 2 * j + (q >> 1)) * 112 + 16 + 2 * i + (q & 1)]
					if c2["floor"] == &"void":
						solid += 1
					else:
						walkable += 1
		if walkable == 0 or solid == 0:
			_fail("fixture %s: %d walkable and %d void cells" % [name, walkable, solid])
		if id_count_void(mega) == 0:
			_fail("fixture %s has no Dirt fill megatile" % name)
	var outside: Dictionary = RemakeCathedralReader.cell_structure(RemakeCathedralReader.fixture_megatiles("1-2588"))[0]
	if outside != {"floor": &"void"}:
		_fail("a cell outside the 80x80 block must be void")
	if ok and not _failed:
		print("  PASS: six fixtures (every id has a row, wall megatiles are never pure floor)")

# R-9 (2026-12-07): stair and door rows from engine truth, pinned two ways.
# Stairs: CAPTURE_DIAG's eng_open_q on a real L1 (scratch diag_structures.json: all 12 ids occur,
# q = engine quadrant open/solid) x the l1.til piece identity (stair pieces 105..125 down / 126..142
# up get the family stairs floor only on engine-open quadrants; plain floor pieces 1/3/6 stay stone -
# rows 61/62 are the in-table precedent; piece 4 is a wall piece). Engine-solid quadrants block.
# Doors: the l1.til door pieces - L (43/50/213, opened 392/407) always sit at q2 (nw edge, VWall run),
# R (45/55, opened 394) always at q1 (ne edge, HWall run); the live engine door objects confirmed it
# (diag door_cells: 8x mega 175 type-1 on q2 cells, 4x mega 176 type-2 on q1 cells). Rows 175-190 are
# the opened/mixed states of the closed rows (SetDoorStateOpen/DoorSet piece rewrites): 175/176/177/
# 178/179/184/186 = open(25/26/28/30/31/42/103), 180/181/182/183/185/187/188 = open(34/39/40/41/43/
# 164/165), 189/190 = mixed double-door states. Rows
# 193/194/197/198 carry no door piece (417/420 are dSpecial arch pieces, 428-435 have no door
# creation path) and must carry no door edge.
const STAIR_ROWS := {
	57: {"floors": [&"stone", &"stone", &"stone", &"stone"], "blocks": [true, true, true, true]},
	58: {"floors": [&"stone", &"stairs_down", &"stone", &"stairs_down"], "blocks": [true, false, true, false]},
	59: {"floors": [&"stone", &"stairs_down", &"stairs_down", &"stairs_down"], "blocks": [true, false, false, false]},
	60: {"floors": [&"stone", &"stairs_down", &"stairs_down", &"stairs_down"], "blocks": [true, false, false, false]},
	61: {"floors": [&"stairs_down", &"stairs_down", &"stone", &"stone"], "blocks": [false, false, false, false]},
	62: {"floors": [&"stairs_down", &"stone", &"stairs_down", &"stairs_down"], "blocks": [false, false, false, false]},
	63: {"floors": [&"stone", &"stone", &"stone", &"stairs_up"], "blocks": [true, true, false, false]},
	64: {"floors": [&"stairs_up", &"stairs_up", &"stairs_up", &"stairs_up"], "blocks": [false, false, false, false]},
	65: {"floors": [&"stone", &"stone", &"stairs_up", &"stairs_up"], "blocks": [true, true, false, false]},
	66: {"floors": [&"stone", &"stone", &"stone", &"stone"], "blocks": [true, true, true, true]},
	67: {"floors": [&"stairs_up", &"stairs_up", &"stone", &"stone"], "blocks": [false, false, false, false]},
	68: {"floors": [&"stairs_up", &"stone", &"stone", &"stone"], "blocks": [false, false, false, false]},
}

# row -> door edges as [quadrant, edge] pairs. A single-door row's partner quadrant q0 carries the
# wall on the same edge name; a double-door row's q0 (pieces 49/395/410/411) carries both walls.
const DOOR_ROWS := {
	25: [[2, "nw"]], 26: [[1, "ne"]], 28: [[1, "ne"], [2, "nw"]], 30: [[2, "nw"]],
	31: [[1, "ne"]], 34: [[2, "nw"]], 39: [[1, "ne"]], 40: [[2, "nw"]], 41: [[2, "nw"]],
	42: [[1, "ne"]], 43: [[1, "ne"]], 103: [[2, "nw"]], 164: [[2, "nw"]], 165: [[1, "ne"]],
	175: [[2, "nw"]], 176: [[1, "ne"]], 177: [[1, "ne"], [2, "nw"]], 178: [[2, "nw"]],
	179: [[1, "ne"]], 180: [[2, "nw"]], 181: [[1, "ne"]], 182: [[2, "nw"]], 183: [[2, "nw"]],
	184: [[1, "ne"]], 185: [[1, "ne"]], 186: [[2, "nw"]], 187: [[2, "nw"]], 188: [[1, "ne"]],
	189: [[1, "ne"], [2, "nw"]], 190: [[1, "ne"], [2, "nw"]],
}

func _test_stair_door_rows() -> void:
	# Exact per-row quadrant floors and Builder.blocks flags against the engine solidity.
	for id in STAIR_ROWS:
		var want: Dictionary = STAIR_ROWS[id]
		var quads: Array = RemakeCathedralTiles.CELL[id]
		for q in 4:
			var c: Dictionary = quads[q]
			var f := String(c["floor"])
			if f != String(want["floors"][q]):
				_fail("stair row %d q%d floor is %s, want %s" % [id, q, f, String(want["floors"][q])])
			var b: bool = RemakeCathedralLevelBuilder.blocks(c)
			if b != bool(want["blocks"][q]):
				_fail("stair row %d q%d blocks=%s, want %s (engine solidity)" % [id, q, str(b), str(want["blocks"][q])])
	# Family rule: the down miniset (57-62) never carries stairs_up and the up miniset (63-68)
	# never stairs_down. Rows 57/66 are all-solid filler rows of their minisets, so a family may
	# contain rows without any stairs floor.
	for id in range(57, 63):
		for qd in RemakeCathedralTiles.CELL[id]:
			if String(qd["floor"]) == "stairs_up":
				_fail("down-family row %d carries stairs_up" % id)
	for id in range(63, 69):
		for qd in RemakeCathedralTiles.CELL[id]:
			if String(qd["floor"]) == "stairs_down":
				_fail("up-family row %d carries stairs_down" % id)
	# Door rows: the door edge exists exactly on the til door-piece quadrant, the partner quadrant
	# q0 carries its wall(s), and no other row of the table carries a door edge.
	for id in DOOR_ROWS:
		var want: Array = DOOR_ROWS[id]
		var quads: Array = RemakeCathedralTiles.CELL[id]
		for i in 4:
			for e in ["nw", "ne"]:
				var should := false
				for w in want:
					if int(w[0]) == i and String(w[1]) == e:
						should = true
				var has := String(quads[i][e]) == "door"
				if has != should:
					_fail("door row %d q%d %s is %s, want door=%s" % [id, i, e, String(quads[i][e]), str(should)])
		var q0: Dictionary = quads[0]
		if want.size() == 2:
			if String(q0["nw"]) != "wall" or String(q0["ne"]) != "wall":
				_fail("double-door row %d: partner q0 must carry both walls" % id)
		else:
			var pe := String(want[0][1])
			if String(q0[pe]) != "wall":
				_fail("door row %d: partner q0 %s is %s, want wall" % [id, pe, String(q0[pe])])
	for id in RemakeCathedralTiles.CELL:
		var has_door := false
		for qd in RemakeCathedralTiles.CELL[id]:
			if String(qd["nw"]) == "door" or String(qd["ne"]) == "door":
				has_door = true
		if has_door and not DOOR_ROWS.has(id):
			_fail("row %d carries a door edge but l1.til has no door piece for it" % id)
	if not _failed:
		print("  PASS: stair rows 57-68 and door rows match engine truth (CAPTURE_DIAG + l1.til)")

# What the engine's own pieces draw, read off all 206 megatiles of l1.til on 2026-12-23 (owner: walls overhang at the
# corners, a low wall stands where the original has barred arches). Two letters a quadrant, its nw and its ne edge:
# W wall, A open arch, F barred arch, D door, "P." a corner's pier, "X." solid by what stands or lies on it.
const ROWS := {
	1: "W. .. W. ..", 2: ".W .W .. ..", 3: "P. .. .. ..", 4: "WW .W W. ..", 5: "AA .A A. ..", 6: "W. .. W. ..", 7: ".W .W .. ..",
	8: "A. .. A. ..", 9: ".A .A .. ..", 10: "WA .A W. ..", 11: "A. .. A. ..", 12: ".A .A .. ..", 13: ".. .. .. ..", 14: "AW .W A. ..",
	16: "P. .. .. ..", 17: "P. .. .. ..", 18: "W. .. W. ..", 19: ".W .W .. ..", 20: "P. .. .. ..", 21: "WW .W W. ..", 22: ".. .. .. ..",
	23: "W. .. W. ..", 24: ".W .W .. ..", 25: "W. .. D. ..", 26: ".W .D .. ..", 27: "WF .F W. ..", 28: "WW .D D. ..", 29: "FF .F F. ..",
	30: "W. .. D. ..", 31: ".W .D .. ..", 32: "F. .. F. ..", 33: ".F .F .. ..", 34: "WF .F D. ..", 35: "F. .. F. ..", 36: ".F .F .. ..",
	37: "FW .W F. ..", 38: "FA .A F. ..", 39: "FW .D F. ..", 40: "WA .A D. ..", 41: "WW .W D. ..", 42: "AW .D A. ..", 43: "WW .D W. ..",
	44: "AF .F A. ..", 119: "X. .W .. ..", 120: ".W .. .. ..", 126: "W. .. .. ..", 127: ".. X. W. ..",   # walls broken down
	71: "X. X. X. X.", 72: "X. X. X. X.", 131: "X. .. X. ..",   # the Skeleton King's tomb (two of them), a closed sarcophagus
	193: "A. .. A. ..", 194: ".A .A .. ..", 206: ".A .A .. ..",   # a secret door ajar, a breach: ways through
}
# Rows that are drawn like another one though drlg_l1.cpp's BaseTypes says otherwise or nothing.
const LIKE := {103: 25, 164: 41, 165: 43, 197: 193, 198: 194, 199: 18, 200: 19, 201: 20, 202: 21, 203: 22, 204: 23, 205: 24, 195: 22, 196: 22}

func _codes(id: int) -> String:
	var letters := {"wall": "W", "wall_tall": "W", "arch": "A", "fence": "F", "door": "D", "": "."}
	var out: Array[String] = []
	for c: Dictionary in RemakeCathedralTiles.CELL[id]:
		out.append("P." if c.has("post") else ("X." if c.has("object") else letters[String(c["nw"])] + letters[String(c["ne"])]))
	return " ".join(out)

func _test_rows_like_the_engine() -> void:
	var src := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../DevilutionX/Source/levels/drlg_l1.cpp").simplify_path())
	var number := {"0": 0}
	for m in RegEx.create_from_string("(?m)^\\s*(\\w+)\\s*=\\s*(\\d+),").search_all(src.get_slice("enum Tile", 1).get_slice("};", 0)):
		number[m.get_string(1)] = int(m.get_string(2))
	var base: Array = []
	for w in src.get_slice("BaseTypes[207] = {", 1).get_slice("}", 0).split(",", false):
		if w.strip_edges() != "":
			base.append(int(number.get(w.strip_edges(), -1)))
	if base.size() != 207 or base.has(-1) or base[86] != 16:
		_fail("BaseTypes not read: %d entries" % base.size())
		return
	var checked := 0
	for id: int in RemakeCathedralTiles.CELL:
		var row: int = LIKE.get(id, id if ROWS.has(id) else base[id])
		if not ROWS.has(row):
			continue   # a pillar, the stairs, plain floors
		checked += 1
		if _codes(id) != ROWS[row]:
			_fail("row %d is \"%s\", the engine draws \"%s\"" % [id, _codes(id), ROWS[row]])
	if checked < 150:
		_fail("only %d rows checked" % checked)
	if not _failed:
		print("  PASS: %d rows carry the walls, arches, bars and corner piers the engine draws" % checked)

func _initialize() -> void:
	_test_rows_like_the_engine()
	_test_til_and_dun()
	_test_decode()
	_test_table_shape()
	_test_fixtures()
	_test_stair_door_rows()
	if _failed:
		quit(1)
		return
	print("test_remake_cathedral_reader: OK")
	quit(0)
