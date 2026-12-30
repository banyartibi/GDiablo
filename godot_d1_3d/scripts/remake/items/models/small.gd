extends RefCounted

# Item models: bottles, rings, amulets, papers, books, runes, gold and the quest things (plan item 93). One case per engine
# graphic (_iCurs), in the pixels of its bag picture (item_kit.gd).

const Kit = preload("res://scripts/remake/items/item_kit.gd")

const TWO_BY_TWO := [76, 86, 87, 88, 89, 96, 97, 198, 199, 229]
const TWO_BY_THREE := [126, 140]

# How a book is held for its picture: turned in its own plane, then tipped back (degrees). The floor lays it flat again.
const BOOK_TURN := {86: Vector3(-50, 0, -47), 87: Vector3(-48, 0, 40), 88: Vector3(-42, 0, 14), 97: Vector3(-42, 0, 22), 229: Vector3(-42, 0, 24)}

const LIQUIDS := {
	0: [[14.5, Color(0.04, 0.05, 0.85)]], 35: [[14.5, Color(0.80, 0.02, 0.02)]], 32: [[13.0, Color(0.80, 0.02, 0.02)]],
	39: [[13.0, Color(0.04, 0.05, 0.85)]], 37: [[13.0, Color(0.66, 0.64, 0.02)]], 33: [[16.0, Color(0.66, 0.64, 0.02)]],
	30: [],
	16: [[14.5, Color(0.75, 0.02, 0.02)], [18.0, Color(0.50, 0.56, 0.75)], [20.0, Color(0.80, 0.26, 0.02)], [22.8, Color(0.04, 0.05, 0.85)]],
}


## The elixirs (owner, 2026-12-30: none may be taken for a healing potion). Each has a shape and a colour of its own and is set in gold, with a
## cut stone for a stopper; the potions have a cork and a cord. id -> [the liquid where it is deep, where the light falls through it]
const ELIXIRS := {
	38: [Color(0.62, 0.20, 0.01), Color(1.00, 0.56, 0.06)],     # strength: ember
	34: [Color(0.24, 0.03, 0.52), Color(0.68, 0.26, 1.00)],     # magic: violet
	36: [Color(0.01, 0.28, 0.07), Color(0.16, 0.86, 0.26)],     # dexterity: green
	31: [Color(0.80, 0.66, 0.44), Color(1.00, 0.97, 0.90)],     # vitality: pearl
	17: [Color(0.62, 0.38, 0.02), Color(1.00, 0.80, 0.18)],     # the golden elixir
	15: [Color(0.10, 0.62, 0.78), Color(0.86, 0.30, 0.86)],     # the spectral elixir: from one colour to the other
}


## A body full of an elixir: stations [y, half width], dark at the foot, bright below the neck.
static func elixir_body(k: Kit, x: float, rows: Array, colours: Array, sides := 16, deep := 0.8, bright_to := 0.1) -> void:
	var from := float(rows[0][0])
	var to := float(rows[-1][0])
	if sides > 8:   # blown glass is round from top to bottom, cut glass has edges
		rows = Kit._curve(rows.map(func(r: Array) -> Array: return [r[0], r[1]]), 6)
	for i in rows.size() - 1:
		var n := maxi(ceili((float(rows[i + 1][0]) - float(rows[i][0])) / 0.45), 1)   # so fine that no stripes are seen
		for t in n:
			var a := float(t) / n
			var b := float(t + 1) / n
			var y0 := lerpf(rows[i][0], rows[i + 1][0], a)
			var y1 := lerpf(rows[i][0], rows[i + 1][0], b)
			var r0 := lerpf(rows[i][1], rows[i + 1][1], a)
			var r1 := lerpf(rows[i][1], rows[i + 1][1], b)
			var down := ((y0 + y1) * 0.5 - from) / (to - from)
			k.paint((colours[1] as Color).lerp(colours[0], smoothstep(bright_to, 1.0, down)), 0.0, 0.10)
			k.loft([[x, y0, r0, r0 * deep], [x, y1, r1, r1 * deep]], {"level": true, "sides": sides, "open": true})


## The gold round its neck and the stone in it.
static func elixir_neck(k: Kit, x: float, y: float, r: float, colours: Array, stone: Vector2) -> void:
	k.ink("gold")
	k.loft([[x, y, r * 1.25, r * 1.25], [x, y + 1.2, r * 1.25, r * 1.25], [x, y + 1.6, r, r], [x, y + 3.0, r, r], [x, y + 3.4, r * 1.35, r * 1.35], [x, y + 4.4, r * 1.35, r * 1.35]], {"level": true, "sides": 14})
	k.paint((colours[1] as Color).lerp(Color.WHITE, 0.25), 0.1, 0.08)
	k.gem(x, y - stone.y * 0.75, stone.x, 0.0, stone.y, 6)


static func elixir(k: Kit, i: int) -> void:
	var c: Array = ELIXIRS[i]
	match i:
		38:  # strength: broad and heavy, six sides, held by bands and straps
			elixir_body(k, 14, [[10.4, 6.0], [12.4, 10.0], [14, 10.8], [21, 10.8], [24.4, 9.4], [26, 8.6]], c, 6)
			k.ink("gold")
			for y: float in [13.0, 21.4]:
				k.loft([[14, y, 11.3, 9.2], [14, y + 1.8, 11.3, 9.2]], {"level": true, "sides": 6})
			k.loft([[14, 25.4, 9.6, 7.8], [14, 27, 9.8, 8.0]], {"level": true, "sides": 6})
			for x: float in [8.6, 19.4]:
				k.line([[x, 13.4, 8.2], [x, 22.6, 8.2]], 0.75)
			k.studs([[8.6, 13.9], [19.4, 13.9], [8.6, 22.3], [19.4, 22.3]], 1.0, 8.6, "bright")
			elixir_neck(k, 14, 6.4, 3.9, c, Vector2(3.9, 3.6))
		34:  # magic: a globe with a ring that goes round it, on three claws
			elixir_body(k, 14, [[9.0, 3.0], [10.2, 5.8], [12.6, 7.9], [16.4, 8.9], [20.2, 7.9], [22.6, 5.8], [24.4, 2.4]], c, 20, 1.0)
			k.ink("gold")
			var ring: Array = []
			for t in 28:
				var a := TAU * t / 28.0
				ring.append([14 + cos(a) * 11.6 , 16.6 + sin(a) * 2.6 - cos(a) * 3.4, sin(a) * 11.0])
			k.line(ring, 0.62, 0.0, {"closed": true})
			k.loft([[14, 23.4, 4.2, 4.2], [14, 24.4, 4.6, 4.6]], {"level": true, "sides": 14})
			for x: float in [-1.0, 0.0, 1.0]:
				k.line([[14 + x * 3.4, 24, 3.4 - absf(x) * 2.0], [14 + x * 6.0, 25.2, 5.0 - absf(x) * 3.0], [14 + x * 7.6, 27.2, 6.0 - absf(x) * 4.0]], 0.85, 0.0, {"curve": 3})
			elixir_neck(k, 14, 5.8, 2.5, c, Vector2(2.2, 4.0))
		36:  # dexterity: a slim drop with wings
			elixir_body(k, 14, [[8.8, 2.0], [11, 2.8], [15, 4.8], [19, 6.0], [22, 5.4], [24.6, 3.0], [26, 1.0]], c, 16, 1.0)
			k.ink("gold")
			k.spike(14, 24.6, 14, 28, 2.4)
			for m in 2:
				k.mirror(14, m == 1)
				k.loft([[15.6, 11.4, 1.1, 1.0, 1.0], [19.4, 8.0, 1.3, 0.9, 0.6], [23.4, 6.0, 1.0, 0.7, 0.2], [27, 5.6, 0.2, 0.3, 0.0]], {"curve": 3})
				k.loft([[16.0, 12.6, 1.0, 0.9, 1.0], [19.6, 10.8, 1.2, 0.8, 0.6], [23.0, 9.8, 0.9, 0.6, 0.2], [25.6, 9.8, 0.2, 0.3, 0.0]], {"curve": 3})
				k.loft([[16.6, 14.0, 0.9, 0.8, 1.2], [19.6, 13.4, 1.0, 0.7, 0.8], [23.4, 13.6, 0.2, 0.3, 0.2]], {"curve": 3})
				k.pop()
			elixir_neck(k, 14, 6.0, 2.0, c, Vector2(1.8, 4.1))
		31:  # vitality: a heart
			elixir_body(k, 14, [[9.4, 5.0], [10.6, 8.6], [13, 10.6], [15.6, 10.4], [18.6, 8.2], [21.6, 5.2], [24.4, 2.2], [26, 0.6]], c, 20, 0.62, 0.45)
			k.paint(c[1], 0.0, 0.10)
			for x: float in [8.7, 19.3]:
				k.ball(x, 12.6, 5.0, 4.8, 5.0, 0.6, 14)
			k.ink("gold")
			for m in 2:
				k.mirror(14, m == 1)
				k.line([[14, 26.4, 1.0], [19.4, 21.0, 2.4], [24.0, 15.6, 1.6], [24.6, 11.4, 1.2], [21.6, 7.8, 1.0], [18.4, 7.6, 1.0]], 0.75, 0.0, {"curve": 4})
				k.pop()
			k.spike(14, 25.4, 14, 28, 1.6)
			elixir_neck(k, 14, 5.4, 2.7, c, Vector2(2.7, 3.4))
		17:  # the golden elixir: a drop under a crown, a ruby before it
			elixir_body(k, 14, [[11, 4.2], [13, 7.4], [17, 9.4], [21, 9.2], [24, 7.2], [26, 5.0]], c, 18, 1.0)
			k.ink("gold")
			for x: float in [-1.0, 0.0, 1.0]:
				k.line([[14 + x * 3.4, 11.4, 4.0 - absf(x)], [14 + x * 8.4, 17.6, 9.8 - absf(x) * 4.6], [14 + x * 7.6, 22, 9.0 - absf(x) * 4.4], [14 + x * 4.2, 26.4, 5.0 - absf(x) * 2.0]], 0.62, 0.0, {"curve": 4})
			k.loft([[14, 25.6, 5.8, 5.8], [14, 27.2, 6.4, 6.4]], {"level": true, "sides": 16})
			k.loft([[14, 7.4, 4.4, 4.4], [14, 9.4, 4.0, 4.0], [14, 11.6, 4.8, 4.8]], {"level": true, "sides": 16})
			for t in 8:
				var a := TAU * (t + 0.5) / 8.0
				k.spike(14 + cos(a) * 4.0, 8.0, 14 + cos(a) * 5.8, 2.2, 1.3, sin(a) * 4.0, sin(a) * 5.8)
			k.ink("ruby")
			k.gem(14, 16.6, 2.6, 9.6, 3.2, 8)
		15:  # the spectral elixir: a leaning crystal, one colour running into another
			k.turn(14, 14, Vector3(0, 0, -16))
			elixir_body(k, 14, [[1.0, 0.6], [6.4, 5.2], [14, 5.8], [21.4, 5.2], [27.2, 0.6]], [c[0], c[1]], 6, 0.9)
			k.ink("gold")
			for y: float in [6.0, 20.8]:
				k.loft([[14, y, 5.9, 5.4], [14, y + 1.3, 5.9, 5.4]], {"level": true, "sides": 6})
			for x: float in [11.0, 17.0]:
				k.line([[x, 6.6, 4.8], [x, 21.4, 4.8]], 0.5)
			k.ink("white")
			k.gem(14, 14, 1.8, 5.2, 2.6, 6)
			k.pop()
			return
	k.ink("white")      # where the glass catches the light
	var shine: Array = {38: [10.6, 16.6, 8.9], 34: [10.6, 13.2, 7.0], 36: [12.6, 16.4, 5.0], 31: [9.2, 11.8, 5.4], 17: [10.4, 15.4, 7.6]}[i]
	k.ball(shine[0], shine[1], 0.9, 1.7, 0.6, shine[2], 6)


