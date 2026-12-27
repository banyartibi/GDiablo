extends SceneTree

# Remake heroes, Task 4 (.superpowers/sdd/2026-12-06-remake-heroes/task-4-brief.md): the animator turns
# the engine's per-frame player state into a pose, so the hit, the arrow release and the spell release
# land on the engine's action frame. Engine-free: the anim library is stubbed with inline tables in the
# Task 5 format.

const RemakeAnimator = preload("res://scripts/remake/character/remake_animator.gd")
const RemakeEngineTables = preload("res://scripts/remake/character/remake_engine_tables.gd")

const X := Vector3(1, 0, 0)

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

# A two-key table: chest rotates from 0 to `angle` about X.
func _table(action_key: float, angle: float, loop: bool) -> Dictionary:
	return {
		"length_key": 0.8,
		"action_key": action_key,
		"keys": [[0.0, {"chest": Quaternion.IDENTITY}], [1.0, {"chest": Quaternion(X, angle)}]],
		"loop": loop,
	}

# One constant pose: any sample returns it.
func _const_table(angle: float) -> Dictionary:
	return {"length_key": 1.0, "action_key": -1.0, "keys": [[0.0, {"chest": Quaternion(X, angle)}]], "loop": true}

func _library() -> Callable:
	var stand := _const_table(0.1)
	var attack := _table(0.4, 1.0, false)
	var death := {
		"length_key": 1.2,
		"action_key": -1.0,
		"keys": [[0.0, {"chest": Quaternion.IDENTITY}], [0.5, {"chest": Quaternion(X, 0.6)}], [1.0, {"chest": Quaternion(X, 1.4), "hips": Quaternion(X, 0.3)}]],
		"loop": false,
	}
	return func(action: String, _stance: String, _town: bool) -> Dictionary:
		match action:
			"STAND":
				return stand
			"ATTACK":
				return attack
			"DEATH":
				return death
		return {}

func _pose_equal(a: Dictionary, b: Dictionary) -> bool:
	var bones := {}
	for k in a:
		bones[k] = true
	for k in b:
		bones[k] = true
	for k in bones:
		var qa: Quaternion = a.get(k, Quaternion.IDENTITY)
		var qb: Quaternion = b.get(k, Quaternion.IDENTITY)
		if absf(qa.dot(qb)) < 0.99999:
			return false
	return true

func _state(action: String, frame: int, frames: int, action_frame: int) -> Dictionary:
	return {
		"action": action, "anim_frame": frame, "num_frames": frames, "ticks_per_frame": 1, "tick_in_frame": 0,
		"action_frame": action_frame, "gfx_num": 3, "dir": 0, "is_walking": false, "player_class": 0,
		"town": false, "world": Vector3.ZERO,
	}

func test_action_key_on_engine_frame() -> void:
	for c in RemakeEngineTables.CLASSES.size():
		var t: Dictionary = RemakeEngineTables.anim_frames(c)
		var attack: Dictionary = t["attack"]
		for kind in RemakeEngineTables.WEAPON_GFX:
			var fa: Array = attack[kind]
			var f: int = fa[0]
			var a: int = fa[1]
			for shrink in [0, 1, 2]:
				var ff: int = f - shrink
				var aa: int = mini(a, ff)
				var got := RemakeAnimator.remap(RemakeAnimator.engine_progress(aa - 1, ff, 0, 1), RemakeAnimator.engine_action_point("ATTACK", aa, ff), 0.4)
				if absf(got - 0.4) > 0.0001:
					_fail("class %d %s frames %d action %d: action key at %f, want 0.4" % [c, kind, ff, aa, got])
				var got_r := RemakeAnimator.remap(RemakeAnimator.engine_progress(aa - 1, ff, 0, 1), RemakeAnimator.engine_action_point("RATTACK", aa, ff), 0.4)
				if absf(got_r - 0.4) > 0.0001:
					_fail("class %d %s RATTACK frames %d action %d: action key at %f" % [c, kind, ff, aa, got_r])
		var cf: int = t["cast"]
		var s: int = t["cast_action_frame"]
		for shrink in [0, 1, 2]:
			var cc: int = cf - shrink
			var ss: int = mini(s, cc)
			for spell in ["SPELL", "SPELL_LM", "SPELL_QM"]:
				var got := RemakeAnimator.remap(RemakeAnimator.engine_progress(ss, cc, 0, 1), RemakeAnimator.engine_action_point(spell, ss, cc), 0.4)
				if absf(got - 0.4) > 0.0001:
					_fail("class %d %s frames %d release %d: action key at %f, want 0.4" % [c, spell, cc, ss, got])
	# remap stays monotonic and pins the ends
	if absf(RemakeAnimator.remap(0.0, 0.5, 0.4)) > 0.0001 or absf(RemakeAnimator.remap(1.0, 0.5, 0.4) - 1.0) > 0.0001:
		_fail("remap must keep 0 -> 0 and 1 -> 1")
	if absf(RemakeAnimator.remap(0.3, -1.0, 0.4) - 0.3) > 0.0001:
		_fail("remap with no engine action point is the identity")
	if RemakeAnimator.engine_action_point("STAND", 3, 10) != -1.0 or RemakeAnimator.engine_action_point("ATTACK", 0, 10) != -1.0:
		_fail("engine_action_point: no action point for STAND or action_frame 0")
	if not _failed:
		print("  PASS: action key on engine frame")

