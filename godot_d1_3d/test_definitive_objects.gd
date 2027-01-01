extends SceneTree

# Plan item 94 (docs/superpowers/specs/2026-12-23-indie-level-objects-design.md): every object type of the engine has a Definitive model
# in every picture frame the engine can show; the frame decides state and direction; equal objects share meshes and one material.

const Objects = preload("res://scripts/remake/dungeon/cathedral_objects.gd")
const Props = preload("res://scripts/remake/dungeon/cathedral_props.gd")
const Store = preload("res://scripts/remake/objects/object_store.gd")

# engine type -> how many pictures its sprite has (objects\*.cel of the player's game; 1 where the engine animates it itself)
const FRAMES := {4: 2, 5: 6, 6: 6, 7: 6, 11: 3, 12: 3, 13: 3, 20: 15, 21: 15, 22: 15, 25: 6, 28: 2, 29: 4, 30: 4, 31: 4, 32: 4, 33: 3, 34: 3, 35: 3,
	36: 6, 37: 6, 38: 6, 39: 6, 40: 6, 41: 6, 48: 5, 49: 20, 50: 2, 52: 6, 55: 8, 56: 4, 57: 9, 58: 10, 59: 22, 60: 22, 61: 6, 62: 8, 63: 8, 64: 6,
	67: 8, 68: 6, 69: 6, 70: 6, 71: 6, 72: 6, 73: 4, 77: 2, 78: 2, 80: 3, 84: 4, 85: 4, 86: 6, 88: 6, 89: 2, 90: 4, 92: 4, 93: 4, 94: 2, 95: 2,
	96: 8, 97: 6, 98: 8, 99: 9, 100: 10, 101: 10, 102: 10, 103: 6, 107: 2, 108: 5}
const DOORS := [1, 2, 42, 43, 74, 75, 105, 106]
const CROWDED := [&"barrel", &"pod", &"urn"]
# how far an object may reach from its cell's middle, when it is wider than its cell in the original too
# (the king's tomb: the edge of the 2 x 4 cells it stands on)
const HANGING := [&"crypt_door_head", &"crypt_mask"]     # set at their own height on a door or a wall
const REACH := {&"sarcophagus": 1.5, &"sealed_sarcophagus": 1.5, &"king_tomb": 2.5, &"crypt_sarcophagus": 1.6, &"blood_fountain": 1.6, &"pure_fountain": 2.1, &"murky_fountain": 2.0, &"tear_fountain": 1.2,
	&"goat_shrine": 1.2, &"circle_star": 1.7, &"circle_rings": 1.7, &"altar_boy": 1.5, &"weapon_rack": 1.4, &"angel_statue": 1.5, &"beheaded_body": 1.1,
	&"crucifix": 1.2, &"mushroom_patch": 1.4, &"burning_cross": 1.0, &"shrine": 1.1, &"cauldron": 1.0, &"pod": 1.4, &"barrel": 1.2, &"urn": 1.2, &"bookcase": 1.0,
	&"impaled_6": 1.2, &"impaled_7": 1.0, &"impaled_3": 1.0, &"torn_4": 1.2, &"torn_2": 1.0, &"lazarus_stand": 0.9, &"low_shelf": 1.0,
	&"scaffold": 1.4, &"broken_scaffold": 1.4, &"throne_demon": 0.95, &"shoring": 0.85, &"lava_stump": 0.8, &"pillar_stump": 0.85, &"lava_pour": 0.9}
const IN_WALLS: Array[StringName] = [&"stone_cross", &"stone_knight", &"burial_slabs"]     # plan item 111

var _failed := false


func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true


func _look(type: int, frame: int, more := {}) -> Dictionary:
	var o := {"type": type, "anim_frame": frame}
	o.merge(more)
	return Objects.look_of(o)


func _meshes(n: Node, out: Array[MeshInstance3D], shown_only := true) -> void:
	for c in n.get_children():
		if shown_only and c is Node3D and not (c as Node3D).visible:
			continue
		if c is MeshInstance3D:
			out.append(c)
		_meshes(c, out, shown_only)


func _is_fire(mi: MeshInstance3D) -> bool:
	return str(mi.name).begins_with("FlameMesh")


