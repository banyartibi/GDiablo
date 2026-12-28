extends RefCounted

## The missiles there are many of, each as one mesh whose parts the video card moves (plan item 99; the shaders are
## remake_fx_parts.gdshader for what glows and remake_fx_solid.gdshader for what does not). Until 2026-12-24 a fire ball was
## ten nodes a script moved every frame; a hundred of them took a fifth of the frame, and a new volley 10 ms at once.
## The meshes are made once for each graphic and shared.

const Fx = preload("res://scripts/remake/fx/missile_fx.gd")
const GLOW := preload("res://shaders/remake/remake_fx_parts.gdshader")
const SOLID := preload("res://shaders/remake/remake_fx_solid.gdshader")

enum Kind { STILL, PULSE, TRAIL, SHELL, SPARK, FLAME, BOLT, CRACKLE, BLADE, BUBBLE, FLAT, STRAND, RING, WIND, PUFF, STREAK }
enum Solid { STILL, THROWN, DRIP, BURN, WIND, TUMBLE }

const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]
const FIRE_TRAIL := 7
const BOLT_JOINTS := 6
const FLAMES := 7
const SPARKS := 10
const DROPS := 9
const STAR_BLADES := 6
const STAR_DRIPS := 8
const GORE := Color(0.40, 0.01, 0.025)        # the Warlock's: dark blood, and what burns at its edge
const GORE_DEEP := Color(0.55, 0.015, 0.02)
const EMBER := Color(1.0, 0.20, 0.05)
const STRAND_JOINTS := 20
const RING_SIDES := 40
const REACH := AABB(Vector3(-3, -2, -3), Vector3(6, 6, 6))     # where the parts can get to

static var _meshes := {}                 # graphic -> ArrayMesh, or null: not one of these
static var _glow: ShaderMaterial = null
static var _solid: ShaderMaterial = null

var _g: SurfaceTool = null
var _s: SurfaceTool = null
var _rng := RandomNumberGenerator.new()


static func mesh_of(graphic: int) -> ArrayMesh:
	if not _meshes.has(graphic):
		_meshes[graphic] = new()._make(graphic)
	return _meshes[graphic]


