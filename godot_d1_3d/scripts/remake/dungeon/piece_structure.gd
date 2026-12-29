class_name RemakePieceStructure
extends RefCounted

# Theme-agnostic level structure from the engine's own piece data (spec 2026-12-13-remake-catacombs-design.md):
# instead of a hand-written megatile table per theme, each cell's structure is read off its piece in the
# player's <theme>.min (which micro-tiles the piece draws) and <theme>.sol (whether the engine walks on it),
# both read at runtime through get_asset_bytes (Rule #12: nothing is stored).
#
# A piece is a column of micro-tiles in two halves, top row first, the last row the floor. The left half above
# the floor is the wall along the cell's x-min edge (RemakeCathedralKit.Edge.NW, key "nw"), the right half the
# wall along its y-min edge (Edge.NE, key "ne"). Per cell, with `solid` = .sol bit 0:
#   a filled half, solid piece     -> a wall on that edge (a single filled micro-tile row: a low fence)
#   a filled half, walkable piece  -> an opening on that edge (an arch: the engine lets the hero through)
#   solid piece, no filled half    -> fill (void): nothing to draw
#   walkable piece, no filled half -> plain floor
# So a cell blocks in the structure exactly when the engine says it is solid, and the builder's walkability gate
# (RemakeCathedralLevelBuilder.verify_walkability) holds by construction except where a piece's data disagrees.
# The output is the per-cell dictionary RemakeCathedralLevelBuilder takes: {"nw", "ne", "column", "floor"}.

const GRID := 112
const SOLID_BIT := 1

# Pieces the engine calls solid because of what stands on them (plan item 112): theme -> piece -> what is different in its cell. The
# Catacombs' two scaffolds are four wall pieces long (drlg_l2.cpp BIG3, always as 417 419 413 415, and BIG4, 421 422 425 426) with their
# feet in the cells before them; the one filled row beside the first wall piece is the scaffold's top, not a fence.
const STANDS := {"floor": &"stone", "object": true}
const THRONE := {"wall_thing": &"throne_demon", "wall_variant": &"plain"}
const PLAIN := {"wall_variant": &"plain"}
const MASK := {"mask": true}                   # a demon's mask hangs under the frieze
const WINGED := {"wall_thing": &"winged_demon", "wall_variant": &"plain"}           # the raised arm is at the pier
const WINGED_LEFT := {"wall_thing": &"winged_demon_left", "wall_variant": &"plain"}
const ROCKS := {"nw": &"", "ne": &"", "floor": &"stone", "object": true, "stands": &"crypt_rocks", "stands_at": Vector2(1.1, 0.95)}
const POUR := {"stands": &"lava_pour", "stands_at": Vector2.ZERO}   # on the pillar, which stands on the cell's corner
const BONES := {"nw": &"", "ne": &"", "floor": &"stone", "tusks": 2}
const BONE_SPIKE := {"nw": &"", "ne": &"", "floor": &"stone", "tusks": 1}
const THINGS := {&"catacombs": {
	417: {"ne": &""}, 419: {"wall_thing": &"broken_scaffold"}, 414: STANDS, 416: STANDS, 420: STANDS,
	421: {"nw": &""}, 422: {"wall_thing": &"scaffold"}, 424: STANDS, 427: STANDS, 428: STANDS},
	# The Crypt (plan item 114): thrones and winged statues at the walls (megatiles 199 to 202), a throne's step (605, 609), stones that came
	# down (155, 160, 169 to 171), pillars lava runs down (148, 161) and broken ones (160, 192). Without this the solid floor pieces,
	# which have the lava's own flags, were drawn as one-cell pools of it.
	&"crypt": {251: MASK, 263: MASK, 532: MASK, 549: MASK, 551: MASK, 602: THRONE, 604: PLAIN, 605: STANDS, 606: THRONE, 607: PLAIN, 609: STANDS, 610: WINGED_LEFT, 614: WINGED,
	464: STANDS, 480: STANDS, 512: ROCKS, 513: STANDS, 515: STANDS, 516: ROCKS, 517: STANDS, 519: STANDS, 520: ROCKS, 523: STANDS,
	434: POUR, 483: POUR, 479: {"nw": &"", "ne": &"", "floor": &"stone", "object": true, "stands": &"lava_stump"},
	575: {"nw": &"", "ne": &"", "floor": &"stone", "object": true, "stands": &"pillar_stump"}},
	# Hell's free-standing bones (megatiles 95 to 97). By the rule for lone pieces (_hell_tusks()) they were bits of wall wherever
	# two of them touch or one a wall (plan item 131, owner 2026-12-27).
	&"hell": {304: BONES, 308: BONES, 314: BONE_SPIKE}}

