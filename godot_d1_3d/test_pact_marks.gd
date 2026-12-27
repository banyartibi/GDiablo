extends SceneTree

# Plan item 105, task 6: the rings under a Warlock's demons, his own and those weak enough to bind. Engine-free.

const Marks = preload("res://scripts/remake/pact_marks.gd")

const STATE := {"bindable": [7], "bound": [9], "demon_id": 0}

var _fails := 0
var marks
var hosts := {}                  # id -> what stands for the monster in the picture


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _monsters(ids: Array) -> Array:
	return ids.map(func(id): return {"id": id, "type": 3, "is_alive": true})


func _host(id: int, node: Node) -> void:
	if hosts.has(id) and is_instance_valid(hosts[id]):
		hosts[id].free()
	hosts[id] = node
	root.add_child(node)


func _ring(id: int) -> Node:
	var rings: Array = hosts[id].get_children().filter(func(n): return n.name == "PactRing")
	return rings[0] if rings.size() == 1 else null


func _rings() -> int:
	return root.find_children("PactRing*", "", true, false).size()


func _initialize() -> void:
	await process_frame
	marks = Marks.new()
	marks.host_of = func(id: int) -> Node: return hosts.get(id)
	for id in [0, 3, 7, 9]:
		_host(id, Node2D.new())

	marks.update(STATE, _monsters([0, 3, 7, 9]))
	_check([0, 3, 7, 9].map(marks.mark_of) == [&"own", &"", &"weak", &"own"], "his demon and a bound one are his own, a weak one is weak, the rest nothing")
	_check(_rings() == 3 and _ring(3) == null, "a ring under each of the three, none under the fourth")
	var before := [_ring(0), _ring(7), _ring(9)]
	for n in 60:
		marks.update(STATE, _monsters([0, 3, 7, 9]))
	_check([_ring(0), _ring(7), _ring(9)] == before and _rings() == 3, "the same nodes after sixty frames")

	marks.update(STATE, _monsters([0, 3, 9]))
	_check(marks.mark_of(7) == &"" and _rings() == 2, "gone from the list: gone in the same frame")
	marks.update({"bindable": [], "bound": [7, 9], "demon_id": 0}, _monsters([0, 3, 7, 9]))
	_check(marks.mark_of(7) == &"own" and _rings() == 3, "bound: his own from now on")
	marks.update({}, _monsters([0, 3, 7, 9]))
	_check(_rings() == 0 and marks.mark_of(0) == &"", "no Warlock: nothing")
	marks.update({"bindable": [], "bound": [], "demon_id": -1}, _monsters([0, 3]))
	_check(_rings() == 0, "no demon here: nothing")

	var hidden := _monsters([0, 3, 7, 9])
	hidden[2]["dark"] = true         # where the hero has no light
	hidden[3]["is_visible"] = false  # one of the Hidden
	marks.update({"bindable": [7, 9], "bound": [], "demon_id": 0}, hidden)
	_check(_ring(0) != null and _rings() == 1, "a ring gives nobody away who cannot be seen")

	# the weak one's beats, his own keeps still and is the dimmer one
	var weak := []
	var own := []
	for n in 40:
		marks.update(STATE, _monsters([0, 7]), 0.05)
		weak.append(_strength(_ring(7)))
		own.append(_strength(_ring(0)))
	_check(weak.max() - weak.min() > 0.2 and weak.min() > 0.2, "a weak one's ring beats and never goes out: %.2f to %.2f" % [weak.min(), weak.max()])
	_check(own.min() == own.max() and own.max() < weak.max() * 0.7, "his own's is still and dim: %.2f" % own.max())

	# the other look: the figure in 3D takes the place of the sprite
	var flat := _ring(7) as Sprite2D
	_check(flat != null and flat.z_index < 0 and is_equal_approx(_width(flat).x, _width(flat).y * 2.0), "under the sprite, twice as wide as high, as the floor is seen")
	# the view puts the monster's node 20 px below the middle of its cell; the figure in 3D stands in the middle
	_check(is_equal_approx(flat.position.y, -20.0), "in the middle of the cell, as in 3D")
	_host(7, Node3D.new())
	marks.update(STATE, _monsters([0, 7]))
	var round := _ring(7) as MeshInstance3D
	_check(round != null and _rings() == 2, "in 3D a mesh")
	if round != null:
		var mat := round.material_override as StandardMaterial3D
		_check(mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and round.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "lit by nothing, throws no shadow")
		_check(round.position.y > 0.0 and round.position.y < 0.1, "on the floor")
	_host(7, Node3D.new())           # the figure was built anew
	marks.update(STATE, _monsters([0, 7]))
	_check(_ring(7) is MeshInstance3D, "and again under a new figure")
	_host(7, Node2D.new())
	marks.update(STATE, _monsters([0, 7]))
	_check(_ring(7) is Sprite2D and _rings() == 2, "back in the first look")
	hosts[7].free()
	hosts.erase(7)
	marks.update(STATE, _monsters([0, 7]))
	_check(marks.mark_of(7) == &"weak" and _rings() == 1, "one that is not in the picture has a mark and no ring")

	for id in hosts:
		hosts[id].free()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _strength(ring: Node) -> float:
	return ring.self_modulate.a if ring is Sprite2D else ring.material_override.albedo_color.a if ring != null else -1.0


func _width(ring: Sprite2D) -> Vector2:
	return ring.texture.get_size() * ring.scale
