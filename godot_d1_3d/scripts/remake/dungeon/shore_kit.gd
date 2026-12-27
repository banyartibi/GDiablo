class_name RemakeShoreKit
extends RefCounted
# Pools of lava, water and acid (plan item 95, owner 2026-12-23: "ne ezekkel a fura kövekkel kirakott szegélyek, hanem rendes
# folyadék, és valósághű szélek"). As in the original, the ground itself runs into the liquid's cell and breaks off there in a
# ragged edge; the liquid lies a little lower. No boulders.
#
# A pool's outline is the zero line of field(): how far a point is from the solid cells around it, less the bank's width there,
# which noise makes. Both depend on the place in the world only, so the line runs on over every cell border. The bank never
# leaves the liquid's own cell: the cells the hero walks on stay as they are (Rule #8). One exception (plan item 96): where a
# stream turns, two of its cells touch by a corner only, and as on the original's pieces the liquid runs over the corners of the
# two ground cells beside it; their middle and far sides stay dry.

const LIQUID_Y := -0.13          # the liquid's surface
const N := 9                     # squares per cell side
const WALL_FOOT := -0.30         # the broken edge goes on below the surface
const BANK_MIN := 0.05
const BANK_MAX := 0.40
# The 8 neighbours, the bits of `shore`: set where the neighbour is not this liquid.
const DIRS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
const GROUND := 1 << 8           # `shore` of a ground cell beside such a corner
const JOINT := 1 << 9            # and the corners (DIRS[4..7]) over which the liquid runs on: JOINT << 0..3
const JOINT_SOFT := 0.12         # how round the two shapes meet
const JOINT_WIDE := 0.14         # the way over the corner is this much wider than the noise would have it
const DEEP := 0.5                # the field at which the shaders count the liquid as open
const SCORCH := 0.30             # how far from the edge the ground is burnt or wet

static var _wide: FastNoiseLite
static var _teeth: FastNoiseLite

static func _static_init() -> void:
	_wide = FastNoiseLite.new()
	_wide.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_wide.seed = 95
	_wide.frequency = 0.55
	_wide.fractal_octaves = 2
	_teeth = FastNoiseLite.new()
	_teeth.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_teeth.seed = 1996
	_teeth.frequency = 2.1
	_teeth.fractal_octaves = 2

# How far a point of the cell (0..1 each way) is from the solid cells: 0 at them, 1 a whole cell away or more. Corners come out
# round, and only cells nearer than 1 count, so both cells of a border agree on it.
static func inland(p: Vector2, shore: int) -> float:
	var e := 0.0 if shore & GROUND else _from_solid(p, shore)
	if shore < JOINT:
		return e
	for k in 4:
		if (shore & (JOINT << k)) == 0:
			continue
		# a stream as wide as its cells, from the middle of the one liquid cell to the middle of the other
		var d := Vector2(DIRS[4 + k])
		var mid := Vector2(0.5, 0.5)
		var a := mid + Vector2(d.x, 0.0) if shore & GROUND else mid
		var b := mid + (Vector2(0.0, d.y) if shore & GROUND else d)
		var on := 0.5 - p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) + JOINT_WIDE * maxf(1.0 - 2.0 * p.distance_to(mid + d * 0.5), 0.0)
		var h := maxf(JOINT_SOFT - absf(e - on), 0.0) / JOINT_SOFT
		e = maxf(e, on) + h * h * JOINT_SOFT * 0.25
	return e

static func _from_solid(p: Vector2, shore: int) -> float:
	var s := 0.0
	for k in 8:
		if (shore & (1 << k)) == 0:
			continue
		var d := DIRS[k]
		var dx := maxf(maxf(float(d.x) - p.x, p.x - float(d.x) - 1.0), 0.0)
		var dy := maxf(maxf(float(d.y) - p.y, p.y - float(d.y) - 1.0), 0.0)
		if dx >= 1.0 or dy >= 1.0:
			continue
		var near := 1.0 - sqrt(dx * dx + dy * dy)
		if near > 0.0:
			var n2 := near * near
			s += n2 * n2 * n2
	return 1.0 - minf(pow(s, 1.0 / 6.0), 1.0) if s > 0.0 else 1.0

# The bank's width at a place in the world.
static func width_at(w: Vector2) -> float:
	return clampf(0.20 + 0.30 * _wide.get_noise_2dv(w) + 0.17 * _teeth.get_noise_2dv(w), BANK_MIN, BANK_MAX)