# The Catacombs' arcades (plan item 118): the piece beside a column in which an arch begins -> the edge it runs along. It reaches over this
# cell and the two after it to the next column or wall. The engine draws those two from a picture of its own
# (drlg_l2.cpp InitDungeonPieces(), objects.cpp ObjL2Special()), so they are plain floor in the map.
const ARCADES := {131: "arcade_nw", 134: "arcade_ne", 138: "arcade_ne"}
const ARCADE_CELLS := 3

# <theme>.min: `blocks` little-endian uint16 per piece (10 for Cathedral, Catacombs and Caves, 16 for Town and
# Hell); a micro-tile is empty when its low 12 bits are 0. Returns two bytes per piece (0-based piece index p):
# [2p] the left half's filled rows above the floor, [2p + 1] the right half's.
static func parse_min(bytes: PackedByteArray, blocks: int) -> PackedByteArray:
	var out := PackedByteArray()
	if blocks < 4 or blocks % 2 != 0:
		return out
	var per := blocks * 2
	var n := bytes.size() / per
	out.resize(n * 2)
	var rows := blocks / 2
	for p in n:
		var base := p * per
		var l := 0
		var r := 0
		for row in rows - 1:   # every row but the last, the floor
			var lo := bytes.decode_u16(base + row * 4) & 0xfff
			var ro := bytes.decode_u16(base + row * 4 + 2) & 0xfff
			if lo != 0:
				l += 1
			if ro != 0:
				r += 1
		out[p * 2] = l
		out[p * 2 + 1] = r
	return out

# <theme>.sol: one flag byte per piece (bit 0 solid, bit 1 blocks light, bit 2 blocks missiles).
# DevilutionX corrects a few pieces right after loading a level's .sol (gendung.cpp LoadLevelSOLData); the raw file
# read from the MPQ lacks those fixes. Item 82 (2026-12-21): without them Hell's piece 210, walkable to the engine,
# was drawn as a one-cell lava pool and counted as a walkability mismatch (the "2 mismatches" of every Hell build).
# Mirrors the two "incorrectly marked as being solid" fixes (Hell, Crypt), which only make a cell walkable. The Caves'
# fixes are left out on purpose: 481 / 487 (fences made solid) would turn the arches drawn there into fences, a look
# change nobody has checked yet, and 170 (BlockMissile) only matters to the engine's renderer. Returns a copy.
static func engine_sol(theme: StringName, raw: PackedByteArray) -> PackedByteArray:
	var sol := raw.duplicate()
	match theme:
		&"hell":    # "Tile is incorrectly marked as being solid"
			if 210 < sol.size():
				sol[210] = 0
		&"crypt":   # the same fix for Hellfire's Crypt
			if 142 < sol.size():
				sol[142] = 0
	return sol

static func is_solid(sol: PackedByteArray, piece: int) -> bool:
	return piece >= 0 and piece < sol.size() and (sol[piece] & SOLID_BIT) != 0

static func _edge(filled: int, solid: bool) -> StringName:
	if filled <= 0:
		return &""
	if not solid:
		return &"arch"
	return &"fence" if filled == 1 else &"wall"

# One cell from its 0-based piece index. Unknown pieces (outside the .min) are void when solid, floor otherwise.
# Caves (spec 2026-12-13-remake-caves-design.md): a solid piece with no filled half that blocks neither light nor
# missiles (.sol exactly bit 0) is a liquid the hero cannot cross but can see and shoot over: the Caves' lava. With
# `liquid` set (&"lava" / &"water") such a cell gets that floor kind instead of void.
const LIGHT_MISSILE_BITS := 6
static func is_liquid(sol: PackedByteArray, piece: int) -> bool:
	return is_solid(sol, piece) and (sol[piece] & LIGHT_MISSILE_BITS) == 0