func _make(graphic: int) -> ArrayMesh:
	_rng.seed = 1996
	match graphic:
		Fx.GFX_FIREBALL:
			_fire_ball(Color(1.0, 0.95, 0.7), Color(1.0, 0.55, 0.12), Color(0.9, 0.22, 0.04), 1.0)
		Fx.GFX_MAGMA_BALL:
			_fire_ball(Color(1.0, 0.75, 0.45), Color(0.95, 0.35, 0.05), Color(0.55, 0.08, 0.02), 0.9)
		Fx.GFX_ARROW:
			_arrow()
		Fx.GFX_FIRE_ARROW:
			_arrow()
			_fire_arrow()
		Fx.GFX_LIGHTNING_ARROW:
			_arrow()
			_ball(Vector3(0, 0, -0.36), 0.1, Color(0.6, 0.75, 1.0), 2.4, 1.4, 0.5)
		Fx.GFX_EXPLOSION:
			_shells(graphic, 1.0, Color(1.0, 0.9, 0.6), Color(1.0, 0.5, 0.1), Color(0.8, 0.2, 0.03))
		Fx.GFX_BIG_EXPLOSION:
			_burst(graphic, 1.6)
		Fx.GFX_FIRE_ARROW_EXPLOSION:
			_burst(graphic, 0.6)
		Fx.GFX_FIRE_WALL:
			_flames(0.75, 1.0, 6.0, 0.0)
		Fx.GFX_INFERNO:
			_flames(0.35, 1.5, 9.0, 0.15)
		Fx.GFX_LIGHTNING:
			_lightning(1.0)
		Fx.GFX_THIN_LIGHTNING:
			_lightning(0.6)
		Fx.GFX_CHARGED_BOLT:
			_charged_bolt()
		Fx.GFX_BLOOD_HIT, Fx.GFX_SPURT:
			_blood()
		Fx.GFX_ACID_PUDDLE:
			_acid_puddle()
		Fx.GFX_PACT_ARROW:
			_blood_arrow()
		Fx.GFX_PACT_STRUCK:
			_gore(graphic, 0.7, 1.0, 14)
		Fx.GFX_PACT_DRAINED:
			_gore(graphic, 0.55, 0.5, 8)
			_strands(float(Fx.BURST[graphic][0]))
		Fx.GFX_PACT_RAGED:
			_pillar(graphic, 0.75, 10)
		Fx.GFX_PACT_TRADED:
			_pillar(graphic, 0.6, 18)
		Fx.GFX_PACT_RITUAL:
			_ritual(graphic)
		Fx.GFX_DOOM_SERPENTS:
			_serpent()
		Fx.GFX_BREAK_BARREL:
			_pieces(14, 0.20, 0.34, Vector3(0.075, 0.40, 0.022), Color(0.27, 0.085, 0.040), Vector2(0.7, 0.0))      # staves
			_pieces(5, 0.21, 0.34, Vector3(0.035, 0.24, 0.010), Color(0.30, 0.23, 0.12), Vector2(0.55, 0.35))      # of its hoops
			_pieces(14, 0.15, 0.34, Vector3(0.022, 0.09, 0.014), Color(0.40, 0.17, 0.09), Vector2(0.8, 0.0))       # splinters
		Fx.GFX_BREAK_URN:
			_pieces(16, 0.17, 0.30, Vector3(0.10, 0.13, 0.016), Color(0.165, 0.185, 0.165), Vector2(0.3, 0.28))
			_pieces(14, 0.13, 0.30, Vector3(0.035, 0.045, 0.012), Color(0.27, 0.29, 0.27), Vector2(0.3, 0.28))
		Fx.GFX_BREAK_POD:
			_pieces(12, 0.16, 0.24, Vector3(0.09, 0.12, 0.030), Color(0.42, 0.30, 0.15), Vector2(0.3, 0.0))
			for i in 14:
				var v := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.8, 2.0), _rng.randf_range(-1.0, 1.0)) * 1.5
				_drop(Vector3(0, 0.25, 0), _rng.randf_range(0.025, 0.05), Color(0.46, 0.42, 0.05), Solid.THROWN, Vector4(v.x, v.y, v.z, 4.9))
		Fx.GFX_POWDER_BLAST:
			_powder(graphic)
		_ when Fx.STARS.has(graphic):
			_star(Fx.STARS[graphic])
		_ when Fx.star_of_burst(graphic) >= 0:
			_star_burst(graphic, Fx.STARS[Fx.star_of_burst(graphic)])
		_ when Fx.BALLS.has(graphic):
			var b: Array = Fx.BALLS[graphic]
			_fire_ball(b[0], b[1], b[2], float(b[3]))
			if Fx.SPARKLES.has(graphic):
				_blades(b[1], 0.42, 2.4, 0.0)
		_ when Fx.BURSTS.has(graphic):
			var c: Array = Fx.BURSTS[graphic]
			_burst(graphic, float(c[4]), c[0], c[1], c[2], c[3])
		_:
			return null
	return _commit()


func _commit() -> ArrayMesh:
	var out := ArrayMesh.new()
	if _g != null:
		_g.commit(out)
		if _glow == null:
			_glow = ShaderMaterial.new()
			_glow.shader = GLOW
		out.surface_set_material(out.get_surface_count() - 1, _glow)
	if _s != null:
		_s.commit(out)
		if _solid == null:
			_solid = ShaderMaterial.new()
			_solid.shader = SOLID
		out.surface_set_material(out.get_surface_count() - 1, _solid)
	out.custom_aabb = REACH
	return out


# --- what glows ---

