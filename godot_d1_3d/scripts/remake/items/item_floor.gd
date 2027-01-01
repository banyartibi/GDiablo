extends RefCounted

# How an item lies on the floor of the Definitive look and how it falls there (plan item 93). The engine knows 43 kinds of
# floor pictures (items.cpp ItemCAnimTbl) and drops each with its own animation; here each kind says how the model lies,
# how big the original is at rest and how its fall runs. Sizes and heights are in the original's pixels (a cell is 64x32).

const Proj = preload("res://scripts/remake/remake_projection.gd")
const BOOK_TURN: Dictionary = preload("res://scripts/remake/items/models/small.gd").BOOK_TURN

enum { LONG, FACE, LEAN, STAND }   # laid along a line | on its back | a ring, leaning | upright

const SIZE := 1.12             # a little over the original: a 1996 pixel carried its own outline
const FPS := 20.0              # the engine's ticks
const RIGHT := Vector3(0.70710678, 0.0, -0.70710678)   # of the screen
const NEAR := Vector3(0.70710678, 0.0, 0.70710678)     # towards the viewer, on the ground

## _iCurs -> kind
const KIND_OF := [
	20, 16, 16, 16, 4, 4, 4, 12, 12, 12, 12, 12, 12, 12, 12, 21, 21, 25, 12, 28,
	28, 28, 38, 38, 38, 32, 38, 38, 38, 24, 24, 26, 2, 25, 22, 23, 24, 21, 27, 27,
	29, 0, 0, 0, 12, 12, 12, 12, 12, 0, 8, 8, 0, 8, 8, 8, 8, 8, 8, 6,
	8, 8, 8, 6, 8, 8, 6, 8, 8, 6, 6, 6, 8, 8, 8, 5, 9, 13, 13, 13,
	5, 5, 5, 15, 5, 5, 18, 18, 18, 30, 5, 5, 14, 5, 14, 13, 16, 18, 5, 5,
	7, 1, 3, 17, 1, 15, 10, 14, 3, 11, 8, 0, 1, 7, 0, 7, 15, 7, 3, 3,
	3, 6, 6, 11, 11, 11, 31, 14, 14, 14, 6, 6, 7, 3, 8, 14, 0, 14, 14, 0,
	33, 1, 1, 1, 1, 1, 7, 7, 7, 14, 14, 17, 17, 17, 0, 34, 1, 0, 3, 17,
	8, 8, 6, 1, 3, 3, 11, 3, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12,
	12, 12, 12, 12, 12, 12, 12, 35, 39, 36, 36, 36, 37, 38, 38, 38, 38, 38, 41, 42,
	8, 8, 8, 17, 0, 6, 8, 11, 11, 3, 3, 1, 6, 6, 6, 1, 8, 6, 11, 3,
	6, 8, 1, 6, 6, 17, 40, 0, 0, 18, 16,
]

## kind -> [pose, width, height, frames of the fall, height at its start, speed at its start(, screen direction of the
## picture's top)]
const KINDS := [
	[FACE, 50, 24, 15, 22, 250], [LONG, 33, 12, 13, 66, 370, Vector2(-32, 6)], [STAND, 13, 14, 16, 6, 416],
	[LONG, 32, 11, 13, 62, 300, Vector2(32, -2)], [STAND, 48, 30, 10, 48, 300], [STAND, 13, 15, 13, 66, 240],
	[LONG, 35, 16, 13, 66, 300, Vector2(33, -9)], [FACE, 18, 15, 13, 62, 240], [LONG, 27, 10, 13, 65, 420, Vector2(-26, 8)],
	[STAND, 19, 18, 20, 0, 0], [LONG, 22, 9, 13, 62, 300, Vector2(22, 3)], [LONG, 52, 8, 13, 69, 220, Vector2(51, -7)],
	[LEAN, 9, 9, 13, 62, 60], [STAND, 20, 12, 13, 62, 240], [FACE, 25, 20, 13, 40, 240],
	[FACE, 25, 15, 13, 62, 240], [LONG, 22, 9, 13, 62, 220, Vector2(21, -6)], [FACE, 33, 26, 13, 40, 240],
	[FACE, 18, 13, 13, 60, 200], [FACE, 28, 14, 1, 0, 0], [STAND, 13, 14, 16, 6, 416],
	[STAND, 13, 14, 16, 6, 416], [STAND, 13, 14, 16, 6, 416], [STAND, 13, 14, 16, 6, 416],
	[STAND, 13, 14, 16, 6, 416], [STAND, 13, 14, 16, 6, 416], [STAND, 13, 14, 16, 6, 416],
	[STAND, 13, 14, 16, 6, 416], [LEAN, 9, 11, 13, 56, 200], [LEAN, 13, 11, 12, 56, 200],
	[STAND, 13, 14, 12, 56, 160], [FACE, 52, 24, 13, 40, 200], [STAND, 12, 12, 13, 47, 200],
	[STAND, 48, 21, 13, 30, 160], [LONG, 65, 19, 8, 50, 200, Vector2(63, -15)], [STAND, 16, 24, 10, 25, 160],
	[FACE, 22, 17, 16, 20, 300], [FACE, 29, 14, 16, 20, 300], [STAND, 14, 13, 10, 25, 200],
	[LEAN, 21, 15, 10, 25, 200], [FACE, 36, 28, 15, 44, 160], [STAND, 34, 30, 15, 44, 160],
	[STAND, 32, 20, 15, 44, 160],
]
const LAND_EARLY := [4, 35, 38, 39]   # these lie still after 0.6 of their frames


