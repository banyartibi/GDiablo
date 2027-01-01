class_name DefinitiveHeroItems
extends RefCounted

# How the worn items sit on a hero: the item models of plan item 93 (item_models.gd, by the engine's _iCurs) in the
# hand, on the arm and on the head. A weapon is given by two points of its bag picture (in bag cells from its upper left
# corner): where the fist holds it and where it points. The figures' grip bones hold a weapon along their -Z.

const Models = preload("res://scripts/remake/items/item_models.gd")

const EDGE_LEFT := 1.0       # the side of the picture (seen with the tip up) that leads the swing
const EDGE_RIGHT := -1.0

# icurs -> [grip x, grip y, tip x, tip y(, edge)]
const BLADES := {
	50: [0.5, 1.43, 0.5, 0.22], 51: [0.49, 1.35, 0.49, 0.12], 53: [0.42, 1.58, 0.56, 0.05], 54: [0.5, 1.5, 0.5, 0.1],
	56: [0.5, 2.5, 0.5, 0.02], 57: [0.49, 2.6, 0.49, 0.05], 58: [0.5, 2.6, 0.5, 0.1], 60: [0.48, 2.5, 0.48, 0.1],
	61: [0.48, 2.55, 0.48, 0.1], 62: [0.24, 2.58, 0.42, 0.05, EDGE_RIGHT], 64: [0.48, 2.17, 0.48, 0.65], 65: [0.48, 2.65, 0.48, 0.02],
	67: [0.5, 2.45, 0.55, 0.05], 68: [0.47, 2.4, 0.47, 0.15], 70: [0.52, 2.05, 0.5, 0.25], 72: [0.28, 2.5, 0.55, 0.1, EDGE_RIGHT],
	110: [1.47, 2.45, 0.05, 0.02], 134: [1.45, 2.65, 0.52, 0.1], 160: [1.4, 2.45, 0.45, 0.2], 161: [1.37, 2.6, 0.42, 0.08],
	200: [0.48, 2.65, 0.48, 0.08], 206: [1.48, 2.4, 0.3, 0.1],
	59: [0.5, 2.35, 0.5, 0.15], 63: [0.5, 2.35, 0.5, 0.5], 66: [0.5, 2.32, 0.5, 0.2], 106: [0.68, 2.4, 0.72, 0.3, EDGE_RIGHT],
	131: [0.38, 2.3, 0.38, 0.8], 162: [1.6, 2.6, 0.1, 0.1],
}
# icurs -> [lower end x, y, upper end x, y(, edge)]: what two hands hold; the right hand's place along it is given below
const POLES := {
	101: [0.95, 2.75, 0.95, 0.4], 104: [0.87, 2.8, 0.87, 0.2, EDGE_RIGHT], 112: [1.12, 2.35, 0.98, 0.1], 141: [1.0, 2.8, 1.0, 0.1],
	142: [0.9, 2.9, 0.9, 0.1], 143: [1.07, 2.7, 1.07, 0.2], 144: [0.76, 2.8, 0.76, 0.1, EDGE_RIGHT], 163: [0.93, 2.85, 0.93, 0.5],
	121: [1.02, 2.5, 1.02, 0.3], 122: [0.98, 2.8, 0.98, 0.3], 205: [0.95, 2.8, 0.95, 0.1],
	109: [1.6, 2.85, 0.45, 0.1], 123: [1.75, 2.85, 0.45, 0.15], 124: [1.8, 2.9, 0.41, 0.03], 155: [0.3, 2.9, 1.45, 0.3], 166: [1.75, 2.9, 0.2, 0.1],
}
# How much of its breadth a weapon keeps in the hands: the bag pictures are stout, with shafts no fist closes round and heads
# half as broad as a man is tall.
const SLIM := {
	101: 0.64, 104: 0.78, 112: 0.74, 141: 0.86, 142: 0.80, 143: 0.68, 163: 0.65, 121: 0.76, 122: 0.84, 205: 0.84,
	110: 0.80, 160: 0.75, 162: 0.85,
}
# What strikes with its weight is shorter than a sword.
const CLUBS := [59, 63, 66, 70, 106, 131, 162]
# icurs -> [lower tip x, y, upper tip x, y, how far the stave stands from the line between them at its middle, where the hand
# holds it (below 0: to the other side)]. The grip the picture shows is not at the middle: it is drawn at a slant.
const BOWS := {
	102: [0.2, 2.6, 1.3, 0.2, 1.08], 108: [0.43, 2.75, 1.68, 0.18, -0.40], 118: [0.5, 2.55, 1.6, 0.2, -0.64],
	119: [0.2, 2.8, 1.64, 0.1, 0.65], 120: [0.12, 2.8, 1.44, 0.1, 0.95], 133: [1.8, 2.8, 0.55, 0.2, -0.92],
	164: [1.35, 2.9, 0.4, 0.1, -0.37], 165: [1.45, 2.6, 0.36, 0.3, 0.70], 167: [1.55, 2.55, 0.3, 0.15, 0.53],
	209: [0.25, 2.6, 1.2, 0.3, 0.98], 210: [0.25, 2.55, 1.15, 0.2, 1.0], 219: [0.2, 2.8, 1.55, 0.2, 0.82],
}
const CROSSBOW := 158
const SHIELDS := [83, 105, 113, 116, 117, 132, 146, 147, 148]
# icurs -> [size of a bag cell on the head, the head's middle in the model x, y, z (cells, up, to the front), nod in degrees]
const HELMS := {
	75: [0.165, -0.02, 0.12, 0.03, 0], 77: [0.150, 0.0, -0.28, 0.0, 18], 78: [0.150, 0.0, -0.05, 0.0, 6], 79: [0.150, 0.0, -0.10, 0.0, 10],
	80: [0.170, 0.0, 0.02, 0.0, 0], 81: [0.175, 0.0, -0.02, 0.0, 0], 82: [0.172, 0.0, 0.18, 0.03, 0], 85: [0.180, 0.0, -0.10, 0.0, 0],
	90: [0.170, 0.0, -0.45, 0.0, 6], 91: [0.170, 0.0, -0.05, 0.05, 0], 93: [0.170, 0.0, -0.40, 0.0, 6], 95: [0.140, 0.0, -0.55, 0.0, 14],
	98: [0.170, 0.0, -0.10, 0.03, 0], 99: [0.170, 0.0, -0.10, 0.0, 0],
}
# What the hands show when the engine's graphic is not known (menus, tests): the plain item of its kind.
const PLAIN := {
	"sword": 64, "sword_2h": 110, "axe": 112, "axe_2h": 144, "mace": 59, "club": 66, "bow": 118, "staff": 109,
	"shield_small": 83, "shield_medium": 147, "shield_large": 132,
}