func test_missing_timing_fields() -> void:
	if RemakeAnimator.engine_progress(3, 0, 0, 0) != 0.0:
		_fail("engine_progress(3, 0, 0, 0) should be 0.0")
	if absf(RemakeAnimator.engine_progress(3, 10, 2, 0) - 0.3) > 0.0001:
		_fail("ticks_per_frame 0 drops the tick term")
	if absf(RemakeAnimator.engine_progress(3, 10, 1, 2) - 0.35) > 0.0001:
		_fail("engine_progress(3, 10, 1, 2) should be 0.35")
	var an = RemakeAnimator.new()
	var st := {"action": "ATTACK", "anim_frame": 4, "dir": 2, "town": false, "world": Vector3.ZERO}
	var out: Dictionary = an.update(0.016, st, _library())
	var pose: Dictionary = out.get("pose", {})
	if pose.is_empty():
		_fail("update() without num_frames should still return a pose for ATTACK")
	# nothing at all, not even a library
	var bare: Dictionary = RemakeAnimator.new().update(0.016, {}, Callable())
	if not bare.has("pose") or not bare.has("facing") or not bare.has("action_key_passed"):
		_fail("update() with an empty state and no library should return the resting pose")
	if not _failed:
		print("  PASS: missing timing fields")

func test_death_holds_then_resets() -> void:
	var lib := _library()
	var an = RemakeAnimator.new()
	an.update(0.016, _state("STAND", 0, 10, 0), lib)
	var out: Dictionary = {}
	for f in 20:
		out = an.update(0.05, _state("DEATH", f, 20, 0), lib)
	for i in 40:
		out = an.update(0.05, _state("DEATH", 19, 20, 0), lib)
	var death: Dictionary = lib.call("DEATH", "sword_shield", false)
	var keys: Array = death["keys"]
	var last: Array = keys[keys.size() - 1]
	var last_pose: Dictionary = last[1]
	var got: Dictionary = out["pose"]
	if not _pose_equal(got, last_pose):
		_fail("DEATH should hold the table's last key, got %s" % [got])
	out = an.update(0.016, _state("STAND", 0, 10, 0), lib)
	var stand: Dictionary = lib.call("STAND", "sword_shield", false)
	var skeys: Array = stand["keys"]
	var sk: Array = skeys[0]
	var stand_pose: Dictionary = sk[1]
	var got_stand: Dictionary = out["pose"]
	if not _pose_equal(got_stand, stand_pose):
		_fail("STAND after DEATH should return the idle pose at once, got %s" % [got_stand])
	# into DEATH is immediate too: the first DEATH update is the table's first key, not a blend
	var an2 = RemakeAnimator.new()
	an2.update(0.016, _state("STAND", 0, 10, 0), lib)
	var first: Dictionary = an2.update(0.016, _state("DEATH", 0, 20, 0), lib)
	var first_pose: Dictionary = first["pose"]
	if not _pose_equal(first_pose, RemakeAnimator.sample(death, 0.0)):
		_fail("into DEATH should not blend")
	if not _failed:
		print("  PASS: death holds then resets")

func test_monotonic_within_action() -> void:
	var lib := _library()
	var an = RemakeAnimator.new()
	an.update(0.016, _state("STAND", 0, 10, 0), lib)
	an.update(0.2, _state("ATTACK", 4, 16, 9), lib)   # 0.2 s: past the blend
	var a: Dictionary = an.update(0.2, _state("ATTACK", 5, 16, 9), lib)
	var p5: float = an.progress
	var b: Dictionary = an.update(0.2, _state("ATTACK", 4, 16, 9), lib)
	var p4: float = an.progress
	if p4 < p5 - 0.00001:
		_fail("progress moved back within one ATTACK: %f -> %f" % [p5, p4])
	if not _pose_equal(a["pose"], b["pose"]):
		_fail("pose moved back within one ATTACK")
	# the action key passes exactly on the engine's hit frame (0-based action_frame - 1 = 8)
	var an2 = RemakeAnimator.new()
	var passed_at := -1
	for f in 16:
		var o: Dictionary = an2.update(0.2, _state("ATTACK", f, 16, 9), lib)
		if o["action_key_passed"] and passed_at < 0:
			passed_at = f
	if passed_at != 8:
		_fail("action_key_passed on frame %d, want 8" % passed_at)
	if not _failed:
		print("  PASS: monotonic within action")

