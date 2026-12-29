class_name RemakeTownLayout
extends RefCounted

# Town layout for the Remake Town layer, read from the engine's own grids at runtime (Rule #12: nothing from
# the MPQ is stored): per-piece colour stats from the engine's piece images, the solidity grid (0 void,
# 1 walkable, 2 solid, 3 special = Town's tree-leaf draw order), and the piece grid. Pure functions.

const RemakeCottageGenerator = preload("res://scripts/remake/procgen/cottage_generator.gd")
const RemakeGround = preload("res://scripts/remake/remake_ground.gd")

const SIZE := 112
const TALL_MIN_HEIGHT := 40
const FLOOR_ROWS := 32

# palette_gamma: the exponent the engine applied to its palette (native_25d_view palette_gamma, Rule #4);
# the colours are mapped back with pow(c, 1 / exponent) so the rules read the same at every gamma setting.
static func piece_stats(img: Image, palette_gamma: float = 1.0) -> Dictionary:
	var inv := 1.0 / clampf(palette_gamma, 0.05, 4.0)
	var w := img.get_width()
	var h := img.get_height()
	var floor_start := maxi(0, h - FLOOR_ROWS)
	var fsum := Color(0, 0, 0, 0)
	var fcount := 0
	var tsum := Color(0, 0, 0, 0)
	var tcount := 0
	var green := 0
	var opaque := 0
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			if inv != 1.0:
				c = Color(pow(c.r, inv), pow(c.g, inv), pow(c.b, inv), c.a)
			opaque += 1
			if c.g > c.r and c.g > c.b * 1.1:
				green += 1
			if y >= floor_start:
				fsum += c
				fcount += 1
			else:
				tsum += c
				tcount += 1
	var floor_col := Color(fsum.r / fcount, fsum.g / fcount, fsum.b / fcount) if fcount > 0 else Color(0, 0, 0)
	var tall := h > TALL_MIN_HEIGHT
	var top_col := floor_col
	if tall and tcount > 0:
		top_col = Color(tsum.r / tcount, tsum.g / tcount, tsum.b / tcount)
	return {
		"tall": tall,
		"height": h,
		"floor_color": floor_col,
		"top_color": top_col,
		"green": float(green) / float(opaque) if opaque > 0 else 0.0,
	}

# Ground from a piece's floor colour. Town data (2026-12-03): grass is nearly grey (saturation < 0.1) with
# hues all over, so colour only tells the river (blue) and reddish dirt patches apart; the rest is grass.
static func _is_blue(c: Color) -> bool:
	return c.h >= 0.5 and c.h <= 0.72 and c.s >= 0.12

static func _ground_for(c: Color) -> int:
	if _is_blue(c):
		return RemakeGround.Ground.WATER
	if (c.h >= 0.85 or c.h <= 0.12) and c.s >= 0.12:
		return RemakeGround.Ground.DIRT
	return RemakeGround.Ground.GRASS

