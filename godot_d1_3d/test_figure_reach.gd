extends SceneTree

# How far a figure's shadow can start from: the table of scripts/remake/figures/figure_reach.gd is that of the figures as they are,
# and a figure tells the right one for what it does. Run: tools/godot4/godot4 --headless --path godot_d1_3d --script test_figure_reach.gd

const Measure = preload("res://scripts/tools/measure_reach.gd")
const Reach = preload("res://scripts/remake/figures/figure_reach.gd")
const Figure = preload("res://scripts/remake/monster/monster_figure.gd")
const Character = preload("res://scripts/remake/character/remake_character.gd")
const Gear = preload("res://scripts/remake/character/remake_gear.gd")
const ZOMBIE := 0

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("FAIL: ", what)


func _init() -> void:
	await process_frame
	var old := []
	for id in Measure.ids():
		var now := Measure.measure(id)
		var kept: Array = Reach.TABLE.get(StringName(id), [])
		if kept.size() != now.size() or range(now.size()).any(func(i): return absf(kept[i] - now[i]) > 0.02):
			old.append(id)
	_check(old.is_empty(), "the table is out of date for %s: run scripts/tools/measure_reach.gd" % [old])
	await _test_monster()
	await _test_hero()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails else 0)


func _row(id: StringName) -> Array:
	return Reach.TABLE.get(id, Reach.UNKNOWN)


func _test_monster() -> void:
	var f := Figure.new(ZOMBIE)
	root.add_child(f)
	var state := {"world": Vector3.ZERO, "dir": 0, "action": "STAND", "anim_frame": 0, "mode": 0, "is_visible": true}
	for i in 20:
		f.drive(0.05, state)
	var row := _row(&"zombie")
	_check(f.reach().is_equal_approx(Vector2(row[0], row[1])), "standing: %s of %s" % [f.reach(), row])
	state["action"] = "ATTACK"
	f.drive(0.05, state)
	_check(f.reach().is_equal_approx(Vector2(row[2], row[3])), "striking: %s" % f.reach())
	for i in 20:
		f.drive(0.05, state)
	state["action"] = "STAND"
	f.drive(0.01, state)
	_check(f.reach().is_equal_approx(Vector2(row[2], row[3])), "on its way back it still reaches out")
	for i in 20:
		f.drive(0.05, state)
	_check(f.reach().is_equal_approx(Vector2(row[0], row[1])), "then no more")
	f.hold_death()
	_check(f.reach().is_equal_approx(Vector2(row[4], row[5])), "lying: %s" % f.reach())
	f.queue_free()


func _test_hero() -> void:
	var h := Character.new(0)
	root.add_child(h)
	var state := {"world": Vector3(3, 0, 5), "dir": 0, "action": "STAND", "anim_frame": 0}
	for i in 10:
		h.drive(0.05, state)
	var g := h.gear.copy()
	g.right = ""
	g.right_item = -1
	g.left = ""
	g.left_item = -1
	h.set_gear(g)
	await process_frame
	var bare: Vector2 = h.reach()
	_check(bare.is_equal_approx(Reach.of(&"hero_warrior_l", Reach.CALM)), "a hero with empty hands: %s" % bare)
	g.right = "staff"
	g.right_item = 123
	g.stance = "staff"
	h.set_gear(g)
	for i in 10:
		h.drive(0.05, state)
	await process_frame
	var staff: MeshInstance3D = h.hand_item("grip.R")
	var r: Vector2 = h.reach()
	for c in 8:
		var p: Vector3 = staff.global_transform * staff.get_aabb().get_endpoint(c) - h.global_position
		_check(Vector2(p.x, p.z).length() <= r.x + 0.001 and p.y <= r.y + 0.001, "the staff's end %s within %s" % [p, r])
	_check(r.x > bare.x or r.y > bare.y, "farther than the bare hand")
	h.queue_free()
