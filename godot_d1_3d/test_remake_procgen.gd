extends SceneTree

# Remake M0 (docs/superpowers/plans/2026-12-03-remake-m0-style-frame.md): code-built geometry.
#   Task 2: the mesh kit (bevelled box, gable roof) and the class-map ground.
#   Task 3: house and tree generators (appended below).

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const RemakeGround = preload("res://scripts/remake/remake_ground.gd")
const RemakeHouseGenerator = preload("res://scripts/remake/procgen/house_generator.gd")
const RemakeTreeGenerator = preload("res://scripts/remake/procgen/tree_generator.gd")
const RemakeFenceGenerator = preload("res://scripts/remake/procgen/fence_generator.gd")
const RemakePropGenerator = preload("res://scripts/remake/procgen/prop_generator.gd")
const RemakeEntranceGenerator = preload("res://scripts/remake/procgen/entrance_generator.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _aabb_near(a: AABB, b: AABB, eps: float) -> bool:
	return a.position.distance_to(b.position) <= eps and a.size.distance_to(b.size) <= eps

func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

func _test_bevel_box() -> void:
	var st := _new_st()
	RemakeMeshKit.add_bevel_box(st, Vector3(0, 1, 0), Vector3(2, 2, 2), 0.1)
	var mesh: ArrayMesh = RemakeMeshKit.commit(st)
	var want := AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	if not _aabb_near(mesh.get_aabb(), want, 0.001):
		_fail("bevel box AABB %s, want %s" % [str(mesh.get_aabb()), str(want)])
	var normals: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	if normals.is_empty():
		_fail("bevel box has no normals")
	for n in normals:
		if absf(n.length() - 1.0) > 0.001:
			_fail("bevel box normal %s is not unit length" % str(n))
			break
	var uvs: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	if uvs.size() != normals.size():
		_fail("bevel box should have one UV per vertex")
	if not _failed:
		print("  PASS: bevel box")

func _test_gable_roof() -> void:
	var st := _new_st()
	RemakeMeshKit.add_gable_roof(st, Vector3(0, 0, 0), Vector3(4, 0, 3), 1.5, 0.2)
	var aabb: AABB = RemakeMeshKit.commit(st).get_aabb()
	if absf(aabb.size.x - 4.4) > 0.001 or absf(aabb.size.z - 3.4) > 0.001:
		_fail("gable roof footprint %s, want 4.4 x 3.4" % str(aabb.size))
	if absf(aabb.end.y - 1.5) > 0.001:
		_fail("gable roof top at %f, want 1.5" % aabb.end.y)
	if not _failed:
		print("  PASS: gable roof")

func _test_ground() -> void:
	var tex: ImageTexture = RemakeGround.make_class_map(PackedByteArray([0, 1, 2, 3]), Vector2i(2, 2))
	var img: Image = tex.get_image()
	if img.get_format() != Image.FORMAT_R8 or img.get_width() != 2 or img.get_height() != 2:
		_fail("class map should be a 2x2 R8 image, got %s %dx%d" % [str(img.get_format()), img.get_width(), img.get_height()])
	elif absf(img.get_pixel(1, 1).r - 3.0 / 255.0) > 0.0001:
		_fail("class map (1,1) = %f, want 3/255" % img.get_pixel(1, 1).r)

	var classes := PackedByteArray()
	classes.resize(144)
	classes.fill(RemakeGround.Ground.GRASS)
	var ground: MeshInstance3D = RemakeGround.make_ground(classes, Vector2i(12, 12))
	var aabb: AABB = ground.mesh.get_aabb()
	if not _aabb_near(aabb, AABB(Vector3(0, 0, 0), Vector3(12, 0, 12)), 0.001):
		_fail("ground plane AABB %s, want 0..12 on x and z at y 0" % str(aabb))
	var mat := ground.get_surface_override_material(0) as ShaderMaterial
	if mat == null:
		mat = ground.material_override as ShaderMaterial
	if mat == null or not mat.shader.resource_path.ends_with("remake_ground.gdshader"):
		_fail("ground should use remake_ground.gdshader")
	elif mat.get_shader_parameter("map_cells") != Vector2(12, 12):
		_fail("map_cells = %s, want (12, 12)" % str(mat.get_shader_parameter("map_cells")))
	elif not (mat.get_shader_parameter("class_map") is Texture2D):
		_fail("class_map uniform not set")
	ground.free()
	if not _failed:
		print("  PASS: class-map ground")

# Transform of n relative to `top` (n's ancestors' transforms chained), without needing the scene tree.
func _xf_to(n: Node3D, top: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != top:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

# Merged AABB of every MeshInstance3D under top, in top's space, total vertex count, WindowGlow count.
func _measure(top: Node3D) -> Dictionary:
	var box := AABB()
	var have := false
	var verts := 0
	var glow := 0
	var stack: Array[Node] = [top]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == "WindowGlow":
			glow += 1
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var b: AABB = _xf_to(mi, top) * mi.mesh.get_aabb()
			box = b if not have else box.merge(b)
			have = true
			for s in mi.mesh.get_surface_count():
				verts += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for c in n.get_children():
			stack.append(c)
	return {"aabb": box, "verts": verts, "glow": glow}

func _find(top: Node, wanted: String) -> Node:
	var stack: Array[Node] = [top]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == wanted:
			return n
		for c in n.get_children():
			stack.append(c)
	return null

func _test_houses() -> void:
	var bad := 0
	for fp in [Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 4)]:
		for seed in range(1, 31):
			var house: Node3D = RemakeHouseGenerator.build(fp, seed)
			var m := _measure(house)
			var b: AABB = m["aabb"]
			if b.position.x < -0.001 or b.position.z < -0.001 or b.end.x > fp.x + 0.001 or b.end.z > fp.y + 0.001:
				_fail("house %s seed %d leaves its footprint: %s" % [str(fp), seed, str(b)])
				bad += 1
			if absf(b.position.y) > 0.001:
				_fail("house %s seed %d does not stand on y = 0: min y %f" % [str(fp), seed, b.position.y])
				bad += 1
			if m["glow"] != 1:
				_fail("house %s seed %d has %d WindowGlow nodes, want 1" % [str(fp), seed, m["glow"]])
				bad += 1
			house.free()
			if bad > 3:
				return
	var a: Node3D = RemakeHouseGenerator.build(Vector2i(4, 3), 7)
	var a2: Node3D = RemakeHouseGenerator.build(Vector2i(4, 3), 7)
	var b2: Node3D = RemakeHouseGenerator.build(Vector2i(4, 3), 8)
	var ma := _measure(a)
	var ma2 := _measure(a2)
	var mb := _measure(b2)
	if ma["verts"] != ma2["verts"] or not (ma["aabb"] as AABB).is_equal_approx(ma2["aabb"]):
		_fail("same seed should build the same house")
	if ma["verts"] == mb["verts"] and (ma["aabb"] as AABB).is_equal_approx(mb["aabb"]):
		_fail("seeds 7 and 8 built identical houses")
	a.free(); a2.free(); b2.free()
	# the Warrior (1.8 units) must fit through the door and stand below the eaves
	var hero_h := 1.8
	for fp in [Vector2i(4, 3), Vector2i(3, 4)]:
		var h: Node3D = RemakeHouseGenerator.build(fp, 7)
		var door := _find(h, "Door") as MeshInstance3D
		var dh: float = door.mesh.get_aabb().size.y if door != null else 0.0
		if dh < hero_h + 0.1:
			_fail("house %s door is %f tall, the Warrior is %f" % [str(fp), dh, hero_h])
		h.free()
	if not _failed:
		print("  PASS: houses stay in their footprint, stand on the ground, are deterministic, fit the Warrior")

# Merged AABB like _measure, skipping subtrees named `skip` (shop signs may overhang the street).
func _measure_skip(top: Node3D, skip: String) -> AABB:
	var box := AABB()
	var have := false
	var stack: Array[Node] = [top]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == skip:
			continue
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var b: AABB = _xf_to(mi, top) * mi.mesh.get_aabb()
			box = b if not have else box.merge(b)
			have = true
		for c in n.get_children():
			stack.append(c)
	return box

# Doors face their NPC (docs/superpowers/specs/2026-12-04-remake-town-npcs-design.md), owner styles.
func _test_house_doors_and_styles() -> void:
	var sides := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for fp in [Vector2i(4, 3), Vector2i(3, 4)]:
		for side in sides:
			var h: Node3D = RemakeHouseGenerator.build(fp, 5, 1, side, 0.5, "")
			var door := _find(h, "Door") as MeshInstance3D
			if door == null:
				_fail("house %s side %s has no Door" % [str(fp), str(side)])
				h.free()
				continue
			var c: Vector3 = (_xf_to(door, h) * door.mesh.get_aabb()).get_center()
			var plane := 0.0
			var coord := 0.0
			if side.x != 0:
				plane = (fp.x - 0.15) if side.x > 0 else 0.15
				coord = c.x
			else:
				plane = (fp.y - 0.15) if side.y > 0 else 0.15
				coord = c.z
			if absf(coord - plane) > 0.3:
				_fail("house %s door for side %s is at %s, not on that wall (plane %f)" % [str(fp), str(side), str(c), plane])
			if c.x < 0.0 or c.z < 0.0 or c.x > fp.x or c.z > fp.y:
				_fail("house %s door for side %s leaves the footprint: %s" % [str(fp), str(side), str(c)])
			h.free()
	for style in ["forge", "tavern", "healer", "witch"]:
		var fp2 := Vector2i(4, 3)
		var hs: Node3D = RemakeHouseGenerator.build(fp2, 9, 1, Vector2i(0, 1), 0.5, style)
		var bb := _measure_skip(hs, "Sign")
		if bb.position.x < -0.001 or bb.position.z < -0.001 or bb.end.x > fp2.x + 0.001 or bb.end.z > fp2.y + 0.001 or absf(bb.position.y) > 0.001:
			_fail("style %s house leaves its footprint: %s" % [style, str(bb)])
		var sign := _find(hs, "Sign")
		if sign != null:
			var sb := _measure(sign as Node3D)["aabb"] as AABB
			var sb_world: AABB = _xf_to(sign as Node3D, hs) * sb
			if sb_world.position.y < 1.9:
				_fail("style %s sign hangs below head height: %s" % [style, str(sb_world)])
		if style == "forge" and _find(hs, "ForgeGlow") == null:
			_fail("the forge needs a ForgeGlow")
		if (style == "tavern" or style == "healer") and sign == null:
			_fail("%s needs a Sign" % style)
		if style == "witch":
			var walls := _find(hs, "Walls") as MeshInstance3D
			var col: Color = (walls.material_override as ShaderMaterial).get_shader_parameter("base_color")
			if col.v >= 0.45:
				_fail("the witch's hut should be darker (plaster value %f)" % col.v)
		hs.free()
	# Owner, 2026-12-15: a set-back house with a small awning, every door side. The body stands `setback`
	# back from the door-side edge, the awning is above head height and stays inside the footprint
	for side in sides:
		var fp3 := Vector2i(5, 3) if side.y != 0 else Vector2i(3, 5)
		var ha: Node3D = RemakeHouseGenerator.build(fp3, 11, 1, side, 0.5, "forge", 0.5, true)
		var aw := _find(ha, "Awning")
		var walls_a := _find(ha, "Walls") as MeshInstance3D
		if aw == null or walls_a == null:
			_fail("set-back house side %s: no Awning or Walls" % str(side))
			ha.free()
			continue
		var wb: AABB = _xf_to(walls_a, ha) * walls_a.mesh.get_aabb()
		var ab: AABB = _xf_to(aw as Node3D, ha) * (_measure(aw as Node3D)["aabb"] as AABB)
		var hb: AABB = _measure(ha)["aabb"]
		var front := 0.0
		var a_front := 0.0
		var edge := 0.0
		if side.x > 0: front = wb.end.x; a_front = ab.end.x; edge = fp3.x
		elif side.x < 0: front = -wb.position.x; a_front = -ab.position.x; edge = 0.0
		elif side.y > 0: front = wb.end.z; a_front = ab.end.z; edge = fp3.y
		else: front = -wb.position.z; a_front = -ab.position.z; edge = 0.0
		var edge_s := edge if (side.x > 0 or side.y > 0) else -edge
		if absf((edge_s - front) - 0.65) > 0.02:
			_fail("set-back house side %s: front wall %f from the edge, want 0.65 (setback 0.5 + inset)" % [str(side), edge_s - front])
		if a_front <= front + 0.2 or a_front > edge_s - 0.05:
			_fail("set-back house side %s: awning reaches %f (wall %f, edge %f)" % [str(side), a_front, front, edge_s])
		if ab.position.y < 2.0:
			_fail("set-back house side %s: awning hangs low: %s" % [str(side), str(ab)])
		if hb.position.x < -0.001 or hb.position.z < -0.001 or hb.end.x > fp3.x + 0.001 or hb.end.z > fp3.y + 0.001:
			_fail("set-back house side %s leaves its footprint: %s" % [str(side), str(hb)])
		ha.free()
	if not _failed:
		print("  PASS: doors face the requested wall; owner styles")

func _test_trees() -> void:
	var meshes := {}
	var bare := 0
	for seed in range(1, 31):
		var tree: Node3D = RemakeTreeGenerator.build(seed)
		var trunk := _find(tree, "Trunk") as MeshInstance3D
		if trunk == null:
			_fail("tree seed %d has no Trunk" % seed)
			tree.free()
			return
		# the stem up to a hero's knee: the boughs above may reach over the neighbours
		var stem := PackedVector3Array()
		for v in (trunk.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			var w: Vector3 = _xf_to(trunk, tree) * v
			if w.y < 0.5:
				stem.append(w)
		var tb := AABB(stem[0], Vector3.ZERO)
		for w in stem:
			tb = tb.expand(w)
		if tb.position.x < 0.2 - 0.001 or tb.end.x > 0.8 + 0.001 or tb.position.z < 0.2 - 0.001 or tb.end.z > 0.8 + 0.001:
			_fail("tree seed %d trunk leaves the cell centre: %s" % [seed, str(tb)])
		var h: float = (_measure(tree)["aabb"] as AABB).end.y
		if h < 2.9 - 0.001 or h > 4.0 + 0.001:   # item 92: the original's trees stand higher than the houses' eaves
			_fail("tree seed %d is %f tall, want 2.9..4.0" % [seed, h])
		meshes[trunk.mesh] = true
		bare += int(_find(tree, "Canopy") == null)
		tree.free()
		if _failed:
			return
	if meshes.size() < 3 or meshes.size() > RemakeTreeGenerator.SHAPES or bare == 0 or bare > 15:
		_fail("30 trees: %d trunk meshes (want 3..%d, shared) and %d bare ones (want a few)" % [meshes.size(), RemakeTreeGenerator.SHAPES, bare])
		return
	print("  PASS: trees keep the trunk in the cell centre, are 2.9..4.0 tall, share %d shapes; %d of 30 are bare" % [meshes.size(), bare])

func _test_fences() -> void:
	for len_cells in range(2, 7):
		for along_x in [true, false]:
			for seed in range(1, 21):
				var f: Node3D = RemakeFenceGenerator.build(len_cells, along_x, seed)
				var b: AABB = _measure(f)["aabb"]
				var w := float(len_cells) if along_x else 1.0
				var d := 1.0 if along_x else float(len_cells)
				if b.position.x < -0.001 or b.position.z < -0.001 or b.end.x > w + 0.001 or b.end.z > d + 0.001:
					_fail("fence len %d x=%s seed %d leaves its run: %s" % [len_cells, str(along_x), seed, str(b)])
				if absf(b.position.y) > 0.001:
					_fail("fence len %d seed %d min y %f" % [len_cells, seed, b.position.y])
				if b.end.y < 0.9 - 0.001 or b.end.y > 1.1 + 0.001:
					_fail("fence len %d seed %d height %f, want 0.9..1.1" % [len_cells, seed, b.end.y])
				var long_side: float = b.size.x if along_x else b.size.z
				if long_side < float(len_cells) - 0.3:
					_fail("fence len %d seed %d only spans %f" % [len_cells, seed, long_side])
				f.free()
				if _failed:
					return
	var a: Node3D = RemakeFenceGenerator.build(4, true, 5)
	var a2: Node3D = RemakeFenceGenerator.build(4, true, 5)
	var ma := _measure(a)
	var ma2 := _measure(a2)
	if ma["verts"] != ma2["verts"] or not (ma["aabb"] as AABB).is_equal_approx(ma2["aabb"]):
		_fail("same seed should build the same fence")
	a.free(); a2.free()
	# dry-stone walls (Tristram's blue-grey walls, 2026-12-04): stone, inside their run, knee to hip high
	for len_cells in [4, 7, 11]:
		for along_x in [true, false]:
			var sw: Node3D = RemakeFenceGenerator.build_stone(len_cells, along_x, 3)
			var sb: AABB = _measure(sw)["aabb"]
			var sw_w := float(len_cells) if along_x else 1.0
			var sw_d := 1.0 if along_x else float(len_cells)
			if sb.position.x < -0.001 or sb.position.z < -0.001 or sb.end.x > sw_w + 0.001 or sb.end.z > sw_d + 0.001:
				_fail("stone wall len %d x=%s leaves its run: %s" % [len_cells, str(along_x), str(sb)])
			if absf(sb.position.y) > 0.001 or sb.end.y < 0.6 or sb.end.y > 1.1:
				_fail("stone wall len %d: min y %f, height %f (want on the ground, 0.6..1.1)" % [len_cells, sb.position.y, sb.end.y])
			if (sb.size.x if along_x else sb.size.z) < float(len_cells) - 0.5:   # item 92: it ends in the middle of its last cells, where a corner meets
				_fail("stone wall len %d does not span its run: %s" % [len_cells, str(sb)])
			sw.free()
	# the wooden bridge over the stream: inside its run, deck and rails no higher than a fence
	for len_cells in [3, 4, 6]:
		for along_x in [true, false]:
			var br: Node3D = RemakeFenceGenerator.build_bridge(len_cells, along_x, 2)
			var bb: AABB = _measure(br)["aabb"]
			var br_w := float(len_cells) if along_x else 1.0
			var br_d := 1.0 if along_x else float(len_cells)
			if bb.position.x < -0.001 or bb.position.z < -0.001 or bb.end.x > br_w + 0.001 or bb.end.z > br_d + 0.001:
				_fail("bridge len %d x=%s leaves its run: %s" % [len_cells, str(along_x), str(bb)])
			if bb.position.y < -0.001 or bb.end.y < 0.1 or bb.end.y > 0.4:
				_fail("bridge len %d: min y %f, top %f (want planks a step high: the original has no rails)" % [len_cells, bb.position.y, bb.end.y])
			if (bb.size.x if along_x else bb.size.z) < float(len_cells) - 0.1:
				_fail("bridge len %d does not span its run: %s" % [len_cells, str(bb)])
			br.free()
	if not _failed:
		print("  PASS: fences stay in their run, stand on the ground, are 0.9..1.1 tall, deterministic")

func _test_props() -> void:
	var sigs := {}
	for seed in range(1, 41):
		var p: Node3D = RemakePropGenerator.build(seed)
		var m := _measure(p)
		var b: AABB = m["aabb"]
		if b.position.x < 0.1 - 0.001 or b.position.z < 0.1 - 0.001 or b.end.x > 0.9 + 0.001 or b.end.z > 0.9 + 0.001:
			_fail("prop seed %d leaves [0.1,0.9]: %s" % [seed, str(b)])
		if absf(b.position.y) > 0.001:
			_fail("prop seed %d min y %f" % [seed, b.position.y])
		if b.end.y > 1.2 + 0.001 or b.end.y < 0.2:
			_fail("prop seed %d height %f" % [seed, b.end.y])
		sigs[m["verts"]] = true
		var q: Node3D = RemakePropGenerator.build(seed)
		if _measure(q)["verts"] != m["verts"] or not (_measure(q)["aabb"] as AABB).is_equal_approx(b):
			_fail("prop seed %d not deterministic" % seed)
		p.free(); q.free()
		if _failed:
			return
	if sigs.size() < 3:
		_fail("props show too little variety: %d distinct meshes in 40 seeds" % sigs.size())
	if not _failed:
		print("  PASS: props stay in the cell, stand on the ground, <= 1.2 tall, deterministic, varied")

func _test_rock_color() -> void:
	# item 151: a boulder scaled to its cells fills them and never reaches the way beside it
	for k in RemakePropGenerator.ROCK_SHAPES:
		var far := 0.0
		var box := RemakePropGenerator.boulder_mesh(k).get_aabb()
		for v: Vector3 in RemakePropGenerator.boulder_mesh(k).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			far = maxf(far, Vector2(v.x, v.z).length())
		if far > 0.5 or box.size.x < 0.72 or box.size.z < 0.66 or box.position.y < -0.01 or box.size.y < 0.4:
			_fail("boulder %d fills half a cell round the origin and no more: reach %.2f, %s" % [k, far, str(box)])
	# R-6 (plan item 5): the town's rock clusters read pale brown-grey; the original's rocks are the
	# dark indigo. Blue must dominate.
	for seed in range(1, 13):
		var p: Node3D = RemakePropGenerator.build(seed, RemakePropGenerator.Kind.ROCKS)
		var rocks: MeshInstance3D = p.find_child("Rocks", true, false)
		if rocks == null:
			_fail("rock prop seed %d has no Rocks part" % seed)
			p.free()
			return
		var col: Color = (rocks.material_override as ShaderMaterial).get_shader_parameter("base_color")
		if col.b <= col.r * 1.3 or col.b < 0.2:
			_fail("rock prop seed %d base_color %s is not blue-grey" % [seed, str(col)])
			p.free()
			return
		p.free()
	if not _failed:
		print("  PASS: rock props are the original's blue-grey")

# Item 92: the Town's entrances after the original. What the player sees of a pit lies on the ground inside its rim, Hell
# shows nothing while it is closed, and the Hive leaves the river and the bridge west of it free.
func _test_entrances() -> void:
	var sizes := {"catacombs": [Vector2i(3, 4), Vector2i(1, 3)], "caves": [Vector2i(3, 4), Vector2i(2, 1)], "hell": [Vector2i(10, 3), Vector2i(5, 2)],
		"hive": [Vector2i(4, 6), Vector2i(0, 2)], "crypt": [Vector2i(4, 4), Vector2i(2, 3)]}
	for kind: String in sizes:
		for open in [false, true]:
			var label := "%s %s" % [kind, "open" if open else "closed"]
			var e: Node3D = RemakeEntranceGenerator.build(kind, open, sizes[kind][0], sizes[kind][1], 4711)
			var parts := {}
			var tris := 0
			for mi: MeshInstance3D in e.find_children("*", "MeshInstance3D", true, false):
				parts[str(mi.name)] = mi
				for sf in mi.mesh.get_surface_count():
					tris += (mi.mesh.surface_get_arrays(sf)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			if kind == "hell" and not open:
				if e.get_child_count() != 0:
					_fail("closed Hell is plain grass in the original")
				e.free()
				continue
			if tris < 100 or tris > 60000:
				_fail("%s: %d triangles" % [label, tris])
			if kind == "catacombs" and parts.has("Bars") == open:
				_fail("%s: the bars stand only while it is closed" % label)
			if kind == "hive" and (parts["Worms"] as MeshInstance3D).get_aabb().position.x < -0.1:
				_fail("%s: the ring reaches over the bridge" % label)
			if kind == "hell":
				_check_crack(label, parts, sizes[kind][1])
			for name in ["Lava", "Walls", "HotWalls", "Pit", "Band", "PitBricks", "DoorGlow", "Scrolls"]:
				if parts.has(name):
					var box: AABB = (parts[name] as MeshInstance3D).get_aabb()
					if box.position.y < 0.0 or box.end.y > 0.12:
						_fail("%s: %s must lie on the ground: %s" % [label, name, str(box)])
			if kind == "crypt" and open:
				var g: Rect2 = RemakeEntranceGenerator.GRAVE.grow(0.01)
				for name in ["Band", "PitBricks", "DoorGlow", "Scrolls"]:
					for v: Vector3 in ((parts[name] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
						if not g.has_point(Vector2(v.x - v.y * RemakeEntranceGenerator.RAY.x, v.z - v.y * RemakeEntranceGenerator.RAY.z)):
							_fail("%s: %s shows outside the grave" % [label, name])
							break
			e.free()
	if not _failed:
		print("  PASS: the Town's entrances, open and closed")

# Plan item 132 (owner 2026-12-27: "the way down to Hell is a bit odd"): a flat red patch with dark patches on it. It is a ravine now:
# rock walls go down on the far side and Hell's lava runs at the foot of them, wide enough to be seen and not over all of it.
func _check_crack(label: String, parts: Dictionary, trigger: Vector2i) -> void:
	for name in ["Lava", "Walls", "HotWalls", "Shards", "Dirt"]:
		if not parts.has(name):
			return _fail("%s: no %s" % [label, name])
	if not str((parts["Lava"].material_override as ShaderMaterial).shader.resource_path).ends_with("remake_lava.gdshader"):
		_fail("%s: its lava does not move" % label)
	var area := {}
	for name in ["Lava", "Walls", "HotWalls"]:
		area[name] = 0.0
		var v: PackedVector3Array = parts[name].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, v.size() - 2, 3):
			area[name] += absf(Vector2(v[i + 1].x - v[i].x, v[i + 1].z - v[i].z).cross(Vector2(v[i + 2].x - v[i].x, v[i + 2].z - v[i].z))) * 0.5
	var rock: float = (area["Walls"] + area["HotWalls"]) / area["Lava"]     # the lava lies under all of it
	if rock < 0.35 or rock > 0.85:
		_fail("%s: %.2f of what is seen in the crack are its walls" % [label, rock])
	var tones := {}
	for n in (parts["Walls"].mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] as PackedVector3Array):
		tones[n.snapped(Vector3.ONE * 0.1)] = true
	if tones.size() < 12:
		_fail("%s: the walls are %d flat faces, not broken rock" % [label, tones.size()])
	var stones: AABB = parts["Shards"].get_aabb()
	if stones.end.y < 0.12 or stones.end.y > 0.5 or stones.position.z < -0.15 or stones.end.z > float(trigger.y) + 0.25:
		_fail("%s: broken stones on its lip, none in the hero's way %s" % [label, stones])


func _initialize() -> void:
	_test_bevel_box()
	_test_gable_roof()
	_test_ground()
	_test_houses()
	_test_trees()
	_test_house_doors_and_styles()
	_test_fences()
	_test_props()
	_test_rock_color()
	_test_entrances()
	if _failed:
		quit(1)
	else:
		print("ALL PASS: test_remake_procgen")
		quit(0)