## The body of a bottle, station by station [y, half width], dark glass above the liquid.
static func body(k: Kit, x: float, rows: Array, layers: Array, square := false) -> void:
	var fine: Array = []
	for i in rows.size() - 1:
		for t in 4:
			fine.append([lerpf(rows[i][0], rows[i + 1][0], t / 4.0), lerpf(rows[i][1], rows[i + 1][1], smoothstep(0.0, 1.0, t / 4.0) if square else t / 4.0)])
	fine.append(rows[-1])
	for l in range(-1, layers.size()):
		var top := -1.0 if l < 0 else float(layers[l][0])
		var low := 99.0 if l == layers.size() - 1 else float(layers[l + 1][0])
		var st: Array = []
		for r: Array in fine:
			if float(r[0]) >= top and float(r[0]) <= low:
				st.append([x, r[0], r[1], float(r[1]) * (0.72 if square else 1.0)])
		for edge: float in [top, low]:   # the layers meet: a gap let the background through
			for q in fine.size() - 1:
				if float(fine[q][0]) < edge and edge < float(fine[q + 1][0]):
					var r := lerpf(fine[q][1], fine[q + 1][1], (edge - float(fine[q][0])) / (float(fine[q + 1][0]) - float(fine[q][0])))
					st.append([x, edge, r, r * (0.72 if square else 1.0)])
		st.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
		if l < 0:
			k.ink("glass")
		else:
			k.paint(layers[l][1], 0.0, 0.12)
		if st.size() > 1:
			k.loft(st, {"level": true, "section": "round", "sides": 16})
	k.ink("white")
	k.ball(x + 2.6, float(rows[0][0]) + 4.0, 1.1, 1.6, 0.6, float(rows[1][1]) * (0.7 if square else 0.92), 6)


static func cord(k: Kit, pts: Array) -> void:
	k.ink("rope")
	k.line(pts, 0.95, 2.4, {"curve": 3})


static func bottle(k: Kit, i: int) -> void:
	var l: Array = LIQUIDS[i]   # the black flask (30) paints its own
	match i:
		0, 16, 35:
			body(k, 13, [[10, 4.6], [12.5, 7.6], [16.5, 9.6], [21.5, 9.4], [25, 6.8], [26, 5.6]], l)
			k.ink("cork")
			k.loft([[13, 0.2, 4.2, 4.2], [13, 3, 4.2, 4.2]], {"level": true})
			k.ink("silver")
			k.loft([[13, 3, 4.8, 4.8], [13, 5, 4.8, 4.8]], {"level": true})
			k.ink("rope/quilt", 1.2)
			k.loft([[13, 5, 5.2, 5.2], [13, 10.4, 5.4, 5.4]], {"level": true})
			cord(k, [[17, 6], [19, 5], [21, 8.6], [19, 10.6], [17.6, 8]])
			cord(k, [[21, 9], [22.4, 16], [23, 23], [20, 25.4]])
		32, 39:
			body(k, 13, [[8, 5.0], [9, 6.2], [17, 6.2], [25.6, 6.0]], l, true)
			k.ink("cork")
			k.loft([[13, 0.6, 3.8, 3.4], [13, 3, 3.8, 3.4]], {"level": true})
			k.ink("silver")
			k.loft([[13, 3, 4.2, 4], [13, 5, 4.2, 4]], {"level": true})
			k.ink("rope/quilt", 1.2)
			k.loft([[13, 5, 4.6, 4.4], [13, 8.6, 5.0, 4.6]], {"level": true})
			cord(k, [[17, 6], [19.6, 4.6], [21.6, 7.6], [19.6, 9.6], [17.6, 8]])
			cord(k, [[21.4, 8.6], [22, 13], [21.6, 17]])
		37:
			body(k, 13, [[6, 7.6], [7.4, 9.0], [16, 9.0], [25.6, 9.0]], l, true)
			k.ink("cork")
			k.loft([[13, 1.6, 4.4, 4], [13, 3.6, 4.4, 4]], {"level": true})
			k.ink("silver")
			k.loft([[13, 3.6, 5.0, 4.6], [13, 6, 5.0, 4.6]], {"level": true})
			cord(k, [[8, 6], [14, 6.6], [20, 5.8], [24.6, 7.4], [23, 11], [20.6, 9]])
			cord(k, [[23, 11], [23.6, 18], [23.4, 24], [27, 24]])
		33:
			body(k, 13, [[10.5, 3.0], [13, 5.0], [18, 6.8], [22, 6.2], [26, 2.4]], l)
			k.ink("silver")
			k.torus(12, 3.2, 2.2, 1.2, 1.4, -1.0, {"seg": 12})
			k.loft([[12.6, 5.6, 1.6, 1.6], [13, 8, 2.4, 2.4]], {"level": true})
			k.ink("rope/quilt", 1.2)
			k.loft([[13, 8, 3.4, 3.4], [13, 11, 3.6, 3.6]], {"level": true})
			cord(k, [[16, 9], [19, 8], [21, 11], [19, 14], [17, 11.6]])
			cord(k, [[20.6, 13], [21, 18], [19.6, 22.6]])
		30:
			k.ink("glass", 0.8)
			k.loft([[13, 4, 3.0, 3.0], [13, 11, 3.0, 3.0]], {"level": true})
			k.ink("black", 0.7)
			k.loft([[13, 11, 3.0, 3.0], [13, 14, 4.4, 4.4], [13, 24, 8.6, 8.6], [13, 25.6, 8.6, 8.6]], {"level": true, "sides": 16})
			k.ink("cork")
			k.loft([[13, 1, 3.0, 3.0], [13, 3, 3.0, 3.0]], {"level": true})
			k.ink("silver")
			k.loft([[13, 3, 3.4, 3.4], [13, 4.6, 3.4, 3.4]], {"level": true})
			k.ink("grey")
			k.ball(15.4, 16.4, 1.1, 1.8, 0.7, 5.0, 6)
			k.torus(13, 25, 8.6, 0.5, 0.6, 0.9, {"seg": 16, "z": 0.0})


## A finger ring in the picture's plane, or an oval one tipped towards the viewer.
static func band(k: Kit, x: float, y: float, r: float, hw: float, ink: String, ry := -1.0, z := 0.0, seg := 24) -> void:
	k.ink(ink)
	k.torus(x, y, r, hw, hw * 1.25, ry, {"seg": seg, "z": z})


