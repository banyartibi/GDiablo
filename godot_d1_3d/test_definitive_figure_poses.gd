extends SceneTree

# Plan item 99: a crowd shares its poses. A kept pose is the pose the figure would work out itself, monsters at the same
# moment of the same movement stand on one, a figure between two movements stands on its own skeleton.

const Host = preload("res://scripts/remake/monster/monster_host.gd")
const Families = preload("res://scripts/remake/monster/monster_families.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")
const Body = preload("res://scripts/remake/figures/figure_body.gd")
const Poses = preload("res://scripts/remake/figures/figure_poses.gd")
const Animator = preload("res://scripts/remake/character/remake_animator.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _m(id: int, frame: int, action := "ATTACK") -> Dictionary:
	return {"id": id, "type": 0, "world": Vector3(10 + id, 0, 10), "dir": 0, "action": action, "anim_frame": frame, "is_visible": true}

func _initialize() -> void:
	# the kept bones are those of the figure's own skeleton
	for id: String in ["zombie", "balrog", "diablo", "scavenger"]:
		var d := Store.data(id)
		if d == null:
			continue
		var b := Body.new(d)
		root.add_child(b)
		for action: String in ["STAND", "WALK", "ATTACK", "DEATH"]:
			for t: float in [0.0, 0.3, 0.77]:
				var pose := Animator.sample(d.table(action), t)
				b.apply_pose(pose)
				var kept := Poses.bones_of(d, pose)
				var stands := b.posed()
				if kept.size() != d.skin.get_bind_count():
					_fail("%s: %d bones for %d binds" % [id, kept.size(), d.skin.get_bind_count()])
				for i in kept.size():
					var own := stands[d.skin.get_bind_bone(i)] * d.skin.get_bind_pose(i)
					if not own.origin.is_equal_approx(kept[i].origin) or own.basis.get_rotation_quaternion().angle_to(kept[i].basis.get_rotation_quaternion()) > 0.01:
						_fail("%s %s %.2f: bone %d stands elsewhere" % [id, action, t, i])
						break
		b.queue_free()
	# ten monsters in one movement work out no more poses than one does (those further off, posed in every other frame, may
	# meet a moment or two the first did not)
	Store.data(Families.family_of(0)["family"])
	var alone := _played(1)
	var ten := _played(10)
	if alone.x == 0 or ten.x > alone.x + 4:
		_fail("ten monsters worked out %d poses, one alone %d" % [ten.x, alone.x])
	# a new movement blends in on the figure's own skeleton, then it is on a shared one again
	if alone.y < 2 or alone.y > 8:
		_fail("a figure between two movements stands on its own skeleton for a tenth of a second: %d frames" % alone.y)
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_definitive_figure_poses")
	quit(0)

# `n` monsters attack, then stand: how many poses were worked out, and in how many frames the first one blended.
func _played(n: int) -> Vector2i:
	var h := Host.new()
	root.add_child(h)
	h.focus = Vector3(10, 0, 10)
	var blended := 0
	for i in 48:
		var all: Array = []
		for k in n:
			all.append(_m(1 + k, i / 3) if i < 30 else _m(1 + k, 0, "STAND"))
		if i == 1:
			for f in h.figures.values():
				f._animator.idle_time = 0.0       # else each breathes in its own time
		h.update(1.0 / 60.0, all)
		blended += int((h.figures[1])._animator.blending())
	var made := h.poses.made
	h.clear()
	h.free()
	return Vector2i(made, blended)
