extends SceneTree

# How far every figure reaches in its movements: writes scripts/remake/figures/figure_reach.gd's table. To be run after a figure changed:
#   tools/godot4/godot4 --headless --path godot_d1_3d --script scripts/tools/measure_reach.gd
# test_figure_reach.gd says when it is due.

const Animator = preload("res://scripts/remake/character/remake_animator.gd")
const Poses = preload("res://scripts/remake/figures/figure_poses.gd")
const DIR := "res://assets/figures/"
const TABLE := "res://scripts/remake/figures/figure_reach.gd"
const Reach = preload("res://scripts/remake/figures/figure_reach.gd")
const STEPS := 12


func _init() -> void:
	var lines := ""
	for id in ids():
		lines += "\t&\"%s\": [%s],\n" % [id, ", ".join(Array(measure(id)).map(func(v: float) -> String: return "%.2f" % v))]
	var code := FileAccess.get_file_as_string(TABLE)
	var from := code.find("{\n", code.find("const TABLE")) + 2
	var out := FileAccess.open(TABLE, FileAccess.WRITE)
	out.store_string(code.left(from) + lines + code.substr(code.find("}", from)))
	print("%d figures" % ids().size())
	quit()


static func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".res") and not f.begins_with("town_"):
			out.append(f.get_basename())
	return out


## Out from where it stands and up: calm, in any other movement, and as it lies in the end. Rounded up to 0.01.
static func measure(id: String) -> PackedFloat32Array:
	var d: DefinitiveFigureData = load(DIR + id + ".res")
	var moves := d
	if d.anims.is_empty():                # a hero's armour: the light one's movements
		moves = load(DIR + id.left(-1) + "l.res")
	var boxes := {}                       # bind -> where its points are in the mesh
	for s in d.mesh.get_surface_count():
		var a := d.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var many: int = a[Mesh.ARRAY_BONES].size() / points.size()
		for i in points.size():
			for j in many:
				if a[Mesh.ARRAY_WEIGHTS][i * many + j] > 0.25:
					var b: int = a[Mesh.ARRAY_BONES][i * many + j]
					boxes[b] = boxes[b].expand(points[i]) if boxes.has(b) else AABB(points[i], Vector3.ZERO)
	var out := PackedFloat32Array([0, 0, 0, 0, 0, 0])
	for key: String in moves.anims:
		var action := key.get_slice("|", 0)
		for step in STEPS + 1:
			var bones := Poses.bones_of(d, Animator.sample(moves.anims[key], float(step) / STEPS))
			for b: int in boxes:
				for c in 8:
					var p: Vector3 = bones[b] * (boxes[b] as AABB).get_endpoint(c)
					var kinds := [Reach.how(action, false)]
					if action == "DEATH" and step == STEPS:
						kinds.append(Reach.LYING)
					for k: int in kinds:
						out[k] = maxf(out[k], Vector2(p.x, p.z).length())
						out[k + 1] = maxf(out[k + 1], p.y)
	for i in out.size():
		out[i] = ceilf(out[i] * 100.0) / 100.0
	return out
