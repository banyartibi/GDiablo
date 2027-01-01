extends SceneTree

# Plan item 93: one code-drawn model per item graphic, for the floor and for the bag picture.

const Kit = preload("res://scripts/remake/items/item_kit.gd")

const Models = preload("res://scripts/remake/items/item_models.gd")

const MAX_TRIANGLES := 5000

var _failed := false

func _check(ok: bool, what: String) -> void:
	if not ok or not what.begins_with("."):
		print(("  PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_failed = true

func _volume(m: ArrayMesh) -> float:
	var v := m.get_faces()
	var sum := 0.0
	for i in range(0, v.size(), 3):
		sum += v[i].dot(v[i + 2].cross(v[i + 1])) / 6.0   # Godot's front faces are clockwise
	return sum

func _kit() -> void:
	var k := Kit.new(1, 2)
	k.ink("gold")
	k.loft([[14, 14, 7, 7], [14, 42, 7, 7]])
	var m: ArrayMesh = k.commit()
	var b := m.get_aabb()
	_check(b.size.is_equal_approx(Vector3(0.5, 1.0, b.size.z)) and absf(b.size.z - 0.5) < 0.03, "a round loft has its size in bag cells (%s)" % b.size)
	_check(b.get_center().length() < 0.02, "and stands in the middle")
	_check(_volume(m) > 0.17, "its faces look outwards (volume %.3f)" % _volume(m))
	var a := m.surface_get_arrays(0)
	var c: Color = (a[Mesh.ARRAY_COLOR] as PackedColorArray)[0]
	var uv: Vector2 = (a[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[0]
	_check(c.r > c.b and uv.x > 0.4 and uv.y < 0.6, "it carries the ink's colour, metal and roughness")
	for shape: Array in [["ridge", [[14, 4, 5, 2], [14, 50, 5, 2]]], ["flat", [[14, 4, 5, 2], [20, 50, 3, 2]]]]:
		k = Kit.new(1, 2)
		k.loft(shape[1], {"section": shape[0]})
		_check(_volume(k.commit()) > 0.0, "a %s loft looks outwards" % shape[0])
	k = Kit.new(1, 1)
	k.plate([[4, 4], [24, 4], [24, 24], [14, 16], [4, 24]], 3)
	_check(_volume(k.commit()) > 0.0, "a plate looks outwards")
	k = Kit.new(1, 1)
	k.plate([[4, 24], [14, 16], [24, 24], [24, 4], [4, 4]], 3)
	_check(_volume(k.commit()) > 0.0, "whichever way round its outline is given")
	k = Kit.new(1, 1)
	k.torus(14, 14, 9, 3, 2)
	_check(_volume(k.commit()) > 0.0, "a ring looks outwards")
	k = Kit.new(1, 1)
	k.ball(14, 14, 9)
	k.box(14, 14, 20, 4, 4)
	_check(_volume(k.commit()) > 0.0, "a ball and a box look outwards")

func _shapes() -> void:
	var k := Kit.new(1, 1)
	k.hoop(14, 14, Vector3(10, 4, 8), Vector3(0, 3, 0), 1, "gold", "dark")
	_check(_volume(k.commit()) > 0.0, "a hoop looks outwards")
	k = Kit.new(1, 1)
	k.solid([[0, 14, 0], [6, 2, 0], [22, 2, 0], [28, 14, 0], [22, 26, 0], [6, 26, 0], [14, 14, 9]], [[[0, 1, 2, 6], "red", 1.0], [[2, 3, 4, 6], "red", 1.0], [[4, 5, 0, 6], "red", 1.0], [[5, 4, 3, 2, 1, 0], "red", 1.0]])
	_check(_volume(k.commit()) > 0.0, "a cut stone looks outwards, also where three of its corners lie in one plane")
	k = Kit.new(1, 1)
	k.rock(14, 14, Vector3(10, 9, 8), 0.0, 0.3, 4)
	_check(_volume(k.commit()) > 0.0, "a rough stone looks outwards")


## Every graphic the engine can hand out: a mesh, inside its bag cells, light enough for a floor full of loot.
func _every_item() -> void:
	var ids: Array = JSON.parse_string(FileAccess.get_file_as_string("res://../assets/icons/known_ids.json"))["items"]
	_check(ids.size() == 172, "%d graphics are asked for" % ids.size())
	var missing: Array[int] = []
	var most := 0
	for id: float in ids:
		var i := int(id) - 12   # the picture's number is _iCurs + 12
		if not Models.has(i):
			missing.append(i)
			continue
		var m: ArrayMesh = Models.mesh(i)
		var faces := m.get_faces().size() / 3
		most = maxi(most, faces)
		_check(faces >= 8 and faces <= MAX_TRIANGLES, ".item %d has %d triangles" % [i, faces])
		var b := m.get_aabb()
		var room := Vector2(Models.cells(i)) * 0.55
		_check(b.position.x >= -room.x and b.position.y >= -room.y and b.end.x <= room.x and b.end.y <= room.y, ".item %d stays in its cells (%s in %s)" % [i, b, Models.cells(i)])
	_check(missing.is_empty(), "each has a model, missing: %s" % [missing])
	print("  the heaviest has %d triangles" % most)


## Owner, 2026-12-30: the elixirs "in the right colour, in another shape too, so that I don't take them for a healing potion".
func _elixirs() -> void:
	const Small = preload("res://scripts/remake/items/models/small.gd")
	var ids: Array = Small.ELIXIRS.keys()
	var healing: Color = Small.LIQUIDS[32][0][1]
	for i: int in ids:
		var bright: Color = Small.ELIXIRS[i][1]
		var off := absf(bright.h - healing.h)
		_check(not Small.LIQUIDS.has(i) and (minf(off, 1.0 - off) > 0.07 or bright.s < 0.2), ".elixir %d is no red bottle (%.2f from the healing potion's hue)" % [i, minf(off, 1.0 - off)])
		for j: int in ids:
			if j > i:
				var other: Color = Small.ELIXIRS[j][1]
				var deep: Color = Small.ELIXIRS[i][0]
				var deep_other: Color = Small.ELIXIRS[j][0]
				var apart := maxf(Vector3(bright.r - other.r, bright.g - other.g, bright.b - other.b).length(), Vector3(deep.r - deep_other.r, deep.g - deep_other.g, deep.b - deep_other.b).length())
				var shapes := (Models.mesh(i).get_aabb().size - Models.mesh(j).get_aabb().size).length()
				_check(apart > 0.25 and shapes > 0.03, ".elixirs %d and %d have a colour and a shape of their own (%.2f, %.2f)" % [i, j, apart, shapes])
	_check(ids.size() == 6, "six elixirs")


## Owner, 2026-12-27: "the scroll of Town Portal should have a blue ribbon, now it is red like Identify's".
func _portal_scroll() -> void:
	var ribbon := func(i: int, more: int, less: int) -> int:
		var n := 0
		for c: Color in (Models.mesh(i).surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray):
			n += int(c[more] > c[less] * 1.4)
		return n
	_check(ribbon.call(1, 0, 2) > 50 and ribbon.call(1, 2, 0) == 0, "a scroll has a red ribbon")
	_check(Models.has(230) and ribbon.call(230, 2, 0) > 50 and ribbon.call(230, 0, 2) == 0, "that of Town Portal a blue one")
	_check(Models.floor_pose(230).basis.is_equal_approx(Models.floor_pose(1).basis) and preload("res://scripts/remake/items/item_floor.gd").kind(230) == 16, "and lies on the floor like the others")


## The staff most heroes of magic start with (owner, 2026-12-26: the striped one looked awful): slim, and plain wood for the
## most part, no bright paint.
func _short_staff() -> void:
	var m: ArrayMesh = Models.mesh(109)
	_check(m.get_aabb().size.z < 0.13, "the short staff is slim (%.3f of a cell)" % m.get_aabb().size.z)
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var all := 0.0
	var wood := 0.0
	var loud := 0.0
	for i in range(0, order.size(), 3):
		var area := (v[order[i + 1]] - v[order[i]]).cross(v[order[i + 2]] - v[order[i]]).length()
		var k := c[order[i]]
		all += area
		wood += area if k.r > k.g and k.g > k.b and k.g > k.r * 0.6 else 0.0
		loud += area if k.s > 0.6 and k.v > 0.4 else 0.0
	_check(wood > all * 0.5, "most of it is wood (%.2f)" % (wood / all))
	_check(loud < all * 0.02, "nothing on it is painted bright (%.2f)" % (loud / all))


func _initialize() -> void:
	_kit()
	_portal_scroll()
	_elixirs()
	_short_staff()
	_shapes()
	_every_item()
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_definitive_item_models")
	quit(0)
