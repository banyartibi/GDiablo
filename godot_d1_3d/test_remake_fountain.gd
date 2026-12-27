extends SceneTree

# Remake town well-fountain generator: footprint, Water child, determinism.

const RemakeFountainGenerator = preload("res://scripts/remake/procgen/fountain_generator.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _xf_to(n: Node3D, top: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != top:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _measure(top: Node3D) -> Dictionary:
	var box := AABB()
	var have := false
	var verts := 0
	var stack: Array[Node] = [top]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var b: AABB = _xf_to(mi, top) * mi.mesh.get_aabb()
			box = b if not have else box.merge(b)
			have = true
			for s in mi.mesh.get_surface_count():
				verts += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for c in n.get_children():
			stack.append(c)
	return {"aabb": box, "verts": verts}

func _test_footprint() -> void:
	for size in [Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 2)]:
		for seed in 10:
			var f: Node3D = RemakeFountainGenerator.build(size, seed)
			var b: AABB = _measure(f)["aabb"]
			var eps := 0.0001
			if b.position.x < -eps or b.position.z < -eps or b.end.x > size.x + eps or b.end.z > size.y + eps:
				_fail("%s seed %d outside footprint: %s" % [str(size), seed, str(b)])
			if absf(b.position.y) > 0.001:
				_fail("%s seed %d min y %f, want 0" % [str(size), seed, b.position.y])
			if b.end.y < 1.1 or b.end.y > 1.5:   # item 92: the original's, chest high
				_fail("%s seed %d height %f, want 1.1..1.5" % [str(size), seed, b.end.y])
			f.free()
	if not _failed:
		print("  PASS: footprint and height")

func _test_water_and_determinism() -> void:
	var a: Node3D = RemakeFountainGenerator.build(Vector2i(2, 2), 7)
	var a2: Node3D = RemakeFountainGenerator.build(Vector2i(2, 2), 7)
	var w := a.find_child("Water", true, false)
	if w == null or not (w is MeshInstance3D):
		_fail("no MeshInstance3D named Water")
	if a.find_child("Basin", true, false) == null:
		_fail("no Basin part")
	var ma := _measure(a)
	var mb := _measure(a2)
	if ma["verts"] != mb["verts"] or not (ma["aabb"] as AABB).is_equal_approx(mb["aabb"]):
		_fail("same size and seed built different fountains")
	if not _failed:
		print("  PASS: Water child and determinism")
	a.free()
	a2.free()

func _initialize() -> void:
	_test_footprint()
	_test_water_and_determinism()
	if _failed:
		quit(1)
	else:
		print("ALL PASS: test_remake_fountain")
		quit(0)
