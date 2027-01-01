extends SceneTree

# Packs the figures baked by tools/figures/bake.py (scratch/figures/<id>.json + .bin) into assets/figures/<id>.res:
# simplified to the figure's triangle limit, with levels of detail. Run by scripts/bake_figures.sh, headless.
#   godot4 --headless --path godot_d1_3d -s res://scripts/tools/pack_figures.gd -- [id ...]
# An id "objects/<id>" is a level object (tools/figures/thing.py): still meshes, packed into assets/objects/<id>.res.
# --to=<folder>: packs into that folder instead of assets/, for a draft (scripts/show_blend.sh).

const Data = preload("res://scripts/remake/figures/figure_data.gd")
const FMT := (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)

const ObjectData := preload("res://scripts/remake/objects/object_data.gd")
const FMT_OBJECT := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

const PAINT_WEIGHT := 5.0

var _to := "res://assets"

func _initialize() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("../scratch/figures").simplify_path()
	var ids := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--to="):
			_to = a.trim_prefix("--to=")
			DirAccess.make_dir_recursive_absolute(_to.path_join("objects"))
			DirAccess.make_dir_recursive_absolute(_to.path_join("figures"))
		else:
			ids.append(a)
	if ids.is_empty():
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".json"):
				ids.append(f.get_basename())
	var bad := 0
	for id in ids:
		if not (_pack_object(dir, id) if id.begins_with("objects/") else _pack(dir, id)):
			bad += 1
	print("pack_figures: %d figures, %d failed" % [ids.size(), bad])
	quit(1 if bad > 0 else 0)


static func _bytes4(a: PackedFloat32Array) -> PackedByteArray:
	var o := PackedByteArray()
	o.resize(a.size())
	for i in a.size():
		o[i] = clampi(roundi(a[i] * 255.0), 0, 255)
	return o


