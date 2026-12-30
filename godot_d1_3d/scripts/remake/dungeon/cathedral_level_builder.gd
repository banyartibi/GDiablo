class_name RemakeCathedralLevelBuilder
extends RefCounted

# Remake Cathedral level builder (plan 2026-12-06-remake-cathedral, Task 6): turns the reader's per-cell
# structure grid (RemakeCathedralReader.cell_structure, index y * 112 + x) into one Node3D world of kit
# pieces. Cell (x, y) sits at world (x, 0, y); every piece keeps the kit's edge convention (NW = x-min edge,
# NE = z-min edge), and a wall stays on the edge its dict names (in Diablo L1 it stands on the solid cell's
# back edge).
#
# Draw calls: the kit builds each piece as several small meshes; here they are merged.
#   * Floors, rubble and stairs: one MeshInstance3D per 8 x 8 chunk (surface per material, world space).
#   * Walls, fences, columns, arches and door frames: ONE MeshInstance3D per structured cell ("Cell_x_y",
#     surface per material, cell-local, positioned at the cell's north corner). It is listed in `walls[cell]`
#     as a one-element array, so the live layer can fade a cell's walls by `transparency`, `visible` or an
#     instance shader parameter on that single node without touching its neighbours.
#   * Door leaves stay separate Node3Ds (they swing), one per door cell, in `doors[cell]`.
#   * Hell (item 76, 2026-12-15): walls, fences, ribs, bone columns and tusks merge per 8 x 8 chunk like the floors ("Struct_x_y"),
#     since one mesh per cell cost 1300-1800 draw calls there. To still fade like the Cathedral, every merged vertex
#     carries its cell in UV2 and the chunk's materials are cell-fade twins (cell_fade_twin(), remake_cell_fade.gdshaderinc)
#     that read the cell's fade from cell_fade_texture(); the result lists those cells in `fade_cells`.
# Solidity: void, wall, wall_tall and column cells block; arch, door, fence and stairs cells are "open or
# neutral" (never a mismatch either way). Void cells build nothing but the walls their own dict names.

const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Structure = preload("res://scripts/remake/dungeon/piece_structure.gd")
const Terrain = preload("res://scripts/remake/dungeon/caves_terrain.gd")   # item 92
const Stairs = preload("res://scripts/remake/dungeon/stairs_kit.gd")   # plan item 83

const GRID := 112
const CHUNK := 8
const FENCE_HEIGHT_SCALE := 0.5
const BLOOD_FLOOR := 0.75
const PEBBLE_CHANCE := 0.16
# The solid rock behind the walls (item 92): the original shows its top as a dark surface; it is drawn this many cells
# out from the nearest floor, further than the hero's light reaches past a wall.
const MASS_REACH := 8
# D1DE_PERF=1: _build_row() adds each kind of work's time (usec) to state["prof"]; the layer prints it (item 82).
static var profile := OS.get_environment("D1DE_PERF") == "1"

# ---------------------------------------------------------------------------------------------------------
# Classification

static func _cell(cells: Array, x: int, y: int) -> Dictionary:
	if x < 0 or y < 0 or x >= GRID or y >= GRID or cells.size() < GRID * GRID:
		return {"floor": &"void"}
	var c: Dictionary = cells[y * GRID + x]
	return c

static func _edge_kind(c: Dictionary, key: String) -> StringName:
	var v: StringName = c.get(key, &"")
	return v

# Where a wall of the Crypt ends in the open after the first of a tile's two cells, the original has only a pillar, carved on all sides.
static func crypt_end(cells: Array, x: int, y: int, nw: bool) -> bool:
	if (y if nw else x) % 2 != 0:
		return false
	var next := _cell(cells, x + int(not nw), y + int(nw))
	return _edge_kind(next, "nw" if nw else "ne") == &"" and not next.has("stair_part")

# Whether the tile this cell is a half of is a bay of the Crypt's colonnade. Its first cell is solid to the engine, for the pillar, and its
# second one is the way through.
static func crypt_open(cells: Array, x: int, y: int, nw: bool) -> bool:
	var key := "nw" if nw else "ne"
	var first := Vector2i(x, y - y % 2) if nw else Vector2i(x - x % 2, y)
	for k in 2:
		if _edge_kind(_cell(cells, first.x + (0 if nw else k), first.y + (k if nw else 0)), key) == &"arch":
			return true
	return false

# The pillars a cell of the colonnade brings: (at its start, at its end). One at a start always; at an end only where no other bay goes on.
static func crypt_pillars(cells: Array, x: int, y: int, nw: bool) -> Vector2i:
	var other := "ne" if nw else "nw"
	var stands := func(c: Dictionary) -> bool: return _is_wall(_edge_kind(c, other)) or c.has("post") or bool(c.get("column", false))
	if (y if nw else x) % 2 == 0:
		return Vector2i(int(not stands.call(_cell(cells, x, y))), 0)
	var next := Vector2i(x + int(not nw), y + int(nw))
	return Vector2i(0, int(not stands.call(_cell(cells, next.x, next.y)) and not crypt_open(cells, next.x, next.y, nw)))

# The Crypt's piers (item 151) stand where two of the engine's tiles meet: at the start of an even cell, at the end of an odd one. Every
# wall brings the half on its own side; where it ends in the open it brings the whole pier, and there is none in the inside of a corner
# or where the corner's own pillar stands.
static func crypt_seam(cells: Array, x: int, y: int, nw: bool) -> int:
	var along := Vector2i(0, 1) if nw else Vector2i(1, 0)
	var own := "nw" if nw else "ne"
	var other := "ne" if nw else "nw"
	var ends := (y if nw else x) % 2 != 0
	var next := _cell(cells, x + along.x, y + along.y) if ends else _cell(cells, x - along.x, y - along.y)
	var at := next if ends else _cell(cells, x, y)          # the cell whose corner the pier would stand on
	if _is_wall(_edge_kind(at, other)) or at.has("post") or bool(at.get("column", false)):
		return Kit.Seam.BARE
	var over := Vector2i(x, y) + along * (1 if ends else -1)
	if crypt_open(cells, over.x, over.y, nw):          # the colonnade beside it has whole pillars
		return Kit.Seam.BARE
	return Kit.Seam.HALF if next.has("stair_part") or _edge_kind(next, own) != &"" else Kit.Seam.WHOLE