static func ear(k: Kit, x: float, y: float, rx: float, ry: float, turn: float, ink: String, shade: float) -> void:
	k.turn(x, y, Vector3(0, 0, turn))
	k.ink("maroon")
	k.ball(x + 1.4, y + 1.2, rx * 0.96, ry * 0.96, 1.4, -1.2)
	for d: Array in [[0.8, 0.5, 0.8, 0.95], [0.4, 0.8, 0.5, 1.12]]:
		k.line([[x + rx * d[0], y + ry * d[1]], [x + rx * d[2], y + ry * d[3]]], 0.7, -0.8)
	k.ink(ink, shade * 0.8)
	k.ball(x, y, rx, ry, 1.6)
	k.ink(ink, shade * 0.34)
	k.ball(x - rx * 0.05, y - ry * 0.05, rx * 0.74, ry * 0.72, 0.8, 1.3)
	k.ink("pit")
	k.ball(x + rx * 0.05, y + ry * 0.18, rx * 0.30, ry * 0.24, 0.6, 1.9)
	k.ink(ink, shade)
	k.loft([[x - rx * 0.62, y + ry * 0.45, 1.0, 1.2, 1], [x - rx * 0.86, y - ry * 0.10, 1.3, 1.5, 1], [x - rx * 0.50, y - ry * 0.74, 1.4, 1.6, 1], [x + rx * 0.15, y - ry * 0.88, 1.5, 1.7, 1], [x + rx * 0.76, y - ry * 0.45, 1.6, 1.8, 1], [x + rx * 0.72, y + ry * 0.20, 1.5, 1.7, 1], [x + rx * 0.25, y + ry * 0.72, 1.8, 1.8, 1], [x - rx * 0.10, y + ry * 0.86, 1.6, 1.4, 1]], {"curve": 3})
	k.line([[x - rx * 0.45, y - ry * 0.05, 2.0], [x - rx * 0.10, y - ry * 0.50, 2.2], [x + rx * 0.40, y - ry * 0.34, 2.2], [x + rx * 0.42, y + ry * 0.18, 2.0], [x + rx * 0.1, y + ry * 0.52, 1.8]], 1.3, 0.0, {"curve": 3})
	k.line([[x - rx * 0.25, y + ry * 0.05, 2.0], [x + rx * 0.05, y - ry * 0.22, 2.2], [x + rx * 0.20, y - ry * 0.10, 2.0]], 0.9, 0.0, {"curve": 2})
	k.pop()


static func coins(k: Kit, at: Array) -> void:
	for n in at.size():
		var x: float = at[n][0]
		var y: float = at[n][1]
		var z := float(n) * 1.2
		k.ink("brass")   # edge, then the struck face
		k.loft([[x, y + 1.5, 5.4, 2.6, z], [x, y + 1.0, 5.8, 2.8, z], [x, y - 0.4, 5.8, 2.8, z + 0.6]], {"level": true, "sides": 14})
		k.ink("gold", 1.0 + 0.05 * float(n % 3))
		k.ball(x, y - 0.5, 5.8, 2.7, 1.0, z + 2.6, 14)
		k.ink("gold", 0.86)
		k.ball(x + 0.4, y - 0.5, 3.4, 1.4, 0.3, z + 3.4, 8)


## A closed book lying in its own plane: width, height, thickness; back at the left side.
static func book(k: Kit, i: int, w: float, h: float, t: float, ink: String, shade := 1.0) -> void:
	var c := Vector2(28, 26)
	k.turn(c.x, c.y, BOOK_TURN[i])
	k.ink("bone/grain" if i != 88 else "bone/wrap")
	k.box(c.x, c.y, w - 1.6, h - 2.0, t - 1.6)
	k.ink(ink, shade)
	for s: float in [-1.0, 1.0]:
		k.box(c.x, c.y, w, h, 1.2, s * (t * 0.5 - 0.6))
	k.loft([[c.x - w * 0.5, c.y - h * 0.5, 1.2, t * 0.5], [c.x - w * 0.5, c.y + h * 0.5, 1.2, t * 0.5]], {"level": true, "sides": 10})


## A chain round the book: over both covers and its two edges, `half` from the middle on either side.
static func _chain(k: Kit, x: float, y: float, half: float, turned: float) -> void:
	var way := Vector2.from_angle(deg_to_rad(turned))
	var links := 9
	for z: float in [5.0, -5.0]:
		for n in links:
			var p := Vector2(x, y) + way * lerpf(-half + 1.6, half - 1.6, n / (links - 1.0))
			k.ink("steel", 0.75 if n % 2 == 0 else 0.6)
			if n % 2 == 0:
				var r := Vector2(2.9, 1.8) if absf(way.x) > 0.5 else Vector2(1.8, 2.9)
				k.torus(p.x, p.y, r.x, 0.6, 0.6, r.y, {"z": z, "seg": 10, "sides": 5})
			else:
				k.line([[p.x - way.x * 2.4, p.y - way.y * 2.4, z], [p.x + way.x * 2.4, p.y + way.y * 2.4, z]], 0.9, 0.0, {"sides": 6})
	k.ink("steel", 0.6)
	for s: float in [-1.0, 1.0]:
		var p := Vector2(x, y) + way * half * s
		k.line([[p.x, p.y, 5.0], [p.x, p.y, 0.0], [p.x, p.y, -5.0]], 1.0)


