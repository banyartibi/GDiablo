class_name RemakeMeshKit
extends RefCounted

# Code-built geometry for the Remake art style. Every add_* appends triangles to a SurfaceTool begun with
# PRIMITIVE_TRIANGLES, with unit normals and UVs in world units (1 UV = 1 cell), so a material tiles by
# real size whatever the part's dimensions. Godot's front faces wind clockwise seen from the front; _tri()
# orders every triangle by the normal it is given, so callers never think about winding.

## While finite, every triangle takes this UV instead of its own: the crypt stone reads x >= 100 as "dressed stone" (see
## remake_crypt_stone.gdshader). Set it back to Vector2.INF after use.
static var flat_uv := Vector2.INF

# One triangle facing along n.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, n: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:   # counter-clockwise from the front: swap to clockwise
		var t := b; b = c; c = t
		var tn := nb; nb = nc; nc = tn
		var tu := uvb; uvb = uvc; uvc = tu
	if flat_uv != Vector2.INF:
		uva = flat_uv; uvb = flat_uv; uvc = flat_uv
	st.set_normal(na); st.set_uv(uva); st.add_vertex(a)
	st.set_normal(nb); st.set_uv(uvb); st.add_vertex(b)
	st.set_normal(nc); st.set_uv(uvc); st.add_vertex(c)

# Planar UV for a flat face: project onto the plane of its dominant axis.
static func planar_uv(p: Vector3, n: Vector3) -> Vector2:
	var a := n.abs()
	if a.x >= a.y and a.x >= a.z:
		return Vector2(p.z, -p.y)
	if a.y >= a.z:
		return Vector2(p.x, p.z)
	return Vector2(p.x, -p.y)

# A flat convex polygon (points in order around it), facing along normal, planar UVs.
static func add_polygon(st: SurfaceTool, pts: PackedVector3Array, normal: Vector3) -> void:
	var n := normal.normalized()
	for i in range(1, pts.size() - 1):
		_tri(st, pts[0], pts[i], pts[i + 1], n, n, n, n, planar_uv(pts[0], n), planar_uv(pts[i], n), planar_uv(pts[i + 1], n))

# A box with chamfered edges (flat 45-degree bevels): 6 faces, 12 edge strips, 8 corner triangles.
static func add_bevel_box(st: SurfaceTool, center: Vector3, size: Vector3, bevel: float) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.95)
	var i := h - Vector3(b, b, b)
	# corner point on the face of axis `ax` for octant s
	var pt := func(s: Vector3, ax: int) -> Vector3:
		var v := Vector3(s.x * i.x, s.y * i.y, s.z * i.z)
		v[ax] = s[ax] * h[ax]
		return center + v
	var signs := [-1.0, 1.0]
	# faces
	for ax in 3:
		for sa in signs:
			var u := (ax + 1) % 3
			var w := (ax + 2) % 3
			var quad := PackedVector3Array()
			for k in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var s := Vector3()
				s[ax] = sa; s[u] = k[0]; s[w] = k[1]
				quad.append(pt.call(s, ax))
			var n := Vector3()
			n[ax] = sa
			add_polygon(st, quad, n)
	if b <= 0.0:
		return
	# edge strips between face ax1 and face ax2, running along the third axis
	for ax1 in 3:
		for ax2 in range(ax1 + 1, 3):
			var run := 3 - ax1 - ax2
			for s1 in signs:
				for s2 in signs:
					var quad := PackedVector3Array()
					var n := Vector3()
					n[ax1] = s1; n[ax2] = s2
					for r in [-1.0, 1.0]:
						var s := Vector3()
						s[ax1] = s1; s[ax2] = s2; s[run] = r
						quad.append(pt.call(s, ax1))
					for r in [1.0, -1.0]:
						var s := Vector3()
						s[ax1] = s1; s[ax2] = s2; s[run] = r
						quad.append(pt.call(s, ax2))
					add_polygon(st, quad, n)
	# corner triangles
	for sx in signs:
		for sy in signs:
			for sz in signs:
				var s := Vector3(sx, sy, sz)
				add_polygon(st, PackedVector3Array([pt.call(s, 0), pt.call(s, 1), pt.call(s, 2)]), s)