# Item 92: the Cathedral's arches span a megatile, two cells along the wall, the first one even: blind ones in a wall, open
# ones, and ones with bars (&"fence"). &"" where the partner is not of the same kind and height: that wall stays plain.
const ARCADES := {&"wall": "arcade", &"arch": "arch", &"fence": "fence"}
static func arcade_half(cells: Array, tall_cells: Dictionary, bad: Dictionary, x: int, y: int, key: String) -> StringName:
	var along := y if key == "nw" else x
	var step := Vector2i(0, 1) if key == "nw" else Vector2i(1, 0)
	var here := Vector2i(x, y)
	var there := here + step * (1 if along % 2 == 0 else -1)
	var kind := _edge_kind(_cell(cells, x, y), key)
	if not ARCADES.has(kind):
		return &""
	if kind == &"wall" and _edge_kind(_cell(cells, there.x, there.y), key) == &"door" and not tall_cells.has(here) and not bad.has(here):
		return &"door_bay"   # beside a door: its arch's blind twin
	for c: Vector2i in [here, there]:
		var d := _cell(cells, c.x, c.y)
		if _edge_kind(d, key) != kind or tall_cells.has(c) or bad.has(c) or d.has("stair_part"):
			return &""
	var arch: String = "apse" if bool(_cell(cells, x, y).get("apse", false)) else ARCADES[kind]
	return StringName(arch + ("_a" if along % 2 == 0 else "_b"))

static func _is_wall(w: StringName) -> bool:
	return w == &"wall" or w == &"wall_tall"

# True when the structure itself blocks movement: void floor, a wall on either edge, or a column.
static func blocks(c: Dictionary) -> bool:
	var f: StringName = c.get("floor", &"void")
	if f == &"void" or f == &"dirt" or f == &"lava" or f == &"water":   # liquids: solid to the engine (Caves)
		return true
	if bool(c.get("rock", false)) or c.has("rail") or c.has("post"):   # item 92: the Caves' and the Hive's solid ground, a fence
		return true
	return _is_wall(_edge_kind(c, "nw")) or _is_wall(_edge_kind(c, "ne")) or bool(c.get("column", false)) \
		or int(c.get("tusks", 0)) > 0   # Hell's bone tusks (item 80) stand only on cells the engine says are solid

# Door, arch, fence, object and stairs cells: the structure says nothing about solidity.
static func _neutral(c: Dictionary) -> bool:
	for key in ["nw", "ne"]:
		var w := _edge_kind(c, key)
		if w == &"door" or w == &"arch" or w == &"fence":
			return true
	if bool(c.get("cap", false)):   # a column on a wall junction (Hell item 80: the corner cell lost its overhangs)
		return true
	if bool(c.get("object", false)):   # solid by what stands on it (the Cathedral's lamps)
		return true
	var f: StringName = c.get("floor", &"void")
	return f == &"stairs_down" or f == &"stairs_up"

static func _solid_at(solidity: PackedByteArray, idx: int) -> bool:
	return idx < solidity.size() and solidity[idx] != 0

# Cells whose structure disagrees with the solidity grid: a blocking structure on a walkable cell, or pure
# floor on a solid cell that is not a door, arch, fence or stairs cell.
static func verify_walkability(cells: Array, solidity: PackedByteArray) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in GRID:
		for x in GRID:
			var c := _cell(cells, x, y)
			var solid := _solid_at(solidity, y * GRID + x)
			if blocks(c):
				if not solid:
					out.append(Vector2i(x, y))
			elif solid and not _neutral(c):
				out.append(Vector2i(x, y))
	return out

# ---------------------------------------------------------------------------------------------------------
# Build

# tall_cells (Vector2i -> true): cells whose plain walls are built 4 rows tall (Rule #3: the engine pieces 180 and
# 185..188 of the Butcher's room), whatever the megatile table says for the cell.
# gory (Vector2i -> true): cells with blood on their stone (cathedral_blood.gd).
# Synchronous entry (the suites, the capture diagnostics): the same build, all rows at once.
static func build(cells: Array, solidity: PackedByteArray, level_seed: int, tall_cells: Dictionary = {}, gory: Dictionary = {}) -> Dictionary:
	var st := build_state(cells, solidity, level_seed, tall_cells, gory)
	while not bool(st["done"]):
		step_rows(st, 1)
	return finish(st)

