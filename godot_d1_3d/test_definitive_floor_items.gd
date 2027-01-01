extends SceneTree

# Plan item 93: every item on the floor of the Definitive look is its own 3D model (item_host.gd). The engine still places,
# drops and picks up the items; the host only shows them where they are, in the original's size and with its fall.

const ItemHost = preload("res://scripts/remake/items/item_host.gd")
const Models = preload("res://scripts/remake/items/item_models.gd")
const Proj = preload("res://scripts/remake/remake_projection.gd")

const SWORD := 65
const HELM := 82
const RING := 12
const BOTTLE := 0

var _failed := false

func _check(ok: bool, what: String) -> void:
	print(("  PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_failed = true


func _item(id: int, curs: int, frame: int, x := 10, y := 12) -> Dictionary:
	return {"id": id, "curs_id": curs, "tile_x": x, "tile_y": y, "anim_frame": frame}


## Runs frames until the background has built what was asked for.
func _settle(h: Node3D, items: Array, frames := 400) -> int:
	for i in frames:
		h.update(items)
		h.advance(0.02)
		if h.drawn_ids().size() == items.size():
			return i
		await process_frame
	return -1


## The picture's size on the screen in original pixels, seen by the Definitive camera.
func _seen(n: Node3D) -> Rect2:
	var mi: MeshInstance3D = n.get_node("Body")
	var r := Rect2()
	var first := true
	for v: Vector3 in (mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var p := Proj.world_to_screen_px(n.transform * (mi.transform * v))
		if first:
			r = Rect2(p, Vector2.ZERO)
			first = false
		r = r.expand(p)
	return r


func _lowest(n: Node3D) -> float:
	var mi: MeshInstance3D = n.get_node("Body")
	var y := INF
	for v: Vector3 in (mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		y = minf(y, (n.transform * (mi.transform * v)).y)
	return y


func _run() -> void:
	var h := ItemHost.new()
	root.add_child(h)

	# a graphic nobody has a model for stays the 2D sprite of the view
	h.update([_item(1, 228, 12)])
	_check(not ItemHost.draws(228) and h.drawn_ids().is_empty(), "a graphic without a model is left to the view")

	# owner, 2026-12-30: potions, weapons, rings, books: behind a wall nobody notices them
	const Silhouette = preload("res://scripts/remake/silhouette.gd")
	var cover := PackedByteArray()
	cover.resize(112 * 112)
	cover[13 * 112 + 10] = 255              # in front of the cell (10, 12)
	var shape := func(id: int) -> Material: return (h.nodes[id].get_node("Body") as MeshInstance3D).material_overlay
	_check(await _settle(h, [_item(7, BOTTLE, 12), _item(8, RING, 12, 20, 12), _item(9, 4, 12)]) >= 0, "a bottle, a ring and gold lie there")
	_check(shape.call(7) == null and shape.call(9) == null, "nothing shows before the walls are known")
	h.update([_item(7, BOTTLE, 12), _item(8, RING, 12, 20, 12), _item(9, 4, 12)], cover)
	_check(shape.call(7) == Silhouette.of(Silhouette.LOOT) and shape.call(9) == Silhouette.of(Silhouette.LOOT) and shape.call(8) == null,
		"behind a wall a thing shows through it, in the open it does not")
	h.update([_item(7, BOTTLE, 12), _item(8, RING, 12, 20, 12), _item(9, 4, 12)], cover, true)
	_check(shape.call(8) == Silhouette.of(Silhouette.LOOT, true), "in Town, where houses are high, the shape itself finds out")
	h.update([])

	# lying at the arrival: still, on the floor, in the size of the original
	_check(await _settle(h, [_item(1, SWORD, 12)]) >= 0 and ItemHost.draws(SWORD), "a sword is drawn as a model")
	var sword: Node3D = h.nodes[1]
	var rest := sword.get_node("Body").transform as Transform3D
	h.update([_item(1, SWORD, 12)])
	h.advance(0.3)
	_check((sword.get_node("Body").transform as Transform3D).is_equal_approx(rest), "an item that lies there when the level opens lies still")
	_check(sword.position.is_equal_approx(Proj.hero_world(10.0, 12.0)), "in the middle of its cell")
	_check(absf(_lowest(sword)) < 0.02, "on the floor (%.3f)" % _lowest(sword))
	var s := _seen(sword)
	_check(s.size.x > 22.0 and s.size.x < 36.0 and s.size.y < s.size.x * 0.6, "as big as the original, and lying (%s px)" % s.size)
	for t: Array in [[HELM, 12, 13.0, 15.0], [RING, 12, 10.0, 8.0], [BOTTLE, 15, 13.0, 14.0]]:
		h.clear()
		await _settle(h, [_item(1, t[0], t[1])])
		s = _seen(h.nodes[1])
		_check(absf(s.size.length() - Vector2(t[2], t[3]).length()) < 5.0, "item %d is seen %s px big" % [t[0], s.size])

	# the fall: up and down again with the engine's frames, and never above the last frame's rest
	h.clear()
	await _settle(h, [_item(2, SWORD, 0)])
	var body: Node3D = h.nodes[2].get_node("Body")
	var heights: Array[float] = []
	for f in 13:
		for i in 5:
			h.update([_item(2, SWORD, f)])
			h.advance(0.01)
		heights.append(body.position.y)
	var top: float = heights.max()
	_check(top > 1.8 and top < 4.0 and heights.find(top) in range(2, 7), "a dropped sword flies up (%.2f cells, frame %d)" % [top, heights.find(top)])
	for i in 20:
		h.update([_item(2, SWORD, 12)])
		h.advance(0.02)
	_check(absf(_lowest(h.nodes[2])) < 0.02, "and comes to lie on the floor")
	var step := 0.0
	h.clear()
	await _settle(h, [_item(2, SWORD, 0)])
	var before: float = h.nodes[2].get_node("Body").position.y
	for i in 65:
		h.update([_item(2, SWORD, mini(i / 5, 12))])
		h.advance(0.01)
		var y: float = h.nodes[2].get_node("Body").position.y
		step = maxf(step, absf(y - before))
		before = y
	_check(step < 0.25, "without a jump between two engine frames (%.3f cells)" % step)

	# the same slot can hold another item, or the same one elsewhere
	h.clear()
	await _settle(h, [_item(3, SWORD, 12)])
	await _settle(h, [_item(3, HELM, 12)])
	_check(h.nodes.size() == 1 and h.nodes[3].get_node("Body").mesh == Models.mesh(HELM), "another item in the same slot is another model")
	h.update([_item(3, HELM, 12, 20, 21)])
	_check(h.nodes[3].position.is_equal_approx(Proj.hero_world(20.0, 21.0)), "and it stands on the engine's cell")
	h.update([])
	_check(h.nodes.is_empty() and h.drawn_ids().is_empty(), "picked up: gone at once")

	# a boss drops thirty things: no long frame, and all of them come
	Models.stop()
	Models._meshes.clear()
	var many: Array = []
	var kinds := [50, 53, 61, 62, 65, 67, 75, 82, 85, 98, 103, 107, 111, 116, 123, 127, 136, 138, 150, 151, 152, 154, 155, 157, 158, 159, 160, 163, 225, 226]
	for i in kinds.size():
		many.append(_item(i, kinds[i], 0, 10 + i % 6, 10 + i / 6))
	var longest := 0
	var n := 0
	while h.drawn_ids().size() < many.size() and n < 2000:
		var t0 := Time.get_ticks_usec()
		h.update(many)
		h.advance(0.007)
		longest = maxi(longest, Time.get_ticks_usec() - t0)
		n += 1
		await process_frame
	_check(h.drawn_ids().size() == many.size(), "thirty new items are all there after %d frames" % n)
	_check(longest < 6000, "and none of those frames built for long (%.1f ms)" % (longest / 1000.0))

	# a level change: the old layer leaves after the new one has come, and must not end the new one's work
	Models.stop()
	Models._meshes.clear()
	var other := ItemHost.new()
	root.add_child(other)
	Models.warm()
	h.clear()
	root.remove_child(h)
	n = 0
	while not Models.ready(199) and n < 2000:
		n += 1
		await process_frame
	_check(Models.ready(199), "every model is built ahead, also over a level change (%d frames)" % n)
	other.free()

	_check(h.nodes.is_empty() and h.get_child_count() == 0 or h.drawn_ids().is_empty(), "clear() empties it")
	h.free()
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_definitive_floor_items")
	quit(0)


func _initialize() -> void:
	_run()