# Two roof slabs meeting at a ridge along local X. base_center is the middle of the wall tops; size.x/.z is
# the walls' footprint; the slabs overhang it by `overhang` on every side and their top surface reaches
# ridge_height above base_center at the ridge. Slab thickness hangs below the top surface.
static func add_gable_roof(st: SurfaceTool, base_center: Vector3, size: Vector3, ridge_height: float, overhang: float) -> void:
	var hx := size.x * 0.5 + overhang
	var hz := size.z * 0.5 + overhang
	var t := clampf(ridge_height * 0.06, 0.04, 0.12)   # slab thickness
	var c := base_center
	var ridge_y := c.y + ridge_height
	# the eave sits on the slope line extended past the wall by the overhang
	var eave_y := ridge_y - ridge_height * (hz / (size.z * 0.5)) if size.z > 0.0 else c.y
	for sz in [-1.0, 1.0]:
		var ridge_a := Vector3(c.x - hx, ridge_y, c.z)
		var ridge_b := Vector3(c.x + hx, ridge_y, c.z)
		var eave_a := Vector3(c.x - hx, eave_y, c.z + sz * hz)
		var eave_b := Vector3(c.x + hx, eave_y, c.z + sz * hz)
		var up := (ridge_b - ridge_a).cross(eave_a - ridge_a).normalized()
		if up.y < 0.0:
			up = -up
		var down := Vector3(0, -t, 0)
		# top, underside, eave fascia, two gable-end edges
		var top := PackedVector3Array([ridge_a, ridge_b, eave_b, eave_a])
		_slope_quad(st, top, up)
		_slope_quad(st, PackedVector3Array([ridge_a + down, ridge_b + down, eave_b + down, eave_a + down]), -up)
		add_polygon(st, PackedVector3Array([eave_a, eave_b, eave_b + down, eave_a + down]), Vector3(0, 0, sz))
		add_polygon(st, PackedVector3Array([ridge_a, eave_a, eave_a + down, ridge_a + down]), Vector3(-1, 0, 0))
		add_polygon(st, PackedVector3Array([ridge_b, eave_b, eave_b + down, ridge_b + down]), Vector3(1, 0, 0))

# A sloped quad with UVs running along the slope (u = along the ridge, v = down the slope), so shingle
# rows follow the roof instead of a planar projection.
static func _slope_quad(st: SurfaceTool, q: PackedVector3Array, n: Vector3) -> void:
	var along := (q[1] - q[0])
	var down_slope := (q[3] - q[0])
	var ua := along.normalized()
	var va := down_slope.normalized()
	var uv := func(p: Vector3) -> Vector2:
		return Vector2((p - q[0]).dot(ua), (p - q[0]).dot(va))
	_tri(st, q[0], q[1], q[2], n, n, n, n, uv.call(q[0]), uv.call(q[1]), uv.call(q[2]))
	_tri(st, q[0], q[2], q[3], n, n, n, n, uv.call(q[0]), uv.call(q[2]), uv.call(q[3]))

