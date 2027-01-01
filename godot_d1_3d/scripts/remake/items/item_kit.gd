extends RefCounted

# Mesh builder of the Definitive items (plan item 93). A part is written where it is seen in the item's bag picture: x to the
# right, y DOWN, 28 units to a bag cell; depth z towards the viewer. commit() gives one mesh in cells, centred on the
# picture, +Y up, +Z to the viewer. The basic shape is the loft: stations [x, y, half width, half depth(, z)] along a
# path, joined by one section. Rule #12: shapes are written by hand here, nothing is read from the original art.

const CELL := 28.0
const SHADER := preload("res://shaders/remake/remake_item.gdshader")

# Surface patterns drawn by the shader over the paint (UV.x).
const PATTERNS := {"": 0.0, "mail": 1.0, "scales": 2.0, "wrap": 3.0, "grain": 4.0, "engraved": 5.0, "leather": 6.0, "folds": 7.0, "quilt": 8.0, "script": 9.0, "cow": 10.0}

# name -> [colour, metal, roughness(, pattern)]
const INKS := {
	"steel": [Color(0.50, 0.51, 0.54), 0.80, 0.34], "bright": [Color(0.74, 0.75, 0.78), 0.75, 0.28],
	"iron": [Color(0.33, 0.34, 0.36), 0.75, 0.42], "dark": [Color(0.17, 0.17, 0.19), 0.45, 0.36],
	"black": [Color(0.075, 0.075, 0.085), 0.12, 0.34], "pit": [Color(0.03, 0.025, 0.02), 0.0, 1.0],
	"gold": [Color(0.74, 0.62, 0.35), 0.70, 0.34], "brass": [Color(0.46, 0.39, 0.21), 0.65, 0.44],
	"silver": [Color(0.70, 0.71, 0.74), 0.80, 0.26], "bluesteel": [Color(0.48, 0.53, 0.74), 0.70, 0.32],
	"maroon": [Color(0.36, 0.11, 0.11), 0.0, 0.50], "red": [Color(0.56, 0.06, 0.07), 0.0, 0.45],
	"orange": [Color(0.56, 0.18, 0.04), 0.0, 0.55], "brown": [Color(0.27, 0.13, 0.07), 0.0, 0.65],
	"rose": [Color(0.55, 0.24, 0.25), 0.0, 0.50],
	"wood": [Color(0.42, 0.35, 0.20), 0.0, 0.75, "grain"], "darkwood": [Color(0.24, 0.18, 0.09), 0.0, 0.75, "grain"],
	"blue": [Color(0.27, 0.33, 0.55), 0.1, 0.45], "navy": [Color(0.10, 0.12, 0.25), 0.0, 0.45],
	"royal": [Color(0.03, 0.03, 0.62), 0.2, 0.40], "yellow": [Color(0.78, 0.75, 0.05), 0.2, 0.40],
	"bone": [Color(0.67, 0.59, 0.38), 0.0, 0.50], "white": [Color(0.80, 0.80, 0.79), 0.0, 0.45],
	"grey": [Color(0.42, 0.42, 0.43), 0.0, 0.80], "paper": [Color(0.55, 0.49, 0.31), 0.0, 0.90],
	"ruby": [Color(0.78, 0.02, 0.03), 0.15, 0.10], "sapphire": [Color(0.12, 0.15, 0.90), 0.15, 0.10],
	"glass": [Color(0.20, 0.22, 0.24), 0.30, 0.10], "cork": [Color(0.50, 0.20, 0.20), 0.0, 0.75],
	"rope": [Color(0.40, 0.33, 0.18), 0.0, 0.85, "wrap"],
	"mail": [Color(0.62, 0.63, 0.65), 0.60, 0.38, "mail"], "darkmail": [Color(0.36, 0.37, 0.40), 0.60, 0.42, "mail"],
	"leather": [Color(0.42, 0.17, 0.06), 0.0, 0.58, "leather"], "blackleather": [Color(0.12, 0.12, 0.13), 0.12, 0.38, "leather"],
}

static var _material: ShaderMaterial = null

var _w := CELL
var _h := CELL
var _st := SurfaceTool.new()
var _col := Color.WHITE
var _uv2 := Vector2.ZERO
var _uv := Vector2.ZERO
var _parts := 1   # smooth group of the next part: parts that touch keep their own edges
var _xf: Array[Transform3D] = []


