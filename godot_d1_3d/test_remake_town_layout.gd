extends SceneTree

# Remake P1 Task 2: Town layout from the engine's grids (pure function, synthetic data only).

const RemakeCottageGenerator = preload("res://scripts/remake/procgen/cottage_generator.gd")
const RemakeTownLayout = preload("res://scripts/remake/town/town_layout.gd")
const RemakeGround = preload("res://scripts/remake/remake_ground.gd")
const RemakeHouseGenerator = preload("res://scripts/remake/procgen/house_generator.gd")

# Merged AABB of every MeshInstance3D under top, in top's space (the nodes are not in a tree).
func _mesh_aabb(top: Node3D) -> AABB:
	var box := AABB()
	var have := false
	var stack: Array = [[top, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var n: Node = e[0]
		var xf: Transform3D = e[1]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var b: AABB = xf * (n as MeshInstance3D).mesh.get_aabb()
			box = b if not have else box.merge(b)
			have = true
		for c in n.get_children():
			stack.append([c, xf * (c as Node3D).transform if c is Node3D else xf])
	return box

const N := 112

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _img(h: int, floor_col: Color, top_col: Color = Color(0, 0, 0, 0)) -> Image:
	var img := Image.create(64, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var c := floor_col if y >= h - 32 else top_col
		if c.a <= 0.0:
			continue
		for x in 64:
			img.set_pixel(x, y, c)
	return img

func _stat(floor_col: Color, tall := false, green := 0.0) -> Dictionary:
	return {"tall": tall, "floor_color": floor_col, "top_color": floor_col, "green": green}

func _close(a: Color, b: Color) -> bool:
	# Image.FORMAT_RGBA8 quantises to 8 bits
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01

func _empty() -> Array:
	var grid := PackedInt32Array()
	grid.resize(N * N)
	var solid := PackedByteArray()
	solid.resize(N * N)
	solid.fill(1)
	return [grid, solid]

func _initialize() -> void:
	_test_roofs_from_below()
	# 1. piece_stats
	var s: Dictionary = RemakeTownLayout.piece_stats(_img(32, Color(0.2, 0.6, 0.2)))
	if s.tall or not _close(s.floor_color, Color(0.2, 0.6, 0.2)) or not _close(s.top_color, s.floor_color) or s.green < 0.99:
		_fail("flat green piece stats wrong: %s" % str(s))
	var t: Dictionary = RemakeTownLayout.piece_stats(_img(96, Color(0.5, 0.4, 0.3), Color(0.7, 0.1, 0.1)))
	if not t.tall or not _close(t.floor_color, Color(0.5, 0.4, 0.3)) or not _close(t.top_color, Color(0.7, 0.1, 0.1)) or t.green > 0.01:
		_fail("tall piece stats wrong: %s" % str(t))
	var tr: Dictionary = RemakeTownLayout.piece_stats(_img(64, Color(0.3, 0.5, 0.2), Color(0.1, 0.6, 0.1)))
	if not tr.tall or tr.green < 0.99:
		_fail("64-high piece should be tall (height > 40) and green: %s" % str(tr))
	# final review finding 2: the engine hands over gamma-corrected pieces (Rule #4: pow(c, exponent)); stats must
	# undo it so the river and roofs read the same at every gamma slider setting
	var base := Color(0.18, 0.22, 0.32)
	var e := 0.3   # brightest slider
	var bright := Color(pow(base.r, e), pow(base.g, e), pow(base.b, e))
	var gs: Dictionary = RemakeTownLayout.piece_stats(_img(32, bright), e)
	if absf(gs.floor_color.r - base.r) > 0.02 or absf(gs.floor_color.g - base.g) > 0.02 or absf(gs.floor_color.b - base.b) > 0.02:
		_fail("piece_stats should undo the palette gamma: got %s, want %s" % [str(gs.floor_color), str(base)])
	if not _failed:
		print("  PASS: piece_stats")

	# 2. ground colour rules (Town data, 2026-12-03: grass is nearly grey, so colour only finds water and
	#    reddish dirt; everything else walkable is grass)
	var g := _empty()
	var grid: PackedInt32Array = g[0]
	var solid: PackedByteArray = g[1]
	grid[0] = 1; grid[1] = 2; grid[2] = 3; grid[3] = 4; grid[4] = 5
	var stats := {
		1: _stat(Color(0.30, 0.31, 0.28)),   # Town grass: grey-olive
		2: _stat(Color(0.45, 0.33, 0.30)),   # reddish dirt patch
		3: _stat(Color(0.5, 0.5, 0.5)),      # neutral grey: grass too
		4: _stat(Color(0.18, 0.22, 0.32)),   # river blue
	}
	var r: Dictionary = RemakeTownLayout.classify(grid, solid, stats)
	var gr: PackedByteArray = r.ground
	var want := [RemakeGround.Ground.GRASS, RemakeGround.Ground.DIRT, RemakeGround.Ground.GRASS, RemakeGround.Ground.WATER, RemakeGround.Ground.GRASS]
	for i in 5:
		if gr[i] != want[i]:
			_fail("ground cell %d = %d, want %d" % [i, gr[i], want[i]])
	if gr.size() != N * N:
		_fail("ground size %d" % gr.size())
	if not _failed:
		print("  PASS: ground colour classes (missing piece = grass)")

	# 3. a 4x3 solid tall block -> exactly one house
	g = _empty()
	grid = g[0]; solid = g[1]
	for y in range(10, 13):
		for x in range(20, 24):
			grid[y * N + x] = 7
			solid[y * N + x] = 2
	stats = {7: _stat(Color(0.5, 0.4, 0.3), true, 0.0)}
	r = RemakeTownLayout.classify(grid, solid, stats)
	if r.houses.size() != 1 or r.houses[0] != Rect2i(20, 10, 4, 3) or r.fences.size() != 0 or r.props.size() != 0 or r.trees.size() != 0:
		_fail("4x3 block: %s" % str(r))
	else:
		print("  PASS: 4x3 block is one house")

	# 4. L-shape: house + something small, nothing covers a walkable cell
	g = _empty()
	grid = g[0]; solid = g[1]
	var cells: Array[Vector2i] = []
	for y in range(30, 32):
		for x in range(40, 43):
			cells.append(Vector2i(x, y))
	cells.append(Vector2i(40, 32))
	cells.append(Vector2i(40, 33))
	for c in cells:
		grid[c.y * N + c.x] = 7
		solid[c.y * N + c.x] = 2
	r = RemakeTownLayout.classify(grid, solid, stats)
	if r.houses.size() != 1 or r.houses[0] != Rect2i(40, 30, 3, 2):
		_fail("L-shape house: %s" % str(r.houses))
	if r.fences.size() + r.props.size() < 1:
		_fail("L-shape leftover missing")
	var covered := 0
	for h in r.houses:
		covered += h.get_area()
		for yy in range(h.position.y, h.end.y):
			for xx in range(h.position.x, h.end.x):
				if solid[yy * N + xx] != 2:
					_fail("house covers walkable cell %d,%d" % [xx, yy])
	for f in r.fences:
		covered += f.get_area()
		if mini(f.size.x, f.size.y) != 1:
			_fail("fence not 1 thick: %s" % str(f))
		for yy in range(f.position.y, f.end.y):
			for xx in range(f.position.x, f.end.x):
				if solid[yy * N + xx] != 2:
					_fail("fence covers walkable cell %d,%d" % [xx, yy])
	covered += r.props.size()
	if covered != cells.size():
		_fail("L-shape cells covered %d, want %d" % [covered, cells.size()])
	if not _failed:
		print("  PASS: L-shape splits into house + fence, only solid cells")

	# 5. small solid tall groups (1-3 cells): a tree when a leaf cell (solidity 3) is within 2 cells or a
	#    walkable tall cell touches it, otherwise a rock
	g = _empty()
	grid = g[0]; solid = g[1]
	grid[5 * N + 5] = 7; solid[5 * N + 5] = 2            # isolated -> rock
	grid[20 * N + 20] = 7; solid[20 * N + 20] = 2        # leaf cell nearby -> tree
	solid[21 * N + 21] = 3
	grid[30 * N + 30] = 7; solid[30 * N + 30] = 2        # walkable tall neighbour -> tree
	grid[30 * N + 31] = 7; solid[30 * N + 31] = 1
	stats = {7: _stat(Color(0.4, 0.38, 0.35), true, 0.0)}
	r = RemakeTownLayout.classify(grid, solid, stats)
	if r.rocks.size() != 1 or r.rocks[0] != Vector2i(5, 5):
		_fail("rocks: %s" % str(r.rocks))
	if r.trees.size() != 2 or not r.trees.has(Vector2i(20, 20)) or not r.trees.has(Vector2i(30, 30)):
		_fail("trees: %s" % str(r.trees))
	if r.houses.size() + r.fences.size() + r.props.size() != 0:
		_fail("small groups leaked into structures: %s" % str(r))
	if not _failed:
		print("  PASS: trees and rocks from small solid groups")

	# 6. the river: solid floor-height blue is water, and so are tall blue bank cells touching it; an isolated
	#    tall blue cell is a boulder (rock); solid floor-height grey (the map edge) is just ground
	g = _empty()
	grid = g[0]; solid = g[1]
	for x in range(50, 54):
		grid[60 * N + x] = 9; solid[60 * N + x] = 2
	grid[61 * N + 50] = 10; solid[61 * N + 50] = 2      # bank, touches the water
	grid[80 * N + 80] = 10; solid[80 * N + 80] = 2      # lone blue boulder
	for x in range(90, 96):
		grid[5 * N + x] = 11; solid[5 * N + x] = 2        # map edge
	stats = {9: _stat(Color(0.18, 0.22, 0.32), false), 10: _stat(Color(0.2, 0.25, 0.36), true), 11: _stat(Color(0.3, 0.3, 0.29), false)}
	r = RemakeTownLayout.classify(grid, solid, stats)
	for x in range(50, 54):
		if r.ground[60 * N + x] != RemakeGround.Ground.WATER:
			_fail("water cell %d not water" % x)
	if r.ground[61 * N + 50] != RemakeGround.Ground.WATER:
		_fail("a tall blue bank cell touching water should be water")
	# (owner 2026-12-04: blue rocks are boulders, drawn big, not pebbles)
	var lone_b := false
	for bo: Rect2i in r.get("boulders", []):
		if bo.has_point(Vector2i(80, 80)):
			lone_b = true
	if not lone_b or r.rocks.size() != 0:
		_fail("the lone blue boulder should be a boulder: boulders %s rocks %s" % [str(r.get("boulders", [])), str(r.rocks)])
	if r.ground[5 * N + 92] != RemakeGround.Ground.GRASS:
		_fail("solid grey floor (map edge) should be grass ground")
	if r.houses.size() + r.fences.size() + r.props.size() + r.trees.size() != 0:
		_fail("water or edge became a structure: %s" % str(r))
	if not _failed:
		print("  PASS: river, banks, boulders, map edge")

	# 7. a building: a thick block of solid floor-height blue (the roof, as Tristram's pieces draw it) with a
	#    column of solid tall wall cells on its east side -> houses over exactly those cells, no water there;
	#    a thin 2-wide band of the same blue stays river
	g = _empty()
	grid = g[0]; solid = g[1]
	for y in range(40, 46):
		for x in range(40, 46):
			grid[y * N + x] = 9; solid[y * N + x] = 2
	for y in range(40, 46):
		grid[y * N + 46] = 12; solid[y * N + 46] = 2
	for k in range(12):
		for w in 2:
			grid[(70 + k) * N + 20 + k + w] = 9
			solid[(70 + k) * N + 20 + k + w] = 2
	stats = {9: _stat(Color(0.18, 0.22, 0.32), false), 12: _stat(Color(0.35, 0.3, 0.28), true)}
	r = RemakeTownLayout.classify(grid, solid, stats)
	var house_cells := 0
	for h in r.houses:
		house_cells += h.get_area()
		for yy in range(h.position.y, h.end.y):
			for xx in range(h.position.x, h.end.x):
				if solid[yy * N + xx] != 2:
					_fail("building house covers a walkable cell %d,%d" % [xx, yy])
	if r.houses.size() < 1 or house_cells < 36:
		_fail("the roof block should become houses covering it: %s" % str(r.houses))
	if r.ground[42 * N + 42] == RemakeGround.Ground.WATER:
		_fail("a roof must not be water")
	if r.ground[75 * N + 25] != RemakeGround.Ground.WATER:
		_fail("the thin band should stay river")
	# a roof split by inner wall columns into thin blue strips is still one building (thickness is judged on
	# the roof and its walls together)
	g = _empty()
	grid = g[0]; solid = g[1]
	for y in range(50, 56):
		for x in range(60, 68):
			var wall := x == 62 or x == 65
			grid[y * N + x] = 12 if wall else 9
			solid[y * N + x] = 2
	r = RemakeTownLayout.classify(grid, solid, stats)
	var split_cells := 0
	for h in r.houses:
		split_cells += h.get_area()
	if split_cells < 24 or r.ground[52 * N + 60] == RemakeGround.Ground.WATER:
		_fail("a roof split by inner walls should still be a building: houses %s" % str(r.houses))
	if not _failed:
		print("  PASS: roof blocks are buildings, thin bands are river")

	# owner (2026-12-04): the blue boulder field west of the river became a wet marsh. A small blob of blue
	# floor-height pieces with tall blue cells around it is a boulder cluster, not water; the long river stays water.
	g = _empty()
	grid = g[0]; solid = g[1]
	for y in range(80, 82):
		for x in range(80, 82):
			grid[y * N + x] = 9; solid[y * N + x] = 2          # blue floor core
	for c in [Vector2i(79, 80), Vector2i(82, 81), Vector2i(80, 79), Vector2i(81, 82)]:
		grid[c.y * N + c.x] = 10; solid[c.y * N + c.x] = 2    # tall blue around it
	for k in range(30):
		for w in 2:
			grid[(20 + k) * N + 10 + k + w] = 9
			solid[(20 + k) * N + 10 + k + w] = 2               # the river: long and thin
	stats = {9: _stat(Color(0.18, 0.22, 0.32), false), 10: _stat(Color(0.2, 0.25, 0.36), true)}
	r = RemakeTownLayout.classify(grid, solid, stats)
	if r.ground[80 * N + 80] == RemakeGround.Ground.WATER:
		_fail("a boulder cluster must not be water")
	var found := false
	for bo: Rect2i in r.get("boulders", []):
		if bo.has_point(Vector2i(80, 80)) and bo.has_point(Vector2i(82, 81)):
			found = true
	if not found:
		_fail("the blob should be one boulder cluster: %s" % str(r.get("boulders", [])))
	if r.ground[30 * N + 21] != RemakeGround.Ground.WATER:
		_fail("the long river must stay water")
	# the boulder field's other shape: single tall blue rocks with plain ground between them. The ground under
	# a rock is not water (only the river is), and the rock is a boulder, not a pebble
	g = _empty()
	grid = g[0]; solid = g[1]
	grid[90 * N + 90] = 10; solid[90 * N + 90] = 2
	r = RemakeTownLayout.classify(grid, solid, stats)
	if r.ground[90 * N + 90] == RemakeGround.Ground.WATER:
		_fail("the ground under a lone blue rock must not be water")
	var lone := false
	for bo: Rect2i in r.get("boulders", []):
		if bo.has_point(Vector2i(90, 90)):
			lone = true
	if not lone:
		_fail("a lone tall blue rock should be a boulder: boulders %s rocks %s" % [str(r.get("boulders", [])), str(r.rocks)])
	if not _failed:
		print("  PASS: small blue blobs are boulder clusters, the long river stays water")

	# owner's capture (2026-12-04, Wirt's corner): the west rock field is one big group of tall blue rock pieces
	# with blue floor between them, and it read as river (a pebbly marsh). A group that is mostly tall blue is
	# rocks: boulders over its cells, a thin straight run of it a dry-stone wall, no water, no house or fence.
	g = _empty()
	grid = g[0]; solid = g[1]
	for y in range(40, 52):
		for x in range(10, 25):
			var lx := (x - 10) % 3
			var ly := (y - 40) % 3
			if lx == 2 and ly == 2:
				continue   # walkable gap between rocks
			grid[y * N + x] = 9 if (lx == 1 and ly == 1) else 10
			solid[y * N + x] = 2
	for x in range(25, 35):
		grid[46 * N + x] = 10; solid[46 * N + x] = 2   # one cell thick, ten long, joined to the field
	r = RemakeTownLayout.classify(grid, solid, stats)
	var field := Rect2i(10, 40, 25, 12)
	for y in range(40, 52):
		for x in range(10, 35):
			if r.ground[y * N + x] == RemakeGround.Ground.WATER:
				_fail("the rock field must not be water (%d,%d)" % [x, y])
				break
	for key in ["houses", "fences"]:
		for rr: Rect2i in r.get(key, []):
			if rr.intersects(field):
				_fail("the rock field must not make %s: %s" % [key, str(rr)])
	var uncovered := 0
	for y in range(40, 52):
		for x in range(10, 25):
			if solid[y * N + x] != 2:
				continue
			var hit := false
			for bo: Rect2i in r.get("boulders", []):
				if bo.has_point(Vector2i(x, y)):
					hit = true
					break
			if not hit:
				uncovered += 1
	if uncovered > 0:
		_fail("%d rock field cells are not under a boulder (%d boulders)" % [uncovered, r.get("boulders", []).size()])
	var wall := false
	for sw: Rect2i in r.get("stone_walls", []):
		if sw.has_point(Vector2i(26, 46)) and sw.has_point(Vector2i(33, 46)) and sw.size.y == 1:
			wall = true
	if not wall:
		_fail("the thin run off the field should be a dry-stone wall: %s" % str(r.get("stone_walls", [])))
	# a blue rock next to a tree's leaves is still a rock (Wirt stood in a grove of fake trees)
	g = _empty()
	grid = g[0]; solid = g[1]
	grid[60 * N + 60] = 10; solid[60 * N + 60] = 2
	grid[60 * N + 61] = 10; solid[60 * N + 61] = 2
	solid[61 * N + 62] = 3
	r = RemakeTownLayout.classify(grid, solid, stats)
	if r.trees.has(Vector2i(60, 60)):
		_fail("a blue rock beside leaves must not be a tree")
	# the stream steps diagonally: single blue cells meet only at corners, flanked by bank pieces (solid,
	# floor-height, not blue). The banks are water too, so the stream is one band, not a row of puddles.
	g = _empty()
	grid = g[0]; solid = g[1]
	var banks: Array[Vector2i] = []
	for k in 6:
		var b := 8 + 2 * k
		var y0 := 20 + 4 * k
		for c in [Vector2i(b, y0), Vector2i(b + 2, y0), Vector2i(b + 1, y0 + 1), Vector2i(b + 3, y0 + 1)]:
			grid[c.y * N + c.x] = 11; solid[c.y * N + c.x] = 2
			banks.append(c)
		for c in [Vector2i(b + 1, y0), Vector2i(b + 2, y0 + 1), Vector2i(b + 2, y0 + 2), Vector2i(b + 3, y0 + 2),
				Vector2i(b + 2, y0 + 3), Vector2i(b + 3, y0 + 3)]:
			grid[c.y * N + c.x] = 9; solid[c.y * N + c.x] = 2
	stats[11] = _stat(Color(0.30, 0.30, 0.30), false)
	r = RemakeTownLayout.classify(grid, solid, stats)
	for c in banks:
		if r.ground[c.y * N + c.x] != RemakeGround.Ground.WATER:
			_fail("bank piece %s beside the stream should be water" % str(c))
			break
	var wmask := PackedByteArray()
	wmask.resize(N * N)
	for i in N * N:
		wmask[i] = 1 if r.ground[i] == RemakeGround.Ground.WATER else 0
	var wgroups: Array = RemakeTownLayout._groups(wmask)
	if wgroups.size() != 1:
		_fail("the stepped stream should be one band of water, got %d pieces" % wgroups.size())
	# the wooden bridge (Town data: the stream stops for one walkable row at cells 24..27 x 69): walkable cells
	# with the stream on both sides are a bridge across it, and the water runs on underneath
	g = _empty()
	grid = g[0]; solid = g[1]
	for y in range(60, 76):
		if y == 67:
			continue   # the crossing: plain walkable cells
		for x in [49, 52]:
			grid[y * N + x] = 11; solid[y * N + x] = 2
		for x in [50, 51]:
			grid[y * N + x] = 9; solid[y * N + x] = 2
	r = RemakeTownLayout.classify(grid, solid, stats)
	var bridged := false
	for br: Rect2i in r.get("bridges", []):
		if br.size.y == 1 and br.position.y == 67 and br.position.x <= 49 and br.end.x >= 53:
			bridged = true
	if not bridged:
		_fail("the walkable row across the stream should be a bridge spanning it: %s" % str(r.get("bridges", [])))
	if r.ground[67 * N + 50] != RemakeGround.Ground.WATER:
		_fail("the stream should run on under the bridge")
	# the thatched house west of the square (Town data, cells 26..30 x 48..52): tall thatch and wall pieces, some
	# blue-grey, around floor-height roof pieces. It is a solid compact block: a house, not a puddle and fences
	g = _empty()
	grid = g[0]; solid = g[1]
	var rows := ["BBBBT", "B~B~T", "BB##T", "B~##B", "TTTT."]
	var ids := {"B": 10, "~": 9, "#": 11, "T": 12}
	for ry in rows.size():
		for rx in 5:
			var ch: String = rows[ry][rx]
			if ids.has(ch):
				grid[(48 + ry) * N + 26 + rx] = ids[ch]
				solid[(48 + ry) * N + 26 + rx] = 2
	stats[12] = _stat(Color(0.35, 0.30, 0.25), true)
	r = RemakeTownLayout.classify(grid, solid, stats)
	var house_found := false
	for hr: Rect2i in r.houses:
		if hr.has_point(Vector2i(28, 50)) and hr.has_point(Vector2i(27, 49)):
			house_found = true
	if not house_found:
		_fail("the solid 5x5 block should be a house: houses %s fences %s" % [str(r.houses), str(r.fences)])
	if r.ground[49 * N + 27] == RemakeGround.Ground.WATER:
		_fail("a house's blue roof piece must not be water")
	# Gillian's house (R-2, Town data, cells 36..42 x 64..68): a blue floor roof with tall walls around it,
	# only 80% of its 7x5 bbox solid. It missed the 85% compact-block rule and drew as water and fences; a
	# roof core (4+ blue floor cells) with walls (8+ tall cells) is a house even below 85% fill.
	g = _empty()
	grid = g[0]; solid = g[1]
	stats[9] = _stat(Color(0.18, 0.22, 0.32), false)   # blue roof floor
	stats[10] = _stat(Color(0.20, 0.25, 0.35), true)   # tall blue (wall)
	stats[11] = _stat(Color(0.30, 0.30, 0.30), false)
	var rows2 := ["BBTT~~T", "B~T#~~T", "..~~~~T", "..~~~~T", "..TTTT."]
	for ry in rows2.size():
		for rx in 7:
			var ch2: String = rows2[ry][rx]
			if ids.has(ch2):
				grid[(64 + ry) * N + 36 + rx] = ids[ch2]
				solid[(64 + ry) * N + 36 + rx] = 2
	r = RemakeTownLayout.classify(grid, solid, stats)
	var covers_mid_a := false
	var covers_mid_b := false
	for hr: Rect2i in r.houses:
		# the greedy rectangles tile the block, so the two middle cells may fall in different rects
		if hr.has_point(Vector2i(39, 66)):
			covers_mid_a = true
		if hr.has_point(Vector2i(37, 65)):
			covers_mid_b = true
	var gillian_house := covers_mid_a and covers_mid_b
	if not gillian_house:
		_fail("Gillian's house block should be a house: houses %s fences %s" % [str(r.houses), str(r.fences)])
	if r.ground[66 * N + 39] == RemakeGround.Ground.WATER:
		_fail("Gillian's house roof piece must not be water")
	if not _failed:
		print("  PASS: rock fields are boulders and dry-stone walls, the stepped stream is one band, solid blocks are houses")

	# 8. place_landmarks: npc keys, owners, door sides, door_t, styles
	var keys := {"Griswold the Blacksmith": "griswold", "Pepin the Healer": "pepin", "Deckard Cain the Elder": "cain",
		"Ogden the Tavern owner": "ogden", "Adria the Witch": "adria", "Gillian the Barmaid": "gillian",
		"Wirt the Peg-legged boy": "wirt", "Farnham the Drunk": "farnham", "Cow": "cow", "Wounded Townsman": "wounded", "Lazarus": "",
		"Slain Townsman": "slain", "Complete Nut": "cow_suit", "Lester the farmer": "lester", "Celia": "celia"}
	for k in keys:
		if RemakeTownLayout.npc_key(k) != keys[k]:
			_fail("npc_key(%s) = '%s', want '%s'" % [k, RemakeTownLayout.npc_key(k), keys[k]])
	# 8b. the same keys from the engine's language-proof _talker_id (R-6, plan item 5): a localized
	# engine renames the towners and the name matching above stops keying them silently. TOWN_DEADGUY
	# (2) defaults to "wounded"; the "slain" name alias wins over it, because the name carries the
	# quest state ("Wounded Townsman" vs "Slain Townsman", towners.cpp TownDead).
	var ttype_cases: Array = [
		[0, "Griswold the Blacksmith", "griswold"], [0, "Grisha the Blacksmith", "griswold"],
		[1, "Pepin the Healer", "pepin"], [1, "Pepin le Soigneur", "pepin"],
		[2, "Wounded Townsman", "wounded"], [2, "Slain Townsman", "slain"], [2, "Blesse Townsman", "wounded"],
		[3, "Ogden the Tavern owner", "ogden"], [4, "Cain the Elder", "cain"], [5, "Farnham the Drunk", "farnham"],
		[6, "Adria the Witch", "adria"], [7, "Gillian the Barmaid", "gillian"], [8, "Wirt the Peg-legged boy", "wirt"],
		[9, "Cow", "cow"], [9, "Teh Cow", "cow"],
		[10, "Lester the farmer", "lester"], [11, "Celia", "celia"],
		[12, "Complete Nut", "cow_suit"], [12, "Unlocalized Nut", "cow_suit"],
		[-1, "Someone Unknown", ""], [13, "Out of Range Towner", ""], [99, "", ""],
	]
	for tc in ttype_cases:
		var got_key := RemakeTownLayout.npc_key(str(tc[1]), int(tc[0]))
		if got_key != str(tc[2]):
			_fail("npc_key('%s', ttype %d) = '%s', want '%s'" % [str(tc[1]), int(tc[0]), got_key, str(tc[2])])
	var solid0 := _empty()[1] as PackedByteArray
	var hs: Array[Rect2i] = [Rect2i(20, 20, 4, 4), Rect2i(50, 20, 4, 4), Rect2i(20, 50, 4, 4), Rect2i(50, 50, 4, 4), Rect2i(90, 90, 4, 4)]
	var lay := {"ground": PackedByteArray(), "houses": hs, "fences": [] as Array[Rect2i], "trees": [] as Array[Vector2i], "rocks": [] as Array[Vector2i], "props": [] as Array[Vector2i]}
	var tw := [
		{"name": "Griswold the Blacksmith", "cell": Vector2i(28, 21)},   # east of house 0
		{"name": "Pepin the Healer", "cell": Vector2i(46, 22)},          # west of house 1
		{"name": "Ogden the Tavern owner", "cell": Vector2i(30, 58)},    # house 2: (30,58) is 7 from x, out of range -> see below
		{"name": "Adria the Witch", "cell": Vector2i(51, 57)},           # south (+y) of house 3
		{"name": "Gillian the Barmaid", "cell": Vector2i(0, 0)},         # far from everything
	]
	tw[2].cell = Vector2i(21, 46)   # north (-y) of house 2
	var before := lay.duplicate(true)
	var out: Dictionary = RemakeTownLayout.place_landmarks(lay, solid0, tw)
	var hi: Array = out.house_info
	if hi.size() != 5:
		_fail("house_info size %d" % hi.size())
	else:
		var want_side := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]
		var want_style := ["forge", "healer", "tavern", "witch"]
		var want_owner := ["griswold", "pepin", "ogden", "adria"]
		var want_t := [0.375, 0.625, 0.375, 0.375]   # (21-20+.5)/4, (22-20+.5)/4, (21-20+.5)/4, (51-50+.5)/4
		for i in 4:
			if hi[i].door_side != want_side[i] or hi[i].style != want_style[i] or hi[i].owner != want_owner[i] or absf(hi[i].door_t - want_t[i]) > 0.001:
				_fail("house %d info %s" % [i, str(hi[i])])
		if hi[4].door_side != Vector2i.ZERO or hi[4].door_t != -1.0 or hi[4].style != "" or hi[4].owner != "":
			_fail("unowned house info %s" % str(hi[4]))
	if not _failed:
		print("  PASS: owners, door sides, styles, unowned house")

	# door_t clamping, inside/on-rect default, cow gets a house with no style
	var hs2: Array[Rect2i] = [Rect2i(20, 20, 10, 4), Rect2i(60, 60, 4, 4), Rect2i(80, 20, 4, 4)]
	lay = {"houses": hs2, "fences": [] as Array[Rect2i], "trees": [] as Array[Vector2i], "rocks": [] as Array[Vector2i], "props": [] as Array[Vector2i]}
	tw = [
		{"name": "Griswold", "cell": Vector2i(20, 26)},   # south, x at the very west edge -> clamp 0.1
		{"name": "Cow", "cell": Vector2i(61, 61)},         # inside
		{"name": "Pepin", "cell": Vector2i(83, 27)},       # south, x at east edge: 3.5/4=0.875 (no clamp)
	]
	out = RemakeTownLayout.place_landmarks(lay, solid0, tw)
	hi = out.house_info
	if absf(hi[0].door_t - 0.1) > 0.001 or hi[0].door_side != Vector2i(0, 1):
		_fail("door_t clamp low: %s" % str(hi[0]))
	if hi[1].door_side != Vector2i(0, 1) or absf(hi[1].door_t - 0.5) > 0.001 or hi[1].owner != "cow" or hi[1].style != "":
		_fail("inside owner / cow: %s" % str(hi[1]))
	if absf(hi[2].door_t - 0.875) > 0.001:
		_fail("door_t unclamped: %s" % str(hi[2]))
	tw = [{"name": "Griswold", "cell": Vector2i(29, 26)}]   # east end: (29-20+.5)/10 = 0.95 -> clamp 0.9
	out = RemakeTownLayout.place_landmarks(lay, solid0, tw)
	if absf(out.house_info[0].door_t - 0.9) > 0.001:
		_fail("door_t clamp high: %s" % str(out.house_info[0]))
	# R-1 (owner, 2026-12-04): Griswold's cell is the solid porch of his forge, inside the house rect, so he drew
	# inside the building. A person inside their house rect cuts it: the house keeps the larger part, the strip
	# from the person's row/column outwards becomes an open porch, and the door faces them
	var lay_g := {"ground": PackedByteArray(), "houses": [Rect2i(60, 54, 10, 10)] as Array[Rect2i], "fences": [] as Array[Rect2i],
		"trees": [] as Array[Vector2i], "rocks": [] as Array[Vector2i], "props": [] as Array[Vector2i]}
	var og := RemakeTownLayout.place_landmarks(lay_g, solid0, [{"name": "Griswold the Blacksmith", "cell": Vector2i(62, 63)}])
	for hr: Rect2i in og.houses:
		if hr.has_point(Vector2i(62, 63)):
			_fail("Griswold's cell must not be inside a house: %s" % str(og.houses))
	if og.houses.size() != 1 or not og.houses[0].has_point(Vector2i(62, 58)):
		_fail("the forge should keep its larger part: %s" % str(og.houses))
	var porch_ok := false
	for pr: Rect2i in og.get("forecourts", []):
		if pr.has_point(Vector2i(62, 63)):
			porch_ok = true
	if not porch_ok:
		_fail("Griswold should stand on an open forecourt: %s" % str(og.get("forecourts", [])))
	if og.house_info.size() != 1 or og.house_info[0].owner != "griswold" or og.house_info[0].door_side != Vector2i(0, 1):
		_fail("the forge's door should face Griswold: %s" % str(og.house_info))
	# Owner, 2026-12-15: the porch roof still covered Griswold. The forge is set back with a small awning,
	# and nothing it builds reaches his cell: the camera looks from +x+y, so geometry can only hide him from a
	# z (map y) past his cell's back edge. Built here with the layer's own parameters, in world space.
	var ginfo: Dictionary = og.house_info[0] if og.house_info.size() > 0 else {}
	if float(ginfo.get("setback", 0.0)) < 0.4 or not ginfo.get("awning", false):
		_fail("the forge on Griswold's forecourt should be set back with an awning: %s" % str(ginfo))
	elif og.houses.size() == 1:
		var fr: Rect2i = og.houses[0]
		var fh: Node3D = RemakeHouseGenerator.build(fr.size, 3, 1, ginfo.door_side, float(ginfo.door_t), str(ginfo.style),
			float(ginfo.setback), true)
		var fb := _mesh_aabb(fh)
		fh.free()
		if fr.position.y + fb.end.z > 63.0 - 0.1:
			_fail("the forge reaches Griswold's cell (front at map y %f, his cell starts at 63)" % (fr.position.y + fb.end.z))
	# Gillian (owner, 2026-12-05) drew as a silhouette: the two-storey house south of her sits between her and the
	# camera (which looks from +x+y). A house in front of a person, close by, is built low (house_info.low)
	var lay_l := {"ground": PackedByteArray(), "houses": [Rect2i(40, 68, 5, 5), Rect2i(30, 60, 5, 5)] as Array[Rect2i],
		"fences": [] as Array[Rect2i], "trees": [] as Array[Vector2i], "rocks": [] as Array[Vector2i], "props": [] as Array[Vector2i]}
	var ol := RemakeTownLayout.place_landmarks(lay_l, solid0, [{"name": "Gillian the Barmaid", "cell": Vector2i(43, 66)}])
	if not ol.house_info[0].get("low", false):
		_fail("the house between Gillian and the camera should be low: %s" % str(ol.house_info[0]))
	if ol.house_info[1].get("low", false):
		_fail("a house behind Gillian must keep its storeys: %s" % str(ol.house_info[1]))
	if not _failed:
		print("  PASS: door_t clamping, inside owner, cow")

	# 9. fountain: nearest solid group to Cain (not a house), bounding rect, contents removed
	var g9 := _empty()
	var s9: PackedByteArray = g9[1]
	for y in range(50, 53):
		for x in range(50, 53):
			s9[y * N + x] = 2
	for y in range(20, 24):
		for x in range(20, 24):
			s9[y * N + x] = 2    # a house block: never the fountain
	var hs3: Array[Rect2i] = [Rect2i(20, 20, 4, 4), Rect2i(51, 52, 3, 2)]
	var rocks3: Array[Vector2i] = [Vector2i(51, 51), Vector2i(80, 80)]
	var trees3: Array[Vector2i] = [Vector2i(52, 50), Vector2i(70, 70)]
	var props3: Array[Vector2i] = [Vector2i(50, 52)]
	var fences3: Array[Rect2i] = [Rect2i(49, 51, 2, 1), Rect2i(40, 40, 3, 1)]
	lay = {"houses": hs3, "fences": fences3, "trees": trees3, "rocks": rocks3, "props": props3}
	tw = [{"name": "Deckard Cain the Elder", "cell": Vector2i(54, 50)}]
	var before9 := lay.duplicate(true)
	out = RemakeTownLayout.place_landmarks(lay, s9, tw)
	if out.fountain != Rect2i(50, 50, 3, 3):
		_fail("fountain rect %s" % str(out.fountain))
	if out.rocks != [Vector2i(80, 80)] or out.trees != [Vector2i(70, 70)] or out.props.size() != 0:
		_fail("fountain contents not removed: rocks %s trees %s props %s" % [str(out.rocks), str(out.trees), str(out.props)])
	if out.fences != [Rect2i(40, 40, 3, 1)] or out.houses != [Rect2i(20, 20, 4, 4)] or out.house_info.size() != 1:
		_fail("fountain fences/houses: %s %s %d" % [str(out.fences), str(out.houses), out.house_info.size()])
	if lay != before9:
		_fail("place_landmarks mutated its input")
	# Cain too far (> 4) from the group: no fountain, nothing removed
	tw = [{"name": "Deckard Cain", "cell": Vector2i(58, 51)}]   # 6 from x=52
	out = RemakeTownLayout.place_landmarks(lay, s9, tw)
	if out.fountain.size != Vector2i.ZERO or out.rocks.size() != 2:
		_fail("far Cain should leave no fountain: %s" % str(out.fountain))
	# no Cain at all
	out = RemakeTownLayout.place_landmarks(lay, s9, [{"name": "Griswold", "cell": Vector2i(10, 10)}])
	if out.fountain.size != Vector2i.ZERO or out.rocks.size() != 2 or out.houses.size() != 2:
		_fail("no Cain should give a zero fountain and keep everything: %s" % str(out.fountain))
	# final review: only a well-sized group (at most 3x3) can be the fountain; a big solid group next to Cain
	# (a wall, a tree cluster) must not become a fountain covering walkable cells or swallowing a house
	var big := s9.duplicate()
	for y in range(70, 75):
		for x in range(70, 75):
			big[y * N + x] = 2
	out = RemakeTownLayout.place_landmarks(lay, big, [{"name": "Deckard Cain", "cell": Vector2i(76, 72)}])
	if out.fountain.size != Vector2i.ZERO:
		_fail("a 5x5 solid group must not become the fountain: %s" % str(out.fountain))
	# earlier synthetic input untouched
	if before.houses != hs or lay.houses.size() != 2:
		_fail("input layout changed")
	if not _failed:
		print("  PASS: fountain rect, removal, far/no Cain, input unchanged")

	_test_church_and_entrances()
	_test_engine_town()

	if _failed:
		quit(1)
	else:
		print("ALL PASS: test_remake_town_layout")
		quit(0)

# R-10 / R-7: the church grouping, the churchyard and the entrance states (synthetic grids).
# The loading picture looks at the roofs from the street (plan item 116): straw without an underside let the sky through.
func _test_roofs_from_below() -> void:
	for kind: String in RemakeCottageGenerator.SPOTS:
		var house: Node3D = RemakeCottageGenerator.build(kind)
		var thatch := house.find_child("Thatch", true, false) as MeshInstance3D
		if thatch == null:
			house.free()
			continue
		var faces := thatch.mesh.get_faces()
		var above := []
		var below := []
		for i in range(0, faces.size(), 3):
			var n := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()   # the side that is drawn
			if n.y > 0.25:
				above.append(i)
			elif n.y < -0.25:
				below.append(i)
		var open := 0
		for i in above:
			var m: Vector3 = (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
			if not below.any(func(k): return Geometry3D.ray_intersects_triangle(m, Vector3.DOWN, faces[k], faces[k + 1], faces[k + 2]) != null):
				open += 1
		if above.is_empty() or open > 0:
			_fail("%s: %d of %d pieces of its straw roof cannot be seen from below" % [kind, open, above.size()])
		house.free()

func _test_church_and_entrances() -> void:
	var grid := PackedInt32Array()
	grid.resize(N * N)
	grid.fill(100)
	var solid := PackedByteArray()
	solid.resize(N * N)
	solid.fill(1)
	var set_solid := func(r: Rect2i) -> void:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				solid[y * N + x] = 2
	# every entrance closed: Catacombs/Caves triggers solid, Hell's fill small ids, Hellfire's closed pieces
	set_solid.call(Rect2i(48, 18, 3, 4))
	set_solid.call(Rect2i(15, 68, 3, 4))
	for x in range(36, 46):
		grid[78 * N + x] = 4
	grid[60 * N + 79] = RemakeTownLayout.HIVE_CLOSED_PIECE
	grid[21 * N + 36] = RemakeTownLayout.GRAVE_CLOSED_PIECE
	var e := RemakeTownLayout.entrances(grid, solid)
	for k in ["catacombs", "caves", "hell", "hive", "crypt"]:
		if not e.has(k) or e[k].open:
			_fail("entrance %s should be detected closed: %s" % [k, str(e.get(k))])
	# all open
	var g2 := grid.duplicate()
	var s2 := solid.duplicate()
	s2[21 * N + 49] = 1
	s2[69 * N + 17] = 1
	g2[78 * N + 40] = 600
	g2[60 * N + 79] = RemakeTownLayout.HIVE_OPEN_PIECE
	g2[21 * N + 36] = RemakeTownLayout.GRAVE_OPEN_PIECE
	e = RemakeTownLayout.entrances(g2, s2)
	for k in ["catacombs", "caves", "hell", "hive", "crypt"]:
		if not e.has(k) or not e[k].open:
			_fail("entrance %s should be detected open: %s" % [k, str(e.get(k))])
	# no Hellfire pieces: no Hive, no Crypt
	g2[60 * N + 79] = 100
	g2[21 * N + 36] = 100
	e = RemakeTownLayout.entrances(g2, s2)
	if e.has("hive") or e.has("crypt"):
		_fail("a Town without Hellfire's pieces has no Hive or Crypt: %s" % str(e.keys()))

	# the church: houses touching the one at the Cathedral trigger merge; the town wall and far houses do not
	var lay := {"houses": [Rect2i(18, 12, 9, 14), Rect2i(27, 16, 3, 12), Rect2i(21, 26, 6, 3), Rect2i(60, 60, 4, 4)],
		"fences": [Rect2i(30, 18, 1, 9), Rect2i(26, 10, 58, 1), Rect2i(34, 18, 5, 1)],
		"props": [Vector2i(24, 29), Vector2i(70, 70)], "rocks": [Vector2i(36, 30), Vector2i(80, 80)],
		"boulders": [Rect2i(38, 30, 1, 1), Rect2i(50, 50, 3, 3)], "stone_walls": [], "trees": [Vector2i(49, 20)], "bridges": []}
	# item 92: walls and headstones by the engine's piece numbers, whatever the reader took them for
	var g3 := grid.duplicate()
	var s3 := solid.duplicate()
	for x in range(34, 39):
		g3[18 * N + x] = 1051 + x % 2
		s3[18 * N + x] = 2
	for y in range(18, 23):
		g3[y * N + 38] = 1081
		s3[y * N + 38] = 2
	for c in [Vector3i(36, 30, 1025), Vector3i(37, 30, 1026), Vector3i(40, 26, 1033)]:
		g3[c.y * N + c.x] = c.z
		s3[c.y * N + c.x] = 2
	g3[32 * N + 36] = 1034   # the grass beside a stone
	var out := RemakeTownLayout.place_town_pieces(lay, g3, s3)
	if out.church != Rect2i(18, 12, 13, 17):
		_fail("church bbox: %s" % str(out.church))
	if out.houses != [Rect2i(60, 60, 4, 4)]:
		_fail("church houses must leave houses: %s" % str(out.houses))
	if Rect2i(30, 18, 1, 9) in out.fences or not Rect2i(26, 10, 58, 1) in out.fences:
		_fail("church wall joins, town wall stays: %s" % str(out.fences))
	if Vector2i(24, 29) in out.props or not Vector2i(70, 70) in out.props:
		_fail("the door-post prop leaves, the far prop stays: %s" % str(out.props))
	if out.stone_walls != [Rect2i(34, 18, 5, 1), Rect2i(38, 18, 1, 5)] or Rect2i(34, 18, 5, 1) in out.fences:
		_fail("runs of wall pieces are stone walls that share their corner: %s / %s" % [str(out.stone_walls), str(out.fences)])
	if out.headstones != [Vector2i(40, 26), Vector2i(36, 30)] or out.wide_headstones != [Vector2i(36, 30)]:
		_fail("headstone pieces are headstones, two cells of one stone count once: %s / %s" % [str(out.headstones), str(out.wide_headstones)])
	if Vector2i(36, 30) in out.rocks or not Vector2i(80, 80) in out.rocks:
		_fail("a headstone leaves the rocks, a far rock stays: %s" % str(out.rocks))
	if Vector2i(49, 20) in out.trees:
		_fail("an entrance zone is cleared of trees: %s" % str(out.trees))
	if lay.houses.size() != 4:
		_fail("place_town_pieces changed its input")
	if not _failed:
		print("  PASS: entrance states, church grouping, churchyard, zone clearing")

# Item 151: the river, its plank bridges, the rocks and the dry-stone walls of the engine's Town go by their numbers too. The
# reader's guesses made the river end in a pond at the bridge to the Caves, put a boulder on that bridge and walls among the rocks.
func _check_river_and_rocks(town: PackedInt32Array, town_solid: PackedByteArray, lay: Dictionary) -> void:
	const N := 112
	var g := town.duplicate()
	var s := town_solid.duplicate()
	var put := func(x: int, y: int, id: int, sol := 2) -> void:
		g[y * N + x] = id
		s[y * N + x] = sol
	# the ford as it is on cells 22..27 x 66..72: river above and below, two planks (walkable) at y 69, rocks round it
	for row in [[66, 24, [285, 286]], [67, 24, [287, 288]], [68, 24, [309, 310]], [70, 24, [281, 282]], [71, 24, [283, 284, 291]]]:
		for i in row[2].size():
			put.call(row[1] + i, row[0], row[2][i])
	put.call(24, 69, 311, 1)
	put.call(25, 69, 312, 1)
	put.call(22, 69, 218)
	for c in [[21, 70, 220], [22, 70, 230], [23, 70, 231], [22, 71, 232], [23, 71, 233]]:
		put.call(c[0], c[1], c[2])
	# a column of two with its walkable side, and three in a corner
	for c in [[10, 60, 226], [10, 61, 228], [14, 60, 223], [14, 61, 224], [15, 61, 225]]:
		put.call(c[0], c[1], c[2])
	put.call(11, 60, 227, 1)
	put.call(11, 61, 229, 1)
	for x in range(90, 94):
		put.call(x, 30, 1060)
	var read := lay.duplicate(true)
	var ground := PackedByteArray()
	ground.resize(N * N)
	ground[5 * N + 5] = RemakeGround.Ground.WATER                        # a blue rock the reader took for water
	read["ground"] = ground
	read["bridges"] = [Rect2i(3, 3, 2, 1)] as Array[Rect2i]
	read["boulders"] = [Rect2i(21, 68, 5, 3)] as Array[Rect2i]           # as the reader had it: over the bridge
	read["stone_walls"] = [Rect2i(10, 61, 1, 5)] as Array[Rect2i]        # and a wall among the rocks
	var out := RemakeTownLayout.place_town_pieces(read, g, s)
	for c in [[24, 66], [25, 68], [24, 70], [26, 71], [24, 69], [25, 69]]:
		if out.ground[c[1] * N + c[0]] != RemakeGround.Ground.WATER:
			_fail("the river runs on under the bridge: no water at %s" % str(c))
	if out.ground[5 * N + 5] == RemakeGround.Ground.WATER:
		_fail("only the river's pieces are water")
	if out.bridges != [Rect2i(23, 69, 4, 1)]:
		_fail("the planks at 24..25, 69 are a bridge that reaches both banks: %s" % str(out.bridges))
	if out.stone_walls != [Rect2i(90, 30, 4, 1)]:
		_fail("walls are where the wall pieces are, none among the rocks: %s" % str(out.stone_walls))
	var over := {}
	for r: Rect2i in out.boulders:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if s[y * N + x] != 2:
					_fail("a boulder stands on the walkable cell %d,%d: %s" % [x, y, str(r)])
				if over.has(Vector2i(x, y)):
					_fail("two boulders on %d,%d" % [x, y])
				over[Vector2i(x, y)] = true
	for c in [Vector2i(22, 69), Vector2i(21, 70), Vector2i(23, 71), Vector2i(10, 61), Vector2i(14, 60), Vector2i(15, 61)]:
		if not over.has(c):
			_fail("no boulder on the rock piece at %s" % str(c))
	if not Rect2i(22, 70, 2, 2) in out.boulders or not Rect2i(10, 60, 1, 2) in out.boulders:
		_fail("the pieces of one rock make one boulder: %s" % str(out.boulders))
	if not out.rocks.is_empty():
		_fail("no guessed pebble heaps in the engine's Town: %s" % str(out.rocks))

# Item 92: with the nine buildings on their known cells it is the engine's Town, and trees, boulders and buildings go by
# the engine's piece numbers; a grid without them keeps what the reader found.
func _test_engine_town() -> void:
	const N := 112
	var g := PackedInt32Array()
	g.resize(N * N)
	var s := PackedByteArray()
	s.resize(N * N)
	s.fill(1)
	var spots: Dictionary = RemakeCottageGenerator.SPOTS
	for kind in spots:
		var r: Rect2i = spots[kind]
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				g[y * N + x] = 300
				s[y * N + x] = 2
	for c in [[20, 50, 156], [30, 52, 179], [81, 18, 553], [32, 12, 230], [33, 12, 231], [32, 13, 232], [33, 13, 233], [20, 20, 218]]:
		g[c[1] * N + c[0]] = c[2]
		s[c[1] * N + c[0]] = 2
	var lay := {"houses": [Rect2i(46, 54, 9, 8), Rect2i(32, 12, 3, 2)], "fences": [Rect2i(60, 60, 2, 1)], "props": [Vector2i(50, 63)],
		"rocks": [], "boulders": [Rect2i(5, 5, 3, 3)], "stone_walls": [], "trees": [Vector2i(81, 18)], "bridges": []}
	var out := RemakeTownLayout.place_town_pieces(lay, g, s)
	if out.buildings.size() != spots.size() or not out.houses.is_empty() or not out.fences.is_empty() or not out.props.is_empty():
		_fail("the engine's Town has its nine buildings and nothing guessed: %s %s %s %s" % [str(out.buildings), str(out.houses), str(out.fences), str(out.props)])
	if out.trees != [Vector2i(20, 50), Vector2i(30, 52)] or out.tree_kinds.size() != 2:
		_fail("trees go by their numbers; the witch's kettle is none: %s" % str(out.trees))
	if out.boulders != [Rect2i(32, 12, 2, 2), Rect2i(20, 20, 1, 1)]:
		_fail("a block of boulder pieces is one boulder, and nothing guessed stays: %s" % str(out.boulders))
	_check_river_and_rocks(g, s, lay)
	# plan item 142: who may hide somebody is a building or a wall, on its solid cells; no tree, no boulder, no open yard
	var walled := out.duplicate(true)
	walled["stone_walls"] = [Rect2i(90, 40, 3, 1)] as Array[Rect2i]
	walled["entrances"] = {"crypt": {"zone": Rect2i(34, 21, 4, 4)}, "hell": {"zone": Rect2i(36, 78, 10, 3)}}
	var s2 := s.duplicate()
	for c in [[90, 40], [91, 40], [35, 22], [40, 79]]:
		s2[c[1] * N + c[0]] = 2
	s2[57 * N + 50] = 1        # a yard inside the tavern's place
	var hides: Array[Vector2i] = RemakeTownLayout.hiding_cells(walled, s2)
	for c in [Vector2i(48, 56), Vector2i(90, 40), Vector2i(35, 22)]:
		if not hides.has(c):
			_fail("a wall at %s hides who is behind it" % str(c))
	for c in [Vector2i(20, 50), Vector2i(32, 12), Vector2i(50, 57), Vector2i(92, 40), Vector2i(40, 79)]:
		if hides.has(c):
			_fail("%s is a tree, a boulder, a yard, a gap or a crack: it hides nobody" % str(c))
	if RemakeTownLayout.place_landmarks(walled, s2, []).get("hides", []) != hides:
		_fail("the layer is told which cells hide somebody")
	for y in range(54, 62):   # half the tavern away: some other town
		for x in range(46, 57):
			s[y * N + x] = 1
	out = RemakeTownLayout.place_town_pieces(lay, g, s)
	if out.houses.size() != 2 or out.has("tree_kinds"):
		_fail("without all nine buildings the reader's own find stays: %s" % str(out.houses))
	for kind in spots:
		var b: Node3D = RemakeCottageGenerator.build(kind)
		var box := _mesh_aabb(b)
		var size: Vector2i = spots[kind].size
		var wide := 2.6 if kind == "witch" else 2.0   # her kettle stands beside the hut; eaves and light reach over the walls
		if box.position.x < -wide or box.position.z < -wide or box.end.x > float(size.x) + wide or box.end.z > float(size.y) + wide \
				or box.end.y < 2.0 or box.end.y > 7.6 or box.position.y < -0.05:
			_fail("the %s leaves its place: %s in %s" % [kind, str(box), str(size)])
		b.free()