static func kind(icurs: int) -> int:
	return KIND_OF[icurs] if icurs >= 0 and icurs < KIND_OF.size() else 0


static func last_frame(icurs: int) -> int:
	return int(KINDS[kind(icurs)][3]) - 1


## Where the model's body stands over the middle of its cell: turned, scaled, its lowest point on the floor.
static func pose(icurs: int, points: PackedVector3Array) -> Transform3D:
	var row: Array = KINDS[kind(icurs)]
	var flat := Basis(RIGHT, -NEAR, Vector3.UP)   # the picture on the ground, its top away from the viewer
	var b := flat
	match int(row[0]):
		LONG:
			var d: Vector2 = row[6]
			var way := Vector2(d.x / Proj.PX_PER_UNIT, -d.y / (Proj.PX_PER_UNIT * 0.5))   # sin 30 deg: depth is seen halved
			b = flat * Basis(Vector3.BACK, way.angle() - long_axis(points).angle())
		FACE:
			if BOOK_TURN.has(icurs):
				b = flat * Basis.from_euler((BOOK_TURN[icurs] as Vector3) * (PI / 180.0)).inverse()
				b = Basis(Vector3.UP, -0.35) * b
			else:
				b = Basis(RIGHT, 0.22) * Basis(Vector3.UP, 0.18) * flat
		LEAN:
			b = Basis(RIGHT, 0.75) * flat
		STAND:
			b = Basis(Vector3.UP, -0.30) * Basis(RIGHT, Vector3.UP, NEAR)
	var seen := Rect2()
	for i in points.size():
		var p := Proj.world_to_screen_px(b * points[i])
		seen = Rect2(p, Vector2.ZERO) if i == 0 else seen.expand(p)
	b = b.scaled(Vector3.ONE * (Vector2(row[1], row[2]).length() * SIZE / maxf(seen.size.length(), 1.0)))
	var low := Vector3(INF, INF, INF)
	var high := -low
	for v in points:
		var p := b * v
		low = low.min(p)
		high = high.max(p)
	return Transform3D(b, -Vector3((low.x + high.x) * 0.5, low.y, (low.z + high.z) * 0.5))


## The direction a long picture runs in, upwards: a sword's from pommel to tip, a bow's along its string.
static func long_axis(points: PackedVector3Array) -> Vector2:
	var mid := Vector2.ZERO
	for p in points:
		mid += Vector2(p.x, p.y) / float(points.size())
	var xx := 0.0
	var yy := 0.0
	var xy := 0.0
	for p in points:
		var d := Vector2(p.x, p.y) - mid
		xx += d.x * d.x
		yy += d.y * d.y
		xy += d.x * d.y
	var a := Vector2.from_angle(0.5 * atan2(2.0 * xy, xx - yy))
	return a if a.y >= 0.0 else -a


## Height over the floor in cells at `t` of the fall (0 .. 1): up out of the monster and down again.
static func height(icurs: int, t: float) -> float:
	var row: Array = KINDS[kind(icurs)]
	if kind(icurs) in LAND_EARLY:
		t = minf(t / 0.6, 1.0)
	var u := 1.0 - t
	var px := float(row[4]) * u * u * (1.0 + 2.0 * t) + float(row[5]) * t * u * u + 250.0 * t * t * u
	return px / Proj.HEIGHT_PX_PER_UNIT


## How far the body is still turned from its rest at `t`.
static func tumble(icurs: int, t: float) -> Basis:
	if t >= 1.0:
		return Basis.IDENTITY
	if int(KINDS[kind(icurs)][0]) == LONG:
		return Basis((NEAR * 0.866 + Vector3.UP * 0.5).normalized(), (1.0 - t) * TAU * 1.5)
	return Basis(RIGHT, (1.0 - t) * TAU)