# Below 0 on the bank, above 0 over the liquid.
static func field(cell: Vector2i, p: Vector2, shore: int) -> float:
	return inland(p, shore) - width_at(Vector2(cell) + p)

# {"liquid": [vertices, normals, uvs], "bank", "ground": the same or empty arrays}, in the cell's own space (x, z from 0 to 1).
# "ground" is the part of a GROUND cell that the edge does not touch: it takes the level's own floor material.
# uv.x of the liquid: 0 at the edge, 1 out on the open pool. uv.x of the bank: 1 at the edge, 0 where the plain floor begins.
# lift: the ground's height on an even grid over the cell, row by row, where rock stands beside it; empty: flat ground.
static func build(cell: Vector2i, shore: int, lift := PackedFloat32Array()) -> Dictionary:
	if shore == 0:
		return {"liquid": open_liquid(), "bank": [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()], "ground": [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]}
	var m := N + 3                 # one sample more on every side, for the slopes
	var f := PackedFloat32Array()
	var land := PackedFloat32Array()
	f.resize(m * m)
	land.resize(m * m)
	for j in m:
		for i in m:
			var p := Vector2(i - 1, j - 1) / float(N)
			var e := inland(p, shore)
			land[j * m + i] = e
			f[j * m + i] = e - (width_at(Vector2(cell) + p) if e < BANK_MAX + DEEP else BANK_MIN)
	var lv := PackedVector3Array()
	var ln := PackedVector3Array()
	var lu := PackedVector2Array()
	var bv := PackedVector3Array()
	var bn := PackedVector3Array()
	var bu := PackedVector2Array()
	var gv := PackedVector3Array()
	var gn := PackedVector3Array()
	var gu := PackedVector2Array()
	for j in N:
		for i in N:
			var at := (j + 1) * m + i + 1
			var ids: Array[int] = [at, at + 1, at + m + 1, at + m]
			var ps: Array[Vector2] = [Vector2(i, j) / float(N), Vector2(i + 1, j) / float(N), Vector2(i + 1, j + 1) / float(N), Vector2(i, j + 1) / float(N)]
			if maxf(maxf(f[ids[0]], f[ids[1]]), maxf(f[ids[2]], f[ids[3]])) > 0.0:
				for k: int in [0, 1, 2, 0, 2, 3]:
					lv.append(Vector3(ps[k].x, LIQUID_Y, ps[k].y))
					ln.append(Vector3.UP)
					lu.append(Vector2(clampf(f[ids[k]] / DEEP, 0.0, 1.0), 0.0))
			# the part of the square that is ground: its corners below 0 and the points where its sides cross 0
			var poly: Array[Vector2] = []
			var tone: Array[float] = []
			var cut: Array[int] = []      # places in poly: the ground ends here (+), begins again here (-)
			for k in 4:
				var a := ids[k]
				var b := ids[(k + 1) % 4]
				if f[a] < 0.0:
					poly.append(ps[k])
					tone.append(clampf(1.0 + f[a] / SCORCH, 0.0, 1.0) * smoothstep(0.0, 0.14, land[a]))
				if (f[a] < 0.0) != (f[b] < 0.0):
					cut.append(poly.size() + 1 if f[a] < 0.0 else -poly.size() - 1)
					var u := f[a] / (f[a] - f[b])
					poly.append(ps[k].lerp(ps[(k + 1) % 4], u))
					tone.append(smoothstep(0.0, 0.14, lerpf(land[a], land[b], u)))
			if shore & GROUND and cut.is_empty() and poly.size() == 4 and tone.max() <= 0.0:
				for k: int in [0, 1, 2, 0, 2, 3]:
					gv.append(Vector3(poly[k].x, 0.0, poly[k].y))
					gn.append(Vector3.UP)
					gu.append(Vector2.ZERO)
				continue
			for k in range(1, poly.size() - 1):
				for q: int in [0, k, k + 1]:
					bv.append(Vector3(poly[q].x, 0.0, poly[q].y))
					bn.append(Vector3.UP)
					bu.append(Vector2(tone[q], 0.0))
			for c in cut.size():
				if cut[c] > 0:
					var a := poly[cut[c] - 1]
					var b := poly[absi(cut[(c + 1) % cut.size()]) - 1]
					_edge(bv, bn, bu, a, b, _slope(f, m, a), _slope(f, m, b))
	if not lift.is_empty():
		_raise(bv, bn, bu, lift)
		_raise(gv, gn, gu, lift)
	return {"liquid": [lv, ln, lu], "bank": [bv, bn, bu], "ground": [gv, gn, gu]}