func _quad(at: Vector3, axes: Vector3, kind: int, c: Color, energy: float, edge: float, flicker: float, number: float, more: Callable) -> void:
	if _g == null:
		_g = SurfaceTool.new()
		_g.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 3:
			_g.set_custom_format(i, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for corner in CORNERS:
		_g.set_color(c)
		_g.set_uv(corner)
		_g.set_custom(0, Color(axes.x, axes.y, axes.z, kind))
		_g.set_custom(1, Color(energy, edge, flicker, number))
		var m: Vector4 = more.call(corner)
		_g.set_custom(2, Color(m.x, m.y, m.z, m.w))
		_g.add_vertex(at)


func _ball(at: Vector3, r: float, c: Color, energy: float, edge: float, flicker: float, kind := Kind.STILL, number := 0.0, more := Vector4.ZERO) -> void:
	_quad(at, Vector3(r, r, r), kind, c, energy, edge, flicker, number, func(_c: Vector2) -> Vector4: return more)


# A head of three shells beating, and a trail that sways behind it.
func _fire_ball(core: Color, flame: Color, rim: Color, size: float) -> void:
	_ball(Vector3.ZERO, 0.11 * size, core, 4.0, 0.8, 0.15, Kind.PULSE, 0.0)
	_ball(Vector3.ZERO, 0.20 * size, flame, 2.6, 1.4, 0.25, Kind.PULSE, 1.0)
	_ball(Vector3.ZERO, 0.30 * size, rim, 1.2, 2.2, 0.3, Kind.PULSE, 2.0)
	for i in FIRE_TRAIL:
		var k := float(i + 1) / float(FIRE_TRAIL)
		_ball(Vector3(0, 0.06 * k, 0.16 + 0.17 * float(i)), 0.18 * size * (1.0 - 0.75 * k), flame.lerp(rim, k), 2.2 * (1.0 - 0.8 * k), 1.6, 0.4,
				Kind.TRAIL, float(i), Vector4(0.05, 0.05, 20.0, 17.0))


# The arrow's head burning, a short trail behind it.
func _fire_arrow() -> void:
	_ball(Vector3(0, 0, -0.38), 0.06, Color(1.0, 0.9, 0.6), 4.0, 0.8, 0.2)
	_ball(Vector3(0, 0, -0.34), 0.12, Color(1.0, 0.5, 0.1), 2.2, 1.6, 0.35, Kind.STILL, 1.0)
	for i in 4:
		var k := float(i + 1) / 4.0
		_ball(Vector3(0, 0.03 * k, -0.3 + 0.1 * float(i)), 0.08 * (1.0 - 0.6 * k), Color(1.0, 0.5 - 0.3 * k, 0.1), 2.0 * (1.0 - 0.7 * k), 1.6, 0.4,
				Kind.TRAIL, float(i), Vector4(0.02, 0.02, 22.0, 19.0))


# The shells of a burst swell and are gone.
func _shells(graphic: int, size: float, core: Color, shell: Color, rim: Color) -> void:
	var b: Array = Fx.BURST[graphic]
	var more := Vector4(float(b[0]), float(b[2]), 0, 0)
	_ball(Vector3.ZERO, 0.2 * size, core, 4.0, 0.8, 0.2, Kind.SHELL, 0.0, more)
	_ball(Vector3.ZERO, 0.35 * size, shell, 2.4, 1.3, 0.3, Kind.SHELL, 1.0, more)
	_ball(Vector3.ZERO, 0.5 * size, rim, 1.2, 2.0, 0.35, Kind.SHELL, 2.0, more)


# The same, with embers flung out.
func _burst(graphic: int, size: float, core := Color(1.0, 0.92, 0.65), shell := Color(1.0, 0.5, 0.1), rim := Color(0.8, 0.2, 0.03),
		spark := Color(1.0, 0.75, 0.3)) -> void:
	_shells(graphic, size, core, shell, rim)
	for i in SPARKS:
		var r := _rng.randf_range(0.02, 0.04) * sqrt(size)
		var v := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.3, 1.4), _rng.randf_range(-1.0, 1.0)) * 1.6 * size
		_ball(Vector3.ZERO, r, spark, 4.0, 0.6, 0.3, Kind.SPARK, float(i), Vector4(v.x, v.y, v.z, float((Fx.BURST[graphic] as Array)[0])))


# A keg of powder: a white flash that is gone in a tenth of a second, ragged fire thrown out to the next cells and eaten away
# from its edge, sparks far beyond it, a gust over the floor.
func _powder(graphic: int) -> void:
	var seconds: float = Fx.BURST[graphic][0]
	var keg := Vector3(0, 0.4, 0)
	_ball(keg, 0.55, Color(1.0, 0.88, 0.58), 4.0, 1.8, 0.0, Kind.SHELL, 0.0, Vector4(0.09, 1.0, 1.0, 0))
	for i in 27:
		var a := TAU * (float(i) + _rng.randf_range(-0.4, 0.4)) / 27.0 * 3.0       # three times round, higher and shorter each time
		var up := float(i / 9) / 2.0
		var way := Vector3(cos(a), 0.10 + up * _rng.randf_range(1.0, 1.6), sin(a)).normalized() * (_rng.randf_range(1.50, 1.90) if i % 3 == 0 else _rng.randf_range(0.92, 1.25))
		_ball(keg, _rng.randf_range(0.34, 0.58), Color(1.0, _rng.randf_range(0.30, 0.42), 0.05), 0.85, 1.0, 0.1, Kind.PUFF, _rng.randf() * 40.0,
				Vector4(way.x, way.y, way.z, seconds * _rng.randf_range(0.70, 1.0)))
	for i in 34:
		var a := _rng.randf() * TAU
		var v := Vector3(cos(a), _rng.randf_range(0.15, 1.5), sin(a)).normalized() * _rng.randf_range(5.0, 11.0)
		_quad(keg, Vector3(_rng.randf_range(0.010, 0.020), 0.035, 0), Kind.STREAK, Color(1.0, 0.72, 0.28), 4.5, 0.8, 0.3, float(i),
				func(_c: Vector2) -> Vector4: return Vector4(v.x, v.y, v.z, seconds * 0.95))
	_ring(1.5, 0.42, Color(1.0, 0.42, 0.12), 0.55, seconds * 0.5)


