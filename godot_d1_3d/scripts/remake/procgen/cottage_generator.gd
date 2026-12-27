class_name RemakeCottageGenerator
extends RefCounted

# Item 92: the nine buildings of Tristram after the original's pictures: dark rubble walls, steep straw roofs with a second
# layer on the ridge, yellow light in doors and windows that falls on the ground. SPOTS holds the cells each one stands on
# (the engine's Town never changes); everything below is written in the Town's own cells, x east and z south.
# build(kind) returns the building with its origin at SPOTS[kind].position.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const Church = preload("res://scripts/remake/procgen/church_generator.gd")
const SH_THATCH := preload("res://shaders/remake/remake_thatch.gdshader")

const SPOTS := {
	"tavern": Rect2i(46, 54, 11, 10), "forge": Rect2i(60, 56, 11, 8), "healer": Rect2i(48, 74, 8, 7), "witch": Rect2i(74, 16, 6, 6),
	"barn": Rect2i(46, 40, 9, 7), "gillian": Rect2i(37, 64, 6, 5), "south": Rect2i(67, 78, 6, 5), "northwest": Rect2i(26, 48, 5, 5),
	"east": Rect2i(70, 66, 5, 7),
}
const WALL_S := Color(0.088, 0.078, 0.100)
const WALL_E := Color(0.168, 0.153, 0.195)
const WOOD := Color(0.115, 0.115, 0.165)
const WOOD_WARM := Color(0.16, 0.115, 0.065)
const LEAF_E := Color(0.150, 0.150, 0.205)   # a door that looks east
const BLACK := Color(0.015, 0.012, 0.015)
const LAMP := Color(0.56, 0.36, 0.13)
const LAMP_DIM := Color(0.40, 0.24, 0.08)
const FLOOR_LIGHT := Color(0.36, 0.22, 0.14)

static var _thatch_mat: ShaderMaterial = null

class Sheets:
	var walls := SurfaceTool.new()    # rubble
	var thatch := SurfaceTool.new()
	var plain := SurfaceTool.new()    # wood, iron, frames
	var lit := SurfaceTool.new()      # what glows
	var spill := SurfaceTool.new()    # light on the ground
	var rng := RandomNumberGenerator.new()
	var spilt := false
	func _init(seed: int) -> void:
		rng.seed = hash(Vector2i(seed, 5081))
		for st in [walls, thatch, plain, lit, spill]:
			st.begin(Mesh.PRIMITIVE_TRIANGLES)

# A straight house: its ridge runs along x or z at `mid`, from a0 to a1; walls stand `half` away from it.
class Hall:
	var along_x: bool
	var a0: float
	var a1: float
	var mid: float
	var half: float
	var eave: float      # the straw's height over the wall's foot line
	var ridge: float
	var notch := INF     # where the eaves lift over a door in the long wall (u)
	func _init(x_: bool, a0_: float, a1_: float, mid_: float, half_: float, eave_: float, ridge_: float) -> void:
		along_x = x_; a0 = a0_; a1 = a1_; mid = mid_; half = half_; eave = eave_; ridge = ridge_
	func at(u: float, h: float, v: float) -> Vector3:
		return Vector3(u, h, mid + v) if along_x else Vector3(mid + v, h, u)
	func dir(u: float, h: float, v: float) -> Vector3:
		return Vector3(u, h, v) if along_x else Vector3(v, h, u)
	func roof_h(v: float) -> float:
		return lerpf(ridge, eave, absf(v) / (half + OVER))

const OVER := 0.24
const UNDER := Color(0.40, 0.38, 0.38)      # the straw from below