# The bank on ground that rises to a rock's foot. Between the grid's points the height runs straight, as the rock's own edge does;
# towards the liquid (uv.x 1) the ground falls again.
static func _raise(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, lift: PackedFloat32Array) -> void:
	var w := roundi(sqrt(float(lift.size())))
	for q in v.size():
		if v[q].y <= WALL_FOOT + 0.001:
			continue
		var g := Vector2(clampf(v[q].x, 0.0, 1.0), clampf(v[q].z, 0.0, 1.0)) * float(w - 1)
		var i := mini(int(g.x), w - 2)
		var j := mini(int(g.y), w - 2)
		var u := g.x - float(i)
		var t := g.y - float(j)
		var a := lift[j * w + i]
		var b := lift[j * w + i + 1]
		var c := lift[(j + 1) * w + i]
		var d := lift[(j + 1) * w + i + 1]
		v[q].y += lerpf(lerpf(a, b, u), lerpf(c, d, u), t) * (1.0 - 0.85 * uv[q].x)
		if n[q].y > 0.99:
			n[q] = Vector3(-lerpf(b - a, d - c, t) * float(w - 1), 1.0, -lerpf(c - a, d - b, u) * float(w - 1)).normalized()

# The way down to the liquid at a point of the cell.
static func _slope(f: PackedFloat32Array, m: int, p: Vector2) -> Vector2:
	var g := p * float(N) + Vector2.ONE
	var i := clampi(int(g.x), 1, m - 3)
	var j := clampi(int(g.y), 1, m - 3)
	var u := g.x - float(i)
	var v := g.y - float(j)
	var out := Vector2.ZERO
	for c: Vector3 in [Vector3(i, j, (1.0 - u) * (1.0 - v)), Vector3(i + 1, j, u * (1.0 - v)), Vector3(i, j + 1, (1.0 - u) * v), Vector3(i + 1, j + 1, u * v)]:
		var k := int(c.y) * m + int(c.x)
		out += Vector2(f[k + 1] - f[k - 1], f[k + m] - f[k - m]) * c.z
	return out.normalized()

# The broken edge: a small worn lip, then steeply down under the surface.
static func _edge(v: PackedVector3Array, n: PackedVector3Array, u: PackedVector2Array, a: Vector2, b: Vector2, ga: Vector2, gb: Vector2) -> void:
	var rows := [[0.0, 0.0, 0.75], [0.022, -0.035, 0.35], [0.055, WALL_FOOT, 0.10]]
	for r in 2:
		var t: Array = rows[r]
		var l: Array = rows[r + 1]
		var ps: Array[Vector3] = [_on(a, ga, t), _on(b, gb, t), _on(b, gb, l), _on(a, ga, l)]
		var ns: Array[Vector3] = [_out(ga, t), _out(gb, t), _out(gb, l), _out(ga, l)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			v.append(ps[k])
			n.append(ns[k])
			u.append(Vector2(1.0, 0.0))

static func _on(p: Vector2, g: Vector2, row: Array) -> Vector3:
	return Vector3(p.x + g.x * float(row[0]), float(row[1]), p.y + g.y * float(row[0]))

static func _out(g: Vector2, row: Array) -> Vector3:
	return Vector3(g.x, 0.0, g.y).lerp(Vector3.UP, float(row[2])).normalized()

static var _open: Array = []

# The open pool's cell: one square.
static func open_liquid() -> Array:
	if _open.is_empty():
		var v := PackedVector3Array([Vector3(0, LIQUID_Y, 0), Vector3(1, LIQUID_Y, 0), Vector3(1, LIQUID_Y, 1), Vector3(0, LIQUID_Y, 0), Vector3(1, LIQUID_Y, 1), Vector3(0, LIQUID_Y, 1)])
		var n := PackedVector3Array()
		var u := PackedVector2Array()
		for i in 6:
			n.append(Vector3.UP)
			u.append(Vector2(1, 0))
		_open = [v, n, u]
	return _open