# Standing flames: tongues on the floor `spread` m across, `tall` times a 1 m flame, a bright core low in the middle.
func _flames(spread: float, tall: float, speed: float, rise: float) -> void:
	for i in FLAMES:
		var k := float(i) / float(FLAMES - 1) - 0.5
		var base := Vector3(k * spread + _rng.randf_range(-0.06, 0.06), 0.0, _rng.randf_range(-0.15, 0.15))
		var h := tall * _rng.randf_range(0.55, 1.0) * (1.0 - 0.5 * absf(k))
		_ball(base, 0.13, Color(1.0, _rng.randf_range(0.35, 0.6), 0.08), 2.4, 1.5, 0.45, Kind.FLAME, _rng.randf() * TAU, Vector4(h, speed, rise, 0))
	_quad(Vector3(0, 0.12, 0), Vector3(0.14 * spread * 3.0, 0.14, 0.14 * 1.4), Kind.STILL, Color(1.0, 0.9, 0.6), 3.2, 0.9, 0.3, 9.0,
			func(_c: Vector2) -> Vector4: return Vector4.ZERO)


# A cell's length of a bolt, two strands of it, drawn anew some sixteen times a second. The strands meet at the cell's ends,
# so the cells of a bolt make one.
func _lightning(size: float) -> void:
	for strand in 2:
		for j in BOLT_JOINTS:
			_quad(Vector3.ZERO, Vector3.ONE * 0.0175 * size * (1.0 - 0.4 * strand), Kind.BOLT, Color(0.75, 0.85, 1.0), 5.0 - 2.0 * strand, 0.6, 0.5, float(strand),
					func(c: Vector2) -> Vector4: return Vector4(j, 0.5 + 0.5 * c.x, c.y, BOLT_JOINTS))
	_ball(Vector3.ZERO, 0.16, Color(0.55, 0.7, 1.0), 1.6, 2.0, 0.6)


func _charged_bolt() -> void:
	_ball(Vector3.ZERO, 0.07, Color(0.85, 0.92, 1.0), 4.5, 0.7, 0.4)
	_ball(Vector3.ZERO, 0.16, Color(0.45, 0.6, 1.0), 1.4, 2.0, 0.6, Kind.STILL, 1.0)
	for i in 3:
		_quad(Vector3.ZERO, Vector3.ONE * 0.01, Kind.CRACKLE, Color(0.75, 0.85, 1.0), 4.0, 0.6, 0.5, float(i),
				func(c: Vector2) -> Vector4: return Vector4(0.15, 0.5 + 0.5 * c.x, c.y, 0))


# A star's blades, each pointed at both ends, spinning towards the camera; with `seconds` they fly apart instead.
func _blades(c: Color, length: float, energy: float, seconds: float) -> void:
	for i in STAR_BLADES:
		var turn := TAU * float(i) / float(STAR_BLADES)
		var tip := Vector2(length * 0.5, 0.0)
		for p: Vector2 in [Vector2(0.0, -0.045), Vector2(0.0, 0.045), tip]:
			_one(c, energy, 1.0, 0.25, float(i), Vector4(turn, p.x, p.y, seconds))


# One corner of a blade.
func _one(c: Color, energy: float, edge: float, flicker: float, number: float, more: Vector4) -> void:
	_g.set_color(c)
	_g.set_uv(Vector2.ZERO)
	_g.set_custom(0, Color(0.0, 0.0, 0.0, Kind.BLADE))
	_g.set_custom(1, Color(energy, edge, flicker, number))
	_g.set_custom(2, Color(more.x, more.y, more.z, more.w))
	_g.add_vertex(Vector3.ZERO)


func _star(c: Array) -> void:
	_ball(Vector3.ZERO, 0.1, c[1], 3.0, 0.8, 0.2)
	_blades(c[0], 0.9, 2.6, 0.0)
	for i in STAR_DRIPS:
		var r := _rng.randf_range(0.035, 0.06)
		_drop(Vector3(_rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.05, 0.05), _rng.randf_range(0.0, 0.1)), r, c[2], Solid.DRIP,
				Vector4(0, 0, 0, float(i) / float(STAR_DRIPS)))