static func build(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "RemakeCottage"
	var body := Node3D.new()
	body.name = "Body"
	var spot: Rect2i = SPOTS[kind]
	body.position = Vector3(-spot.position.x, 0, -spot.position.y)
	root.add_child(body)
	var s := Sheets.new(hash(kind))
	match kind:
		"tavern": _tavern(s, body)
		"forge": _forge(s, body)
		"healer": _healer(s, body)
		"witch": _witch(s, body)
		"barn": _cottage_x(s, body, Hall.new(true, 45.7, 54.8, 44.05, 1.95, 1.15, 3.65), [47.5, 50.0])
		"gillian": _cottage_x(s, body, Hall.new(true, 37.7, 42.8, 66.1, 1.95, 1.15, 3.65), [39.4])
		"south": _cottage_x(s, body, Hall.new(true, 67.7, 72.1, 80.0, 1.9, 1.15, 3.60), [69.4])
		"northwest": _cottage_z(s, body, Hall.new(false, 48.1, 52.4, 28.1, 1.85, 1.15, 3.55), 50.2)
		"east": _cottage_z(s, body, Hall.new(false, 66.2, 72.5, 72.1, 1.9, 1.15, 3.60), 70.3)
	if kind != "witch":
		Church._part(body, "Walls", s.walls, Church._carved({"course": 0.125, "brick": 2.6, "joint": 0.20, "spread": 1.2, "grain": 9.0}))
	if _thatch_mat == null:
		_thatch_mat = ShaderMaterial.new()
		_thatch_mat.shader = SH_THATCH
	if kind != "witch":   # her hut is all boards
		Church._part(body, "Thatch", s.thatch, _thatch_mat)
	Church._part(body, "Wood", s.plain, Church._carved({"spread": 0.8, "grain": 11.0}))
	Church._part(body, "WindowLight", s.lit, Church._carved({"glow": 0.9, "spread": 0.5, "grain": 6.0})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if s.spilt:
		Church._part(body, "LightSpill", s.spill, Church._carved({"glow": 0.62, "grain": 16.0})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root

static func _tone(n: Vector3) -> Color:
	return WALL_E.lerp(WALL_S, clampf(n.z, 0.0, 1.0)) if n.x >= 0.0 else WALL_S

static func _wall(s: Sheets, pts: PackedVector3Array, n: Vector3) -> void:
	s.walls.set_color(_tone(n))
	RemakeMeshKit.add_polygon(s.walls, pts, n)

static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, c: Color, bevel := 0.015) -> void:
	st.set_color(Color(c, 1.0))
	RemakeMeshKit.add_bevel_box(st, (lo + hi) * 0.5, hi - lo, bevel)

static func _light(body: Node3D, at: Vector3, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.name = "LampLight"
	l.light_color = Color(1.0, 0.62, 0.25)
	l.light_energy = energy * 0.55
	l.omni_range = reach
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	l.position = at
	body.add_child(l)

# Walls, gables and the straw of a hall; `walls` false leaves only the roof (an open porch).
static func _hall(s: Sheets, h: Hall, walls := true) -> void:
	if walls:
		var top := h.roof_h(h.half)
		for side in [-1.0, 1.0]:
			_wall(s, PackedVector3Array([h.at(h.a0, 0, h.half * side), h.at(h.a1, 0, h.half * side), h.at(h.a1, top, h.half * side), h.at(h.a0, top, h.half * side)]), h.dir(0, 0, side))
			var u: float = h.a1 if side > 0.0 else h.a0
			_wall(s, PackedVector3Array([h.at(u, 0, -h.half), h.at(u, 0, h.half), h.at(u, top, h.half), h.at(u, h.ridge - 0.1, 0), h.at(u, top, -h.half)]), h.dir(side, 0, 0))
	for side in [-1.0, 1.0]:
		_straw(s, h, side, h.half + OVER, 0.0, 0.26, 0.20)
		_straw(s, h, side, 0.62, 0.13, 0.34, 0.20)   # the second layer over the ridge

# One side of a straw roof from the ridge down to `wide`: a sheet that swells a little, with cut edges `thick` high.
static func _straw(s: Sheets, h: Hall, side: float, wide: float, lift: float, past: float, thick: float) -> void:
	var u0 := h.a0 - past
	var u1 := h.a1 + past
	var nu := maxi(int((u1 - u0) / (0.45 if h.notch == INF else 0.2)), 3)
	var nv := 2 if lift > 0.0 else 4
	var fall := (h.ridge - h.eave) / (h.half + OVER)
	var n := h.dir(0, 1.0, fall * side).normalized()
	var slant := sqrt(1.0 + fall * fall)
	var at := func(i: int, j: int) -> Vector3:
		var v := wide * float(j) / float(nv)
		var bump := sin(float(i) * 12.9898 + float(j) * 78.233 + h.mid) * 0.035
		if j == nv:
			var arch := absf(lerpf(u0, u1, float(i) / float(nu)) - h.notch) / 0.62
			v += sin(float(i) * 7.13 + h.mid * 3.0) * (0.045 if lift <= 0.0 else 0.012)   # ragged eaves
			if lift <= 0.0 and side > 0.0 and arch < 1.0:
				v -= 0.40 * sqrt(1.0 - arch * arch)
		if j == 0:
			bump = 0.05
		return h.at(lerpf(u0, u1, float(i) / float(nu)), h.ridge + lift - v * fall + bump, v * side)
	var uv := func(i: int, j: int) -> Vector2: return Vector2(lerpf(u0, u1, float(i) / float(nu)) + 3.7 * side, wide * slant * float(j) / float(nv))
	s.thatch.set_color(Color(1, 1, 1))
	for i in nu:
		for j in nv:
			var a: Vector3 = at.call(i, j)
			var b: Vector3 = at.call(i + 1, j)
			var c: Vector3 = at.call(i + 1, j + 1)
			var d: Vector3 = at.call(i, j + 1)
			RemakeMeshKit._tri(s.thatch, a, b, c, n, n, n, n, uv.call(i, j), uv.call(i + 1, j), uv.call(i + 1, j + 1))
			RemakeMeshKit._tri(s.thatch, a, c, d, n, n, n, n, uv.call(i, j), uv.call(i + 1, j + 1), uv.call(i, j + 1))
	var down := Vector3(0, -thick, 0)
	s.thatch.set_color(UNDER)
	for i in nu:   # its underside: seen in the loading picture, which looks up from the street
		for j in nv:
			var q := [at.call(i, j) + down, at.call(i + 1, j) + down, at.call(i + 1, j + 1) + down, at.call(i, j + 1) + down]
			for t in [[0, 1, 2], [0, 2, 3]]:
				RemakeMeshKit._tri(s.thatch, q[t[0]], q[t[1]], q[t[2]], -n, -n, -n, -n, uv.call(i, j), uv.call(i + 1, j), uv.call(i + 1, j + 1))
	for i in nu:   # the cut at the eaves
		var a: Vector3 = at.call(i, nv)
		var b: Vector3 = at.call(i + 1, nv)
		s.thatch.set_color(Color(0.50, 0.50, 0.52))
		RemakeMeshKit._tri(s.thatch, a, b, b + down, n, n, n, h.dir(0, 0, side), Vector2(a.x + a.z, 0), Vector2(b.x + b.z, 0), Vector2(b.x + b.z, thick))
		RemakeMeshKit._tri(s.thatch, a, b + down, a + down, n, n, n, h.dir(0, 0, side), Vector2(a.x + a.z, 0), Vector2(b.x + b.z, thick), Vector2(a.x + a.z, thick))
	for e in [0, nu]:   # and at the gables: the straw's ends, a thick dark roll
		var out := h.dir(1.0 if e == nu else -1.0, 0, 0)
		for j in nv:
			var a: Vector3 = at.call(e, j)
			var b: Vector3 = at.call(e, j + 1)
			var d2 := Vector3(0, -thick * 1.5, 0)
			s.thatch.set_color(Color(0.62, 0.60, 0.60))
			var l := wide * slant / float(nv)
			RemakeMeshKit._tri(s.thatch, a, b, b + d2, out, out, out, out, Vector2(float(j) * l, 0), Vector2(float(j + 1) * l, 0), Vector2(float(j + 1) * l, thick * 1.5))
			RemakeMeshKit._tri(s.thatch, a, b + d2, a + d2, out, out, out, out, Vector2(float(j) * l, 0), Vector2(float(j + 1) * l, thick * 1.5), Vector2(float(j) * l, thick * 1.5))

# A small gabled window that looks out of the straw on the hall's south side.
static func _dormer(s: Sheets, h: Hall, x: float) -> void:
	var v := 1.30
	var foot := h.roof_h(v)
	var front := h.at(x, foot, v)
	var d := Hall.new(false, h.at(0, 0, 0.25).z, front.z, x, 0.58, foot + 0.02, foot + 1.16)
	for side in [-1.0, 1.0]:
		_straw(s, d, side, d.half + 0.16, 0.0, 0.16, 0.15)
	s.plain.set_color(BLACK)
	RemakeMeshKit.add_polygon(s.plain, PackedVector3Array([front + Vector3(-0.60, 0.0, 0), front + Vector3(0.60, 0.0, 0), front + Vector3(0, 0.98, 0)]), Vector3(0, 0, 1))
	s.lit.set_color(LAMP_DIM)
	RemakeMeshKit.add_polygon(s.lit, PackedVector3Array([front + Vector3(-0.34, 0.05, 0.015), front + Vector3(0.44, 0.05, 0.015), front + Vector3(0.02, 0.80, 0.015)]), Vector3(0, 0, 1))
	for k in 3:
		_box(s.plain, front + Vector3(-0.12 + 0.16 * float(k), 0.03, 0.02), front + Vector3(-0.085 + 0.16 * float(k), 0.62 - 0.14 * absf(float(k) - 1.0), 0.05), BLACK, 0.0)

# A window with a light behind its bars. c = the middle of its sill on the wall, n = where the wall looks.
static func _window(s: Sheets, c: Vector3, n: Vector3, w: float, h: float, glow := LAMP) -> void:
	var along := Vector3(n.z, 0, -n.x)
	var quad := func(grow: float, lift: float) -> PackedVector3Array:
		var o := c + n * lift
		return PackedVector3Array([o - along * (w * 0.5 + grow) - Vector3(0, grow, 0), o + along * (w * 0.5 + grow) - Vector3(0, grow, 0),
			o + along * (w * 0.5 + grow) + Vector3(0, h + grow, 0), o - along * (w * 0.5 + grow) + Vector3(0, h + grow, 0)])
	s.plain.set_color(BLACK)
	RemakeMeshKit.add_polygon(s.plain, quad.call(0.06, 0.012), n)
	s.lit.set_color(glow)
	RemakeMeshKit.add_polygon(s.lit, quad.call(-0.01, 0.022), n)
	var bars := 3
	for k in bars:
		var o := c + n * 0.03 + along * w * (float(k + 1) / float(bars + 1) - 0.5)
		s.plain.set_color(BLACK)
		RemakeMeshKit.add_bevel_box(s.plain, o + Vector3(0, h * 0.5, 0), Vector3(0.035, h, 0.035), 0.0)
	RemakeMeshKit.add_bevel_box(s.plain, c + n * 0.03 + Vector3(0, h * 0.52, 0), (along * w).abs() + Vector3(0.03, 0.035, 0.03), 0.0)
	s.walls.set_color(_tone(n).lightened(0.06))
	RemakeMeshKit.add_bevel_box(s.walls, c + n * 0.04 - Vector3(0, 0.08, 0), (along * (w + 0.18)).abs() + n.abs() * 0.12 + Vector3(0, 0.10, 0), 0.02)

# A closed or open leaf with a round head; o = its foot at the hinge, along = where it reaches, n = where its face looks.
static func _leaf(s: Sheets, o: Vector3, along: Vector3, n: Vector3, w: float, h: float, c := WOOD) -> void:
	var planks := 4
	for k in planks:
		var u0 := w * float(k) / float(planks)
		var u1 := w * float(k + 1) / float(planks) - 0.012
		var top := func(u: float) -> float: return h - w * 0.5 + sqrt(maxf(w * w * 0.25 - (u - w * 0.5) * (u - w * 0.5), 0.0))
		s.plain.set_color(Color(c * (0.85 + 0.3 * float(k % 2)), 1.0))
		RemakeMeshKit.add_polygon(s.plain, PackedVector3Array([o + along * u0, o + along * u1, o + along * u1 + Vector3(0, float(top.call(u1)), 0), o + along * u0 + Vector3(0, float(top.call(u0)), 0)]), n)
	for y in [h * 0.22, h * 0.62]:
		s.plain.set_color(Color(c * 0.6, 1.0))
		RemakeMeshKit.add_bevel_box(s.plain, o + along * w * 0.5 + n * 0.02 + Vector3(0, y, 0), (along * w * 0.92).abs() + n.abs() * 0.03 + Vector3(0, 0.07, 0), 0.0)

# A round-headed doorway with the lit room behind it.
static func _doorway(s: Sheets, c: Vector3, n: Vector3, w: float, h: float) -> void:
	var along := Vector3(n.z, 0, -n.x)
	for k in 2:
		var grow := 0.07 * float(1 - k)
		var hw := w * 0.5 + grow
		var o := c + n * (0.012 + 0.012 * float(k))
		var pts := PackedVector3Array([o - along * hw, o + along * hw])
		for j in 9:
			var t := PI * float(j) / 8.0
			pts.append(o + Vector3(0, h - w * 0.5 + hw * sin(t), 0) + along * hw * cos(t))
		var st: SurfaceTool = s.plain if k == 0 else s.lit
		st.set_color(BLACK if k == 0 else LAMP)
		RemakeMeshKit.add_polygon(st, pts, n)
	s.plain.set_color(Color(0.10, 0.06, 0.02))
	for j in 5:   # the boards of the room's far wall
		RemakeMeshKit.add_bevel_box(s.plain, c + n * 0.028 + Vector3(0, 0.35 + 0.27 * float(j), 0), (along * w * 0.9).abs() + Vector3(0.012, 0.012, 0.012), 0.0)

static func _barrel(s: Sheets, at: Vector3, h := 0.72) -> void:
	s.plain.set_color(WOOD)
	RemakeMeshKit.add_cylinder(s.plain, at, 0.24, 0.29, h * 0.5, 12)
	RemakeMeshKit.add_cylinder(s.plain, at + Vector3(0, h * 0.5, 0), 0.29, 0.24, h * 0.5, 12)
	s.plain.set_color(Color(0.05, 0.05, 0.08))
	for y in [0.16, 0.80]:
		RemakeMeshKit.add_cylinder(s.plain, at + Vector3(0, h * y, 0), 0.285, 0.285, 0.045, 12)
	RemakeMeshKit.add_cylinder(s.plain, at + Vector3(0, h, 0), 0.20, 0.20, 0.008, 12)

static func _pool(s: Sheets, mid: Vector2, r: Vector2, dense: float, c := FLOOR_LIGHT) -> void:
	var pts := PackedVector2Array()
	for k in 18:
		var a := TAU * float(k) / 18.0
		pts.append(mid + Vector2(cos(a) * r.x, sin(a) * r.y) * s.rng.randf_range(0.85, 1.12))
	Church._spill(s.spill, pts, dense, dense, c)
	s.spilt = true

# --- the houses

static func _cottage_x(s: Sheets, body: Node3D, h: Hall, dormers: Array) -> void:
	_hall(s, h)
	for x in dormers:
		_dormer(s, h, x)
	var foot := Vector3(h.a1, 0, h.mid)   # the door in the east gable, ajar
	_doorway(s, foot + Vector3(0, 0, 0.10), Vector3(1, 0, 0), 0.92, 1.85)
	_leaf(s, foot + Vector3(0.04, 0, -0.40), Vector3(0.30, 0, 0.954), Vector3(0.954, 0, -0.30), 0.78, 1.85, LEAF_E)
	_pool(s, Vector2(h.a1 + 0.9, h.mid + 0.35), Vector2(0.95, 0.60), 0.55)
	_light(body, foot + Vector3(0.9, 1.0, 0.3), 0.5, 2.4)

static func _cottage_z(s: Sheets, body: Node3D, h: Hall, door: float) -> void:
	h.notch = door
	_hall(s, h)
	var c := Vector3(h.mid, h.eave + 0.62, h.a1)   # the round window in the south gable
	for k in 2:
		var st: SurfaceTool = s.plain if k == 0 else s.lit
		st.set_color(BLACK if k == 0 else LAMP_DIM)
		var r := 0.46 - 0.07 * float(k)
		var ring := PackedVector3Array()
		for j in 16:
			ring.append(c + Vector3(cos(TAU * float(j) / 16.0) * r, sin(TAU * float(j) / 16.0) * r, 0.014 + 0.012 * float(k)))
		RemakeMeshKit.add_polygon(st, ring, Vector3(0, 0, 1))
	for j in 3:
		_box(s.plain, c + Vector3(-0.22 + 0.2 * float(j), -0.40, 0.03), c + Vector3(-0.18 + 0.2 * float(j), 0.40, 0.06), BLACK, 0.0)
	_box(s.plain, c + Vector3(-0.42, -0.02, 0.03), c + Vector3(0.42, 0.02, 0.06), BLACK, 0.0)
	var foot := Vector3(h.mid + h.half, 0, door)
	_leaf(s, foot + Vector3(0.03, 0, 0.40), Vector3(0, 0, -1), Vector3(1, 0, 0), 0.80, 1.42, LEAF_E)
	s.lit.set_color(LAMP_DIM)
	RemakeMeshKit.add_polygon(s.lit, PackedVector3Array([foot + Vector3(0.06, 0.85, 0.12), foot + Vector3(0.06, 0.85, -0.12), foot + Vector3(0.06, 1.12, -0.12), foot + Vector3(0.06, 1.12, 0.12)]), Vector3(1, 0, 0))
	_barrel(s, foot + Vector3(0.45, 0, 0.95))
	_light(body, c + Vector3(0, 0, 0.8), 0.3, 1.8)

static func _tavern(s: Sheets, body: Node3D) -> void:
	var east := Hall.new(true, 48.5, 56.1, 59.4, 2.55, 2.45, 6.10)
	var south := Hall.new(false, 57.0, 63.7, 50.6, 2.10, 2.40, 6.00)
	_hall(s, east)
	_hall(s, south)
	for x in [49.85, 51.35]:
		_window(s, Vector3(x, 2.75, 63.7), Vector3(0, 0, 1), 0.86, 0.72)
	_window(s, Vector3(50.9, 1.0, 63.7), Vector3(0, 0, 1), 0.8, 0.7, BLACK)
	for y in [0.98, 2.78]:
		_window(s, Vector3(56.1, y, 58.75), Vector3(1, 0, 0), 0.74, 0.76)
		_window(s, Vector3(56.1, y, 60.25), Vector3(1, 0, 0), 0.74, 0.76, LAMP if y < 1.5 else BLACK)
	var z := 59.4 + 2.55
	_doorway(s, Vector3(54.95, 0, z), Vector3(0, 0, 1), 1.10, 2.05)
	_leaf(s, Vector3(54.36, 0, z + 0.04), Vector3(-0.25, 0, 0.97), Vector3(0.97, 0, 0.25), 0.85, 1.15, WOOD_WARM)
	_leaf(s, Vector3(53.05, 0.15, z + 0.03), Vector3(1, 0, 0), Vector3(0, 0, 1), 0.80, 1.55)
	_box(s.plain, Vector3(55.6, 1.95, z), Vector3(55.66, 2.0, z + 0.34), WOOD)   # the lamp on its arm
	_box(s.lit, Vector3(55.56, 1.70, z + 0.24), Vector3(55.70, 1.90, z + 0.38), LAMP)
	# the hood over the chimney hole, straw-roofed like the house
	var hood := Hall.new(false, 58.95, 59.85, 54.7, 0.40, 6.55, 7.05)
	_box(s.plain, Vector3(54.36, 5.6, 59.0), Vector3(55.04, 6.65, 59.8), WOOD)
	for side in [-1.0, 1.0]:
		_straw(s, hood, side, 0.62, 0.0, 0.14, 0.12)
	_barrel(s, Vector3(49.2, 0, 64.25), 0.95)
	_barrel(s, Vector3(50.0, 0, 64.35), 0.95)
	_pool(s, Vector2(54.9, 63.9), Vector2(2.1, 1.75), 0.55, Color(0.30, 0.20, 0.165))
	_pool(s, Vector2(55.1, 63.4), Vector2(0.85, 1.55), 0.80, Color(0.46, 0.28, 0.14))
	_light(body, Vector3(55.0, 1.3, 63.3), 1.5, 4.6)

static func _forge(s: Sheets, body: Node3D) -> void:
	var hall := Hall.new(true, 60.3, 70.8, 58.35, 1.95, 1.05, 3.45)
	var porch := Hall.new(false, 58.6, 63.85, 62.6, 1.72, 1.32, 3.55)
	_hall(s, hall)
	_hall(s, porch, false)
	_window(s, Vector3(70.8, 1.05, 57.7), Vector3(1, 0, 0), 0.62, 0.70)
	_window(s, Vector3(70.8, 1.05, 58.75), Vector3(1, 0, 0), 0.62, 0.70)
	for x in [60.95, 64.25]:   # the porch: posts, a tie beam, and the light of the fire on the wall behind it
		_box(s.plain, Vector3(x - 0.10, 0, 63.55), Vector3(x + 0.10, 1.45, 63.75), WOOD)
	_box(s.plain, Vector3(60.95, 1.98, 63.56), Vector3(64.25, 2.12, 63.70), WOOD * 0.7)
	var z := 58.35 + 1.95
	s.lit.set_color(Color(0.34, 0.19, 0.06))
	RemakeMeshKit.add_polygon(s.lit, PackedVector3Array([Vector3(61.0, 0, z + 0.015), Vector3(64.2, 0, z + 0.015), Vector3(64.2, 1.5, z + 0.015), Vector3(61.0, 1.5, z + 0.015)]), Vector3(0, 0, 1))
	_box(s.plain, Vector3(61.1, 0, z + 0.1), Vector3(61.9, 0.75, z + 0.7), WALL_S)                    # the hearth
	_box(s.lit, Vector3(61.2, 0.72, z + 0.2), Vector3(61.8, 0.82, z + 0.6), Color(1.0, 0.30, 0.05))
	_box(s.plain, Vector3(61.0, 0.62, 61.6), Vector3(61.9, 0.70, 62.9), WOOD_WARM * 0.6)                # the table
	for p in [Vector2(61.05, 61.7), Vector2(61.8, 61.7), Vector2(61.05, 62.8), Vector2(61.8, 62.8)]:
		_box(s.plain, Vector3(p.x - 0.04, 0, p.y - 0.04), Vector3(p.x + 0.04, 0.63, p.y + 0.04), WOOD * 0.7)
	s.plain.set_color(Color(0.09, 0.09, 0.13))                                                         # the anvil on its block
	RemakeMeshKit.add_cylinder(s.plain, Vector3(63.55, 0, 61.5), 0.20, 0.17, 0.42, 10)
	RemakeMeshKit.add_bevel_box(s.plain, Vector3(63.55, 0.55, 61.5), Vector3(0.62, 0.14, 0.20), 0.04)
	RemakeMeshKit.add_bevel_box(s.plain, Vector3(63.55, 0.45, 61.5), Vector3(0.26, 0.10, 0.16), 0.03)
	s.plain.set_color(WOOD_WARM * 0.7 + Color(0, 0, 0, 1))                                             # a stool
	RemakeMeshKit.add_cylinder(s.plain, Vector3(65.0, 0.46, 61.8), 0.17, 0.17, 0.05, 10)
	for k in 3:
		var a := TAU * float(k) / 3.0
		_box(s.plain, Vector3(65.0 + cos(a) * 0.12 - 0.02, 0, 61.8 + sin(a) * 0.12 - 0.02), Vector3(65.0 + cos(a) * 0.12 + 0.02, 0.47, 61.8 + sin(a) * 0.12 + 0.02), WOOD)
	var d := (hall.ridge - hall.eave) / (hall.half + OVER)
	for x in [65.7, 66.15]:   # a ladder against the eaves
		Church._beam(_tinted(s.plain, WOOD), Vector3(x, 0, 61.2), Vector3(x, 1.9, 60.2 - 0.9 / maxf(d, 0.1) * 0.35), 0.055)
	for k in 6:
		var t := (float(k) + 0.6) / 6.4
		Church._beam(_tinted(s.plain, WOOD), Vector3(65.7, 1.9 * t, lerpf(61.2, 59.93, t)), Vector3(66.15, 1.9 * t, lerpf(61.2, 59.93, t)), 0.045)
	_pool(s, Vector2(62.7, 62.4), Vector2(2.0, 2.1), 0.60, Color(0.26, 0.155, 0.08))
	_pool(s, Vector2(65.2, 62.6), Vector2(1.5, 1.4), 0.60, Color(0.34, 0.21, 0.125))
	_light(body, Vector3(62.9, 1.1, 62.0), 1.4, 3.8)

static func _tinted(st: SurfaceTool, c: Color) -> SurfaceTool:
	st.set_color(Color(c, 1.0))
	return st

static func _healer(s: Sheets, body: Node3D) -> void:
	var lo := Vector2(48.9, 75.0)
	var hi := Vector2(55.0, 80.8)
	var top := 2.15
	_wall(s, PackedVector3Array([Vector3(lo.x, 0, hi.y), Vector3(hi.x, 0, hi.y), Vector3(hi.x, top, hi.y), Vector3(lo.x, top, hi.y)]), Vector3(0, 0, 1))
	_wall(s, PackedVector3Array([Vector3(hi.x, 0, hi.y), Vector3(hi.x, 0, lo.y), Vector3(hi.x, top, lo.y), Vector3(hi.x, top, hi.y)]), Vector3(1, 0, 0))
	_wall(s, PackedVector3Array([Vector3(lo.x, 0, lo.y), Vector3(hi.x, 0, lo.y), Vector3(hi.x, top, lo.y), Vector3(lo.x, top, lo.y)]), Vector3(0, 0, -1))
	_wall(s, PackedVector3Array([Vector3(lo.x, 0, lo.y), Vector3(lo.x, 0, hi.y), Vector3(lo.x, top, hi.y), Vector3(lo.x, top, lo.y)]), Vector3(-1, 0, 0))
	# a hipped roof: four sheets that meet in a short ridge
	var e := 0.36
	var c := [Vector3(lo.x - e, 2.0, lo.y - e), Vector3(hi.x + e, 2.0, lo.y - e), Vector3(hi.x + e, 2.0, hi.y + e), Vector3(lo.x - e, 2.0, hi.y + e)]
	var r0 := Vector3(51.95, 4.8, 76.5)
	var r1 := Vector3(51.95, 4.8, 79.2)
	for f in [[c[0], c[1], r0, r0], [c[1], c[2], r1, r0], [c[2], c[3], r1, r1], [c[3], c[0], r0, r1]]:
		_hip_sheet(s, f[0], f[1], f[2], f[3])
	Church._beam(_tinted(s.thatch, Color(0.85, 0.85, 0.85)), r0, r1, 0.22)
	for x in [50.75, 53.0]:
		_window(s, Vector3(x, 1.0, hi.y), Vector3(0, 0, 1), 0.86, 0.74)
	_window(s, Vector3(hi.x, 1.0, 76.75), Vector3(1, 0, 0), 0.92, 0.80)
	_doorway(s, Vector3(hi.x, 0, 79.55), Vector3(1, 0, 0), 1.0, 1.9)
	_leaf(s, Vector3(hi.x + 0.10, 0, 78.98), Vector3(0.28, 0, -0.96), Vector3(0.96, 0, 0.28), 0.98, 1.85, LEAF_E)
	s.plain.set_color(Color(0.20, 0.14, 0.09))
	RemakeMeshKit.add_bevel_box(s.plain, Vector3(55.95, 0.03, 79.5), Vector3(0.75, 0.05, 1.05), 0.02)   # the mat
	_pool(s, Vector2(56.0, 79.9), Vector2(1.45, 1.05), 0.60, Color(0.36, 0.225, 0.16))
	_light(body, Vector3(56.0, 1.2, 79.6), 1.1, 3.6)

static func _hip_sheet(s: Sheets, a: Vector3, b: Vector3, rb: Vector3, ra: Vector3) -> void:
	var along := (b - a).normalized()
	var n := (b - a).cross(ra - a).normalized()
	if n.y < 0.0:
		n = -n
	var down := (a - ra) - along * (a - ra).dot(along)
	var slant := down.length()
	var steps := 4
	var cols := 12
	var at := func(i: int, j: int) -> Vector3:
		var t := float(j) / float(steps)
		var p := ra.lerp(a, t).lerp(rb.lerp(b, t), float(i) / float(cols))
		if j == steps:
			p += down.normalized() * sin(float(i) * 7.13 + a.x) * 0.04
		elif j > 0 and i > 0 and i < cols:
			p += n * sin(float(i) * 12.9898 + float(j) * 78.233) * 0.035
		return p
	var uv := func(p: Vector3) -> Vector2: return Vector2((p - a).dot(along) + a.x * 0.37, slant + (p - a).dot(down.normalized()))
	var under := Vector3(0, -0.22, 0)
	for i in cols:
		for j in steps:
			var q := [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
			for t in [[0, 1, 2], [0, 2, 3]]:
				if (q[t[0]] as Vector3).distance_to(q[t[1]]) > 0.001:
					s.thatch.set_color(Color(1, 1, 1))
					RemakeMeshKit._tri(s.thatch, q[t[0]], q[t[1]], q[t[2]], n, n, n, n, uv.call(q[t[0]]), uv.call(q[t[1]]), uv.call(q[t[2]]))
					s.thatch.set_color(UNDER)
					RemakeMeshKit._tri(s.thatch, q[t[0]] + under, q[t[1]] + under, q[t[2]] + under, -n, -n, -n, -n, uv.call(q[t[0]]), uv.call(q[t[1]]), uv.call(q[t[2]]))
		var e0: Vector3 = at.call(i, steps)
		var e1: Vector3 = at.call(i + 1, steps)
		var out := Vector3(n.x, 0, n.z).normalized()
		s.thatch.set_color(Color(0.50, 0.50, 0.52))
		var drop := Vector3(0, -0.22, 0)
		RemakeMeshKit._tri(s.thatch, e0, e1, e1 + drop, out, out, out, out, Vector2(e0.x + e0.z, 0), Vector2(e1.x + e1.z, 0), Vector2(e1.x + e1.z, 0.22))
		RemakeMeshKit._tri(s.thatch, e0, e1 + drop, e0 + drop, out, out, out, out, Vector2(e0.x + e0.z, 0), Vector2(e1.x + e1.z, 0.22), Vector2(e0.x + e0.z, 0.22))

# Adria's hut: boards with light in the gaps, a flat plank roof, a counter full of bottles, and the kettle beside it.
static func _witch(s: Sheets, body: Node3D) -> void:
	var x0 := 75.2
	var x1 := 78.7
	var z0 := 16.8
	var z1 := 21.2
	var top := func(z: float) -> float: return lerpf(1.95, 2.75, (z - z0) / (z1 - z0))
	var dark := Color(0.075, 0.073, 0.105)
	var pale := Color(0.150, 0.150, 0.195)
	var glow := Color(0.48, 0.33, 0.09)
	_box(s.lit, Vector3(x0 + 0.12, 0.02, z0 + 0.12), Vector3(x1 - 0.12, 1.85, z1 - 0.12), glow, 0.0)
	var x := x0
	while x < x1 - 0.05:
		var w := minf(s.rng.randf_range(0.20, 0.30), x1 - x)
		var h: float = float(top.call(z1)) - s.rng.randf_range(0.0, 0.06)
		_box(s.plain, Vector3(x, 0, z1 - 0.06), Vector3(x + w - 0.006, h, z1), dark * s.rng.randf_range(0.8, 1.2), 0.008)
		if s.rng.randf() < 0.30:   # light in a gap between two boards
			var foot := s.rng.randf_range(0.0, 0.9)
			_box(s.lit, Vector3(x + w - 0.022, foot, z1 - 0.02), Vector3(x + w + 0.012, foot + s.rng.randf_range(0.6, 1.2), z1 + 0.006), glow, 0.0)
		x += w
	var z := z0
	while z < z1 - 0.05:
		var w := minf(s.rng.randf_range(0.18, 0.26), z1 - z)
		var mid := z + w * 0.5
		var foot := 1.32 if (mid > 20.05 and mid < 20.75) or (mid > 18.25 and mid < 18.85) else 0.0   # two low openings
		_box(s.plain, Vector3(x1 - 0.06, foot, z), Vector3(x1, float(top.call(z)) - 0.03, z + w - 0.006), pale * s.rng.randf_range(0.75, 1.15), 0.008)
		z += w
	_box(s.lit, Vector3(x1 - 0.02, 1.45, 18.05), Vector3(x1 + 0.006, 2.05, 18.17), glow, 0.0)
	Church._beam(_tinted(s.plain, dark), Vector3(x1 + 0.05, 0.75, 17.95), Vector3(x1 + 0.05, 1.45, 18.95), 0.14)   # a loose board
	for shelf in [[18.92, 20.02, 0.50], [18.92, 20.02, 0.92], [18.92, 19.95, 1.34], [17.0, 17.85, 1.30], [20.78, 21.25, 1.36], [20.78, 21.25, 0.52]]:
		_box(s.plain, Vector3(x1 - 0.02, shelf[2] - 0.05, shelf[0]), Vector3(x1 + 0.30, shelf[2], shelf[1]), pale * 0.85)
		var at: float = shelf[0] + 0.12
		while at < shelf[1] - 0.06:   # her bottles
			if s.rng.randf() < 0.8:
				var c: Color = [Color(0.36, 0.23, 0.05), Color(0.09, 0.19, 0.06), Color(0.29, 0.075, 0.04), Color(0.13, 0.14, 0.20)][s.rng.randi() % 4]
				var p := Vector3(x1 + s.rng.randf_range(0.12, 0.20), shelf[2], at)
				var r := s.rng.randf_range(0.055, 0.08)
				s.plain.set_color(Color(c, 1.0))
				RemakeMeshKit.add_cylinder(s.plain, p, r, r * 0.75, r * 2.0, 8)
				RemakeMeshKit.add_cylinder(s.plain, p + Vector3(0, r * 2.0, 0), 0.022, 0.026, 0.07, 6)
			at += s.rng.randf_range(0.15, 0.21)
	z = z0 - 0.15
	while z < z1 + 0.2:   # the roof's boards run east
		var w := s.rng.randf_range(0.22, 0.32)
		var gap := 0.045 if s.rng.randf() < 0.22 else 0.0
		var y0: float = top.call(z)
		var y1: float = top.call(z + w - gap)
		var a := x0 - s.rng.randf_range(0.12, 0.28)
		var b := x1 + s.rng.randf_range(0.16, 0.34)
		s.plain.set_color(Color(Color(0.175, 0.165, 0.215) * s.rng.randf_range(0.75, 1.2), 1.0))
		var up := Vector3(0, 1, -(y1 - y0) / w).normalized()
		RemakeMeshKit.add_polygon(s.plain, PackedVector3Array([Vector3(a, y0 + 0.06, z), Vector3(b, y0 + 0.06, z), Vector3(b, y1 + 0.06, z + w - gap), Vector3(a, y1 + 0.06, z + w - gap)]), up)
		s.plain.set_color(BLACK)
		RemakeMeshKit.add_polygon(s.plain, PackedVector3Array([Vector3(b, y0 + 0.06, z), Vector3(b, y1 + 0.06, z + w - gap), Vector3(b, y1, z + w - gap), Vector3(b, y0, z)]), Vector3(1, 0, 0))
		z += w
	_box(s.plain, Vector3(x0 - 0.2, float(top.call(z1)) - 0.03, z1 + 0.02), Vector3(x1 + 0.2, float(top.call(z1)) + 0.05, z1 + 0.14), dark)
	# the kettle in its frame
	var kx := 81.35
	for kz in [17.1, 18.9]:
		_box(s.plain, Vector3(kx - 0.07, 0, kz - 0.07), Vector3(kx + 0.07, 1.75, kz + 0.07), WOOD)
	_box(s.plain, Vector3(kx - 0.07, 1.68, 16.9), Vector3(kx + 0.07, 1.82, 19.1), WOOD)
	_box(s.plain, Vector3(kx - 0.015, 1.1, 17.985), Vector3(kx + 0.015, 1.7, 18.015), BLACK, 0.0)
	s.plain.set_color(Color(0.105, 0.115, 0.170))
	RemakeMeshKit.add_blob(s.plain, Vector3(kx, 0.68, 18.0), Vector3(0.46, 0.42, 0.46), s.rng, 2, 0.0)
	RemakeMeshKit.add_cylinder(s.plain, Vector3(kx, 1.0, 18.0), 0.30, 0.34, 0.10, 14)
	s.plain.set_color(BLACK)
	RemakeMeshKit.add_cylinder(s.plain, Vector3(kx, 1.09, 18.0), 0.27, 0.27, 0.015, 14)
	s.plain.set_color(Color(0.05, 0.045, 0.05))   # burnt-out coals
	for k in 9:
		RemakeMeshKit.add_blob(s.plain, Vector3(kx + s.rng.randf_range(-0.35, 0.35), 0.03, 18.0 + s.rng.randf_range(-0.35, 0.35)), Vector3.ONE * s.rng.randf_range(0.05, 0.09), s.rng, 0, 0.2)
	_pool(s, Vector2(79.8, 19.6), Vector2(1.1, 1.5), 0.42, Color(0.27, 0.20, 0.08))
	_light(body, Vector3(79.7, 1.1, 19.4), 0.9, 3.2)
