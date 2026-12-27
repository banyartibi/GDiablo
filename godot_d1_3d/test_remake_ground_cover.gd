extends SceneTree

# Item 92: the Town's grass tufts and pebbles (ground_cover.gd) and the stream's flow map (remake_ground.gd).
# Run: ./scripts/run_tests.sh test_remake_ground_cover.gd

const Cover = preload("res://scripts/remake/town/ground_cover.gd")
const Ground = preload("res://scripts/remake/remake_ground.gd")
const Scatter = preload("res://scripts/remake/town/scatter.gd")
const MAP := Vector2i(20, 16)

var _failed := false

func _fail(msg: String) -> void:
	print("  FAIL: ", msg)
	_failed = true

# Grass, a path (x 5), a stream two cells wide that runs down the picture (x 12-13), a house, an entrance.
func _layout() -> Dictionary:
	var g := PackedByteArray()
	g.resize(MAP.x * MAP.y)
	for y in MAP.y:
		g[y * MAP.x + 5] = Ground.Ground.DIRT
		g[y * MAP.x + 12] = Ground.Ground.WATER
		g[y * MAP.x + 13] = Ground.Ground.WATER
	return {"ground": g, "houses": [Rect2i(1, 1, 3, 3)], "entrances": {"crypt": {"zone": Rect2i(8, 8, 2, 2), "trigger": Vector2i(10, 9)}},
		"trees": [Vector2i(16, 4)]}

func _cells(at: Dictionary) -> Dictionary:
	var out := {}
	for list in at["tufts"] + at["pebbles"]:
		for e in list:
			var o: Vector3 = (e[0] as Transform3D).origin
			var cell := Vector2i(int(floor(o.x)), int(floor(o.z)))
			out[cell] = int(out.get(cell, 0)) + 1
	return out

func _initialize() -> void:
	var layout := _layout()
	var g: PackedByteArray = layout["ground"]
	var at := Cover.places(layout, 7, MAP)   # the headless renderer keeps no MultiMesh transforms: the list is checked
	var a := Cover.build(layout, 7, MAP)
	var closed := Cover.closed_cells(layout)
	var places := _cells(at)
	var grown := 0
	for cell: Vector2i in places:
		if cell.x < 0 or cell.y < 0 or cell.x >= MAP.x or cell.y >= MAP.y or g[cell.y * MAP.x + cell.x] != Ground.Ground.GRASS or closed.has(cell):
			_fail("something grows on %s" % cell)
		grown += 1
	if grown < 120:
		_fail("only %d of the grass cells have tufts" % grown)
	for cell in [Vector2i(2, 2), Vector2i(9, 9), Vector2i(10, 9)]:
		if not closed.has(cell):
			_fail("%s (a house or an entrance) is not kept free" % cell)
	# owner's friend's phone, 2026-12-24: one MultiMesh for the whole Town drew 1.4 million triangles of it in every frame
	var kinds := {}
	var drawn := 0
	for c in a.get_children():
		kinds[str(c.name).get_slice("_at_", 0)] = true
		drawn += (c as MultiMeshInstance3D).multimesh.instance_count
	var listed := 0
	for list in at["tufts"] + at["pebbles"]:
		listed += list.size()
		var pieces: Dictionary = Scatter.pieces(list)
		var held := 0
		for piece: Vector2i in pieces:
			held += pieces[piece].size()
			for e in pieces[piece]:
				var o: Vector3 = (e[0] as Transform3D).origin
				if not Rect2(Vector2(piece * Scatter.PIECE), Vector2.ONE * Scatter.PIECE).has_point(Vector2(o.x, o.z)):
					_fail("%s lies outside its piece %s" % [o, piece])
		if held != list.size():
			_fail("%d of %d things are in a piece" % [held, list.size()])
	if kinds.size() > 6 or kinds.size() < 3 or a.get_child_count() <= kinds.size():
		_fail("%d kinds in %d pieces, want 3..6 kinds, each in more than one" % [kinds.size(), a.get_child_count()])
	for c in a.get_children():
		if str(c.name).begins_with("Pebbles"):
			var tris: int = (c as MultiMeshInstance3D).multimesh.mesh.get_faces().size() / 3
			if tris > 400:
				_fail("a pebble of some twenty pixels has %d triangles" % tris)
				break
	if drawn != listed:
		_fail("%d things listed, %d drawn" % [listed, drawn])
	if hash(at) != hash(Cover.places(layout, 7, MAP)) or hash(at) == hash(Cover.places(layout, 8, MAP)):
		_fail("the same seed must give the same places, another seed other ones")
	var bare := Cover.build({}, 7, MAP)
	if bare.get_child_count() != 0:
		_fail("a town without a ground has no grass")
	bare.free()
	a.free()

	var f: Vector3 = Ground.flow_at(g, MAP, Vector2i(12, 8))
	if absf(f.x) > 0.01 or f.y < 0.99 or f.z <= 0.0:
		_fail("the stream runs down the picture, got %s" % f)
	var img := (Ground.make_flow_map(g, MAP) as ImageTexture).get_image()
	if img != null and img.get_size() != MAP:
		_fail("the flow map has one texel per cell")
	var puddle := g.duplicate()
	puddle[3 * MAP.x + 17] = Ground.Ground.WATER
	puddle[3 * MAP.x + 18] = Ground.Ground.WATER
	if Ground.without_puddles(puddle, MAP) != g:
		_fail("two stray water cells become grass, the stream stays")
	var pond := PackedByteArray()
	pond.resize(MAP.x * MAP.y)
	for y in range(6, 9):
		for x in range(6, 9):
			pond[y * MAP.x + x] = Ground.Ground.WATER
	f = Ground.flow_at(pond, MAP, Vector2i(7, 7))
	if f.x != 0.0 or f.y != 0.0 or f.z < 0.99:
		_fail("a round pond stands still and is deep in the middle, got %s" % f)
	# the drawn stream: the same width however wide its cells are, dry on its banks
	for cells in [3, 4]:
		var wide := PackedByteArray()
		wide.resize(MAP.x * MAP.y)
		for y in MAP.y:
			for x in range(8, 8 + cells):
				wide[y * MAP.x + x] = Ground.Ground.WATER
		var river := (Ground.make_river_map(wide, MAP) as ImageTexture).get_image()
		var t: int = Ground.RIVER_TEXELS
		var wet := 0
		for i in MAP.x * t:
			wet += int(river.get_pixel(i, MAP.y * t / 2).r > 0.5)
		if absf(float(wet) / float(t) - 2.0 * Ground.RIVER_HALF) > 0.55 or river.get_pixel(8 * t, MAP.y * t / 2).r > 0.5:
			_fail("a stream of %d cells is drawn %.2f wide, want about %.2f" % [cells, float(wet) / float(t), 2.0 * Ground.RIVER_HALF])
	print("FAIL: test_remake_ground_cover" if _failed else "PASS: test_remake_ground_cover (%d cells grown)" % grown)
	quit(1 if _failed else 0)