# fill_liquid (Hell): every solid piece with no filled half is that liquid, whatever its light/missile bits: the
# original draws Hell's solid mass as a blood-red lava sea.
static func classify(piece: int, heights: PackedByteArray, sol: PackedByteArray, floor_kind: StringName = &"stone", liquid: StringName = &"", fill_liquid: bool = false) -> Dictionary:
	var solid := is_solid(sol, piece)
	var l := 0
	var r := 0
	if piece >= 0 and piece * 2 + 1 < heights.size():
		l = heights[piece * 2]
		r = heights[piece * 2 + 1]
	var nw := _edge(l, solid)
	var ne := _edge(r, solid)
	var fl := floor_kind
	if solid and nw == &"" and ne == &"":
		fl = liquid if liquid != &"" and (fill_liquid or is_liquid(sol, piece)) else &"void"
	return {"nw": nw, "ne": ne, "column": false, "floor": fl}

# 112 x 112 cells (index y * 112 + x) from the live piece grid (get_dungeon_grid, 0-based piece per cell; a value
# below 0 is outside the map). `stairs` maps Vector2i cells to &"stairs_down" / &"stairs_up" (from the engine's
# level triggers); those cells take that floor kind. A wall end with no wall on either side along its run is a pier
# (`column`), not a one-cell stub, when `piers` is on. `doors` maps cells to the edge (&"nw" / &"ne") the engine's door
# objects hang on: whatever piece lies there now, all that follows sees a shut door, a piece of the wall, and the cell comes
# out as &"door". An open one is a gap, and the short wall between two of them became a pair of columns (plan item 118).
static func cell_structure(piece_grid: PackedInt32Array, heights: PackedByteArray, sol: PackedByteArray, stairs: Dictionary = {}, piers: bool = true, caps: bool = false, liquid: StringName = &"", fill_liquid: bool = false, posts: bool = false, things: Dictionary = {}, doors: Dictionary = {}) -> Array:
	var out: Array = []
	out.resize(GRID * GRID)
	for i in out.size():
		var piece := piece_grid[i] if i < piece_grid.size() else -1
		out[i] = classify(piece, heights, sol, &"stone", liquid, fill_liquid) if piece >= 0 else {"nw": &"", "ne": &"", "column": false, "floor": &"void"}
		if things.has(piece):
			(out[i] as Dictionary).merge(things[piece], true)
		if caps and ARCADES.has(piece):
			(out[i] as Dictionary).merge({"nw": &"", "ne": &""}, true)
	if not doors.is_empty():
		var wall := range(sol.size()).find_custom(func(p: int) -> bool: return is_solid(sol, p))
		piece_grid = piece_grid.duplicate()
		for c: Vector2i in doors:
			piece_grid[c.y * GRID + c.x] = wall
			out[c.y * GRID + c.x] = {"nw": &"", "ne": &"", "column": false, "floor": &"stone"}
			(out[c.y * GRID + c.x] as Dictionary)[String(doors[c])] = &"wall"
	for c in stairs:
		var cell: Vector2i = c
		if cell.x >= 0 and cell.y >= 0 and cell.x < GRID and cell.y < GRID:
			var d: Dictionary = out[cell.y * GRID + cell.x]
			d["floor"] = stairs[c]
			d["nw"] = &""
			d["ne"] = &""
	_bury_fill(out, piece_grid, sol, liquid if fill_liquid else &"")
	if piers:
		_mark_piers(out)
	_prune_arches(out, fill_liquid)
	if fill_liquid:   # Hell (item 80): lone pieces become bone tusks, walls end flush on a bone column
		_hell_tusks(out, piece_grid, sol)
		_trim_overhangs(out, piece_grid, sol, "cap", false)
	elif caps:   # the Catacombs: one round column on the corner
		_prune_loose_arches(out)
		_trim_overhangs(out, piece_grid, sol, "cap", true)
	elif posts:   # the Crypt: a pier of the wall's own stone closes the corner
		_trim_overhangs(out, piece_grid, sol, "post", true)
	if caps or fill_liquid:
		_mark_caps(out)
	if caps:
		_mark_arcades(out, piece_grid, sol)
	if fill_liquid and liquid != &"":
		_flood_bare_solid(out, piece_grid, sol, liquid)
	for c: Vector2i in doors:
		(out[c.y * GRID + c.x] as Dictionary)[String(doors[c])] = &"door"
	return out