# The star's impact: its blades flung apart, blood spattered out.
func _star_burst(graphic: int, c: Array) -> void:
	var b: Array = Fx.BURST[graphic]
	_ball(Vector3.ZERO, 0.18, c[0], 1.6, 1.4, 0.35, Kind.SHELL, 6.0, Vector4(float(b[0]), float(b[2]), 0, 0))
	_blades(c[0], 0.9, 2.4, float(b[0]))
	for i in SPARKS + 4:
		var r := _rng.randf_range(0.025, 0.05)
		var v := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.4, 1.6), _rng.randf_range(-1.0, 1.0)) * 1.5
		_drop(Vector3.ZERO, r, c[2], Solid.THROWN, Vector4(v.x, v.y, v.z, 2.5))


func _acid_puddle() -> void:
	_quad(Vector3(0, 0.03, 0), Vector3(0.4, 0.016, 0.32), Kind.FLAT, Color(0.3, 0.75, 0.1), 0.45, 0.35, 0.2, 0.0,
			func(_c: Vector2) -> Vector4: return Vector4.ZERO)
	for i in 4:
		var x := _rng.randf_range(-0.25, 0.25)
		_ball(Vector3(x, 0.0, _rng.randf_range(-0.2, 0.2)), 0.03, Color(0.6, 1.0, 0.3), 2.0, 0.8, 0.4, Kind.BUBBLE, x * 7.0)


# --- the Warlock's (plan item 105) ---

# A shell or a spark of his fades instead of going out at once.
func _shell(at: Vector3, axes: Vector3, c: Color, energy: float, number: float, seconds: float, growth: float) -> void:
	_quad(at, axes, Kind.SHELL, c, energy, 1.4, 0.3, number, func(_c: Vector2) -> Vector4: return Vector4(seconds, growth, 1.0, 0))


# Blood flung out, the drops burning at their edge. `up`: how steep.
func _gore(graphic: int, size: float, up: float, drops: int, at := Vector3.ZERO) -> void:
	var b: Array = Fx.BURST[graphic]
	_shell(at, Vector3.ONE * 0.20 * size, Color(1.0, 0.34, 0.14), 2.0, 0.0, b[0], b[2])
	_shell(at, Vector3.ONE * 0.42 * size, EMBER, 1.3, 1.0, b[0], b[2])
	_shell(at, Vector3.ONE * 0.62 * size, GORE_DEEP, 1.0, 2.0, b[0], b[2])
	for i in drops:
		var v := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.4, 1.6) * up, _rng.randf_range(-1.0, 1.0)) * 2.2 * sqrt(size)
		_drop(at, _rng.randf_range(0.025, 0.050) * sqrt(size), GORE, Solid.THROWN, Vector4(v.x, v.y, v.z, 2.8))
	for i in drops / 2:
		var v := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.5, 1.6) * up, _rng.randf_range(-1.0, 1.0)) * 2.0 * sqrt(size)
		_ball(at, _rng.randf_range(0.018, 0.03), EMBER, 3.4, 0.7, 0.3, Kind.SPARK, float(i), Vector4(v.x, v.y, v.z, b[0]))


# A dart of blood with four barbs, burning along its edges, and what it loses on its way.
func _blood_arrow() -> void:
	var rings := [[-0.46, 0.004], [-0.24, 0.052], [-0.10, 0.034], [0.10, 0.045], [0.38, 0.006]]
	_lathe(rings, 6, GORE, Solid.BURN)
	for i in 4:
		var d := Vector3(cos(TAU * i / 4.0 + 0.4), sin(TAU * i / 4.0 + 0.4), 0)
		var p: Array[Vector3] = [d * 0.03 + Vector3(0, 0, -0.22), d * 0.17 + Vector3(0, 0, 0.12), d * 0.03 + Vector3(0, 0, 0.02)]
		var n := (p[1] - p[0]).cross(p[2] - p[0]).normalized()
		_triangle(p, [n, n, n], GORE, Vector2(0.35, 0.0), Vector3.ZERO, Solid.BURN)
		p.reverse()
		_triangle(p, [-n, -n, -n], GORE, Vector2(0.35, 0.0), Vector3.ZERO, Solid.BURN)
	_quad(Vector3(0, 0, -0.06), Vector3(0.13, 0.13, 0.50), Kind.STILL, EMBER, 0.9, 1.6, 0.25, 0.0, func(_c: Vector2) -> Vector4: return Vector4.ZERO)
	_ball(Vector3(0, 0, -0.36), 0.07, Color(1.0, 0.6, 0.35), 2.6, 0.9, 0.2, Kind.STILL, 1.0)
	for i in 6:
		var k := float(i + 1) / 6.0
		_ball(Vector3(0, 0, 0.30 + 0.13 * float(i)), 0.11 * (1.0 - 0.7 * k), EMBER.lerp(GORE_DEEP, k), 1.6 * (1.0 - 0.6 * k), 1.6, 0.35,
				Kind.TRAIL, float(i), Vector4(0.04, 0.04, 21.0, 18.0))
	for i in 5:
		_drop(Vector3(_rng.randf_range(-0.05, 0.05), 0, _rng.randf_range(0.0, 0.2)), _rng.randf_range(0.025, 0.04), GORE, Solid.DRIP, Vector4(0, 0, 0, float(i) / 5.0))


