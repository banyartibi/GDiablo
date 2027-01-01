extends SceneTree

# Remake Cathedral Task 6: level builder and walkability check. Engine-free.

const Tiles = preload("res://scripts/remake/dungeon/cathedral_tiles.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const RemakeCathedralReader = preload("res://scripts/remake/dungeon/cathedral_reader.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _void_grid() -> Array:
	var cells: Array = []
	cells.resize(112 * 112)
	for i in cells.size():
		cells[i] = {"floor": &"void"}
	return cells

# 6x6 room at (20..25, 20..25): row 20 carries NE walls and column 20 NW walls (the back edges of the
# solid border cells); the rest is floor. Solidity: the north and west border rows are solid.
func _room() -> Dictionary:
	var cells := _void_grid()
	var solid := PackedByteArray()
	solid.resize(112 * 112)
	solid.fill(1)
	for y in range(20, 26):
		for x in range(20, 26):
			var c := {"floor": &"stone", "nw": &"", "ne": &"", "column": false}
			if y == 20:
				c["ne"] = &"wall"
			if x == 20:
				c["nw"] = &"wall"
			cells[y * 112 + x] = c
			if x > 20 and y > 20:
				solid[y * 112 + x] = 0
	return {"cells": cells, "solid": solid}

func _all_instances(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_all_instances(c, out)

func _test_room() -> void:
	var r := _room()
	var cells: Array = r["cells"]
	var solid: PackedByteArray = r["solid"]
	var res := Builder.build(cells, solid, 7)
	var mism: Array = res["mismatches"]
	if not mism.is_empty():
		_fail("room: %d mismatches" % mism.size())
	var walls: Dictionary = res["walls"]
	if walls.size() != 11:
		_fail("room: %d wall cells, want 11" % walls.size())
	for cell in walls:
		var cv: Vector2i = cell
		if cv.x != 20 and cv.y != 20:
			_fail("room: wall on interior cell %s" % cv)
		for n in walls[cell] as Array:
			var mi := n as MeshInstance3D
			var box := mi.mesh.get_aabb()
			var lo := mi.position + box.position
			var hi := lo + box.size
			if lo.x < cv.x - 0.001 or lo.z < cv.y - 0.001 or hi.x > cv.x + 1.001 or hi.z > cv.y + 1.001:
				_fail("room: wall AABB of %s outside its cell (%s .. %s)" % [cv, lo, hi])
	# a wall on the NE edge faces +z: its mesh hugs the z-min side
	var ne_mi := (walls[Vector2i(23, 20)] as Array)[0] as MeshInstance3D
	var nb := ne_mi.mesh.get_aabb()
	if nb.size.z > 0.5 or nb.size.x < 0.9:
		_fail("room: NE wall of (23,20) is not a z-min slab (%s)" % nb.size)
	# no wall geometry in void cells outside the room
	if walls.has(Vector2i(10, 10)):
		_fail("room: structure outside the room")
	if (res["stats"] as Dictionary)["floor_chunks"] < 1:
		_fail("room: no floor chunks")
	(res["root"] as Node).free()
	if not _failed:
		print("  PASS: synthetic room (walls on border cells, AABBs inside their cells)")

func _test_verify() -> void:
	var r := _room()
	var cells: Array = r["cells"]
	var solid: PackedByteArray = r["solid"]
	# a wall on a walkable cell, a floor on a solid cell
	cells[22 * 112 + 22] = {"floor": &"stone", "nw": &"wall", "ne": &"", "column": false}
	solid[20 * 112 + 22] = 1
	cells[20 * 112 + 22] = {"floor": &"stone", "nw": &"", "ne": &"", "column": false}
	var m := Builder.verify_walkability(cells, solid)
	if not m.has(Vector2i(22, 22)):
		_fail("verify: wall on a walkable cell not flagged")
	if not m.has(Vector2i(22, 20)):
		_fail("verify: floor on a solid cell not flagged")
	# a door or arch on a solid cell is fine; so is void with solidity 1
	cells[20 * 112 + 23] = {"floor": &"stone", "nw": &"", "ne": &"door", "column": false}
	cells[20 * 112 + 24] = {"floor": &"stone", "nw": &"arch", "ne": &"", "column": false}
	m = Builder.verify_walkability(cells, solid)
	if m.has(Vector2i(23, 20)) or m.has(Vector2i(24, 20)):
		_fail("verify: door/arch on a solid cell flagged")
	if m.size() != 2:
		_fail("verify: %d mismatches, want 2" % m.size())
	# the builder renders mismatches from solidity only
	var res := Builder.build(cells, solid, 7)
	var walls: Dictionary = res["walls"]
	if walls.has(Vector2i(22, 22)):
		_fail("verify: mismatched wall cell kept its structure")
	if not walls.has(Vector2i(22, 20)):
		_fail("verify: solid mismatch not built as a wall block")
	(res["root"] as Node).free()
	if not _failed:
		print("  PASS: verify_walkability flags blockers on walkable cells and floor on solid cells")

# The Cathedral's lamp stands free on a solid cell (megatile 128): an object draws it, so the cell is floor and nothing
# else. From item 94 to 2026-12-23 a piece of wall stood behind every lamp (owner: "nem értem mit keres mindegyik mellett
# egy fal darab").
func _test_lamp_stands_free() -> void:
	var r := _room()
	var cells: Array = r["cells"]
	var solid: PackedByteArray = r["solid"]
	var lamp: Array = Tiles.CELL[128]
	for q in 4:
		cells[(22 + q / 2) * 112 + 22 + q % 2] = lamp[q]
	solid[22 * 112 + 22] = 1
	var res := Builder.build(cells, solid, 7)
	if not (res["mismatches"] as Array).is_empty() or (res["walls"] as Dictionary).has(Vector2i(22, 22)):
		_fail("lamp: a wall beside it (mismatches %s)" % [res["mismatches"]])
	var plain := _room()
	var bare := Builder.build(plain["cells"], plain["solid"], 7)
	if (res["stats"] as Dictionary)["floors"] != (bare["stats"] as Dictionary)["floors"]:
		_fail("lamp: its cell lost the floor")
	(res["root"] as Node).free()
	(bare["root"] as Node).free()
	if not _failed:
		print("  PASS: the lamp stands free, with floor under it")

# The Skeleton King's lair (owner, 2026-12-27: walls stood where the closed sarcophagi are): what stands on the floor there is part
# of the level's own pieces, not an object of the engine. The builder names it with its cell and builds no wall for it.
func _test_furniture() -> void:
	var r := _room()
	var cells: Array = r["cells"]
	var solid: PackedByteArray = r["solid"]
	for part: Array in [[131, Vector2i(22, 22), [1, 0, 1, 0]], [72, Vector2i(24, 21), [1, 1, 1, 1]], [71, Vector2i(24, 23), [1, 1, 1, 1]]]:
		for q in 4:
			var at: Vector2i = part[1] + Vector2i(q % 2, q / 2)
			cells[at.y * 112 + at.x] = Tiles.CELL[part[0]][q]
			solid[at.y * 112 + at.x] = part[2][q]
	var res := Builder.build(cells, solid, 7)
	var plain := _room()
	var bare := Builder.build(plain["cells"], plain["solid"], 7)
	if not (res["mismatches"] as Array).is_empty() or (res["walls"] as Dictionary).size() != (bare["walls"] as Dictionary).size():
		_fail("furniture: walls in its place (mismatches %s)" % [res["mismatches"]])
	if (res["stats"] as Dictionary)["floors"] != (bare["stats"] as Dictionary)["floors"]:
		_fail("furniture: no floor under it")
	if res.get("furniture", {}) != {Vector2i(22, 23): [&"sealed_sarcophagus", Vector2(0.5, 0.5)], Vector2i(24, 23): [&"king_tomb", Vector2(0.5, 0.5)]}:
		_fail("furniture: %s" % str(res.get("furniture", {})))
	(res["root"] as Node).free()
	(bare["root"] as Node).free()
	if not _failed:
		print("  PASS: sarcophagus and king's tomb stand on the floor, no walls in their place")

# Solidity from the table: void, wall-bearing and column cells are solid.
func _table_solidity(cells: Array) -> PackedByteArray:
	var s := PackedByteArray()
	s.resize(112 * 112)
	for i in cells.size():
		var c: Dictionary = cells[i]
		if Builder.blocks(c):
			s[i] = 1
	return s

# Plan item 111: the original's deep vaulted niches (megatiles 107..112), what stands in them, and the burial slabs (94, 95).
# The builder names the thing with its wall cell and edge; the wall is as solid as any other.
func _test_niches() -> void:
	for part: Array in [[107, &"nw", &"apse", &"stone_cross"], [108, &"ne", &"apse", &"stone_cross"], [109, &"nw", &"apse", &""], [110, &"ne", &"apse", &""],
			[111, &"nw", &"apse", &"stone_knight"], [112, &"ne", &"apse", &"stone_knight"], [94, &"nw", &"arcade", &"burial_slabs"], [95, &"ne", &"arcade", &"burial_slabs"]]:
		var r := _room()
		var cells: Array = r["cells"]
		var nw: bool = part[1] == &"nw"
		var at := Vector2i(20, 22) if nw else Vector2i(22, 20)
		for q in 4:
			cells[(at.y + q / 2) * 112 + at.x + q % 2] = Tiles.CELL[part[0]][q]
		var other := at + (Vector2i(0, 1) if nw else Vector2i(1, 0))
		var halves := [Builder.arcade_half(cells, {}, {}, at.x, at.y, part[1]), Builder.arcade_half(cells, {}, {}, other.x, other.y, part[1])]
		if halves != [StringName(part[2] + "_a"), StringName(part[2] + "_b")]:
			_fail("megatile %d: its wall is %s, want %s" % [part[0], str(halves), part[2]])
		var res := Builder.build(cells, r["solid"], 7)
		var want := {} if part[3] == &"" else {at: [part[3], part[1]]}
		if res.get("wall_things", {}) != want:
			_fail("megatile %d: %s stands at its wall, want %s" % [part[0], str(res.get("wall_things", {})), str(want)])
		if not (res["mismatches"] as Array).is_empty():
			_fail("megatile %d: mismatches %s" % [part[0], res["mismatches"]])
		(res["root"] as Node).free()
	if not _failed:
		print("  PASS: niches with a cross, a knight or nothing in them, slabs on the wall")

func _test_double_door() -> void:
	var r := _room()
	var cells: Array = r["cells"]
	cells[23 * 112 + 23] = {"floor": &"stone", "nw": &"door", "ne": &"door", "column": false}
	cells[23 * 112 + 24] = {"floor": &"stone", "nw": &"door", "ne": &"", "column": false}
	var res := Builder.build(cells, r["solid"], 7)
	var leaves: Dictionary = res["door_leaves"]
	var doors: Dictionary = res["doors"]
	if (leaves.get(Vector2i(23, 23), []) as Array).size() != 2:
		_fail("double door: want 2 leaves")
	if (leaves.get(Vector2i(24, 23), []) as Array).size() != 1:
		_fail("double door: single door cell wants 1 leaf")
	if not doors.has(Vector2i(23, 23)) or int((res["stats"] as Dictionary)["doors"]) != 3:
		_fail("double door: doors dict / stats")
	(res["root"] as Node).free()
	if not _failed:
		print("  PASS: a leaf per door edge")

func _test_fixture() -> void:
	var cells := RemakeCathedralReader.cell_structure(RemakeCathedralReader.fixture_megatiles("1-2588"))
	var solid := _table_solidity(cells)
	var t0 := Time.get_ticks_usec()
	var a := Builder.build(cells, solid, 12345)
	var build_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("  build_ms=%.0f vertices=%d" % [build_ms, int((a["stats"] as Dictionary)["vertices"])])
	# The 1500 ms budget is the in-game number (the capture logs it); shared CI runners are slower and noisy.
	if OS.get_environment("CI") == "" and build_ms >= 1500.0:
		_fail("fixture: build took %.0f ms (limit 1500)" % build_ms)
	# perturbation: one wall cell made walkable, one plain floor cell made solid
	var wall_cell := Vector2i(-1, -1)
	var floor_cell := Vector2i(-1, -1)
	for i in cells.size():
		var cd: Dictionary = cells[i]
		var cv := Vector2i(i % 112, i / 112)
		if wall_cell.x < 0 and solid[i] != 0 and Builder.blocks(cd) and cd.get("floor", &"") != &"void":
			wall_cell = cv
		elif floor_cell.x < 0 and solid[i] == 0 and not Builder.blocks(cd) and cd.get("nw", &"") == &"" and cd.get("ne", &"") == &"" and cd["floor"] == &"stone":
			floor_cell = cv
	var psolid := solid.duplicate()
	psolid[wall_cell.y * 112 + wall_cell.x] = 0
	psolid[floor_cell.y * 112 + floor_cell.x] = 1
	var pv := Builder.verify_walkability(cells, psolid)
	var pb := Builder.build(cells, psolid, 12345)
	var pm: Array = pb["mismatches"]
	for cv in [wall_cell, floor_cell]:
		if not pv.has(cv) or not pm.has(cv):
			_fail("fixture: perturbed cell %s not flagged (verify %s, build %s)" % [cv, pv.has(cv), pm.has(cv)])
	if pv.size() != 2 or pm.size() != 2:
		_fail("fixture: perturbation gave %d/%d mismatches, want 2" % [pv.size(), pm.size()])
	(pb["root"] as Node).free()
	var mism: Array = a["mismatches"]
	if not mism.is_empty():
		_fail("fixture: %d mismatches" % mism.size())
	var stats: Dictionary = a["stats"]
	var count := 0
	var all: Array = []
	_all_instances(a["root"] as Node, all)
	count = all.size()
	if count > 1500 or count != int(stats["mesh_instances"]):
		_fail("fixture: %d MeshInstance3D (budget 1500)" % count)
	if int(stats["wall_cells"]) < 800:
		_fail("fixture: only %d wall cells" % int(stats["wall_cells"]))
	var b := Builder.build(cells, solid, 12345)
	if a["stats"] != b["stats"]:
		_fail("fixture: stats differ between two builds")
	var c := Builder.build(cells, solid, 999)
	var vs := int((c["stats"] as Dictionary)["vertices"])
	print("  fixture stats: %s (other seed vertices %d)" % [stats, vs])
	(a["root"] as Node).free()
	(b["root"] as Node).free()
	(c["root"] as Node).free()
	if not _failed:
		print("  PASS: fixture 1-2588 (no mismatches, %d MeshInstance3D, deterministic)" % count)

# Item 72 (owner 2026-12-15) gave Hell's wall and pier cells their floor, so no black void diamond shows in front of
# them. Item 92 does it in every theme: a wall is a third of its cell thick, and once the floors were as light as the
# original's the rest of the cell was a black strip along every wall.
func _test_floor_under_structure() -> void:
	var Kit = load("res://scripts/remake/dungeon/cathedral_kit.gd")
	var r := _room()
	var cells: Array = r["cells"]
	cells[23 * 112 + 23] = {"floor": &"stone", "nw": &"", "ne": &"", "column": true}
	var solid: PackedByteArray = r["solid"]
	solid[23 * 112 + 23] = 1   # a pier blocks (a walkable one is a mismatch, built as plain floor)
	var want := 0
	for c: Dictionary in cells:
		var f: StringName = c.get("floor", &"void")
		want += int(f != &"void" and f != &"dirt" and f != &"stairs_down" and f != &"stairs_up")
	for t in [Kit.THEME_CATHEDRAL, Kit.THEME_CATACOMBS, Kit.THEME_CAVES, Kit.THEME_HIVE, Kit.THEME_CRYPT, Kit.THEME_HELL]:
		Kit.set_theme(t)
		var res := Builder.build(cells, solid, 7)
		var floors := int((res["stats"] as Dictionary)["floors"])
		(res["root"] as Node).free()
		if floors != want:
			_fail("%s: %d floors under a room of %d cells" % [t, floors, want])
	Kit.set_theme(Kit.THEME_CATHEDRAL)
	print("  every cell of a room has its floor, the wall and pier cells too: %d" % want)

# Item 92: the original draws the solid rock behind the walls as a dark surface of its own. Definitive left it out, and it
# showed as black holes and black fields between the rooms. Hell has its lava sea there.
func _test_solid_mass() -> void:
	var Kit = load("res://scripts/remake/dungeon/cathedral_kit.gd")
	var r := _room()
	var cells: Array = r["cells"]
	var masses := {}
	for t in [Kit.THEME_CATHEDRAL, Kit.THEME_CATACOMBS, Kit.THEME_CAVES, Kit.THEME_HIVE, Kit.THEME_CRYPT, Kit.THEME_HELL]:
		Kit.set_theme(t)
		var res := Builder.build(cells, r["solid"], 7)
		masses[t] = int((res["stats"] as Dictionary).get("mass", 0))
		(res["root"] as Node).free()
		if t != Kit.THEME_HELL and Kit.mass_material() == Kit.floor_material(0.0):
			_fail("%s: the solid rock looks like the floor" % t)
	Kit.set_theme(Kit.THEME_CATHEDRAL)
	var want := 0
	for y in 112:
		for x in 112:
			var f: StringName = (cells[y * 112 + x] as Dictionary).get("floor", &"void")
			if f != &"void" and f != &"dirt":
				continue
			var near := false
			for oy in range(maxi(y - Builder.MASS_REACH, 0), mini(y + Builder.MASS_REACH, 111) + 1):
				for ox in range(maxi(x - Builder.MASS_REACH, 0), mini(x + Builder.MASS_REACH, 111) + 1):
					var o: StringName = (cells[oy * 112 + ox] as Dictionary).get("floor", &"void")
					near = near or (o != &"void" and o != &"dirt")
			want += int(near)
	for t in masses:
		var n := 0 if t == Kit.THEME_HELL else want
		if int(masses[t]) != n:
			_fail("%s: %d cells of solid rock round the room, want %d" % [t, masses[t], n])
	if want < 100:
		_fail("the test room has rock round it (%d cells)" % want)
	print("  the solid rock round a room: %d cells" % want)

# Item 76 (owner 2026-12-15): Hell's structure stays merged per chunk (no per-cell meshes, no extra draw calls) yet
# fades per cell: every chunk surface carries each vertex's cell in UV2 and a REMAKE_CELL_FADE twin material that reads
# the shared cell fade map; the result lists the merged cells in `fade_cells`.
func _test_hell_cell_fade() -> void:
	var Kit = load("res://scripts/remake/dungeon/cathedral_kit.gd")
	var was_failed := _failed
	_failed = false
	var r := _room()
	Kit.set_theme(Kit.THEME_HELL)
	var res := Builder.build(r["cells"], r["solid"], 7)
	Kit.set_theme(Kit.THEME_CATHEDRAL)
	var root: Node = res["root"]
	var fade_cells: Dictionary = res.get("fade_cells", {})
	if fade_cells.size() != 11:   # the room's 11 wall cells
		_fail("Hell fade_cells: %d, want the room's 11 wall cells" % fade_cells.size())
	if not (res["walls"] as Dictionary).is_empty():
		_fail("Hell built %d per-cell wall meshes; its structure merges per chunk" % (res["walls"] as Dictionary).size())
	var chunks := 0
	var stamped := {}
	var all: Array = []
	_all_instances(root, all)
	for mi: MeshInstance3D in all:
		if not mi.name.begins_with("Struct_"):
			continue
		chunks += 1
		for si in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(si) as ShaderMaterial
			if mat == null or not mat.shader.code.contains("#define REMAKE_CELL_FADE"):
				_fail("%s surface %d is not a cell-fade twin" % [mi.name, si])
				continue
			if mat.get_shader_parameter("cell_fade_map") != Builder.cell_fade_texture():
				_fail("%s surface %d does not read the shared cell fade map" % [mi.name, si])
			var arrays := mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uv2v = arrays[Mesh.ARRAY_TEX_UV2]
			if uv2v == null or (uv2v as PackedVector2Array).size() != verts.size():
				_fail("%s surface %d has no UV2 cell per vertex" % [mi.name, si])
				continue
			var uv2: PackedVector2Array = uv2v
			for i in range(0, verts.size(), 7):
				var cell := Vector2i(uv2[i])
				stamped[cell] = true
				# the vertex lies in (or, ribs and spikes, reaches out of) the cell it is stamped with
				if Vector2(verts[i].x, verts[i].z).distance_to(Vector2(cell) + Vector2(0.5, 0.5)) > 2.0:
					_fail("%s vertex %s stamped with cell %s, too far away" % [mi.name, str(verts[i]), str(cell)])
					break
	if chunks == 0:
		_fail("no Hell Struct_ chunk built")
	for c in stamped:
		if not fade_cells.has(c):
			_fail("UV2 cell %s is not in fade_cells" % str(c))
	root.free()
	if not _failed:
		print("  PASS: Hell structure merged in %d chunk(s), every vertex stamped with its cell, cell-fade twins" % chunks)
	_failed = _failed or was_failed

# Item 80 (owner 2026-12-16): Hell's tusks and wall-end bone columns build into the merged structure chunks (no
# per-cell meshes, so no extra draw calls), fade per cell like the walls, and a tusk cell blocks like the engine's.
func _test_hell_tusks() -> void:
	var Kit = load("res://scripts/remake/dungeon/cathedral_kit.gd")
	var was_failed := _failed
	_failed = false
	var r := _room()
	var cells: Array = r["cells"]
	var solid: PackedByteArray = r["solid"]
	cells[23 * 112 + 23] = {"floor": &"stone", "nw": &"", "ne": &"", "column": false, "tusks": 2}
	cells[24 * 112 + 24] = {"floor": &"stone", "nw": &"", "ne": &"", "column": false, "tusks": 1}
	cells[22 * 112 + 22] = {"floor": &"stone", "nw": &"", "ne": &"", "column": false, "cap": true}
	solid[23 * 112 + 23] = 1
	solid[24 * 112 + 24] = 1
	solid[22 * 112 + 22] = 1   # a solid junction cell left with only its column: neutral, not a mismatch
	if not Builder.verify_walkability(cells, solid).is_empty():
		_fail("Hell tusks: walkability mismatches %s" % str(Builder.verify_walkability(cells, solid)))
	solid[24 * 112 + 24] = 0
	if Builder.verify_walkability(cells, solid).size() != 1:
		_fail("Hell tusks on a walkable cell must be a mismatch (they block the path)")
	solid[24 * 112 + 24] = 1
	Kit.set_theme(Kit.THEME_HELL)
	var res := Builder.build(cells, solid, 7)
	Kit.set_theme(Kit.THEME_CATHEDRAL)
	var st: Dictionary = res["stats"]
	if int(st.get("tusks", 0)) != 2 or int(st.get("columns", 0)) != 1:
		_fail("Hell tusks: built %d tusk cells and %d columns, want 2 and 1" % [int(st.get("tusks", 0)), int(st.get("columns", 0))])
	var fade_cells: Dictionary = res.get("fade_cells", {})
	for c in [Vector2i(23, 23), Vector2i(24, 24), Vector2i(22, 22)]:
		if not fade_cells.has(c):
			_fail("Hell tusks: cell %s is not merged and faded per cell" % str(c))
	if not (res["walls"] as Dictionary).is_empty():
		_fail("Hell tusks: per-cell meshes built")
	(res["root"] as Node).free()
	if not _failed:
		print("  PASS: Hell tusks and bone columns merge into the fading structure chunks and block like the engine")
	_failed = _failed or was_failed

# Item 92: two plain Cathedral wall edges of one megatile (even cell, then odd) make one blind arch.
func _test_arcade_pairs() -> void:
	var cells := _void_grid()
	for x in range(20, 25):
		cells[20 * 112 + x] = {"floor": &"stone", "nw": &"", "ne": &"wall", "column": false}
	for y in range(30, 33):
		cells[y * 112 + 40] = {"floor": &"stone", "nw": &"wall", "ne": &"", "column": false}
	cells[32 * 112 + 40]["nw"] = &"arch"
	var got := []
	for x in range(20, 25):
		got.append(Builder.arcade_half(cells, {}, {}, x, 20, "ne"))
	if got != [&"arcade_a", &"arcade_b", &"arcade_a", &"arcade_b", &""]:
		_fail("arcade along x: %s" % str(got))
	got = [Builder.arcade_half(cells, {}, {}, 40, 30, "nw"), Builder.arcade_half(cells, {}, {}, 40, 31, "nw"), Builder.arcade_half(cells, {}, {}, 40, 32, "nw")]
	if got != [&"arcade_a", &"arcade_b", &""]:
		_fail("arcade along y: %s" % str(got))
	if Builder.arcade_half(cells, {Vector2i(21, 20): true}, {}, 20, 20, "ne") != &"" or Builder.arcade_half(cells, {}, {Vector2i(22, 20): true}, 23, 20, "ne") != &"":
		_fail("a tall or an odd neighbour leaves the wall plain")
	for kind in ["arch", "fence"]:
		for x in range(20, 24):
			cells[20 * 112 + x]["ne"] = StringName(kind)
		got = [Builder.arcade_half(cells, {}, {}, 20, 20, "ne"), Builder.arcade_half(cells, {}, {}, 21, 20, "ne"), Builder.arcade_half(cells, {}, {}, 24, 20, "ne")]
		if got != [StringName(kind + "_a"), StringName(kind + "_b"), &""]:
			_fail("%s along x: %s" % [kind, str(got)])
	print("  arcade pairs checked")

# 2026-12-23 (owner: "a sarkokon itt ott túl lógnak a falak, derékszöget kéne zárni mindenhol"): a real L-shaped corner out
# of the engine's megatiles. The walls end where they meet, and a pier fills the square between them.
func _test_corner_closes() -> void:
	var Reader = load("res://scripts/remake/dungeon/cathedral_reader.gd")
	var mega := PackedInt32Array()
	mega.resize(40 * 40)
	mega.fill(13)
	mega[9 * 40 + 9] = 2     # a wall along x that comes from the west
	mega[8 * 40 + 10] = 1    # and one along y that comes from the north
	mega[9 * 40 + 10] = 16   # they meet here, at cell (36, 34)
	var cells: Array = Reader.cell_structure(mega)
	var solid := _table_solidity(cells)
	var res := Builder.build(cells, solid, 7)
	var box := AABB()
	for cell: Vector2i in res["walls"]:
		if cell.x >= 34 and cell.x <= 38 and cell.y >= 32 and cell.y <= 36:
			for n: MeshInstance3D in res["walls"][cell]:
				var b := AABB(n.position + n.mesh.get_aabb().position, n.mesh.get_aabb().size)
				box = b if box.size == Vector3.ZERO else box.merge(b)
	if not (res["mismatches"] as Array).is_empty() or box.end.x > 36.45 or box.end.z > 34.45 or box.end.x < 36.32 or box.end.z < 34.32:
		_fail("corner: the walls reach %s, the corner is at (36, 34); mismatches %s" % [box.end, res["mismatches"]])
	if not (res["walls"] as Dictionary).has(Vector2i(36, 34)):
		_fail("corner: no pier closes it")
	(res["root"] as Node).free()
	if not _failed:
		print("  PASS: two walls close their corner, nothing hangs over")

# The Crypt after the original (item 151): its tiles are two cells wide, with a pier where two of them meet.
func _test_crypt_bays() -> void:
	const Kit := preload("res://scripts/remake/dungeon/cathedral_kit.gd")
	const GRID := 112
	var was := Kit.theme
	Kit.set_theme(Kit.THEME_CRYPT)
	var cells: Array = []
	for i in GRID * GRID:
		cells.append({"nw": &"", "ne": &"", "column": false, "floor": &"stone"})
	var put := func(x: int, y: int, d: Dictionary) -> void: (cells[y * GRID + x] as Dictionary).merge(d, true)
	for x in range(20, 24):                        # two tiles of wall, the first with a mask, then three open bays, then nothing
		put.call(x, 30, {"ne": &"wall"})
	put.call(20, 30, {"mask": true})
	for x in range(24, 30):
		put.call(x, 30, {"ne": &"wall" if x % 2 == 0 else &"arch"})
	put.call(40, 40, {"nw": &"wall", "ne": &"wall"})   # an inside corner: a wall one way, a bay the other
	put.call(40, 41, {"nw": &"wall"})
	put.call(41, 40, {"ne": &"arch"})
	put.call(50, 50, {"ne": &"wall"})                  # a wall of two tiles and a half
	put.call(51, 50, {"ne": &"wall"})
	put.call(52, 50, {"ne": &"wall"})
	for q: Array in [[20, Kit.Seam.WHOLE], [21, Kit.Seam.HALF], [22, Kit.Seam.HALF], [23, Kit.Seam.BARE]]:
		if Builder.crypt_seam(cells, q[0], 30, false) != q[1]:
			_fail("crypt: the wall's cell %d brings pier %d, not %d" % [q[0], Builder.crypt_seam(cells, q[0], 30, false), q[1]])
	for q: Array in [[24, Vector2i(1, 0)], [25, Vector2i(0, 0)], [26, Vector2i(1, 0)], [27, Vector2i(0, 0)], [28, Vector2i(1, 0)], [29, Vector2i(0, 1)]]:
		if not Builder.crypt_open(cells, q[0], 30, false) or Builder.crypt_pillars(cells, q[0], 30, false) != q[1]:
			_fail("crypt: the colonnade's cell %d brings the pillars %s, not %s" % [q[0], Builder.crypt_pillars(cells, q[0], 30, false), q[1]])
	if Builder.crypt_open(cells, 22, 30, false) or Builder.crypt_open(cells, 40, 40, true) or not Builder.crypt_open(cells, 40, 40, false):
		_fail("crypt: a wall was taken for a colonnade, or the other way round")
	if Builder.crypt_seam(cells, 40, 40, true) != Kit.Seam.BARE or Builder.crypt_pillars(cells, 40, 40, false) != Vector2i.ZERO:
		_fail("crypt: a pier in the inside of a corner")
	if not Builder.crypt_end(cells, 52, 50, false) or Builder.crypt_end(cells, 50, 50, false) or Builder.crypt_end(cells, 51, 50, false):
		_fail("crypt: only a wall that ends in the first half of a tile is a pillar alone")
	var solidity := PackedByteArray()
	solidity.resize(GRID * GRID)
	for i in cells.size():
		solidity[i] = int(Builder.blocks(cells[i]))
	var res := Builder.build(cells, solidity, 7)
	var masks: Array = res["masks"]
	for m: Array in [[Vector2i(20, 30), &"ne"], [Vector2i(24, 30), &"ne"], [Vector2i(26, 30), &"ne"], [Vector2i(28, 30), &"ne"], [Vector2i(40, 40), &"ne"]]:
		if not masks.has(m):
			_fail("crypt: no mask over the bay at %s" % [m[0]])
	if masks.size() != 5:
		_fail("crypt: %d masks for five bays" % masks.size())
	(res["root"] as Node).free()
	var bay := Kit.build_crypt_bay(Kit.Edge.NE, true, false)
	for n: MeshInstance3D in bay.find_children("*", "MeshInstance3D", true, false):
		for v: Vector3 in n.mesh.get_faces():
			if v.y < 2.0 and v.x > 0.45:
				_fail("crypt: a colonnade's way through is walled up at %s" % v)
				break
	bay.free()
	var mask := RemakeCathedralProps.build(&"crypt_mask", 0)
	for n: MeshInstance3D in mask.find_children("*", "MeshInstance3D", true, false):
		for v: Vector3 in n.mesh.get_faces():          # the tallest hero (1.98) goes through half a cell beside it
			if absf(v.x) > 0.40 and v.y + RemakeDungeonLayer.MASK_AT.x < 1.98:
				_fail("crypt: the mask hangs into the way through at %s" % v)
				break
	mask.free()
	Kit.set_theme(was)
	if not _failed:
		print("  PASS: the Crypt's walls, colonnades, piers and masks stand as in the original")

# Plan item 158: the block with the way to the Dark Passage (drlg_l1.cpp, PWATERIN). From above it is earth between its walls and no pit;
# the way through its front wall is a dark hole and no archway to look through, with the floor going on under it.
func _test_dark_passage() -> void:
	var was_failed := _failed
	_failed = false
	var mega := PackedInt32Array()
	mega.resize(40 * 40)
	mega.fill(13)
	var block := [[202, 200, 200, 84], [199, 203, 203, 83], [85, 206, 80, 81], [13, 134, 135, 13]]
	for j in 4:
		for i in 4:
			mega[(10 + j) * 40 + 10 + i] = block[j][i]
	var cells := RemakeCathedralReader.cell_structure(mega)
	var solid := PackedByteArray()
	solid.resize(112 * 112)
	var from := Vector2i(16 + 20, 16 + 20)
	for i in solid.size():
		solid[i] = 1 if Builder.blocks(cells[i]) else 0
	var res := Builder.build(cells, solid, 7)
	var root: Node3D = res["root"]
	for y in 4:
		for x in 6:
			var h := _height_over(root, Vector3(from.x + x + 0.63, 0.0, from.y + y + 0.63))
			if absf(h - Builder.Kit.WALL_HEIGHT) > 0.2:
				_fail("Dark Passage: the block is %.2f high over cell (%d, %d), its walls are %.2f" % [h, x, y, Builder.Kit.WALL_HEIGHT])
	for x: int in [2, 3]:
		var cell := from + Vector2i(x, 4)
		if Builder.blocks(cells[cell.y * 112 + cell.x]) or cells[cell.y * 112 + cell.x]["floor"] != &"stone":
			_fail("Dark Passage: the way in is stone floor to walk on")
		if (res["walls"][cell][0] as Node3D).get_child_count() == 0 and not res["walls"][cell][0] is MeshInstance3D:
			_fail("Dark Passage: no wall at %s" % cell)
	if absf(_height_over(root, Vector3(from.x + 7.5, 0.0, from.y + 2.5))) > 0.3 or cells.count({"floor": &"void", "earth": true}) > 24:
		_fail("Dark Passage: earth beside the block")
	root.free()
	if not _failed:
		print("  PASS: the block of the Dark Passage is solid, its way in a hole in the wall")
	_failed = _failed or was_failed

# The highest thing over a place of the level.
func _height_over(root: Node3D, at: Vector3) -> float:
	var best := -9.0
	var all: Array = []
	_all_instances(root, all)
	for mi: MeshInstance3D in all:
		var local := (mi.transform if mi.get_parent() == root else (mi.get_parent() as Node3D).transform * mi.transform).affine_inverse() * (at + Vector3(0, 9, 0))
		if not mi.mesh.get_aabb().grow(0.01).intersects_ray(local, Vector3.DOWN):
			continue
		var f := mi.mesh.get_faces()
		for i in range(0, f.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(local, Vector3.DOWN, f[i], f[i + 1], f[i + 2])
			if hit != null:
				best = maxf(best, 9.0 - (local.y - hit.y))
	return best

func _initialize() -> void:
	_test_dark_passage()
	_test_crypt_bays()
	_test_arcade_pairs()
	_test_corner_closes()
	_test_room()
	_test_verify()
	_test_lamp_stands_free()
	_test_furniture()
	_test_niches()
	_test_double_door()
	_test_fixture()
	_test_floor_under_structure()
	_test_solid_mass()
	_test_hell_cell_fade()
	_test_hell_tusks()
	if _failed:
		print("FAIL: test_remake_cathedral_builder")
		quit(1)
	else:
		print("PASS: test_remake_cathedral_builder")
		quit(0)