# The original's sword is 1.05 cells of the floor long; that looked too big on these heroes, 1.55 high (owner, 2026-12-26).
const BLADE_SIZE := 0.30     # a bag cell in the world: a long sword is 0.87 long, one for two hands 1.0
const CLUB_SIZE := 0.27
const AXE_LENGTH := 0.98
const STAFF_LENGTH := 1.42
const BOW_LENGTH := 0.98
const SHIELD_SIZE := 0.305
const HOLD := 0.50           # how far up a staff the right hand holds it
const AXE_HOLD := 0.53       # and an axe or a maul: the left hand is 0.48 below

static var _bare := {}       # helm icurs -> its mesh without the dark filling, so that the face shows


static func is_shield(icurs: int) -> bool:
	return SHIELDS.has(icurs)


static func is_helm(icurs: int) -> bool:
	return HELMS.has(icurs)


## A model point (cells from the middle of the picture) for a point of the picture.
static func _at(icurs: int, x: float, y: float) -> Vector3:
	var c := Models.cells(icurs)
	return Vector3(x - c.x * 0.5, c.y * 0.5 - y, 0.0)


## Turns a and b of the model (b made square to a) onto the axes a2 and b2 of the bone.
static func _turn(a: Vector3, b: Vector3, a2: Vector3, b2: Vector3) -> Basis:
	a = a.normalized()
	b = (b - a * a.dot(b)).normalized()
	return Basis(a2, b2, a2.cross(b2)) * Basis(a, b, a.cross(b)).transposed()


static func _placed(b: Basis, size: float, hold: Vector3, slim := 1.0) -> Transform3D:
	b = b.scaled(Vector3(slim, slim, 1.0) * size)   # the bone's -Z is along the item
	return Transform3D(b, -(b * hold))


