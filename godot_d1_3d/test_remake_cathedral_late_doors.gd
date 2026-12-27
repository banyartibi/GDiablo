extends SceneTree

# Plan item 47 (Cathedral, levels 1-4): the Remake Cathedral takes its doors from the piece grid's megatiles. A grid
# change on the same level used to be taken as "a door opened": the view re-decoded the megatiles and kept the live
# layer. A layer built from a grid read before the level was final therefore kept a missing door until G rebuilt it.
# The view now rebuilds when the fresh grid has a door edge the layer was built without, and a door object with no
# leaf under it makes the view re-read the grid. Engine-free: a synthetic l1.til, no MPQ data.

const View = preload("res://scripts/native_25d_view.gd")
const Reader = preload("res://scripts/remake/dungeon/cathedral_reader.gd")

var failed := false

func _check(label: String, cond: bool) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		failed = true

# A til whose row r (megatile r + 1) holds the unique pieces 4r .. 4r + 3, so every block decodes exactly.
func _til(rows: int) -> PackedInt32Array:
	var t := PackedInt32Array()
	t.resize(rows * 4)
	for i in t.size():
		t[i] = i
	return t

# A 112 x 112 piece grid: every 2 x 2 block of the 80 x 80 area is `fill`, except the blocks in `at` (Vector2i -> id).
func _grid(fill: int, at: Dictionary) -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(112 * 112)
	g.fill(-1)
	for j in 40:
		for i in 40:
			var id: int = at.get(Vector2i(i, j), fill)
			var base := (16 + 2 * j) * 112 + 16 + 2 * i
			g[base] = (id - 1) * 4
			g[base + 1] = (id - 1) * 4 + 1
			g[base + 112] = (id - 1) * 4 + 2
			g[base + 113] = (id - 1) * 4 + 3
	return g

func _initialize() -> void:
	var til := _til(200)
	var door_block := Vector2i(5, 7)
	# megatile 25 (VDoor): the L door sits on the q2 cell's nw edge -> cell (16 + 2i, 16 + 2j + 1)
	var door_cell := Vector2i(16 + 2 * door_block.x, 16 + 2 * door_block.y + 1)
	var early := Reader.decode_megatiles(_grid(13, {}), til)                    # all floor: the door not in yet
	var final := Reader.decode_megatiles(_grid(13, {door_block: 25}), til)      # the level as it ends up
	var opened := Reader.decode_megatiles(_grid(13, {door_block: 175}), til)    # the same door opened (row 175)
	_check("the synthetic til decodes exactly", final[door_block.y * 40 + door_block.x] == 25 and early[0] == 13)

	var early_cells := Reader.cell_structure(early)
	var final_cells := Reader.cell_structure(final)
	var opened_cells := Reader.cell_structure(opened)
	var added: Array[Vector2i] = View.remake_added_door_edges(early_cells, final_cells)
	_check("a door in the fresh grid that the layer was built without is found (%s)" % str(added),
		added.size() == 1 and added[0] == door_cell)
	_check("the same grid adds no door", View.remake_added_door_edges(final_cells, final_cells).is_empty())
	_check("opening a door adds no door edge (no rebuild on every door)",
		View.remake_added_door_edges(final_cells, opened_cells).is_empty())
	_check("closing it again adds none either", View.remake_added_door_edges(opened_cells, final_cells).is_empty())
	_check("a door that went away is not a reason to rebuild", View.remake_added_door_edges(final_cells, early_cells).is_empty())
	_check("an empty fresh grid adds nothing", View.remake_added_door_edges(final_cells, []).is_empty())

	# The old path re-decoded with the previous megatiles as fallback: an exact match still wins, so the re-decode
	# itself sees the door; what was missing was the rebuild of the layer.
	var redecoded := Reader.decode_megatiles(_grid(13, {door_block: 25}), til, early)
	_check("the re-decode on a grid change sees the late door", redecoded[door_block.y * 40 + door_block.x] == 25)

	# The object-driven trigger: an engine door (OBJ_L1LDOOR = 1, OBJ_L1RDOOR = 2) on a cell with no leaf.
	var doors: Dictionary = View.remake_door_cells([{"type": 1, "tile_x": door_cell.x, "tile_y": door_cell.y},
		{"type": 7, "tile_x": 3, "tile_y": 3}])
	_check("Cathedral door objects are door cells", doors.size() == 1 and doors.has(door_cell))
	_check("a door object without a leaf is noticed", View.remake_doors_without_leaf(doors, {}))
	_check("a door object with its leaf is not", not View.remake_doors_without_leaf(doors, {door_cell: [null]}))
	_check("no door objects, nothing to do", not View.remake_doors_without_leaf({}, {}))

	print("RESULT: %s" % ("FAIL" if failed else "PASS"))
	quit(1 if failed else 0)