func _init(w_cells: int = 1, h_cells: int = 1) -> void:
	_w = float(w_cells) * CELL
	_h = float(h_cells) * CELL
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ink("steel")


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	return _material


## The paint of the parts that follow: a name of INKS, times `shade`. "red/wrap" is red with another pattern.
func ink(name: String, shade := 1.0, pattern := "") -> void:
	if "/" in name:
		pattern = name.get_slice("/", 1)
		name = name.get_slice("/", 0)
	var e: Array = INKS[name]
	paint((e[0] as Color) * shade, e[1], e[2], pattern if pattern != "" else (e[3] if e.size() > 3 else ""))


func paint(c: Color, metal := 0.0, rough := 0.7, pattern := "") -> void:
	_uv = Vector2(PATTERNS[pattern], 0.0)
	_col = Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0))
	_uv2 = Vector2(metal, rough)


## Turns what follows about the point (x, y, z) of the picture (degrees), until pop().
func turn(x: float, y: float, rot_deg: Vector3, z := 0.0) -> void:
	var c := Vector3(x, -y, z)
	var b := Basis.from_euler(rot_deg * (PI / 180.0))
	var t := Transform3D(b, c - b * c)
	_xf.append(t if _xf.is_empty() else _xf[-1] * t)


## Mirrors what follows about the upright line at x when `on`, until pop(): for m in 2: k.mirror(28, m == 1) … k.pop()
func mirror(x: float, on := true) -> void:
	var t := Transform3D.IDENTITY
	if on:
		t = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3(2.0 * x, 0, 0))
	_xf.append(t if _xf.is_empty() else _xf[-1] * t)


func pop() -> void:
	_xf.pop_back()


func _tri(a: Vector3, b: Vector3, c: Vector3, group: int, ca := Color(-1, 0, 0), cb := Color(-1, 0, 0), cc := Color(-1, 0, 0)) -> void:
	var order := [[a, ca], [b, cb], [c, cc]]
	if not _xf.is_empty() and _xf[-1].basis.determinant() < 0.0:
		order = [[a, ca], [c, cc], [b, cb]]
	for p: Array in order:
		var v: Vector3 = p[0]
		if not _xf.is_empty():
			v = _xf[-1] * v
		_st.set_smooth_group(group)
		_st.set_color(_col if (p[1] as Color).r < 0.0 else p[1])
		_st.set_uv(_uv)
		_st.set_uv2(_uv2)
		_st.add_vertex(Vector3((v.x - _w * 0.5) / CELL, (v.y + _h * 0.5) / CELL, v.z / CELL))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, group: int) -> void:
	_tri(a, b, c, group)
	_tri(a, c, d, group)


## Stations [x, y, half width, half depth(, z)] joined along their path. opts:
##   section "round" (default) | "ridge" (a blade: two edges, a ridge on each side) | "flat" (a bar)
##   sides   of a round section (10)
##   level   true: the width runs along x at every station (torsos, helms, bottles), else across the path
##   inks    painted per piece between two stations, repeating (wraps, stripes)
##   open    true: no lids at the ends
##   closed  true: the last station joins the first (rings)
##   curve   pieces per station gap: the path and the widths run through the stations as a curve
func loft(stations: Array, opts := {}) -> void:
	var section: String = opts.get("section", "round")
	var inks: Array = opts.get("inks", [])
	var fine := int(opts.get("curve", 1))
	if fine > 1 and stations.size() > 2:
		stations = _curve(stations, fine)
	else:
		fine = 1
	var ring := PackedVector2Array()
	if section == "round":
		var sides := int(opts.get("sides", 10))
		for i in sides:
			ring.append(Vector2(cos(TAU * i / sides), sin(TAU * i / sides)))
	elif section == "ridge":
		ring = PackedVector2Array([Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)])
	else:
		ring = PackedVector2Array([Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)])
	_parts += 1
	var group := _parts if section == "round" else 0xFFFFFFFF
	var n := stations.size()
	var closed: bool = opts.get("closed", false)
	var c: Array[Vector3] = []
	for s: Array in stations:
		c.append(Vector3(s[0], -float(s[1]), float(s[4]) if s.size() > 4 else 0.0))
	var rows: Array[PackedVector3Array] = []
	for i in n:
		var before := c[(i - 1 + n) % n] if closed or i > 0 else c[i]
		var after := c[(i + 1) % n] if closed or i < n - 1 else c[i]
		var along := (after - before).normalized() if after != before else Vector3.DOWN
		var side := Vector3.RIGHT
		if not opts.get("level", false):
			side = Vector3.BACK.cross(along)
			side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
		var deep := along.cross(side).normalized() if not opts.get("level", false) else Vector3.BACK
		var row := PackedVector3Array()
		for q in ring:
			row.append(c[i] + side * (q.x * float(stations[i][2])) + deep * (q.y * float(stations[i][3])))
		rows.append(row)
	var m := ring.size()
	var keep := [_col, _uv2, _uv]
	for i in (n if closed else n - 1):
		if not inks.is_empty():
			ink(inks[(i / fine) % inks.size()])
		var a := rows[i]
		var b := rows[(i + 1) % n]
		var down: bool = opts.get("level", false) and c[(i + 1) % n].y > c[i].y
		for j in m:
			var j2 := (j + 1) % m
			if down:
				_quad(a[j], a[j2], b[j2], b[j], group)
			else:
				_quad(a[j], b[j], b[j2], a[j2], group)
	if not closed and not opts.get("open", false):
		var up: bool = opts.get("level", false) and c[n - 1].y > c[0].y
		for end in 2:
			var row := rows[0] if end == 0 else rows[n - 1]
			var mid := c[0] if end == 0 else c[n - 1]
			for j in m:
				var j2 := (j + 1) % m
				if (end == 0) != up:
					_tri(mid, row[j], row[j2], 0xFFFFFFFF)
				else:
					_tri(mid, row[j2], row[j], 0xFFFFFFFF)
	_col = keep[0]
	_uv2 = keep[1]
	_uv = keep[2]