## The item's place in the frame of a hand's grip bone.
static func in_hand(icurs: int) -> Transform3D:
	if BLADES.has(icurs) or POLES.has(icurs):
		var e: Array = BLADES.get(icurs, POLES.get(icurs))
		var a := _at(icurs, e[0], e[1])
		var b := _at(icurs, e[2], e[3])
		var d := b - a
		var side: float = e[4] if e.size() > 4 else EDGE_LEFT
		var turn := _turn(d, Vector3(-d.y, d.x, 0.0) * side, Vector3.FORWARD, Vector3.DOWN)
		var slim: float = SLIM.get(icurs, 1.0)
		if BLADES.has(icurs):
			return _placed(turn, CLUB_SIZE if icurs in CLUBS else BLADE_SIZE, a, slim)
		if icurs in [109, 123, 124, 155, 166]:
			return _placed(turn, STAFF_LENGTH / d.length(), a + d * HOLD, slim)
		return _placed(turn, AXE_LENGTH / d.length(), a + d * AXE_HOLD, slim)
	if BOWS.has(icurs):
		var e: Array = BOWS[icurs]
		var low := _at(icurs, e[0], e[1])
		var high := _at(icurs, e[2], e[3])
		var d := high - low
		var belly := Vector3(d.y, -d.x, 0.0).normalized() * float(e[4])
		return _placed(_turn(d, -belly, Vector3.FORWARD, Vector3.UP), BOW_LENGTH / d.length(), (low + high) * 0.5 + belly)
	if icurs == CROSSBOW:
		var front := _at(icurs, 0.45, 0.45)
		var butt := _at(icurs, 1.6, 2.7)
		return _placed(_turn(front - butt, Vector3.BACK, Vector3.DOWN, Vector3.FORWARD), 0.30, _at(icurs, 0.85, 1.25))
	return Transform3D(Basis.from_scale(Vector3.ONE * BLADE_SIZE))


## The item's place in the frame of the shield bone (its -Z is outward, +Y up).
static func on_arm(_icurs: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * SHIELD_SIZE), Vector3(0.0, 0.0, -0.045))


## The helm's place in the frame of the head bone. `middle`: the head's middle above the bone, `size` of the head.
static func on_head(icurs: int, middle := 0.105, size := 1.0) -> Transform3D:
	var e: Array = HELMS[icurs]
	var b := Basis(Vector3.RIGHT, -deg_to_rad(e[4])) * Basis(Vector3.UP, PI)
	return Transform3D(Basis.IDENTITY, Vector3(0, middle * size, 0)) * _placed(b, float(e[0]) * size, Vector3(e[1], e[2], e[3]))


static var _club: ArrayMesh

## The bag model has four full-width rods all the way through the fist. Gather them
## into a wrapped handle for the worn club, centred at (14, 65) in the 28 x 84 frame.
static func held_mesh(icurs: int) -> ArrayMesh:
	if icurs != 66:
		return Models.mesh(icurs)
	if _club == null:
		var k := Models.Kit.new(1, 3)
		k.ink("wood")
		k.loft([[14, 6, 4, 4], [14, 8, 7, 6], [14, 20, 7.5, 6.5], [14, 40, 4.5, 4],
				[14, 54, 2.4, 2.4], [14, 77, 2.2, 2.2]], {"sides": 9, "curve": 2})
		k.haft(14, 54, 14, 75, 2.5, ["darkwood", "brown"], 10, 0.12)
		k.haft(14, 75, 14, 78, 3.2, ["iron"])
		for y: float in [12, 32, 48]:
			var r := 7.6 if y == 12 else (6.2 if y == 32 else 3.7)
			k.haft(14, y, 14, y + 2, r, ["dark", "iron"], 2)
			k.ink("brass")
			for a in 6:
				var d := Vector2.from_angle(a * TAU / 6) * r
				k.ball(14 + d.x, y + 1, 0.8, 0.8, 0.8, d.y)
		_club = Models.Kit.mesh_of(k.arrays())
	return _club


## A helm's mesh as it is worn: the bag picture's dark filling left out.
static func helm_mesh(icurs: int) -> ArrayMesh:
	if _bare.has(icurs):
		return _bare[icurs]
	var src := Models.mesh(icurs)
	if src == null:
		return null
	var a := src.surface_get_arrays(0)
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(col.size()))
	var keep := PackedInt32Array()
	for i in range(0, idx.size(), 3):
		if maxf(col[idx[i]].get_luminance(), maxf(col[idx[i + 1]].get_luminance(), col[idx[i + 2]].get_luminance())) > 0.045:
			keep.append_array([idx[i], idx[i + 1], idx[i + 2]])
	a[Mesh.ARRAY_INDEX] = keep
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_bare[icurs] = m
	return m


## Crowns sit on the hair; everything else hides it.
static func covers_hair(icurs: int) -> bool:
	return not icurs in [77, 78, 79, 95]