# Plan item 2: the level build, row by row. build_state() sets up the roots and the mismatch table,
# step_rows() builds rows of the grid, finish() merges the chunks and returns what build() always
# returned. The Remake dungeon layer drives these from a coroutine and yields between rows once its
# slice budget is over, so the ~1.5 s build never lands as one main-thread hitch; build() above drives
# the same steps without frames.
static func build_state(cells: Array, solidity: PackedByteArray, level_seed: int, tall_cells: Dictionary = {}, gory: Dictionary = {}) -> Dictionary:
	var mismatches := verify_walkability(cells, solidity)
	var bad: Dictionary = {}
	for m in mismatches:
		bad[m] = true
	var root := Node3D.new()
	root.name = "CathedralLevel"
	var struct_root := Node3D.new()
	struct_root.name = "Structure"
	var floor_root := Node3D.new()
	floor_root.name = "Floors"
	var door_root := Node3D.new()
	door_root.name = "Doors"
	root.add_child(floor_root)
	root.add_child(struct_root)
	root.add_child(door_root)
	return {
		"cells": cells, "solidity": solidity, "seed": level_seed, "tall": tall_cells, "gory": gory,
		"bad": bad, "mismatches": mismatches,
		"root": root, "struct_root": struct_root, "floor_root": floor_root, "door_root": door_root,
		"doors": {}, "door_leaves": {}, "walls": {},
		"furniture": {},   # Vector2i cell -> [kind (cathedral_props.gd), where on the cell]: what stands in the level's own pieces
		"masks": [],       # [Vector2i, &"nw" | &"ne"]: the first cell of a wall's or a colonnade's bay with a demon's mask over it (Crypt)
		"wall_things": {}, # Vector2i wall cell -> [kind, &"nw" | &"ne"]: what stands in its niche or hangs on it (Cathedral)
		"chunks": {},   # Vector2i chunk -> bin (Material -> arrays, _bin_add): floors, liquids, merged flights
		"struct_chunks": {},   # Hell: merged fence structure, same layout; its bins carry each vertex's cell (UV2)
		"fade_cells": {},      # Hell: Vector2i cell -> true for cells whose structure went into a chunk
		"counts": {"floors": 0, "wall_cells": 0, "doors": 0, "stairs": 0, "columns": 0, "arches": 0, "fences": 0, "mass": 0},
		"mass": _mass_cells(cells),
		"terrain": Terrain.field(cells, Kit.theme) if _has_rock(cells) else {},
		"row": 0, "done": false,
		"prof": {},   # D1DE_PERF: kind of work -> usec
	}

static func _has_rock(cells: Array) -> bool:
	return Terrain.has_terrain(Kit.theme) and cells.any(func(c: Dictionary) -> bool: return bool(c.get("rock", false)))

# Item 92: a cell of solid rock (Caves, Hive), its foot's floor under it, and the woodwork that stands on it.
static func _add_rock(state: Dictionary, chunk: Dictionary, c: Dictionary, x: int, y: int, cseed: int, origin: Transform3D) -> void:
	var f: Dictionary = state["terrain"]
	if (state["mass"] as PackedByteArray)[y * GRID + x] == 0 and c.get("floor", &"void") == &"void":
		return
	_add_ground(chunk, f, x, y)
	if Kit.theme == Kit.THEME_HIVE:
		for side: Array in Terrain.tube_sides(f, x, y, absi(cseed)):
			for part: Array in side[0]:
				_bin_add_arrays(chunk, Terrain.tube_material(part[0]), part[1], side[1])
		if (f["pods"] as Dictionary).has(Vector2i(x, y)):
			for part: Array in Terrain.pod(f["pods"][Vector2i(x, y)], cseed):
				_bin_add_arrays(chunk, Terrain.tube_material(part[0]), part[1], origin)

# What cell (x, y) shows of a pool: {"kind", "shore" (RemakeShoreKit's bits), "lift" (the ground's height where rock stands beside
# it)}; empty for a cell without any. A ground cell has a part in it where a stream turns over its corner (plan item 96).
static func pool_at(cells: Array, terrain: Dictionary, x: int, y: int) -> Dictionary:
	var kind := _liquid(cells, x, y)
	var shore := 0
	if kind != &"":
		for k in 8:
			var d: Vector2i = Kit.SHORE_DIRS[k]
			if _liquid(cells, x + d.x, y + d.y) != kind:
				shore |= 1 << k
		for k in 4:
			var d: Vector2i = Kit.SHORE_DIRS[4 + k]
			if (shore & (1 << (4 + k))) == 0 and _bare_ground(cells, x + d.x, y) and _bare_ground(cells, x, y + d.y):
				shore |= Kit.Shore.JOINT << k
	elif _bare_ground(cells, x, y):
		for k in 4:
			var d: Vector2i = Kit.SHORE_DIRS[4 + k]
			var beside := _liquid(cells, x + d.x, y)
			if beside != &"" and beside == _liquid(cells, x, y + d.y) and _bare_ground(cells, x + d.x, y + d.y):
				kind = beside
				shore |= Kit.Shore.GROUND | (Kit.Shore.JOINT << k)
	if kind == &"":
		return {}
	return {"kind": kind, "shore": shore, "lift": Terrain.lift(terrain, x, y) if shore != 0 and not terrain.is_empty() else PackedFloat32Array()}

static func _liquid(cells: Array, x: int, y: int) -> StringName:
	var f: StringName = _cell(cells, x, y).get("floor", &"void")
	return f if f == &"lava" or f == &"water" else &""

# Plain ground with nothing built on it.
static func _bare_ground(cells: Array, x: int, y: int) -> bool:
	var c := _cell(cells, x, y)
	return c.get("floor", &"void") == &"stone" and c.get("nw", &"") == &"" and c.get("ne", &"") == &"" and not bool(c.get("column", false)) \
		and not bool(c.get("rock", false)) and not (c.has("rail") or c.has("timber") or c.has("stair_part") or c.has("spiral"))

static func _add_ground(chunk: Dictionary, f: Dictionary, x: int, y: int) -> void:
	var s := Terrain.cell_surface(f, x, y)
	_bin_add(chunk, Terrain.material(Kit.theme), s[0], s[1], s[2])

static func _add_woodwork(chunk: Dictionary, c: Dictionary, cseed: int, origin: Transform3D, last: bool) -> void:
	var st := Kit.new_st()
	if Terrain.add_woodwork(st, c, cseed, last):
		_bin_add_arrays(chunk, Kit.wood_material(Terrain.TIMBER), st.commit_to_arrays(), origin)