# Town structure from the grids (2026-12-03 rules, from the real Town):
#  - water: solid floor-height blue cells, plus tall blue cells touching them (the river's banks);
#  - solid tall cells (not water) form 4-connected groups. Groups of 4+ cells are buildings and walls, cut
#    into rectangles (houses >= 2x2, fences 1 thick, 1x1 props). Groups of 1-3 are a tree when a leaf cell
#    (solidity 3, Town's tree-leaf draw order) is within 2 cells or a walkable tall cell touches them, else
#    a rock (boulders);
#  - solid floor-height cells that are not blue (the map edge) are plain ground.
static func classify(grid: PackedInt32Array, solid: PackedByteArray, stats: Dictionary) -> Dictionary:
	var n := SIZE * SIZE
	var ground := PackedByteArray()
	ground.resize(n)
	ground.fill(RemakeGround.Ground.GRASS)
	var tall := PackedByteArray()
	tall.resize(n)
	var blue := PackedByteArray()
	blue.resize(n)
	for i in n:
		var st = stats.get(grid[i])
		if st == null:
			continue   # missing piece: walkable grass floor
		ground[i] = _ground_for(st.floor_color)
		tall[i] = 1 if st.tall else 0
		blue[i] = 1 if _is_blue(st.floor_color) else 0

	# floor-height blue solid cells are either the river (thin bands, about 2 cells wide) or a building's roof
	# (Tristram draws roofs as floor-height pieces: thick filled blocks). Tell them apart by thickness: the
	# share of cells whose four neighbours are all in the same group.
	var water := PackedByteArray()
	water.resize(n)
	var roof := PackedByteArray()
	roof.resize(n)
	var blue_floor := PackedByteArray()
	blue_floor.resize(n)
	for i in n:
		if solid[i] == 2 and blue[i] == 1 and tall[i] == 0:
			blue_floor[i] = 1
	# thickness is judged on the blue floor together with the solid tall cells touching it (a roof split by
	# inner wall columns is still one thick block; the river stays thin with its banks)
	var body := PackedByteArray()
	body.resize(n)
	for i in n:
		if solid[i] == 2 and (tall[i] == 1 or blue_floor[i] == 1):
			body[i] = 1
	var boulders: Array[Rect2i] = []
	var stone_walls: Array[Rect2i] = []
	var boulder_cell := PackedByteArray()
	boulder_cell.resize(n)
	for group in _groups(body):
		var has_blue := false
		var inner := 0
		var blue_count := 0
		var tall_count := 0
		var tall_blue := 0
		for j in group:
			blue_count += blue_floor[j]
			tall_count += tall[j]
			if tall[j] == 1 and blue[j] == 1:
				tall_blue += 1
			if blue_floor[j] == 1:
				has_blue = true
			var nb := _neighbours4(j)
			var all_in := nb.size() == 4
			for m in nb:
				if body[m] == 0:
					all_in = false
					break
			if all_in:
				inner += 1
		# rocks: mostly tall blue rock pieces (Town data, 2026-12-04: the west rock field is 703 of 705 tall cells
		# blue; roofs are mostly floor, their walls far less blue). Boulders and dry-stone walls, never water.
		if tall_count > 0 and tall_count >= blue_count and float(tall_blue) >= 0.8 * float(tall_count):
			_split_rocks(group, boulders, stone_walls)
			for j in group:
				boulder_cell[j] = 1
				ground[j] = RemakeGround.Ground.GRASS   # the colour pass read the blue rock as water
			continue
		if not has_blue:
			continue
		var is_roof: bool = group.size() >= 9 and float(inner) / float(group.size()) >= 0.25
		if not is_roof and _solid_block(group, solid, blue_count, tall_count):
			is_roof = true   # a thatched house (all solid) or Gillian's house: roof core with walls, ~80% solid
		for j in group:
			if blue_floor[j] == 1:
				if is_roof:
					roof[j] = 1
				else:
					water[j] = 1
	for i in n:
		if solid[i] == 2 and blue[i] == 1 and tall[i] == 1 and boulder_cell[i] == 0 and _touches(i, water, 1):
			water[i] = 2
	# the stream's bank pieces (solid, floor-height, not blue enough on average): where the stream steps
	# diagonally its blue cells meet only at corners, and without the banks it drew as a row of puddles
	for i in n:
		if solid[i] == 2 and tall[i] == 0 and blue[i] == 0 and water[i] == 0 and _touches(i, water, 1):
			water[i] = 3
	for i in n:
		if water[i] != 0:
			ground[i] = RemakeGround.Ground.WATER
		elif ground[i] == RemakeGround.Ground.WATER and solid[i] == 2:
			ground[i] = RemakeGround.Ground.GRASS   # blue rock pieces read as water by colour: only the river is water
	var bridges := _bridges(solid, water)
	for br: Rect2i in bridges:
		for y in range(br.position.y, br.end.y):
			for x in range(br.position.x, br.end.x):
				ground[y * SIZE + x] = RemakeGround.Ground.WATER   # the stream runs on under the deck


	# buildings: each roof plus the solid cells (walls, eaves) connected to it, but never the river
	var structure := PackedByteArray()
	structure.resize(n)
	var queue: Array[int] = []
	for i in n:
		if roof[i] == 1:
			structure[i] = 1
			queue.append(i)
			ground[i] = RemakeGround.Ground.GRASS
	var qi := 0
	while qi < queue.size():
		var j: int = queue[qi]
		qi += 1
		for m in _neighbours4(j):
			if structure[m] == 0 and solid[m] == 2 and water[m] == 0:
				structure[m] = 1
				queue.append(m)

	# other solid tall groups
	var cand := PackedByteArray()
	cand.resize(n)
	for i in n:
		if solid[i] == 2 and tall[i] == 1 and water[i] == 0 and structure[i] == 0 and boulder_cell[i] == 0:
			cand[i] = 1
	var trees: Array[Vector2i] = []
	var rocks: Array[Vector2i] = []
	var seen := PackedByteArray()
	seen.resize(n)
	for i in n:
		if cand[i] == 0 or seen[i] == 1:
			continue
		var group: Array[int] = [i]
		seen[i] = 1
		var k := 0
		while k < group.size():
			var j: int = group[k]
			k += 1
			for m in _neighbours4(j):
				if cand[m] == 1 and seen[m] == 0:
					seen[m] = 1
					group.append(m)
		if group.size() >= 4:
			for j in group:
				structure[j] = 1
			continue
		var first: int = group.min()
		var cell := Vector2i(first % SIZE, first / SIZE)
		if _tree_cues(group, solid, tall):
			trees.append(cell)
		elif _all_blue(group, blue):
			boulders.append(_bbox(group))   # blue boulders: drawn big, not as pebbles
		else:
			rocks.append(cell)


	var houses: Array[Rect2i] = []
	var fences: Array[Rect2i] = []
	var props: Array[Vector2i] = []
	var run := PackedInt32Array()
	run.resize(n)
	while true:
		# run[i]: number of consecutive structure cells starting at i going right
		for y in SIZE:
			var r := 0
			for x in range(SIZE - 1, -1, -1):
				r = r + 1 if structure[y * SIZE + x] == 1 else 0
				run[y * SIZE + x] = r
		var best_area := 0
		var best := Rect2i()
		for y in SIZE:
			for x in SIZE:
				var w := run[y * SIZE + x]
				if w == 0:
					continue
				var rr := y
				while rr < SIZE:
					w = mini(w, run[rr * SIZE + x])
					if w == 0:
						break
					var area := w * (rr - y + 1)
					if area > best_area:
						best_area = area
						best = Rect2i(x, y, w, rr - y + 1)
					rr += 1
		if best_area == 0:
			break
		for yy in range(best.position.y, best.end.y):
			for xx in range(best.position.x, best.end.x):
				structure[yy * SIZE + xx] = 0
		if best.size.x >= 2 and best.size.y >= 2:
			houses.append(best)
		elif best.size.x == 1 and best.size.y == 1:
			props.append(best.position)
		else:
			fences.append(best)

	return {"ground": ground, "houses": houses, "trees": trees, "fences": fences, "props": props, "rocks": rocks,
		"boulders": boulders, "stone_walls": stone_walls, "bridges": bridges}

# Bridges: runs of 2+ walkable cells with the stream on both sides (above and below for a stream flowing
# along y, so the deck runs along x, and the other way round), one cell longer at each end onto the banks.
static func _bridges(solid: PackedByteArray, water: PackedByteArray) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for along_x in [true, false]:
		for a in SIZE:
			var start := -1
			for b in SIZE + 1:
				var gap := false
				if b < SIZE:
					var c := Vector2i(b, a) if along_x else Vector2i(a, b)
					var side := Vector2i(0, 1) if along_x else Vector2i(1, 0)
					var p := c - side
					var q := c + side
					gap = solid[c.y * SIZE + c.x] == 1 and water[c.y * SIZE + c.x] == 0 \
						and p.x >= 0 and p.y >= 0 and q.x < SIZE and q.y < SIZE \
						and water[p.y * SIZE + p.x] != 0 and water[q.y * SIZE + q.x] != 0
				if gap and start < 0:
					start = b
				elif not gap and start >= 0:
					if b - start >= 2:
						var s0 := maxi(start - 1, 0)
						var s1 := mini(b + 1, SIZE)
						out.append(Rect2i(s0, a, s1 - s0, 1) if along_x else Rect2i(a, s0, 1, s1 - s0))
					start = -1
	return out