# "arcade_nw" / "arcade_ne": which third of the arch (RemakeCathedralKit.build_arcade()) spans the cell.
static func _mark_arcades(cells: Array, piece_grid: PackedInt32Array, sol: PackedByteArray) -> void:
	for i in mini(cells.size(), piece_grid.size()):
		if not ARCADES.has(piece_grid[i]):
			continue
		var key: String = ARCADES[piece_grid[i]]
		var at := Vector2i(i % GRID, i / GRID)
		for part in ARCADE_CELLS:
			var c := at + (Vector2i(0, part) if key == "arcade_nw" else Vector2i(part, 0))
			if c.x >= GRID or c.y >= GRID or is_solid(sol, piece_grid[c.y * GRID + c.x]):
				break
			(cells[c.y * GRID + c.x] as Dictionary)[key] = part

# Hell: a solid cell left with no wall, column or liquid after the rules above (a stub was dropped, a fill piece sat
# next to the floor) is part of the lava sea too, within LIQUID_KEEP of walkable floor; void past that.
static func _flood_bare_solid(cells: Array, piece_grid: PackedInt32Array, sol: PackedByteArray, liquid: StringName) -> void:
	var open := PackedByteArray()
	open.resize(GRID * GRID)
	for i in open.size():
		var p := piece_grid[i] if i < piece_grid.size() else -1
		open[i] = 1 if p >= 0 and not is_solid(sol, p) else 0
	var dist := _open_distance(open, HELL_LIQUID_KEEP)
	for y in GRID:
		for x in GRID:
			var i := y * GRID + x
			var p := piece_grid[i] if i < piece_grid.size() else -1
			if p < 0 or not is_solid(sol, p):
				continue
			var c: Dictionary = cells[i]
			var f: StringName = c.get("floor", &"void")
			if c.get("nw", &"") != &"" or c.get("ne", &"") != &"" or bool(c.get("column", false)) or bool(c.get("cap", false)) \
					or int(c.get("tusks", 0)) > 0:
				continue
			if f == liquid or f == &"stairs_down" or f == &"stairs_up":
				continue
			c["floor"] = liquid if dist[i] <= HELL_LIQUID_KEEP else &"void"

# Hell (plan item 80, owner 2026-12-16): the original draws its lone solid pieces as bone tusks breaking out of the
# floor, not as walls: the tall clusters (pieces 304 / 308) came out as piers (the old demon totems) and the knee-high
# spikes (piece 314) as one-cell fences standing on the path. A pier, or a solid cell whose every edge is a lone
# segment (no other wall touches either end), loses its edges and carries `tusks` instead: 2 a tall cluster (a pier
# or a full-height wall), 1 a small spike (a fence). Walkable cells never get tusks (their lone halves are already
# dropped by _prune_arches). The builder counts tusks as blocking, so the walkability gate is unchanged.
static func _hell_tusks(cells: Array, piece_grid: PackedInt32Array, sol: PackedByteArray) -> void:
	var lone: Array = []
	for y in GRID:
		for x in GRID:
			var i := y * GRID + x
			var c: Dictionary = cells[i]
			var p := piece_grid[i] if i < piece_grid.size() else -1
			if not is_solid(sol, p):
				continue
			if bool(c.get("column", false)):
				lone.append([i, 2])
				continue
			var kinds: Array = []
			var all_lone := true
			var own := int(c.get("nw", &"") != &"") + int(c.get("ne", &"") != &"")   # both edges meet at the north corner
			for key in ["nw", "ne"]:
				var k: StringName = c.get(key, &"")
				if k == &"":
					continue
				if k != &"wall" and k != &"fence":
					all_lone = false
					break
				kinds.append(k)
				var a := Vector2i(x, y)
				var b := a + (Vector2i(0, 1) if key == "nw" else Vector2i(1, 0))
				if _corner_degree(cells, a) > own or _corner_degree(cells, b) > 1:
					all_lone = false
			if all_lone and not kinds.is_empty():
				lone.append([i, 2 if kinds.has(&"wall") else 1])
	for l in lone:   # after the scan: a cell's change must not decide its neighbour's
		var c: Dictionary = cells[int(l[0])]
		c["nw"] = &""
		c["ne"] = &""
		c["column"] = false
		c["tusks"] = int(l[1])