# Three strands of blood wound round each other, drawn out of the one and into the other (the shader's `goal`).
func _strands(seconds: float) -> void:
	for strand in 3:
		var c: Color = [EMBER, GORE_DEEP, Color(1.0, 0.12, 0.06)][strand]
		for j in STRAND_JOINTS:
			_quad(Vector3.ZERO, Vector3.ONE * [0.030, 0.060, 0.022][strand], Kind.STRAND, c, [2.6, 1.6, 3.0][strand], 0.8, 0.15, TAU * strand / 3.0,
					func(p: Vector2) -> Vector4: return Vector4((float(j) + 0.5 + 0.5 * p.x) / STRAND_JOINTS, 0.0, p.y, seconds))


func _ring(radius: float, width: float, c: Color, energy: float, seconds: float, late := 0.0) -> void:
	for i in RING_SIDES:
		_quad(Vector3(0, 0.05, 0), Vector3(width, late, radius), Kind.RING, c, energy, 0.9, 0.2, 0.0,
				func(p: Vector2) -> Vector4: return Vector4(TAU * (float(i) + 0.5 + 0.5 * p.x) / RING_SIDES, p.y, 0.0, seconds))


# Tongues that shoot up round somebody and are gone, blood thrown up between them, a ring at his feet.
func _pillar(graphic: int, wide: float, drops: int) -> void:
	var b: Array = Fx.BURST[graphic]
	for i in 9:
		var a := TAU * float(i) / 9.0
		var at := Vector3(cos(a), 0, sin(a)) * wide * 0.55
		var tall := _rng.randf_range(0.55, 0.95)
		_shell(at + Vector3(0, tall * 0.8, 0), Vector3(0.09, tall, 0.09), EMBER if i % 2 == 0 else GORE_DEEP, 1.5, 0.0, b[0], b[2])
	_shell(Vector3(0, 0.9, 0), Vector3(0.38, 0.95, 0.38), GORE_DEEP, 0.8, 1.0, b[0], b[2])
	_ring(wide, 0.07, EMBER, 1.5, b[0])
	for i in drops:
		var a := _rng.randf() * TAU
		var v := Vector3(cos(a) * 0.7, _rng.randf_range(2.2, 4.2), sin(a) * 0.7)
		_drop(Vector3(cos(a) * wide * 0.5, 0.1, sin(a) * wide * 0.5), _rng.randf_range(0.03, 0.055), GORE, Solid.THROWN, Vector4(v.x, v.y, v.z, 4.2))
	for i in 8:
		var a := _rng.randf() * TAU
		_ball(Vector3(cos(a) * wide * 0.5, 0.1, sin(a) * wide * 0.5), 0.026, EMBER, 3.6, 0.7, 0.3, Kind.SPARK, float(i), Vector4(cos(a) * 0.4, _rng.randf_range(2.0, 3.4), sin(a) * 0.4, b[0]))


# A demon bursts: as far as it hurts (2 cells; fx_host.gd widens it for 3 and 4, pact_rules.cpp RitualReach) runs a ring over the floor.
func _ritual(graphic: int) -> void:
	var seconds: float = Fx.BURST[graphic][0]
	_gore(graphic, 1.7, 1.1, 34, Vector3(0, 0.8, 0))
	_ring(2.5, 0.10, EMBER, 2.4, seconds)
	_ring(2.3, 0.45, GORE_DEEP, 0.9, seconds)
	_ring(1.5, 0.06, EMBER, 1.4, seconds, 0.14)
	for i in 14:
		var a := TAU * float(i) / 14.0
		_ball(Vector3(cos(a) * 0.3, 0.1, sin(a) * 0.3), 0.04, EMBER, 3.6, 0.7, 0.3, Kind.SPARK, float(i), Vector4(cos(a) * 2.9, _rng.randf_range(0.7, 1.5), sin(a) * 2.9, seconds))