# 1 for every cell without a floor of its own that is close enough to one to be seen. None in Hell: its solid mass is
# the lava sea.
static func _mass_cells(cells: Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(GRID * GRID)
	if Kit.theme == Kit.THEME_HELL or cells.size() < GRID * GRID:
		return out
	var floors := PackedByteArray()
	floors.resize(GRID * GRID)
	for i in floors.size():
		var f: StringName = (cells[i] as Dictionary).get("floor", &"void")
		floors[i] = 0 if f == &"void" or f == &"dirt" else 1
	var dist := Structure._open_distance(floors, MASS_REACH)
	for i in out.size():
		out[i] = 1 if floors[i] == 0 and dist[i] <= MASS_REACH else 0
	return out

static func step_rows(state: Dictionary, rows: int) -> void:
	for _i in rows:
		if int(state["row"]) >= GRID:
			state["done"] = true
			return
		_build_row(state, int(state["row"]))
		state["row"] = int(state["row"]) + 1
	if int(state["row"]) >= GRID:
		state["done"] = true

static func _build_row(state: Dictionary, y: int) -> void:
	var cells: Array = state["cells"]
	var solidity: PackedByteArray = state["solidity"]
	var level_seed: int = int(state["seed"])
	var tall_cells: Dictionary = state["tall"]
	var gory: Dictionary = state["gory"]
	var bad: Dictionary = state["bad"]
	var chunks: Dictionary = state["chunks"]
	var counts: Dictionary = state["counts"]
	var doors: Dictionary = state["doors"]
	var door_leaves: Dictionary = state["door_leaves"]
	var walls: Dictionary = state["walls"]
	var struct_root: Node3D = state["struct_root"]
	var door_root: Node3D = state["door_root"]
	var prof: Dictionary = state["prof"]
	var t := Time.get_ticks_usec() if profile else 0
	# item 82: kit parts made in this row are merged and freed, so they keep their arrays instead of each committing a
	# mesh the merge then reads back; the stairs set pieces and door leaves stay nodes and are built with capture off
	Kit.capture = true
	for x in GRID:
		var cell := Vector2i(x, y)
		Kit.gory = gory.has(cell)
		var c := _cell(cells, x, y)
		var cseed := hash(Vector3i(level_seed, x, y))
		var origin := Transform3D(Basis.IDENTITY, Vector3(x, 0.0, y))
		var chunk := chunks.get(Vector2i(x / CHUNK, y / CHUNK), {}) as Dictionary
		chunks[Vector2i(x / CHUNK, y / CHUNK)] = chunk
		var rock := bool(c.get("rock", false)) and not (state["terrain"] as Dictionary).is_empty()
		if rock:
			_add_rock(state, chunk, c, x, y, cseed, origin)
		elif (state["mass"] as PackedByteArray)[y * GRID + x] != 0 and not bad.has(cell):
			_add_mass(chunk, origin)
			counts["mass"] += 1
		if c.has("stair_part"):
			# plan item 83: one stairs set piece over the engine's stairs footprint (RemakeStairsKit), built once at the
			# set's first cell; its cells draw nothing else but the floor where the set piece leaves it
			if not (state["terrain"] as Dictionary).is_empty():
				if not rock:
					_add_ground(chunk, state["terrain"], x, y)
			elif bool(c.get("stair_floor", false)):
				_add_floor(chunk, origin, cseed, 0.0)
				counts["floors"] += 1
			if c.has("stair_set"):
				Kit.capture = false
				(state["struct_root"] as Node3D).add_child(Stairs.build(c["stair_set"], cseed))
				Kit.capture = true
				counts["stairs"] += 1
			if profile:
				t = _lap(prof, "stairs_set", t)
			continue
		if c.has("rail") or c.has("timber"):
			var step := Vector2i(0, 1) if c.get("timber", &"") == &"x" else Vector2i(1, 0)
			_add_woodwork(chunk, c, cseed, origin, not _cell(cells, x + step.x, y + step.y).has("timber"))
		if bad.has(cell) and not rock:
			# built from solidity only: solid -> plain wall block on the NW edge, walkable -> floor
			if _solid_at(solidity, y * GRID + x):
				var piece := Kit.build_wall(Kit.Edge.NW, cseed, false, &"", cell)
				_place_structure(struct_root, walls, cell, [piece], [Transform3D.IDENTITY])
				counts["wall_cells"] += 1
			else:
				_add_floor(chunk, origin, cseed, 0.0)
				counts["floors"] += 1
			if profile:
				t = _lap(prof, "bad_cells", t)
			continue
		if c.has("stands"):
			(state["furniture"] as Dictionary)[cell] = [c["stands"], c.get("stands_at", Vector2(0.5, 0.5))]
		if c.has("wall_thing"):
			(state["wall_things"] as Dictionary)[cell] = [c["wall_thing"], &"nw" if _is_wall(_edge_kind(c, "nw")) else &"ne"]
		var floor_kind: StringName = c.get("floor", &"void")
		var has_floor := floor_kind != &"void" and floor_kind != &"dirt"
		# floor
		var pool := pool_at(cells, state["terrain"], x, y)
		if not pool.is_empty():
			# item 82: straight into the chunk's arrays instead of a node, a mesh and a merge per cell (Hell: ~6,000 cells)
			var shore: int = pool["shore"]
			var parts := Kit.Shore.build(cell, shore, pool["lift"])
			_bin_add(chunk, Kit.liquid_material(pool["kind"]), origin * (parts["liquid"][0] as PackedVector3Array), parts["liquid"][1], parts["liquid"][2])
			if shore != 0:
				_bin_add(chunk, Kit.bank_material(pool["kind"]), origin * (parts["bank"][0] as PackedVector3Array), parts["bank"][1], parts["bank"][2])
			if not (parts["ground"][0] as PackedVector3Array).is_empty():
				var ground := Kit.floor_material(_stone_blood(cseed)) if (state["terrain"] as Dictionary).is_empty() else Terrain.material(Kit.theme)
				_bin_add(chunk, ground, origin * (parts["ground"][0] as PackedVector3Array), parts["ground"][1], parts["ground"][2])
			if profile:
				t = _lap(prof, "liquid_open" if shore == 0 else "liquid_shore", t)
			var tally := "floors" if shore & Kit.Shore.GROUND else "liquid"
			counts[tally] = int(counts.get(tally, 0)) + 1
		elif floor_kind == &"stairs_down" or floor_kind == &"stairs_up":
			var down := floor_kind == &"stairs_down"
			var stairs := Kit.build_stairs(_stairs_edge(cells, x, y), down, cseed)
			_merge_piece(stairs, origin, chunk)
			stairs.free()
			if not down:
				_add_floor(chunk, origin, cseed, 0.0)
			counts["stairs"] += 1
		elif has_floor:
			# every cell keeps its floor, a wall's and a pier's too: they are thinner than the cell, and without one the
			# void showed in front of them, as black diamonds (item 72, Hell) or a black strip (item 92, every theme)
			var blood := BLOOD_FLOOR if floor_kind == &"blood" else _stone_blood(cseed)
			if (state["terrain"] as Dictionary).is_empty():
				_add_floor(chunk, origin, cseed, blood)
			elif not rock:
				_add_ground(chunk, state["terrain"], x, y)
			counts["floors"] += 1
			if c.has("rubble") and (state["terrain"] as Dictionary).is_empty():   # plan item 114, piece_dressing.gd
				var at: Array = []
				for e: Array in [["nw", Kit.Edge.NW], ["ne", Kit.Edge.NE]]:
					if _is_wall(_edge_kind(c, e[0])):
						at.append(e[1])
				var stones := Kit.build_rubble(cseed, int(c["rubble"]), at)
				_merge_piece(stones, origin, chunk)
				stones.free()
			if c.has("bones") or c.has("inlay"):          # plan item 118, the Chamber of Bone's floor
				var on_floor := Kit.build_bones(cseed, int(c["bones"])) if c.has("bones") else Kit.build_inlay(c["inlay"], cseed)
				_merge_piece(on_floor, origin, chunk)
				on_floor.free()
		if profile:
			t = _lap(prof, "floor", t)
		# structure
		var pieces: Array = []
		var xfs: Array = []
		var door_edges: Array[int] = []
		for e in 2:
			var kind := _edge_kind(c, "nw" if e == 0 else "ne")
			var edge: int = Kit.Edge.NW if e == 0 else Kit.Edge.NE
			var es := cseed + e * 7919
			var behind := y * GRID + x - (1 if e == 0 else GRID)
			Kit.backed = behind >= 0 and (state["mass"] as PackedByteArray)[behind] != 0
			if Kit.theme == Kit.THEME_CRYPT:
				Kit.seam = crypt_seam(cells, x, y, e == 0)
				Kit.cut_end = false
				for step: int in [-1, 1]:
					Kit.cut_end = Kit.cut_end or not _is_wall(_edge_kind(_cell(cells, x + step * int(e == 1), y + step * int(e == 0)), "nw" if e == 0 else "ne"))
				var even := (y if e == 0 else x) % 2 == 0
				if even and kind != &"" and (c.has("mask") or crypt_open(cells, x, y, e == 0)):
					(state["masks"] as Array).append([cell, &"nw" if e == 0 else &"ne"])
				if kind != &"" and crypt_open(cells, x, y, e == 0):
					var stand := crypt_pillars(cells, x, y, e == 0)
					pieces.append(Kit.build_crypt_bay(edge, stand.x == 1, stand.y == 1))
					xfs.append(Transform3D.IDENTITY)
					if even and stand.x == 0 and not c.has("post") and e == 0 or (even and stand.x == 0 and not c.has("post") and not crypt_open(cells, x, y, true)):
						pieces.append(Kit.build_corner(es))          # the pillar in the inside of a corner
						xfs.append(Transform3D.IDENTITY)
					counts["arches"] += int(kind == &"arch")
					continue
				if kind == &"wall" and crypt_end(cells, x, y, e == 0):
					if pieces.is_empty():
						pieces.append(Kit.build_corner(es))
						xfs.append(Transform3D.IDENTITY)
					continue
			var half := arcade_half(cells, tall_cells, bad, x, y, "nw" if e == 0 else "ne") if Kit.theme == Kit.THEME_CATHEDRAL else &""
			match kind:
				&"wall":
					var variant: StringName = c.get("wall_variant", half)
					if variant == &"collapsed":
						variant = _fallen(cells, x, y, e == 0)
					pieces.append(Kit.build_wall(edge, es, tall_cells.has(cell), variant, cell))
					xfs.append(Transform3D.IDENTITY)
				&"wall_tall":
					pieces.append(Kit.build_wall(edge, es, true, &"", cell))
					xfs.append(Transform3D.IDENTITY)
				&"fence":
					pieces.append(Kit.build_wall(edge, es, false, half, cell))
					xfs.append(Transform3D(Basis.from_scale(Vector3(1.0, FENCE_HEIGHT_SCALE if half == &"" else 1.0, 1.0)), Vector3.ZERO))
					counts["fences"] += 1
				&"arch":
					var through: StringName = c.get("wall_variant", half)      # a breach is one too
					pieces.append(Kit.build_arch(edge, es) if through == &"" else Kit.build_wall(edge, es, false, through, cell))
					xfs.append(Transform3D.IDENTITY)
					counts["arches"] += 1
				&"door":
					pieces.append(Terrain.build_gate_post(edge, es) if Kit.theme == Kit.THEME_CAVES else Kit.build_door_frame(edge, es))
					xfs.append(Transform3D.IDENTITY)
					door_edges.append(edge)
			var third := int(c.get("arcade_nw" if e == 0 else "arcade_ne", -1))
			if third >= 0:                                # plan item 118, the Catacombs' arches from column to column
				pieces.append(Kit.build_arcade(edge, third, es))
				xfs.append(Transform3D.IDENTITY)
				counts["arches"] += 1 if third == 0 else 0
		var spiral: StringName = c.get("spiral", &"")
		if spiral != &"":
			# Catacombs stairs (spec 2026-12-13): a spiral round the stairs' column, starting at the trigger side
			pieces.append(Kit.build_spiral_stairs(spiral == &"up", float(c.get("spiral_start", 0.0)), cseed + 104729))
			xfs.append(Transform3D.IDENTITY)
			counts["stairs"] += 1
		elif bool(c.get("column", false)):
			pieces.append(Kit.build_column(cseed + 104729))
			xfs.append(Transform3D.IDENTITY)
			counts["columns"] += 1
		elif bool(c.get("cap", false)):
			# "cap": a round column at a wall end or corner (Catacombs; Hell: a bone column, item 80) that does not
			# block the cell
			pieces.append(Kit.build_wall_cap(cseed + 104729))
			xfs.append(Transform3D.IDENTITY)
			counts["columns"] += 1
		if bool(c.get("earth", false)):                  # plan item 158: solid between its walls, up to their height
			pieces.append(Kit.build_earth(cell))
			xfs.append(Transform3D.IDENTITY)
		if c.has("post"):
			pieces.append(Kit.build_corner(cseed + 104729))
			xfs.append(Transform3D.IDENTITY)
			counts["columns"] += 1
		var tusks := int(c.get("tusks", 0))
		if tusks > 0:
			# Hell (item 80): bone tusks breaking out of the floor where the engine has a lone solid piece
			pieces.append(Kit.build_tusks(cseed + 15485863, tusks >= 2))
			xfs.append(Transform3D.IDENTITY)
			counts["tusks"] = int(counts.get("tusks", 0)) + 1
		if profile:
			t = _lap(prof, "struct_build", t)
		if not pieces.is_empty():
			if Kit.theme == Kit.THEME_HELL:
				# Hell's fences are low (SPINE_HEIGHT) and never need the wall fade, so they merge per chunk by
				# material like the floors: one cell mesh per fence cell cost 1300-1800 draw calls (2026-12-13)
				var ck := Vector2i(x / CHUNK, y / CHUNK)
				var sc := (state["struct_chunks"] as Dictionary).get(ck, {}) as Dictionary
				(state["struct_chunks"] as Dictionary)[ck] = sc
				for i in pieces.size():
					var p := pieces[i] as Node3D
					_merge_piece(p, origin * (xfs[i] as Transform3D), sc, cell)   # item 76: each vertex carries its cell
					p.free()
				(state["fade_cells"] as Dictionary)[cell] = true
			else:
				_place_structure(struct_root, walls, cell, pieces, xfs)
			counts["wall_cells"] += 1
			if profile:
				t = _lap(prof, "struct_merge", t)
		Kit.capture = false
		for de in door_edges:
			var leaf := Terrain.build_gate_leaf(de, cseed + 1299709 + de) if Kit.theme == Kit.THEME_CAVES else Kit.build_door_leaf(de, cseed + 1299709 + de)
			leaf.position = Vector3(x, 0.0, y)
			door_root.add_child(leaf)
			if not doors.has(cell):
				doors[cell] = leaf
				door_leaves[cell] = [] as Array[Node3D]
			(door_leaves[cell] as Array[Node3D]).append(leaf)
			counts["doors"] += 1
		Kit.capture = true
		if profile:
			t = _lap(prof, "doors_other", t)
	Kit.gory = false
	Kit.backed = false
	Kit.seam = Kit.Seam.HALF
	Kit.cut_end = false
	Kit.capture = false

# A wall that fell: with the fallen ones beside it, it is one hole (Kit.FALLEN).
static func _fallen(cells: Array, x: int, y: int, nw: bool) -> StringName:
	var ends := ""
	for i in 2:
		var o := _cell(cells, x + (0 if nw else i * 2 - 1), y + (i * 2 - 1 if nw else 0))
		if o.get("wall_variant", &"") == &"collapsed" and _edge_kind(o, "nw" if nw else "ne") == &"wall":
			ends += str(i)
	return &"collapsed" if ends == "" else StringName("collapsed_" + ends)

static func _lap(prof: Dictionary, key: String, t: int) -> int:
	var now := Time.get_ticks_usec()
	prof[key] = int(prof.get(key, 0)) + now - t
	return now

static func finish(state: Dictionary) -> Dictionary:
	var chunks: Dictionary = state["chunks"]
	var walls: Dictionary = state["walls"]
	var counts: Dictionary = state["counts"]
	var mismatches: Array = state["mismatches"]
	var floor_root: Node3D = state["floor_root"]
	var root: Node3D = state["root"]
	var floor_instances := 0
	var vertices := 0
	for ck in chunks:
		var bin := chunks[ck] as Dictionary
		if bin.is_empty():
			continue
		var mi := _commit(bin, "Floor_%d_%d" % [ck.x, ck.y])
		floor_root.add_child(mi)
		floor_instances += 1
		vertices += _vertex_count(mi.mesh)
	var struct_root: Node3D = state["struct_root"]
	var schunks: Dictionary = state.get("struct_chunks", {})
	for ck in schunks:
		var sbin := schunks[ck] as Dictionary
		if sbin.is_empty():
			continue
		var smi := _commit(sbin, "Struct_%d_%d" % [ck.x, ck.y], true)
		struct_root.add_child(smi)
		vertices += _vertex_count(smi.mesh)
	for cell in walls:
		var arr: Array = walls[cell]
		vertices += _vertex_count((arr[0] as MeshInstance3D).mesh)
	var stats := counts.duplicate()
	stats["mismatches"] = mismatches.size()
	stats["floor_chunks"] = floor_instances
	stats["vertices"] = vertices
	stats["mesh_instances"] = _count_instances(root)
	stats["fade_cells"] = (state.get("fade_cells", {}) as Dictionary).size()
	return {"root": root, "doors": state["doors"], "door_leaves": state["door_leaves"], "walls": walls, "furniture": state["furniture"],
		"wall_things": state["wall_things"],
		"masks": state["masks"],
		"fade_cells": state.get("fade_cells", {}), "mismatches": mismatches, "stats": stats}

# ---------------------------------------------------------------------------------------------------------
# Rules

# Which edge a stairs cell's flight is built on. The flight runs towards its edge (down: the lowest step
# there; up: the highest), so the way in is the opposite side. Score each edge: +2 when the neighbour
# opposite it is open (that is the entrance), +1 when the neighbour across the edge itself blocks. Ties
# go to NW.
static func _stairs_edge(cells: Array, x: int, y: int) -> int:
	var nw := 0
	var ne := 0
	if _open(cells, x + 1, y):
		nw += 2
	if blocks(_cell(cells, x - 1, y)):
		nw += 1
	if _open(cells, x, y + 1):
		ne += 2
	if blocks(_cell(cells, x, y - 1)):
		ne += 1
	return Kit.Edge.NE if ne > nw else Kit.Edge.NW

static func _open(cells: Array, x: int, y: int) -> bool:
	return not blocks(_cell(cells, x, y))

# Most flagstones are clean; roughly one in twelve carries a stain.
static func _stone_blood(cseed: int) -> float:
	var rng := Kit.seeded_rng(cseed, 0, 11)
	if rng.randf() < 0.08:
		return rng.randf_range(0.15, 0.4)
	return 0.0

# ---------------------------------------------------------------------------------------------------------
# Merging

# One cell of floor. Build time and vertices matter at 2900 cells per level, so most cells are a single top
# quad on the floor material (the floor shader works from world position; slab sides and bottom are never
# seen). About one cell in six takes the kit's full floor with its loose pebbles.
static func _add_floor(chunk: Dictionary, xf: Transform3D, cseed: int, blood: float) -> void:
	if Kit.seeded_rng(cseed, 0, 12).randf() < PEBBLE_CHANCE:
		var f := Kit.build_floor(cseed, blood)
		_merge_piece(f, xf, chunk)
		f.free()
		return
	var q: Array = _floor_quad()
	_bin_add(chunk, Kit.floor_material(blood), xf * (q[0] as PackedVector3Array), q[1], q[2])

static func _add_mass(chunk: Dictionary, xf: Transform3D) -> void:
	var q: Array = _floor_quad()
	_bin_add(chunk, Kit.mass_material(), xf * (q[0] as PackedVector3Array), q[1], q[2])

# The plain floor cell: one top quad, UVs in cell space (as the SurfaceTool loop made it before item 82).
static var _quad: Array = []

static func _floor_quad() -> Array:
	if _quad.is_empty():
		var v := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)])
		var n := PackedVector3Array()
		n.resize(v.size())
		n.fill(Vector3.UP)
		var uv := PackedVector2Array()
		for p in v:
			uv.append(Vector2(p.x, p.z))
		_quad = [v, n, uv]
	return _quad

