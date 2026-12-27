class_name RemakeGround
extends RefCounted

# The Remake ground: one flat plane over a patch of cells, drawn by remake_ground.gdshader from a class map
# (one R8 texel per cell holding a Ground value). The shader blends neighbouring classes over a
# noise-warped border, so there are no straight tile edges.

const GROUND_SHADER := preload("res://shaders/remake/remake_ground.gdshader")

enum Ground { GRASS = 0, DIRT = 1, COBBLE = 2, WATER = 3 }

static func make_class_map(classes: PackedByteArray, size_cells: Vector2i) -> ImageTexture:
	var img := Image.create_from_data(size_cells.x, size_cells.y, false, Image.FORMAT_R8, classes)
	return ImageTexture.create_from_image(img)

# Puddles of a few cells are blue boulders the Town's reader took for water (item 92): they become grass. Pure.
const SMALLEST_WATER := 10

static func without_puddles(classes: PackedByteArray, size_cells: Vector2i) -> PackedByteArray:
	var out := classes.duplicate()
	var seen := {}
	for i in classes.size():
		if classes[i] != Ground.WATER or seen.has(i):
			continue
		var pool: Array[int] = [i]
		seen[i] = true
		var head := 0
		while head < pool.size():
			var c := Vector2i(pool[head] % size_cells.x, pool[head] / size_cells.x)
			head += 1
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				var j := n.y * size_cells.x + n.x
				if n.x >= 0 and n.y >= 0 and n.x < size_cells.x and n.y < size_cells.y and classes[j] == Ground.WATER and not seen.has(j):
					seen[j] = true
					pool.append(j)
		if pool.size() < SMALLEST_WATER:
			for j in pool:
				out[j] = Ground.GRASS
	return out

# The stream's bed for the shader: per water cell the way it runs (rg, 0.5 = still) and how far it is from a bank (b).
# The way is the long axis of the water cells within FLOW_REACH, always down the picture (towards +z and -x), as the
# original's stream reads.
const FLOW_REACH := 3

static func make_flow_map(classes: PackedByteArray, size_cells: Vector2i) -> ImageTexture:
	var img := Image.create(size_cells.x, size_cells.y, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.5, 0.0))
	for y in size_cells.y:
		for x in size_cells.x:
			if classes[y * size_cells.x + x] == Ground.WATER:
				var f := flow_at(classes, size_cells, Vector2i(x, y))
				img.set_pixel(x, y, Color(f.x * 0.5 + 0.5, f.y * 0.5 + 0.5, f.z))
	# one cell of bank round the water carries its neighbour's values, or the filter would pull the edge to "still"
	var src := img.duplicate() as Image
	for y in size_cells.y:
		for x in size_cells.x:
			if classes[y * size_cells.x + x] == Ground.WATER:
				continue
			var sum := Color(0, 0, 0)
			var n := 0
			for j in range(maxi(y - 1, 0), mini(y + 2, size_cells.y)):
				for i in range(maxi(x - 1, 0), mini(x + 2, size_cells.x)):
					if classes[j * size_cells.x + i] == Ground.WATER:
						sum += src.get_pixel(i, j)
						n += 1
			if n > 0:
				img.set_pixel(x, y, Color(sum.r / n, sum.g / n, 0.0))
	return ImageTexture.create_from_image(img)

# Where the stream itself runs: its cells hold the banks too, so it is drawn RIVER_HALF to both sides of the line that lies
# farthest from the banks, the same width all the way as in the original. Per texel (RIVER_TEXELS to a cell) how far inside the water's
# edge it is: 0.5 = on the edge, +-0.25 per cell.
const RIVER_TEXELS := 4
const RIVER_HALF := 0.88

static func make_river_map(classes: PackedByteArray, size_cells: Vector2i) -> ImageTexture:
	var t := RIVER_TEXELS
	var w := size_cells.x * t
	var h := size_cells.y * t
	var depth := PackedFloat32Array()
	depth.resize(w * h)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0, 0, 0))
	var wet := PackedInt32Array()
	for cy in size_cells.y:
		for cx in size_cells.x:
			if classes[cy * size_cells.x + cx] != Ground.WATER:
				continue
			var dry: Array[Vector2] = []   # the land about this cell
			for j in range(maxi(cy - 3, 0), mini(cy + 4, size_cells.y)):
				for i in range(maxi(cx - 3, 0), mini(cx + 4, size_cells.x)):
					if classes[j * size_cells.x + i] != Ground.WATER:
						dry.append(Vector2(i, j))
			for k in t * t:
				var p := Vector2(float(cx) + (float(k % t) + 0.5) / float(t), float(cy) + (float(k / t) + 0.5) / float(t))
				var d := 3.0
				for c in dry:
					d = minf(d, Vector2(maxf(maxf(c.x - p.x, p.x - c.x - 1.0), 0.0), maxf(maxf(c.y - p.y, p.y - c.y - 1.0), 0.0)).length())
				var at := (cy * t + k / t) * w + cx * t + k % t
				depth[at] = d
				wet.append(at)
	if wet.is_empty():
		return ImageTexture.create_from_image(img)
	# the middle line's depth, carried two cells to both sides
	var reach := t * 2
	var row := PackedFloat32Array()
	row.resize(w * h)
	var near := {}
	for at in wet:
		var x := at % w
		var y := at / w
		var m := 0.0
		for i in range(maxi(x - reach, 0), mini(x + reach + 1, w)):
			m = maxf(m, depth[y * w + i])
		row[at] = m
		for j in range(maxi(y - t, 0), mini(y + t + 1, h), t):   # and a cell of bank round the water
			for i in range(maxi(x - t, 0), mini(x + t + 1, w), t):
				near[j * w + i] = true
	var inside := {}
	for at in wet:
		var x := at % w
		var y := at / w
		var m := 0.0
		for j in range(maxi(y - reach, 0), mini(y + reach + 1, h)):
			m = maxf(m, row[j * w + x])
		inside[at] = depth[at] - m + RIVER_HALF
	for at: int in near:   # smoothed, or the cells' corners would show in the banks
		var x := at % w
		var y := at / w
		var sum := 0.0
		var n := 0.0
		for j in range(maxi(y - 3, 0), mini(y + 4, h)):
			for i in range(maxi(x - 3, 0), mini(x + 4, w)):
				var k := 1.0 / (1.0 + 0.25 * float((i - x) * (i - x) + (j - y) * (j - y)))
				sum += k * float(inside.get(j * w + i, RIVER_HALF - 1.6))
				n += k
		img.set_pixel(x, y, Color(clampf(sum / n * 0.25 + 0.5, 0.0, 1.0), 0, 0))
	return ImageTexture.create_from_image(img)

# x, y: unit direction of the stream at a water cell; z: 0 beside a bank .. 1 with water all round
static func flow_at(classes: PackedByteArray, size_cells: Vector2i, c: Vector2i) -> Vector3:
	var pts: Array[Vector2] = []
	var near := 0
	var mean := Vector2.ZERO
	for j in range(maxi(c.y - FLOW_REACH, 0), mini(c.y + FLOW_REACH + 1, size_cells.y)):
		for i in range(maxi(c.x - FLOW_REACH, 0), mini(c.x + FLOW_REACH + 1, size_cells.x)):
			if classes[j * size_cells.x + i] != Ground.WATER:
				continue
			pts.append(Vector2(i, j))
			mean += Vector2(i, j)
			if absi(i - c.x) <= 1 and absi(j - c.y) <= 1:
				near += 1
	mean /= float(maxi(pts.size(), 1))
	var xx := 0.0
	var yy := 0.0
	var xy := 0.0
	for p in pts:
		var d := p - mean
		xx += d.x * d.x
		yy += d.y * d.y
		xy += d.x * d.y
	var depth := clampf((float(near) - 3.0) / 6.0, 0.0, 1.0)
	if absf(xy) < 1e-4 and absf(xx - yy) < 1e-4:
		return Vector3(0, 0, depth)   # a round pond stands still
	var a := 0.5 * atan2(2.0 * xy, xx - yy)
	var dir := Vector2(cos(a), sin(a))
	if dir.dot(Vector2(-1, 1)) < 0.0:
		dir = -dir
	return Vector3(dir.x, dir.y, depth)

# A plane covering [0, w] x [0, h] on y = 0 (cell (x, y) is world (x, 0, y)), UVs in cells.
static func make_ground(classes: PackedByteArray, size_cells: Vector2i) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := float(size_cells.x)
	var h := float(size_cells.y)
	var corners := [Vector3(0, 0, 0), Vector3(w, 0, 0), Vector3(w, 0, h), Vector3(0, 0, h)]
	# clockwise seen from above (Godot front faces)
	for k in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = corners[k]
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(p.x, p.z))
		st.add_vertex(p)
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "RemakeGround"
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mat.set_shader_parameter("class_map", make_class_map(classes, size_cells))
	mat.set_shader_parameter("map_cells", Vector2(size_cells))
	mat.set_shader_parameter("flow_map", make_flow_map(classes, size_cells))
	mat.set_shader_parameter("river_map", make_river_map(classes, size_cells))
	mi.material_override = mat
	return mi