func _pack(dir: String, id: String) -> bool:
	var head: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(id + ".json")))
	var f := FileAccess.open(dir.path_join(id + ".bin"), FileAccess.READ)
	if not head is Dictionary or f == null:
		push_error("no baked figure " + id)
		return false
	var nv := int(head["verts"])
	var nf := int(head["faces"])
	var fl := func(per: int) -> PackedFloat32Array: return f.get_buffer(nv * per * 4).to_float32_array()
	var pos: PackedFloat32Array = fl.call(3)
	var nor: PackedFloat32Array = fl.call(3)
	var col: PackedFloat32Array = fl.call(3)
	var tint: PackedFloat32Array = fl.call(4)
	var mat: PackedFloat32Array = fl.call(4)
	var has_uv := bool(head.get("uv", false))
	var uvs := PackedFloat32Array()
	if has_uv:
		uvs = fl.call(2)
	var wei: PackedFloat32Array = fl.call(4)
	var bon := f.get_buffer(nv * 16).to_int32_array()
	var idx := f.get_buffer(nf * 12).to_int32_array()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	v.resize(nv)
	n.resize(nv)
	for i in nv:
		v[i] = Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2])
		n[i] = Vector3(nor[i * 3], nor[i * 3 + 1], nor[i * 3 + 2]).normalized()
	# the last "fine" triangles (runes, eyes, the links of a chain) are few already: they stay as they are, in every level
	var fine := int(head.get("fine", 0))
	var solid := idx.size() - fine * 3
	var s1 := _simplified(v, n, col, idx.slice(0, solid), int(head["tris"]) - fine, 900)
	var keep: PackedInt32Array = s1["keep"]
	var remap: Dictionary = s1["remap"]
	var last := idx.slice(solid)
	for q in last:
		if not remap.has(q):
			remap[q] = keep.size()
			keep.append(q)
	var last_new := PackedInt32Array()
	for q in last:
		last_new.append(remap[q])
	var base: PackedInt32Array = s1["base"] + last
	var lods: Dictionary = s1["lods"]
	for l: float in lods:
		lods[l] = lods[l] + last_new
	var m := keep.size()
	var av := PackedVector3Array(); av.resize(m)
	var an := PackedVector3Array(); an.resize(m)
	var ac := PackedColorArray(); ac.resize(m)
	var c0 := PackedByteArray(); c0.resize(m * 8)
	var t4 := PackedFloat32Array(); t4.resize(m * 4)
	var m4 := PackedFloat32Array(); m4.resize(m * 4)
	var ab := PackedInt32Array(); ab.resize(m * 4)
	var aw := PackedFloat32Array(); aw.resize(m * 4)
	var auv := PackedVector2Array()
	if has_uv:
		auv.resize(m)
	for i in m:
		var s := keep[i]
		av[i] = v[s]
		an[i] = n[s]
		ac[i] = Color(col[s * 3], col[s * 3 + 1], col[s * 3 + 2])
		c0.encode_half(i * 8, v[s].x)
		c0.encode_half(i * 8 + 2, v[s].y)
		c0.encode_half(i * 8 + 4, v[s].z)
		for k in 4:
			t4[i * 4 + k] = tint[s * 4 + k]
			m4[i * 4 + k] = mat[s * 4 + k]
			ab[i * 4 + k] = bon[s * 4 + k]
			aw[i * 4 + k] = wei[s * 4 + k]
		if has_uv:
			auv[i] = Vector2(uvs[s * 2], uvs[s * 2 + 1])
	var ai := PackedInt32Array()
	ai.resize(base.size())
	for i in base.size():
		ai[i] = remap[base[i]]
	var b := []
	b.resize(Mesh.ARRAY_MAX)
	b[Mesh.ARRAY_VERTEX] = av
	b[Mesh.ARRAY_NORMAL] = an
	b[Mesh.ARRAY_COLOR] = ac
	if has_uv:
		b[Mesh.ARRAY_TEX_UV] = auv
	b[Mesh.ARRAY_CUSTOM0] = c0
	b[Mesh.ARRAY_CUSTOM1] = _bytes4(t4)
	b[Mesh.ARRAY_CUSTOM2] = _bytes4(m4)
	b[Mesh.ARRAY_BONES] = ab
	b[Mesh.ARRAY_WEIGHTS] = aw
	b[Mesh.ARRAY_INDEX] = ai
	var d := Data.new()
	d.mesh = ArrayMesh.new()
	d.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b, [], lods, FMT)
	d.bones = PackedStringArray(head["bones"])
	d.skin = Skin.new()
	for i in d.bones.size():
		var r: Array = head["rest"][i]
		var p := Vector3(r[0], r[1], r[2])
		d.rests.append(p)
		d.parents.append(d.bones.find(str(head["parents"][i])))
		d.skin.add_bind(i, Transform3D(Basis.IDENTITY, -p))
	for t: String in head["anims"]:
		var e: Dictionary = head["anims"][t]
		var keys := []
		for k: Array in e["keys"]:
			var pose := {}
			for bone: String in k[2]:
				var q: Array = k[2][bone]
				pose[bone] = Quaternion(q[0], q[1], q[2], q[3]).normalized()
			keys.append([float(k[0]), pose, Vector3(k[1][0], k[1][1], k[1][2])])
		var out := {"action_key": float(e["action_key"]), "loop": bool(e["loop"]), "keys": keys}
		if e.has("length_key"):
			out["length_key"] = float(e["length_key"])
		if e.has("travel"):
			out["travel"] = float(e["travel"])
		d.anims[t] = out
	d.meta = head["meta"]
	d.meta["triangles"] = base.size() / 3
	d.meta["limit"] = int(head["tris"])
	var err := ResourceSaver.save(d, _to.path_join("figures/%s.res" % id), ResourceSaver.FLAG_COMPRESS)
	print("  %s: %d triangles, %d points, %d coarser levels%s" % [id, base.size() / 3, m, lods.size(), "" if err == OK else " NOT SAVED"])
	return err == OK


# The mesh within `tris` triangles and its coarser levels: {"base": indices, "keep": the points used, "remap": old -> new, "lods"}.
static func _simplified(v: PackedVector3Array, n: PackedVector3Array, col: PackedFloat32Array, idx: PackedInt32Array, tris: int, smallest: int) -> Dictionary:
	var nv := v.size()
	# the simplifier's levels: the first within the limit becomes the full mesh, the coarser ones its levels of detail
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	# the simplifier only weighs normals: with the paint added to them it also keeps the edges between colours sharp
	var painted := n.duplicate()
	for i in nv:
		painted[i] += Vector3(col[i * 3], col[i * 3 + 1], col[i * 3 + 2]) * PAINT_WEIGHT
	a[Mesh.ARRAY_NORMAL] = painted
	a[Mesh.ARRAY_INDEX] = idx
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(60.0, 25.0, [])
	var limit := tris * 3
	var base := idx
	var first := 0
	while base.size() > limit and first < im.get_surface_lod_count(0):
		base = im.get_surface_lod_indices(0, first)
		first += 1
	var remap := {}
	var keep := PackedInt32Array()
	for q in base:
		if not remap.has(q):
			remap[q] = keep.size()
			keep.append(q)
	var lods := {}
	for l in range(first, im.get_surface_lod_count(0)):
		var ix := im.get_surface_lod_indices(0, l)
		if ix.size() < smallest:
			break
		var o := PackedInt32Array()
		o.resize(ix.size())
		var ok := true
		for i in ix.size():
			ok = ok and remap.has(ix[i])
			o[i] = remap.get(ix[i], 0)
		if ok:
			lods[im.get_surface_lod_size(0, l)] = o
	return {"base": base, "keep": keep, "remap": remap, "lods": lods}