# Frame (0-based) on which update() reports action_key_passed, -1 if never.
func _passed_frame(action: String, frames: int, action_frame: int, key: float) -> int:
	var tab := _table(key, 1.0, false)
	var lib := func(_a: String, _s: String, _t: bool) -> Dictionary: return tab
	var an = RemakeAnimator.new()
	for f in frames:
		var o: Dictionary = an.update(0.05, _state(action, f, frames, action_frame), lib)
		if o["action_key_passed"]:
			return f
	return -1

func test_passed_on_engine_frame_all_tables() -> void:
	var bad := 0
	for c in RemakeEngineTables.CLASSES.size():
		var t: Dictionary = RemakeEngineTables.anim_frames(c)
		var attack: Dictionary = t["attack"]
		for key in [0.3, 0.4, 0.45, 0.55, 0.7]:
			for kind in RemakeEngineTables.WEAPON_GFX:
				var fa: Array = attack[kind]
				var f: int = fa[0]
				var a: int = fa[1]
				for action in ["ATTACK", "RATTACK"]:
					var got := _passed_frame(action, f, a, key)
					if got != a - 1:
						bad += 1
						_fail("class %d %s %s F %d A %d key %.2f: passed on frame %d, want %d" % [c, kind, action, f, a, key, got, a - 1])
			var cf: int = t["cast"]
			var s: int = t["cast_action_frame"]
			for spell in ["SPELL", "SPELL_LM", "SPELL_QM"]:
				var got_s := _passed_frame(spell, cf, s, key)
				if got_s != s:
					bad += 1
					_fail("class %d %s C %d S %d key %.2f: passed on frame %d, want %d" % [c, spell, cf, s, key, got_s, s])
	if bad == 0:
		print("  PASS: action_key_passed on the engine frame for every table")

func test_same_action_restarts() -> void:
	var lib := _library()
	var an = RemakeAnimator.new()
	var fired := 0
	for f in 16:
		var o: Dictionary = an.update(0.05, _state("ATTACK", f, 16, 9), lib)
		if o["action_key_passed"]:
			fired += 1
	var end_p: float = an.progress
	var r: Dictionary = an.update(0.05, _state("ATTACK", 0, 16, 9), lib)
	if an.progress > 0.0001 or end_p < 0.9:
		_fail("ATTACK at frame 0 after frame 15 should restart progress (%f -> %f)" % [end_p, an.progress])
	if r["action_key_passed"]:
		_fail("the restart frame itself should not pass the key")
	for f in range(1, 16):
		var o2: Dictionary = an.update(0.05, _state("ATTACK", f, 16, 9), lib)
		if o2["action_key_passed"]:
			fired += 1
			if f != 8:
				_fail("restarted ATTACK passed the key on frame %d, want 8" % f)
	if fired != 2:
		_fail("two ATTACKs in a row should pass the key twice, got %d" % fired)
	if not _failed:
		print("  PASS: same action restarts")

func test_sample_and_walk() -> void:
	var tab := _table(0.4, 1.0, false)
	var mid: Dictionary = RemakeAnimator.sample(tab, 0.5)
	var q: Quaternion = mid.get("chest", Quaternion.IDENTITY)
	if absf(q.get_angle() - 0.5) > 0.001:
		_fail("sample(0.5) should slerp halfway, angle %f" % q.get_angle())
	var loop := {"length_key": 1.0, "action_key": -1.0, "keys": [[0.0, {"chest": Quaternion.IDENTITY}], [0.5, {"chest": Quaternion(X, 1.0)}]], "loop": true}
	var wrapped: Dictionary = RemakeAnimator.sample(loop, 1.75)   # 0.75: halfway from the 0.5 key back to the 0.0 key
	var qw: Quaternion = wrapped.get("chest", Quaternion.IDENTITY)
	if absf(qw.get_angle() - 0.5) > 0.001:
		_fail("loop sample should wrap, angle %f" % qw.get_angle())
	# walking by distance; facing turns toward the movement
	var an = RemakeAnimator.new()
	var st := _state("WALK", 0, 8, 0)
	st["is_walking"] = true
	an.update(0.016, st, Callable())
	var out: Dictionary = {}
	for i in 60:
		st["world"] = Vector3(0.05 * (i + 1), 0, 0)
		out = an.update(0.016, st, Callable())
	var facing: float = out["facing"]
	if absf(angle_difference(facing, atan2(-1.0, 0.0))) > 0.01:
		_fail("walking along +X should face +X, facing %f" % facing)
	if absf(an.walk_phase - 3.0 / RemakeAnimator.STRIDE) > 0.001:
		_fail("walk phase should be distance / STRIDE, got %f" % an.walk_phase)
	if not _failed:
		print("  PASS: sample and walk")

