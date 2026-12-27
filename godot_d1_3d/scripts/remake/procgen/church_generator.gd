class_name RemakeChurchGenerator
extends RefCounted

# R-10, item 92: Tristram's cathedral, built after the original's picture. The root sits at the footprint's corner;
# x = cells east, z = cells south. The parts are laid out for the engine's footprint (15 x 17 cells) and scale with it.
# Everything hangs on one ridge line along z (AXIS):
#  - the nave in the north: a high middle with a broken roof, two low side aisles, red windows shaped like crosses;
#  - the transept and, where they cross, the square bell tower with its low pyramid roof;
#  - the choir in the south with the big round drum whose doorway stands over the engine's Cathedral trigger, a small
#    drum beside it and a lean-to at the corner;
#  - red light that falls out of the door and the windows on the grass, in grains, as the original paints it.
# Walls that look south are nearly black and those that look east are grey: the original's moon stands in the east.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const SH_CARVED := preload("res://shaders/remake/remake_carved.gdshader")

const DESIGN := Vector2(15.0, 17.0)   # the footprint the layout below was drawn for (x 16..30, y 12..28)
const DOOR := Vector2(9.5, 16.9)      # the middle of the door drum in that layout
const AXIS := 9.5
const WALL_S := Color(0.122, 0.110, 0.148)
const WALL_E := Color(0.315, 0.295, 0.385)
const ROOF := Color(0.300, 0.283, 0.375)
const SLATE_DARK := Color(0.215, 0.205, 0.270)
const GRAVE_STONE := Color(0.085, 0.090, 0.150)
const RED := Color(1.0, 0.075, 0.025)
const BLACK := Color(0.018, 0.015, 0.024)