## The stations as a curve (Catmull-Rom) with `fine` pieces to each gap.
static func _curve(stations: Array, fine: int) -> Array:
	var out: Array = []
	var n := stations.size()
	for i in n - 1:
		var a: Array = stations[maxi(i - 1, 0)]
		var b: Array = stations[i]
		var c: Array = stations[i + 1]
		var d: Array = stations[mini(i + 2, n - 1)]
		for s in fine:
			var t := float(s) / float(fine)
			var row: Array = []
			for q in 5:
				var v := cubic_interpolate(b[q] if b.size() > q else 0.0, c[q] if c.size() > q else 0.0, a[q] if a.size() > q else 0.0, d[q] if d.size() > q else 0.0, t)
				row.append(maxf(v, 0.05) if q == 2 or q == 3 else v)
			out.append(row)
	out.append(stations[n - 1])
	return out


## A flat piece from its outline [[x, y(, ink)], ...], `depth` thick, its front at z + depth. A point with an ink of
## its own colours the plate around it (a bright cutting edge on a dark axe); between two "bright" or "white" points
## the outline is a curve. The front and the rim share their normals, so the plate reads as swelling, not as a card.
func plate(outline: Array, depth: float, z := 0.0) -> void:
	outline = _curved_edges(outline)
	_parts += 1
	var pts := PackedVector2Array()
	var cols: Array[Color] = []
	for p: Array in outline:
		pts.append(Vector2(p[0], -float(p[1])))
		cols.append((INKS[p[2]][0] as Color) if p.size() > 2 else _col)
	if Geometry2D.is_polygon_clockwise(pts):
		pts.reverse()
		cols.reverse()
	var idx := Geometry2D.triangulate_polygon(pts)
	var f := z + depth
	for i in range(0, idx.size(), 3):
		var a := idx[i]
		var b := idx[i + 1]
		var c := idx[i + 2]
		if (pts[b] - pts[a]).cross(pts[c] - pts[a]) > 0.0:
			var t := b
			b = c
			c = t
		_tri(_at(pts[a], f), _at(pts[b], f), _at(pts[c], f), _parts, cols[a], cols[b], cols[c])
		_tri(_at(pts[a], z), _at(pts[c], z), _at(pts[b], z), 0xFFFFFFFF, cols[a], cols[c], cols[b])
	for i in pts.size():
		var j := (i + 1) % pts.size()
		_tri(_at(pts[i], f), _at(pts[j], f), _at(pts[j], z), _parts, cols[i], cols[j], cols[j])
		_tri(_at(pts[i], f), _at(pts[j], z), _at(pts[i], z), _parts, cols[i], cols[j], cols[i])