# Wall segments meeting at corner point v (the north corner of cell v): a cell's "nw" edge runs from its north corner
# along +y, its "ne" edge along +x.
static func _corner_degree(cells: Array, v: Vector2i) -> int:
	var n := 0
	var kinds := [&"wall", &"fence", &"arch", &"door", &"wall_tall"]
	if _edge_is(cells, v.x, v.y, "nw", kinds):
		n += 1
	if _edge_is(cells, v.x, v.y, "ne", kinds):
		n += 1
	if _edge_is(cells, v.x, v.y - 1, "nw", kinds):
		n += 1
	if _edge_is(cells, v.x - 1, v.y, "ne", kinds):
		n += 1
	return n

# Hell (plan item 80): at a convex corner the engine's corner piece carries walls on both of its back edges, so where
# a wall run turns, each run overshot the junction by one cell ("wall ends overhang both ways", owner 2026-12-16). A
# wall or fence segment with one free end whose other end is a junction of three or more segments is such an overhang
# and is dropped. A solid cell left with no edge keeps a `cap` (the bone column on its north corner, the junction):
# the builder draws a column there, and the cell stays out of the lava flood and the walkability gate (neutral).
# The Catacombs' and the Crypt's corner pieces are the same (2026-12-23): there `every_corner` gets its `mark`, a round
# column ("cap") or the pier on the corner's square ("post"), also where a wall goes on from it.
static func _trim_overhangs(cells: Array, piece_grid: PackedInt32Array, sol: PackedByteArray, mark: String, every_corner: bool) -> void:
	var drop: Array = []
	for y in GRID:
		for x in GRID:
			var c: Dictionary = cells[y * GRID + x]
			for key in ["nw", "ne"]:
				var k: StringName = c.get(key, &"")
				if k != &"wall" and k != &"fence":
					continue
				var a := Vector2i(x, y)
				var b := a + (Vector2i(0, 1) if key == "nw" else Vector2i(1, 0))
				var da := _corner_degree(cells, a)
				var db := _corner_degree(cells, b)
				if (da == 1 and db >= 3) or (db == 1 and da >= 3):
					drop.append([y * GRID + x, key])
	for d in drop:
		(cells[int(d[0])] as Dictionary)[d[1]] = &""
	for d in drop:
		var i := int(d[0])
		var c: Dictionary = cells[i]
		var p := piece_grid[i] if i < piece_grid.size() else -1
		var bare: bool = c.get("nw", &"") == &"" and c.get("ne", &"") == &""
		if (bare or every_corner) and is_solid(sol, p):
			c[mark] = true

# An opening is a way between two walls: one that ends in the open, with no pier there, is a corner piece's stub.
static func _prune_loose_arches(cells: Array) -> void:
	var found := true
	while found:
		found = false
		for y in GRID:
			for x in GRID:
				var c: Dictionary = cells[y * GRID + x]
				for key in ["nw", "ne"]:
					if c.get(key, &"") != &"arch":
						continue
					for v: Vector2i in [Vector2i(x, y), Vector2i(x, y) + (Vector2i(0, 1) if key == "nw" else Vector2i(1, 0))]:
						var pier := v.x < GRID and v.y < GRID and bool((cells[v.y * GRID + v.x] as Dictionary).get("column", false))
						if not pier and _corner_degree(cells, v) == 1:
							c[key] = &""
							found = true
							break

