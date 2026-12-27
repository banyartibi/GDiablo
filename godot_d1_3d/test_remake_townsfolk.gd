extends SceneTree

# Tristram's people and cows as baked figures (plan 2026-12-23-indie-figures.md, Task 3): everybody the engine can name has
# a figure of their own, stands (or sits, or lies) on the ground at the original's height, moves in a loop without a jump,
# faces the way the original's sprite is drawn, and the quests change them as in the engine.

const RemakeTownsfolk = preload("res://scripts/remake/town/townsfolk.gd")
const RemakeTownLayout = preload("res://scripts/remake/town/town_layout.gd")
const Animator = preload("res://scripts/remake/character/remake_animator.gd")

# key -> [lowest, highest] point the figure may reach above the ground
const TALL := {"griswold": [1.40, 1.70], "pepin": [1.45, 1.70], "ogden": [1.45, 1.70], "cain": [1.40, 1.65], "adria": [1.25, 1.50], "gillian": [1.25, 1.50],
	"wirt": [0.95, 1.20], "farnham": [0.70, 1.10], "lester": [1.45, 1.75], "celia": [1.0, 1.25], "celia_bear": [1.0, 1.25], "cow_suit": [1.45, 1.85],
	"moose_suit": [1.60, 2.05], "cow": [1.30, 1.65], "wounded": [0.15, 0.65], "slain": [0.15, 0.40]}

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _pass(msg: String) -> void:
	if not _failed:
		print("  PASS: " + msg)

func _span(t: RemakeTownsfolk) -> AABB:
	var xf := t.posed()
	var a := t.data.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var box := AABB()
	for i in range(0, v.size(), 2):
		var p := Vector3.ZERO
		for k in 4:
			if w[i * 4 + k] > 0.0:
				p += (xf[b[i * 4 + k]] * (v[i] - t.data.rests[b[i * 4 + k]])) * w[i * 4 + k]
		box = AABB(p, Vector3.ZERO) if i == 0 else box.expand(p)
	return box

func _initialize() -> void:
	for key: String in TALL:
		var id := RemakeTownsfolk.figure_id(key)
		if id != "town_" + ("wounded" if key == "slain" else key):
			_fail("%s has no figure of their own (%s)" % [key, id])
			continue
		var t := RemakeTownsfolk.new(key)
		root.add_child(t)
		var top := 0.0
		for i in 8:
			t.idle(t._length * float(i) / 8.0)
			var box := _span(t)
			if box.position.y < -0.05 or box.position.y > 0.05:
				_fail("%s at %d/8 is not on the ground: lowest point %.3f" % [key, i, box.position.y])
			top = maxf(top, box.end.y)
		if top < TALL[key][0] or top > TALL[key][1]:
			_fail("%s reaches %.2f, want %s" % [key, top, TALL[key]])
		if key not in ["wounded", "slain"] and t.label_height < top + 0.05:
			_fail("%s: the name at %.2f sits in the head at %.2f" % [key, t.label_height, top])
		if key in ["wounded", "slain"] and t.label_height > 1.0:
			_fail("%s lies on the ground, the name is at %.2f" % [key, t.label_height])
		# the loop closes: the last moment runs into the first
		var a := Animator.sample(t._table, 0.0)
		var z := Animator.sample(t._table, 0.999)
		for bone: String in a:
			if bone != t.ROOT_KEY and z.has(bone) and (a[bone] as Quaternion).angle_to(z[bone]) > 0.08:
				_fail("%s: %s jumps when the loop starts again" % [key, bone])
		t.place(Vector3(10, 0, 20), 2)
		var turn := deg_to_rad(float(t.data.meta["turn"]))
		var fwd: Vector3 = -t.transform.basis.z
		var want := Vector3(-1, 0, 1).normalized().rotated(Vector3.UP, turn)
		var at := Vector3(9.5, 0, 19.5) if key == "cow" else Vector3(10, 0, 20)
		if not t.position.is_equal_approx(at) or fwd.distance_to(want) > 0.01:
			_fail("%s: place() put them at %s facing %s, want %s facing %s" % [key, t.position, fwd, at, want])
		t.free()
	# Lester's and Celia's sprites are drawn turned from the south towards the south-west, like direction 1
	for key: String in ["lester", "celia"]:
		var t := RemakeTownsfolk.new(key)
		t.place(Vector3.ZERO, 0)
		var d := angle_difference(t.rotation.y, Animator.dir_to_angle(1))
		if absf(d) > deg_to_rad(12.0):
			_fail("%s should look towards the south-west, is %.0f degrees off" % [key, rad_to_deg(d)])
		t.free()
	_pass("everybody has a figure, on the ground, at the original's height, facing right")
	if RemakeTownsfolk.figure_id("nobody") != "town_lester" or RemakeTownsfolk.figure_id("") != "town_lester":
		_fail("somebody without a figure should look like a farmer")
	# the engine's names and talker numbers, and what the quests change
	for row: Array in [["Lester the farmer", 10, "lester"], ["Celia", 11, "celia"], ["Complete Nut", 12, "cow_suit"], ["Wounded Townsman", 2, "wounded"], ["Slain Townsman", 2, "slain"], ["Kuh", 9, "cow"]]:
		if RemakeTownLayout.npc_key(row[0], row[1]) != row[2]:
			_fail("npc_key(%s, %d) = %s" % [row[0], row[1], RemakeTownLayout.npc_key(row[0], row[1])])
	if RemakeTownLayout.quest_key("celia", [18]) != "celia_bear" or RemakeTownLayout.quest_key("celia", [23]) != "celia":
		_fail("Celia holds her bear once it was brought back, not before")
	if RemakeTownLayout.quest_key("cow_suit", [23]) != "moose_suit" or RemakeTownLayout.quest_key("cow_suit", []) != "cow_suit":
		_fail("the Complete Nut wears the moose suit once he has his cow suit back")
	_pass("names, talker numbers and quests choose the figure")
	print("ALL PASS: test_remake_townsfolk" if not _failed else "RESULT: FAIL")
	quit(1 if _failed else 0)