static func build(i: int) -> Kit:
	var k := Kit.new(2, 2) if i in TWO_BY_TWO else (Kit.new(2, 3) if i in TWO_BY_THREE else Kit.new(1, 1))
	if LIQUIDS.has(i):
		bottle(k, i)
		return k
	if ELIXIRS.has(i):
		elixir(k, i)
		return k
	match i:
		# ---- rings and amulets
		8:
			k.ink("gold")
			k.loft([[13, 11, 2.4, 2.4], [7, 8, 2.8, 2.6], [4.6, 14, 1.8, 2], [6, 19, 1.4, 1.6], [9.4, 22, 0.8, 1]], {"curve": 3})
			k.loft([[12, 11, 2.4, 2.4], [18, 8.6, 3.2, 2.6], [21, 13, 2.4, 2], [19.6, 19, 1.8, 1.6], [15, 22, 0.9, 1]], {"curve": 3})
			k.ink("pit")
			k.ball(16, 14, 1.4, 0.8, 0.8, 1.6, 6)
			k.ink("ruby")
			k.plate([[5, 2.4], [18, 2.4], [19.4, 4.6], [14, 11], [11.6, 11], [4.6, 5]], 3.4, 0.4)
			k.paint(Color(1.0, 0.42, 0.40), 0.0, 0.1)
			k.line([[6, 3.4, 3.9], [17.6, 3.4, 3.9]], 0.5)
		9:
			band(k, 13.5, 13.6, 8.6, 2.8, "brass/leather")
			k.ink("maroon", 1.5)
			for a: float in [0.2, 1.75, 3.3, 4.9]:
				var p := Vector2(13.5, 13.6) + Vector2.from_angle(a - 0.32) * 6.0
				var q := Vector2(13.5, 13.6) + Vector2.from_angle(a + 0.32) * 11.2
				k.loft([[p.x, p.y, 1.6, 1.4, 1.6], [(p.x + q.x) * 0.5, (p.y + q.y) * 0.5, 1.8, 1.6, 3.0], [q.x, q.y, 1.6, 1.4, 1.6]], {"curve": 2, "sides": 7})
			k.ink("brass")
			for n in 11:
				var a := TAU * n / 11.0 + 0.2
				var p := Vector2(13.5, 13.6) + Vector2.from_angle(a) * 10.2
				var q := Vector2(13.5, 13.6) + Vector2.from_angle(a + 0.16) * 13.4
				k.spike(p.x, p.y, q.x, q.y, 1.6)
		10:
			k.ink("navy")
			k.torus(13, 16.6, 7.2, 1.4, 1.6)
			for n in 11:
				var a := 0.15 + n * 0.42
				if n in [5, 6]:
					continue
				k.ink("bluesteel", 1.15)
				k.ball(13 + cos(a) * 7.2, 16.6 + sin(a) * 7.2, 1.9, 1.9, 2.2, 0.0, 7)
			k.ink("gold")
			k.turn(8, 21.4, Vector3(0, 0, -32))
			k.box(8, 21.4, 6.6, 4.4, 4.4)
			k.pop()
			k.loft([[14, 9.6, 3.0, 2.2], [18, 12, 2.4, 2]], {})
			k.line([[13, 9], [16, 4], [15.4, 2]], 0.8, 1.0)
			k.line([[19, 13], [22.6, 9.6]], 0.8, 1.0)
			k.ink("sapphire")
			k.turn(19, 5, Vector3(0, 0, -34))
			k.box(19, 5.4, 8.6, 5.4, 4, 0.8)
			k.pop()
		11:
			k.hoop(13.6, 12, Vector3(10.4, 2.0, 7.0), Vector3(0.4, 3.6, 0), 0.8, "iron", "black")
			k.ink("silver")
			k.line([[3, 9, 1], [8, 8, -5], [19, 8, -5], [24.4, 11, 1]], 0.6, 0.0, {"curve": 2})
			for p: Array in [[8, 17, 2.4], [13.6, 16.4, 2.8], [19.2, 17, 2.4]]:
				k.skull(p[0], p[1], p[2], 7.0, "white")
			k.ink("silver")
			for x: float in [5.6, 11, 16.4, 21.8]:
				k.ball(x, 18.4, 1.2, 1.2, 1.2, 6.0, 6)
			k.spike(13.6, 20, 13.6, 24, 1.0, 7, 7)
		12:
			k.turn(14, 14, Vector3(10, 14, 0))
			k.hoop(14, 14, Vector3(8.4, 8.4, 0), Vector3(0, 0, 3.4), 1.3, "silver", "iron")
			k.ink("pit")
			for a: float in [0.0, 1.75, 3.3, 4.85]:
				k.line([[14 + cos(a) * 7.0, 14 + sin(a) * 7.0, 3.5], [14 + cos(a) * 9.9, 14 + sin(a) * 9.9, 3.5]], 0.6)
			k.pop()
		13:
			band(k, 13.4, 13.8, 9.6, 2.8, "brass", -1.0, 0.0, 8)
			band(k, 13.4, 13.8, 7.8, 1.0, "gold", -1.0, 3.0, 24)
			for p: Array in [[4.6, 5, 45], [22, 5.6, -45], [22.4, 21.4, 45], [4.6, 21.6, -45]]:
				k.turn(p[0], p[1], Vector3(0, 0, p[2]))
				k.ink("black")
				k.box(p[0], p[1], 8.0, 4.6, 7.0)
				k.ink("iron")
				k.line([[p[0] - 3, p[1] - 0.8, 3.6], [p[0] + 3, p[1] - 0.8, 3.6]], 0.6)
				k.pop()
		14:
			band(k, 13, 16.4, 9.6, 2.4, "brass")
			k.ink("brass")
			k.plate([[3, 12], [5, 3], [8, 2], [13, 9.6], [19, 2], [22, 12], [17, 9], [9, 9]], 4, -2)
			k.ink("pit")
			for a: float in [0.2, 1.7, 3.1]:
				k.line([[13 + cos(a) * 7.6, 16.4 + sin(a) * 7.6, 2.6], [13 + cos(a) * 11.8, 16.4 + sin(a) * 11.8, 2.6]], 0.4)
			k.ink("orange", 1.35)
			k.plate([[6, 1], [18.6, 1], [19.8, 4], [14.4, 9.8], [12.4, 9.8], [7, 3]], 3.0, 1.2)
			k.ink("rose", 1.5)
			k.line([[8, 2, 4.2], [17, 2, 4.2], [14, 8, 4.2]], 0.5)
		18:
			k.turn(15.4, 14, Vector3(0, 0, 30))
			k.hoop(15.4, 14, Vector3(5.6, 12.4, 0), Vector3(-2.6, 0, 2.6), 0.9, "steel", "dark")
			k.pop()
			k.ink("iron")
			k.plate([[2, 8], [6, 1], [11, 0.6], [12.6, 6], [11.6, 11], [5, 15], [3, 12]], 3, 3)
			k.ink("silver")
			k.line([[11, 0.8, 6], [12.8, 5, 6], [11.8, 10.4, 6], [5, 15, 6]], 0.7)
			for p: Array in [[4.4, 4], [8, 3], [2.4, 7.6], [6, 7], [9, 6.6], [3.4, 11], [7, 10.4]]:
				k.ink("bluesteel", 1.2)
				k.gem(p[0], p[1], 2.1, 6.0, 1.9, 5)
			k.ink("dark")
			k.turn(8.6, 17, Vector3(0, 0, -30))
			k.box(8.6, 17, 6, 5.4, 4, 5)
			k.pop()
			k.studs([[8, 16.6]], 1.1, 7.4, "white")
		44:
			k.ink("rope", 1.1)
			k.line([[21, 9], [22, 5], [18, 1.6], [10, 1], [4, 1.6], [3.4, 4.6], [8, 5], [13, 4.6], [12, 7], [6, 9], [1, 12], [1, 16.6], [6, 17], [11, 14.6], [13, 11.6]], 0.8, 0.0, {"curve": 2})
			band(k, 18.6, 17, 7.2, 1.8, "bluesteel")
			k.ink("gold")
			k.turn(15.4, 10.4, Vector3(0, 0, 28))
			k.box(15.4, 10.4, 6.2, 4.6, 5)
			k.pop()
		45:
			k.ink("blue")
			k.plate([[5.4, 2], [1.4, 8], [1.2, 15], [5, 21.4], [13.6, 25.6], [22, 21.4], [26, 15], [25.8, 8], [18, 0.4], [21, 6], [20.4, 10], [17, 14.4], [13.6, 15.4], [10, 14.4], [6.6, 10]], 3.4, -1.7)
			k.ink("navy")
			for p: Array in [[7, 11, 1.2, 12], [9, 14, 5, 21], [13.6, 15, 13.6, 25.4], [18, 14, 22, 21], [20.4, 11, 26, 12]]:
				k.line([[p[0], p[1]], [p[2], p[3]]], 0.6, 1.9)
			k.studs([[3.6, 8.6], [4.6, 14.6], [10.4, 19.6], [17.2, 19.6], [22.4, 14.6], [23.4, 8.6]], 0.9, 2.0, "white")
		168:
			k.turn(12, 15, Vector3(0, 0, 40))
			k.ink("brass")
			k.torus(12, 15, 9.4, 2.6, 4.2, 11.6)
			k.ink("gold")
			k.torus(12, 15, 7.6, 0.8, 1.0, 9.6, {"z": 3.2})
			k.pop()
			k.ink("brass")
			k.loft([[13, 4, 4, 3], [21, 8, 8, 4], [24, 17, 4, 3]], {"curve": 3})
			k.ink("gold")
			k.ball(19, 8, 8.4, 7.2, 3, 2.6, 16)
			k.torus(19, 8, 7.4, 0.7, 0.8, 6.2, {"z": 4.4})
			var star: Array = []
			for n in 6:
				var a := -PI * 0.5 + TAU * 2.0 * n / 5.0
				star.append([19 + cos(a) * 6.8, 8 + sin(a) * 5.7, 5.6])
			k.ink("bone", 1.3)
			k.line(star, 0.5)
		170:
			k.ink("gold")
			k.loft([[19.6, 12, 1.0, 1.4], [19, 7, 1.4, 1.6], [15.4, 2.6, 2.0, 1.6], [9.4, 1.8, 2.2, 1.6], [4, 6, 2.4, 1.6], [3.4, 11, 2.6, 1.6], [6.4, 15.4, 3.0, 1.6], [12.6, 17.2, 1.6, 1.4]], {"curve": 3})
			for n in 8:
				var a := 1.72 + n * 0.20
				k.spike(11 + cos(a) * 9.0, 9.6 + sin(a) * 8.0, 11.4 + cos(a) * (17.4 - n * 0.8), 9.6 + sin(a) * (17.0 - n * 0.3), 1.5)
			for n in 8:
				var a := -1.0 + n * 0.17
				k.spike(11 + cos(a) * 9.0, 9.6 + sin(a) * 8.0, 11 + cos(a) * (12.6 + n * 0.5), 9.6 + sin(a) * (11.6 + n * 0.4), 1.3)
			k.plate([[12.4, 17], [14.4, 16.6], [19.6, 26], [18, 26.8]], 1.6, 0)
			k.plate([[15, 17.4], [19.6, 17], [19.6, 25]], 1.4, -1)
			k.box(23.4, 21.6, 8.0, 8.4, 4)
			k.line([[20, 12, 0], [20.4, 17.4, 0]], 0.9)
			k.line([[20.6, 12.6, 0], [26.4, 16.6, 0]], 0.8)
			k.line([[20, 16, 0], [27, 15.8, 0]], 0.8)
			k.ink("ruby")
			k.box(23.4, 21.4, 4.6, 4.8, 3, 1.6)
			k.studs([[22, 20]], 0.7, 3.2, "white")
		173:
			k.hoop(13.6, 21, Vector3(11.6, 4.4, 6), Vector3(0, 1.9, 0), 0.8, "silver", "iron")
			for m in 2:
				k.mirror(14, m == 1)
				k.ink("gold")
				# a swirl that winds in from the middle, over the top and round to its own heart
				k.loft([[15, 10, 1.2, 1.4, 5], [16, 5.6, 1.6, 1.6, 5.4], [20.4, 3.2, 1.7, 1.6, 5.4], [25.2, 5.4, 1.7, 1.6, 5], [26, 10.4, 1.7, 1.6, 4.6], [22.6, 13, 1.6, 1.5, 5], [19.4, 11.4, 1.4, 1.4, 5.4], [19.4, 8.2, 1.3, 1.3, 5.6], [22, 7.4, 0.9, 1.0, 5.8]], {"curve": 4})
				k.loft([[14.6, 12, 1.5, 1.5, 5], [18, 14.6, 1.8, 1.6, 5], [21, 17.8, 2.0, 1.8, 4.6], [24.6, 18, 1.6, 1.6, 4], [25.6, 14.4, 1.0, 1.2, 4]], {"curve": 3})
				k.studs([[20.4, 2.6, 7.0], [25.6, 6, 6.4], [25.8, 11, 6.2], [22.4, 7.6, 6.8], [23, 17, 6.4], [17, 13.4, 6.6]], 0.75, 0.0, "white")
				k.pop()
			k.ink("gold")
			k.ball(14, 9.4, 1.8, 2.6, 2.0, 5)
		176:
			k.hoop(12, 18, Vector3(10.6, 7.4, 3), Vector3(0.6, 2.0, 0), 1.0, "brass", "brass")
			k.ink("gold")
			k.line([[1.6, 17, 1], [4, 24, 3], [12, 27, 4], [20, 25, 3], [22.6, 18, 1]], 0.7, 0.0, {"curve": 2})
			k.ink("silver")
			k.line([[7, 4], [11, 5], [14, 9], [15, 15]], 1.3, 5.0, {"curve": 2})
			k.line([[1, 18.6], [8, 16.6], [16, 16], [23, 16]], 1.2, 5.0, {"curve": 2})
			for f in 5:
				k.line([[13.4 + f * 0.3, 8 + f * 1.1, 4.8], [20 - f * 0.4, 5.4 + f * 1.5, 5.2], [27 - f * 1.6, 1.4 + f * 2.2, 4.8]], 0.75, 0.0, {"curve": 2})
			for f in 4:
				k.line([[14, 10 + f * 1.4, 4.6], [8, 11.6 + f * 1.3, 5], [4 - f * 0.4, 14 + f * 1.1, 4.4]], 0.7, 0.0, {"curve": 2})
		177:
			k.turn(16, 17, Vector3(0, 0, 24))
			k.hoop(16, 17.4, Vector3(10.8, 8.4, 0), Vector3(0.6, -1.4, 4.4), 1.3, "steel", "iron")
			k.ink("silver")
			k.torus(16.4, 16.4, 10.6, 1.4, 1.6, 8.6, {"z": 4.6})
			k.pop()
			k.ink("dark")
			k.rock(5, 10, Vector3(4.6, 7, 4), 0, 0.2, 3)
			k.rock(4, 20, Vector3(2.8, 4.4, 3), 0, 0.2, 5)
			k.ink("iron")
			k.ball(11.6, 5.4, 3.8, 3.4, 3.4, 2.0)
			k.ball(22, 5.2, 3.2, 3.0, 3.0, 1.6)
			k.ink("silver")
			k.loft([[14, 0.8, 1.2, 1.4, 5], [16, 3, 1.8, 2, 6], [17.4, 7.6, 2.6, 2, 6], [18, 10, 3.6, 2, 5]], {"level": true, "curve": 2})
			k.line([[7.4, 6, 4], [8.4, 2.4, 4.6], [11.6, 1, 5], [15.4, 1.6, 5.6]], 1.0, 0.0, {"curve": 3})
			k.line([[17, 3, 6], [20.4, 1.6, 5], [24, 2.6, 4], [25.4, 6, 3]], 0.9, 0.0, {"curve": 3})
			k.line([[1.6, 13.6, 3], [2, 10.6, 3.6], [4.6, 9, 4]], 1.0, 0.0, {"curve": 2})
		179:
			k.turn(14, 14, Vector3(0, 0, 38))
			for t in 9:
				k.ink("gold" if t % 3 != 1 else "brass")
				k.torus(14, 9.0 + t * 1.25, 10.2, 0.75, 1.1, 7.6, {"seg": 28, "sides": 5, "z": -4.0 + t})
			k.hoop(14, 19, Vector3(9.0, 6.6, 0), Vector3(0, -1.0, 4.4), 0.6, "brass", "brass")
			k.ink("gold")
			k.torus(14, 19.0, 9.8, 1.2, 1.4, 7.4, {"seg": 28, "z": 5.0})
			k.pop()
		180:
			k.ink("gold")
			k.chain([[10, 11], [5, 9.4], [3.4, 5.4], [6, 2.2], [12, 1.0], [17, 2.4], [19, 6], [16, 9], [10, 11], [4, 14], [1.4, 19], [2, 24], [6, 26.4]], 0.85, 0.0, 1.55)
			k.chain([[16, 9], [21, 10.6], [24.6, 13], [26.6, 17], [25, 20.4]], 0.85, 0.0, 1.55)
			k.turn(16, 21, Vector3(20, -28, 0))
			k.ink("darkwood/grain", 1.3)
			k.box(16, 22.6, 17, 6.4, 9)
			k.turn(16, 19.4, Vector3(0, 0, 90))
			k.loft([[16, 10.9, 3.4, 4.5], [16, 27.9, 3.4, 4.5]], {"level": true, "sides": 14})
			k.pop()
			k.ink("gold")
			for x: float in [7.6, 13.2, 18.8, 24.4]:
				k.line([[x, 25.8, 4.7], [x, 19.6, 4.8], [x, 17.2, 3.6], [x, 15.8, 0], [x, 17.2, -3.6], [x, 19.6, -4.8]], 0.75)
			for y: float in [19.4, 25.8]:
				k.line([[7.6, y, 4.8], [24.4, y, 4.8], [24.4, y, -4.8], [7.6, y, -4.8], [7.6, y, 4.8]], 0.7)
			k.pop()
		181:
			k.hoop(13.8, 13.6, Vector3(12.4, 7.0, -7), Vector3(0, 4.0, 0), 0.9, "brass", "gold")
			k.ink("gold")
			k.torus(13.8, 17.4, 12.4, 0.8, 0.9, 7.0, {"seg": 28})
			k.line([[1.4, 10.4, 0], [4, 5, 4], [13.8, 1.8, 7.4], [23.6, 5, 4], [26.2, 10.4, 0]], 0.8, 0.0, {"curve": 3})
			for m in 2:
				k.mirror(13.8, m == 1)
				k.torus(20.6, 7.6, 2.4, 0.7, 0.8, -1.0, {"seg": 14, "sides": 6, "z": 6.6})
				k.studs([[20.6, 7.6, 6.6]], 0.9, 0.0, "gold")
				k.line([[14, 6, 8], [16.6, 9.4, 7.6], [18, 7, 7.2]], 0.6)
				k.pop()
			k.studs([[13.8, 4, 8]], 1.1, 0.0, "white")
			k.studs([[13.4, 23.6, -6.2]], 1.3, 0.0, "white")
		183:
			for t in 4:
				k.ink("gold" if t % 2 == 0 else "brass")
				k.torus(14.6 - t * 0.3, 12.4 + t * 1.8, 11.2 + t * 0.3, 1.1, 1.3, 8.8 + t * 0.2, {"seg": 28, "sides": 6, "z": -t * 1.2})
			k.ink("sapphire", 0.8)
			for p: Array in [[5.6, 20], [9.6, 22.6], [6, 23]]:
				k.gem(p[0], p[1], 1.9, 3.0, 1.9, 5)
			k.ink("white")
			k.gem(8.6, 20, 2.0, 3.6, 2.0, 5)
		184:
			for t: Array in [["red/wrap", 1.35, 11.4, 1.8, 0.0], ["orange/wrap", 1.35, 9.2, 1.5, 1.4], ["red/wrap", 1.2, 7.4, 1.4, 0.4]]:
				k.turn(13.6, 13.6, Vector3(0, 0, -22))
				k.ink(t[0], t[1])
				k.torus(13.6, 13.6, t[2], t[3], 2.2, t[2] - 2.2, {"seg": 28, "sides": 7, "z": t[4]})
				k.pop()
			k.studs([[7, 4.4], [6, 7.4], [17.4, 5.4], [19.6, 8.6], [3, 19.4], [11, 23.6], [16, 24.4], [10, 6.4]], 0.6, 2.6, "white")
		186:
			k.ink("gold")
			k.loft([[7, 5, 2.0, 2.4], [3.4, 13, 2.0, 2.4], [5, 21.4, 2.0, 2.4], [13, 25.4, 2.0, 2.4], [20.4, 20.6, 2.0, 2.4], [23.6, 12, 2.2, 2.6], [22, 8.4, 2.4, 3], [13.4, 3.8, 2.4, 3]], {"closed": true, "sides": 8})
			k.ink("brass")
			k.line([[8, 8, 2.4], [6, 14, 2.4], [8, 20, 2.4], [13, 22.6, 2.4]], 0.6, 0.0, {"curve": 2})
			k.turn(18, 5.4, Vector3(0, 0, -30))
			k.ink("blue", 1.2)
			k.box(18, 5, 11.6, 5.4, 5.6)
			k.ink("white")
			for y: float in [3.8, 6.0]:
				k.line([[13, y, 2.9], [23, y, 2.9]], 0.45)
			k.pop()
		# ---- scrolls, papers, books
		1, 230:      # 230: that of Town Portal, with a blue ribbon (owner, 2026-12-27)
			k.ink("grey", 1.25)
			k.loft([[4.4, 23, 3.0, 3.0], [21, 4.6, 3.2, 3.2]], {"sides": 12})
			k.ink("white")
			k.ball(4.4, 23, 2.6, 2.6, 2.6)
			k.ink("pit")
			k.line([[21.4, 1.8, 2.8], [23.4, 3.6, 2.8], [22, 5.6, 3.0], [20.6, 4.4, 3.2], [21.8, 3.6, 3.2]], 0.45, 0.0, {"curve": 2})
			k.ink("rose" if i == 1 else "blue", 1.0 if i == 1 else 1.2)
			k.line([[8, 14.6, 2], [11.4, 17, 4], [15, 18.6, 3], [17.4, 16, 1.6]], 0.9, 0.0, {"curve": 2})
			k.line([[7, 6.4, 3.4], [8.6, 11.6, 4], [5, 12, 3.4], [0.6, 14.6, 3]], 0.8, 0.0, {"curve": 2})
			k.line([[8.6, 11.6, 4], [11.4, 10.6, 4], [10, 13.4, 4], [8.6, 11.6, 4]], 0.8, 0.0, {"curve": 2})
			k.line([[8.6, 12, 4], [4, 17.6, 3], [6.4, 18.6, 3]], 0.8, 0.0, {"curve": 2})
			k.line([[7, 6.4, 3.4], [9, 8.4, 3.6], [8.6, 11.6, 4]], 0.8)
		189, 190, 191, 192:
			var cut: Array = {
				189: [[3, 5.4], [10, 5], [17, 4.6], [22, 9], [22.6, 18], [20.4, 25.4], [14, 24.4], [10, 21], [8, 13]],
				190: [[4, 1.2], [9, 3], [15, 5], [19, 12], [23.6, 20.6], [14, 22], [11, 27.4], [8.6, 24], [9, 15], [8.4, 8]],
				191: [[5, 12], [13, 11], [17, 10], [20, 6.4], [25, 11], [27.4, 18.6], [18, 19], [8, 20], [3, 24.4], [1.4, 18]],
				192: [[1.4, 1.6], [10, 2.4], [20, 1.4], [22, 9], [25.4, 16], [25.6, 25], [14, 26], [5, 25.4], [5, 16], [3, 8]],
			}[i]
			k.ink("paper/script", 0.85)
			k.plate(cut, 1.0, -0.5)
		96:
			k.ink("paper/script", 1.0)
			k.plate([[9, 9], [16, 11], [26, 10], [39, 7], [39, 36], [28, 37], [18, 38], [9, 37]], 1.0, -0.5)
			k.ink("paper", 1.2)
			k.loft([[7, 8, 3.6, 3.6], [6.6, 42, 3.6, 3.6]], {"level": true, "sides": 12})
			k.loft([[43, 4, 3.8, 3.8], [42.6, 38, 3.8, 3.8]], {"level": true, "sides": 12})
			k.ink("pit")
			k.ball(43.4, 4.4, 2.0, 1.0, 1.6, 2.2)
			k.ink("maroon", 0.8)
			k.ball(15, 23, 3.4, 5.6, 0.6, 0.6)
			k.ball(16.4, 32, 2.2, 1.6, 0.6, 0.6)
			for l: Array in [[21, 13, 37, 10], [21, 13, 21, 36], [21, 24, 37, 10], [21, 36, 36, 17], [21, 18, 36, 33], [28, 12, 28, 36], [21, 30, 36, 24], [37, 10, 36, 33]]:
				k.line([[l[0], l[1]], [l[2], l[3]]], 0.45, 0.7)
			k.studs([[21, 13], [33, 17], [32, 24], [21, 33], [37, 10]], 0.8, 0.8, "bone")
		86:
			book(k, 86, 28, 33, 6, "black")
			k.ink("iron")
			for y: float in [16.0, 20.0, 36.0]:
				k.line([[16, y, 3.2], [40, y, 3.2]], 0.7)
			k.line([[38, 12, 3.2], [38, 40, 3.2]], 0.5)
			k.ink("red")
			k.plate([[23, 42], [27, 42], [27, 50], [25, 48.6], [23, 50]], 0.5, 0)
			k.pop()
		87:
			book(k, 87, 25, 28, 7, "maroon/leather")
			k.ink("rose", 0.9)
			k.plate([[17.6, 14], [39, 14], [39, 38], [17.6, 38]], 0.5, 3.4)
			k.ink("maroon/engraved")
			k.plate([[20, 17], [36.6, 17], [36.6, 35], [20, 35]], 0.4, 3.8)
			k.ink("steel")
			for y: float in [15.0, 36.6]:
				k.plate([[14.6, y - 3], [20, y - 3], [18, y], [20, y + 3], [14.6, y + 3]], 1.0, 3.6)
				k.ball(15.6, y, 1.6, 3.2, 4.4, 0)
			k.studs([[38, 15], [38, 37]], 1.2, 4.0, "steel")
			k.ink("blue")
			k.plate([[33, 39], [36, 39], [36, 46], [33, 46]], 0.5, 0)
			k.pop()
		88:
			book(k, 88, 34, 32, 8, "blue/leather", 0.72)
			k.ink("blue/leather", 0.85)
			k.plate([[13, 12], [44, 12], [44, 24], [13, 24]], 0.5, 3.8)
			k.ink("bluesteel")
			for x in 9:
				k.line([[17 + x * 2.6, 17, 4.6], [17 + x * 2.6 + (x % 3) * 0.7, 19.6, 4.6]], 0.55)
			k.line([[13, 25, 4.2], [44, 25, 4.2]], 0.5)
			k.ink("gold", 0.85)
			for s: float in [-1.0, 1.0]:
				k.plate([[45.6, 26 + s * 16.4], [45.6, 26 + s * 8], [37, 26 + s * 16.4]], 1.0, 3.8)
				k.plate([[45.6, 26 + s * 16.4], [45.6, 26 + s * 8], [37, 26 + s * 16.4]], 1.0, -4.8)
			k.ink("rose")
			k.plate([[28, 42], [31.6, 42], [31.6, 51], [30, 49], [28, 51]], 0.5, 0)
			k.pop()
		97:
			book(k, 97, 32, 30, 9, "maroon/leather", 0.55)
			k.ink("rose", 0.9)
			k.plate([[13, 12], [43.6, 12], [43.6, 16.6], [13, 16.6]], 0.6, 4.3)
			k.ink("bone")
			k.line([[13, 11.6, 4.7], [43.6, 11.6, 4.7]], 0.9)
			# worn gilding: leaves at the back, a worked panel, one patch by the far edge
			k.ink("brass/engraved", 0.9)
			k.plate([[13, 13], [19, 12.4], [22, 16], [20, 20], [22, 24], [18, 28], [15, 25], [13, 27]], 0.7, 4.3)
			k.plate([[25, 20], [30, 19], [36, 21], [35, 25], [36.4, 30], [29, 29], [25, 30.6], [26, 25]], 0.7, 4.3)
			k.plate([[38, 31], [42, 30], [43, 34], [40, 36.6], [37.6, 34.6]], 0.7, 4.3)
			k.ink("orange", 0.6)
			for p: Array in [[39, 21, 1.6], [23, 34, 1.4], [32, 35, 1.8], [41, 26, 1.2]]:
				k.ball(p[0], p[1], p[2], p[2] * 0.8, 0.5, 4.5, 6)
			k.ink("maroon", 0.45)
			k.line([[13, 38, 4.6], [43.6, 38, 4.6]], 0.8)
			k.pop()
		229:      # the Warlock's five (plan item 105): black leather, a burning eye, a chain round it
			book(k, 229, 31, 35, 8, "black/leather", 1.1)
			k.ink("maroon/leather", 0.8)
			for s: float in [-1.0, 1.0]:
				k.plate([[16, 11.5], [41, 11.5], [41, 40.5], [16, 40.5]], 0.5, 3.9 if s > 0.0 else -4.4)
			k.ink("iron")
			for x: float in [13.6, 42.4]:
				for y: float in [9.6, 42.4]:
					k.ball(x, y, 2.4, 2.4, 1.0, 4.2, 6)
			_chain(k, 28, 26, 16.2, 0.0)
			_chain(k, 28, 26, 18.2, 90.0)
			k.ink("iron", 0.8)
			k.ball(28, 26, 7.4, 6.6, 1.6, 5.0, 14)
			k.ink("red", 0.9)
			k.ball(28, 26, 5.6, 3.8, 1.4, 6.0, 12)
			k.ink("orange", 1.5)
			k.ball(28, 26, 2.5, 3.0, 1.0, 7.0, 8)
			k.ink("pit")
			k.ball(28, 26, 0.7, 2.4, 0.6, 7.9, 6)
			k.pop()
		# ---- Hellfire runes: cut stones with signs
		193:
			k.solid([[1, 14, 0], [24, 0.4, 0], [24, 27.6, 0], [17, 15, 9]], [[[0, 1, 3], "orange/engraved", 1.5], [[1, 2, 3], "orange/engraved", 0.6], [[0, 3, 2], "orange/engraved", 1.05], [[0, 2, 1], "brown", 1.0]])
			k.ink("pit")
			k.line([[1, 14, 0.4], [17, 15, 9.2]], 0.5)
			k.line([[24, 0.6, 0.4], [17, 15, 9.2]], 0.4)
			k.line([[24, 27.4, 0.4], [17, 15, 9.2]], 0.4)
		194:
			k.solid([[0.4, 14.6, 0], [6, 2, 0], [22, 2, 0], [27.6, 14.6, 0], [22, 26.6, 0], [6, 26.6, 0], [15, 14.8, 9]],
				[[[0, 1, 2, 6], "rose/engraved", 1.45], [[2, 3, 4, 6], "rose/engraved", 0.75], [[4, 5, 0, 6], "rose/engraved", 0.95], [[5, 4, 3, 2, 1, 0], "maroon", 1.0]])
			k.ink("pit")
			for p: Array in [[0.4, 14.6], [22, 2], [22, 26.6]]:
				k.line([[p[0], p[1], 0.3], [15, 14.8, 9.2]], 0.45)
		195:
			k.solid([[0.6, 14, 4], [20.4, 1.6, 4], [20.4, 26, 4], [6, 0.8, -2], [27.6, 14, -2], [7, 27, -2]],
				[[[0, 1, 2], "blue/engraved", 0.85], [[0, 3, 1], "blue/engraved", 1.5], [[1, 4, 2], "blue/engraved", 0.6], [[2, 5, 0], "blue/engraved", 0.75], [[3, 0, 5, 2, 4, 1], "navy", 1.0]])
			k.ink("gold")
			k.line([[0.8, 14, 5], [20.4, 1.6, 5], [20.4, 26.4, 5], [0.8, 14, 5]], 0.9)
			k.line([[0.8, 14, 4.4], [6, 1, -1], [20.4, 1.2, 4.4]], 0.7)
			k.ink("brass")
			k.line([[20.4, 1.6, 4], [27.4, 14, -1], [20.6, 26.4, 4], [7, 27, -1], [0.8, 14, 4]], 0.6)
		196:
			_gemstone(k, [[[5, 4], [12, 5], [14, 12], [8, 17.4], [1, 12]], [[12, 5], [16, 0.6], [24, 3], [26, 10], [14, 12]], [[14, 12], [26, 10], [27.4, 16], [22, 25], [15, 19]], [[8, 17.4], [14, 12], [15, 19], [18, 27.4], [8, 26]], [[5, 4], [8, 1], [16, 0.6], [12, 5]], [[1, 12], [8, 17.4], [8, 26], [2, 20]], [[15, 19], [22, 25], [18, 27.4]]], "brass", [2.0, 0.75, 0.9, 1.0, 1.4, 0.8, 0.7], Vector2(12.6, 12.4))
		197:
			_gemstone(k, [[[12.6, 0.6], [19, 8], [11, 14], [4.6, 6]], [[12.6, 0.6], [19, 2], [25, 7], [19, 8]], [[4.6, 6], [11, 14], [7, 22], [1, 16]], [[11, 14], [19, 8], [24, 16], [18, 21]], [[7, 22], [11, 14], [18, 21], [15, 27], [9, 26]], [[19, 8], [25, 7], [27.4, 14], [24, 16]], [[24, 16], [27.4, 14], [25, 22], [15, 27], [18, 21]], [[7, 22], [9, 26], [3, 21], [1, 16]]], "silver", [1.25, 0.5, 0.95, 0.42, 0.55, 0.45, 0.36, 0.7], Vector2(13, 13))
		# ---- gold
		4:
			coins(k, [[14.8, 10.8], [6.8, 15.2], [20, 15.2]])
		5:
			coins(k, [[21, 6], [7, 8.4], [15.6, 8.6], [6.6, 13.4], [21, 13.2], [15.4, 17.6]])
		6:
			coins(k, [[6.6, 6.6], [14, 7], [21.6, 8.6], [5, 12.6], [13.6, 12.6], [22, 14.2], [10, 16.4], [17.6, 18.8]])
		# ---- stones, ears and the rest
		25:
			k.ink("ruby", 0.6)
			k.plate([[1.4, 10], [5, 4], [10, 1], [18, 1], [23, 5], [25.4, 9.4], [20, 16], [14, 25.6], [12.6, 25.6], [6, 17]], 4.0, -2)
			k.solid([[5, 6, 2], [9, 2, 2], [18, 2, 2], [23, 7, 2], [19, 11, 5], [10, 10, 5], [6, 16, 2], [20, 16, 2], [13.4, 25, 1], [24.6, 9.6, 1.6], [2, 10, 1.6]],
				[[[0, 1, 5], "ruby", 0.75], [[1, 2, 4, 5], "ruby", 0.62], [[2, 3, 4], "ruby", 1.0], [[4, 3, 9, 7], "ruby", 1.15], [[5, 4, 7, 6], "ruby", 0.85], [[6, 7, 8], "ruby", 0.35], [[0, 5, 6, 10], "ruby", 0.55]])
			k.paint(Color(0.95, 0.30, 0.30), 0.0, 0.1)
			for l: Array in [[5, 6, 10, 10], [10, 10, 19, 11], [19, 11, 23, 7], [10, 10, 6, 16], [19, 11, 20.6, 15.6], [6, 16.6, 20, 16.4]]:
				k.line([[l[0], l[1], 5.0 if l[1] in [10, 11] else 2.6], [l[2], l[3], 5.0 if l[3] in [10, 11] else 2.6]], 0.42)
		19:
			ear(k, 13.4, 10.4, 7.6, 10.4, 4, "darkwood/leather", 1.1)
			k.ink("silver")
			k.torus(13.6, 22.6, 1.7, 0.7, 0.8, 2.4, {"seg": 12, "z": 1.6})
		20:
			ear(k, 13.8, 12.8, 7.2, 12.4, 4, "bone/leather", 0.78)
		21:
			ear(k, 14.6, 11.6, 6.6, 11.0, -44, "wood/leather", 1.05)
			k.ink("gold")
			k.torus(9.4, 20, 1.6, 0.7, 0.8, -1.0, {"seg": 10, "z": 1.6})
		40:
			k.turn(13.6, 13, Vector3(0, 0, 20))
			k.paint(Color(0.42, 0.05, 0.05), 0.0, 0.35, "leather")
			k.ball(13.6, 13, 13.4, 8.6, 7.6, 0.0, 16)
			k.pop()
			k.studs([[9.6, 11.6], [7.4, 16.4], [10, 17], [15, 13.4], [16.6, 17], [18.6, 11]], 0.5, 7.2, "rose")
		187:
			k.ink("blue", 1.05)
			k.ball(13.6, 12.6, 9.8, 8.8, 9.8, 0.0, 18)
			k.ink("white")
			k.ball(9.8, 10, 1.8, 1.8, 1.0, 7.6, 8)
			k.ink("gold")
			k.loft([[13.6, 0.2, 0.9, 0.9], [13.6, 4.4, 1.2, 1.2]], {"level": true})
			k.torus(13.6, 21, 7, 1.2, 4, 1.2, {"seg": 18})
			for l: Array in [[7, 21, 3.4, 27.2, 2], [13.6, 21.6, 13.6, 28, 6], [20, 21, 24.4, 27.2, 2]]:
				k.spike(l[0], l[1], l[2], l[3], 1.9, l[4], l[4])
		188:
			k.ink("wood/leather", 1.45)
			k.ball(13.6, 17, 6.2, 7.4, 5.4)
			k.ball(13.6, 6.6, 5.6, 5.2, 5)
			k.ball(13.8, 9, 2.8, 2.4, 2, 4)
			for m in 2:
				k.mirror(13.6, m == 1)
				k.ball(19.8, 3, 2.8, 2.8, 1.8)
				k.loft([[18, 14.6, 2.4, 2.4], [23, 12.6, 2.8, 2.6], [25, 11.8, 1.6, 1.6]], {"curve": 2})
				k.loft([[17, 22.4, 2.8, 2.8, 1], [22, 23.4, 3.6, 3.4, 2], [24.6, 23.4, 2.4, 2.4, 2]], {"curve": 2})
				k.studs([[16, 5.6]], 0.7, 4.4, "pit")
				k.ink("darkwood")
				k.ball(19.8, 3.2, 1.5, 1.5, 0.8, 1.4)
				k.ink("wood/leather", 1.45)
				k.pop()
			k.studs([[13.7, 8]], 0.8, 5.8, "pit")
			k.ink("darkwood")
			k.line([[13.6, 12, 4.6], [13.6, 22, 4.8]], 0.3)
		89:
			k.paint(Color(0.055, 0.055, 0.06), 0.0, 0.75, "leather")
			k.turn(28, 19, Vector3(0, 0, 19))
			k.loft([[28, 9, 6, 6], [28, 12, 11, 10], [28, 17, 17, 14], [28, 21, 24, 17], [28, 23, 23, 16]], {"level": true, "sides": 18, "curve": 2})
			k.ink("pit")
			k.ball(28, 23, 20, 2.4, 14, 1)
			k.pop()
			k.ink("pit")
			k.ball(25, 12.6, 3.0, 1.8, 1.4, 10.4)
			k.paint(Color(0.055, 0.055, 0.06), 0.0, 0.75, "leather")
			k.loft([[28, 22, 2.6, 2.6], [28, 40, 2.0, 2.0], [28, 46, 3.0, 3.0], [28, 48, 4.2, 3.6]], {"level": true, "curve": 2})
		76:
			k.ink("dark/leather", 0.75)
			k.rock(27, 26, Vector3(21, 21, 13), 0, 0.26, 11, 11, 18)
			for b: Array in [[13, 17, 9, 9, 6, 5], [29, 9, 10, 8, 7, 4], [41, 20, 9, 9, 7, 4], [44, 33, 7, 9, 6, 2], [13, 34, 9, 9, 8, 3], [25, 42, 10, 8, 8, 3], [26, 23, 9, 11, 7, 9], [35, 32, 8, 8, 7, 7]]:
				k.rock(b[0], b[1], Vector3(b[2], b[3], b[4]), b[5], 0.34, int(b[0] * 7 + b[1]), 5, 9)
			k.studs([[13, 12, 10.4], [23, 6, 9], [26, 14, 14.6], [36, 22, 12], [31, 31, 14], [43, 33, 7.6], [48, 25, 6], [21, 44, 10], [10, 24, 9], [33, 9, 11]], 0.7, 0.0, "silver")
		126:
			k.ink("wood", 0.95)
			k.box(10, 38, 5.6, 64, 5.4)
			k.box(25, 16.4, 50, 6.4, 5.4)
			for t: Array in [[7.8, 70, 73, 1.6], [10.4, 70, 76.6, 1.4], [12.2, 69, 71, 1.0]]:
				k.spike(t[0], t[1], t[0], t[2], t[3])
			k.ink("rope")
			for d: float in [-1.0, 1.0]:
				k.line([[10 - 5, 16.4 - d * 5, 3], [10 + 5, 16.4 + d * 5, 3.4]], 1.1)
				k.line([[10 - 5, 14.4 - d * 5, 3], [10 + 5, 18.4 + d * 5, 3.4]], 0.8)
			k.ink("steel")
			k.chain([[22.6, 19], [22.6, 29]], 1.1, 1.0, 2.6)
			k.chain([[39.4, 19], [39.4, 29]], 1.1, 1.0, 2.6)
			k.ink("darkwood", 1.15)
			k.plate([[17.4, 26], [44.6, 26], [44.6, 36], [41, 46], [35, 52], [31, 53.6], [27, 52], [21, 46], [17.4, 36]], 3, -1.5)
			k.ink("gold")
			k.ball(31, 38.4, 6.2, 6.2, 2.4, 1.6, 8)
			for a in 4:
				var d := Vector2.from_angle(a * PI * 0.5)
				k.spike(31 + d.x * 5, 38.4 + d.y * 5, 31 + d.x * 10.4, 38.4 + d.y * 10.6, 2.6, 2.4, 2)
			for a in 8:
				var d := Vector2.from_angle((a + 0.5) * PI * 0.25)
				k.spike(31 + d.x * 9, 38.4 + d.y * 9, 31 + d.x * 12.4, 38.4 + d.y * 12.4, 1.0, 2, 2)
		140:
			k.ink("dark/engraved", 0.9)
			k.box(29.6, 42.6, 25, 15, 13)
			k.ink("dark", 0.9)
			k.loft([[18, 42, 4.6, 4.6], [11, 39.4, 3.2, 3.6], [1, 35, 1.0, 1.4]], {"curve": 3})
			k.box(43.6, 38.6, 5, 3.6, 6)
			k.plate([[45, 36], [55, 36], [50, 41.6], [45, 41.6]], 6, -3)
			k.ink("black")
			k.loft([[29.6, 50, 11, 6], [29.6, 53, 8, 5]], {"level": true})
			k.ink("dark", 0.8)
			k.box(29.4, 54, 32, 1.8, 14)
			k.ink("iron")
			k.line([[17.6, 35.4, 6.6], [41.6, 35.4, 6.6]], 0.5)
		198:
			k.ink("dark/leather", 0.95)
			k.loft([[4, 44, 3.6, 4], [16, 41, 4.8, 5], [30, 44.6, 4.2, 5], [50, 45, 4.0, 4]], {"curve": 3})
			k.loft([[51, 44, 3.4, 4], [40, 41.6, 4.4, 5], [22, 46, 3.4, 4], [6, 46, 3, 4]], {"curve": 3})
			k.loft([[6, 32, 4.4, 4], [12, 34, 5.0, 5], [22, 32, 6, 6]], {"curve": 2})
			k.loft([[48, 34, 4.4, 4], [42, 36, 5.0, 5], [34, 33, 6, 6]], {"curve": 2})
			k.loft([[28, 18, 7, 6, 4], [28, 25, 9.4, 8, 5], [28, 31, 6.4, 7, 7], [28, 37, 4.6, 5, 8]], {"level": true, "curve": 2, "sides": 12})
			k.ink("grey")
			k.ball(28, 33.6, 5.4, 4.0, 3.4, 11.4)
			k.studs([[26, 34, 14.4], [30.4, 34, 14.4]], 1.1, 0.0, "pit")
			k.ink("maroon")
			k.line([[24.6, 37.4, 12.6], [28, 38.4, 13.6], [31.6, 37.4, 12.6]], 0.8)
			for m in 2:
				k.mirror(28, m == 1)
				k.ink("dark/leather", 1.1)
				k.loft([[34, 18, 2.4, 2, 4], [39, 12, 3.0, 2, 4], [42.6, 6, 0.4, 0.6, 3]], {"curve": 3})
				k.ink("grey", 0.9)
				k.ball(35, 25.4, 2.6, 2.6, 1.6, 10.4)
				k.studs([[35, 25.6]], 1.5, 11.6, "pit")
				k.pop()
			k.ink("black")
			for f in 6:
				k.spike(25 + f * 1.3, 18, 24 + f * 1.8, 9.6 + absf(f - 2.6), 1.6, 5, 5)
			k.line([[46, 30], [49, 26], [51, 19]], 1.2, 0.0, {"curve": 2})
			for f in 4:
				k.spike(48.6 + f * 0.6, 28 - f * 3.0, 53, 24 - f * 2.4, 1.2)
		199:
			k.paint(Color(0.33, 0.14, 0.06), 0.0, 0.6, "leather")
			k.loft([[7, 41, 4.0, 4], [18, 40.6, 5.0, 6], [36, 41, 5.0, 6], [48, 42, 4.0, 4]], {"curve": 3})
			k.loft([[47, 39, 3.6, 4, -3], [30, 37, 5.0, 5, -3], [12, 38, 3.4, 4, -3]], {"curve": 2})
			k.loft([[7, 31, 3.4, 4, 2], [14, 31, 4.6, 5, 3], [26, 29, 6.4, 6, 3], [38, 30, 6.0, 6, 1], [44, 34, 4.0, 4, 0]], {"curve": 3})
			k.loft([[8, 32, 2.0, 3, 5], [20, 34, 2.6, 3, 7], [34, 36, 2.6, 3, 6]], {"curve": 2})
			k.studs([[30, 28.4]], 1.5, 8.6, "pit")
			k.ink("black")
			k.loft([[40, 32, 4, 4], [47, 29, 5.4, 5], [51, 30, 3, 3]], {"curve": 2})
			k.ink("bone/leather", 0.6)
			k.loft([[32, 24, 3.0, 3, 4], [40, 21, 3.0, 3, 4], [47, 16, 2.6, 2.6, 4], [50, 7, 1.8, 1.8, 4]], {"curve": 3})
			k.loft([[40, 21, 2.2, 2.2, 4], [38.6, 16, 1.8, 1.8, 4], [39, 12, 1.2, 1.2, 4]], {"curve": 2})
			k.loft([[34, 23, 2.2, 2.2, 4], [31, 20.6, 1.6, 1.6, 4], [30, 19, 1.0, 1.0, 4]], {"curve": 2})
		_:
			return null
	return k


## A cut stone seen from the front: faces in the picture's plane, domed about its middle.
static func _gemstone(k: Kit, faces: Array, ink: String, shades: Array, mid: Vector2) -> void:
	var pts: Array = []
	var list: Array = []
	for f in faces.size():
		var ids: Array = []
		for p: Array in faces[f]:
			var d := Vector2(p[0], p[1]).distance_to(mid) / 14.4
			ids.append(pts.size())
			pts.append([p[0], p[1], 9.0 * sqrt(maxf(0.0, 1.0 - d * d))])
		list.append([ids, ink + "/engraved", shades[f]])
	k.solid(pts, list)
	k.ink("black")
	k.ball(mid.x + 0.8, mid.y + 1.2, 11.6, 11.8, 7.0, -3.4, 12)
	k.ink("pit")
	for f in list:
		var n: int = f[0].size()
		for e in n:
			k.line([pts[f[0][e]], pts[f[0][(e + 1) % n]]], 0.3, 0.0, {"sides": 4})