func _test_every_type() -> void:
	for t in 109:
		if t in DOORS:
			if _look(t, 1)["kind"] != &"door":
				_fail("type %d is a door" % t)
			continue
		if not Objects.BY_TYPE.has(t):
			_fail("engine object type %d has no Definitive model" % t)
			continue
		for f in range(1, int(FRAMES.get(t, 1)) + 1):
			var l := _look(t, f)
			var d := Store.data(l["kind"])
			if d == null:
				_fail("type %d frame %d: no baked object %s" % [t, f, l["kind"]])
				break
			if int(l["state"]) >= d.states:
				_fail("type %d frame %d asks for state %d, %s has %d" % [t, f, l["state"], l["kind"], d.states])


func _test_frames_decide() -> void:
	for t in [5, 6, 7, 68, 69, 70, 97]:
		var got := []
		for f in range(1, 7):
			got.append(int(_look(t, f, {"is_open": true})["state"]))
		if got != [0, 1, 1, 0, 1, 1]:
			_fail("chest %d: states by picture %s, want closed at 1 and 4 (it faces the other way), open at the rest" % [t, got])
		if is_equal_approx(float(_look(t, 1)["turn"]), float(_look(t, 4)["turn"])):
			_fail("chest %d: pictures 1 and 4 face two ways" % t)
	for t in [57, 58, 99, 100, 101, 102]:
		if int(_look(t, 1)["state"]) != 0 or int(_look(t, 9)["state"]) != 1:
			_fail("type %d is whole at picture 1 and broken after it" % t)
	for t in [1, 2, 42, 105]:
		if int(_look(t, 1, {"is_open": true})["state"]) != 1 or int(_look(t, 1, {"is_open": false})["state"]) != 0:
			_fail("door %d follows is_open" % t)
	var bodies := {}
	for t in [27, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40]:
		bodies[_look(t, {29: 1, 30: 2, 31: 3, 32: 4, 33: 1, 34: 2, 35: 3, 36: 1, 37: 2, 38: 3, 39: 4, 40: 5}.get(t, 1))["kind"]] = true
	if bodies.size() != 13:
		_fail("the 13 hanged and impaled bodies are %d different ones" % bodies.size())
	var turns := {}
	for f in range(1, 9):
		turns[roundi(fposmod(float(_look(67, f)["turn"]), 360.0))] = true
	if turns.size() != 8:
		_fail("the beheaded body lies in %d directions, want 8" % turns.size())
	if int(_look(59, 11)["state"]) != 0 or int(_look(59, 22)["state"]) != 1:
		_fail("a used shrine keeps its cross (picture 11) or shows the demon's head (22)")
	for f in range(1, 5):
		if int(_look(73, f)["state"]) != f - 1:
			_fail("the pedestal shows %d stones at picture %d" % [int(_look(73, f)["state"]), f])
	var covers := {}
	for f in [1, 3, 5]:
		covers[int(_look(86, f)["state"])] = true
	if covers.size() != 3:
		_fail("the story books come in three colours")
	if Objects.look_of({"type": 9999}) != {} or Objects.look_of({}) != {}:
		_fail("an unknown type has no look")


# Plan item 111: what stands in the Cathedral's niches and hangs in its walls: under the arch (1.96 high), a slab flat on the stone.
func _test_in_walls() -> void:
	for kind in IN_WALLS:
		if not kind in Props.KINDS or not Store.has(kind):
			_fail("%s is no object of this look" % kind)
			continue
		var n := Props.build(kind, 7)
		var parts: Array[MeshInstance3D] = []
		_meshes(n, parts)
		var box := parts[0].transform * parts[0].mesh.get_aabb()
		for mi in parts:
			box = box.merge(mi.transform * mi.mesh.get_aabb())
		var flat := kind == &"burial_slabs"
		if box.end.y < 1.2 or box.end.y > 1.75 or box.position.z < (-0.1 if flat else -0.45) or box.end.z > (0.15 if flat else 0.45):
			_fail("%s reaches %s, it stands or hangs under an arch" % [kind, box])
		n.free()