# Item 82: a chunk (or one cell's structure) collects its geometry in a "bin": Material -> [vertices, normals, uvs,
# tangents (PackedFloat32Array, wood only), uv2 (each vertex's cell, Hell's cell fade)], committed once by _commit().
# Before, every kit piece committed its own mesh and SurfaceTool.append_from() read it back per piece.
const _BV := 0
const _BN := 1
const _BUV := 2
const _BT := 3
const _BUV2 := 4

# Appends every MeshInstance3D below `node` (transformed by `base` and the chain of child transforms) to the bin.
# `cell` >= 0 stamps each vertex with its cell (UV2, item 76).
static func _merge_piece(node: Node3D, base: Transform3D, bin: Dictionary, cell := Vector2i(-1, -1)) -> void:
	for child in node.get_children():
		var n3 := child as Node3D
		if n3 == null:
			continue
		var xf := base * n3.transform
		var mi := n3 as MeshInstance3D
		if mi != null:
			if mi.has_meta(&"arrays"):   # a part made with Kit.capture on
				_bin_add_arrays(bin, mi.material_override, mi.get_meta(&"arrays"), xf, cell)
			elif mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					_bin_add_arrays(bin, mi.material_override, mi.mesh.surface_get_arrays(s), xf, cell)
		_merge_piece(n3, xf, bin, cell)