# A rock group as the original draws it: runs of 4+ cells one cell thick are dry-stone walls; a small rest is
# one boulder cluster; a big rest (a rock field) is covered by blocks of up to 3x3 cells, each one boulder.
static func _split_rocks(group: Array, boulders: Array[Rect2i], walls: Array[Rect2i]) -> void:
	var inside := {}
	for j in group:
		inside[j] = true
	var bb := _bbox(group)
	var used := {}
	for horizontal in [true, false]:
		var lines: int = bb.size.y if horizontal else bb.size.x
		var steps: int = bb.size.x if horizontal else bb.size.y
		for a in lines:
			var start := -1
			for b in steps + 1:
				var thin := false
				var cell := Vector2i.ZERO
				if b < steps:
					cell = Vector2i(bb.position.x + b, bb.position.y + a) if horizontal else Vector2i(bb.position.x + a, bb.position.y + b)
					var i := cell.y * SIZE + cell.x
					var side := Vector2i(0, 1) if horizontal else Vector2i(1, 0)
					thin = inside.has(i) and not used.has(i) and not _has_cell(inside, cell - side) and not _has_cell(inside, cell + side)
				if thin and start < 0:
					start = b
				elif not thin and start >= 0:
					var run := b - start
					if run >= 4:
						var r := Rect2i(bb.position.x + start, bb.position.y + a, run, 1) if horizontal else Rect2i(bb.position.x + a, bb.position.y + start, 1, run)
						walls.append(r)
						for k in run:
							var c := r.position + (Vector2i(k, 0) if horizontal else Vector2i(0, k))
							used[c.y * SIZE + c.x] = true
					start = -1
	var rest: Array[int] = []
	for j in group:
		if not used.has(j):
			rest.append(j)
	if rest.is_empty():
		return
	var rb := _bbox(rest)
	if used.is_empty() and maxi(rb.size.x, rb.size.y) <= 5:
		boulders.append(rb)
		return
	rest.sort()
	for j in rest:
		if used.has(j):
			continue
		var c := Vector2i(j % SIZE, j / SIZE)
		var block := Rect2i(c, Vector2i.ONE)
		for s in [3, 2]:
			var fill := 0
			for yy in range(c.y, c.y + s):
				for xx in range(c.x, c.x + s):
					var m := yy * SIZE + xx
					if xx < SIZE and yy < SIZE and inside.has(m) and not used.has(m):
						fill += 1
			if fill * 3 >= s * s * 2:   # two thirds of the block are free rock cells
				block = Rect2i(c, Vector2i(s, s)).intersection(Rect2i(0, 0, SIZE, SIZE))
				break
		for yy in range(block.position.y, block.end.y):
			for xx in range(block.position.x, block.end.x):
				used[yy * SIZE + xx] = true
		boulders.append(block)

# A compact, nearly fully solid block (3x3 to 8x8): a building, whatever its pieces' colours. The river is
# never this: its stretches are two cells wide and its banks leave the block's corners open. A block that is
# only 80% solid still counts when the group holds a blue-floor roof core (4+ cells) with walls (8+ tall
# cells) around it — Gillian's house (R-2); river stretches have no tall cells and rock groups never reach here.
static func _solid_block(group: Array, solid: PackedByteArray, blue_count := 0, tall_count := 0) -> bool:
	var bb := _bbox(group)
	if bb.size.x < 3 or bb.size.y < 3 or bb.size.x > 8 or bb.size.y > 8:
		return false
	var filled := 0
	for y in range(bb.position.y, bb.end.y):
		for x in range(bb.position.x, bb.end.x):
			if solid[y * SIZE + x] == 2:
				filled += 1
	if float(filled) >= 0.85 * float(bb.get_area()):
		return true
	return blue_count >= 4 and tall_count >= 8 and float(filled) >= 0.75 * float(bb.get_area())