func _test_models() -> void:
	var mat := Store.material()
	for kind: StringName in Props.KINDS:
		if kind == &"blood_pool":
			continue
		var d := Store.data(kind)
		if d == null:
			_fail("no baked object %s" % kind)
			continue
		var limit := 2500 if kind in CROWDED else 8000
		if int(d.meta["triangles"]) > limit:
			_fail("%s has %d triangles, limit %d" % [kind, d.meta["triangles"], limit])
		var looks := {}
		for st in d.states:
			var n := Props.build(kind, 7, st)
			var parts: Array[MeshInstance3D] = []
			_meshes(n, parts)
			var box := AABB()
			var key := ""
			var first := true
			for mi in parts:
				key += str(mi.name) + str(mi.transform)
				if _is_fire(mi):
					continue
				if mi.material_override != mat:
					_fail("%s/%s does not use the shared object material" % [kind, mi.name])
				var b := mi.transform * mi.mesh.get_aabb()
				box = b if first else box.merge(b)
				first = false
			if first or box.size.length() < 0.2:
				_fail("%s state %d shows nothing" % [kind, st])
			looks[key] = true
			var r: float = REACH.get(kind, 0.75)
			if box.position.x < -r or box.end.x > r or box.position.z < -r or box.end.z > r:
				_fail("%s state %d reaches %s, more than %.2f from its cell's middle" % [kind, st, box, r])
			if box.position.y < -0.06 and kind not in HANGING:
				_fail("%s state %d reaches %.2f under the floor" % [kind, st, box.position.y])
			n.free()
		if looks.size() != d.states:
			_fail("%s: %d states but %d different looks" % [kind, d.states, looks.size()])
	var a := Props.build(&"barrel", 1)
	var b := Props.build(&"barrel", 2)
	var ma: Array[MeshInstance3D] = []
	var mb: Array[MeshInstance3D] = []
	_meshes(a, ma)
	_meshes(b, mb)
	if ma[0].mesh != mb[0].mesh:
		_fail("two barrels must share their mesh")
	if (a.get_child(0) as Node3D).transform.is_equal_approx((b.get_child(0) as Node3D).transform):
		_fail("barrels stand at different angles")
	a.free()
	b.free()


func _test_states() -> void:
	for kind: StringName in [&"chest_small", &"chest_iron", &"chest_large", &"sarcophagus", &"crypt_sarcophagus", &"lever", &"skull_lever", &"crypt_lever", &"barrel", &"crucifix"]:
		if Store.data(kind) == null:
			continue
		var n := Props.build(kind, 7, 0)
		var before: Array = []
		for c in n.find_children("*", "MeshInstance3D", true, false):
			before.append([(c as Node3D).transform, (c as Node3D).visible])
		Props.apply_state(n, kind, 1)
		var changed := false
		var i := 0
		for c in n.find_children("*", "MeshInstance3D", true, false):
			changed = changed or not (c as Node3D).transform.is_equal_approx(before[i][0]) or (c as Node3D).visible != before[i][1]
			i += 1
		if not changed:
			_fail("%s does not change with its state" % kind)
		Props.apply_state(n, kind, 0)
		i = 0
		for c in n.find_children("*", "MeshInstance3D", true, false):
			if not (c as Node3D).transform.is_equal_approx(before[i][0]) or (c as Node3D).visible != before[i][1]:
				_fail("%s/%s does not go back" % [kind, c.name])
			i += 1
		n.free()


# Plan item 127: Lazarus' circles shine, gold while nobody stands on them and red under the hero (the original's lines turn red).
func _test_circles() -> void:
	for kind: StringName in [&"circle_star", &"circle_rings"]:
		for state in 2:
			var n := Props.build(kind, 7, state)
			var parts: Array[MeshInstance3D] = []
			_meshes(n, parts)
			var sum := Vector3.ZERO
			var shining := 0
			var all := 0
			for mi in parts:
				var arrays := mi.mesh.surface_get_arrays(0)
				var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
				var surface: PackedByteArray = arrays[Mesh.ARRAY_CUSTOM0]
				all += colours.size()
				for i in colours.size():
					if surface[i * 4 + 2] > 60:
						shining += 1
						sum += Vector3(colours[i].r, colours[i].g, colours[i].b)
			var mean := sum / maxf(shining, 1.0)
			if shining < all * 0.15:
				_fail("%s, state %d: %d of %d points shine" % [kind, state, shining, all])
			elif state == 0 and not (mean.x > 0.7 and mean.y > mean.x * 0.55 and mean.z < mean.y * 0.7):
				_fail("%s waits in gold: %s" % [kind, mean])
			elif state == 1 and not mean.x > mean.y * 2.5:
				_fail("%s is red under the hero: %s" % [kind, mean])
			var lamp := n.find_child("Flame", true, false) as OmniLight3D
			if lamp == null or not lamp.light_color.g > lamp.light_color.b * 1.5:
				_fail("%s gives a golden light: a wall may hide the circle itself" % kind)
			n.free()