# Mesh arrays (one surface) moved by `xf` into the bin, as SurfaceTool.append_from() moved them: positions by the
# whole transform, normals and tangents by its basis.
static func _bin_add_arrays(bin: Dictionary, mat: Material, arrays: Array, xf: Transform3D, cell := Vector2i(-1, -1)) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:   # never from the kit (no SurfaceTool.index()); expanded to plain triangles
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var v2 := PackedVector3Array()
		var n2 := PackedVector3Array()
		var u2 := PackedVector2Array()
		var t2 := PackedFloat32Array()
		for i in idx:
			v2.append(verts[i])
			if not normals.is_empty():
				n2.append(normals[i])
			if not uvs.is_empty():
				u2.append(uvs[i])
			if not tangents.is_empty():
				t2.append_array(tangents.slice(i * 4, i * 4 + 4))
		verts = v2
		normals = n2
		uvs = u2
		tangents = t2
	var nv := verts.size()
	if normals.size() != nv:
		normals.resize(nv)
		normals.fill(Vector3.UP)
	if uvs.size() != nv:
		uvs.resize(nv)
		uvs.fill(Vector2.ZERO)
	verts = xf * verts
	if xf.basis != Basis.IDENTITY:
		normals = Transform3D(xf.basis, Vector3.ZERO) * normals
		if not tangents.is_empty():
			for i in nv:
				var tv := xf.basis * Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])
				tangents[i * 4] = tv.x
				tangents[i * 4 + 1] = tv.y
				tangents[i * 4 + 2] = tv.z
	_bin_add(bin, mat, verts, normals, uvs, tangents, cell)

