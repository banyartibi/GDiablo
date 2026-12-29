extends MeshInstance3D

# The head of a flail in a hero's hand (plan item 152): its chain and its spiked ball. The bag's model shows them in a loop, as the
# original's picture does; in the hand they hang off the shaft's end and follow the blow by their own weight. RemakeCharacter makes
# one beside the shaft and calls follow() once a frame. Only a picture: what a blow hits is the engine's.

const Flail = preload("res://scripts/remake/figures/flail.gd")
const Kit := preload("res://scripts/remake/items/item_kit.gd")

const ICURS := 131
const SCALE := 0.27          # a bag cell in the world, as of the other clubs (hero_items.gd)
# From the right hand along the shaft: how far its lower end and its upper one are away.
const ONE_HAND := Vector2(-0.10, 0.30)
const BOTH_HANDS := Vector2(-0.55, 0.21)   # the Warlock's
const CHAIN := {false: 0.35, true: 0.55}   # with one hand, with both (the owner: "a longer chain")
const BALL := 0.085          # its radius without the spikes
const BODY := 0.30           # the ball stays this far from the middle of him who swings it
const FALL := 13.0           # what pulls it down, per second
const DRAG := 1.6            # and what slows it

static var _shafts := {}
static var _heads := {}

var _at := Vector3.INF       # the ball's middle in the world, now and a moment ago
var _was := Vector3.ZERO
var chain := 0.0


func _init(both := false) -> void:
	name = "FlailHead"
	chain = CHAIN[both]
	mesh = head_mesh(both)
	top_level = true


## The shaft in the frame of the grip bone (its -Z is along what the hand holds).
static func shaft_mesh(both: bool) -> ArrayMesh:
	if not _shafts.has(both):
		var ends := (BOTH_HANDS if both else ONE_HAND) * Kit.CELL / SCALE
		var k := Kit.new(1, 1)
		var y := func(up: float) -> float: return 14.0 - up
		k.haft(14, y.call(ends.x), 14, y.call(ends.y - 7.0), 2.0 if both else 2.5, ["maroon/leather", "brown/leather"], 16 if both else 8, 0.10)
		k.ink("brass")
		k.ball(14, y.call(ends.x), 2.9)
		k.loft([[14, y.call(ends.y - 8.0), 2.9, 2.9], [14, y.call(ends.y - 5.0), 3.6, 3.6], [14, y.call(ends.y), 2.0, 2.0]], {"level": true})
		if both:   # where the hands are
			for h: float in [0.0, -0.40]:
				for side: float in [-6.0, 6.0]:
					var at: float = y.call(h * Kit.CELL / SCALE + side)
					k.loft([[14, at - 0.9, 2.7, 2.7], [14, at + 0.9, 2.7, 2.7]], {"level": true})
		_shafts[both] = _turned(k.commit(), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * SCALE), Vector3.ZERO))
	return _shafts[both]


## The chain hangs from the origin along -Y, the ball at its end.
static func head_mesh(both: bool) -> ArrayMesh:
	if not _heads.has(both):
		var k := Kit.new(1, 1)
		var long: float = CHAIN[both] * Kit.CELL / SCALE
		var r := BALL * Kit.CELL / SCALE
		var links := roundi(CHAIN[both] * 26.0)
		k.ink("steel")
		for i in links:
			k.turn(14, 14.0, Vector3(0, 90.0 * (i % 2), 0))
			k.torus(14, 14.0 + (long - r) * (i + 0.5) / links, 1.35, 0.55, 0.55, 2.3, {"seg": 8})
			k.pop()
		var mid := 14.0 + long
		k.ink("black")
		k.ball(14, mid, r)
		k.ink("dark")
		for ring: Array in [[0.0, 6], [52.0, 4], [-52.0, 4]]:
			for i in int(ring[1]):
				k.turn(14, mid, Vector3(0, 360.0 * i / ring[1], 0))
				var way := Vector2.from_angle(deg_to_rad(ring[0]))
				k.spike(14 + way.x * r * 0.86, mid + way.y * r * 0.86, 14 + way.x * r * 1.6, mid + way.y * r * 1.6, 1.9)
				k.pop()
		_heads[both] = _turned(k.commit(), Transform3D(Basis.from_scale(Vector3.ONE * SCALE), Vector3.ZERO))
	return _heads[both]


static func _turned(m: ArrayMesh, by: Transform3D) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.append_from(m, 0, by)
	return st.commit()


static func tip(both: bool) -> Vector3:
	return Vector3(0, 0, -(BOTH_HANDS if both else ONE_HAND).y)


## `from`: the shaft's end in the world; `him`: where he stands.
func follow(delta: float, from: Vector3, him: Vector3) -> void:
	if _at.distance_to(from) > 1.5:   # the first time, and after a jump to another place
		_at = from + Vector3.DOWN * chain
		_was = _at
	delta = minf(delta, 0.05)
	var steps := maxi(1, ceili(delta / 0.012))
	var dt := delta / steps
	for i in steps:
		var next := _at + (_at - _was) * maxf(0.0, 1.0 - DRAG * dt) + Vector3.DOWN * FALL * dt * dt
		_was = _at
		_at = _held(next, from, him)
	var down := (_at - from).normalized()
	var side := Vector3.RIGHT if absf(down.x) < 0.9 else Vector3.BACK
	var x := (side - down * side.dot(down)).normalized()
	global_transform = Transform3D(Basis(x, -down, x.cross(-down)), from)


## On the end of the chain, over the floor and outside of his body.
func _held(p: Vector3, from: Vector3, him: Vector3) -> Vector3:
	var out := Vector2(p.x - him.x, p.z - him.z)
	if p.y < him.y + 1.5 and out.length() < BODY:
		out = (out if out.length() > 0.001 else Vector2(from.x - him.x, from.z - him.z)).normalized() * BODY
		p = Vector3(him.x + out.x, p.y, him.z + out.y)
	p.y = maxf(p.y, him.y + BALL * 1.3)
	var way := p - from
	return from + (way.normalized() if way.length() > 0.001 else Vector3.DOWN) * chain


## How far off and how high it can be, for the still picture's edge.
func reach(him: Vector3) -> Vector2:
	var p := _at if _at.is_finite() else him
	return Vector2(Vector2(p.x - him.x, p.z - him.z).length() + BALL * 1.7, p.y - him.y + BALL * 1.7)
