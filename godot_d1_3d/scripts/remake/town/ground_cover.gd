class_name RemakeGroundCover
extends RefCounted

# The Town's rough grass and pebbles (item 92): small tufts and stones scattered over the grass cells, a few draw
# calls for each square of the map (scatter.gd). Same layout and seed, same places. Nothing stands on paths, paving, water,
# in a house, on a fence line or on a cell that leads somewhere (entrances, the church).

const RemakeGround = preload("res://scripts/remake/remake_ground.gd")
const Scatter = preload("res://scripts/remake/town/scatter.gd")
const RemakePropGenerator = preload("res://scripts/remake/procgen/prop_generator.gd")
const SH_GRASS := preload("res://shaders/remake/remake_grass.gdshader")

const TUFT_SHAPES := 3
const PEBBLE_SHAPES := 2
const TUFTS_PER_CELL := 2.4
const PEBBLE_CHANCE := 0.12
const RECT_KEYS := ["houses", "fences", "stone_walls", "bridges", "boulders"]

static func build(layout: Dictionary, seed: int, map := Vector2i(112, 112)) -> Node3D:
	var root := Node3D.new()
	root.name = "RemakeGroundCover"
	var at := places(layout, seed, map)
	var grass := ShaderMaterial.new()
	grass.shader = SH_GRASS
	for k in (at["tufts"] as Array).size():
		Scatter.build(root, "Tufts_%d" % k, _tuft(k), grass, at["tufts"][k], false)
	for k in (at["pebbles"] as Array).size():
		Scatter.build(root, "Pebbles_%d" % k, RemakePropGenerator.pebble_mesh(k), RemakePropGenerator.rock_material(0), at["pebbles"][k], false)
	return root

# {"tufts": one list per tuft shape, "pebbles": one per stone shape}; an entry is [Transform3D, tint 0..1].
static func places(layout: Dictionary, seed: int, map: Vector2i) -> Dictionary:
	var ground: PackedByteArray = layout.get("ground", PackedByteArray())
	if ground.size() < map.x * map.y:
		return {"tufts": [], "pebbles": []}
	var closed := closed_cells(layout)
	var tufts: Array = []
	var pebbles: Array = []
	for k in TUFT_SHAPES:
		tufts.append([])
	for k in PEBBLE_SHAPES:
		pebbles.append([])
	var rng := RandomNumberGenerator.new()
	for y in map.y:
		for x in map.x:
			if ground[y * map.x + x] != RemakeGround.Ground.GRASS or closed.has(Vector2i(x, y)):
				continue
			rng.seed = hash(Vector3i(x, y, seed))
			# grass grows in patches: the same slow wave thins and thickens it over several cells
			var patch := 0.5 + 0.5 * sin(x * 0.55 + sin(y * 0.31) * 2.0) * cos(y * 0.47 + sin(x * 0.23) * 2.0)
			var n := int(floor(TUFTS_PER_CELL * (0.35 + 1.3 * patch) + rng.randf()))
			for _i in n:
				var s := rng.randf_range(0.7, 1.35)
				var at := Vector3(x + rng.randf_range(0.06, 0.94), 0.0, y + rng.randf_range(0.06, 0.94))
				tufts[rng.randi() % TUFT_SHAPES].append([Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s)), at), rng.randf()])
			if rng.randf() < PEBBLE_CHANCE:
				var s2 := rng.randf_range(0.10, 0.26)
				var at2 := Vector3(x + rng.randf_range(0.15, 0.85), -0.01, y + rng.randf_range(0.15, 0.85))
				pebbles[rng.randi() % PEBBLE_SHAPES].append([Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s2, s2 * 0.6, s2)), at2), rng.randf()])
	return {"tufts": tufts, "pebbles": pebbles}

# Cells something else stands on or that lead somewhere: Vector2i -> true.
static func closed_cells(layout: Dictionary) -> Dictionary:
	var out := {}
	for key in RECT_KEYS:
		for r: Rect2i in layout.get(key, []):
			_close(out, r)
	for key in ["church", "fountain"]:
		_close(out, layout.get(key, Rect2i()))
	for kind in layout.get("entrances", {}):
		var e: Dictionary = layout["entrances"][kind]
		_close(out, e.get("zone", Rect2i()))
		if e.has("trigger"):
			_close(out, Rect2i(e["trigger"], Vector2i.ONE))
	for key in ["props", "rocks", "headstones", "porches"]:
		for c in layout.get(key, []):
			if c is Vector2i:
				out[c] = true
			elif c is Rect2i:
				_close(out, c)
	return out

static func _close(out: Dictionary, r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out[Vector2i(x, y)] = true

# Seven to ten thin blades fanning out of one point; COLOR.r runs from foot to tip, COLOR.g varies the blade.
static func _tuft(k: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(k, 5557))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 7 + k:
		var a := TAU * (float(b) + rng.randf_range(-0.3, 0.3)) / float(7 + k)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * rng.randf_range(0.009, 0.015)
		var foot := out * rng.randf_range(0.0, 0.05)
		var tip := foot + out * rng.randf_range(0.04, 0.12) + Vector3.UP * rng.randf_range(0.07, 0.17)
		var shade := rng.randf()
		st.set_normal(Vector3.UP)
		for v in [[foot - side, 0.0], [foot + side, 0.0], [tip, 1.0]]:
			st.set_color(Color(v[1], shade, 0))
			st.add_vertex(v[0])
	return st.commit()