# Round columns where a wall run ends and at corners (the Catacombs, owner 2026-12-13): "cap" on the cell whose north
# corner is the run's end point. A cap does not block (the builder draws a column but walkability is the walls').
static func _mark_caps(cells: Array) -> void:
	var caps: Array[Vector2i] = []
	for y in GRID:
		for x in GRID:
			var nw := _wall_at(cells, x, y, "nw")
			var ne := _wall_at(cells, x, y, "ne")
			if nw and ne:
				caps.append(Vector2i(x, y))
			if nw:
				if not _wall_at(cells, x, y - 1, "nw") and not _wall_at(cells, x - 1, y, "ne") and not _wall_at(cells, x, y, "ne"):
					caps.append(Vector2i(x, y))
				if not _wall_at(cells, x, y + 1, "nw") and not _wall_at(cells, x, y + 1, "ne") and not _wall_at(cells, x - 1, y + 1, "ne"):
					caps.append(Vector2i(x, y + 1))
			if ne:
				if not _wall_at(cells, x - 1, y, "ne") and not _wall_at(cells, x, y - 1, "nw") and not _wall_at(cells, x, y, "nw"):
					caps.append(Vector2i(x, y))
				if not _wall_at(cells, x + 1, y, "ne") and not _wall_at(cells, x + 1, y, "nw") and not _wall_at(cells, x + 1, y - 1, "nw"):
					caps.append(Vector2i(x + 1, y))
	for c in caps:
		if c.x >= 0 and c.y >= 0 and c.x < GRID and c.y < GRID:
			var d: Dictionary = cells[c.y * GRID + c.x]
			if not bool(d.get("column", false)):
				d["cap"] = true

static func _edge_is(cells: Array, x: int, y: int, key: String, kinds: Array) -> bool:
	if x < 0 or y < 0 or x >= GRID or y >= GRID:
		return false
	return kinds.has((cells[y * GRID + x] as Dictionary).get(key, &""))

# A walkable piece with a filled half is not always a doorway: in the Catacombs the pieces round a column or in front
# of a tall wall also draw over walkable cells. An opening is an arch only where a wall (or a door) continues along the
# same edge on at least one side; otherwise the edge is left open (the first in-game capture showed free-standing
# arches round the level 5 columns).
# both_sides (Hell): an opening needs the wall on BOTH sides; Hell's pieces draw bone decor over open floor, which made
# free-standing rib "A-frames" in the 2026-12-13 capture.
static func _prune_arches(cells: Array, both_sides: bool = false) -> void:
	var solid_kinds := [&"wall", &"fence", &"door"]
	for y in GRID:
		for x in GRID:
			var c: Dictionary = cells[y * GRID + x]
			if c.get("nw", &"") == &"arch":
				var a := _edge_is(cells, x, y - 1, "nw", solid_kinds)
				var b := _edge_is(cells, x, y + 1, "nw", solid_kinds)
				if not ((a and b) if both_sides else (a or b)):
					c["nw"] = &""
			if c.get("ne", &"") == &"arch":
				var a := _edge_is(cells, x - 1, y, "ne", solid_kinds)
				var b := _edge_is(cells, x + 1, y, "ne", solid_kinds)
				if not ((a and b) if both_sides else (a or b)):
					c["ne"] = &""

const LIQUID_KEEP := 3
const HELL_LIQUID_KEEP := 16   # Hell's fenced lava blocks are wide; the original shows them whole (2026-12-13 dump)

# Chebyshev distance of every cell to the nearest walkable cell (multi-source BFS over the 8 neighbours), capped at cap.
static func _open_distance(open: PackedByteArray, cap: int) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(GRID * GRID)
	dist.fill(cap + 1)
	var q := PackedInt32Array()
	for i in open.size():
		if open[i] != 0:
			dist[i] = 0
			q.append(i)
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		var d := dist[i]
		if d >= cap:
			continue
		var x := i % GRID
		var y := i / GRID
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var nx: int = x + dx
				var ny: int = y + dy
				if nx < 0 or ny < 0 or nx >= GRID or ny >= GRID:
					continue
				var j := ny * GRID + nx
				if dist[j] > d + 1:
					dist[j] = d + 1
					q.append(j)
	return dist

