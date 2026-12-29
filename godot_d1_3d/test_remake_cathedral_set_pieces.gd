extends SceneTree

# Remake Cathedral Tasks 14-15: locating the Butcher's room and the Skeleton King's tomb in the megatile grid, the
# dressing (inside the room, deterministic), and the builder's tall-wall cells (Rule #3). Synthetic data only.

const SetPieces = preload("res://scripts/remake/dungeon/cathedral_set_pieces.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")

const GRID := 112

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS: " + msg)
	else:
		_fail(msg)

func _grid_with(pattern: Dictionary, at: Vector2i) -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(40 * 40)
	g.fill(13)
	var size: Vector2i = pattern["size"]
	var t: PackedInt32Array = pattern["tiles"]
	for j in size.y:
		for i in size.x:
			if t[j * size.x + i] != 0:
				g[(at.y + j) * 40 + at.x + i] = t[j * size.x + i]
	return g

func _pattern() -> Dictionary:
	return {"size": Vector2i(3, 3), "tiles": PackedInt32Array([91, 92, 0, 80, 0, 81, 85, 88, 87])}

func _test_locate() -> void:
	var p := _pattern()
	var g := _grid_with(p, Vector2i(5, 7))
	_check(SetPieces.locate(g, p) == Vector2i(5, 7), "locate finds the pattern at its megatile")
	var edge := _grid_with(p, Vector2i(37, 37))
	_check(SetPieces.locate(edge, p) == Vector2i(37, 37), "locate finds it in the last corner")
	g[7 * 40 + 5] = 99   # one tile of the pattern differs
	_check(SetPieces.locate(g, p) == Vector2i(-1, -1), "locate rejects a near miss")
	_check(SetPieces.locate_fuzzy(g, p, 0.8) == Vector2i(5, 7), "locate_fuzzy accepts a near miss above its share")
	_check(SetPieces.locate_fuzzy(g, p, 0.95) == Vector2i(-1, -1), "locate_fuzzy rejects it below the share")
	_check(SetPieces.resolve(SetPieces.best_match(g, p), 0.8) == Vector2i(5, 7), "resolve takes the result of one scan")
	var m := SetPieces.best_match(g, p)
	_check(absf(float(m["share"]) - 6.0 / 7.0) < 0.001 and float(m["second"]) < float(m["share"]), "best_match reports the share and a runner-up")
	# a twin of the pattern one step away scores within 0.05: ambiguous, rejected
	var twin := _grid_with(p, Vector2i(5, 7))
	for j in 3:
		for i in 3:
			if (p["tiles"] as PackedInt32Array)[j * 3 + i] != 0:
				twin[(20 + j) * 40 + 20 + i] = (p["tiles"] as PackedInt32Array)[j * 3 + i]
	twin[7 * 40 + 5] = 99
	twin[20 * 40 + 20 + 1] = 99
	_check(SetPieces.locate_fuzzy(twin, p, 0.8) == Vector2i(-1, -1), "a fuzzy match with a twin of equal score is rejected")
	_check(SetPieces.locate_fuzzy(g, p, 0.8) == Vector2i(5, 7), "a lone fuzzy match above the share is accepted")
	var zeros := {"size": Vector2i(2, 2), "tiles": PackedInt32Array([0, 0, 0, 0])}
	_check(SetPieces.locate(_grid_with(p, Vector2i(1, 1)), zeros) == Vector2i(-1, -1), "an all-keep pattern matches nothing")
	_check(SetPieces.locate(PackedInt32Array(), p) == Vector2i(-1, -1), "an empty grid matches nothing")
	var keep := {"size": Vector2i(3, 3), "tiles": PackedInt32Array([91, 0, 0, 0, 0, 0, 0, 0, 87])}
	_check(SetPieces.locate(_grid_with(p, Vector2i(2, 2)), keep) == Vector2i(2, 2), "zero entries keep: only the non-zero ones count")
	_check(SetPieces.cell_origin(Vector2i(5, 7)) == Vector2i(26, 30), "megatile (i, j) is cell (16 + 2i, 16 + 2j)")