static func _curved_edges(outline: Array) -> Array:
	var out: Array = []
	var n := outline.size()
	for i in n:
		var b: Array = outline[i]
		var c: Array = outline[(i + 1) % n]
		out.append(b)
		if b.size() < 3 or c.size() < 3 or b[2] != c[2] or not (b[2] in ["bright", "white"]):
			continue
		var a: Array = outline[(i - 1 + n) % n]
		var d: Array = outline[(i + 2) % n]
		if a.size() < 3 or a[2] != b[2]:
			a = [2.0 * b[0] - c[0], 2.0 * b[1] - c[1]]
		if d.size() < 3 or d[2] != c[2]:
			d = [2.0 * c[0] - b[0], 2.0 * c[1] - b[1]]
		for t: float in [0.25, 0.5, 0.75]:
			out.append([cubic_interpolate(b[0], c[0], a[0], d[0], t), cubic_interpolate(b[1], c[1], a[1], d[1], t), b[2]])
	return out


static func _at(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z)


## A ring in the picture's plane: middle, radius, half width and half depth of the band. `ry` squashes it, opts.z lifts it.
func torus(x: float, y: float, r: float, hw: float, d: float, ry := -1.0, opts := {}) -> void:
	var seg := int(opts.get("seg", 20))
	var st: Array = []
	for i in seg:
		var a := TAU * float(i) / float(seg)
		st.append([x + cos(a) * r, y + sin(a) * (r if ry < 0.0 else ry), hw, d, float(opts.get("z", 0.0))])
	var o: Dictionary = opts.duplicate()
	o["closed"] = true
	if not o.has("sides"):
		o["sides"] = 8
	loft(st, o)


func ball(x: float, y: float, r: float, ry := -1.0, rz := -1.0, z := 0.0, sides := 10) -> void:
	var h := r if ry < 0.0 else ry
	var dz := r if rz < 0.0 else rz
	var st: Array = []
	var rows := maxi(sides / 2, 3)
	for i in rows + 1:
		var a := PI * float(i) / float(rows)
		st.append([x, y - cos(a) * h, sin(a) * r, sin(a) * dz, z])
	loft(st, {"level": true, "sides": sides, "open": true})


## A cut stone: a ball with few flat faces.
func gem(x: float, y: float, r: float, z := 0.0, ry := -1.0, sides := 6) -> void:
	var h := r if ry < 0.0 else ry
	var rows := [[0.35, -1.0], [1.0, -0.35], [0.0, 1.0]]
	var prev := PackedVector3Array()
	for row: Array in rows:
		var cur := PackedVector3Array()
		for i in sides:
			var a := TAU * (float(i) + 0.5) / float(sides)
			cur.append(Vector3(x + cos(a) * r * float(row[0]), -y - float(row[1]) * h, z + sin(a) * r * float(row[0])))
		if prev.is_empty():
			for i in range(1, sides - 1):
				_tri(cur[0], cur[i], cur[i + 1], 0xFFFFFFFF)
		else:
			for i in sides:
				var j := (i + 1) % sides
				_quad(prev[i], cur[i], cur[j], prev[j], 0xFFFFFFFF)
		prev = cur


func box(x: float, y: float, w: float, h: float, d: float, z := 0.0) -> void:
	loft([[x, y - h * 0.5, w * 0.5, d * 0.5, z], [x, y + h * 0.5, w * 0.5, d * 0.5, z]], {"section": "flat", "level": true})


## A cone from (x, y) to its tip.
func spike(x: float, y: float, tip_x: float, tip_y: float, r: float, z := 0.0, tip_z := 0.0) -> void:
	loft([[x, y, r, r, z], [tip_x, tip_y, 0.05, 0.05, tip_z]], {"sides": 6})


## A wire, cord or trim of one thickness through the points [x, y(, z)].
func line(points: Array, r: float, z := 0.0, opts := {}) -> void:
	var st: Array = []
	for p: Array in points:
		st.append([p[0], p[1], r, r, float(p[2]) if p.size() > 2 else z])
	var o: Dictionary = opts.duplicate()
	if not o.has("sides"):
		o["sides"] = 5
	loft(st, o)


## A straight handle from one end to the other in `n` pieces of the inks given.
func haft(x0: float, y0: float, x1: float, y1: float, r: float, inks: Array, n := 1, swell := 0.0) -> void:
	var st: Array = []
	for i in n + 1:
		var t := float(i) / float(n)
		var rr := r * (1.0 + (swell if i % 2 == 1 else 0.0))
		st.append([lerpf(x0, x1, t), lerpf(y0, y1, t), rr, rr])
	loft(st, {"inks": inks, "sides": 8})


