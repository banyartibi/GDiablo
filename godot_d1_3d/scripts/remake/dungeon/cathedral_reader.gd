class_name RemakeCathedralReader
extends RefCounted

# Reads Cathedral (L1) level data engine-free (plan 2026-12-06-remake-cathedral, Task 5): l1.til, DevilutionX
# .dun files, and the megatile ids behind a live 112x112 piece grid. The structure table is
# RemakeCathedralTiles. Piece grid layout: index = y * 112 + x; megatile (i, j) owns pieces
# (16 + 2i .. 17 + 2i, 16 + 2j .. 17 + 2j), quadrant q = (y - 16 - 2j) * 2 + (x - 16 - 2i).

const RemakeCathedralTiles = preload("res://scripts/remake/dungeon/cathedral_tiles.gd")

const GRID := 112
const MEGA := 40
const ORIGIN := 16
const FIXTURE_DIR := "../DevilutionX/test/fixtures/diablo/"

static func _u16(bytes: PackedByteArray, at: int) -> int:
	return bytes[at] | (bytes[at + 1] << 8)

# l1.til: 4 little-endian uint16 piece indices (0-based, micro1..4) per megatile; megatile id n is row n - 1.
static func parse_til(bytes: PackedByteArray) -> PackedInt32Array:
	var n := bytes.size() / 2
	var out := PackedInt32Array()
	out.resize(n)
	for i in n:
		out[i] = _u16(bytes, i * 2)
	return out

# .dun: uint16 w, h, then w*h uint16 megatile ids row-major (x fastest), 0 = keep. Anything after is ignored.
static func parse_dun(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 4:
		return {"size": Vector2i.ZERO, "tiles": PackedInt32Array()}
	var w := _u16(bytes, 0)
	var h := _u16(bytes, 2)
	var count := mini(w * h, (bytes.size() - 4) / 2)
	var tiles := PackedInt32Array()
	tiles.resize(w * h)
	for i in count:
		tiles[i] = _u16(bytes, 4 + i * 2)
	return {"size": Vector2i(w, h), "tiles": tiles}

# Megatile ids of the 40x40 block (index j * 40 + i). The engine rewrites pieces after generation (shadows,
# opened doors), so a block that matches no til row exactly keeps previous[k] when given, else the best
# 3-of-4 match, else 0.
static func decode_megatiles(piece_grid: PackedInt32Array, til: PackedInt32Array, previous: PackedInt32Array = PackedInt32Array()) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(MEGA * MEGA)
	if piece_grid.size() < GRID * GRID:
		return out
	var rows := til.size() / 4
	var exact: Dictionary = {}
	for r in range(rows - 1, -1, -1):  # the lowest id wins a duplicate tuple
		exact[_key(til[r * 4], til[r * 4 + 1], til[r * 4 + 2], til[r * 4 + 3])] = r + 1
	for j in MEGA:
		for i in MEGA:
			var k := j * MEGA + i
			var base := (ORIGIN + 2 * j) * GRID + ORIGIN + 2 * i
			var p0 := piece_grid[base]
			var p1 := piece_grid[base + 1]
			var p2 := piece_grid[base + GRID]
			var p3 := piece_grid[base + GRID + 1]
			var hit: int = int(exact.get(_key(p0, p1, p2, p3), 0))
			if hit == 0:
				if previous.size() == MEGA * MEGA and previous[k] != 0:
					hit = previous[k]
				else:
					hit = _best_three_of_four(til, rows, p0, p1, p2, p3)
			out[k] = hit
	return out

static func _key(a: int, b: int, c: int, d: int) -> int:
	return (a << 48) | (b << 32) | (c << 16) | d

# The row with the most matching quadrants, at least 3; on a tie the first (lowest id) row wins.
static func _best_three_of_four(til: PackedInt32Array, rows: int, p0: int, p1: int, p2: int, p3: int) -> int:
	var best := 0
	var best_m := 2
	for r in rows:
		var m := 0
		m += 1 if til[r * 4] == p0 else 0
		m += 1 if til[r * 4 + 1] == p1 else 0
		m += 1 if til[r * 4 + 2] == p2 else 0
		m += 1 if til[r * 4 + 3] == p3 else 0
		if m > best_m:
			best_m = m
			best = r + 1
	return best

static func _void_cell() -> Dictionary:
	return {"floor": &"void"}

# 112x112 cells (index y * 112 + x): the quadrant dictionary of the megatile covering each cell; cells outside
# the 80x80 block, megatile 0 and ids without a table row are {"floor": &"void"}.
static func cell_structure(megatiles: PackedInt32Array) -> Array:
	var out: Array = []
	out.resize(GRID * GRID)
	for c in out.size():
		out[c] = _void_cell()
	if megatiles.size() < MEGA * MEGA:
		return out
	var cell_table: Dictionary = RemakeCathedralTiles.CELL
	for j in MEGA:
		for i in MEGA:
			var id := megatiles[j * MEGA + i]
			if not cell_table.has(id):
				continue
			var quads: Array = cell_table[id]
			for q in 4:
				var x := ORIGIN + 2 * i + (q & 1)
				var y := ORIGIN + 2 * j + (q >> 1)
				out[y * GRID + x] = quads[q]
	var breach := megatiles.find(RemakeCathedralTiles.BREACH)
	if breach >= 0:
		_fill_with_earth(out, Vector2i(breach % MEGA, breach / MEGA) + RemakeCathedralTiles.BLOCK.position, RemakeCathedralTiles.BLOCK.size)
	return out

# Plan item 158: the block round the way to the Dark Passage is solid. Its megatiles alone do not say so; they are the same as elsewhere.
static func _fill_with_earth(out: Array, from: Vector2i, megas: Vector2i) -> void:
	for y in range(ORIGIN + 2 * from.y, ORIGIN + 2 * (from.y + megas.y)):
		for x in range(ORIGIN + 2 * from.x, ORIGIN + 2 * (from.x + megas.x)):
			if out[y * GRID + x].get("floor", &"") == &"void":
				out[y * GRID + x] = (out[y * GRID + x] as Dictionary).merged({"earth": true})

# Megatile ids of a DevilutionX test fixture: a bare name like "1-2588" (looked up in FIXTURE_DIR next to the
# Godot project) or an absolute .dun path. 40x40, 0 = keep. Empty when unreadable.
static func fixture_megatiles(path: String) -> PackedInt32Array:
	var full := path
	if not path.is_absolute_path():
		full = ProjectSettings.globalize_path("res://").path_join(FIXTURE_DIR + path + ".dun").simplify_path()
	var bytes := FileAccess.get_file_as_bytes(full)
	if bytes.is_empty():
		return PackedInt32Array()
	var dun := parse_dun(bytes)
	return dun["tiles"] as PackedInt32Array