# A serpent as long as a man is high, winding over the floor, its head up and its eyes burning.
func _serpent() -> void:
	var rings := []
	for i in 22:
		var k := float(i) / 21.0             # from the neck to the tail
		rings.append([-0.50 + 1.35 * k, lerpf(0.088, 0.010, pow(k, 1.6)) * (1.0 + 0.25 * sin(PI * minf(k * 2.2, 1.0))), 0.075 + 0.20 * pow(1.0 - minf(k * 3.2, 1.0), 2.0)])
	_lathe(rings, 8, GORE, Solid.WIND)
	_lathe([[-0.84, 0.014, 0.27], [-0.77, 0.060, 0.28], [-0.65, 0.108, 0.30], [-0.55, 0.092, 0.29], [-0.48, 0.070, 0.27]], 8, GORE, Solid.WIND, Vector2(1.15, 0.7))
	for side: float in [-1.0, 1.0]:
		_ball(Vector3(side * 0.076, 0.345, -0.69), 0.026, Color(1.0, 0.75, 0.25), 4.0, 0.7, 0.1, Kind.WIND)
		for i in 7:       # spines down its back
			var k := float(i) / 7.0
			var z := -0.44 + 0.95 * k
			var y := 0.075 + 0.20 * pow(1.0 - minf(k * 0.95 / 1.35 * 3.2 + 0.14, 1.0), 2.0) + lerpf(0.07, 0.03, k)
			var p: Array[Vector3] = [Vector3(side * 0.018, y - 0.01, z - 0.03), Vector3(0, y + 0.07 * (1.0 - 0.6 * k), z + 0.05), Vector3(side * 0.018, y - 0.01, z + 0.05)]
			if side < 0.0:
				p.reverse()
			var n := Vector3(side, 0.3, 0).normalized()
			_triangle(p, [n, n, n], EMBER, Vector2(0.4, 0.0), Vector3.ZERO, Solid.WIND)


# A body along -Z: [z, radius(, height of its middle)] for each ring; `flat`: its width and height, times the radius.
func _lathe(rings: Array, sides: int, c: Color, kind: int, flat := Vector2.ONE) -> void:
	var point := func(r: Array, i: int) -> Vector3:
		var a := TAU * float(i) / float(sides)
		return Vector3(cos(a) * r[1] * flat.x, sin(a) * r[1] * flat.y + (r[2] if r.size() > 2 else 0.0), r[0])
	var normal := func(i: int) -> Vector3:
		var a := TAU * float(i) / float(sides)
		return Vector3(cos(a) / flat.x, sin(a) / flat.y, 0).normalized()
	for j in rings.size() - 1:
		for i in sides:
			var q: Array[Vector3] = [point.call(rings[j], i), point.call(rings[j], i + 1), point.call(rings[j + 1], i + 1), point.call(rings[j + 1], i)]
			var a: Vector3 = normal.call(i)
			var b: Vector3 = normal.call(i + 1)
			_triangle([q[0], q[1], q[2]], [a, b, b], c, Vector2(0.35, 0.0), Vector3.ZERO, kind)
			_triangle([q[0], q[2], q[3]], [a, b, a], c, Vector2(0.35, 0.0), Vector3.ZERO, kind)


## How many glowing parts of a kind a mesh has.
static func count(mesh: ArrayMesh, kind: int) -> int:
	return _of_kind(mesh, 0, kind) / (3 if kind == Kind.BLADE else 6)


## How many triangles of a kind among what does not glow.
static func solids(mesh: ArrayMesh, kind: int) -> int:
	return _of_kind(mesh, mesh.get_surface_count() - 1, kind) / 3


static func _of_kind(mesh: ArrayMesh, surface: int, kind: int) -> int:
	var n := 0
	var about: PackedFloat32Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_CUSTOM0]
	for i in range(3, about.size(), 4):
		n += int(int(about[i]) == kind)
	return n


# --- what does not ---

func _begin_solid() -> void:
	if _s == null:
		_s = SurfaceTool.new()
		_s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_s.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		_s.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)