# A capped, possibly tapered cylinder standing on base_center, smooth sides.
static func add_cylinder(st: SurfaceTool, base_center: Vector3, radius_bottom: float, radius_top: float, height: float, segments: int) -> void:
	var segs := maxi(segments, 3)
	var slope := (radius_bottom - radius_top) / maxf(height, 0.0001)
	var top_c := base_center + Vector3(0, height, 0)
	for k in segs:
		var a0 := TAU * float(k) / float(segs)
		var a1 := TAU * float(k + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var b0 := base_center + d0 * radius_bottom
		var b1 := base_center + d1 * radius_bottom
		var t0 := top_c + d0 * radius_top
		var t1 := top_c + d1 * radius_top
		var n0 := (d0 + Vector3(0, slope, 0)).normalized()
		var n1 := (d1 + Vector3(0, slope, 0)).normalized()
		var face_n := ((d0 + d1) * 0.5 + Vector3(0, slope, 0)).normalized()
		var r_avg := (radius_bottom + radius_top) * 0.5
		var u0 := a0 * r_avg
		var u1 := a1 * r_avg
		_tri(st, b0, b1, t1, n0, n1, n1, face_n, Vector2(u0, height), Vector2(u1, height), Vector2(u1, 0))
		_tri(st, b0, t1, t0, n0, n1, n0, face_n, Vector2(u0, height), Vector2(u1, 0), Vector2(u0, 0))
		if radius_top > 0.0:
			_tri(st, top_c, t0, t1, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, planar_uv(top_c, Vector3.UP), planar_uv(t0, Vector3.UP), planar_uv(t1, Vector3.UP))
		if radius_bottom > 0.0:
			_tri(st, base_center, b1, b0, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, planar_uv(base_center, Vector3.DOWN), planar_uv(b1, Vector3.DOWN), planar_uv(b0, Vector3.DOWN))

# The subdivided unit icosphere, per subdivision level: [verts (unit), faces (flat vertex indices, 3 per face)].
# Built once: every blob used to subdivide its own icosphere with Dictionaries (item 82: half of a Hell
# spine wall's build time; same vertices and faces, in the same order, as before).
static var _ico: Dictionary = {}
static var _blob_noise: FastNoiseLite = null

static func _icosphere(subdivisions: int) -> Array:
	if _ico.has(subdivisions):
		return _ico[subdivisions]
	var tphi := (1.0 + sqrt(5.0)) * 0.5
	var verts: Array[Vector3] = [
		Vector3(-1, tphi, 0), Vector3(1, tphi, 0), Vector3(-1, -tphi, 0), Vector3(1, -tphi, 0),
		Vector3(0, -1, tphi), Vector3(0, 1, tphi), Vector3(0, -1, -tphi), Vector3(0, 1, -tphi),
		Vector3(tphi, 0, -1), Vector3(tphi, 0, 1), Vector3(-tphi, 0, -1), Vector3(-tphi, 0, 1)]
	for k in verts.size():
		verts[k] = verts[k].normalized()
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
		[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for _s in subdivisions:
		var mids := {}
		var next: Array = []
		for f in faces:
			var m := []
			for e in [[f[0], f[1]], [f[1], f[2]], [f[2], f[0]]]:
				var key := Vector2i(mini(e[0], e[1]), maxi(e[0], e[1]))
				if not mids.has(key):
					verts.append(((verts[e[0]] + verts[e[1]]) * 0.5).normalized())
					mids[key] = verts.size() - 1
				m.append(mids[key])
			next.append([f[0], m[0], m[2]])
			next.append([f[1], m[1], m[0]])
			next.append([f[2], m[2], m[1]])
			next.append([m[0], m[1], m[2]])
		faces = next
	var flat := PackedInt32Array()
	for f in faces:
		flat.append_array(PackedInt32Array([f[0], f[1], f[2]]))
	var out := [PackedVector3Array(verts), flat]
	_ico[subdivisions] = out
	return out

# A lumpy ellipsoid (noise-displaced icosphere) with smooth normals, for foliage clusters and rocks.
static func add_blob(st: SurfaceTool, center: Vector3, radius: Vector3, rng: RandomNumberGenerator, subdivisions: int, lumpiness: float = 0.22) -> void:
	var ico := _icosphere(clampi(subdivisions, 0, 4))
	var verts: PackedVector3Array = ico[0]
	var faces: PackedInt32Array = ico[1]
	if _blob_noise == null:
		_blob_noise = FastNoiseLite.new()   # only seed and frequency are ever set, as on the fresh one each blob made
	var noise := _blob_noise
	noise.seed = rng.randi()
	noise.frequency = 1.3
	var nv := verts.size()
	var pos := PackedVector3Array()
	pos.resize(nv)
	var uv := PackedVector2Array()
	uv.resize(nv)
	for k in nv:
		var d := verts[k]
		var disp := 1.0 + lumpiness * noise.get_noise_3dv(d * 1.7)
		pos[k] = center + Vector3(d.x * radius.x, d.y * radius.y, d.z * radius.z) * disp
		uv[k] = _blob_uv(d, radius)
	var nrm := PackedVector3Array()
	nrm.resize(nv)
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var fn := (pos[b] - pos[a]).cross(pos[c] - pos[a])
		if fn.dot(pos[a] - center) < 0.0:
			fn = -fn
		nrm[a] += fn
		nrm[b] += fn
		nrm[c] += fn
	for k in nv:
		nrm[k] = nrm[k].normalized() if nrm[k].length() > 0.0 else (pos[k] - center).normalized()
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var fn := (nrm[a] + nrm[b] + nrm[c]).normalized()
		_tri(st, pos[a], pos[b], pos[c], nrm[a], nrm[b], nrm[c], fn, uv[a], uv[b], uv[c])

static func _blob_uv(d: Vector3, radius: Vector3) -> Vector2:
	return Vector2(atan2(d.z, d.x) * (radius.x + radius.z) * 0.5, d.y * radius.y)

# Finish a SurfaceTool into a mesh (tangents for normal-mapped materials).
static func commit(st: SurfaceTool) -> ArrayMesh:
	st.generate_tangents()
	return st.commit()