# Arkaine's Valor (plan item 118): the engine lays the room shut (blood2.dun) and changes it to the open one (blood1.dun) stone by stone. It
# is found in every state, and dressed only where the two are the same, so that nothing jumps when it opens.
func _test_two_states() -> void:
	var open := {"size": Vector2i(3, 4), "tiles": PackedInt32Array([91, 92, 93, 80, 0, 81, 85, 88, 87, 70, 71, 72])}
	var shut := {"size": Vector2i(3, 4), "tiles": PackedInt32Array([145, 145, 145, 143, 145, 143, 85, 88, 87, 70, 71, 72])}
	var both := SetPieces.two_states(open, shut)
	for state in 4:
		var g := _grid_with(shut, Vector2i(5, 7))
		if state > 0:                      # a part of it is open
			for j in 2:
				for i in state:
					g[(7 + j) * 40 + 5 + i] = (open["tiles"] as PackedInt32Array)[j * 3 + i] if (open["tiles"] as PackedInt32Array)[j * 3 + i] != 0 else 3
		_check(SetPieces.locate_fuzzy(g, both, 0.9) == Vector2i(5, 7), "two states: found with %d of 3 columns open" % state)
	_check(both["part"] == Rect2i(0, 2, 3, 2), "two states: dressed below the rows that change (%s)" % [both["part"]])
	_check(SetPieces.VALOR.has("shut"), "two states: Arkaine's Valor has both")

func _test_quest_gate() -> void:
	var active := [{"id": 6, "state": 2, "is_finished": false}, {"id": 12, "state": 2, "is_finished": true}]
	_check(SetPieces.quest_active(active, 6) and not SetPieces.quest_active(active, 12) and not SetPieces.quest_active(active, 99), "a quest counts when listed, generated and not finished")
	_check(not SetPieces.quest_active([{"id": 6, "state": 0, "is_finished": false}], 6), "state 0 (not available) is not active")
	_check(SetPieces.pieces_for(2, active).size() == 1 and SetPieces.pieces_for(3, active).is_empty() and SetPieces.pieces_for(1, active).is_empty(), "only active quests' pieces on their own level")
	_check(SetPieces.pieces_for(3, null).size() == 1 and SetPieces.pieces_for(2, []).is_empty(), "no quest list: the level's piece; an empty list: none")

func _test_tall_cells() -> void:
	var pg := PackedInt32Array()
	pg.resize(GRID * GRID)
	pg[30 * GRID + 40] = 180
	pg[31 * GRID + 40] = 188
	pg[32 * GRID + 40] = 168
	var t := SetPieces.tall_cells(pg)
	_check(t.size() == 2 and t.has(Vector2i(40, 30)) and t.has(Vector2i(40, 31)), "tall cells are the cells of pieces 180 and 185..188")
	_check(SetPieces.tall_cells(PackedInt32Array()).is_empty(), "no piece grid, no tall cells")
	# the builder builds a plain wall tall for those cells
	var cells: Array = []
	cells.resize(GRID * GRID)
	for k in cells.size():
		cells[k] = {"floor": &"void", "nw": &"", "ne": &"", "column": false}
	cells[30 * GRID + 40] = {"floor": &"stone", "nw": &"", "ne": &"wall", "column": false}
	cells[30 * GRID + 41] = {"floor": &"stone", "nw": &"", "ne": &"wall", "column": false}
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	solid.fill(1)
	var plain := Builder.build(cells, solid, 3)
	var tall := Builder.build(cells, solid, 3, {Vector2i(40, 30): true})
	var h_plain := ((plain["walls"] as Dictionary)[Vector2i(40, 30)] as Array)[0].mesh.get_aabb().size.y as float
	var h_tall := ((tall["walls"] as Dictionary)[Vector2i(40, 30)] as Array)[0].mesh.get_aabb().size.y as float
	var h_other := ((tall["walls"] as Dictionary)[Vector2i(41, 30)] as Array)[0].mesh.get_aabb().size.y as float
	_check(absf(h_tall - Kit.TALL_WALL_HEIGHT) < 0.01, "a tall wall is TALL_WALL_HEIGHT high (%.2f)" % h_tall)
	_check(h_tall > h_plain + 0.5 and absf(h_other - h_plain) < 0.01, "a tall cell's wall is built tall, its neighbour's is not (%.2f vs %.2f)" % [h_tall, h_plain])
	(plain["root"] as Node).free()
	(tall["root"] as Node).free()