static func _open_within(open: PackedByteArray, x: int, y: int, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var nx := x + dx
			var ny := y + dy
			if nx >= 0 and ny >= 0 and nx < GRID and ny < GRID and open[ny * GRID + nx] != 0:
				return true
	return false

# The Catacombs draw the solid mass between rooms as wall pieces too (their halves are filled), so a solid cell none
# of whose eight neighbours is walkable is buried rock: drawn as void (the first capture had ~10,000 wall cells and a
# 25 s build on level 5 before this).
# Where something stands on the floor (THINGS) there is a floor: the wall behind it is seen.
# bury_as (Hell): a buried cell within LIQUID_KEEP of walkable floor becomes that liquid instead of void: the original
# draws Hell's solid mass (wall pieces included) as the blood-red sea seen past the fences.
static func _bury_fill(cells: Array, piece_grid: PackedInt32Array, sol: PackedByteArray, bury_as: StringName = &"") -> void:
	var open := PackedByteArray()
	open.resize(GRID * GRID)
	for i in open.size():
		var p := piece_grid[i] if i < piece_grid.size() else -1
		open[i] = 1 if (p >= 0 and not is_solid(sol, p)) or bool((cells[i] as Dictionary).get("object", false)) else 0
	var keep_r := HELL_LIQUID_KEEP if bury_as != &"" else LIQUID_KEEP
	var dist := _open_distance(open, keep_r)
	for y in GRID:
		for x in GRID:
			var i := y * GRID + x
			if open[i] != 0:
				continue
			var fk: StringName = (cells[i] as Dictionary).get("floor", &"void")
			if fk == &"lava" or fk == &"water":
				# a liquid is seen across: kept within LIQUID_KEEP cells of walkable floor, void past that (a Hell lava
				# sea would otherwise fill the whole map with cells nobody sees)
				if dist[i] > keep_r:
					cells[i] = {"nw": &"", "ne": &"", "column": false, "floor": &"void"}
				continue
			var near := false
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var nx: int = x + dx
					var ny: int = y + dy
					if nx >= 0 and ny >= 0 and nx < GRID and ny < GRID and open[ny * GRID + nx] != 0:
						near = true
			if not near:
				var keep := bury_as != &"" and dist[i] <= keep_r
				cells[i] = {"nw": &"", "ne": &"", "column": false, "floor": bury_as if keep else &"void"}

static func _wall_at(cells: Array, x: int, y: int, key: String) -> bool:
	if x < 0 or y < 0 or x >= GRID or y >= GRID:
		return false
	var w: StringName = (cells[y * GRID + x] as Dictionary).get(key, &"")
	return w == &"wall" or w == &"fence"

# A solid cell with walls on both edges: when neither runs on (no "nw" wall above or below it along y, no "ne" wall
# left or right of it along x) it is a free-standing pier, drawn as a column; when only one runs on, the other is a
# one-cell stub and is dropped; when both run on it is a corner and keeps both.
static func _mark_piers(cells: Array) -> void:
	for y in GRID:
		for x in GRID:
			var c: Dictionary = cells[y * GRID + x]
			if not (_wall_at(cells, x, y, "nw") and _wall_at(cells, x, y, "ne")):
				continue
			var nw_runs := _wall_at(cells, x, y - 1, "nw") or _wall_at(cells, x, y + 1, "nw")
			var ne_runs := _wall_at(cells, x - 1, y, "ne") or _wall_at(cells, x + 1, y, "ne")
			if not nw_runs and not ne_runs:
				c["nw"] = &""
				c["ne"] = &""
				c["column"] = true
			elif not nw_runs:
				c["nw"] = &""   # a one-cell stub off a wall that runs along x (the Catacombs' fill pieces have both
			elif not ne_runs:   # halves filled, so a room's near walls grew a comb of stubs; 2026-12-13 capture)
				c["ne"] = &""
