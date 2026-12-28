extends RefCounted

# The way down to the Hive in Town (items 92, 140), after the original: a ring of worms' ends round a sore spot while it is
# closed; when it has burst, churned black earth with cracks, a throat of flesh, torn flaps folded out over its edge, slime
# hanging across it and thrown over the grass, and the worms torn off, bleeding. Places are relative to the trigger's cell
# (Town 80, 62), measured off the original's picture. The river and the plank bridge in the west stay free.

const Gen := preload("res://scripts/remake/procgen/entrance_generator.gd")
const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")

const WORM := Color(0.27, 0.215, 0.125)
const WORM_DARK := Color(0.115, 0.085, 0.06)
const FLESH := Color(0.33, 0.125, 0.125)
const FLESH_LIGHT := Color(0.56, 0.30, 0.285)
const FLESH_DARK := Color(0.115, 0.032, 0.038)
const SLIME := Color(0.36, 0.305, 0.13)
const SLIME_DARK := Color(0.19, 0.155, 0.07)
const EARTH := Color(0.105, 0.088, 0.08)
const CLOD := Color(0.215, 0.19, 0.17)
const STONE := Color(0.225, 0.22, 0.225)
const BLACK := Color(0.02, 0.014, 0.016)

const MIDDLE := Vector2(1.18, 0.34)
const REACH := 0.90            # the hole's own half width

const WORMS := [   # points x, height, z; thickness at the foot
	[[[0.16, 0.0, 0.84], [0.13, 0.22, 0.84], [0.20, 0.44, 0.74], [0.17, 0.60, 0.80]], 0.085],
	[[[0.40, 0.0, 1.62], [0.30, 0.17, 1.75], [0.45, 0.24, 1.90], [0.66, 0.15, 1.88], [0.70, 0.0, 1.80]], 0.095],
	[[[1.72, 0.0, 1.70], [1.62, 0.28, 1.72], [1.70, 0.56, 1.66], [1.62, 0.90, 1.70]], 0.08],
	[[[1.95, 0.0, 1.92], [1.86, 0.10, 1.80], [1.70, 0.05, 1.86]], 0.07],
	[[[2.60, 0.0, 2.62], [2.64, 0.30, 2.50], [2.86, 0.50, 2.30], [3.12, 0.46, 2.10], [3.28, 0.24, 1.98], [3.34, 0.0, 1.94]], 0.11],
	[[[3.60, 0.0, 0.62], [3.50, 0.34, 0.62], [3.56, 0.62, 0.52], [3.78, 0.74, 0.36], [3.98, 0.62, 0.26]], 0.09],
	[[[2.80, 0.0, -0.26], [2.90, 0.20, -0.34], [2.84, 0.46, -0.30], [2.74, 0.70, -0.30]], 0.065],
	[[[1.62, 0.0, -0.68], [1.64, 0.26, -0.70], [1.56, 0.52, -0.66], [1.60, 0.66, -0.76]], 0.09],
	[[[1.68, 0.18, -0.72], [1.86, 0.40, -0.86], [1.98, 0.70, -0.98]], 0.05],
	[[[0.90, 0.0, -0.10], [0.66, 0.16, -0.22], [0.46, 0.40, -0.36], [0.40, 0.72, -0.44], [0.50, 0.98, -0.52]], 0.095],
]
const STUMPS := [   # torn off: points, thickness, how much slime runs down
	[[[0.60, 0.0, -0.12], [0.56, 0.20, -0.16], [0.62, 0.42, -0.20]], 0.075, 3],
	[[[0.62, 0.0, 1.86], [0.55, 0.12, 1.92], [0.46, 0.25, 1.98]], 0.075, 2],
	[[[0.72, 0.0, 1.70], [0.80, 0.12, 1.66], [0.86, 0.22, 1.60]], 0.065, 1],
	[[[2.86, 0.0, -0.66], [2.86, 0.20, -0.62], [2.92, 0.36, -0.54]], 0.06, 2],
	[[[3.02, 0.0, -0.40], [3.02, 0.20, -0.42], [2.97, 0.34, -0.46]], 0.055, 2],
	[[[3.62, 0.0, 0.60], [3.56, 0.18, 0.62], [3.60, 0.36, 0.56]], 0.085, 2],
	[[[2.72, 0.0, 2.58], [2.72, 0.20, 2.46], [2.84, 0.38, 2.26], [2.98, 0.42, 2.10]], 0.13, 2],
	[[[3.46, 0.0, 2.04], [3.50, 0.18, 2.06], [3.44, 0.38, 2.08]], 0.075, 3],
	[[[1.86, 0.0, 1.96], [1.84, 0.14, 1.92], [1.90, 0.27, 1.86]], 0.05, 0],
]
const SKIRT := [Vector2(-0.35, 0.75), Vector2(0.05, 1.75), Vector2(0.75, 2.55), Vector2(1.55, 2.95), Vector2(2.55, 3.15), Vector2(3.35, 2.75),
	Vector2(3.30, 1.75), Vector2(3.55, 0.75), Vector2(3.30, -0.45), Vector2(2.35, -0.75), Vector2(1.55, -1.05), Vector2(0.65, -0.70), Vector2(0.10, -0.10)]
