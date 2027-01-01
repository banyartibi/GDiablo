extends SceneTree

# The Definitive monsters on their baked figures (plan 2026-12-23-indie-figures.md, Task 4): every family has a figure; the
# strike pose stands on the engine's strike frame, a special attack on the special one; rising, eating, waking, healing
# and vanishing follow the engine's frame in both directions; stone, colours, corpse and blood pool follow the original.

const Figure = preload("res://scripts/remake/monster/monster_figure.gd")
const Families = preload("res://scripts/remake/monster/monster_families.gd")
const Animator = preload("res://scripts/remake/character/remake_animator.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")
const Poses = preload("res://scripts/remake/figures/figure_poses.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _make(t: int, unique := "") -> Figure:
	var f := Figure.new(t, unique)
	root.add_child(f)
	return f

# The engine reaches `frame` of an action, from the frame before it; the blend from the last action is over.
func _show(f: Figure, action: String, frame: int, mode := -1) -> void:
	var st := {"action": action, "anim_frame": maxi(frame - 1, 0), "dir": 0, "world": f.position, "mode": mode}
	f.drive(0.2, st)
	if frame > 0:
		st["anim_frame"] = frame
		f.drive(0.0, st)

func _is_pose(f: Figure, table: String, t: float) -> bool:
	var want := Animator.sample(f.body.data.anims[table], t)
	var s := f.body.skeleton
	for i in s.get_bone_count():
		var q: Quaternion = want.get(s.get_bone_name(i), Quaternion.IDENTITY)
		if s.get_bone_pose_rotation(i).angle_to(q) > 0.03:
			return false
	return true

func _stone(f: Figure) -> float:
	var v: Variant = (f.body.mesh.material_override as ShaderMaterial).get_shader_parameter("stone")
	return 0.0 if v == null else float(v)

func _initialize() -> void:
	await process_frame
	_test_modes()
	var seen := {}
	for t in 141:
		var fam: Dictionary = Families.family_of(t)
		if fam.is_empty() or seen.has(fam["family"]):
			continue
		seen[fam["family"]] = true
		var f := _make(t)
		if not f.is_valid():
			_fail("type %d (%s) has no figure" % [t, fam["family"]])
			continue
		_show(f, "ATTACK", int(fam["strike"]) - 1, 4)
		if not _is_pose(f, "ATTACK", float(f.body.data.anims["ATTACK"]["action_key"])):
			_fail("%s does not strike on the engine's frame %d" % [fam["family"], fam["strike"]])
		if int(fam["strike_special"]) > 0:
			_show(f, "RANGED", int(fam["strike_special"]) - 1, 12)
			var e: Dictionary = f.body.data.anims["SPECIAL"]
			var n := int((fam["frames"] as PackedInt32Array)[5])
			var at := float(e["action_key"]) if float(e["action_key"]) > 0.0 else float(int(fam["strike_special"]) - 1) / n
			if not _is_pose(f, "SPECIAL", at):
				_fail("%s's special does not act on the engine's frame %d" % [fam["family"], fam["strike_special"]])
		f.free()
	if seen.size() != 58:
		_fail("58 families, got %d" % seen.size())
	var none := _make(28)
	if none.is_valid():
		_fail("type 28 is no family")
	none.free()
	_test_specials()
	_test_fades()
	_test_stone()
	_test_walk()
	_test_smooth()
	_test_colours()
	_test_corpses()
	_test_odd_frames()
	_test_pact()
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_remake_monster_figures")
	quit(0)

# The numbers of the engine's MonsterMode, read from its source (they were one off until 2026-12-23).
func _test_modes() -> void:
	var src := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../DevilutionX/Source/monster.h"))
	var from := src.find("enum class MonsterMode")
	if from < 0:
		_fail("DevilutionX/Source/monster.h not found")
		return
	var body := src.substr(from, src.find("};", from) - from)
	var re := RegEx.create_from_string("(?m)^\\t([A-Z]\\w+),")
	var i := 0
	var engine := {}
	for m in re.search_all(body):
		engine[m.get_string(1)] = i
		i += 1
	for name: String in Figure.MODES:
		if engine.get(name, -1) != Figure.MODES[name]:
			_fail("MonsterMode %s is %s in the engine, %d here" % [name, engine.get(name, -1), Figure.MODES[name]])

# What plays the original's special animation: rising skeletons, the eating Scavenger, the waking and healing Gargoyle.
func _test_specials() -> void:
	var s := _make(8)
	_show(s, "STAND", 0, 11)
	if not _is_pose(s, "SPECIAL", 0.0):
		_fail("a rising skeleton starts as a heap")
	_show(s, "STAND", 8, 11)
	if not _is_pose(s, "SPECIAL", 0.5):
		_fail("a rising skeleton follows the engine's frame")
	_show(s, "STAND", 0, 0)
	if _is_pose(s, "SPECIAL", 0.5):
		_fail("a risen skeleton stands")
	s.free()
	var e := _make(16)
	_show(e, "ATTACK", 5, 7)
	if not _is_pose(e, "SPECIAL", 5.0 / 11.0):
		_fail("the Scavenger eats in the special movement")
	e.free()
	var r := _make(64)
	_show(r, "CHARGE", 0, 14)
	if not _is_pose(r, "CHARGE", 0.0):
		_fail("the Horned Demon charges in a movement of its own")
	r.free()

func _test_fades() -> void:
	# the Hidden: its special movement shows it coming out, frame by frame; the engine plays it backwards to vanish
	var h := _make(29)
	var last := -1.0
	for i in 15:
		h.drive(0.05, {"action": "FADEIN", "anim_frame": i, "dir": 0, "world": Vector3.ZERO, "mode": 8, "is_visible": true})
		if h.fade < last:
			_fail("the Hidden comes out steadily: %.2f after %.2f" % [h.fade, last])
		last = h.fade
	if last < 0.9:
		_fail("the Hidden is there when it has come out: %.2f" % last)
	for i in range(14, -1, -1):
		h.drive(0.05, {"action": "FADEOUT", "anim_frame": i, "dir": 0, "world": Vector3.ZERO, "mode": 9, "is_visible": true})
	if h.fade > 0.1:
		_fail("the Hidden is gone when it has vanished: %.2f" % h.fade)
	h.drive(0.05, {"action": "STAND", "anim_frame": 0, "dir": 0, "world": Vector3.ZERO, "mode": 0, "is_visible": false})
	if h.fade > 0.1:
		_fail("a hidden Hidden stays unseen")
	h.set_fade(1.0)
	last = 1.0
	for i in 60:
		h.drive(1.0 / 60.0, {"action": "STAND", "anim_frame": 0, "dir": 0, "world": Vector3.ZERO, "is_visible": false})
		if h.fade > last:
			_fail("the fade must not rise out of sight")
		last = h.fade
	if h.fade > 0.0:
		_fail("out of sight for 1 s and not gone: %.2f" % h.fade)
	h.free()
	# the Counselor: the same movement the other way round, in a cloud of smoke
	var c := _make(105)
	c.drive(0.05, {"action": "FADEOUT", "anim_frame": 0, "dir": 0, "world": Vector3.ZERO, "mode": 9, "is_visible": true})
	if c.fade < 0.9:
		_fail("the Counselor is still there when he begins to vanish: %.2f" % c.fade)
	c.drive(0.05, {"action": "FADEOUT", "anim_frame": 10, "dir": 0, "world": Vector3.ZERO, "mode": 9, "is_visible": true})
	var smoke := c.find_child("Smoke", true, false) as MeshInstance3D
	if smoke == null or not smoke.visible:
		_fail("the Counselor vanishes in smoke")
	c.drive(0.05, {"action": "FADEOUT", "anim_frame": 19, "dir": 0, "world": Vector3.ZERO, "mode": 9, "is_visible": true})
	if c.fade > 0.1:
		_fail("the Counselor is gone at the end: %.2f" % c.fade)
	c.drive(0.05, {"action": "WALK", "anim_frame": 0, "dir": 0, "world": Vector3.ZERO, "mode": 1, "is_visible": false})
	if smoke != null and smoke.visible:
		_fail("the smoke goes with him")
	c.free()

func _test_stone() -> void:
	# asleep a Gargoyle is held on the special movement's first frame: a stone statue, crouched
	var g := _make(81)
	_show(g, "ATTACK", 0, 7)
	if not _is_pose(g, "SPECIAL", 0.0) or _stone(g) < 1.0:
		_fail("a sleeping Gargoyle crouches as stone")
	for i in 14:
		g.drive(0.05, {"action": "ATTACK", "anim_frame": i, "dir": 0, "world": Vector3.ZERO, "mode": 7})
	if _stone(g) > 0.0:
		_fail("a woken Gargoyle has its colours")
	_show(g, "STAND", 1, 0)
	if _stone(g) > 0.0:
		_fail("a woken Gargoyle standing still is no stone")
	for i in range(13, -1, -1):
		g.drive(0.05, {"action": "STAND", "anim_frame": i, "dir": 0, "world": Vector3.ZERO, "mode": 16})
	if not _is_pose(g, "SPECIAL", 0.0) or _stone(g) < 1.0:
		_fail("a healing Gargoyle turns back to stone")
	g.free()
	# Stone Curse: held in the pose it was caught in, grey
	var z := _make(0)
	_show(z, "ATTACK", 7, 4)
	var at := float(z.body.data.anims["ATTACK"]["action_key"])
	_show(z, "STAND", 7, 15)
	if not _is_pose(z, "ATTACK", at) or _stone(z) < 1.0:
		_fail("a petrified Zombie is a statue of what it was doing")
	_show(z, "STAND", 0, 0)
	if _stone(z) > 0.0:
		_fail("the curse is over")
	z.free()

# One round of the walk per `travel`: the foot on the floor does not slide.
func _test_walk() -> void:
	for t in [0, 50]:
		var f := _make(t)
		var step: float = f.body.data.anims["WALK"]["travel"]
		var st := {"action": "WALK", "anim_frame": 0, "dir": 0, "world": Vector3.ZERO, "mode": 1}
		for i in 41:
			st["world"] = Vector3(0, 0, -step * 1.5 * i / 40.0)
			f.drive(0.05, st)
		if not _is_pose(f, "WALK", 0.5):
			_fail("type %d: half a round of the walk over 1.5 x %.2f" % [t, step])
		f.free()

# Between two engine frames the movement goes on, as far as the next frame and no further.
func _test_smooth() -> void:
	var f := _make(0)
	for i in 4:
		for k in 3:
			f.drive(1.0 / 60.0, {"action": "ATTACK", "anim_frame": i, "dir": 0, "world": Vector3.ZERO, "mode": 4})
	var a := f.progress()
	f.drive(1.0 / 60.0, {"action": "ATTACK", "anim_frame": 4, "dir": 0, "world": Vector3.ZERO, "mode": 4})
	var b := f.progress()
	f.drive(1.0 / 60.0, {"action": "ATTACK", "anim_frame": 4, "dir": 0, "world": Vector3.ZERO, "mode": 4})
	var c := f.progress()
	for k in 60:
		f.drive(1.0 / 60.0, {"action": "ATTACK", "anim_frame": 4, "dir": 0, "world": Vector3.ZERO, "mode": 4})
	var d := f.progress()
	if not (a < b and b < c and c < 5.0 / 12.0) or not is_equal_approx(d, 5.0 / 12.0):
		_fail("the movement runs on between the engine's frames: %.3f %.3f %.3f %.3f" % [a, b, c, d])
	f.free()

func _test_colours() -> void:
	for t in 141:
		var fam: Dictionary = Families.family_of(t)
		if fam.is_empty() or int(fam["variant"]) == 0 or t in [98, 99, 100]:   # the engine never places these three
			continue
		var meta: Dictionary = Store.data(fam["family"]).meta
		if not (meta.get("variants", {}) as Dictionary).has(str(t)):
			_fail("type %d has no colours of its own" % t)
	var plain := _make(95)
	var warlord := _make(95, "Warlord of Blood")
	var other := _make(95, "Red Vex")
	if warlord.body.mesh.material_override == plain.body.mesh.material_override:
		_fail("the Warlord of Blood has his own colours")
	if other.body.mesh.material_override != plain.body.mesh.material_override:
		_fail("a unique's name on another family changes nothing")
	var again := _make(95)
	if again.body.mesh.material_override != plain.body.mesh.material_override:
		_fail("two of a kind share their material")
	for f: Node in [plain, warlord, other, again]:
		f.free()

func _test_corpses() -> void:
	for t in [0, 16, 38]:
		var a := _make(t)
		var b := _make(t)
		var n: int = (a.family["frames"] as PackedInt32Array)[4]
		for i in n:
			for k in 3:
				a.drive(1.0 / 60.0, {"action": "DEATH", "anim_frame": i, "dir": 2, "world": Vector3.ZERO, "mode": 6})
		b.drive(0.0, {"action": "STAND", "anim_frame": 0, "dir": 2, "world": Vector3.ZERO})
		b.hold_death()
		if not _is_pose(a, "DEATH", 1.0) or not _is_pose(b, "DEATH", 1.0):
			_fail("type %d: death played = death held = the last pose" % t)
		a.free()
		b.free()
	# blood where the original draws it, yellow under the Acid Beast, none under bones and stone
	for e: Array in [[0, true], [46, true], [8, false], [81, false], [109, false]]:
		var f := _make(e[0])
		f.hold_death()
		f.add_blood_pool(5)
		var pool := f.find_child("BloodPool", true, false) as MeshInstance3D
		if (pool != null) != e[1]:
			_fail("type %d: blood %s" % [e[0], pool != null])
		if pool != null and Vector2(pool.position.x, pool.position.z).length() > 1.2:
			_fail("type %d: the pool lies %.2f away" % [e[0], pool.position.length()])
		f.free()

# A frame outside the action (none yet, or past its end) shows the first or the last pose, never a jump or an invalid one.
func _test_odd_frames() -> void:
	var seen := {}
	for t in 141:
		var fam: Dictionary = Families.family_of(t)
		if fam.is_empty() or seen.has(fam["family"]):
			continue
		seen[fam["family"]] = true
		var f := _make(t)
		for row: Array in [["STAND", 0], ["WALK", 1], ["ATTACK", 4], ["GOTHIT", 5], ["DEATH", 6], ["ATTACK", 7], ["RANGED", 12]]:
			for frame: int in [-1, 200]:
				_show(f, row[0], frame, row[1])
				if f.progress() < 0.0 or f.progress() > 1.0:
					_fail("%s %s frame %d: progress %f" % [fam["family"], row[0], frame, f.progress()])
				var s := f.body.skeleton
				for i in s.get_bone_count():
					if not s.get_bone_pose_rotation(i).is_normalized() or not s.get_bone_pose_position(i).is_finite():
						_fail("%s %s frame %d: an invalid pose at %s" % [fam["family"], row[0], frame, s.get_bone_name(i)])
						break
		_show(f, "DEATH", 200, 6)
		if not _is_pose(f, "DEATH", 1.0):
			_fail("%s: a frame past the death's end is not its last pose" % fam["family"])
		f.free()

# The highest point of a figure in a movement, and how far one bone turns in it.
func _tallest(d: DefinitiveFigureData, table: String) -> float:
	var arrays := d.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bind: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weight: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var many := bind.size() / points.size()
	var top := 0.0
	for step in 8:
		var bones := Poses.bones_of(d, Animator.sample(d.anims[table], step / 8.0))
		for i in points.size():
			var y := 0.0
			for j in many:
				if weight[i * many + j] > 0.0:
					y += (bones[bind[i * many + j]] * points[i]).y * weight[i * many + j]
			top = maxf(top, y)
	return top

# The Warlock's own demon (plan item 105, task 12): it grows from the waist to over its master's head and still passes a door; the
# chain it tore hangs from its neck and swings with the step.
func _test_pact() -> void:
	var measures := {138: [0.75, 1.10, 9000], 139: [1.65, 2.00, 9000], 140: [1.90, 2.10, 12000]}
	var before := 0.0
	for t: int in measures:
		var id: String = Families.family_of(t)["family"]
		var d := Store.data(id)
		if d == null or not id.begins_with("pact_"):
			_fail("type %d has no figure of its own: %s" % [t, id])
			continue
		var stands := _tallest(d, "STAND")
		var walks := _tallest(d, "WALK")
		if stands < measures[t][0] or maxf(stands, walks) > measures[t][1]:
			_fail("%s is %.2f high, %.2f as it walks; wanted %.2f to %.2f" % [id, stands, walks, measures[t][0], measures[t][1]])
		if stands < before + 0.1:
			_fail("%s is no taller than the shape before it" % id)
		before = stands
		var faces := d.mesh.get_faces().size() / 3
		if faces > measures[t][2]:
			_fail("%s has %d triangles" % [id, faces])
		var a: Quaternion = Animator.sample(d.anims["WALK"], 0.25).get("link1", Quaternion.IDENTITY)
		var b: Quaternion = Animator.sample(d.anims["WALK"], 0.75).get("link1", Quaternion.IDENTITY)
		if d.bones.find("link1") < 0 or rad_to_deg(a.angle_to(b)) < 8.0:
			_fail("%s's torn chain does not swing: %.1f degrees" % [id, rad_to_deg(a.angle_to(b))])