## A band bent to a ring: its middle, its radii (z: how deep its near side comes forward; the far side goes back), the half
## of its breadth as a direction, its thickness. A crown's rim, a broad finger ring.
func hoop(x: float, y: float, r: Vector3, half: Vector3, thick: float, outside: String, inside: String, seg := 28) -> void:
	var rows: Array[PackedVector3Array] = []
	var up := Vector3(half.x, -half.y, half.z)
	for i in seg:
		var a := TAU * float(i) / float(seg)
		var out := Vector3(cos(a), -sin(a) * signf(r.y), 0.0)
		if absf(r.z) > 0.0:
			out = Vector3(cos(a), -sin(a) * 0.3, sin(a) * signf(r.z)).normalized()
		var p := Vector3(x + cos(a) * r.x, -(y + sin(a) * r.y), sin(a) * r.z)
		rows.append(PackedVector3Array([p + out * thick - up, p + out * thick + up, p - out * thick + up, p - out * thick - up, out]))
	_parts += 2
	for side in 4:
		ink(inside if side == 2 else outside)
		var group := _parts if side == 0 else (_parts - 1 if side == 2 else 0xFFFFFFFF)
		for i in seg:
			var p := rows[i]
			var q := rows[(i + 1) % seg]
			var a := p[side]
			var b := p[(side + 1) % 4]
			var c := q[(side + 1) % 4]
			var d := q[side]
			var want: Vector3 = [p[4], up, -p[4], -up][side]
			if (c - a).cross(b - a).dot(want) >= 0.0:
				_quad(a, b, c, d, group)
			else:
				_quad(a, d, c, b, group)


## A rough stone with broken faces: middle, radii, how jagged it is.
func rock(x: float, y: float, r: Vector3, z := 0.0, jag := 0.2, seed_no := 1, rows := 7, seg := 12) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_no
	var at: Array[PackedVector3Array] = []
	for j in rows + 1:
		var line_ := PackedVector3Array()
		var b := PI * float(j) / float(rows)
		var pole := r.y * (1.0 - jag * rng.randf())
		for i in seg:
			var a := TAU * (float(i) + (0.5 if j % 2 == 1 else 0.0) + rng.randf_range(-0.25, 0.25)) / float(seg)
			var k := 1.0 - jag * rng.randf()
			var p := Vector3(sin(b) * cos(a) * r.x * k, cos(b) * (pole if j == 0 or j == rows else r.y * k), sin(b) * sin(a) * r.z * k)
			line_.append(Vector3(x, -y, z) + p)
		at.append(line_)
	var mid := Vector3(x, -y, z)
	for j in rows:
		for i in seg:
			var n := (i + 1) % seg
			for t: Array in [[at[j][i], at[j][n], at[j + 1][i]], [at[j + 1][i], at[j][n], at[j + 1][n]]]:
				var a: Vector3 = t[0]
				var b: Vector3 = t[1]
				var c: Vector3 = t[2]
				var face := (c - a).cross(b - a)
				if face.length_squared() < 1e-6:
					continue
				if face.dot((a + b + c) / 3.0 - mid) >= 0.0:
					_tri(a, b, c, 0xFFFFFFFF)
				else:
					_tri(a, c, b, 0xFFFFFFFF)


## Flat faces over shared corners: corners [x, y, z], faces [[corner numbers], ink, shade]. Each face looks away from the
## middle of the corners.
func solid(corners: Array, faces: Array) -> void:
	var mid := Vector3.ZERO
	var at := PackedVector3Array()
	for c: Array in corners:
		at.append(Vector3(c[0], -float(c[1]), c[2]))
		mid += at[-1] / float(corners.size())
	for f: Array in faces:
		ink(f[1], f[2])
		var ids: Array = f[0]
		var n := Vector3.ZERO
		var out := -mid
		for i in ids.size():
			n += at[ids[(i + 1) % ids.size()]].cross(at[ids[i]])
			out += at[ids[i]] / float(ids.size())
		for i in range(1, ids.size() - 1):
			if n.dot(out) >= 0.0:
				_tri(at[ids[0]], at[ids[i]], at[ids[i + 1]], 0xFFFFFFFF)
			else:
				_tri(at[ids[0]], at[ids[i + 1]], at[ids[i]], 0xFFFFFFFF)