static func _carved(params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_CARVED
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

static func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func _part(parent: Node3D, part_name: String, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = RemakeMeshKit.commit(st)
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _tone(n: Vector3) -> Color:
	return WALL_E.lerp(WALL_S, clampf(n.z, 0.0, 1.0)) if n.x >= 0.0 else WALL_S

static func _wall(st: SurfaceTool, pts: PackedVector3Array, n: Vector3) -> void:
	st.set_color(_tone(n))
	RemakeMeshKit.add_polygon(st, pts, n)

# An outline in the x/h plane (points in order), drawn as the wall at z that looks along n.
static func _face_z(st: SurfaceTool, outline: Array, z: float, n: Vector3, c: Color) -> void:
	var flat := PackedVector2Array(outline)
	var tri := Geometry2D.triangulate_polygon(flat)
	st.set_color(c)
	for i in range(0, tri.size(), 3):
		var q := PackedVector3Array()
		for k in 3:
			q.append(Vector3(flat[tri[i + k]].x, flat[tri[i + k]].y, z))
		RemakeMeshKit.add_polygon(st, q, n)

# A body with that outline from z0 to z1: both ends and every side; sides that slope take the roof's tiles.
static func _body(walls: SurfaceTool, roof: SurfaceTool, outline: Array, z0: float, z1: float, tiles := ROOF) -> void:
	_face_z(walls, outline, z1, Vector3(0, 0, 1), WALL_S)
	_face_z(walls, outline, z0, Vector3(0, 0, -1), WALL_S)
	var mid := Vector2.ZERO
	for p: Vector2 in outline:
		mid += p / float(outline.size())
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		if a.y <= 0.001 and b.y <= 0.001:
			continue
		var n := Vector2(b.y - a.y, a.x - b.x).normalized()
		if absf(a.x - b.x) > 0.01 and n.y < 0.0 or absf(a.x - b.x) <= 0.01 and n.x * (a.x - mid.x) < 0.0:
			n = -n
		if absf(a.x - b.x) > 0.01:
			_slope(roof, a, b, z0, z1, tiles)
		else:
			_wall(walls, PackedVector3Array([Vector3(a.x, a.y, z0), Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(b.x, b.y, z0)]), Vector3(n.x, n.y, 0))

# A roof plane from a to b (x, h) between z0 and z1, its rows running along z.
static func _slope(roof: SurfaceTool, a: Vector2, b: Vector2, z0: float, z1: float, tiles := ROOF) -> void:
	var hi := a if a.y >= b.y else b
	var lo := b if a.y >= b.y else a
	var n := Vector3(hi.y - lo.y, absf(lo.x - hi.x), 0.0) * Vector3(signf(lo.x - hi.x), 1.0, 1.0)
	roof.set_color(tiles)
	RemakeMeshKit._slope_quad(roof, PackedVector3Array([Vector3(hi.x, hi.y, z0), Vector3(hi.x, hi.y, z1), Vector3(lo.x, lo.y, z1), Vector3(lo.x, lo.y, z0)]), n.normalized())

# The same roof plane as a slab that stands over the wall a little.
static func _eaves(roof: SurfaceTool, walls: SurfaceTool, a: Vector2, b: Vector2, z0: float, z1: float, out := 0.14) -> void:
	var down := (b - a).normalized()
	var b2 := b + down * out
	var up := Vector2(0, 0.07)
	_slope(roof, a + up, b2 + up, z0, z1)
	walls.set_color(BLACK)
	RemakeMeshKit.add_polygon(walls, PackedVector3Array([Vector3(b2.x, b2.y + 0.07, z0), Vector3(b2.x, b2.y + 0.07, z1),
		Vector3(b2.x, b2.y - 0.03, z1), Vector3(b2.x, b2.y - 0.03, z0)]), Vector3(signf(down.x), 0, 0))
	RemakeMeshKit.add_polygon(walls, PackedVector3Array([Vector3(a.x, a.y + 0.07, z1), Vector3(b2.x, b2.y + 0.07, z1),
		Vector3(b2.x, b2.y - 0.03, z1), Vector3(a.x, a.y - 0.03, z1)]), Vector3(0, 0, 1))

# A round-headed opening: c = the middle of its sill on the wall, n = the way the wall looks. `lit` is the glowing inside;
# its dark jamb and the pale sill make it look deep.
static func _arch(lit: SurfaceTool, walls: SurfaceTool, c: Vector3, n: Vector3, w: float, h: float, glow: Color, bar := false) -> void:
	var along := Vector3(n.z, 0, -n.x)
	var shape := func(grow: float, lift: float, shift: float) -> PackedVector3Array:
		var pts := PackedVector3Array()
		var hw := w * 0.5 + grow
		var o := c + n * lift + along * shift
		pts.append(o - along * hw)
		pts.append(o + along * hw)
		for k in 7:
			var t := PI * float(k) / 6.0
			pts.append(o + Vector3(0, h - w * 0.5, 0) + along * hw * cos(t) + Vector3(0, hw * sin(t), 0))
		return pts
	walls.set_color(BLACK)
	RemakeMeshKit.add_polygon(walls, shape.call(0.05, 0.012, 0.0), n)
	lit.set_color(glow)
	RemakeMeshKit.add_polygon(lit, shape.call(-0.03, 0.02, -0.03), n)
	walls.set_color(_tone(n).lightened(0.12))
	var sill := c + n * 0.03 - Vector3(0, 0.05, 0)
	RemakeMeshKit.add_bevel_box(walls, sill, (along * (w + 0.12)).abs() + n.abs() * 0.10 + Vector3(0, 0.10, 0), 0.02)
	if bar:
		walls.set_color(BLACK)
		RemakeMeshKit.add_bevel_box(walls, c + n * 0.035 + Vector3(0, h * 0.5, 0), Vector3(0.06, h, 0.06), 0.0)

# A slit in the shape of a cross, with the light behind it.
static func _cross_window(lit: SurfaceTool, walls: SurfaceTool, c: Vector3) -> void:
	for box in [[Vector2(0.17, 1.15), 0.575], [Vector2(0.62, 0.17), 0.80]]:
		var s: Vector2 = box[0]
		for k in 2:
			var grow := 0.05 * float(1 - k)
			var st := walls if k == 0 else lit
			st.set_color(BLACK if k == 0 else RED)
			var o := c + Vector3(0.014 + 0.012 * float(k), box[1], 0)
			RemakeMeshKit.add_polygon(st, PackedVector3Array([o + Vector3(0, -s.y * 0.5 - grow, -s.x * 0.5 - grow), o + Vector3(0, -s.y * 0.5 - grow, s.x * 0.5 + grow),
				o + Vector3(0, s.y * 0.5 + grow, s.x * 0.5 + grow), o + Vector3(0, s.y * 0.5 + grow, -s.x * 0.5 - grow)]), Vector3(1, 0, 0))

static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, c: Color, bevel := 0.02) -> void:
	st.set_color(c)
	RemakeMeshKit.add_bevel_box(st, (lo + hi) * 0.5, hi - lo, bevel)

# A round tower: walls between the angles in `gaps` only up to h, a cone of slates on top.
static func _drum(walls: SurfaceTool, roof: SurfaceTool, c: Vector3, r: float, h: float, cone: float, gap := Vector2.ZERO) -> void:
	var segs := 40
	for k in segs:
		var a0 := TAU * float(k) / float(segs)
		var a1 := TAU * float(k + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var from := 0.0
		if (a0 + a1) * 0.5 > gap.x and (a0 + a1) * 0.5 < gap.y:
			from = h * 0.80   # the lintel over the doorway
		var tone := _tone((d0 + d1).normalized())
		walls.set_color(tone)
		RemakeMeshKit._tri(walls, c + d0 * r + Vector3(0, from, 0), c + d1 * r + Vector3(0, from, 0), c + d1 * r + Vector3(0, h, 0), d0, d1, d1, d0 + d1, Vector2(a0 * r, -from), Vector2(a1 * r, -from), Vector2(a1 * r, -h))
		RemakeMeshKit._tri(walls, c + d0 * r + Vector3(0, from, 0), c + d1 * r + Vector3(0, h, 0), c + d0 * r + Vector3(0, h, 0), d0, d1, d0, d0 + d1, Vector2(a0 * r, -from), Vector2(a1 * r, -h), Vector2(a0 * r, -h))
		var e := r + 0.25
		var top := c + Vector3(0, h + cone, 0)
		var slant := Vector2(e, cone + 0.12).length()
		var n0 := (d0 * cone + Vector3(0, e, 0)).normalized()
		var n1 := (d1 * cone + Vector3(0, e, 0)).normalized()
		var lo := Vector3(0, h - 0.12, 0)
		roof.set_color(ROOF)
		for j in 4:   # in rings, so that the slates keep their width down the cone
			var t0 := float(j) / 4.0
			var t1 := float(j + 1) / 4.0
			var p := [top.lerp(c + d0 * e + lo, t0), top.lerp(c + d1 * e + lo, t0), top.lerp(c + d1 * e + lo, t1), top.lerp(c + d0 * e + lo, t1)]
			var w := e * (t0 + t1) * 0.5
			RemakeMeshKit._tri(roof, p[0], p[2], p[3], n0, n1, n0, n0 + n1, Vector2(a0 * w, t0 * slant), Vector2(a1 * w, t1 * slant), Vector2(a0 * w, t1 * slant))
			if j > 0:
				RemakeMeshKit._tri(roof, p[0], p[1], p[2], n0, n1, n1, n0 + n1, Vector2(a0 * w, t0 * slant), Vector2(a1 * w, t0 * slant), Vector2(a1 * w, t1 * slant))
		walls.set_color(BLACK)
		RemakeMeshKit._tri(walls, c + d0 * e + lo, c + d1 * e + lo, c + d1 * (r - 0.05) + lo, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		RemakeMeshKit._tri(walls, c + d0 * e + lo, c + d1 * (r - 0.05) + lo, c + d0 * (r - 0.05) + lo, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)

# A round-headed opening in a drum's wall, bent with it.
static func _drum_window(lit: SurfaceTool, walls: SurfaceTool, c: Vector3, r: float, angle: float, sill: float, w: float, h: float, glow: Color) -> void:
	for k in 2:
		var st := walls if k == 0 else lit
		st.set_color(BLACK if k == 0 else glow)
		var hw := w * 0.5 + (0.05 if k == 0 else -0.04)
		var rr := r + 0.012 + 0.012 * float(k)
		var at := func(u: float, y: float) -> Vector3:
			var a := angle + (u - (0.05 if k == 1 else 0.0)) / r
			return c + Vector3(cos(a) * rr, y, sin(a) * rr)
		var n := Vector3(cos(angle), 0, sin(angle))
		for j in 8:
			var u0 := lerpf(-hw, hw, float(j) / 8.0)
			var u1 := lerpf(-hw, hw, float(j + 1) / 8.0)
			var y0 := sill + h - w * 0.5 + sqrt(maxf(hw * hw - u0 * u0, 0.0))
			var y1 := sill + h - w * 0.5 + sqrt(maxf(hw * hw - u1 * u1, 0.0))
			RemakeMeshKit.add_polygon(st, PackedVector3Array([at.call(u0, sill), at.call(u1, sill), at.call(u1, y1), at.call(u0, y0)]), n)

# Light on the grass: a patch that is dense in its middle and runs out in grains.
static func _spill(st: SurfaceTool, outline: PackedVector2Array, near: float, far: float, c: Color) -> void:
	var mid := Vector2.ZERO
	var z0 := INF
	var z1 := -INF
	for p in outline:
		mid += p / float(outline.size())
		z0 = minf(z0, p.y)
		z1 = maxf(z1, p.y)
	var dense := func(p: Vector2) -> float:
		return lerpf(near, far, clampf((p.y - z0) / maxf(z1 - z0, 0.01), 0.0, 1.0))
	var n := outline.size()
	for i in n:
		var a := outline[i]
		var b := outline[(i + 1) % n]
		var ai := a.lerp(mid, 0.45)
		var bi := b.lerp(mid, 0.45)
		for t in [[mid, ai, bi, 1.0, 1.0, 1.0], [ai, a, b, 1.0, 0.25, 0.25], [ai, b, bi, 1.0, 0.25, 1.0]]:
			var up: bool = ((t[1] as Vector2) - t[0]).cross((t[2] as Vector2) - t[0]) > 0.0
			for k in ([0, 1, 2] if up else [0, 2, 1]):
				var p: Vector2 = t[k]
				st.set_color(Color(c, float(dense.call(p)) * float(t[3 + k])))
				st.set_normal(Vector3.UP)
				st.set_uv(p)
				st.add_vertex(Vector3(p.x, 0.022, p.y))

# A square beam from a to b.
static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, thick: float) -> void:
	var x := (b - a).normalized()
	var z := x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3(1, 0, 0)).normalized()
	var y := z.cross(x).normalized()
	var corners := []
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners.append(y * s.x * thick * 0.5 + z * s.y * thick * 0.5)
	for i in 4:
		var p0: Vector3 = corners[i]
		var p1: Vector3 = corners[(i + 1) % 4]
		RemakeMeshKit.add_polygon(st, PackedVector3Array([a + p0, b + p0, b + p1, a + p1]), (p0 + p1).normalized())

# footprint: the church's cells; door_cell: the engine's Cathedral trigger relative to the footprint corner (the
# drum with the doorway stands on it; (-1, -1) = the design's spot).
static func build(footprint: Vector2i, _seed: int, door_cell: Vector2i = Vector2i(-1, -1)) -> Node3D:
	var k := Vector2(float(footprint.x) / DESIGN.x, float(footprint.y) / DESIGN.y)
	var root := Node3D.new()
	root.name = "RemakeChurch"
	var body := Node3D.new()
	body.name = "Body"
	body.scale = Vector3(k.x, 1.0, k.y)   # 1.0 for the engine's footprint
	root.add_child(body)
	var door := DOOR if door_cell.x < 0 else Vector2((float(door_cell.x) + 0.5) / k.x, (float(door_cell.y) - 0.1) / k.y)
	var walls := _new_st()
	var roof := _new_st()
	var lit := _new_st()     # what glows
	var dim := _new_st()     # the belfry's openings: a weak light behind them
	var plain := _new_st()   # beams, holes and all that has no courses

	var outline := func(east: Array) -> Array:
		var pts := []
		for p in east:
			pts.append(Vector2(AXIS + p[0], p[1]))
		for i in range(east.size() - 1, -1, -1):
			if east[i][0] > 0.001:
				pts.append(Vector2(AXIS - east[i][0], east[i][1]))
		return pts

	# --- the nave: z 4.2 .. 11.6
	var nave := [[4.9, 0.0], [4.9, 3.1], [2.2, 5.0], [2.2, 5.6], [0.0, 7.2]]
	var nz0 := 4.2
	var nz1 := 11.6
	_body(walls, roof, outline.call(nave), nz0, nz1)
	for s in [1.0, -1.0]:
		_eaves(roof, walls, Vector2(AXIS, 7.2), Vector2(AXIS + 2.2 * s, 5.6), nz0 + 0.3, nz1)
		_eaves(roof, walls, Vector2(AXIS + 2.2 * s, 5.0), Vector2(AXIS + 4.9 * s, 3.1), nz0 + 0.3, nz1)
	# its north gable stands above the roof
	_body(walls, roof, outline.call([[5.05, 0.0], [5.05, 3.45], [2.3, 5.45], [2.3, 6.0], [0.0, 7.65]]), nz0 - 0.05, nz0 + 0.38)
	for z in [10.4, 7.9, 5.7]:   # the red windows of the middle, over the aisle's roof
		var o := Vector3(AXIS + 2.2, 5.12, z)
		lit.set_color(RED)
		RemakeMeshKit.add_polygon(lit, PackedVector3Array([o + Vector3(0.02, 0, 0.36), o + Vector3(0.02, 0, -0.36), o + Vector3(0.02, 0.36, -0.36), o + Vector3(0.02, 0.36, 0.36)]), Vector3(1, 0, 0))
		_box(plain, o + Vector3(-0.05, -0.08, -0.42), o + Vector3(0.07, 0.0, 0.42), ROOF)
	for z in [10.65, 8.2, 6.0]:
		_cross_window(lit, walls, Vector3(AXIS + 4.9, 1.75, z))
	for b in [[11.35, 0.62], [9.45, 0.5], [7.05, 0.5], [4.6, 0.62]]:   # buttresses, their backs falling outwards
		var z: float = b[0]
		var hw: float = b[1] * 0.5
		var x := AXIS + 4.85
		var out := [Vector2(x, 0.0), Vector2(x, 3.15), Vector2(x + 0.95, 2.25), Vector2(x + 1.05, 0.0)]
		_face_z(walls, out, z + hw, Vector3(0, 0, 1), WALL_S)
		_face_z(walls, out, z - hw, Vector3(0, 0, -1), WALL_S)
		_wall(walls, PackedVector3Array([Vector3(x + 1.05, 0, z + hw), Vector3(x + 1.05, 0, z - hw), Vector3(x + 0.95, 2.25, z - hw), Vector3(x + 0.95, 2.25, z + hw)]), Vector3(1, 0, 0))
		_slope(roof, Vector2(x - 0.05, 3.24), Vector2(x + 1.05, 2.20), z - hw - 0.06, z + hw + 0.06)
		_box(walls, Vector3(x + 0.9, 0, z - hw - 0.05), Vector3(x + 1.18, 0.35, z + hw + 0.05), WALL_E, 0.03)
	# the broken roofs: black holes with the rafters bare
	_hole(plain, [Vector2(0.10, 6.3), Vector2(0.20, 8.0), Vector2(0.45, 8.6), Vector2(0.75, 8.35), Vector2(1.15, 8.5), Vector2(1.35, 7.7),
		Vector2(1.20, 7.0), Vector2(1.42, 6.5), Vector2(0.95, 6.0), Vector2(0.45, 6.15)], Vector2(AXIS, 7.27), -1.6 / 2.2, [6.6, 7.35, 8.05], 0.65)
	_hole(plain, [Vector2(0.0, 4.75), Vector2(0.0, 7.2), Vector2(0.45, 7.35), Vector2(0.62, 6.9), Vector2(0.95, 6.75), Vector2(0.80, 6.1), Vector2(1.15, 5.6),
		Vector2(0.75, 5.3), Vector2(0.85, 4.9)], Vector2(AXIS + 2.2, 5.07), -1.9 / 2.7, [5.1, 5.6, 6.1, 6.6, 7.05], -1.0)

	# --- the transept: z 11.6 .. 13.6, falling away from the tower on both sides
	var arm := [[5.4, 0.0], [5.4, 3.75], [1.5, 6.4]]
	_body(walls, roof, outline.call(arm), nz1, 13.3)
	_body(walls, roof, outline.call([[5.5, 0.0], [5.5, 4.0], [1.5, 6.72]]), 13.25, 13.6)
	# --- the tower
	var t0 := Vector3(AXIS - 1.5, 0, 11.2)
	var t1 := Vector3(AXIS + 1.6, 13.8, 13.62)
	_wall(walls, PackedVector3Array([Vector3(t0.x, 0, t1.z), Vector3(t1.x, 0, t1.z), Vector3(t1.x, t1.y, t1.z), Vector3(t0.x, t1.y, t1.z)]), Vector3(0, 0, 1))
	_wall(walls, PackedVector3Array([Vector3(t1.x, 0, t1.z), Vector3(t1.x, 0, t0.z), Vector3(t1.x, t1.y, t0.z), Vector3(t1.x, t1.y, t1.z)]), Vector3(1, 0, 0))
	_wall(walls, PackedVector3Array([Vector3(t0.x, 0, t0.z), Vector3(t1.x, 0, t0.z), Vector3(t1.x, t1.y, t0.z), Vector3(t0.x, t1.y, t0.z)]), Vector3(0, 0, -1))
	_wall(walls, PackedVector3Array([Vector3(t0.x, 0, t0.z), Vector3(t0.x, 0, t1.z), Vector3(t0.x, t1.y, t1.z), Vector3(t0.x, t1.y, t0.z)]), Vector3(-1, 0, 0))
	var ember := Color(0.52, 0.085, 0.045)
	for y in [12.35, 10.25]:
		for x in [t0.x + 0.98, t0.x + 2.12]:
			_arch(dim, walls, Vector3(x, y, t1.z), Vector3(0, 0, 1), 0.66, 1.15, ember, true)
		_arch(dim, walls, Vector3(t1.x, y, 12.45), Vector3(1, 0, 0), 0.74, 1.15, ember, true)
	_arch(lit, walls, Vector3(t0.x + 1.5, 7.45, t1.z), Vector3(0, 0, 1), 0.52, 0.85, RED)
	_arch(lit, walls, Vector3(t1.x, 7.45, 12.45), Vector3(1, 0, 0), 0.56, 0.85, RED)
	var eave := 0.24
	var peak := Vector3((t0.x + t1.x) * 0.5, 15.65, (t0.z + t1.z) * 0.5)
	var c := [Vector3(t0.x - eave, 13.72, t0.z - eave), Vector3(t1.x + eave, 13.72, t0.z - eave), Vector3(t1.x + eave, 13.72, t1.z + eave), Vector3(t0.x - eave, 13.72, t1.z + eave)]
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		var n := (a - peak).cross(b - peak).normalized()
		if n.y < 0.0:
			n = -n
		var along := (b - a).normalized()
		var foot := a + along * (peak - a).dot(along)
		var u := func(p: Vector3) -> Vector2: return Vector2((p - a).dot(along), (p - peak).dot((foot - peak).normalized()))
		roof.set_color(SLATE_DARK if i == 2 else ROOF)   # the south side lies in its own shadow
		RemakeMeshKit._tri(roof, a, b, peak, n, n, n, n, u.call(a), u.call(b), u.call(peak))
		walls.set_color(BLACK)
		RemakeMeshKit.add_polygon(walls, PackedVector3Array([a, b, b - Vector3(0, 0.09, 0), a - Vector3(0, 0.09, 0)]), Vector3(n.x, 0, n.z))

	# --- the choir: z 13.6 .. 16, its gable to the south
	var sz := 16.0
	_body(walls, roof, outline.call([[4.4, 0.0], [4.4, 2.95], [2.05, 4.85], [2.05, 5.5], [0.0, 7.1]]), 13.6, sz - 0.3)
	_body(walls, roof, outline.call([[4.45, 0.0], [4.45, 3.1], [2.08, 5.0], [2.08, 5.68], [0.0, 7.32]]), sz - 0.34, sz)
	_eaves(roof, walls, Vector2(AXIS, 7.1), Vector2(AXIS + 2.05, 5.5), 13.6, sz - 0.33)
	_eaves(roof, walls, Vector2(AXIS + 2.05, 4.85), Vector2(AXIS + 4.4, 2.95), 13.6, sz - 0.33)
	_body(walls, roof, [Vector2(AXIS + 4.4, 0.0), Vector2(AXIS + 5.7, 0.0), Vector2(AXIS + 5.7, 1.6), Vector2(AXIS + 4.4, 2.5)], 13.75, sz - 0.02)   # the lean-to
	_eaves(roof, walls, Vector2(AXIS + 4.4, 2.5), Vector2(AXIS + 5.7, 1.6), 13.75, sz)
	_arch(lit, walls, Vector3(AXIS + 0.05, 4.75, sz), Vector3(0, 0, 1), 0.58, 0.92, RED)
	lit.set_color(RED)
	var cw := Vector3(AXIS + 2.07, 5.0, 15.05)
	RemakeMeshKit.add_polygon(lit, PackedVector3Array([cw + Vector3(0, 0, 0.28), cw + Vector3(0, 0, -0.28), cw + Vector3(0, 0.36, -0.28), cw + Vector3(0, 0.36, 0.28)]), Vector3(1, 0, 0))
	_box(plain, cw + Vector3(-0.07, -0.08, -0.34), cw + Vector3(0.06, 0.0, 0.34), ROOF)

	# --- the drums: the big one with the doorway to the south-west over the trigger, a small one beside it
	var big := Vector3(door.x, 0, door.y)
	var gap := Vector2(deg_to_rad(74.0), deg_to_rad(140.0))
	_drum(walls, roof, big, 1.45, 2.75, 1.85, gap)
	_drum_window(lit, walls, big, 1.45, deg_to_rad(27.0), 1.0, 0.56, 0.86, RED)
	var small := Vector3(door.x + 2.15, 0, door.y - 0.6)
	_drum(walls, roof, small, 0.86, 2.05, 1.2)
	_drum_window(lit, walls, small, 0.86, deg_to_rad(38.0), 0.72, 0.52, 0.80, BLACK)
	lit.set_color(RED)
	RemakeMeshKit.add_bevel_box(plain, small + Vector3(cos(deg_to_rad(38.0)) * 0.88, 0.70, sin(deg_to_rad(38.0)) * 0.88), Vector3(0.16, 0.07, 0.16), 0.02)
	# what the doorway shows: the round wall inside, red from below, and the floor
	var inside := _new_st()
	for j in 16:
		var a0 := lerpf(deg_to_rad(60.0), deg_to_rad(300.0), float(j) / 16.0)
		var a1 := lerpf(deg_to_rad(60.0), deg_to_rad(300.0), float(j + 1) / 16.0)
		var d0 := Vector3(cos(a0), 0, sin(a0)) * 1.36
		var d1 := Vector3(cos(a1), 0, sin(a1)) * 1.36
		if a0 < gap.y - 0.02 and a1 > gap.x + 0.02:
			continue
		var levels := [0.0, 1.0, 1.7, 2.7]
		var lights := [Color(1.0, 0.09, 0.03), Color(0.62, 0.06, 0.025), Color(0.14, 0.03, 0.025), BLACK]
		for l in 3:
			var y0: float = levels[l]
			var y1: float = levels[l + 1]
			var nin := -(d0 + d1).normalized()
			for t in [[[d0, y0, lights[l]], [d1, y0, lights[l]], [d1, y1, lights[l + 1]]], [[d0, y0, lights[l]], [d1, y1, lights[l + 1]], [d0, y1, lights[l + 1]]]]:
				for q in [t[0], t[2], t[1]]:   # seen from inside
					inside.set_color(q[2])
					inside.set_normal(nin)
					inside.set_uv(Vector2(atan2(q[0].z, q[0].x) * 1.4, -float(q[1])))
					inside.add_vertex(big + q[0] + Vector3(0, q[1], 0))
	inside.set_color(RED)
	for j in 20:
		var a0 := TAU * float(j) / 20.0
		var a1 := TAU * float(j + 1) / 20.0
		RemakeMeshKit._tri(inside, big + Vector3(0, 0.03, 0), big + Vector3(cos(a1) * 1.4, 0.03, sin(a1) * 1.4), big + Vector3(cos(a0) * 1.4, 0.03, sin(a0) * 1.4),
			Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector2(0, 0), Vector2(cos(a1), sin(a1)) * 1.4, Vector2(cos(a0), sin(a0)) * 1.4)
	var inside_mat := _carved({"glow": 1.0, "course": 0.24, "brick": 2.2, "joint": 0.15, "spread": 0.8})
	_part(body, "DoorGlow", inside, inside_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for a in [gap.x, gap.y]:   # the door posts
		var p := big + Vector3(cos(a), 0, sin(a)) * 1.44
		_box(plain, p + Vector3(-0.07, 0, -0.07), p + Vector3(0.07, 2.3, 0.07), BLACK)

	_part(body, "Walls", walls, _carved({"course": 0.27, "brick": 2.5, "joint": 0.30, "spread": 0.55, "grain": 7.0}))
	_part(body, "Roofs", roof, _carved({"course": 0.19, "brick": 1.25, "joint": 0.42, "spread": 0.5, "grain": 5.0}))
	_part(body, "Beams", plain, _carved({"spread": 0.4}))
	_part(body, "ChurchGlow", lit, _carved({"glow": 1.0, "spread": 0.25})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_part(body, "BelfryGlow", dim, _carved({"glow": 0.55, "course": 0.2, "spread": 0.9})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- the light on the grass
	var spill := _new_st()
	var dx := door.x
	var dz := door.y
	var fire := Color(0.66, 0.14, 0.08)
	_spill(spill, PackedVector2Array([Vector2(dx - 1.15, dz + 1.0), Vector2(dx + 0.35, dz + 1.5), Vector2(dx + 0.75, dz + 4.0), Vector2(dx + 1.35, dz + 7.6),
		Vector2(dx + 0.7, dz + 9.4), Vector2(dx - 0.3, dz + 10.2), Vector2(dx - 1.1, dz + 8.2), Vector2(dx - 1.0, dz + 5.0)]), 0.95, 0.50, fire)
	_spill(spill, PackedVector2Array([Vector2(dx - 2.2, dz + 2.9), Vector2(dx - 1.95, dz + 3.0), Vector2(dx - 2.4, dz + 6.4), Vector2(dx - 2.95, dz + 6.4)]), 0.62, 0.45, fire)
	_spill(spill, PackedVector2Array([Vector2(dx + 1.9, dz + 3.0), Vector2(dx + 2.15, dz + 3.1), Vector2(dx + 2.7, dz + 6.4), Vector2(dx + 2.2, dz + 6.4)]), 0.62, 0.45, fire)
	_spill(spill, PackedVector2Array([Vector2(dx + 3.6, dz + 0.9), Vector2(dx + 4.2, dz + 0.9), Vector2(dx + 4.6, dz + 2.3), Vector2(dx + 3.9, dz + 2.4)]), 0.70, 0.6, fire)
	for cross in [[Vector2(15.9, 12.3), 3.3], [Vector2(16.4, 9.6), 2.8]]:   # the windows' crosses, long over the yard
		var o: Vector2 = cross[0]
		var len: float = cross[1]
		_spill(spill, PackedVector2Array([o + Vector2(0, -0.16), o + Vector2(len, -0.30), o + Vector2(len, 0.30), o + Vector2(0, 0.16)]), 0.62, 0.62, fire)
		_spill(spill, PackedVector2Array([o + Vector2(len * 0.62, -0.95), o + Vector2(len * 0.78, -0.95), o + Vector2(len * 0.78, 0.95), o + Vector2(len * 0.62, 0.95)]), 0.42, 0.42, fire)
	var sp := _part(body, "LightSpill", spill, _carved({"glow": 0.85, "grain": 16.0}))
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# red light spilling from the doorway onto the path and whoever stands there
	var l := OmniLight3D.new()
	l.name = "DoorLight"
	l.light_color = Color(1.0, 0.18, 0.06)
	l.light_energy = 1.1
	l.omni_range = 4.0
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	l.position = Vector3((dx - 0.3) * k.x, 0.9, (dz + 2.0) * k.y)
	root.add_child(l)
	return root

# A hole in a roof plane: `rim` holds (distance from `top` outwards, z); the plane falls by `fall` per cell. Rafters at the
# given z, and a purlin across them at `purlin` (none below zero).
static func _hole(st: SurfaceTool, rim: Array, top: Vector2, fall: float, rafters: Array, purlin: float) -> void:
	var n := Vector3(-fall, 1.0, 0.0).normalized()
	var at := func(p: Vector2, lift: float) -> Vector3: return Vector3(top.x + p.x, top.y + p.x * fall, p.y) + n * lift
	var flat := PackedVector2Array(rim)
	var tri := Geometry2D.triangulate_polygon(flat)
	st.set_color(BLACK)
	for i in range(0, tri.size(), 3):
		RemakeMeshKit.add_polygon(st, PackedVector3Array([at.call(flat[tri[i]], 0.03), at.call(flat[tri[i + 1]], 0.03), at.call(flat[tri[i + 2]], 0.03)]), n)
	st.set_color(Color(0.21, 0.21, 0.31))
	for z in rafters:
		var span := Vector2(INF, -INF)
		for i in flat.size():
			var a := flat[i]
			var b := flat[(i + 1) % flat.size()]
			if (a.y - z) * (b.y - z) <= 0.0 and absf(a.y - b.y) > 0.001:
				var x := lerpf(a.x, b.x, (z - a.y) / (b.y - a.y))
				span = Vector2(minf(span.x, x), maxf(span.y, x))
		if span.y > span.x:
			_beam(st, at.call(Vector2(span.x, z), 0.05), at.call(Vector2(span.y, z), 0.05), 0.09)
	if purlin >= 0.0:
		_beam(st, at.call(Vector2(purlin, rafters[0] - 0.4), 0.09), at.call(Vector2(purlin, rafters[-1] + 0.4), 0.09), 0.10)

# A churchyard headstone after the original's: a small dark slab that looks south, its head square, round or broken, or a
# stone cross.
static func build_headstone(seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var root := Node3D.new()
	root.name = "RemakeHeadstone"
	var st := _new_st()
	st.set_color(GRAVE_STONE * rng.randf_range(0.85, 1.2) + Color(0, 0, 0, 1))
	var kind := rng.randi() % 7
	var h := rng.randf_range(0.62, 0.80)
	if kind == 0:
		RemakeMeshKit.add_bevel_box(st, Vector3(0, h * 0.5, 0), Vector3(0.13, h, 0.12), 0.02)
		RemakeMeshKit.add_bevel_box(st, Vector3(0, h * 0.74, 0), Vector3(0.40, 0.13, 0.12), 0.02)
	else:
		var w := rng.randf_range(0.34, 0.42)
		var t := 0.13
		var out := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0)])
		if kind <= 3:      # a round head
			for i in 7:
				var a := PI * float(i) / 6.0
				out.append(Vector2(cos(a) * w * 0.5, h - w * 0.4 + sin(a) * w * 0.4))
		elif kind <= 5:    # square
			out.append_array([Vector2(w * 0.5, h), Vector2(-w * 0.5, h)])
		else:              # broken
			out.append_array([Vector2(w * 0.5, h * 0.72), Vector2(w * 0.1, h * 0.66), Vector2(-w * 0.1, h * 0.9), Vector2(-w * 0.5, h * 0.95)])
		for s in [1.0, -1.0]:
			var face := PackedVector3Array()
			for p in out:
				face.append(Vector3(p.x, p.y, t * 0.5 * s))
			var mid := Vector3(0, h * 0.4, t * 0.5 * s)
			for i in face.size():
				RemakeMeshKit.add_polygon(st, PackedVector3Array([mid, face[i], face[(i + 1) % face.size()]]), Vector3(0, 0, s))
		for i in range(1, out.size()):
			var a := out[i]
			var b := out[(i + 1) % out.size()]
			var n := Vector2(b.y - a.y, a.x - b.x).normalized()
			RemakeMeshKit.add_polygon(st, PackedVector3Array([Vector3(a.x, a.y, t * 0.5), Vector3(b.x, b.y, t * 0.5), Vector3(b.x, b.y, -t * 0.5), Vector3(a.x, a.y, -t * 0.5)]), Vector3(n.x, n.y, 0))
	_part(root, "Stone", st, _carved({"spread": 0.9, "grain": 14.0}))
	root.rotation = Vector3(rng.randf_range(-0.10, 0.10), rng.randf_range(-0.14, 0.14), rng.randf_range(-0.07, 0.07))
	return root