func _test_fires() -> void:
	for kind: StringName in [&"brazier", &"skull_fire", &"candle_stand", &"burning_cross", &"torch_wall", &"torch_bracket", &"crypt_lamp"]:
		if Store.data(kind) == null:
			continue
		var n := Props.build(kind, 7)
		var l := n.find_child("Flame", true, false) as OmniLight3D
		var m := n.find_child("FlameMesh", true, false) as MeshInstance3D
		if l == null or m == null:
			_fail("%s burns: it needs its light and its fire" % kind)
		elif not l.light_color.is_equal_approx(Color("#ff8a3a")) or l.position.distance_to(m.position) > 0.25:
			_fail("%s: the light does not belong to the fire" % kind)
		n.free()
	if Store.fire_material().render_priority <= 0:
		_fail("the fires must be drawn after the floor mist, which covers the whole map")
	for sh: Shader in [Store.SH_OBJECT, Store.SH_FIRE]:
		if sh.code.find("remake_lightmap.gdshaderinc") < 0 or sh.code.find("remake_light_sample") < 0:
			_fail("%s does not follow the engine light map" % sh.resource_path)


func _test_gone() -> void:
	for k: StringName in [&"chains", &"hook_carcass"]:
		if k in Props.KINDS:
			_fail("%s is not in the original" % k)


# Things stand where the original draws them, and shelves and shrines with their back against the wall (owner 2026-12-23).
func _test_places() -> void:
	var walls := {[Vector2i(4, 9), &"nw"]: true, [Vector2i(9, 4), &"ne"]: true}
	var wall_at := func(c: Vector2i, e: StringName) -> bool: return walls.has([c, e])
	var kinds := {}
	for t: int in Objects.BY_TYPE:
		for f in range(1, 9):
			var l := _look(t, f)
			kinds[l["kind"]] = (kinds.get(l["kind"], {}) as Dictionary).merged({l["turn"]: true})
	for k: StringName in Objects.PLACE:
		if not kinds.has(k):
			_fail("a place for %s, which no engine object shows" % k)
		elif Objects.PLACE[k] is Dictionary and not (Objects.PLACE[k] as Dictionary).has_all((kinds[k] as Dictionary).keys()):
			_fail("%s: a direction without a place: %s" % [k, kinds[k].keys()])
	for k: StringName in Objects.BACK:
		var node := Props.build(k, 1, 0)
		var parts: Array[MeshInstance3D] = []
		_meshes(node, parts)
		var back := 0.0
		for m in parts:
			back = minf(back, (m.transform * m.get_aabb()).position.x)
		node.free()
		if absf(back + float(Objects.BACK[k])) > 0.01:
			_fail("%s: its back is %.3f behind its middle, not %.3f" % [k, -back, Objects.BACK[k]])
		var left := Objects.place_of(k, 0.0, Vector2i(5, 9), wall_at, 0.32)       # a wall on its left: x is what counts
		var right := Objects.place_of(k, -90.0, Vector2i(9, 5), wall_at, 0.32)    # a wall on its right: z
		if absf(left.x + back - 4.32) > 0.01 or absf(right.y + back - 4.32) > 0.01:
			_fail("%s does not touch its wall: %s %s" % [k, left, right])
		var free := Objects.place_of(k, 0.0, Vector2i(20, 20), wall_at, 0.32)
		if not free.is_equal_approx(Vector2(20.5, 20.5) + Objects.shift_of(k, 0.0)):
			_fail("%s without a wall stands where the original draws it" % k)
	if not Objects.shift_of(&"mushroom_patch", 0.0).is_equal_approx(Vector2(-0.625, -0.625)):
		_fail("20 pixels up the screen are 0.625 cells back along both sides")


func _initialize() -> void:
	_test_every_type()
	_test_frames_decide()
	_test_models()
	_test_in_walls()
	_test_states()
	_test_circles()
	_test_fires()
	_test_places()
	_test_gone()
	print("FAIL: test_definitive_objects" if _failed else "ALL PASS: test_definitive_objects")
	quit(1 if _failed else 0)