func _pack_object(dir: String, id: String) -> bool:
	var head: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(id + ".json")))
	var f := FileAccess.open(dir.path_join(id + ".bin"), FileAccess.READ)
	if not head is Dictionary or f == null:
		push_error("no baked object " + id)
		return false
	var d := ObjectData.new()
	d.states = int(head["states"])
	d.meta = {"spin": bool(head["meta"]["spin"]), "limit": int(head["tris"])}
	var all := 0
	for p: Dictionary in head["parts"]:
		var nv := int(p["verts"])
		var fl := func(per: int) -> PackedFloat32Array: return f.get_buffer(nv * per * 4).to_float32_array()
		var pos: PackedFloat32Array = fl.call(3)
		var nor: PackedFloat32Array = fl.call(3)
		var col: PackedFloat32Array = fl.call(3)
		var mat: PackedFloat32Array = fl.call(4)
		var has_uv := bool(p.get("uv", false))
		var uvs := PackedFloat32Array()
		if has_uv:
			uvs = fl.call(2)
		var idx := f.get_buffer(int(p["faces"]) * 12).to_int32_array()
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		v.resize(nv)
		n.resize(nv)
		for i in nv:
			v[i] = Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2])
			n[i] = Vector3(nor[i * 3], nor[i * 3 + 1], nor[i * 3 + 2]).normalized()
		# the last "thin" triangles are rods and sheets with few triangles already: they stay as they are, in every level
		var solid := idx.size() - int(p["thin"]) * 3
		var s := {"base": PackedInt32Array(), "keep": PackedInt32Array(), "remap": {}, "lods": {}} if solid == 0 else _simplified(v, n, col, idx.slice(0, solid), int(p["tris"]), 300)
		var keep: PackedInt32Array = s["keep"]
		var base: PackedInt32Array = s["base"]
		var remap: Dictionary = s["remap"]
		var thin := idx.slice(solid)
		var thin_new := PackedInt32Array()
		for q in thin:
			if not remap.has(q):
				remap[q] = keep.size()
				keep.append(q)
			thin_new.append(remap[q])
		base = base + thin
		for l: float in s["lods"]:
			s["lods"][l] = s["lods"][l] + thin_new
		var m := keep.size()
		var av := PackedVector3Array(); av.resize(m)
		var an := PackedVector3Array(); an.resize(m)
		var ac := PackedColorArray(); ac.resize(m)
		var m4 := PackedFloat32Array(); m4.resize(m * 4)
		var auv := PackedVector2Array()
		if has_uv:
			auv.resize(m)
		for i in m:
			var q := keep[i]
			av[i] = v[q]
			an[i] = n[q]
			ac[i] = Color(col[q * 3], col[q * 3 + 1], col[q * 3 + 2])
			for k in 4:
				m4[i * 4 + k] = mat[q * 4 + k]
			if has_uv:
				auv[i] = Vector2(uvs[q * 2], uvs[q * 2 + 1])
		var ai := PackedInt32Array()
		ai.resize(base.size())
		for i in base.size():
			ai[i] = remap[base[i]]
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		b[Mesh.ARRAY_VERTEX] = av
		b[Mesh.ARRAY_NORMAL] = an
		b[Mesh.ARRAY_COLOR] = ac
		if has_uv:
			b[Mesh.ARRAY_TEX_UV] = auv
		b[Mesh.ARRAY_CUSTOM0] = _bytes4(m4)
		b[Mesh.ARRAY_INDEX] = ai
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b, [], s["lods"], FMT_OBJECT)
		var poses: Array[Transform3D] = []
		for e: Array in p["poses"]:
			var r: Array = e[0]
			poses.append(Transform3D(Basis(Vector3(r[0][0], r[1][0], r[2][0]), Vector3(r[0][1], r[1][1], r[2][1]), Vector3(r[0][2], r[1][2], r[2][2])), Vector3(e[1][0], e[1][1], e[1][2])))
		d.parts.append({"name": str(p["name"]), "mesh": mesh, "only": PackedInt32Array(p["only"]), "poses": poses})
		all += base.size() / 3
	for e: Dictionary in head["flames"]:
		d.flames.append({"at": Vector3(e["at"][0], e["at"][1], e["at"][2]), "size": Vector2(e["size"][0], e["size"][1]), "light": float(e["light"]), "only": PackedInt32Array(e["only"]),
			"wind": float(e["wind"]), "heat": float(e["heat"])})
	d.meta["triangles"] = all
	var err := ResourceSaver.save(d, _to.path_join("%s.res" % id), ResourceSaver.FLAG_COMPRESS)
	print("  %s: %d triangles in %d parts%s" % [id, all, d.parts.size(), "" if err == OK else " NOT SAVED"])
	return err == OK
