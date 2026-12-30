extends SceneTree

# RemakeCavesTerrain (item 92): the solid rock of the Caves and the Hive is one surface over the engine's solid cells,
# with a flat top, a steep face towards the camera and a slope down to the floor behind it. Synthetic grids, no game data.

const Terrain = preload("res://scripts/remake/dungeon/caves_terrain.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const GRID := 112
const SIGHT := 0.8165   # how far a sight line of the game's camera drops over one cell along x and z

var _failed := false

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failed = true

# A room 20..60 x 20..60 in solid rock with a rock block 34..41 x 34..41 in it.
func _level() -> Array:
	var cells: Array = []
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	for y in GRID:
		for x in GRID:
			var open := x >= 20 and x < 60 and y >= 20 and y < 60 and not (x >= 34 and x < 42 and y >= 34 and y < 42)
			solid[y * GRID + x] = 0 if open else 1
			var near := x >= 18 and x < 62 and y >= 18 and y < 62
			cells.append({"nw": &"" if open else &"wall", "ne": &"", "column": false, "floor": &"stone" if near else &"void"})
	return [cells, solid]

func _mega(fill := 7) -> PackedInt32Array:
	var mt := PackedInt32Array()
	mt.resize(40 * 40)
	mt.fill(fill)
	return mt

func _terrain_case(theme: StringName) -> void:
	Kit.set_theme(theme)
	var lv := _level()
	var cells: Array = lv[0]
	Terrain.mark(cells, lv[1], _mega(), theme)
	_check(bool((cells[36 * GRID + 36] as Dictionary).get("rock", false)) and (cells[36 * GRID + 36] as Dictionary)["nw"] == &"", "%s: a solid cell is rock, without a wall of its own" % theme)
	_check(not bool((cells[30 * GRID + 30] as Dictionary).get("rock", false)), "%s: an open cell is not" % theme)
	_check(Builder.verify_walkability(cells, lv[1]).is_empty(), "%s: rock blocks, floor does not" % theme)
	var f := Terrain.field(cells, theme)
	var top: float = Terrain.TOP[theme]
	_check(absf(Terrain.height(f, Vector2(39.5, 39.5)).x - top) < 0.01 or absf(Terrain.height(f, Vector2(39.0, 39.0)).x - top) < 0.01, "%s: a flat top" % theme)
	var steep := 0
	var over := 0.0
	var worst := 0.0
	var behind_edge := 0.0
	for i in 200:
		var at := 34.0 + 8.0 * float(i) / 200.0
		if Terrain.height(f, Vector2(41.15, at)).x > 0.62 * top or at < 36.6:   # the corner behind is held down by the sight line
			steep += 1
		over = maxf(over, Terrain.height(f, Vector2(42.5, at)).x)
		behind_edge = maxf(behind_edge, Terrain.height(f, Vector2(33.98, at)).x)
	_check(steep > 175, "%s: the face towards the camera is steep (%d of 200)" % [theme, steep])
	_check(over < 0.06, "%s: where one walks along the rock the ground is flat (%.3f)" % [theme, over])
	_check(behind_edge < 0.09, "%s: the edge that looks away has no foot on the floor (%.3f)" % [theme, behind_edge])
	var seam := 0.0
	for i in 400:   # over a cell's border the ground runs on
		var u := 32.0 + 12.0 * float(i) / 400.0
		for v in range(32, 45):
			if v == 34:
				continue   # the back edge's lip
			seam = maxf(seam, absf(Terrain.height(f, Vector2(v - 0.0005, u)).x - Terrain.height(f, Vector2(v + 0.0005, u)).x))
			seam = maxf(seam, absf(Terrain.height(f, Vector2(u, v - 0.0005)).x - Terrain.height(f, Vector2(u, v + 0.0005)).x))
	_check(seam < 0.12, "%s: no step at the cells' borders (%.3f)" % [theme, seam])
	for j in 40:
		for i in 40:
			var p := Vector2(34.0 + 8.0 * (float(i) + 0.5) / 40.0, 34.0 + 8.0 * (float(j) + 0.5) / 40.0)
			var behind := minf(p.x - 34.0, p.y - 34.0)   # along the sight line to the floor behind the block
			worst = maxf(worst, Terrain.height(f, p).x - behind * SIGHT)
	var rise: float = Terrain.RISE[theme]   # so much floor behind it a rock hides, as in the original: some two cells in the Caves
	_check(worst < rise + 0.22, "%s: the rock hides no more floor behind it than the original's (%.2f over the sight line)" % [theme, worst])
	var built := Builder.build(cells, lv[1], 5)
	var root: Node3D = built["root"]
	var high := 0
	var on_floor := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				if v.y > top - 0.05:
					high += 1
				if v.y > 0.12 and v.x > 22.0 and v.x < 33.9 and v.z > 22.0 and v.z < 33.9:
					on_floor += 1
	_check(high > 100, "%s: the level has the rock's top (%d points)" % [theme, high])
	_check(on_floor == 0, "%s: and nothing on the open floor (%d points)" % [theme, on_floor])
	root.free()
	if theme == &"caves":   # owner, 2026-12-30: "that wall in the Caves is a bit narrow": a rock two cells thick has a top one sees
		var thin := _level()
		for y in range(44, 46):
			for x in range(24, 56):
				thin[1][y * GRID + x] = 1
		Terrain.mark(thin[0], thin[1], _mega(), theme)
		var g := Terrain.field(thin[0], theme)
		var broad := 0.0
		for i in 40:
			var flat := 0
			for j in 60:
				var seen := Terrain.height(g, Vector2(30.0 + 0.5 * i, 44.0 + 2.0 * (j + 0.5) / 60.0)).x
				flat += int(seen > top - 0.25)
			broad += 2.0 * flat / 60.0 / 40.0
		_check(broad > 0.5, "caves: a rock two cells thick has a flat top %.2f cells broad" % broad)
	# a lone solid cell in the room: a pillar
	var solid: PackedByteArray = lv[1]
	solid[26 * GRID + 50] = 1
	Terrain.mark(cells, solid, _mega(), theme)
	f = Terrain.field(cells, theme)
	if theme == &"hive":
		_check(Terrain.height(f, Vector2(50.5, 26.5)).x < 0.01 and (f["pods"] as Dictionary).has(Vector2i(50, 26)), "hive: a lone block is a growth on the floor")
	else:
		_check(absf(Terrain.height(f, Vector2(50.5, 26.5)).x - top) < 0.01 and Terrain.height(f, Vector2(50.2, 26.5)).x < 0.6 * top, "caves: a lone rock stands as a pillar")
	_check(Builder.verify_walkability(cells, solid).is_empty(), "%s: and blocks as the engine says" % theme)

# Neighbouring cells must agree on their common border, whatever the rock's shape: a difference is a hole into the void.
func _crack_case() -> void:
	Kit.set_theme(&"caves")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var cells: Array = []
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	var blocks := {}
	for i in GRID * GRID:
		var b := Vector2i((i % GRID) / 2, (i / GRID) / 2)
		if not blocks.has(b):
			blocks[b] = rng.randf() < 0.45
		var lone := rng.randf() < 0.04
		solid[i] = 1 if bool(blocks[b]) != lone else 0
		cells.append({"nw": &"", "ne": &"", "column": false, "floor": &"stone"})
	Terrain.mark(cells, solid, _mega(), &"caves")
	var f := Terrain.field(cells, &"caves")
	var low := {}
	var high := {}
	for y in range(20, 60):
		for x in range(20, 60):
			for v: Vector3 in Terrain.cell_surface(f, x, y)[0]:
				var k := Vector2i(roundi(v.x * 60.0), roundi(v.z * 60.0))
				low[k] = minf(low.get(k, 99.0), v.y)
				high[k] = maxf(high.get(k, -99.0), v.y)
	var worst := 0.0
	var n := 0
	for k: Vector2i in low:
		if high[k] - low[k] > 0.03:
			n += 1
			if n <= 12:
				print("    crack at %.2f %.2f: %.3f .. %.3f" % [k.x / 60.0, k.y / 60.0, low[k], high[k]])
		worst = maxf(worst, high[k] - low[k])
	_check(n == 0, "cracks: cells agree on their borders (%d of %d points, worst %.3f)" % [n, low.size(), worst])

# The low fourth cell of a free-standing block is no pool.
func _pool_case() -> void:
	Kit.set_theme(&"caves")
	var lv := _level()
	var cells: Array = lv[0]
	var solid: PackedByteArray = lv[1]
	for p: Vector2i in [Vector2i(50, 26), Vector2i(51, 26), Vector2i(50, 27), Vector2i(51, 27), Vector2i(24, 50), Vector2i(25, 50)]:
		solid[p.y * GRID + p.x] = 1
	for p: Vector2i in [Vector2i(51, 27), Vector2i(24, 50), Vector2i(25, 50)]:
		(cells[p.y * GRID + p.x] as Dictionary)["floor"] = &"lava"
	Terrain.mark(cells, solid, _mega(), &"caves")
	_check(bool((cells[27 * GRID + 51] as Dictionary).get("rock", false)), "pool: a lone low cell belongs to its rock")
	_check((cells[50 * GRID + 24] as Dictionary)["floor"] == &"lava", "pool: two cells of lava stay lava")

func _pod_case() -> void:
	Kit.set_theme(&"hive")
	for id in [51, 56, 61, 90]:
		var lo := Vector3.ONE * 9.0
		var hi := -lo
		for part: Array in Terrain.pod(id, 5):
			for v: Vector3 in part[1][Mesh.ARRAY_VERTEX]:
				lo = lo.min(v)
				hi = hi.max(v)
		_check(hi.y > 1.2 and hi.y < 3.0 and lo.x > -0.3 and lo.z > -0.3 and hi.x < 2.3 and hi.z < 2.3, "pod %d: stands on its four cells (%s .. %s)" % [id, lo, hi])

func _cut_case() -> void:
	Kit.set_theme(&"caves")
	var lv := _level()
	Terrain.mark(lv[0], lv[1], _mega(), &"caves")
	var f := Terrain.field(lv[0], &"caves")
	f["cuts"] = [{"rect": Rect2(38.0, 39.0, 1.2, 3.0), "rise": [42.0, 2.0]}]
	_check(Terrain.height(f, Vector2(38.5, 40.5)).x < 0.001, "cut: the way is free")
	_check(Terrain.height(f, Vector2(37.6, 40.2)).x > 1.3, "cut: the rock stands beside it")
	_check(Terrain.height(f, Vector2(39.4, 41.0)).x < 1.9 * 0.6 + 0.4, "cut: and leaves the stair in the camera's sight")

func _timber_case() -> void:
	Kit.set_theme(&"caves")
	var lv := _level()
	var cells: Array = lv[0]
	var solid: PackedByteArray = lv[1]
	var mt := _mega()
	# a fence along x: blocks (4, 14)..(8, 14), cells x 24..33, y 44 (the solid row), from floor to floor
	for b in range(4, 9):
		mt[14 * 40 + b] = 134
		for dx in 2:
			solid[44 * GRID + 16 + 2 * b + dx] = 1
			(cells[44 * GRID + 16 + 2 * b + dx] as Dictionary)["column"] = true
	mt[9 * 40 + 10] = 121   # timber that holds the wall, block (10, 9): cells 36..37 x 34..35
	Terrain.mark(cells, solid, mt, &"caves")
	var c: Dictionary = cells[44 * GRID + 28]
	_check(not bool(c.get("rock", false)) and int(c.get("rail", 0)) != 0 and not bool(c["column"]), "timber: a fence is no rock and has rails")
	_check(Builder.verify_walkability(cells, solid).is_empty(), "timber: a fence blocks")
	_check((cells[34 * GRID + 36] as Dictionary).get("timber", &"") == &"x" and not (cells[34 * GRID + 37] as Dictionary).has("timber"), "timber: posts hold the first row of their block")
	var root: Node3D = Builder.build(cells, solid, 5)["root"]
	var on_fence := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				if v.y > 0.5 and v.y < 2.0 and v.x > 24.0 and v.x < 34.0 and v.z > 44.0 and v.z < 45.0:
					on_fence += 1
	_check(on_fence > 100, "timber: posts and rails stand on the fence's row (%d points)" % on_fence)
	root.free()

# A door of the Caves is a gate in a fence (plan item 118): a post and a low leaf of rails, in the fence's own line. The engine's "left" one
# stands in a fence along x, the "right" one in one along z: the other way round than in the Catacombs.
func _gate_case() -> void:
	const View = preload("res://scripts/native_25d_view.gd")
	_check(View.remake_door_cells([{"type": 74, "tile_x": 28, "tile_y": 44}, {"type": 75, "tile_x": 30, "tile_y": 50}]) == {Vector2i(28, 44): &"ne", Vector2i(30, 50): &"nw"},
		"gate: the left one runs along x, the right one along z")
	Kit.set_theme(&"caves")
	for key: String in ["ne", "nw"]:
		var lv := _level()
		var cells: Array = lv[0]
		var solid: PackedByteArray = lv[1]
		var mt := _mega()
		var at := func(k: int) -> Vector2i: return Vector2i(k, 44) if key == "ne" else Vector2i(44, k)
		for k in range(24, 34):
			var c: Vector2i = at.call(k)
			mt[((c.y - 16) >> 1) * 40 + ((c.x - 16) >> 1)] = 134 if key == "ne" else 135
			solid[c.y * GRID + c.x] = 1
		var gate: Vector2i = at.call(28)
		(cells[gate.y * GRID + gate.x] as Dictionary)[key] = &"door"
		Terrain.mark(cells, solid, mt, &"caves")
		var built := Builder.build(cells, solid, 5)
		var leaf: Node3D = built["doors"].get(gate)
		_check(leaf != null, "gate %s: it has its leaf" % key)
		if leaf == null:
			continue
		var box := func(node: Node3D) -> AABB:      # along the fence, up, across it
			var out := AABB()
			for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
				var xf := mi.transform
				var p := mi.get_parent() as Node3D
				while p != null and p != node:
					xf = p.transform * xf
					p = p.get_parent() as Node3D
				var b := xf * mi.get_aabb()
				out = b if out.size == Vector3.ZERO else out.merge(b)
			return out if key == "ne" else AABB(Vector3(out.position.z, out.position.y, out.position.x), Vector3(out.size.z, out.size.y, out.size.x))
		var shut: AABB = box.call(leaf)
		_check(shut.size.x > 0.7 and shut.position.x > 0.0 and shut.end.x < 1.02, "gate %s: shut it closes the gap %s" % [key, shut])
		_check(shut.position.z > 0.35 and shut.end.z < 0.75, "gate %s: in the fence's line %s" % [key, shut])
		_check(shut.end.y > 1.3 and shut.end.y < 1.9, "gate %s: as high as the fence, no door of a house (%.2f)" % [key, shut.end.y])
		Kit.set_door_open(leaf, 1.0)
		var open: AABB = box.call(leaf)
		_check(open.size.x < 0.3 and open.end.x < 0.35 and open.position.z < 0.0, "gate %s: open it stands beside the way, away from the camera %s" % [key, open])
		var high := 0.0
		var root: Node3D = built["root"]
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if leaf.is_ancestor_of(mi):
				continue
			for s in mi.mesh.get_surface_count():
				for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var w := mi.transform * v
					if w.x > gate.x and w.x < gate.x + 1.0 and w.z > gate.y and w.z < gate.y + 1.0:
						high = maxf(high, w.y)
		_check(high > 1.76 and high < 2.15, "gate %s: its post is a little higher than the fence's, without a wall (%.2f)" % [key, high])
		root.free()

func _initialize() -> void:
	_terrain_case(&"caves")
	_terrain_case(&"hive")
	_crack_case()
	_cut_case()
	_pool_case()
	_pod_case()
	_timber_case()
	_gate_case()
	print("ALL PASS" if not _failed else "SOME FAILED")
	quit(1 if _failed else 0)
