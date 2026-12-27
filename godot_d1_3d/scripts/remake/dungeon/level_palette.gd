class_name RemakeLevelPalette
extends RefCounted

# The colours of the level on screen (item 92). The engine draws each level of a theme in one of four or five palettes
# (Hive 1 is blue, Hive 2 brown, Hive 3 olive), while the kit's stone and floor are painted once, after one of them. This
# measures the engine's own pieces when a level is built and says how far the kit's colours have to move: a factor for
# each of floor, wall and mass. Only averages are read, at run time; no picture is kept (Rule #12).

const KINDS: Array[StringName] = [&"floor", &"wall", &"mass", &"bone", &"pool"]   # bone: the pale part of Hell's walls
const BONE := 0.36        # paler than this is bone, darker is flesh
const GRID := 112
const PIECES := 10        # the commonest pieces of a kind stand for it
const PIXEL_STEP := 3     # every third pixel each way is plenty for an average
const FLOOR_ROWS := 32    # a piece's floor diamond; above it stands the wall
const ANSWER := 0.83      # how strongly the screen follows the palette (measured with scripts/look_pairs.sh)
const LIMIT := Vector2(0.55, 1.7)
# The averages of the level each theme was painted after (capture_look_pairs.gd, LEVEL_OF), gamma undone, 0..1.
const PAINTED_AFTER := {
	&"cathedral": {&"floor": Vector3(0.267, 0.247, 0.214), &"wall": Vector3(0.241, 0.240, 0.255), &"mass": Vector3(0.242, 0.222, 0.211)},   # level 1
	&"catacombs": {&"floor": Vector3(0.174, 0.158, 0.138), &"wall": Vector3(0.257, 0.213, 0.210), &"mass": Vector3(0.298, 0.252, 0.310)},   # level 6
	&"caves": {&"floor": Vector3(0.228, 0.160, 0.160), &"wall": Vector3(0.145, 0.096, 0.096), &"mass": Vector3(0.138, 0.089, 0.089)},   # level 10
	&"hell": {&"floor": Vector3(0.254, 0.208, 0.189), &"wall": Vector3(0.271, 0.101, 0.075), &"mass": Vector3(0.370, 0.000, 0.000), &"bone": Vector3(0.451, 0.447, 0.351)},   # level 14
	&"hive": {&"floor": Vector3(0.150, 0.195, 0.153), &"wall": Vector3(0.092, 0.135, 0.140), &"mass": Vector3(0.078, 0.124, 0.126), &"pool": Vector3(0.120, 0.252, 0.099)},   # level 17
	&"crypt": {&"floor": Vector3(0.175, 0.144, 0.157), &"wall": Vector3(0.201, 0.167, 0.185), &"mass": Vector3(0.212, 0.128, 0.103)},   # level 21
}

# {kind: Vector3 average} of the level's commonest pieces. picture: piece id -> {"width", "height", "rgba"}
# (DiabloBridge.get_dungeon_piece_data). gamma: the exponent already in the engine's palette; it is undone.
static func measure(cells: Array, grid: PackedInt32Array, picture: Callable, gamma := 1.0, bones := false) -> Dictionary:
	var seen := {&"floor": {}, &"wall": {}, &"mass": {}, &"pool": {}}
	var inv := 1.0 / clampf(gamma, 0.05, 4.0)
	for i in mini(cells.size(), grid.size()):
		var kind := kind_of(cells[i])
		if kind == &"mass" and bool((cells[i] as Dictionary).get("rock", false)) and _at_edge(cells, i):
			kind = &"wall"   # the rock's face
		if kind != &"" and grid[i] >= 0:
			var ids: Dictionary = seen[kind]
			ids[grid[i]] = int(ids.get(grid[i], 0)) + 1
	var out := {}
	for kind in KINDS:
		if kind == &"bone" and not bones:
			continue
		var ids: Dictionary = seen[&"wall" if kind == &"bone" else kind]
		var order: Array = ids.keys()
		order.sort_custom(func(a: int, b: int) -> bool: return ids[a] > ids[b] if ids[a] != ids[b] else a < b)
		var sum := Vector4.ZERO
		for id: int in order.slice(0, PIECES):
			sum += _sum(picture.call(id), &"wall" if kind == &"bone" else kind, inv,
				Vector2(BONE, 2.0) if kind == &"bone" else Vector2(0.0, BONE if bones and kind == &"wall" else 2.0))
		if sum.w >= 64.0:
			out[kind] = Vector3(sum.x, sum.y, sum.z) / sum.w
	return out

# What a cell of the builder shows: plain floor, a wall, or the solid mass behind the walls.
static func kind_of(c: Dictionary) -> StringName:
	if bool(c.get("column", false)) or c.has("spiral"):
		return &""
	if bool(c.get("rock", false)):   # caves_terrain.gd mark(): solid, though its floor reads "stone"
		return &"mass"
	if c.get("nw", &"") != &"" or c.get("ne", &"") != &"":
		return &"wall"
	var f: StringName = c.get("floor", &"void")
	if f == &"water" or f == &"lava":
		return &"pool"
	return &"mass" if f == &"void" else (&"floor" if f == &"stone" else &"")

static func _at_edge(cells: Array, i: int) -> bool:
	for n: int in [i - 1, i + 1, i - GRID, i + GRID]:
		if n >= 0 and n < cells.size() and not bool((cells[n] as Dictionary).get("rock", false)):
			return true
	return false

# The sum of the pixels whose brightness lies in `band`, and in w how many.
static func _sum(p: Dictionary, kind: StringName, inv: float, band: Vector2) -> Vector4:
	var w := int(p.get("width", 0))
	var h := int(p.get("height", 0))
	var px: PackedByteArray = p.get("rgba", PackedByteArray())
	var sum := Vector4.ZERO
	if w <= 0 or px.size() < w * h * 4:
		return sum
	var from := maxi(0, h - FLOOR_ROWS) if kind == &"floor" or kind == &"pool" else 0   # a mass piece is mass all over
	var to := h - FLOOR_ROWS if kind == &"wall" else h
	for y in range(from, to, PIXEL_STEP):
		for x in range(0, w, PIXEL_STEP):
			var i := (y * w + x) * 4
			if px[i + 3] < 128:
				continue
			var c := Vector4(pow(px[i] / 255.0, inv), pow(px[i + 1] / 255.0, inv), pow(px[i + 2] / 255.0, inv), 1.0)
			var pale := (c.x + c.y + c.z) / 3.0
			if pale >= band.x and pale < band.y:
				sum += c
	return sum

# {kind: Vector3 factor} for the kit's colours; a kind that was not measured, or a theme nobody painted, stays as it is.
static func factors(theme: StringName, measured: Dictionary, painted := PAINTED_AFTER) -> Dictionary:
	var out := {}
	var ref: Dictionary = painted.get(theme, {})
	for kind in KINDS:
		if not (ref.has(kind) and measured.has(kind)):
			continue
		var m: Vector3 = measured[kind]
		var r: Vector3 = ref[kind]
		var f := Vector3.ONE
		for i in 3:
			f[i] = snappedf(clampf(pow(maxf(m[i], 0.004) / maxf(r[i], 0.004), ANSWER), LIMIT.x, LIMIT.y), 0.01)
		out[kind] = f
	return out

# What the kit gets (RemakeCathedralKit.set_theme): the factors, and under "seen" the colours they come from.
static func look(theme: StringName, measured: Dictionary, painted := PAINTED_AFTER) -> Dictionary:
	var out := factors(theme, measured, painted)
	out[&"seen"] = measured
	return out

# A colour of the kit in the level's palette. Near the painted palette its factor is enough; far from it (teal bubbles
# that should be brown) no factor brings the missing red, so the colour takes the hue that was seen and keeps its own
# brightness.
const FAR := 1.5
static func move(c: Vector3, factor: Vector3, seen: Vector3) -> Vector3:
	var out := c * factor
	var seen_sum := seen.x + seen.y + seen.z
	if seen_sum <= 0.0:
		return out
	var far := 0.0
	for i in 3:
		far = maxf(far, absf(log(maxf(factor[i], 0.01))))
	return out.lerp(seen * ((c.x + c.y + c.z) / seen_sum), clampf(far / log(FAR), 0.0, 1.0))