func _triangle(points: Array[Vector3], normals: Array[Vector3], c: Color, surface: Vector2, middle := Vector3.ZERO, kind := Solid.STILL, more := Vector4.ZERO) -> void:
	_begin_solid()
	for i in 3:
		_s.set_color(c)
		_s.set_uv(surface)
		_s.set_normal(normals[i])
		_s.set_custom(0, Color(middle.x, middle.y, middle.z, kind))
		_s.set_custom(1, Color(more.x, more.y, more.z, more.w))
		_s.add_vertex(points[i])


# A drop a few points wide on the screen: eight sides are round enough.
func _drop(at: Vector3, r: float, c: Color, kind: int, more: Vector4) -> void:
	r *= 1.2                          # as wide as the ball it stands for
	for sy: float in [-1.0, 1.0]:
		for i in 4:
			var a := Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0))
			var b := Vector3(cos(TAU * (i + 1) / 4.0), 0, sin(TAU * (i + 1) / 4.0))
			var n: Array[Vector3] = [b, Vector3(0, sy, 0), a]     # clockwise from outside
			if sy < 0.0:
				n = [a, Vector3(0, sy, 0), b]
			var p: Array[Vector3] = [at + n[0] * r, at + n[1] * r, at + n[2] * r]
			_triangle(p, n, c, Vector2(0.3, 0.0), at, kind, more)


func _blood() -> void:
	for i in DROPS:
		var r := _rng.randf_range(0.025, 0.05)
		var v := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.6, 1.8), _rng.randf_range(-1.0, 1.0)) * 0.6
		_drop(Vector3.ZERO, r, Color(0.32, 0.02, 0.02), Solid.THROWN, Vector4(v.x, v.y, v.z, 1.8))


# An arrow along -Z: shaft, iron head, three vanes.
func _arrow() -> void:
	_box(Vector3(0.018, 0.018, 0.72), Transform3D.IDENTITY, Color(0.42, 0.30, 0.18), Vector2(0.7, 0.0))
	var tip := Vector3(0, 0, -0.46)
	for i in 4:
		var a := Vector3(cos(TAU * i / 4.0), sin(TAU * i / 4.0), 0) * 0.03 + Vector3(0, 0, -0.36)
		var b := Vector3(cos(TAU * (i + 1) / 4.0), sin(TAU * (i + 1) / 4.0), 0) * 0.03 + Vector3(0, 0, -0.36)
		var n := (b - a).cross(tip - a).normalized() * -1.0
		_triangle([b, tip, a], [n, n, n], Color(0.55, 0.55, 0.58), Vector2(0.4, 0.6))
	for i in 3:
		var turn := Basis(Vector3(0, 0, 1), TAU * float(i) / 3.0)
		_box(Vector3(0.004, 0.05, 0.12), Transform3D(turn, Vector3(0, 0, 0.3) + turn * Vector3(0, 0.022, 0)), Color(0.75, 0.72, 0.66), Vector2(0.7, 0.0))


# What a thing breaks into: pieces off a round of `r` m, `tall` its middle, thrown out and up, tumbling, and then lying about.
func _pieces(count: int, r: float, tall: float, size: Vector3, c: Color, surface: Vector2) -> void:
	for i in count:
		var a := TAU * (float(i) + _rng.randf_range(-0.4, 0.4)) / float(count)
		var out := Vector3(cos(a), 0, sin(a))
		var at := out * r + Vector3(0, tall * _rng.randf_range(0.5, 1.6), 0)
		var v := out * _rng.randf_range(0.5, 1.6) + Vector3(0, _rng.randf_range(0.8, 2.6), 0)
		var piece := Vector3(size.x, size.y * _rng.randf_range(0.5, 1.0), size.z)
		_box(piece, Transform3D(Basis(Vector3.UP, PI / 2.0 - a), at), c * _rng.randf_range(0.7, 1.35), surface, at, Solid.TUMBLE, Vector4(v.x, v.y, v.z, 4.9))


func _box(size: Vector3, at: Transform3D, c: Color, surface: Vector2, middle := Vector3.ZERO, kind := Solid.STILL, more := Vector4.ZERO) -> void:
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := n.cross(u)
			var q: Array[Vector3] = []
			for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
				q.append(at * ((n + u * corner.x + v * corner.y) * size * 0.5))
			var wn := (at.basis * n).normalized()
			_triangle([q[0], q[1], q[2]], [wn, wn, wn], c, surface, middle, kind, more)
			_triangle([q[0], q[2], q[3]], [wn, wn, wn], c, surface, middle, kind, more)