static func _has_cell(inside: Dictionary, c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < SIZE and c.y < SIZE and inside.has(c.y * SIZE + c.x)

static func _all_blue(group: Array, blue: PackedByteArray) -> bool:
	for j in group:
		if blue[j] == 0:
			return false
	return true

static func _bbox(group: Array) -> Rect2i:
	var minx := SIZE
	var miny := SIZE
	var maxx := -1
	var maxy := -1
	for j in group:
		var x: int = j % SIZE
		var y: int = j / SIZE
		minx = mini(minx, x)
		miny = mini(miny, y)
		maxx = maxi(maxx, x)
		maxy = maxi(maxy, y)
	return Rect2i(minx, miny, maxx - minx + 1, maxy - miny + 1)

# 4-connected groups of the cells where mask != 0.
static func _groups(mask: PackedByteArray) -> Array:
	var out: Array = []
	var seen := PackedByteArray()
	seen.resize(mask.size())
	for i in mask.size():
		if mask[i] == 0 or seen[i] == 1:
			continue
		var group: Array[int] = [i]
		seen[i] = 1
		var k := 0
		while k < group.size():
			var j: int = group[k]
			k += 1
			for m in _neighbours4(j):
				if mask[m] != 0 and seen[m] == 0:
					seen[m] = 1
					group.append(m)
		out.append(group)
	return out

static func _neighbours4(i: int) -> Array[int]:
	var out: Array[int] = []
	var x := i % SIZE
	var y := i / SIZE
	if x > 0: out.append(i - 1)
	if x < SIZE - 1: out.append(i + 1)
	if y > 0: out.append(i - SIZE)
	if y < SIZE - 1: out.append(i + SIZE)
	return out

static func _touches(i: int, mask: PackedByteArray, value: int) -> bool:
	for m in _neighbours4(i):
		if mask[m] == value:
			return true
	return false

# A small solid tall group is a tree when a leaf cell (solidity 3) lies within 2 cells of it, or a walkable
# tall cell (an overhanging crown) touches it.
static func _tree_cues(group: Array[int], solid: PackedByteArray, tall: PackedByteArray) -> bool:
	for j in group:
		var x := j % SIZE
		var y := j / SIZE
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var nx := x + dx
				var ny := y + dy
				if nx < 0 or ny < 0 or nx >= SIZE or ny >= SIZE:
					continue
				var m := ny * SIZE + nx
				if solid[m] == 3:
					return true
				if absi(dx) + absi(dy) == 1 and solid[m] == 1 and tall[m] == 1:
					return true
	return false

# ---- Landmarks: house owners, door walls, building styles and the well-fountain, from the engine's own Town
# NPC positions (pure; the input layout is never mutated).

const NPC_KEYS: Array[String] = ["griswold", "pepin", "cain", "ogden", "adria", "gillian", "wirt", "farnham", "cow", "wounded"]
const NPC_STYLES := {"griswold": "forge", "ogden": "tavern", "pepin": "healer", "adria": "witch"}
const OWNER_RANGE := 6
const FOUNTAIN_RANGE := 4

# Towners whose names carry no key: Diablo's slain townsman (after the Butcher's quest) and Hellfire's Complete Nut (a man
# in a cow suit, R-3), Lester and Celia.
const NPC_ALIASES := {"slain": "slain", "complete nut": "cow_suit", "lester": "lester", "farmer": "lester", "celia": "celia"}
# What a finished quest changes (towners.cpp): Celia has her bear back, the Complete Nut wears the moose suit.
const QUEST_KEYS := {"celia": [18, "celia_bear"], "cow_suit": [23, "moose_suit"]}   # key -> [Q_GIRL / Q_JERSEY, new key]

static func quest_key(key: String, finished: Array) -> String:
	var row: Array = QUEST_KEYS.get(key, [])
	return row[1] if not row.is_empty() and finished.has(row[0]) else key

# R-6 (plan item 5): the engine's _talker_id is language-proof — a localized engine renames the
# towners and the name matching below would silently stop keying them. The table maps the enum
# (DevilutionX/Source/towners.h, TOWN_SMITH..TOWN_COWFARM) to the preset keys. TOWN_DEADGUY (2)
# defaults to "wounded"; the "slain" name alias wins over it, because the name carries the quest
# state ("Wounded Townsman" vs "Slain Townsman", towners.cpp TownDead).
const TTYPE_KEYS := {0: "griswold", 1: "pepin", 2: "wounded", 3: "ogden", 4: "cain", 5: "farnham",
	6: "adria", 7: "gillian", 8: "wirt", 9: "cow", 10: "lester", 11: "celia", 12: "cow_suit"}

static func npc_key(npc_name: String, ttype: int = -1) -> String:
	var low := npc_name.to_lower()
	for a in NPC_ALIASES:
		if low.contains(a):
			return NPC_ALIASES[a]
	if TTYPE_KEYS.has(ttype):
		return TTYPE_KEYS[ttype]
	for k in NPC_KEYS:
		if low.contains(k):
			return k
	return ""

static func _gap_x(c: Vector2i, r: Rect2i) -> int:
	if c.x < r.position.x:
		return r.position.x - c.x
	if c.x >= r.end.x:
		return c.x - r.end.x + 1
	return 0

static func _gap_y(c: Vector2i, r: Rect2i) -> int:
	if c.y < r.position.y:
		return r.position.y - c.y
	if c.y >= r.end.y:
		return c.y - r.end.y + 1
	return 0

static func _cheb_to_rect(c: Vector2i, r: Rect2i) -> int:
	return maxi(_gap_x(c, r), _gap_y(c, r))

# A person standing inside their house rect (Griswold on his forge's solid porch) cuts it: the house keeps the
# largest part (at least 2x2) that leaves the person's cell outside, and the strip from the person's row or
# column outwards becomes an open forecourt: bare ground, no roof (owner, 2026-12-15: the old porch roof
# hid Griswold). The kept house is set back from it and gets a small awning (_house_info). Animals stay in
# their barns. Mutates out.houses; returns the forecourts.
static func _carve_forecourts(out: Dictionary, towners: Array) -> Array[Rect2i]:
	var forecourts: Array[Rect2i] = []
	var houses: Array[Rect2i] = []
	for h in out.get("houses", []):
		houses.append(h)
	for t in towners:
		var key := npc_key(str(t.name), int(t.get("ttype", -1)))
		if key == "" or key == "cow":
			continue
		var c: Vector2i = t.cell
		for hi in houses.size():
			var r: Rect2i = houses[hi]
			if not r.has_point(c):
				continue
			# [kept house, forecourt]: cut north of, south of, west of or east of the person's row/column
			var cuts := [
				[Rect2i(r.position.x, r.position.y, r.size.x, c.y - r.position.y), Rect2i(r.position.x, c.y, r.size.x, r.end.y - c.y)],
				[Rect2i(r.position.x, c.y + 1, r.size.x, r.end.y - c.y - 1), Rect2i(r.position.x, r.position.y, r.size.x, c.y + 1 - r.position.y)],
				[Rect2i(r.position.x, r.position.y, c.x - r.position.x, r.size.y), Rect2i(c.x, r.position.y, r.end.x - c.x, r.size.y)],
				[Rect2i(c.x + 1, r.position.y, r.end.x - c.x - 1, r.size.y), Rect2i(r.position.x, r.position.y, c.x + 1 - r.position.x, r.size.y)]]
			var best := -1
			for k in cuts.size():
				var kept: Rect2i = cuts[k][0]
				if kept.size.x >= 2 and kept.size.y >= 2 and (best < 0 or kept.get_area() > (cuts[best][0] as Rect2i).get_area()):
					best = k
			if best < 0:
				forecourts.append(r)   # too small to keep a house: all forecourt
				houses.remove_at(hi)
			else:
				houses[hi] = cuts[best][0]
				forecourts.append(cuts[best][1])
			break
	out["houses"] = houses
	return forecourts

# How far an owner's house standing on a forecourt is set back from it, in cells (the awning stays inside).
const FORECOURT_SETBACK := 0.5

static func _house_info(houses: Array, towners: Array, forecourts: Array = []) -> Array:
	var info: Array = []
	for h in houses:
		info.append({"door_side": Vector2i.ZERO, "door_t": -1.0, "style": "", "owner": ""})
	var cands: Array = []   # [dist, house idx, npc idx]
	var keys: Array[String] = []
	for ni in towners.size():
		var key := npc_key(str(towners[ni].name), int(towners[ni].get("ttype", -1)))
		keys.append(key)
		if key == "" or key == "cain":
			continue
		for hi in houses.size():
			var d := _cheb_to_rect(towners[ni].cell, houses[hi])
			if d <= OWNER_RANGE:
				cands.append([d, hi, ni])
	cands.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]))))
	var house_taken := {}
	var npc_taken := {}
	for c in cands:
		if house_taken.has(c[1]) or npc_taken.has(c[2]):
			continue
		house_taken[c[1]] = true
		npc_taken[c[2]] = true
		var r: Rect2i = houses[c[1]]
		var cell: Vector2i = towners[c[2]].cell
		var gx := _gap_x(cell, r)
		var gy := _gap_y(cell, r)
		var side := Vector2i(0, 1)
		var t := 0.5
		if gx > 0 or gy > 0:
			if gx > gy:
				side = Vector2i(1, 0) if cell.x >= r.end.x else Vector2i(-1, 0)
				t = (cell.y - r.position.y + 0.5) / r.size.y
			else:
				side = Vector2i(0, 1) if cell.y >= r.end.y else Vector2i(0, -1)
				t = (cell.x - r.position.x + 0.5) / r.size.x
			t = clampf(t, 0.1, 0.9)
		var key: String = keys[c[2]]
		info[c[1]] = {"door_side": side, "door_t": t, "style": NPC_STYLES.get(key, ""), "owner": key}
		for f: Rect2i in forecourts:
			if f.has_point(cell) and (gx > 0 or gy > 0):
				# the owner stands on the open strip carved off their house: set the house back, plain awning
				info[c[1]]["setback"] = FORECOURT_SETBACK
				info[c[1]]["awning"] = true
				break
	for hi in houses.size():
		for ni in towners.size():
			if keys[ni] != "" and keys[ni] != "cow" and _hides(houses[hi], towners[ni].cell):
				info[hi]["low"] = true
				break
	return info