const CRACKS := [   # from the hole outwards: points, width at the hole
	[[Vector2(0.75, 1.05), Vector2(0.80, 1.45), Vector2(0.60, 1.75), Vector2(0.72, 2.10)], 0.22],
	[[Vector2(1.30, 1.15), Vector2(1.45, 1.55), Vector2(1.75, 1.75), Vector2(1.80, 2.25), Vector2(2.10, 2.50)], 0.26],
	[[Vector2(1.90, 0.85), Vector2(2.30, 1.15), Vector2(2.45, 1.60), Vector2(2.95, 1.75)], 0.22],
	[[Vector2(2.05, 0.20), Vector2(2.55, 0.15), Vector2(2.80, 0.40), Vector2(3.30, 0.30)], 0.17],
	[[Vector2(1.55, -0.45), Vector2(1.90, -0.75), Vector2(1.85, -0.95)], 0.15],
	[[Vector2(0.35, 0.60), Vector2(0.10, 0.85), Vector2(0.10, 1.25)], 0.15],
]


static func build(root: Node3D, open: bool, at: Vector3, seed: int) -> void:
	var rng := Gen._rng(seed, 47)
	if open:
		_burst(root, at, rng)
	else:
		_asleep(root, at, rng)


static func _asleep(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var st := Gen._new_st()
	for w in WORMS:
		_worm(st, _moved(w[0], at), w[1], float(w[0][-1][1]) < 0.1, rng)
	_thorns(st, at + Vector3(1.62, 0.0, 2.12), 9, 0.30, rng)
	Gen._part(root, "Worms", st, _skin(0.55))
	var mid := Vector2(at.x, at.z) + MIDDLE
	# the ground over the nest is sore: a dull red patch that has begun to crack
	_skirt(root, _ragged(mid, 0.30, 18, rng), 0.40, Color(0.155, 0.098, 0.083), rng)
	var cracks := Gen._new_st()
	for k in 6:
		var a := TAU * float(k) / 6.0 + rng.randf_range(-0.3, 0.3)
		var pts := [mid]
		for j in 3:
			a += rng.randf_range(-0.6, 0.6)
			pts.append(pts[-1] + Vector2(cos(a), sin(a)) * 0.15)
		_crack(cracks, pts, 0.035, Color(0.12, 0.045, 0.04), rng)
	Gen._part(root, "Cracks", cracks, Gen._carved({"rough": 1.0})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _burst(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var mid := Vector2(at.x, at.z) + MIDDLE
	var rim := _ragged(mid, REACH, 34, rng)
	# churned earth, wide in the front as in the original
	var skirt := PackedVector2Array()
	for p in SKIRT:
		skirt.append(Vector2(at.x, at.z) + (p as Vector2) * 0.86 + MIDDLE * 0.14)
	_skirt(root, skirt, 0.55, EARTH, rng)
	var cracks := Gen._new_st()
	for c in CRACKS:
		_crack(cracks, c[0].map(func(p: Vector2): return p + Vector2(at.x, at.z)), c[1], BLACK, rng)
	Gen._part(root, "Cracks", cracks, Gen._carved({"rough": 1.0})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var clods := Gen._new_st()
	_clods(clods, rim, mid, at, rng)
	Gen._part(root, "Clods", clods, Gen._carved({"rough": 0.95, "grain": 15.0, "spread": 0.8}))
	_throat(root, rim, mid, rng)

	var flesh := Gen._new_st()
	# the big lobe in the west: three flaps one over the other, with boils on it
	_flap(flesh, mid + Vector2(-0.30, 0.02), Vector2(-0.80, 0.42), 0.86, 0.46, 5, 0.23, rng)
	_flap(flesh, mid + Vector2(-0.42, 0.34), Vector2(-0.42, 0.72), 0.62, 0.34, 4, 0.20, rng)
	_flap(flesh, mid + Vector2(-0.52, -0.26), Vector2(-0.88, -0.18), 0.52, 0.30, 3, 0.26, rng)
	for k in 30:
		var t := rng.randf()
		var p := mid + Vector2(-0.52, 0.10) + Vector2(-0.62 * t, 0.42 * t) + Vector2(rng.randf_range(-0.20, 0.20), rng.randf_range(-0.24, 0.24))
		var r := rng.randf_range(0.035, 0.085)
		flesh.set_color(Color(FLESH.lerp(FLESH_LIGHT, rng.randf_range(0.0, 0.8)), 1.0))
		RemakeMeshKit.add_blob(flesh, Vector3(p.x, 0.17 + 0.10 * sin(t * PI) - r * 0.4, p.y), Vector3(r, r * 0.8, r * rng.randf_range(0.8, 1.5)), rng, 1 if r < 0.06 else 2, 0.3)
	# a hooked tongue in the east, and a small torn star in the front
	_flap(flesh, mid + Vector2(0.52, -0.52), Vector2(0.62, -0.60), 0.62, 0.22, 3, 0.34, rng)
	_flap(flesh, mid + Vector2(0.66, -0.30), Vector2(0.88, -0.28), 0.50, 0.17, 2, 0.24, rng)
	_flap(flesh, mid + Vector2(0.34, 0.56), Vector2(0.30, 0.82), 0.46, 0.20, 2, 0.16, rng)
	_flap(flesh, mid + Vector2(0.52, 0.46), Vector2(0.86, 0.34), 0.52, 0.17, 2, 0.13, rng)
	for c in [[Vector2(-0.95, -0.30), 2.6], [Vector2(-0.70, -0.42), 4.2], [Vector2(-1.02, 0.02), 3.4]]:   # curled ends
		_curl(flesh, Vector3(mid.x + c[0].x, 0.10, mid.y + c[0].y), c[1], rng)
	_scrap(flesh, Vector3(at.x + 0.97, 0.03, at.z - 1.30), rng)
	_scrap(flesh, Vector3(at.x + 1.40, 0.03, at.z + 1.42), rng)

	var worms := Gen._new_st()
	var slime := Gen._new_st()
	for s in STUMPS:
		var pts := _moved(s[0], at)
		_worm(worms, pts, s[1], false, rng, true)
		_torn_end(flesh, pts[-1], (pts[-1] as Vector3) - pts[-2], float(s[1]) * 0.85, rng)
		_runs(slime, pts, float(s[1]), int(s[2]), rng)
	_worm(worms, _moved([[1.20, 0.0, -1.05], [1.30, 0.13, -1.12], [1.48, 0.16, -1.22], [1.62, 0.0, -1.34]], at), 0.075, true, rng)
	_thorns(worms, at + Vector3(1.62, 0.0, 2.16), 13, 0.36, rng)
	_thorns(worms, at + Vector3(1.72, 0.0, -0.62), 10, 0.40, rng)
	Gen._part(root, "Worms", worms, _skin(0.5))
	Gen._part(root, "Flesh", flesh, Gen._carved({"rough": 0.36, "grain": 11.0, "spread": 0.85, "bump": 0.7}))
	_slime(slime, mid, at, rng)
	Gen._part(root, "Slime", slime, Gen._carved({"rough": 0.22, "spread": 0.25, "bump": 0.2}))
	Gen._heat_light(root, Vector3(mid.x, 0.55, mid.y), Color(0.95, 0.60, 0.42), 0.28, 1.8)


static func _skin(rough: float) -> ShaderMaterial:
	return Gen._carved({"rough": rough, "grain": 17.0, "spread": 0.8, "bump": 0.35})


static func _moved(pts: Array, at: Vector3) -> Array:
	return pts.map(func(p): return at + Vector3(p[0], p[1], p[2]))


# An outline that has been torn, not cut: long bays and short teeth.
static func _ragged(c: Vector2, r: float, n: int, rng: RandomNumberGenerator) -> PackedVector2Array:
	var out := PackedVector2Array()
	var f1 := rng.randf_range(0.0, TAU)
	var f2 := rng.randf_range(0.0, TAU)
	for k in n:
		var a := TAU * float(k) / float(n)
		var far := 1.0 + 0.11 * sin(a * 3.0 + f1) + 0.07 * sin(a * 7.0 + f2) + rng.randf_range(-0.06, 0.06)
		out.append(c + Vector2(cos(a), sin(a)) * r * far)
	return out


# Bare earth that runs out into the grass. The inside is one skin, so nothing of the lawn shows between the clods.
static func _skirt(root: Node3D, rim: PackedVector2Array, wide: float, c: Color, rng: RandomNumberGenerator) -> void:
	var st := Gen._new_st()
	Gen._flat(st, rim, 0.011, c)
	Gen._part(root, "Ground", st, Gen._carved({"rough": 1.0, "grain": 9.0, "spread": 0.9})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Gen._dirt_rim(root, rim, wide, c, rng)


# A gap in the ground: black, widest at its start, its edges not parallel.
static func _crack(st: SurfaceTool, pts: Array, wide: float, c: Color, rng: RandomNumberGenerator) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var steps := (pts.size() - 1) * 4
	for i in steps + 1:
		var f := float(i) / float(steps)
		var k := mini(int(f * (pts.size() - 1)), pts.size() - 2)
		var p: Vector2 = (pts[k] as Vector2).lerp(pts[k + 1], f * (pts.size() - 1) - k)
		var d: Vector2 = ((pts[k + 1] as Vector2) - pts[k]).normalized()
		var half := wide * 0.5 * pow(1.0 - f, 0.7)
		left.append(p + d.orthogonal() * half * rng.randf_range(0.6, 1.5))
		right.append(p - d.orthogonal() * half * rng.randf_range(0.6, 1.5))
	st.set_color(c)
	for i in steps:
		var q := [left[i], left[i + 1], right[i + 1], right[i]]
		RemakeMeshKit.add_polygon(st, PackedVector3Array(q.map(func(p: Vector2): return Vector3(p.x, 0.019, p.y))), Vector3.UP)


# Earth and stones thrown up: a wall of them round the hole, then fewer and smaller ones.
static func _clods(st: SurfaceTool, rim: PackedVector2Array, mid: Vector2, at: Vector3, rng: RandomNumberGenerator) -> void:
	for k in rim.size() * 3:
		var p := rim[k % rim.size()]
		var out := (p - mid).normalized()
		var r := rng.randf_range(0.055, 0.125)
		var q := p + out * rng.randf_range(0.01, 0.20)
		st.set_color(Color(EARTH.lerp(CLOD, rng.randf()) * rng.randf_range(0.55, 1.1), 1.0))
		RemakeMeshKit.add_blob(st, Vector3(q.x, r * 0.15, q.y), Vector3(r, r * rng.randf_range(0.55, 0.95), r), rng, 1, 0.5)
	var area := PackedVector2Array()
	for p in SKIRT:
		area.append(Vector2(at.x, at.z) + p)
	for k in 46:   # heaps and hollows, so that the ground is no floor
		var q := Vector2(at.x, at.z) + Vector2(rng.randf_range(-0.2, 3.5), rng.randf_range(-0.9, 3.0))
		if not Geometry2D.is_point_in_polygon(q, area) or q.distance_to(mid) < REACH * 1.22:
			continue
		var r := rng.randf_range(0.10, 0.24)
		st.set_color(Color((EARTH * rng.randf_range(0.35, 1.0)).lerp(CLOD, 0.45 * rng.randf()), 1.0))
		RemakeMeshKit.add_blob(st, Vector3(q.x, -r * 0.10, q.y), Vector3(r, r * rng.randf_range(0.30, 0.55), r * rng.randf_range(0.7, 1.4)), rng, 2, 0.6)
	var put := 0
	while put < 330:
		var q := Vector2(at.x, at.z) + Vector2(rng.randf_range(-0.4, 3.7), rng.randf_range(-1.1, 3.2))
		if not Geometry2D.is_point_in_polygon(q, area) or Geometry2D.is_point_in_polygon(q, rim):
			continue
		put += 1
		var near := clampf(1.6 - q.distance_to(mid) * 0.5, 0.35, 1.0)
		var r := rng.randf_range(0.018, 0.075) * near
		var c := STONE if rng.randf() < 0.16 else CLOD.lerp(EARTH, rng.randf())
		st.set_color(Color(c * rng.randf_range(0.6, 1.2), 1.0))
		RemakeMeshKit.add_blob(st, Vector3(q.x, r * 0.2, q.y), Vector3(r, r * rng.randf_range(0.5, 1.0), r * rng.randf_range(0.7, 1.3)), rng, 0 if r < 0.045 else 1, 0.5)


# The hole itself: folds of flesh going down into the black.
static func _throat(root: Node3D, rim: PackedVector2Array, mid: Vector2, rng: RandomNumberGenerator) -> void:
	var st := Gen._new_st()
	var n := rim.size()
	var depth := [0.0, -0.16, -0.30, -0.52, -0.80, -1.5]
	var width := [1.0, 0.90, 0.94, 0.72, 0.66, 0.5]
	var tones := [EARTH * 0.65, EARTH * 0.30, FLESH_DARK * 0.95, FLESH_DARK * 0.40, BLACK, BLACK]
	var fold := []
	for i in n:
		fold.append(rng.randf_range(0.75, 1.3))
	for d in depth.size() - 1:
		for i in n:
			var j := (i + 1) % n
			var a := mid + (rim[i] - mid) * float(width[d])
			var b := mid + (rim[j] - mid) * float(width[d])
			var a2 := mid + (rim[i] - mid) * float(width[d + 1])
			var b2 := mid + (rim[j] - mid) * float(width[d + 1])
			var inward := (mid - (a + b) * 0.5).normalized()
			var t0: Color = tones[d]
			var t1: Color = tones[d + 1]
			Gen._press(st, rim, [Vector3(a.x, depth[d], a.y), Vector3(b.x, depth[d], b.y), Vector3(b2.x, depth[d + 1], b2.y), Vector3(a2.x, depth[d + 1], a2.y)],
				Vector3(inward.x, 0.5, inward.y), t0, [t0 * fold[i], t0 * fold[j], t1 * fold[j], t1 * fold[i]])
	Gen._press(st, rim, [Vector3(mid.x - 2, -1.5, mid.y - 2), Vector3(mid.x + 2, -1.5, mid.y - 2), Vector3(mid.x + 2, -1.5, mid.y + 2), Vector3(mid.x - 2, -1.5, mid.y + 2)], Vector3.UP, BLACK)
	Gen._part(root, "Pit", st, Gen._carved({"rough": 0.5, "grain": 12.0, "bump": 0.3})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# A torn flap of flesh that comes out of the hole at `from`, rises over its edge and lies down outside: folds along it, its
# end split into fingers.
static func _flap(st: SurfaceTool, from: Vector2, way: Vector2, reach: float, half: float, folds: int, height: float, rng: RandomNumberGenerator) -> void:
	way = way.normalized()
	var side := way.orthogonal()
	var along := 15
	var across := folds * 7
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 2.6
	var ends := []
	for k in folds + 1:
		ends.append(rng.randf_range(0.72, 1.12))
	var bend := rng.randf_range(-0.22, 0.22)
	var pts: Array[Vector3] = []
	var tone: Array[Color] = []
	for i in along + 1:
		var t := float(i) / float(along)
		for j in across + 1:
			var s := float(j) / float(across) * 2.0 - 1.0
			var f := clampf((s * 0.5 + 0.5) * float(folds) + 0.42 * noise.get_noise_2d(t * 1.6 * reach / half * 0.5, s * 0.7), 0.0, float(folds) - 0.001)
			var ridge := absf(sin(f * PI))                       # 0 in a fold, 1 on its back
			var k := clampi(int(f), 0, folds - 1)
			var far := reach * lerpf(1.0, lerpf(float(ends[k]), float(ends[k + 1]), f - k) * (0.84 + 0.18 * ridge), smoothstep(0.45, 1.0, t))
			var wide := half * (0.62 + 0.55 * sin(minf(t * 1.15, 1.0) * PI * 0.62)) * (1.0 - 0.18 * t)
			var p := from + way * far * t + side * (s * wide + bend * t * t * reach)
			var n := noise.get_noise_2d(p.x * 3.0, p.y * 3.0)
			var arch := sin(PI * pow(t, 0.62)) * 0.86 + 0.14 * (1.0 - t)
			var y := 0.02 + height * arch * (1.0 - 0.55 * s * s) * (0.76 + 0.24 * ridge) + 0.13 * n * arch + 0.035 * ridge * smoothstep(0.0, 0.25, 1.0 - t)
			pts.append(Vector3(p.x, maxf(y, 0.014), p.y))
			var c := FLESH_DARK.lerp(FLESH, smoothstep(0.05, 0.8, ridge * 0.7 + n * 0.9 + 0.12)).lerp(FLESH_LIGHT, 0.75 * smoothstep(0.45, 1.05, ridge * (0.40 + 0.45 * arch) + n * 0.95))
			tone.append(c.lerp(FLESH_DARK, 0.65 * smoothstep(0.75, 1.0, t) * (1.0 - ridge)).lerp(BLACK, 0.55 * (1.0 - smoothstep(0.0, 0.18, t))))
	_sheet(st, pts, tone, across + 1)


# A grid of points as a smooth skin.
static func _sheet(st: SurfaceTool, pts: Array[Vector3], tone: Array[Color], row: int) -> void:
	var rows := pts.size() / row
	var nrm: Array[Vector3] = []
	for i in rows:
		for j in row:
			var u := pts[mini(i + 1, rows - 1) * row + j] - pts[maxi(i - 1, 0) * row + j]
			var v := pts[i * row + mini(j + 1, row - 1)] - pts[i * row + maxi(j - 1, 0)]
			var n := u.cross(v).normalized()
			nrm.append(n if n.y >= 0.0 else -n)
	for i in rows - 1:
		for j in row - 1:
			var a := i * row + j
			for tri in [[a, a + 1, a + row + 1], [a, a + row + 1, a + row]]:
				var turned: bool = (pts[tri[1]] - pts[tri[0]]).cross(pts[tri[2]] - pts[tri[0]]).y > 0.0
				for k in ([0, 2, 1] if turned else [0, 1, 2]):
					st.set_color(Color(tone[tri[k]], 1.0))
					st.set_normal(nrm[tri[k]])
					st.set_uv(Vector2(pts[tri[k]].x, pts[tri[k]].z))
					st.add_vertex(pts[tri[k]])


static func _smooth(pts: Array, steps: int) -> Array:
	var path := []
	for i in (pts.size() - 1) * steps + 1:
		var k := mini(i / steps, pts.size() - 2)
		path.append((pts[k] as Vector3).cubic_interpolate(pts[k + 1], pts[maxi(k - 1, 0)], pts[mini(k + 2, pts.size() - 1)], float(i - k * steps) / float(steps)))
	return path


# An earthworm's body: ringed, dark below, its end round or torn off.
static func _worm(st: SurfaceTool, pts: Array, thick: float, arch: bool, rng: RandomNumberGenerator, torn := false) -> void:
	var path := _smooth(pts, 9)
	var n := path.size()
	var body := WORM * rng.randf_range(0.95, 1.3)
	var from := 0
	while from < n - 1:   # in short pieces, so that the colour can change along it
		var to := mini(from + 3, n - 1)
		var part := []
		var radii := []
		for i in range(from, to + 1):
			var f := float(i) / float(n - 1)
			var thin := 1.0 if arch else lerpf(1.0, 0.72 if torn else 0.42, f)
			part.append(path[i])
			radii.append(thick * thin * (0.86 + 0.20 * absf(sin(float(i) * 1.45))))
		if to == n - 1 and not torn and not arch:
			part.append((path[-1] as Vector3) + ((path[-1] as Vector3) - path[-2]) * 0.5)
			radii.append(float(radii[-1]) * 0.3)
		var h := clampf((path[from] as Vector3).y * 3.2, 0.0, 1.0)
		Gen._limb(st, part, radii, WORM_DARK.lerp(body, 0.25 + 0.75 * h) * rng.randf_range(0.88, 1.12), 9)
		from = to


static func _thorns(st: SurfaceTool, at: Vector3, n: int, wide: float, rng: RandomNumberGenerator) -> void:
	for k in n:
		var a := rng.randf_range(0.0, TAU)
		var foot := at + Vector3(cos(a) * wide, 0.0, sin(a) * wide) * rng.randf_range(0.3, 1.0)
		var tip := rng.randf_range(0.18, 0.40)
		var lean := Vector3(cos(a + 0.8), 0.0, sin(a + 0.8)) * rng.randf_range(0.05, 0.16)
		Gen._limb(st, [foot, foot + lean + Vector3(0, tip * 0.45, 0), foot + lean * 1.9 + Vector3(0, tip * 0.85, 0), foot + lean * 1.4 + Vector3(0, tip, 0)], [0.040, 0.030, 0.018, 0.004], WORM_DARK.lerp(FLESH_DARK, rng.randf()) * rng.randf_range(0.8, 1.5), 6)


# Where a worm was torn off: a red mouth and strips of skin hanging from it.
static func _torn_end(st: SurfaceTool, tip: Vector3, way: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	way = way.normalized()
	var u := way.cross(Vector3(0.3, 0.1, 1.0)).normalized()
	var v := way.cross(u)
	st.set_color(Color(FLESH, 1.0))
	RemakeMeshKit.add_blob(st, tip + way * r * 0.25, Vector3(r, r * 0.8, r), rng, 1, 0.4)
	for k in 5:
		var a := TAU * float(k) / 5.0 + rng.randf_range(-0.4, 0.4)
		var out := u * cos(a) + v * sin(a)
		var long := r * rng.randf_range(0.5, 1.9)
		Gen._limb(st, [tip + out * r * 0.6, tip + out * r * 1.15 + way * long * 0.7, tip + out * r * 1.7 + way * long * 0.5 - Vector3(0, long * 0.5, 0)],
			[r * 0.40, r * 0.24, 0.005], FLESH_DARK.lerp(FLESH_LIGHT, rng.randf_range(0.2, 0.9)), 6)


static func _curl(st: SurfaceTool, foot: Vector3, a: float, rng: RandomNumberGenerator) -> void:
	var path := []
	var radii := []
	for k in 10:
		var t := float(k) / 9.0
		var turn := a + t * 3.6
		var r := 0.13 * (1.0 - 0.45 * t)
		path.append(foot + Vector3(cos(turn) * r, 0.05 + 0.20 * sin(t * PI * 0.75), sin(turn) * r))
		radii.append(lerpf(0.036, 0.008, t))
	Gen._limb(st, path, radii, FLESH * rng.randf_range(0.8, 1.2), 7)


static func _scrap(st: SurfaceTool, at: Vector3, rng: RandomNumberGenerator) -> void:
	for k in 4:
		var a := rng.randf_range(0.0, TAU)
		var d := Vector3(cos(a), 0.0, sin(a))
		Gen._limb(st, [at, at + d * 0.07 + Vector3(0, 0.02, 0), at + d * rng.randf_range(0.12, 0.20)], [0.034, 0.022, 0.004], FLESH * rng.randf_range(0.7, 1.2), 6)


# Slime that runs down a stump and stands round its foot.
static func _runs(st: SurfaceTool, pts: Array, thick: float, n: int, rng: RandomNumberGenerator) -> void:
	var top: Vector3 = pts[-1]
	var foot: Vector3 = pts[0]
	for k in n:
		var a := rng.randf_range(-0.5, 2.1)      # on the side the camera sees
		var out := Vector3(cos(a), 0.0, sin(a))
		var end := rng.randf_range(0.1, 0.65)
		var path := []
		var radii := []
		for j in 6:
			var t := float(j) / 5.0 * (1.0 - end)
			path.append(top.lerp(foot, t) + out * thick * lerpf(0.85, 1.05, t))
			radii.append(lerpf(0.015, 0.008, t) * rng.randf_range(0.7, 1.3))
		radii[-1] = 0.015
		Gen._limb(st, path, radii, SLIME * rng.randf_range(0.8, 1.15), 6)
	if n > 0:
		_puddle(st, foot + Vector3(0.06, 0.0, 0.08), thick * 1.25, rng)


static func _puddle(st: SurfaceTool, at: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	st.set_color(Color(SLIME.lerp(SLIME_DARK, rng.randf_range(0.35, 1.0)), 1.0))
	RemakeMeshKit.add_blob(st, Vector3(at.x, 0.016, at.z), Vector3(r, 0.022, r * rng.randf_range(0.5, 0.9)), rng, 1 if r < 0.08 else 2, 0.55)


static func _slime(st: SurfaceTool, mid: Vector2, at: Vector3, rng: RandomNumberGenerator) -> void:
	# across the hole, from the lobe in the west to the tongue in the east and the star in the front
	for s in [[Vector3(-0.60, 0.27, 0.26), Vector3(0.66, 0.42, -0.70), 0.33, 3], [Vector3(-0.36, 0.22, 0.52), Vector3(0.90, 0.34, -0.40), 0.27, 2],
			[Vector3(0.36, 0.16, 0.62), Vector3(0.84, 0.30, -0.28), 0.18, 1], [Vector3(-0.50, 0.24, -0.34), Vector3(0.50, 0.38, -0.78), 0.26, 2]]:
		var a: Vector3 = Vector3(mid.x, 0.0, mid.y) + s[0]
		var b: Vector3 = Vector3(mid.x, 0.0, mid.y) + s[1]
		var path := []
		var radii := []
		for j in 17:
			var t := float(j) / 16.0
			var p: Vector3 = a.lerp(b, t) - Vector3(0, float(s[2]) * 4.0 * t * (1.0 - t), 0)
			path.append(Vector3(p.x, maxf(p.y, 0.06), p.z) + Vector3(1, 0, 1) * 0.05 * sin(t * PI) * float(s[2]) * 4.0)
			radii.append(0.0065 + 0.024 * pow(absf(t * 2.0 - 1.0), 4.0) + rng.randf_range(0.0, 0.007))
		Gen._limb(st, path, radii, SLIME, 7)
		for end in [a, b]:   # it clings where it holds
			for k in 3:
				var way := Vector3(rng.randf_range(-1, 1), -0.75, rng.randf_range(-1, 1)).normalized()
				Gen._limb(st, [end, end + way * 0.05, end + way * rng.randf_range(0.08, 0.13)], [0.026, 0.013, 0.004], SLIME.lerp(SLIME_DARK, 0.5), 6)
		for k in int(s[3]):   # drops that hang from it
			var i := 4 + k * 4 + rng.randi_range(0, 2)
			var long := rng.randf_range(0.10, 0.20)
			var hang: Vector3 = path[i]
			Gen._limb(st, [hang, hang - Vector3(0, long * 0.6, 0), hang - Vector3(0, long, 0)], [0.012, 0.009, 0.022], SLIME * 1.1, 6)
	# thrown over the grass: the big puddle in the front, lines of drops, single ones; as in the original
	for k in 9:
		var a := rng.randf_range(0.0, TAU)
		_puddle(st, at + Vector3(2.62 + cos(a) * 0.17, 0, 2.72 + sin(a) * 0.20), rng.randf_range(0.05, 0.11), rng)
	for line in [[Vector2(1.50, 3.10), Vector2(1.78, 3.42), 7], [Vector2(0.35, 2.25), Vector2(-0.05, 2.62), 5], [Vector2(3.05, 3.00), Vector2(3.40, 2.95), 4],
			[Vector2(-0.10, 0.35), Vector2(-0.45, 0.15), 4], [Vector2(3.05, 1.35), Vector2(3.75, 1.05), 5], [Vector2(3.70, -0.75), Vector2(4.05, -0.60), 4], [Vector2(2.35, 0.75), Vector2(2.75, 0.10), 4]]:
		for k in int(line[2]):
			var p: Vector2 = (line[0] as Vector2).lerp(line[1], float(k) / float(int(line[2]) - 1)) + Vector2(rng.randf_range(-0.04, 0.04), rng.randf_range(-0.04, 0.04))
			_puddle(st, at + Vector3(p.x, 0, p.y), rng.randf_range(0.022, 0.060), rng)
	for k in 26:
		var a := rng.randf_range(0.0, TAU)
		var p := mid + Vector2(cos(a), sin(a)) * rng.randf_range(1.15, 2.5)
		if p.x > at.x + 0.1:                     # not on the water
			_puddle(st, Vector3(p.x, 0, p.y), rng.randf_range(0.014, 0.036), rng)
