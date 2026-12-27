class_name RemakeFountainGenerator
extends RefCounted

# Tristram's fountain on the square, after the original's: a round pale basin on a step, and a drum in the middle whose faces
# used to spout. The root sits at the footprint's corner (0, 0, 0); the basin is centred in [0, size.x] x [0, size.y] with
# a radius of min(size) * 0.45, so it never leaves the footprint.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const Church = preload("res://scripts/remake/procgen/church_generator.gd")

const SIDES := 28
const STONE := Color(0.315, 0.300, 0.330)

static func build(size_cells: Vector2i, seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(seed, size_cells.x, size_cells.y))
	var r := minf(float(size_cells.x), float(size_cells.y)) * 0.45
	var root := Node3D.new()
	root.name = "RemakeFountain"
	var body := Node3D.new()
	body.name = "Body"
	body.position = Vector3(float(size_cells.x) * 0.5, 0.0, float(size_cells.y) * 0.5)
	root.add_child(body)

	# rings from the outside in: [radius, height] of the basin's profile, then of the drum's
	var st := Church._new_st()
	_turned(st, [[1.0, 0.0], [1.0, 0.09], [0.95, 0.13], [0.86, 0.14], [0.84, 0.20], [0.82, 0.74], [0.88, 0.80], [0.88, 0.90],
		[0.80, 0.93], [0.76, 0.90], [0.76, 0.55]], r)
	_turned(st, [[0.40, 0.55], [0.40, 1.02], [0.47, 1.06], [0.47, 1.17], [0.42, 1.21], [0.0, 1.22]], r)
	for k in 5:   # the faces round the drum
		var a := TAU * (float(k) + 0.2) / 5.0
		var out := Vector3(cos(a), 0, sin(a))
		st.set_color(Color(STONE * 0.85, 1.0))
		RemakeMeshKit.add_blob(st, out * r * 0.41 + Vector3(0, 0.90, 0), Vector3(0.075, 0.095, 0.075) * r / 0.9, rng, 1, 0.12)
		st.set_color(Color(0.05, 0.05, 0.06))
		RemakeMeshKit.add_blob(st, out * r * 0.475 + Vector3(0, 0.875, 0), Vector3.ONE * 0.028 * r / 0.9, rng, 0, 0.0)
	Church._part(body, "Basin", st, Church._carved({"spread": 0.7, "grain": 11.0}))

	st = Church._new_st()
	RemakeMeshKit.add_cylinder(st, Vector3(0, 0.78, 0), r * 0.77, r * 0.77, 0.02, SIDES)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.105, 0.145, 0.235)
	water.roughness = 0.16
	water.metallic_specular = 0.6
	Church._part(body, "Water", st, water)
	return root

# A turned body: its outline of [radius, height] points swept round the middle. Radii are shares of `r`.
static func _turned(st: SurfaceTool, outline: Array, r: float) -> void:
	for i in outline.size() - 1:
		var r0: float = outline[i][0] * r
		var r1: float = outline[i + 1][0] * r
		var h0: float = outline[i][1]
		var h1: float = outline[i + 1][1]
		var lean := Vector2(h1 - h0, r0 - r1).normalized()   # outward, up
		for k in SIDES:
			var a0 := TAU * float(k) / float(SIDES)
			var a1 := TAU * float(k + 1) / float(SIDES)
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var n0 := d0 * lean.x + Vector3.UP * lean.y
			var n1 := d1 * lean.x + Vector3.UP * lean.y
			var face := (n0 + n1).normalized()
			# the original's light: from the east, the west side and the south dim
			st.set_color(Color(STONE * lerpf(0.55, 1.0, clampf(0.5 + 0.5 * face.x + 0.35 * face.y - 0.15 * face.z, 0.0, 1.0)), 1.0))
			var u0 := a0 * maxf(r0, r1)
			var u1 := a1 * maxf(r0, r1)
			var p := [d0 * r0 + Vector3(0, h0, 0), d1 * r0 + Vector3(0, h0, 0), d1 * r1 + Vector3(0, h1, 0), d0 * r1 + Vector3(0, h1, 0)]
			if r0 > 0.0001:
				RemakeMeshKit._tri(st, p[0], p[1], p[2], n0, n1, n1, face, Vector2(u0, h0), Vector2(u1, h0), Vector2(u1, h1))
			if r1 > 0.0001:
				RemakeMeshKit._tri(st, p[0], p[2], p[3], n0, n1, n0, face, Vector2(u0, h0), Vector2(u1, h1), Vector2(u0, h1))