# The camera looks from +x+y: a house hides a person when one of its cells is nearer the camera (x and y both
# at least the person's), on the same screen column (x - y within 1), and close enough in depth (x + y) that the
# house's top reaches the person's waist on screen: one unit of height climbs ~2.45 depth units (39.2 px per
# unit up, 16 px per depth unit). The top is the walls (2.4 per storey, two storeys from 4 cells wide) plus a
# gable about half the short side (Pepin's 7x7 house hid Gillian 16 deep). Such a house is built with one storey.
static func _hides(r: Rect2i, c: Vector2i) -> bool:
	var short := mini(r.size.x, r.size.y)
	var top := (4.8 if short >= 4 else 2.4) + 0.5 * float(short)
	var reach := int((top - 1.0) * 2.45)
	for y in range(maxi(r.position.y, c.y), r.end.y):
		for x in range(maxi(r.position.x, c.x), r.end.x):
			if x == c.x and y == c.y:
				continue
			if (x + y) - (c.x + c.y) <= reach and absi((x - y) - (c.x - c.y)) <= 1:
				return true
	return false

## The cells of what may hide somebody: the solid ones of the houses, the church, the dungeons' stone entrances and the dry-stone
## walls. No trees, boulders or fences (plan item 142): who stands behind those is seen well enough.
static func hiding_cells(layout: Dictionary, solid: PackedByteArray) -> Array[Vector2i]:
	var rects: Array = layout.get("houses", []) + layout.get("stone_walls", []) + [layout.get("church", Rect2i())]
	for kind in layout.get("buildings", []):
		rects.append(RemakeCottageGenerator.SPOTS[kind])
	for kind in ["catacombs", "caves", "crypt"]:
		if layout.get("entrances", {}).has(kind):
			rects.append((layout["entrances"][kind]["zone"] as Rect2i).grow(1))
	var out: Array[Vector2i] = []
	var seen := {}
	for r: Rect2i in rects:
		r = r.intersection(Rect2i(0, 0, SIZE, SIZE))
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var c := Vector2i(x, y)
				if not seen.has(c) and solid[y * SIZE + x] == 2:
					seen[c] = true
					out.append(c)
	return out

static func place_landmarks(layout: Dictionary, solid: PackedByteArray, towners: Array) -> Dictionary:
	var out: Dictionary = layout.duplicate(true)
	var forecourts := _carve_forecourts(out, towners)
	out["forecourts"] = forecourts
	var fountain := Rect2i()
	var cain_cell := Vector2i(-1000, -1000)
	var has_cain := false
	for t in towners:
		if npc_key(str(t.name), int(t.get("ttype", -1))) == "cain":
			cain_cell = t.cell
			has_cain = true
			break
	if has_cain and solid.size() == SIZE * SIZE:
		var mask := solid.duplicate()
		for i in mask.size():
			mask[i] = 1 if solid[i] == 2 else 0
		for h in out.get("houses", []) + forecourts:
			for y in range(maxi(h.position.y, 0), mini(h.end.y, SIZE)):
				for x in range(maxi(h.position.x, 0), mini(h.end.x, SIZE)):
					mask[y * SIZE + x] = 0
		var best := FOUNTAIN_RANGE + 1
		for group in _groups(mask):
			var gd := 1 << 30
			var minx := SIZE
			var miny := SIZE
			var maxx := -1
			var maxy := -1
			for j in group:
				var x: int = j % SIZE
				var y: int = j / SIZE
				gd = mini(gd, maxi(absi(x - cain_cell.x), absi(y - cain_cell.y)))
				minx = mini(minx, x)
				miny = mini(miny, y)
				maxx = maxi(maxx, x)
				maxy = maxi(maxy, y)
			if maxx - minx + 1 > 3 or maxy - miny + 1 > 3:
				continue   # only a well-sized group: a wall or tree cluster must never become the fountain
			if gd < best:
				best = gd
				fountain = Rect2i(minx, miny, maxx - minx + 1, maxy - miny + 1)
	if fountain.size != Vector2i.ZERO:
		for key in ["trees", "rocks", "props"]:
			var kept: Array[Vector2i] = []
			for c in out.get(key, []):
				if not fountain.has_point(c):
					kept.append(c)
			out[key] = kept
		for key in ["fences", "houses", "boulders", "stone_walls", "bridges", "forecourts"]:
			var kept_r: Array[Rect2i] = []
			for r in out.get(key, []):
				if not r.intersects(fountain):
					kept_r.append(r)
			out[key] = kept_r
	out["fountain"] = fountain
	out["house_info"] = _house_info(out.get("houses", []), towners, out.get("forecourts", []))
	out["hides"] = hiding_cells(out, solid)
	return out

# ---- R-10 / R-7: the cathedral, its churchyard and the dungeon entrances (design note
# docs/superpowers/specs/2026-12-09-remake-church-entrances-design.md). Pure; the input is never mutated.

const CATHEDRAL_TRIGGER := Vector2i(25, 29)   # the engine's Town trigger into the Cathedral (InitTownTriggers)
const CHURCH_MAX_SPAN := 18                   # rects longer than this (the town wall) never join the church
# Engine piece ids written by town.cpp (TownCloseHive/TownOpenHive at dPiece[79][60], TownCloseGrave/
# TownOpenGrave at dPiece[36][21]); a Town without Hellfire matches neither, so it gets no Hive or Crypt.
const HIVE_PROBE := Vector2i(79, 60)
const HIVE_CLOSED_PIECE := 0x4ea
const HIVE_OPEN_PIECE := 0x48a
const GRAVE_PROBE := Vector2i(36, 21)
const GRAVE_CLOSED_PIECE := 0x52a
const GRAVE_OPEN_PIECE := 0x532
const HELL_SMALL_PIECE := 20   # FillTile(x, 78, 1..4): Hell's closed state is plain grass pieces with low ids
# The cells each entrance's set piece covers (the engine's solid block around the trigger) and its trigger.
const ENTRANCES := {
	"catacombs": {"zone": Rect2i(48, 18, 3, 4), "trigger": Vector2i(49, 21)},
	"caves": {"zone": Rect2i(15, 68, 3, 4), "trigger": Vector2i(17, 69)},
	"hell": {"zone": Rect2i(36, 78, 10, 3), "trigger": Vector2i(41, 80)},
	"hive": {"zone": Rect2i(80, 60, 4, 6), "trigger": Vector2i(80, 62)},
	"crypt": {"zone": Rect2i(34, 21, 4, 4), "trigger": Vector2i(36, 24)},
}

static func _cell(grid, c: Vector2i) -> int:
	return int(grid[c.y * SIZE + c.x])

# Which entrances this Town has and whether each is open, from the grid alone (the layer rebuilds on a grid
# change): Catacombs and Caves open when their trigger cell is walkable, Hell when the fissure pieces replace
# the grass fill, the Hive and the Crypt by the piece ids town.cpp writes. {name: {open, zone, trigger}}.
static func entrances(grid: PackedInt32Array, solid: PackedByteArray) -> Dictionary:
	var out := {}
	if grid.size() < SIZE * SIZE or solid.size() < SIZE * SIZE:
		return out
	var state := {}
	state["catacombs"] = _cell(solid, ENTRANCES.catacombs.trigger) != 2
	state["caves"] = _cell(solid, ENTRANCES.caves.trigger) != 2
	var hell_closed := true
	for x in range(36, 46):
		if _cell(grid, Vector2i(x, 78)) >= HELL_SMALL_PIECE:
			hell_closed = false
			break
	state["hell"] = not hell_closed
	var hv := _cell(grid, HIVE_PROBE)
	if hv == HIVE_CLOSED_PIECE or hv == HIVE_OPEN_PIECE:
		state["hive"] = hv == HIVE_OPEN_PIECE
	var gv := _cell(grid, GRAVE_PROBE)
	if gv == GRAVE_CLOSED_PIECE or gv == GRAVE_OPEN_PIECE:
		state["crypt"] = gv == GRAVE_OPEN_PIECE
	for k in state:
		out[k] = {"open": state[k], "zone": ENTRANCES[k].zone, "trigger": ENTRANCES[k].trigger}
	return out

static func _rects_of(out: Dictionary, key: String) -> Array[Rect2i]:
	var a: Array[Rect2i] = []
	for r in out.get(key, []):
		a.append(r)
	return a

static func _cells_of(out: Dictionary, key: String) -> Array[Vector2i]:
	var a: Array[Vector2i] = []
	for c in out.get(key, []):
		a.append(c)
	return a

# The church: the house rect next to the Cathedral trigger seeds a group, and every house, fence and prop
# touching the group (inside the window north of the trigger, never the long town wall) joins it. Its bbox is
# out.church, and those rects leave houses/fences/props. The churchyard east of it (out.churchyard) gets stone
# walls and headstones come from the pieces' numbers (_walls_and_graves). Then each
# entrance's zone is cleared of every other layout item and out.entrances is set. Call before place_landmarks.
static func place_town_pieces(layout: Dictionary, grid: PackedInt32Array, solid: PackedByteArray) -> Dictionary:
	var out: Dictionary = layout.duplicate(true)
	var houses := _rects_of(out, "houses")
	var fences := _rects_of(out, "fences")
	var props := _cells_of(out, "props")
	var window := Rect2i(CATHEDRAL_TRIGGER.x - 11, CATHEDRAL_TRIGGER.y - 19, 17, 20)
	var seed_i := -1
	for i in houses.size():
		if _cheb_to_rect(CATHEDRAL_TRIGGER, houses[i]) <= 1 and window.encloses(houses[i]):
			seed_i = i
			break
	out["church"] = Rect2i()
	out["churchyard"] = Rect2i()
	out["headstones"] = [] as Array[Vector2i]
	if seed_i >= 0:
		# candidates: [kind, index, rect]
		var cands: Array = []
		for i in houses.size():
			cands.append(["h", i, houses[i]])
		for i in fences.size():
			cands.append(["f", i, fences[i]])
		for i in props.size():
			cands.append(["p", i, Rect2i(props[i], Vector2i.ONE)])
		var in_group := {}
		var group: Array[Rect2i] = [houses[seed_i]]
		in_group["h%d" % seed_i] = true
		var grew := true
		while grew:
			grew = false
			for c in cands:
				var key: String = "%s%d" % [c[0], c[1]]
				var r: Rect2i = c[2]
				if in_group.has(key) or not window.encloses(r) or maxi(r.size.x, r.size.y) > CHURCH_MAX_SPAN:
					continue
				for g in group:
					if r.grow(1).intersects(g):
						in_group[key] = true
						group.append(r)
						grew = true
						break
		# the footprint is the houses' and walls' bbox; touching props (the door posts, a stray piece) only leave
		var bb: Rect2i = houses[seed_i]
		for c in cands:
			if c[0] != "p" and in_group.has("%s%d" % [c[0], c[1]]):
				bb = bb.merge(c[2])
		out["church"] = bb
		var kept_h: Array[Rect2i] = []
		for i in houses.size():
			if not in_group.has("h%d" % i):
				kept_h.append(houses[i])
		var kept_f: Array[Rect2i] = []
		for i in fences.size():
			if not in_group.has("f%d" % i):
				kept_f.append(fences[i])
		var kept_p: Array[Vector2i] = []
		for i in props.size():
			if not in_group.has("p%d" % i):
				kept_p.append(props[i])
		houses = kept_h
		fences = kept_f
		props = kept_p
		out["churchyard"] = Rect2i(bb.end.x, bb.position.y + 2, 10, bb.size.y + 5)
	out["houses"] = houses
	out["fences"] = fences
	out["props"] = props
	_walls_and_graves(out, grid, solid)
	_buildings(out, grid, solid)

	var ent := entrances(grid, solid)
	out["entrances"] = ent
	if ent.has("hive"):
		_free_hive_ground(out)
	for name in ent:
		var zone: Rect2i = ent[name].zone
		for key in ["trees", "rocks", "props", "headstones"]:
			var kept: Array[Vector2i] = []
			for c in out.get(key, []):
				if not zone.has_point(c):
					kept.append(c)
			out[key] = kept
		for key in ["fences", "houses", "boulders", "stone_walls", "bridges"]:
			var kept_rr: Array[Rect2i] = []
			for r in out.get(key, []):
				if not r.intersects(zone):
					kept_rr.append(r)
			out[key] = kept_rr
	return out

# The nine buildings stand on known cells (RemakeCottageGenerator.SPOTS): where most of a spot is solid, the building is
# there (out.buildings). With them it is the engine's Town, and everything else in it goes by its piece number too: what
# the reader took for more houses, wooden fences and small things are pieces of buildings and boulders.
static func _buildings(out: Dictionary, grid: PackedInt32Array, solid: PackedByteArray) -> void:
	var found: Array[String] = []
	for kind in RemakeCottageGenerator.SPOTS:
		var r: Rect2i = RemakeCottageGenerator.SPOTS[kind]
		var n := 0
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				n += 1 if solid[y * SIZE + x] == 2 else 0
		if float(n) >= 0.6 * float(r.get_area()):
			found.append(kind)
	out["buildings"] = found
	if found.size() < RemakeCottageGenerator.SPOTS.size():
		return   # not the engine's Town (a test's grid)
	out["houses"] = [] as Array[Rect2i]
	out["fences"] = [] as Array[Rect2i]
	out["props"] = [] as Array[Vector2i]
	out["rocks"] = [] as Array[Vector2i]
	# trees have their own piece numbers: what the reader took for a tree beside the witch's kettle is none
	var trees: Array[Vector2i] = []
	var kinds := {}
	for i in SIZE * SIZE:
		if solid[i] == 2 and TREE_PIECES.has(grid[i]):
			var c := Vector2i(i % SIZE, i / SIZE)
			trees.append(c)
			kinds[c] = TREE_PIECES[grid[i]]
	out["trees"] = trees
	out["tree_kinds"] = kinds
	_river_and_rocks(out, grid, solid)

# The river with its banks and planks, the boulders and the dry-stone walls, by their numbers (item 151). By colour and shape
# the river ended in a pond at the bridge to the Caves, a boulder stood on that bridge, and thin rows of rocks were walls.
static func _river_and_rocks(out: Dictionary, grid: PackedInt32Array, solid: PackedByteArray) -> void:
	var built: Array[Rect2i] = [out.get("church", Rect2i())]   # there the pieces are the building's: 218 lies hidden under roofs
	built.append_array(RemakeCottageGenerator.SPOTS.values())
	var free := func(c: Vector2i) -> bool: return not built.any(func(r: Rect2i) -> bool: return r.has_point(c))
	var ground: PackedByteArray = out.get("ground", PackedByteArray()).duplicate()
	var has_ground := ground.size() == SIZE * SIZE
	var water := PackedByteArray()
	water.resize(SIZE * SIZE)
	var boulders: Array[Rect2i] = []
	for i in SIZE * SIZE:
		var id := grid[i]
		if _is_river(id) and free.call(Vector2i(i % SIZE, i / SIZE)):
			water[i] = 1 if solid[i] == 2 else 0
			if has_ground:
				ground[i] = RemakeGround.Ground.WATER
		else:
			if has_ground and ground[i] == RemakeGround.Ground.WATER:
				ground[i] = RemakeGround.Ground.GRASS
			if solid[i] == 2 and BOULDERS.has(id) and free.call(Vector2i(i % SIZE, i / SIZE)):
				boulders.append(Rect2i(Vector2i(i % SIZE, i / SIZE), BOULDERS[id]))
	var bridges := _bridges(solid, water)
	for b: Rect2i in bridges:
		if has_ground:
			for y in range(b.position.y, b.end.y):
				for x in range(b.position.x, b.end.x):
					ground[y * SIZE + x] = RemakeGround.Ground.WATER   # the stream runs on under the deck
	if has_ground:
		out["ground"] = ground
	out["bridges"] = bridges
	out["boulders"] = boulders
	var walls: Array[Rect2i] = []
	for r in _rects_of(out, "stone_walls"):
		var id := grid[r.position.y * SIZE + r.position.x]
		if id >= WALL_PIECES.x and id <= WALL_PIECES.y:
			walls.append(r)
	out["stone_walls"] = walls

static func _is_river(id: int) -> bool:
	for r in RIVER_PIECES:
		if id >= r.x and id <= r.y:
			return true
	return false

# Every piece with water in it, from the first to the last of a run; 311, 312, 1261 and 1262 are the planks one walks on.
const RIVER_PIECES: Array[Vector2i] = [Vector2i(261, 276), Vector2i(278, 278), Vector2i(281, 288), Vector2i(291, 291), Vector2i(293, 296),
	Vector2i(300, 301), Vector2i(305, 312), Vector2i(329, 333), Vector2i(337, 340), Vector2i(346, 346), Vector2i(349, 350), Vector2i(352, 352),
	Vector2i(355, 355), Vector2i(360, 364), Vector2i(1159, 1161), Vector2i(1258, 1268)]
# The first solid piece of each rock -> the cells of its stone; the rest of a rock (225, 228, 231 to 233) belongs to that. The
# three of 223 to 225 are two stones, for the fourth cell of that square is free to walk on.
const BOULDERS := {218: Vector2i(1, 1), 220: Vector2i(1, 1), 221: Vector2i(1, 1), 222: Vector2i(1, 1), 223: Vector2i(1, 1),
	224: Vector2i(2, 1), 226: Vector2i(1, 2), 230: Vector2i(2, 2), 1166: Vector2i(1, 1)}

# The trunks' piece numbers: [RemakeTreeGenerator's shape, height]. 783 is the tree that leans over the church's south aisle.
const TREE_PIECES := {130: [5, 3.1], 156: [0, 4.0], 167: [5, 2.7], 179: [4, 2.6], 212: [1, 4.0], 358: [3, 4.0], 783: [2, 4.0]}

# The dry-stone walls and the headstones have piece numbers of their own (item 92, read off the engine's Town): what the
# reader guessed on those cells goes, every run of wall cells is one wall, and a headstone two cells wide is one stone
# (its left cell, also in out.wide_headstones).
const WALL_PIECES := Vector2i(1049, 1122)
const GRAVE_PIECES := Vector2i(957, 1048)

static func _walls_and_graves(out: Dictionary, grid: PackedInt32Array, solid: PackedByteArray) -> void:
	var wall := {}
	var grave := {}
	for i in grid.size():
		if solid[i] != 2:
			continue
		var c := Vector2i(i % SIZE, i / SIZE)
		if grid[i] >= WALL_PIECES.x and grid[i] <= WALL_PIECES.y:
			wall[c] = true
		elif grid[i] >= GRAVE_PIECES.x and grid[i] <= GRAVE_PIECES.y:
			grave[c] = true
	var stones: Array[Vector2i] = []
	var wide: Array[Vector2i] = []
	for c: Vector2i in grave:
		var left := c - Vector2i(1, 0)
		if grave.has(left) and grid[c.y * SIZE + c.x] == grid[left.y * SIZE + left.x] + 1:
			continue
		stones.append(c)
		if grave.has(c + Vector2i(1, 0)) and grid[c.y * SIZE + c.x + 1] == grid[c.y * SIZE + c.x] + 1:
			wide.append(c)
	out["headstones"] = stones
	out["wide_headstones"] = wide
	var taken := wall.duplicate()
	taken.merge(grave)
	for key in ["rocks", "props"]:
		var kept: Array[Vector2i] = []
		for c in _cells_of(out, key):
			if not taken.has(c):
				kept.append(c)
		out[key] = kept
	for key in ["fences", "stone_walls", "boulders"]:
		var kept_r: Array[Rect2i] = []
		for r in _rects_of(out, key):
			var hit := false
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					hit = hit or taken.has(Vector2i(x, y))
			if not hit:
				kept_r.append(r)
		out[key] = kept_r
	var walls := _rects_of(out, "stone_walls")
	for step in [Vector2i(1, 0), Vector2i(0, 1)]:
		var across := Vector2i(step.y, step.x)
		for c: Vector2i in wall:
			if wall.has(c - step):
				continue
			var n := 1
			while wall.has(c + step * n):
				n += 1
			var alone: bool = n == 1 and step.x == 1 and not wall.has(c + across) and not wall.has(c - across)
			if n > 1 or alone:
				walls.append(Rect2i(c, step * n + across))
	out["stone_walls"] = walls

# The Hellfire pieces round the Hive show river, bank and grass in one cell, so the reader takes them all for water: the
# land the original shows there, and the plank bridge beside it (TownCloseHive / TownOpenHive, cells 78..79 x 62..63).
static func _free_hive_ground(out: Dictionary) -> void:
	var ground: PackedByteArray = out.get("ground", PackedByteArray())
	if ground.size() == SIZE * SIZE:
		for y in range(60, 66):
			for x in range(80, 86):
				if x + y > 140:
					ground[y * SIZE + x] = 0
		out["ground"] = ground
	var deck := Rect2i(78, 62, 2, 1)
	var bridges: Array[Rect2i] = [deck]
	for b in _rects_of(out, "bridges"):
		if not b.intersects(deck.grow(1)):   # the reader's own guess at the same planks reaches over the ring
			bridges.append(b)
	out["bridges"] = bridges
