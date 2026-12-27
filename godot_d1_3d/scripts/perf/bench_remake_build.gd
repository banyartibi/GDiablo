extends SceneTree
# Plan item 82: rebuild a Remake dungeon level from a dumped builder input, without the game, and time it.
#   1. dump a level once from the game: D1DE_REMAKE_DUMP_DIR=<dir> (native_25d_view.gd writes
#      remake_build_<theme>_<level>.var when it builds the layer; local data, never committed)
#   2. BENCH_DUMP=<file> [BENCH_RUNS=3] tools/godot4/godot4 --path godot_d1_3d --script res://scripts/perf/bench_remake_build.gd
#      (the real renderer gives realistic mesh upload costs: scripts/lib/offscreen_run.sh)
# Prints one [BENCH] line per run: the builder's straight-through time, its per-kind split (D1DE_PERF timing on)
# and the level's counts, plus a geometry checksum so a speed change can be checked for an unchanged result.

const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")


func _init() -> void:
	var path := OS.get_environment("BENCH_DUMP")
	var f := FileAccess.open(path, FileAccess.READ) if path != "" else null
	if f == null:
		print("[BENCH] FAIL: set BENCH_DUMP to a remake_build_<theme>_<level>.var file")
		quit(1)
		return
	var d: Dictionary = f.get_var()
	f.close()
	Builder.profile = true
	var runs := maxi(1, int(OS.get_environment("BENCH_RUNS"))) if OS.get_environment("BENCH_RUNS") != "" else 3
	for r in runs:
		Kit.set_theme(d["theme"])
		var t := Time.get_ticks_usec()
		var st := Builder.build_state(d["cells"], d["solidity"], int(d["seed"]), {})
		while not bool(st["done"]):
			Builder.step_rows(st, 1)
		var rows_ms := float(Time.get_ticks_usec() - t) / 1000.0
		var built: Dictionary = Builder.finish(st)
		var total_ms := float(Time.get_ticks_usec() - t) / 1000.0
		var parts := PackedStringArray()
		var bp: Dictionary = st["prof"]
		for k in bp:
			parts.append("%s %.0f" % [k, float(bp[k]) / 1000.0])
		print("[BENCH] run %d %s L%d: total %.0f ms (rows %.0f, finish %.0f) | %s | %s | geometry %s" % [r, d["theme"],
			int(d["level"]), total_ms, rows_ms, total_ms - rows_ms, ", ".join(parts), str(built["stats"]),
			_checksum(built["root"])])
		(built["root"] as Node).free()
	quit(0)


# Vertex count and position sum per mesh surface, summed over the level, with its AABB: equal before and after a
# change that should not move geometry (order-independent; normals and UVs are not covered).
func _checksum(root: Node) -> String:
	var n := 0
	var sx := 0.0   # float64 sums: Vector3 components are float32, whose running sum depends on vertex order
	var sy := 0.0
	var sz := 0.0
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := mi.global_transform if mi.is_inside_tree() else _local_to_root(mi, root)
		for s in mi.mesh.get_surface_count():
			var verts: PackedVector3Array = xf * (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			n += verts.size()
			for v in verts:
				sx += v.x
				sy += v.y
				sz += v.z
				lo = lo.min(v)
				hi = hi.max(v)
	return "verts=%d sum=(%.2f, %.2f, %.2f) aabb=%s..%s" % [n, sx, sy, sz, str(lo.snapped(Vector3.ONE * 0.001)), str(hi.snapped(Vector3.ONE * 0.001))]


func _local_to_root(node: Node3D, root: Node) -> Transform3D:
	var xf := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf
