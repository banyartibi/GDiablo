class_name RemakeCathedralSetPieces
extends RefCounted

# Remake Cathedral set pieces (plan 2026-12-06-remake-cathedral, Tasks 14-15): the hand-authored quest rooms, found
# in the live megatile grid and dressed with static props on top of the generic level. The engine's own objects
# (the Butcher room's torture bodies, the tomb's skull piles, crucifix, lever and doors) are drawn by the layer's
# update_objects; this only ADDS dressing. Nothing from the .dun files is stored (Rule #12): the view reads them
# through get_asset_bytes and RemakeCathedralReader.parse_dun.
#
#   Butcher's room: levels\l1data\rnd6.dun, level 2.   Skeleton King's tomb: levels\l1data\skngdo.dun, level 3.
#
# Everything is placed on open floor cells inside the set piece's rectangle (cells 16 + 2i, 16 + 2j, 2 x the .dun
# size), or on the room faces of its walls. `cells` is the 112 x 112 structure grid (RemakeCathedralReader.cell_structure);
# when it is empty every cell of the rectangle counts as open floor.

const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Props = preload("res://scripts/remake/dungeon/cathedral_props.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")

const GRID := 112
const MEGA := 40
const ORIGIN := 16

const BUTCHER := {"kind": &"butcher", "level": 2, "quest": 6, "path": "levels\\l1data\\rnd6.dun"}
const TOMB := {"kind": &"tomb", "level": 3, "quest": 12, "path": "levels\\l1data\\skngdo.dun"}
# Catacombs quest rooms (spec 2026-12-13-remake-catacombs-design.md; QuestsData in quests.cpp, LoadQuestSetPieces in
# drlg_l2.cpp): Valor (Q_BLOOD 9, level 5), the Chamber of Bone stairs (Q_SCHAMB 14, level 6), Halls of the Blind
# (Q_BLIND 8, level 7). Their structure comes from the pieces like any room; these entries only add dressing.
# Valor is laid shut ("shut") and changed to "path" stone by stone (quests.cpp DrawBlood(), OperatePedestal()): see two_states().
const VALOR := {"kind": &"valor", "level": 5, "quest": 9, "path": "levels\\l2data\\blood1.dun", "shut": "levels\\l2data\\blood2.dun"}
const BONE_STAIRS := {"kind": &"bone_stairs", "level": 6, "quest": 14, "path": "levels\\l2data\\bonestr2.dun"}
const BLIND := {"kind": &"blind", "level": 7, "quest": 8, "path": "levels\\l2data\\blind1.dun"}
# Hell (spec 2026-12-13-remake-hell-design.md): the room on level 15 where Lazarus' red portal opens
# (drlg_l4.cpp pSetPiece l4data\vile1.dun, Q_BETRAYER 15) and Diablo's chamber on level 16 (diab1.dun, Q_DIABLO 5).
const LAZARUS_ROOM := {"kind": &"lazarus_room", "level": 15, "quest": 15, "path": "levels\\l4data\\vile1.dun"}
const DIABLO_ROOM := {"kind": &"diablo_room", "level": 16, "quest": 5, "path": "levels\\l4data\\diab1.dun"}
# Caves: the Anvil of Fury's island in the lava (drlg_l3.cpp, l3data\anvil.dun, Q_ANVIL 10, level 10)
const ANVIL := {"kind": &"anvil", "level": 10, "quest": 10, "path": "levels\\l3data\\anvil.dun"}
const PIECES: Array[Dictionary] = [BUTCHER, TOMB, VALOR, BONE_STAIRS, BLIND, ANVIL, LAZARUS_ROOM, DIABLO_ROOM]

# What each Catacombs quest room is dressed with: kind -> {prop kind: count}. "wall_*" kinds go on wall-side cells,
# banners on the room faces of walls, the rest spread over the open floor.
const RECIPES := {
	# Arkaine's vault: banners on the walls, candles round the engine's three pedestals, old blood on the floor
	&"valor": {"wall_banner": 4, "candle_stand": 4, "blood_pool": 5, "wall_skull_pile": 1},
	# the stairs down to the Chamber of Bone: bones everywhere, skull piles at the walls, a few candles
	&"bone_stairs": {"wall_skull_pile": 4, "bones": 6, "candle_stand": 2, "blood_pool": 2},
	# Halls of the Blind: candles in the dark halls, skulls and bones along the walls, a little blood
	&"blind": {"candle_stand": 6, "wall_skull_pile": 3, "bones": 4, "blood_pool": 3, "wall_banner": 2},
	# the Anvil of Fury: a forge-hall of the dead on its lava island: candles, bones, skulls
	&"anvil": {"candle_stand": 4, "wall_skull_pile": 3, "bones": 5, "blood_pool": 2},
	# Hell: a glowing pentagram on the floor, candles round it, blood and skulls (the original's ritual chambers)
	&"lazarus_room": {"pentagram": 1, "candle_stand": 5, "blood_pool": 4, "wall_skull_pile": 2},
	# the room with the first lever on Diablo's level: until 0.5.0 (plan item 153) it had a pentagram too, which the player took
	# for the way on
	&"diablo_room": {"candle_stand": 8, "blood_pool": 6, "wall_skull_pile": 4, "bones": 4},
}
# What the player looks for there, in cells of the room (the .dun's own objects): nothing of ours within FREE of it.
const CLEAR := {&"diablo_room": Vector2i(5, 5)}
const FREE := 2.0

# Rule #3: the engine pieces that are 4-row walls (l1.til megatiles 88, 91, 92).
const TALL_PIECES: Array[int] = [180, 185, 186, 187, 188]

const BUTCHER_SIZE_CELLS := Vector2i(12, 12)
const TOMB_SIZE_CELLS := Vector2i(14, 14)

const FLOOR_MARGIN := 0.12        # nothing on a cell's edge
const BANNER_SPACING := 3

# ---------------------------------------------------------------------------------------------------------
# Locating

# {"origin": Vector2i, "share": float}: the top-left megatile where most of the .dun's non-zero entries equal the
# level's megatiles (ties: the first, scanning rows then columns). share is matches / non-zero entries; origin
# is (-1, -1) when the pattern is empty or does not fit.
static func best_match(megatiles: PackedInt32Array, piece: Dictionary) -> Dictionary:
	var best := {"origin": Vector2i(-1, -1), "share": 0.0, "second": 0.0}
	var size: Vector2i = piece.get("size", Vector2i.ZERO)
	var tiles: PackedInt32Array = piece.get("tiles", PackedInt32Array())
	if megatiles.size() < MEGA * MEGA or size.x <= 0 or size.y <= 0 or size.x > MEGA or size.y > MEGA or tiles.size() < size.x * size.y:
		return best
	var other: PackedInt32Array = piece.get("other", tiles)
	var count := 0
	for k in tiles.size():
		if tiles[k] != 0 or other[k] != 0:
			count += 1
	if count == 0:
		return best
	var best_hits := -1
	var second_hits := -1
	for oj in MEGA - size.y + 1:
		for oi in MEGA - size.x + 1:
			var hits := 0
			for j in size.y:
				for i in size.x:
					var want := tiles[j * size.x + i]
					var or_this := other[j * size.x + i]
					if want == 0 and or_this == 0:
						continue
					var t := megatiles[(oj + j) * MEGA + oi + i]
					if t == want or t == or_this or want == 0 or or_this == 0:   # 0 leaves what was there
						hits += 1
			if hits > best_hits:
				second_hits = maxi(second_hits, best_hits)
				best_hits = hits
				best = {"origin": Vector2i(oi, oj), "share": float(hits) / float(count)}
			elif hits > second_hits:
				second_hits = hits
	best["second"] = float(maxi(second_hits, 0)) / float(count)
	return best

# A room the engine changes from one .dun to another of the same size, cell block by cell block: best_match() takes either's megatile, and
# "part" (Rect2i, megatiles) is what lies below the last row that differs, so what is put there stays when the rest changes.
static func two_states(open: Dictionary, shut: Dictionary) -> Dictionary:
	var size: Vector2i = open.get("size", Vector2i.ZERO)
	if size == Vector2i.ZERO or shut.get("size", Vector2i.ZERO) != size:
		return open
	var a: PackedInt32Array = open["tiles"]
	var b: PackedInt32Array = shut["tiles"]
	var first := 0
	for k in a.size():
		if a[k] != b[k]:
			first = k / size.x + 1
	return open.merged({"other": b, "part": Rect2i(0, first, size.x, size.y - first)})

const AMBIGUITY := 0.05

# The origin of a best_match result: an exact match (share 1), or one of at least min_share whose runner-up (another origin)
# scores more than AMBIGUITY below it; (-1, -1) otherwise. One scan serves both.
static func resolve(m: Dictionary, min_share: float) -> Vector2i:
	var share: float = m["share"]
	if share >= 1.0:
		return m["origin"]
	if share >= min_share and share - float(m.get("second", 0.0)) > AMBIGUITY:
		return m["origin"]
	return Vector2i(-1, -1)