# The optional third key element (hips offset, model space) lerps and comes back under ROOT_KEY; a key
# without one counts as Vector3.ZERO; tables without any have no ROOT_KEY; update() passes it through.
func test_root_offset_lerp() -> void:
	var before := _failed
	var off := Vector3(0.0, -0.2, 0.4)
	var t1 := {"length_key": 1.0, "action_key": -1.0, "loop": false, "keys": [[0.0, {"spine": Quaternion.IDENTITY}, Vector3.ZERO], [1.0, {"spine": Quaternion(X, 0.5)}, off]]}
	var p1: Dictionary = RemakeAnimator.sample(t1, 0.25)
	var r1: Vector3 = p1.get(RemakeAnimator.ROOT_KEY, Vector3(9, 9, 9))
	if not r1.is_equal_approx(off * 0.25):
		_fail("root offset at t=0.25 should be %s, got %s" % [str(off * 0.25), str(r1)])
	var r_end: Vector3 = RemakeAnimator.sample(t1, 1.0).get(RemakeAnimator.ROOT_KEY, Vector3.ZERO)
	if not r_end.is_equal_approx(off):
		_fail("root offset past the last key should hold %s, got %s" % [str(off), str(r_end)])
	var t2 := {"length_key": 1.0, "action_key": -1.0, "loop": false, "keys": [[0.0, {}], [1.0, {}, off]]}
	var r2: Vector3 = RemakeAnimator.sample(t2, 0.5).get(RemakeAnimator.ROOT_KEY, Vector3(9, 9, 9))
	if not r2.is_equal_approx(off * 0.5):
		_fail("a key without an offset should lerp from Vector3.ZERO: want %s, got %s" % [str(off * 0.5), str(r2)])
	if RemakeAnimator.sample(_table(0.5, 0.4, false), 0.3).has(RemakeAnimator.ROOT_KEY):
		_fail("a table without root offsets should give no %s" % RemakeAnimator.ROOT_KEY)
	var lib := func(_action: String, _stance: String, _town: bool) -> Dictionary: return t1
	var an = RemakeAnimator.new()
	var out: Dictionary = an.update(0.016, _state("ATTACK", 8, 16, 0), lib)
	var pose: Dictionary = out["pose"]
	if not pose.has(RemakeAnimator.ROOT_KEY):
		_fail("update() should pass the root offset through in its pose")
	if _failed == before:
		print("  PASS: root offset lerps and passes through update()")

# A monster's special movement: the engine also plays it backwards (vanishing, healing); a walk goes `travel` per round.
func test_two_way_and_travel() -> void:
	var before := _failed
	var special := _table(0.5, 1.0, false)
	var walk := _const_table(0.2)
	walk["travel"] = 2.0
	var lib := func(action: String, _stance: String, _town: bool) -> Dictionary: return special if action == "SPECIAL" else walk
	var an = RemakeAnimator.new()
	for f in [0, 4, 8]:
		an.update(0.2, _state("SPECIAL", f, 10, 0), lib)
	if absf(an.progress - 0.8) > 0.001:
		_fail("special forward: frame 8 of 10 is 0.8, got %f" % an.progress)
	for f in [6, 3]:
		an.update(0.2, _state("SPECIAL", f, 10, 0), lib)
	if absf(an.progress - 0.3) > 0.001:
		_fail("special backward: frame 3 of 10 is 0.3, got %f" % an.progress)
	var key_at := RemakeAnimator.engine_action_point("SPECIAL", 5, 10)
	if absf(key_at - 0.4) > 0.001:
		_fail("a special acts on its frame like an attack, got %f" % key_at)
	var st := _state("CHARGE", 0, 8, 0)
	st["world"] = Vector3.ZERO
	an.update(0.05, st, lib)
	st["world"] = Vector3(3, 0, 0)
	an.update(0.05, st, lib)
	if absf(an.walk_phase - 1.5) > 0.001:
		_fail("3 units at 2 per round are 1.5 rounds, got %f" % an.walk_phase)
	if _failed == before:
		print("  PASS: special both ways, travel")

func _initialize() -> void:
	test_two_way_and_travel()
	test_action_key_on_engine_frame()
	test_missing_timing_fields()
	test_death_holds_then_resets()
	test_monotonic_within_action()
	test_sample_and_walk()
	test_passed_on_engine_frame_all_tables()
	test_same_action_restarts()
	test_root_offset_lerp()
	if _failed:
		quit(1)
	else:
		print("ALL PASS: test_remake_animator")
		quit(0)
