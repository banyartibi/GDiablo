extends SceneTree
# Plan item 114: what the original paints on its pieces (rubble, blood, water, fallen walls, statues, lava on a pillar) and the Definitive
# Edition look builds: the tables, the cells they give, and the geometry that comes of it. Engine-free.

const PS = preload("res://scripts/remake/dungeon/piece_structure.gd")
const Dressing = preload("res://scripts/remake/dungeon/piece_dressing.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Props = preload("res://scripts/remake/dungeon/cathedral_props.gd")
const Reader = preload("res://scripts/remake/dungeon/cathedral_reader.gd")
const Blood = preload("res://scripts/remake/dungeon/cathedral_blood.gd")
const GRID := 112
var _failed := false

func _check(ok: bool, what: String) -> void:
	print("  %s: %s" % ["PASS" if ok else "FAIL", what])
	_failed = _failed or not ok

func _initialize() -> void:
	_test_tables()
	_test_cells()
	_test_spill()
	_test_rubble()
	_test_fallen_wall()
	_test_level()
	print("FAIL: test_remake_piece_dressing" if _failed else "ALL PASS")
	quit(1 if _failed else 0)

func _grid(fill: int) -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(GRID * GRID)
	g.fill(fill)
	return g

func _test_tables() -> void:
	var odd := []
	for theme: StringName in Dressing.RUBBLE:
		for p: int in Dressing.RUBBLE[theme]:
			if int(Dressing.RUBBLE[theme][p]) < 1 or int(Dressing.RUBBLE[theme][p]) > 10:
				odd.append([theme, p])
	for theme: StringName in Dressing.WALLS:
		for p: int in Dressing.WALLS[theme]:
			var kind: StringName = Dressing.WALLS[theme][p].get("wall_thing", &"")
			if kind != &"" and not kind in Props.KINDS:
				odd.append([theme, p, kind])
	for theme: StringName in PS.THINGS:
		for p: int in PS.THINGS[theme]:
			for key in ["wall_thing", "stands"]:
				var kind: StringName = PS.THINGS[theme][p].get(key, &"")
				if kind != &"" and not kind in Props.KINDS:
					odd.append([theme, p, kind])
	_check(odd.is_empty(), "every amount is 1 to 10 and every thing is a known object %s" % [odd])

func _test_cells() -> void:
	var mega := PackedInt32Array()
	mega.resize(40 * 40)
	mega.fill(13)
	var cells := Reader.cell_structure(mega)
	var g := _grid(8)
	g[30 * GRID + 30] = 285
	g[30 * GRID + 32] = 184
	Dressing.dress(cells, g, &"cathedral")
	_check(int(cells[30 * GRID + 30].get("rubble", 0)) > 0 and cells[30 * GRID + 32].get("wall_thing", &"") == &"tapestry", "a piece with rubble or a tapestry says so in its cell")
	_check(not cells[30 * GRID + 34].has("rubble") and not Reader.cell_structure(mega)[30 * GRID + 30].has("rubble"), "its neighbours, and the table the cells come from, stay as they were")
	var other := Reader.cell_structure(mega)
	Dressing.dress(other, g, &"hell")
	_check(not other[30 * GRID + 30].has("rubble"), "the same number is another piece in another place")

func _test_spill() -> void:
	var g := _grid(8)
	g[40 * GRID + 40] = 395
	g[40 * GRID + 50] = 439
	var cells := Blood.lay(g, &"catacombs")
	var at := func(x: int) -> Color: return Blood.picture.get_pixel(x, 40)
	_check(cells.size() == 2 and at.call(40).r > 0.6 and at.call(40).b < 0.01 and at.call(50).b > 0.6 and at.call(50).r < 0.01, "the Catacombs have blood and damp of their own (%d cells)" % cells.size())
	g.fill(383)
	g[40 * GRID + 40] = 8
	_check(Blood.lay(g, &"crypt").is_empty(), "the Butcher's pieces are nothing in the Crypt")
	Blood.lay(PackedInt32Array())

func _box(root: Node3D) -> AABB:
	var box := AABB()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var b := mi.transform * mi.mesh.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	return box

func _test_rubble() -> void:
	Kit.set_theme(Kit.THEME_CATACOMBS)
	var few := Kit.build_rubble(5, 2, [])
	var many := Kit.build_rubble(5, 10, [])
	var a := _box(few)
	var b := _box(many)
	var inside := func(x: AABB) -> bool: return x.position.x > -0.02 and x.end.x < 1.02 and x.position.z > -0.02 and x.end.z < 1.02
	_check(inside.call(a) and inside.call(b), "rubble stays on its cell")
	_check(b.end.y < 0.30, "and low: people walk over it (%.2f)" % b.end.y)
	var tris := func(n: Node3D) -> int:
		var k := 0
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				k += (mi.mesh as ArrayMesh).surface_get_array_len(s) / 3
		return k
	_check(tris.call(many) > 2 * tris.call(few) and tris.call(many) < 3000, "more of it is more stones (%d, %d triangles)" % [tris.call(few), tris.call(many)])
	var heap := Kit.build_rubble(5, 10, [Kit.Edge.NW])
	_check(_box(heap).end.y > b.end.y + 0.1, "at a fallen wall it is heaped up")
	for n: Node3D in [few, many, heap]:
		n.free()

func _test_fallen_wall() -> void:
	Kit.set_theme(Kit.THEME_CATACOMBS)
	for edge in [Kit.Edge.NW, Kit.Edge.NE]:
		var whole := Kit.build_wall(edge, 9, false, &"plain")
		var broken := Kit.build_wall(edge, 9, false, &"collapsed")
		_check(absf(_box(whole).end.y - _box(broken).end.y) < 0.02, "a fallen wall is as high as a whole one: the cap still lies on it")
		_check(_deep(broken, edge) > _deep(whole, edge) + 0.1, "and has a hole in its face (%.2f, %.2f)" % [_deep(broken, edge), _deep(whole, edge)])
		whole.free()
		broken.free()
	Kit.set_theme(Kit.THEME_CRYPT)
	var stands := 0
	for s in 40:
		var w := Kit.build_wall(Kit.Edge.NW, s, false, &"")
		stands += int(_box(w).end.x > Kit.WALL_THICKNESS + 0.32)
		w.free()
	_check(stands == 0, "no wall of the Crypt brings a statue of its own: they stand where the level's pieces have them")
	Kit.set_theme(Kit.THEME_CATHEDRAL)

# how far behind the face the wall's middle lies, at most
func _deep(root: Node3D, edge: int) -> float:
	var out := 0.0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in v.size():
				var depth := v[i].x if edge == Kit.Edge.NW else v[i].z
				var front := n[i].x if edge == Kit.Edge.NW else n[i].z
				if front > 0.7 and v[i].y > 0.9 and v[i].y < 1.7:
					out = maxf(out, Kit.WALL_THICKNESS - depth)
	return out

func _test_level() -> void:
	Kit.set_theme(Kit.THEME_CATACOMBS)
	var cells: Array = []
	cells.resize(GRID * GRID)
	for i in cells.size():
		cells[i] = {"nw": &"", "ne": &"", "column": false, "floor": &"void"}
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	solid.fill(1)
	for y in range(20, 26):
		for x in range(20, 26):
			cells[y * GRID + x] = {"nw": &"wall" if x == 20 else &"", "ne": &"", "column": false, "floor": &"stone"}
			solid[y * GRID + x] = 1 if x == 20 else 0
	var bare: Dictionary = Builder.build(cells, solid, 3)
	cells[22 * GRID + 23]["rubble"] = 8
	cells[23 * GRID + 20].merge({"rubble": 10, "wall_variant": &"collapsed"})
	var dressed: Dictionary = Builder.build(cells, solid, 3)
	_check(Builder.verify_walkability(cells, solid).is_empty(), "what lies on a floor blocks nobody")
	var parts := func(r: Dictionary) -> int: return (r["root"] as Node3D).find_children("*", "MeshInstance3D", true, false).size()
	var len_of := func(r: Dictionary) -> int:
		var k := 0
		for mi: MeshInstance3D in (r["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				k += (mi.mesh as ArrayMesh).surface_get_array_len(s)
		return k
	_check(len_of.call(dressed) > len_of.call(bare) and parts.call(dressed) == parts.call(bare), "it is part of the level's own meshes, no node of its own")
	(bare["root"] as Node).free()
	(dressed["root"] as Node).free()
	Kit.set_theme(Kit.THEME_CATHEDRAL)