# Top-left megatile of an exact match of the .dun's non-zero entries; (-1, -1) if there is none.
static func locate(megatiles: PackedInt32Array, piece: Dictionary) -> Vector2i:
	var m := best_match(megatiles, piece)
	if float(m["share"]) >= 1.0:
		return m["origin"]
	return Vector2i(-1, -1)

# Fallback for when the engine has rewritten a few tiles after generation: the best match when at least min_share of
# the entries agree and no other origin comes within AMBIGUITY of it.
static func locate_fuzzy(megatiles: PackedInt32Array, piece: Dictionary, min_share: float) -> Vector2i:
	return resolve(best_match(megatiles, piece), min_share)

# True when the quest with this id is in the list (get_quests_info dictionaries) and generated: state above 0
# (not "not available") and not finished.
static func quest_active(quests: Array, quest_id: int) -> bool:
	for q in quests:
		var d: Dictionary = q
		if int(d.get("id", -1)) == quest_id:
			return int(d.get("state", 0)) > 0 and not bool(d.get("is_finished", false))
	return false

# The set pieces worth looking for on a level: its pieces whose quest is active. quests == null means the quest list
# is unavailable: every piece of the level.
static func pieces_for(level: int, quests: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sp in PIECES:
		if int(sp["level"]) != level:
			continue
		if quests == null or quest_active(quests as Array, int(sp["quest"])):
			out.append(sp)
	return out

# First cell (x, y) of a megatile.
static func cell_origin(mega: Vector2i) -> Vector2i:
	return Vector2i(ORIGIN + 2 * mega.x, ORIGIN + 2 * mega.y)

# Cells (Vector2i -> true) whose piece is one of the 4-row Butcher wall pieces, from the live 112 x 112 piece grid.
static func tall_cells(piece_grid: PackedInt32Array) -> Dictionary:
	var out := {}
	if piece_grid.size() < GRID * GRID:
		return out
	for y in GRID:
		for x in GRID:
			if piece_grid[y * GRID + x] in TALL_PIECES:
				out[Vector2i(x, y)] = true
	return out

# ---------------------------------------------------------------------------------------------------------
# Analysis

static func _cell(cells: Array, x: int, y: int) -> Dictionary:
	if x < 0 or y < 0 or x >= GRID or y >= GRID or cells.size() < GRID * GRID:
		return {"floor": &"void"}
	var c: Dictionary = cells[y * GRID + x]
	return c

static func _is_open(cells: Array, x: int, y: int) -> bool:
	var c := _cell(cells, x, y)
	var f: StringName = c.get("floor", &"void")
	return f != &"void" and f != &"dirt" and f != &"stairs_down" and f != &"stairs_up" and not Builder.blocks(c)

# A cell that is plain floor: open, no column, no door, arch or fence on its own edges.
static func _is_plain(cells: Array, x: int, y: int) -> bool:
	if not _is_open(cells, x, y):
		return false
	var c := _cell(cells, x, y)
	for key in ["nw", "ne"]:
		var w: StringName = c.get(key, &"")
		if w != &"":
			return false
	return true

# Both .dun files start with a row and a column of plain floor megatiles that belong to the level round the room, and
# end with a wall row and column whose far cells face outside: the dressing rectangle leaves out the first 2 cells and
# the last cell of each axis (the walls themselves stay in, for their gore and banners).
const MARGIN_START := 2
const MARGIN_END := 1

static func _rect(origin: Vector2i, size: Vector2i) -> Rect2i:
	return Rect2i(origin + Vector2i(MARGIN_START, MARGIN_START), size - Vector2i(MARGIN_START + MARGIN_END, MARGIN_START + MARGIN_END))

# A cell with nothing on it that is not floor: the Cathedral's "Dirt" fill (megatile 22), void in the structure table.
# The Skeleton King's chamber is made of it: the engine draws a floor there, the structure grid has none.
static func _is_chamber(cells: Array, x: int, y: int) -> bool:
	var c := _cell(cells, x, y)
	var f: StringName = c.get("floor", &"void")
	if f != &"void" and f != &"dirt":
		return false
	return c.get("nw", &"") == &"" and c.get("ne", &"") == &"" and not bool(c.get("column", false))

# The room: the cells of the rectangle reached from the cell nearest its middle by 4-neighbour steps over cells that are
# plain floor (or, with void_room, over chamber fill), in breadth-first order. Doors, arches and walls stop it, so a room
# does not spill into the corridors round it, and the rectangle bounds any leak. With no structure grid every cell of the
# rectangle is the room.
static func room_cells(rect: Rect2i, cells: Array, void_room: bool = false) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if cells.size() < GRID * GRID:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				out.append(Vector2i(x, y))
		return out
	var mid := Vector2(rect.position) + Vector2(rect.size) * 0.5
	var start := Vector2i(-1, -1)
	var best := 1e9
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var ok := _is_chamber(cells, x, y) if void_room else _is_plain(cells, x, y)
			var d := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(mid)
			if ok and d < best:
				best = d
				start = Vector2i(x, y)
	if start.x < 0:
		return out
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		out.append(c)
		for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + step
			if seen.has(n) or not rect.has_point(n):
				continue
			var ok2 := _is_chamber(cells, n.x, n.y) if void_room else _is_plain(cells, n.x, n.y)
			if ok2:
				seen[n] = true
				queue.append(n)
	return out

# Wall faces inside the rectangle that look into one of `room` (Vector2i -> true): {"cell": wall cell, "axis": &"ne"
# (a wall along x, at the cell's z-min edge) or &"nw" (along z, at the x-min edge), "side": +1 when the room cell is
# on the plus side of the wall, -1 on the minus side, "tall": the wall is 4 rows}.
static func wall_faces(rect: Rect2i, cells: Array, room: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if cells.size() < GRID * GRID:
		return out
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := _cell(cells, x, y)
			for key in [&"ne", &"nw"]:
				var w: StringName = c.get(key, &"")
				if w != &"wall" and w != &"wall_tall":
					continue
				var dx := 1 if key == &"nw" else 0
				var dy := 1 if key == &"ne" else 0
				for side in [1, -1]:
					var n := Vector2i(x + dx * side, y + dy * side)
					if room.has(n):
						out.append({"cell": Vector2i(x, y), "axis": key, "side": side, "tall": w == &"wall_tall"})
	return out

static func _set_of(a: Array[Vector2i]) -> Dictionary:
	var d := {}
	for c in a:
		d[c] = true
	return d

static func _shuffled(a: Array, rng: RandomNumberGenerator) -> Array:
	var b := a.duplicate()
	for i in range(b.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Variant = b[i]
		b[i] = b[j]
		b[j] = t
	return b

static func _node(parent: Node3D, node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	parent.add_child(n)
	return n

# Final review I-2 / RC-3: the engine has no solid cell inside these rooms, so big solid-looking dressing
# (the butcher's block, the royal sarcophagus and its candles) cannot stand where the hero cannot
# walk (Rule #8). Since RC-3 (owner's choice, 2026-12-13) it stands against the walls instead, where the hero only
# brushes it when he hugs a wall, and is back on the depth layer so it cuts 2D monsters behind it correctly. This
# visual layer, which the depth camera does not render, stays for anything that must never cut a sprite.
const NO_DEPTH_LAYER := 19
# RC-3: how far (world units, toward the wall) the wall-standing dressing sits off its cell's centre.
# The twelve bodies of the original's room are engine objects (AddTortures() in objects.cpp: from the room's marker, piece 366, at cell
# (3, 3) of it). The dressing hangs none of its own and keeps out of their cells.
const BUTCHER_BODIES: Array[Vector2i] = [Vector2i(3, 4), Vector2i(5, 2), Vector2i(3, 6), Vector2i(7, 2), Vector2i(3, 8), Vector2i(4, 6), Vector2i(7, 8), Vector2i(5, 3),
	Vector2i(6, 5), Vector2i(5, 7), Vector2i(5, 4), Vector2i(7, 5)]
const BLOCK_WALL_PUSH := 0.15
const SARCOPHAGUS_WALL_PUSH := -0.1   # 1.4 wide: a hair away from the wall so its plinth does not sink in

static func _off_depth(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).layers = 1 << (NO_DEPTH_LAYER - 1)
	for c in n.get_children():
		_off_depth(c)

static func _place(parent: Node3D, kind: StringName, seed: int, cell: Vector2i, yaw: float, jitter: RandomNumberGenerator = null) -> Node3D:
	var p := Props.build(kind, seed)
	var ox := 0.0
	var oz := 0.0
	if jitter != null:
		ox = jitter.randf_range(-0.12, 0.12)
		oz = jitter.randf_range(-0.12, 0.12)
	p.position = Vector3(float(cell.x) + 0.5 + ox, 0.0, float(cell.y) + 0.5 + oz)
	p.rotation.y = yaw
	parent.add_child(p)
	return p

# Up to n cells from the shuffled list, no two within `spacing` (Chebyshev) of each other or of `avoid`.
# Up to n cells of `shuffled` that are not taken, `spacing` cells from each other.
static func _free_spread(shuffled: Array, n: int, spacing: int, taken: Array[Vector2i]) -> Array[Vector2i]:
	return _pick_spread(shuffled.filter(func(c: Vector2i) -> bool: return not taken.has(c)), n, spacing, [] as Array[Vector2i])

static func _pick_spread(shuffled: Array, n: int, spacing: int, avoid: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for v in shuffled:
		if out.size() >= n:
			break
		var c: Vector2i = v
		var ok := true
		for o in out + avoid:
			if maxi(absi(o.x - c.x), absi(o.y - c.y)) < spacing:
				ok = false
				break
		if ok:
			out.append(c)
	return out

# The room cells right inside a wall face: Vector2i -> the unit step from that cell to its wall (the first face
# found wins). `open` is the room's cell set.
static func _wall_side_cells(faces: Array, open: Dictionary) -> Dictionary:
	var out := {}
	for f: Dictionary in faces:
		var cell: Vector2i = f["cell"]
		var side: int = f["side"]
		var step := Vector2i(0, side) if f["axis"] == &"ne" else Vector2i(side, 0)
		var at := cell + step
		if open.has(at) and not out.has(at):
			out[at] = -step
	return out

# Yaw that lays a prop's long x axis along the wall at `to_wall` (the unit step from the cell to the wall).
static func _along_wall_yaw(to_wall: Vector2i) -> float:
	return 0.0 if to_wall.x == 0 else PI * 0.5

# ---------------------------------------------------------------------------------------------------------
# The Butcher's room

# A butcher's block, skull piles and bones in the corners. The blood is the stone's own (cathedral_blood.gd). Children go under a new
# "ButcherRoom" node of `root`; positions are world cells.
static func dress_butcher(root: Node3D, origin_cell: Vector2i, seed: int, size_cells: Vector2i = BUTCHER_SIZE_CELLS, cells: Array = []) -> void:
	var room := _node(root, "ButcherRoom")
	var rect := _rect(origin_cell, size_cells)
	var rng := Kit.seeded_rng(seed, origin_cell.x * 131 + origin_cell.y, 1401)
	var open := room_cells(rect, cells)
	if open.is_empty():
		return
	var shuffled := _shuffled(open, rng)
	var faces := wall_faces(rect, cells, _set_of(open))
	var wall_side := _wall_side_cells(faces, _set_of(open))
	var by_wall_all: Array = _shuffled(wall_side.keys(), rng)
	var bodies: Array[Vector2i] = []
	for b in BUTCHER_BODIES:
		bodies.append(origin_cell + b)
	# the butcher's block first: it needs three free wall-side cells in a row
	var block_cells := _butcher_block(room, wall_side, seed, rng, bodies)
	# skull piles and bones at the walls
	var props_node := _node(room, "Remains")
	var by_wall: Array = by_wall_all.filter(func(c: Vector2i) -> bool: return not bodies.has(c))
	var piles := _free_spread(by_wall, 3, 3, bodies + block_cells)
	for i in piles.size():
		_place(props_node, &"skull_pile", seed + 313 * i, piles[i], rng.randf() * TAU, rng)
	var bones := _free_spread(shuffled, 4, 2, bodies + piles + block_cells)
	for i in bones.size():
		_place(props_node, &"bones", seed + 719 * i, bones[i], rng.randf() * TAU, rng)

# A butcher's block: a heavy oak table with a cleaver stuck in it and a pool of blood on top, against a wall (RC-3): on
# a wall-side cell whose two neighbours along the wall are room too (it is wider than a cell), long side to the wall.
# Returns the cells it covers (empty when no wall has room for it).
static func _butcher_block(parent: Node3D, wall_side: Dictionary, seed: int, rng: RandomNumberGenerator, taken: Array[Vector2i]) -> Array[Vector2i]:
	var spot := Vector2i(-1, -1)
	var to_wall := Vector2i.ZERO
	for v in _shuffled(wall_side.keys(), rng):
		var c: Vector2i = v
		var tw: Vector2i = wall_side[c]
		var along := Vector2i(tw.y, tw.x)
		var ok := true
		for o in [c, c + along, c - along]:
			if not wall_side.has(o) or taken.has(o):
				ok = false
		if ok:
			spot = c
			to_wall = tw
			break
	if spot.x < 0:
		return [] as Array[Vector2i]
	var node := Node3D.new()
	node.name = "ButcherBlock"
	node.position = Vector3(float(spot.x) + 0.5, 0.0, float(spot.y) + 0.5) + Vector3(float(to_wall.x), 0.0, float(to_wall.y)) * BLOCK_WALL_PUSH
	node.rotation.y = _along_wall_yaw(to_wall) + rng.randf_range(-0.08, 0.08)
	parent.add_child(node)
	var wood := Kit.new_st()
	Props._obox(wood, Vector3(0, 0.78, 0), Vector3(1.0, 0.14, 0.62), Basis())
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var fx: float = sx
			var fz: float = sz
			Props._obox(wood, Vector3(fx * 0.42, 0.36, fz * 0.24), Vector3(0.1, 0.71, 0.1), Basis())
	Props._obox(wood, Vector3(0, 0.2, 0), Vector3(0.84, 0.05, 0.1), Basis())
	Kit.add_part(node, "Wood", wood, Props._flat_material("setpiece_block_oak", Props.BARREL_OAK, 0.85))
	var iron := Kit.new_st()
	Props._obox(iron, Vector3(0.18, 0.99, 0.05), Vector3(0.3, 0.2, 0.025), Basis(Vector3.BACK, 0.25))
	Props._obox(iron, Vector3(0.36, 1.07, 0.05), Vector3(0.14, 0.03, 0.03), Basis(Vector3.BACK, 0.25))
	Kit.add_part(node, "Cleaver", iron, Kit.metal_material(Props.RUSTED_IRON, Props.IRON_RUST))
	var blood := Kit.new_st()
	var shape := Props._outline(rng, 4)
	Props._splat(blood, Vector3(-0.1, 0.0, 0.0), 0.26, shape, 0.862)
	Kit.add_part(node, "BlockBlood", blood, Props._blood_material(true))
	var floor_blood := Kit.new_st()
	Props._splat(floor_blood, Vector3(0.1, 0.0, 0.0), 0.34, Props._outline(rng, 3), 0.004)
	Kit.add_part(node, "BlockFloorBlood", floor_blood, Props._blood_material(false))
	var along_wall := Vector2i(to_wall.y, to_wall.x)
	return [spot, spot + along_wall, spot - along_wall] as Array[Vector2i]

# ---------------------------------------------------------------------------------------------------------
# The Skeleton King's tomb

# Flagstones over the chamber's cells (already limited to what the engine says is walkable): the structure table calls the
# chamber's Dirt fill void, so the builder drew none.
static func _chamber_floor(parent: Node3D, room: Array[Vector2i]) -> void:
	var st := Kit.new_st()
	for c in room:
		for v in [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)]:
			var p: Vector3 = v
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(c.x) + p.x, float(c.y) + p.z))
			st.add_vertex(Vector3(float(c.x) + p.x, 0.0, float(c.y) + p.z))
	Kit.add_part(parent, "ChamberFloor", st, Kit.floor_material(0.12))

# A royal sarcophagus at the middle of the open floor (scaled up), candles round it, tattered banners on the walls,
# skull piles and bones in the corners and a little old blood. The tomb's own lever, doors and bone piles are
# engine objects. `blocked` is the engine-blocked grid (1 = solid or void, 112 x 112, empty = all walkable). Children go under a new "SkeletonKingTomb" node of `root`.
static func dress_tomb(root: Node3D, origin_cell: Vector2i, seed: int, size_cells: Vector2i = TOMB_SIZE_CELLS, cells: Array = [], blocked: PackedByteArray = PackedByteArray()) -> void:
	var tomb := _node(root, "SkeletonKingTomb")
	var rect := _rect(origin_cell, size_cells)
	var rng := Kit.seeded_rng(seed, origin_cell.x * 137 + origin_cell.y, 1501)
	var open := room_cells(rect, cells, true)
	if blocked.size() >= GRID * GRID:   # the floor goes only where the engine lets the hero walk
		open = open.filter(func(c: Vector2i) -> bool: return blocked[c.y * GRID + c.x] == 0)
	var chamber := not open.is_empty() and cells.size() >= GRID * GRID
	if open.is_empty():
		open = room_cells(rect, cells)
	if open.is_empty():
		return
	if chamber:
		_chamber_floor(tomb, open)
	# RC-3: the royal sarcophagus lies against the wall nearest the middle of the open floor, long side to the wall, on
	# a wall-side cell whose neighbours along the wall are floor too; candles stand at its two ends. With no such cell
	# (a tiny or odd chamber) it falls back to the open cell nearest the middle.
	var open_set := _set_of(open)
	var wall_side := _wall_side_cells(wall_faces(rect, cells, open_set), open_set)
	var centroid := Vector2.ZERO
	for c in open:
		centroid += Vector2(c) + Vector2(0.5, 0.5)
	centroid /= float(open.size())
	var mid := Vector2i(-1, -1)
	var to_wall := Vector2i.ZERO
	var best := 1e9
	for v in wall_side.keys():
		var c: Vector2i = v
		var tw: Vector2i = wall_side[c]
		var along := Vector2i(tw.y, tw.x)
		if not open_set.has(c + along) or not open_set.has(c - along):
			continue
		var d := (Vector2(c) + Vector2(0.5, 0.5)).distance_to(centroid)
		if d < best:
			best = d
			mid = c
			to_wall = tw
	if mid.x < 0:
		for c in open:
			var d := (Vector2(c) + Vector2(0.5, 0.5)).distance_to(centroid)
			if d < best:
				best = d
				mid = c
	var along_wall := Vector2i(to_wall.y, to_wall.x) if to_wall != Vector2i.ZERO else Vector2i(1, 0)
	var sarc := _place(tomb, &"sarcophagus", seed, mid, _along_wall_yaw(to_wall) if to_wall != Vector2i.ZERO else 0.0)
	sarc.name = "RoyalSarcophagus"
	sarc.scale = Vector3.ONE * 1.15   # a king's
	sarc.position += Vector3(float(to_wall.x), 0.0, float(to_wall.y)) * SARCOPHAGUS_WALL_PUSH
	var taken: Array[Vector2i] = [mid, mid + along_wall, mid - along_wall]
	var candles_node := _node(tomb, "Candles")
	for s_ in [-2, 2]:
		var at: Vector2i = mid + along_wall * s_
		if open.has(at):
			_place(candles_node, &"candle_stand", seed + 11 * (s_ + 3), at, rng.randf() * TAU)
			taken.append(at)
	var shuffled := _shuffled(open, rng)
	var faces := wall_faces(rect, cells, _set_of(open))
	# banners: on the plus side of a wall, spaced out
	var banner_faces: Array = []
	for f: Dictionary in faces:
		if int(f["side"]) > 0 and not bool(f["tall"]):
			banner_faces.append(f)
	banner_faces = _shuffled(banner_faces, rng)
	var banners_node := _node(tomb, "Banners")
	var placed: Array[Vector2i] = []
	for f: Dictionary in banner_faces:
		if placed.size() >= 4:
			break
		var wc: Vector2i = f["cell"]
		var near := false
		for p in placed:
			if maxi(absi(p.x - wc.x), absi(p.y - wc.y)) < BANNER_SPACING:
				near = true
		if near:
			continue
		var b := Props.build(&"wall_banner", seed + 29 * placed.size())
		b.position = Vector3(float(wc.x) + 0.5, 0.0, float(wc.y) + 0.5)
		if f["axis"] == &"nw":
			b.rotation.y = deg_to_rad(90.0)
		banners_node.add_child(b)
		placed.append(wc)
	var remains := _node(tomb, "Remains")
	var by_wall: Array = []
	for f: Dictionary in faces:
		var cell: Vector2i = f["cell"]
		var side: int = f["side"]
		var step := Vector2i(0, side) if f["axis"] == &"ne" else Vector2i(side, 0)
		var at := cell + step
		if open.has(at) and not taken.has(at):
			by_wall.append(at)
	by_wall = _shuffled(by_wall, rng)
	var piles := _pick_spread(by_wall, 3, 3, taken)
	for i in piles.size():
		_place(remains, &"skull_pile", seed + 313 * i, piles[i], rng.randf() * TAU, rng)
	var bones := _pick_spread(shuffled, 3, 2, taken + piles)
	for i in bones.size():
		_place(remains, &"bones", seed + 719 * i, bones[i], rng.randf() * TAU, rng)
	var pools := _pick_spread(shuffled, 2, 3, taken + piles + bones)
	for i in pools.size():
		_place(remains, &"blood_pool", seed + 977 * i, pools[i], rng.randf() * TAU, rng)

# ---------------------------------------------------------------------------------------------------------
# Catacombs quest rooms (recipe dressing)

# Dresses one quest room from RECIPES[kind] inside the rectangle origin_cell .. + size_cells. Children go under a new
# node named after the kind. Deterministic per seed; nothing lands on a cell another recipe item already took.
static func dress_recipe(root: Node3D, kind: StringName, origin_cell: Vector2i, seed: int, size_cells: Vector2i, cells: Array = [], blocked: PackedByteArray = PackedByteArray()) -> void:
	var node := _node(root, str(kind).to_pascal_case() + "Room")
	var recipe: Dictionary = RECIPES.get(kind, {})
	var rect := _rect(origin_cell, size_cells)
	var rng := Kit.seeded_rng(seed, origin_cell.x * 139 + origin_cell.y, 1601)
	var open := room_cells(rect, cells)
	if blocked.size() >= GRID * GRID:
		open = open.filter(func(c: Vector2i) -> bool: return blocked[c.y * GRID + c.x] == 0)
	if CLEAR.has(kind):
		var it := Vector2(origin_cell + CLEAR[kind])
		open = open.filter(func(c: Vector2i) -> bool: return Vector2(c).distance_to(it) > FREE + 0.5)      # half a cell for what stands off its middle
	if open.is_empty() or recipe.is_empty():
		return
	var open_set := _set_of(open)
	var faces := wall_faces(rect, cells, open_set)
	var wall_side := _wall_side_cells(faces, open_set)
	# floor items only where all four neighbours are room too: the RC-2-sized candles overhang their cell
	var inner := open.filter(func(c: Vector2i) -> bool:
		return open_set.has(c + Vector2i(1, 0)) and open_set.has(c - Vector2i(1, 0)) and open_set.has(c + Vector2i(0, 1)) and open_set.has(c - Vector2i(0, 1)))
	var shuffled := _shuffled(inner if not inner.is_empty() else open, rng)
	var by_wall: Array = _shuffled(wall_side.keys(), rng)
	var taken: Array[Vector2i] = []
	var i := 0
	for k in recipe:
		var want: int = recipe[k]
		var pk := StringName(k) if str(k) == "wall_banner" else StringName(str(k).trim_prefix("wall_"))
		if pk == &"pentagram":   # one, at the room's middle open cell
			var centroid := Vector2.ZERO
			for c in open:
				centroid += Vector2(c) + Vector2(0.5, 0.5)
			centroid /= float(open.size())
			_pentagram(node, Vector3(centroid.x, 0.0, centroid.y), minf(float(mini(size_cells.x, size_cells.y)) * 0.22, 2.4))
			taken.append(Vector2i(centroid))
			continue
		if pk == &"wall_banner":
			var placed := 0
			for f: Dictionary in _shuffled(faces, rng):
				if placed >= want:
					break
				if int(f["side"]) <= 0 or bool(f["tall"]):
					continue
				var wc: Vector2i = f["cell"]
				var b := Props.build(&"wall_banner", seed + 29 * i)
				b.position = Vector3(float(wc.x) + 0.5, 0.0, float(wc.y) + 0.5)
				if f["axis"] == &"nw":
					b.rotation.y = deg_to_rad(90.0)
				node.add_child(b)
				placed += 1
				i += 1
			continue
		var pool: Array = by_wall if str(k).begins_with("wall_") else shuffled
		var cells_for := _pick_spread(pool, want, 2, taken)
		for c in cells_for:
			_place(node, pk, seed + 977 * i, c, rng.randf() * TAU, rng)
			taken.append(c)
			i += 1

# A pentagram inlaid in the floor and glowing (Hell's blood-lava material, emissive): a circle and the five-pointed
# star, thin strips just above the floor. Visual only; the engine decides what stands where.
static func _pentagram(parent: Node3D, centre: Vector3, radius: float) -> void:
	var st := Kit.new_st()
	var w := 0.06
	var y := 0.012
	var n := 40
	for i in n:   # the circle
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		_strip(st, centre + Vector3(cos(a0), 0.0, sin(a0)) * radius, centre + Vector3(cos(a1), 0.0, sin(a1)) * radius, w, y)
	var pts: Array[Vector3] = []
	for k in 5:
		var a := -PI * 0.5 + TAU * float(k) / 5.0
		pts.append(centre + Vector3(cos(a), 0.0, sin(a)) * radius * 0.96)
	for k in 5:   # the star: each point to the point two along
		_strip(st, pts[k], pts[(k + 2) % 5], w, y)
	var mi := Kit.add_part(parent, "Pentagram", st, Kit.cached_material("kit_pentagram", Kit.SH_LAVA, {"melt_hot": Vector3(0.9, 0.05, 0.02),
		"melt_core": Vector3(1.0, 0.35, 0.12), "crust_color": Vector3(0.9, 0.05, 0.02), "glow": 3.0}))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.name = "Flame"   # the layer gathers "Flame" lights into its torch list
	light.light_color = Color(1.0, 0.15, 0.08)
	light.light_energy = 1.4
	light.omni_range = radius * 2.2
	light.position = centre + Vector3(0.0, 0.4, 0.0)
	parent.add_child(light)

static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, w: float, y: float) -> void:
	var d := (b - a)
	d.y = 0.0
	if d.length() < 0.0001:
		return
	var side := Vector3(-d.z, 0.0, d.x).normalized() * (w * 0.5)
	var up := Vector3(0.0, y, 0.0)
	RemakeMeshKit.add_polygon(st, PackedVector3Array([a - side + up, b - side + up, b + side + up, a + side + up]), Vector3.UP)