static func _bin_add(bin: Dictionary, mat: Material, verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array,
		tangents := PackedFloat32Array(), cell := Vector2i(-1, -1)) -> void:
	var have: Array = bin.get(mat, [])
	if have.is_empty():
		have = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedFloat32Array(), PackedVector2Array()]
		bin[mat] = have
	# packed arrays are copy-on-write values: take each out (then the bin's copy is the only owner and the append does
	# not copy it), append, put it back. Appending to `have[i] as PackedVector3Array` changed a copy and lost the data.
	var v: PackedVector3Array = have[_BV]
	var n: PackedVector3Array = have[_BN]
	var u: PackedVector2Array = have[_BUV]
	var tg: PackedFloat32Array = have[_BT]
	var u2: PackedVector2Array = have[_BUV2]
	have[_BV] = PackedVector3Array()
	have[_BN] = PackedVector3Array()
	have[_BUV] = PackedVector2Array()
	have[_BT] = PackedFloat32Array()
	have[_BUV2] = PackedVector2Array()
	v.append_array(verts)
	n.append_array(normals)
	u.append_array(uvs)
	tg.append_array(tangents)
	if cell.x >= 0:
		var stamp := PackedVector2Array()
		stamp.resize(verts.size())
		stamp.fill(Vector2(cell))
		u2.append_array(stamp)
	have[_BV] = v
	have[_BN] = n
	have[_BUV] = u
	have[_BT] = tg
	have[_BUV2] = u2