## Small round heads: studs, rivets, pearls. Points [x, y(, z)].
func studs(points: Array, r: float, z := 0.0, name := "silver") -> void:
	ink(name)
	for p: Array in points:
		ball(p[0], p[1], r, r, r, float(p[2]) if p.size() > 2 else z, 6)


## Links along a path.
func chain(points: Array, r: float, z := 0.0, gap := 3.0) -> void:
	for i in points.size() - 1:
		var a := Vector2(points[i][0], points[i][1])
		var b := Vector2(points[i + 1][0], points[i + 1][1])
		var n := maxi(int(a.distance_to(b) / gap), 1)
		for t in n:
			var p := a.lerp(b, (float(t) + 0.5) / float(n))
			ball(p.x, p.y, r, r * 1.3, r, z, 5)


## Two strands wound round each other along a path of [x, y, half width].
func braid(points: Array, name_a: String, name_b: String, turns: float, z := 0.0) -> void:
	var path := _curve(points, 5)
	for strand in 2:
		ink(name_a if strand == 0 else name_b)
		var st: Array = []
		for i in path.size():
			var u := float(i) / float(path.size() - 1)
			var a := u * turns * TAU + PI * strand
			var w := float(path[i][2])
			var near := Vector2(path[mini(i + 1, path.size() - 1)][0] - path[maxi(i - 1, 0)][0], path[mini(i + 1, path.size() - 1)][1] - path[maxi(i - 1, 0)][1]).normalized()
			st.append([path[i][0] - near.y * sin(a) * w * 0.55, path[i][1] + near.x * sin(a) * w * 0.55, w * 0.72, w * 0.72, z + cos(a) * w * 0.6])
		loft(st, {"sides": 6})


## A skull seen from the front, `r` the half width of its brow.
func skull(x: float, y: float, r: float, z := 0.0, name := "bone", eyes := "pit") -> void:
	ink(name)
	ball(x, y - r * 0.42, r, r * 0.98, r * 0.85, z)
	loft([[x, y + r * 0.10, r * 0.86, r * 0.5, z + r * 0.25], [x, y + r * 0.50, r * 0.80, r * 0.48, z + r * 0.28], [x, y + r * 0.80, r * 0.50, r * 0.42, z + r * 0.28], [x, y + r * 1.15, r * 0.48, r * 0.38, z + r * 0.25], [x, y + r * 1.45, r * 0.30, r * 0.25, z + r * 0.2]], {"level": true, "sides": 9})
	for s: float in [-1.0, 1.0]:
		ink(name)
		line([[x + s * r * 0.85, y - r * 0.02, z + r * 0.50], [x + s * r * 0.42, y - r * 0.12, z + r * 0.82], [x + s * r * 0.06, y + r * 0.10, z + r * 0.88]], r * 0.13)
		ball(x + s * r * 0.62, y + r * 0.52, r * 0.20, r * 0.16, r * 0.16, z + r * 0.62, 6)
		ink("pit")
		ball(x + s * r * 0.40, y + r * 0.22, r * 0.29, r * 0.24, r * 0.25, z + r * 0.62, 7)
	spike(x, y + r * 0.74, x, y + r * 0.44, r * 0.17, z + r * 0.66, z + r * 0.66)
	line([[x - r * 0.40, y + r * 1.02, z + r * 0.58], [x, y + r * 1.04, z + r * 0.70], [x + r * 0.40, y + r * 1.02, z + r * 0.58]], r * 0.06)
	for t in 4:
		line([[x + (t - 1.5) * r * 0.20, y + r * 0.90, z + r * 0.66], [x + (t - 1.5) * r * 0.20, y + r * 1.18, z + r * 0.62]], r * 0.035, 0.0, {"sides": 4})
	if eyes != "pit":
		studs([[x - r * 0.40, y + r * 0.22], [x + r * 0.40, y + r * 0.22]], r * 0.17, z + r * 0.86, eyes)
	ink(name)


func cells() -> Vector2i:
	return Vector2i(roundi(_w / CELL), roundi(_h / CELL))


## The surface, also from a background thread.
func arrays() -> Array:
	_st.generate_normals()
	_st.index()
	return _st.commit_to_arrays()


func commit() -> ArrayMesh:
	return mesh_of(arrays())


static func mesh_of(surface: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	m.surface_set_material(0, material())
	return m