# A walled room: wall cells along its north (NE edges) and west (NW edges) side, plain floor inside, the rest void.
func _room(origin: Vector2i, size: Vector2i, void_inside: bool = false) -> Array:
	var cells: Array = []
	cells.resize(GRID * GRID)
	for k in cells.size():
		cells[k] = {"floor": &"void", "nw": &"", "ne": &"", "column": false}
	for y in range(origin.y, origin.y + size.y):
		for x in range(origin.x, origin.x + size.x):
			var c := {"floor": &"stone", "nw": &"", "ne": &"", "column": false}
			if void_inside and y > origin.y and x > origin.x:
				c["floor"] = &"void"
			if y == origin.y and x > origin.x:
				c["ne"] = &"wall"
			elif x == origin.x and y > origin.y:
				c["nw"] = &"wall"
			elif x == origin.x and y == origin.y:
				c["column"] = true
			cells[y * GRID + x] = c
	return cells

func _count_meshes(n: Node) -> int:
	var k := 1 if n is MeshInstance3D else 0
	for c in n.get_children():
		k += _count_meshes(c)
	return k

# Every prop node sits on a plain floor cell of the room; every mesh is inside the rectangle.
func _inside(node: Node3D, rect: Rect2, label: String) -> void:
	var bad := 0
	var stack: Array = [[node, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var n: Node3D = e[0]
		var xf: Transform3D = e[1]
		for c in n.get_children():
			var c3 := c as Node3D
			if c3 != null:
				stack.append([c3, xf * c3.transform])
		var m := n as MeshInstance3D
		if m != null and m.mesh != null:
			var box: AABB = (xf * m.mesh.get_aabb()) if n != node else m.mesh.get_aabb()
			var xz := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
			if not rect.grow(0.2).encloses(xz):
				bad += 1
				print("  outside: %s %s" % [m.name, xz])
	_check(bad == 0, "%s: every mesh stays inside the room's cells (%d outside)" % [label, bad])

# Final review I-2: the solid-looking dressing on walkable cells (named nodes) is off the depth layer, so it cannot cut
# 2D sprites; flat dressing (blood pools, the block's blood) stays on layer 1.
func _layers_of(n: Node) -> Array:
	var out: Array = []
	for mi in n.find_children("*", "GeometryInstance3D", true, false):
		out.append((mi as GeometryInstance3D).layers)
	if n is GeometryInstance3D:
		out.append((n as GeometryInstance3D).layers)
	return out

func _all_layers(n: Node, want: int) -> bool:
	var l := _layers_of(n)
	if l.is_empty():
		return false
	for v in l:
		if int(v) != want:
			return false
	return true

func _solid_dressing_off_depth(room: Node, solid_paths: Array, flat_paths: Array) -> bool:
	var off := 1 << (SetPieces.NO_DEPTH_LAYER - 1)
	for p in solid_paths:
		var n := room.get_node_or_null(p as String)
		if n == null:
			return false
		for c in (n.get_children() if (p as String).ends_with("Hooks") or (p as String).ends_with("Candles") else [n]):
			if not _all_layers(c, off):
				print("    solid prop on the depth layer: %s" % str(p))
				return false
	for p in flat_paths:
		var n := room.get_node_or_null(p as String)
		if n == null or not _all_layers(n, 1):
			return false
	return true

# RC-3: the big dressing stands against the walls and the depth camera sees it, like the flat dressing. It leaves out one
# layer only (remake_dungeon_layer.gd); candles are in another of their own, ObjectStore.FLAME_HOLDER.
func _dressing_on_depth(room: Node, paths: Array) -> bool:
	for p in paths:
		var n := room.get_node_or_null(p as String)
		var layers := _layers_of(n) if n != null else []
		if layers.is_empty() or layers.any(func(l): return (int(l) & ~(1 << (SetPieces.NO_DEPTH_LAYER - 1))) == 0):
			print("    not on the depth layer: %s" % str(p))
			return false
	return true

# A world position's cell is a wall-side cell of the room (a room cell right inside a wall face).
func _at_wall(pos: Vector3, wall_side: Dictionary, push: float = 0.0) -> bool:
	for v in wall_side.keys():
		var c: Vector2i = v
		var tw: Vector2i = wall_side[c]
		var centre := Vector3(float(c.x) + 0.5, 0.0, float(c.y) + 0.5) + Vector3(float(tw.x), 0.0, float(tw.y)) * push
		if Vector2(pos.x, pos.z).distance_to(Vector2(centre.x, centre.z)) <= 0.2:
			return true
	return false

func _test_butcher() -> void:
	var origin := Vector2i(24, 30)
	var size := Vector2i(12, 12)
	var cells := _room(origin + Vector2i(2, 2), size - Vector2i(3, 3))
	var root := Node3D.new()
	SetPieces.dress_butcher(root, origin, 77, size, cells)
	var room := root.get_node_or_null("ButcherRoom") as Node3D
	_check(room != null, "dress_butcher adds a ButcherRoom node")
	if room == null:
		root.free()
		return
	_check(room.get_node_or_null("ButcherBlock") != null, "a butcher's block")
	_check(room.get_node_or_null("Hooks") == null, "no bodies of its own: the engine's twelve hang there (item 94)")
	_check(room.get_node_or_null("Blood") == null, "no blood of its own: it lies in the stone (item 101)")
	var bodies := SetPieces.BUTCHER_BODIES.map(func(c: Vector2i) -> Vector2i: return origin + c)
	var in_the_way := 0
	for n in room.get_node("Remains").get_children() + [room.get_node("ButcherBlock")]:
		var np := (n as Node3D).position
		if bodies.has(Vector2i(int(floor(np.x)), int(floor(np.z)))):
			in_the_way += 1
	_check(in_the_way == 0, "block, skulls and bones keep out of the engine bodies' cells (%d in the way)" % in_the_way)
	_inside(room, Rect2(Vector2(origin + Vector2i(2, 2)), Vector2(size - Vector2i(3, 3))), "butcher")
	_check(_dressing_on_depth(room, ["ButcherBlock", "Remains"]), "butcher: the block and the bones are on the depth layer (RC-3)")
	# a wall's gore hugs a wall face
	var rect := Rect2i(origin + Vector2i(2, 2), size - Vector2i(3, 3))
	var faces := SetPieces.wall_faces(rect, cells, SetPieces._set_of(SetPieces.room_cells(rect, cells)))
	# RC-3: the block stands against a wall
	var ws := SetPieces._wall_side_cells(faces, SetPieces._set_of(SetPieces.room_cells(rect, cells)))
	_check(_at_wall((room.get_node("ButcherBlock") as Node3D).position, ws, SetPieces.BLOCK_WALL_PUSH), "the butcher's block stands against a wall (RC-3)")
	_check(faces.size() > 10, "wall faces found on the room's walls (%d)" % faces.size())
	# deterministic
	var root2 := Node3D.new()
	SetPieces.dress_butcher(root2, origin, 77, size, cells)
	var a := (root.get_node("ButcherRoom/Remains").get_child(-1) as Node3D).position
	var b := (root2.get_node("ButcherRoom/Remains").get_child(-1) as Node3D).position
	_check(a.is_equal_approx(b) and _count_meshes(root) == _count_meshes(root2), "same seed, same room")
	var root3 := Node3D.new()
	SetPieces.dress_butcher(root3, origin, 78, size, cells)
	_check(not (root3.get_node("ButcherRoom/Remains").get_child(-1) as Node3D).position.is_equal_approx(a), "another seed, another room")
	# no cells: the whole rectangle is open floor
	var bare := Node3D.new()
	SetPieces.dress_butcher(bare, origin, 5, size)
	_check(bare.get_node("ButcherRoom/Remains").get_child_count() >= 3, "without a structure grid the rectangle is open floor")
	# a rectangle with no open floor adds an empty room and does not crash
	var shut := Node3D.new()
	SetPieces.dress_butcher(shut, Vector2i(80, 80), 5, size, cells)
	_check(shut.get_node("ButcherRoom").get_child_count() == 0, "a rectangle with no floor gets nothing")
	for r in [root, root2, root3, bare, shut]:
		(r as Node).free()

# Catacombs quest rooms (2026-12-13): every recipe dresses its room inside the rectangle, deterministically, and
# only the Catacombs levels look for them.
func _test_recipes() -> void:
	var origin := Vector2i(30, 30)
	var size := Vector2i(12, 12)
	var cells := _room(origin + Vector2i(2, 2), size - Vector2i(3, 3))
	for kind in SetPieces.RECIPES:
		var root := Node3D.new()
		SetPieces.dress_recipe(root, kind, origin, 11, size, cells)
		var room := root.get_child(0) as Node3D
		_check(room != null and room.get_child_count() >= 6, "%s room dressed (%d props)" % [kind, room.get_child_count() if room else 0])
		_inside(room, Rect2(Vector2(origin + Vector2i(2, 2)), Vector2(size - Vector2i(3, 3))), str(kind))
		var again := Node3D.new()
		SetPieces.dress_recipe(again, kind, origin, 11, size, cells)
		_check(_count_meshes(root) == _count_meshes(again), "%s: same seed, same room" % kind)
		root.free()
		again.free()
	# plan item 153: Diablo's first room had a pentagram of ours round its lever, where the original has bare floor, and a
	# candle before it; the player took it for the way on and did not see the lever
	for seed in 8:
		var root := Node3D.new()
		SetPieces.dress_recipe(root, &"diablo_room", origin, seed, size, _room(origin, size))
		var room := root.get_child(0)
		_check(room.get_node_or_null("Pentagram") == null, "no pentagram where none leads anywhere")
		var lever := Vector2(origin + SetPieces.CLEAR[&"diablo_room"]) + Vector2(0.5, 0.5)
		var near := room.get_children().filter(func(n): return Vector2(n.position.x, n.position.z).distance_to(lever) < 2.0)
		_check(near.is_empty() and room.get_child_count() >= 4, "the lever stands free (%s, %d things)" % [near, room.get_child_count()])
		root.free()
	_check(SetPieces.pieces_for(5, null).size() == 1 and SetPieces.pieces_for(6, null).size() == 1 and SetPieces.pieces_for(7, null).size() == 1, "levels 5, 6, 7 each have their quest room")

func _test_tomb_chamber() -> void:
	var origin := Vector2i(40, 20)
	var size := Vector2i(14, 14)
	var cells := _room(origin + Vector2i(2, 2), size - Vector2i(3, 3), true)
	var root := Node3D.new()
	SetPieces.dress_tomb(root, origin, 4, size, cells)
	var tomb := root.get_node("SkeletonKingTomb")
	_check(tomb.get_node_or_null("ChamberFloor") != null and tomb.get_node_or_null("RoyalSarcophagus") != null, "a void-floored chamber gets a floor and a sarcophagus")
	root.free()

func _floor_vertices(tomb: Node) -> int:
	var mi := tomb.get_node_or_null("ChamberFloor") as MeshInstance3D
	return 0 if mi == null else mi.mesh.surface_get_array_len(0)

func _test_tomb_blocked() -> void:
	var origin := Vector2i(40, 20)
	var size := Vector2i(14, 14)
	var cells := _room(origin + Vector2i(2, 2), size - Vector2i(3, 3), true)
	var all := Node3D.new()
	SetPieces.dress_tomb(all, origin, 4, size, cells)
	var blocked := PackedByteArray()
	blocked.resize(GRID * GRID)
	blocked[26 * GRID + 48] = 1   # one engine-solid cell inside the chamber
	var part := Node3D.new()
	SetPieces.dress_tomb(part, origin, 4, size, cells, blocked)
	var a := _floor_vertices(all.get_node("SkeletonKingTomb"))
	var b := _floor_vertices(part.get_node("SkeletonKingTomb"))
	_check(a > 0 and b == a - 6, "an engine-solid chamber cell gets no flagstones (%d -> %d vertices)" % [a, b])
	all.free()
	part.free()

func _test_tomb() -> void:
	var origin := Vector2i(40, 20)
	var size := Vector2i(14, 14)
	var cells := _room(origin + Vector2i(2, 2), size - Vector2i(3, 3))
	var root := Node3D.new()
	SetPieces.dress_tomb(root, origin, 91, size, cells)
	var tomb := root.get_node_or_null("SkeletonKingTomb") as Node3D
	_check(tomb != null, "dress_tomb adds a SkeletonKingTomb node")
	if tomb != null:
		_check(_dressing_on_depth(tomb, ["RoyalSarcophagus", "Candles"]), "tomb: the sarcophagus and candles are on the depth layer (RC-3)")
	if tomb == null:
		root.free()
		return
	var sarc := tomb.get_node_or_null("RoyalSarcophagus") as Node3D
	_check(sarc != null and sarc.scale.x > 1.1, "a royal sarcophagus, larger than the common one")
	if sarc != null:
		var rect := Rect2i(origin + Vector2i(2, 2), size - Vector2i(3, 3))
		var open_set := SetPieces._set_of(SetPieces.room_cells(rect, cells, true))
		if open_set.is_empty():
			open_set = SetPieces._set_of(SetPieces.room_cells(rect, cells))
		var ws := SetPieces._wall_side_cells(SetPieces.wall_faces(rect, cells, open_set), open_set)
		_check(_at_wall(sarc.position, ws, SetPieces.SARCOPHAGUS_WALL_PUSH), "it lies against a wall (RC-3)")
		var centre := Vector2(float(origin.x) + 2.0 + float(size.x - 3) * 0.5, float(origin.y) + 2.0 + float(size.y - 3) * 0.5)
		_check(Vector2(sarc.position.x, sarc.position.z).distance_to(centre) < float(size.x) * 0.5, "on the wall nearest the middle of the room")
	_check(tomb.get_node("Candles").get_child_count() == 2, "candles at its two ends")
	var banners := tomb.get_node("Banners").get_child_count()
	_check(banners >= 1 and banners <= 4, "banners on the walls: %d" % banners)
	for b in tomb.get_node("Banners").get_children():
		var bn := b as Node3D
		var wc := Vector2i(int(floor(bn.position.x)), int(floor(bn.position.z)))
		var c: Dictionary = cells[wc.y * GRID + wc.x]
		if c["ne"] != &"wall" and c["nw"] != &"wall":
			_fail("a banner hangs on a cell without a wall at %s" % wc)
	var flames := 0
	var stack: Array[Node] = [tomb]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is OmniLight3D:
			flames += 1
	_check(flames >= 2, "the candles carry flame lights (%d)" % flames)
	_inside(tomb, Rect2(Vector2(origin + Vector2i(2, 2)), Vector2(size - Vector2i(3, 3))), "tomb")
	root.free()

# The real fixtures (DevilutionX/test/fixtures/levels/l1data, tracked test data): the room is the walled interior, not the
# floor round it; the tomb's chamber is the Dirt fill and gets a floor.
func _fixture_cells(name: String, at: Vector2i) -> Array:
	var Reader = load("res://scripts/remake/dungeon/cathedral_reader.gd")
	var dun: Dictionary = Reader.parse_dun(FileAccess.get_file_as_bytes(ProjectSettings.globalize_path("res://").path_join("../DevilutionX/test/fixtures/levels/l1data/%s.dun" % name).simplify_path()))
	var m := PackedInt32Array()
	m.resize(1600)
	var sz: Vector2i = dun["size"]
	for j in sz.y:
		for i in sz.x:
			m[(at.y + j) * 40 + at.x + i] = (dun["tiles"] as PackedInt32Array)[j * sz.x + i]
	return Reader.cell_structure(m)

func _test_fixtures() -> void:
	var at := Vector2i(2, 16)
	var o := SetPieces.cell_origin(at)
	var bc := _fixture_cells("rnd6", at)
	var brect := Rect2i(o + Vector2i(2, 2), Vector2i(12, 12) - Vector2i(3, 3))
	var room := SetPieces.room_cells(brect, bc)
	var outside := 0
	for c in room:
		if c.x - o.x < 3 or c.y - o.y < 3 or c.x - o.x > 10 or c.y - o.y > 10:
			outside += 1
	_check(room.size() > 30 and room.size() < 80 and outside == 0, "the Butcher's room is its walled interior (%d cells, %d outside it)" % [room.size(), outside])
	var root := Node3D.new()
	SetPieces.dress_butcher(root, o, 3, Vector2i(12, 12), bc)
	_check(root.get_node("ButcherRoom/Remains").get_child_count() >= 4, "the real Butcher room gets its bones")
	_inside(root.get_node("ButcherRoom"), Rect2(Vector2(o + Vector2i(2, 2)), Vector2(10, 10)), "real butcher room")
	root.free()
	var tc := _fixture_cells("skngdo", at)
	var troot := Node3D.new()
	SetPieces.dress_tomb(troot, o, 3, Vector2i(14, 14), tc)
	var tomb := troot.get_node("SkeletonKingTomb")
	_check(tomb.get_node_or_null("ChamberFloor") != null, "the tomb's Dirt-fill chamber gets a floor")
	_check(tomb.get_node_or_null("RoyalSarcophagus") != null, "and the royal sarcophagus")
	_inside(tomb, Rect2(Vector2(o + Vector2i(2, 2)), Vector2(12, 12)), "real tomb")
	troot.free()

# Plan item 101: the blood lies where the original's pieces have it, and only there does a cell pay for it.
func _test_blood() -> void:
	const Blood = preload("res://scripts/remake/dungeon/cathedral_blood.gd")
	var pieces := PackedInt32Array()
	pieces.resize(GRID * GRID)
	pieces.fill(1)
	for y in range(30, 34):
		for x in range(30, 34):
			pieces[y * GRID + x] = 383
	pieces[50 * GRID + 60] = 218
	pieces[70 * GRID + 20] = 200
	var gory := Blood.lay(pieces)
	var map := Blood.picture
	_check(gory.size() == 18 and gory.has(Vector2i(30, 30)) and gory.has(Vector2i(60, 50)) and gory.has(Vector2i(20, 70)), "the room's cells, a floor's patch and a splashed wall are bloody (%d)" % gory.size())
	_check(map.get_pixel(31, 31).r > 0.99 and map.get_pixel(29, 31).r > 0.99 and map.get_pixel(29, 31).g < 0.01, "the room's floor is all blood, up to its walls, and nothing on the wall behind them")
	_check(map.get_pixel(60, 50).r > 0.5 and map.get_pixel(60, 50).r < 0.99 and map.get_pixel(61, 50).r < 0.01, "a patch is less than a room and stays on its cell")
	_check(map.get_pixel(20, 70).g > 0.5 and map.get_pixel(20, 70).r < 0.01, "a splashed wall leaves its floor clean")
	var cells := _room(Vector2i(30, 30), Vector2i(4, 4))
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	solid.fill(1)
	var built: Dictionary = Builder.build(cells, solid, 3, {}, gory)
	var plain: Dictionary = Builder.build(cells, solid, 3)
	_check(_gory_surfaces(built["root"]) > 0 and _gory_surfaces(plain["root"]) == 0, "bloody cells take the gory materials, a level without any takes none")
	_check(not Kit.gory, "and the next cell is built clean")
	(built["root"] as Node).free()
	(plain["root"] as Node).free()
	_check(Blood.lay(PackedInt32Array()).is_empty() and Blood.picture.get_pixel(31, 31).r < 0.01, "the next level starts clean")

func _gory_surfaces(n: Node) -> int:
	var k := 0
	var mi := n as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as ShaderMaterial
			if m != null and float(m.get_shader_parameter("gory") if m.get_shader_parameter("gory") != null else 0.0) > 0.5:
				k += 1
	for c in n.get_children():
		k += _gory_surfaces(c)
	return k

func _test_layer() -> void:
	var RemakeDungeonLayer = load("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
	var cells := _room(Vector2i(26, 32), Vector2i(11, 11))
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	for k in cells.size():
		solid[k] = 1 if Builder.blocks(cells[k] as Dictionary) else 0
	var level := {"cells": cells, "solidity": solid, "seed": 5, "objects": [], "lights": [],
		"set_pieces": [{"kind": &"butcher", "origin": Vector2i(4, 7), "size": Vector2i(6, 6)}, {"kind": &"tomb", "origin": Vector2i(4, 7), "size": Vector2i(7, 7)}],
		"tall_cells": {Vector2i(26, 30): true}}
	var layer = RemakeDungeonLayer.new()
	root.add_child(layer)
	layer.build(level, Vector2i(320, 180))
	var sp: Node3D = layer.set_piece_root
	_check(sp != null and sp.get_node_or_null("ButcherRoom") != null and sp.get_node_or_null("SkeletonKingTomb") != null, "the layer dresses the set pieces it is given")
	_check(layer.torch_lights().size() >= 2, "set piece candle flames join the torch list (%d)" % layer.torch_lights().size())
	var plain = RemakeDungeonLayer.new()
	root.add_child(plain)
	level.erase("set_pieces")
	plain.build(level, Vector2i(320, 180))
	_check(plain.set_piece_root == null, "no set pieces, no SetPieces node")
	layer.dispose()
	plain.dispose()

func _init() -> void:
	print("== test_remake_cathedral_set_pieces ==")
	_test_locate()
	_test_two_states()
	_test_quest_gate()
	_test_tall_cells()
	_test_butcher()
	_test_blood()
	_test_tomb()
	_test_recipes()
	_test_tomb_chamber()
	_test_tomb_blocked()
	_test_fixtures()
	_test_layer()
	if _failed:
		print("FAILED")
		quit(1)
		return
	print("OK")
	quit(0)