# ---------------------------------------------------------------------------------------------------------
# Cell fade (item 76)

const CELL_FADE_SHADERS: Array[Shader] = [Kit.SH_STONE, Kit.SH_PROP]
static var _cell_fade_shaders := {}   # opaque Shader -> its REMAKE_CELL_FADE variant
static var _cell_fade_twins := {}     # opaque ShaderMaterial -> its cell-fade twin
static var _cell_fade_img: Image
static var _cell_fade_tex: ImageTexture

# The 112 x 112 R8 map of every cell's fade (0 opaque .. 255 faded to cell_fade_alpha), shared by all twins.
static func cell_fade_texture() -> ImageTexture:
	if _cell_fade_tex == null:
		_cell_fade_img = Image.create_empty(GRID, GRID, false, Image.FORMAT_R8)
		_cell_fade_tex = ImageTexture.create_from_image(_cell_fade_img)
	return _cell_fade_tex

static func set_cell_fades(bytes: PackedByteArray) -> void:
	var tex := cell_fade_texture()
	if bytes.size() != GRID * GRID:
		return
	_cell_fade_img.set_data(GRID, GRID, false, Image.FORMAT_R8, bytes)
	tex.update(_cell_fade_img)

# The twin of an opaque stone or prop material that fades per cell; any other material comes back as it is.
static func cell_fade_twin(mat: Material) -> Material:
	var sm := mat as ShaderMaterial
	if sm == null or not (sm.shader in CELL_FADE_SHADERS):
		return mat
	if _cell_fade_twins.has(sm):
		var hit: ShaderMaterial = _cell_fade_twins[sm]
		return hit
	if not _cell_fade_shaders.has(sm.shader):
		var sh := Shader.new()
		sh.code = sm.shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define REMAKE_CELL_FADE")
		_cell_fade_shaders[sm.shader] = sh
	var twin := ShaderMaterial.new()
	twin.shader = _cell_fade_shaders[sm.shader]
	for p in sm.shader.get_shader_uniform_list():
		var pname: String = (p as Dictionary).get("name", "")
		twin.set_shader_parameter(pname, sm.get_shader_parameter(pname))
	twin.set_shader_parameter("cell_fade_map", cell_fade_texture())
	_cell_fade_twins[sm] = twin
	return twin

# One mesh from a bin, one surface per material. cell_fade (Hell's merged structure, item 76): each surface takes its
# vertices' cells as UV2 and the material's cell-fade twin.
static func _commit(bin: Dictionary, node_name: String, cell_fade := false) -> MeshInstance3D:
	var flows := bin.keys().filter(Kit.moves)
	if not flows.is_empty() and flows.size() < bin.size():   # a mesh of its own, so the still picture can take the rest
		var rest := bin.duplicate()
		var flowing := {}
		for mat in flows:
			flowing[mat] = bin[mat]
			rest.erase(mat)
		var top := _commit(rest, node_name, cell_fade)
		top.add_child(_commit(flowing, "Flowing", cell_fade))
		return top
	var mesh := ArrayMesh.new()
	for mat in bin:
		var have: Array = bin[mat]
		var v: PackedVector3Array = have[_BV]
		if v.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = have[_BN]
		arrays[Mesh.ARRAY_TEX_UV] = have[_BUV]
		var tg: PackedFloat32Array = have[_BT]
		if tg.size() == v.size() * 4:
			arrays[Mesh.ARRAY_TANGENT] = tg
		elif not tg.is_empty():
			push_warning("[Remake] %s: tangents for only part of a surface; dropped" % node_name)
		var m: Material = mat
		if cell_fade:
			var u2: PackedVector2Array = have[_BUV2]
			if u2.size() == v.size():
				arrays[Mesh.ARRAY_TEX_UV2] = u2
				m = cell_fade_twin(mat)
			else:
				push_warning("[Remake] %s: %d vertices, %d cell stamps; this surface will not fade" % [node_name, v.size(), u2.size()])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	return mi

# Merges kit pieces (each with the transform `xfs[i]` inside the cell) into one cell-local MeshInstance3D at
# the cell's north corner and registers it in `walls`.
static func _place_structure(parent: Node3D, walls: Dictionary, cell: Vector2i, pieces: Array, xfs: Array) -> void:
	var bin: Dictionary = {}
	for i in pieces.size():
		var p := pieces[i] as Node3D
		_merge_piece(p, xfs[i] as Transform3D, bin)
		p.free()
	var mi := _commit(bin, "Cell_%d_%d" % [cell.x, cell.y])
	mi.position = Vector3(cell.x, 0.0, cell.y)
	parent.add_child(mi)
	var list: Array[Node3D] = [mi]
	walls[cell] = list

static func _vertex_count(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		n += mesh.surface_get_array_len(s)
	return n

static func _count_instances(node: Node) -> int:
	var n := 1 if node is MeshInstance3D else 0
	for c in node.get_children():
		n += _count_instances(c)
	return n
