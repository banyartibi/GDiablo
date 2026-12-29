extends RefCounted

## The touch HUD's own small pictures, drawn as shapes so they are sharp at every size (Rule #12: nothing from the MPQs).

const STEEL := Color("dfe3e8")
const STEEL_DARK := Color("8d949e")
const BRASS := Color("d9a95c")
const BRASS_DARK := Color("8a622c")
const LEATHER := Color("a5713d")
const LEATHER_DARK := Color("6b4524")
const STONE := Color("b9b2a4")
const STONE_DARK := Color("6f695e")


## `unit` is the glyph's half size.
static func draw(on: CanvasItem, glyph: String, at: Vector2, unit: float, dim := 1.0) -> void:
	on.draw_set_transform(at + Vector2(0.05, 0.07) * unit, 0.0, Vector2.ONE * unit)
	_shapes(on, glyph, dim, true)
	on.draw_set_transform(at, 0.0, Vector2.ONE * unit)
	_shapes(on, glyph, dim, false)
	on.draw_set_transform(Vector2.ZERO)


## `shadow`: the same shapes in black, below it.
static func _shapes(on: CanvasItem, glyph: String, dim: float, shadow: bool) -> void:
	var fill := func(points: Array, c: Color) -> void:
		on.draw_colored_polygon(PackedVector2Array(points), Color(0, 0, 0, 0.5 * dim) if shadow else Color(c, dim))
	match glyph:
		"sword":
			var along := Vector2(1, -1).normalized()
			var side := along.orthogonal()
			var tip := along * 1.12
			var neck := along * -0.42
			fill.call([tip, along * 0.90 + side * 0.13, neck + side * 0.13, neck], STEEL)
			fill.call([tip, neck, neck - side * 0.13, along * 0.90 - side * 0.13], STEEL_DARK)
			fill.call([neck + side * 0.44, neck + side * 0.44 - along * 0.14, neck - side * 0.44 - along * 0.14, neck - side * 0.44], BRASS)
			fill.call([neck - along * 0.14 + side * 0.075, neck - along * 0.58 + side * 0.075, neck - along * 0.58 - side * 0.075, neck - along * 0.14 - side * 0.075], LEATHER_DARK)
			var pommel := neck - along * 0.66
			fill.call([pommel + along * 0.12, pommel + side * 0.12, pommel - along * 0.12, pommel - side * 0.12], BRASS)
		"bubble":
			var body := _rounded(Rect2(-0.95, -0.80, 1.9, 1.25), 0.36)
			fill.call(body, Color("efe3c6"))
			fill.call([Vector2(-0.50, 0.40), Vector2(-0.02, 0.40), Vector2(-0.58, 0.95)], Color("efe3c6"))
			if not shadow:
				for x in [-0.45, 0.0, 0.45]:
					on.draw_circle(Vector2(x, -0.17), 0.115, Color(0.25, 0.17, 0.10))
		"door":
			fill.call(_arch(0.74, 0.98), STONE)
			if not shadow:
				fill.call(_arch(0.55, 0.80), Color(0.07, 0.05, 0.04))
				fill.call([Vector2(-0.55, -0.32), Vector2(-0.42, -0.66), Vector2(0.10, -0.42), Vector2(0.10, 0.98), Vector2(-0.55, 0.86)], LEATHER)
				for y in [-0.12, 0.50]:
					fill.call([Vector2(-0.55, y), Vector2(0.10, y + 0.05), Vector2(0.10, y + 0.17), Vector2(-0.55, y + 0.11)], STONE_DARK)
				on.draw_circle(Vector2(-0.02, 0.30), 0.065, BRASS)
		"bag":
			fill.call(_pouch(), LEATHER)
			fill.call([Vector2(-0.34, -0.50), Vector2(-0.46, -0.98), Vector2(-0.12, -0.78), Vector2(0.10, -1.0), Vector2(0.22, -0.78), Vector2(0.48, -0.94), Vector2(0.34, -0.50)], LEATHER)
			if not shadow:
				fill.call([Vector2(-0.40, -0.54), Vector2(0.40, -0.54), Vector2(0.38, -0.36), Vector2(-0.38, -0.36)], BRASS)
				fill.call([Vector2(0, -0.12), Vector2(0.36, 0.28), Vector2(0.14, 0.28), Vector2(0.14, 0.66), Vector2(-0.14, 0.66), Vector2(-0.14, 0.28), Vector2(-0.36, 0.28)], Color("f0dcae"))
		"menu":
			for y in [-0.62, 0.0, 0.62]:
				fill.call(_rounded(Rect2(-0.82, y - 0.13, 1.64, 0.26), 0.12), Color("e9c98a"))
		"hero":
			var shoulders := []
			for i in 13:
				shoulders.append(Vector2(0, 0.96) + Vector2.from_angle(PI + PI / 12.0 * i) * Vector2(0.88, 0.80))
			fill.call(shoulders, LEATHER)
			var helm := [Vector2(0.44, 0.10), Vector2(0.20, 0.34), Vector2(-0.20, 0.34), Vector2(-0.44, 0.10)]
			for i in 13:
				helm.append(Vector2(0, -0.42) + Vector2.from_angle(PI + PI / 12.0 * i) * Vector2(0.46, 0.56))
			fill.call(helm, STEEL)
			if not shadow:
				fill.call([Vector2(-0.36, -0.30), Vector2(0.36, -0.30), Vector2(0.34, -0.12), Vector2(0.09, -0.10), Vector2(0.09, 0.30), Vector2(-0.09, 0.30), Vector2(-0.09, -0.10), Vector2(-0.34, -0.12)], Color(0.10, 0.09, 0.09))
				fill.call([Vector2(-0.05, -0.98), Vector2(0.05, -0.98), Vector2(0.05, -0.32), Vector2(-0.05, -0.32)], STEEL_DARK)
		"demon":                       # horns, a narrow face, burning eyes
			for to in [-1.0, 1.0]:
				fill.call([Vector2(0.20 * to, -0.42), Vector2(0.44 * to, -0.62), Vector2(0.62 * to, -0.98), Vector2(0.98 * to, -0.66), Vector2(0.92 * to, -0.22), Vector2(0.52 * to, 0.06)], Color("d9cdb4"))
				fill.call([Vector2(0.46 * to, -0.08), Vector2(0.96 * to, -0.02), Vector2(0.50 * to, 0.32)], Color("7d1a14"))
			fill.call([Vector2(0, -0.52), Vector2(0.42, -0.42), Vector2(0.60, -0.04), Vector2(0.46, 0.44), Vector2(0.16, 0.98), Vector2(-0.16, 0.98), Vector2(-0.46, 0.44), Vector2(-0.60, -0.04), Vector2(-0.42, -0.42)], Color("b22a1e"))
			if not shadow:
				fill.call([Vector2(0, -0.52), Vector2(0.10, 0.20), Vector2(0, 0.44), Vector2(-0.10, 0.20)], Color("d8503a"))
				for to in [-1.0, 1.0]:
					fill.call([Vector2(0.10 * to, 0.10), Vector2(0.46 * to, -0.16), Vector2(0.38 * to, 0.12), Vector2(0.18 * to, 0.20)], Color("ffd75a"))
					fill.call([Vector2(0.04 * to, 0.06), Vector2(0.50 * to, -0.26), Vector2(0.52 * to, -0.12), Vector2(0.10 * to, 0.16)], Color("5a100c"))
					fill.call([Vector2(0.10 * to, 0.58), Vector2(0.26 * to, 0.56), Vector2(0.18 * to, 0.80)], Color("efe3c6"))
				fill.call([Vector2(-0.32, 0.50), Vector2(0.32, 0.50), Vector2(0.26, 0.60), Vector2(-0.26, 0.60)], Color("3a0a08"))
		"tag", "tag_off":              # a name on the floor, and struck out
			fill.call([Vector2(-0.98, 0), Vector2(-0.56, -0.50), Vector2(0.98, -0.50), Vector2(0.98, 0.50), Vector2(-0.56, 0.50)], Color("efe3c6"))
			if not shadow:
				on.draw_circle(Vector2(-0.60, 0), 0.12, Color(0.25, 0.17, 0.10, dim))
				for line in [[-0.20, 0.78], [0.12, 0.50]]:
					fill.call([Vector2(-0.30, line[0] - 0.07), Vector2(line[1], line[0] - 0.07), Vector2(line[1], line[0] + 0.07), Vector2(-0.30, line[0] + 0.07)], LEATHER_DARK)
			if glyph == "tag_off":
				fill.call([Vector2(-0.80, 0.74), Vector2(0.66, -0.90), Vector2(0.84, -0.74), Vector2(-0.62, 0.90)], Color("d8402c"))
		"book":
			fill.call(_rounded(Rect2(-0.80, -0.92, 1.60, 1.84), 0.14), LEATHER)
			if not shadow:
				fill.call([Vector2(-0.62, 0.52), Vector2(0.80, 0.52), Vector2(0.80, 0.74), Vector2(-0.62, 0.74)], Color("efe3c6"))
				fill.call([Vector2(-0.80, -0.86), Vector2(-0.56, -0.92), Vector2(-0.56, 0.52), Vector2(-0.80, 0.60)], LEATHER_DARK)
				fill.call([Vector2(0.14, -0.70), Vector2(0.44, -0.22), Vector2(0.14, 0.26), Vector2(-0.16, -0.22)], BRASS)
				fill.call([Vector2(0.14, -0.46), Vector2(0.29, -0.22), Vector2(0.14, 0.02), Vector2(-0.01, -0.22)], LEATHER_DARK)
		"scroll":
			fill.call([Vector2(-0.58, -0.70), Vector2(0.58, -0.70), Vector2(0.58, 0.70), Vector2(-0.58, 0.70)], Color("efe3c6"))
			for y in [-0.78, 0.78]:
				fill.call(_rounded(Rect2(-0.82, y - 0.17, 1.64, 0.34), 0.16), Color("cdb58a"))
			if not shadow:
				for i in 4:
					fill.call([Vector2(-0.38, -0.40 + i * 0.25), Vector2(0.38 if i < 3 else 0.05, -0.40 + i * 0.25),
							Vector2(0.38 if i < 3 else 0.05, -0.30 + i * 0.25), Vector2(-0.38, -0.30 + i * 0.25)], LEATHER_DARK)
		"lock":
			for i in 8:                       # the bow, a half ring in pieces: a polygon must not have a hole
				var a := Vector2.from_angle(PI + PI / 8.0 * i)
				var b := Vector2.from_angle(PI + PI / 8.0 * (i + 1))
				fill.call([Vector2(0, -0.28) + a * 0.58, Vector2(0, -0.28) + b * 0.58, Vector2(0, -0.28) + b * 0.34, Vector2(0, -0.28) + a * 0.34], STEEL_DARK)
			for x in [-0.58, 0.34]:
				fill.call([Vector2(x, -0.30), Vector2(x + 0.24, -0.30), Vector2(x + 0.24, 0.0), Vector2(x, 0.0)], STEEL_DARK)
			fill.call(_rounded(Rect2(-0.80, -0.10, 1.60, 1.08), 0.16), BRASS)
			if not shadow:
				on.draw_circle(Vector2(0, 0.32), 0.17, Color(0.12, 0.08, 0.05, dim))
				fill.call([Vector2(-0.08, 0.36), Vector2(0.08, 0.36), Vector2(0.13, 0.76), Vector2(-0.13, 0.76)], Color(0.12, 0.08, 0.05))
		"cross":
			for way in [Vector2(1, 1), Vector2(1, -1)]:
				var a: Vector2 = way.normalized()
				var b := a.orthogonal() * 0.15
				fill.call([a * 0.95 + b, -a * 0.95 + b, -a * 0.95 - b, a * 0.95 - b], Color("e9c98a"))
		"left", "right":
			var to := 1.0 if glyph == "right" else -1.0
			fill.call([Vector2(-0.35 * to, -0.85), Vector2(-0.05 * to, -0.85), Vector2(0.60 * to, 0), Vector2(-0.05 * to, 0.85), Vector2(-0.35 * to, 0.85), Vector2(0.25 * to, 0)], Color("e9c98a"))
		"plus", "minus":
			fill.call([Vector2(-0.80, -0.16), Vector2(0.80, -0.16), Vector2(0.80, 0.16), Vector2(-0.80, 0.16)], Color("e9c98a"))
			if glyph == "plus":
				fill.call([Vector2(-0.16, -0.80), Vector2(0.16, -0.80), Vector2(0.16, 0.80), Vector2(-0.16, 0.80)], Color("e9c98a"))
		"steps":
			for i in 4:                       # each block stands a step higher than the one before
				var left := -1.0 + i * 0.5
				var top := 0.42 - i * 0.44
				fill.call([Vector2(left, top), Vector2(left + 0.5, top), Vector2(left + 0.5, 0.86), Vector2(left, 0.86)], STONE_DARK)
				if not shadow:
					fill.call([Vector2(left - 0.05, top), Vector2(left + 0.5, top), Vector2(left + 0.5, top + 0.15), Vector2(left - 0.05, top + 0.15)], STONE)
					fill.call([Vector2(left, top + 0.15), Vector2(left + 0.07, top + 0.15), Vector2(left + 0.07, 0.86), Vector2(left, 0.86)], Color("8f887a"))


static func _rounded(r: Rect2, corner: float) -> Array:
	var out := []
	for i in 4:
		var c: Vector2 = [Vector2(r.end.x - corner, r.position.y + corner), Vector2(r.end.x - corner, r.end.y - corner),
				Vector2(r.position.x + corner, r.end.y - corner), Vector2(r.position.x + corner, r.position.y + corner)][i]
		for k in 7:
			out.append(c + Vector2.from_angle(-PI / 2.0 + PI / 2.0 * i + PI / 12.0 * k) * corner)
	return out


static func _arch(half: float, high: float) -> Array:
	var out := [Vector2(half, 0.98), Vector2(-half, 0.98)]
	for i in 13:
		out.append(Vector2(0, half - high) + Vector2.from_angle(PI + PI / 12.0 * i) * half)
	return out


static func _pouch() -> Array:
	var out := []
	for i in 25:
		var turn := -PI * 0.36 + (PI * 1.72) * i / 24.0
		out.append(Vector2(0, 0.24) + Vector2.from_angle(turn) * Vector2(0.86, 0.74))
	return out
