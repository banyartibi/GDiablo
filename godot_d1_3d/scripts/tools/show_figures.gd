extends SceneTree

# Pictures of the baked Definitive figures in the game's projection, for tools/figures/compare.py. A 160x160 box of original
# pixels at --k times the size, the figure's cell in its middle, 16 pixels above the lower edge, as in the original's sprites.
#   ... -s res://scripts/tools/show_figures.gd -- --list=<jobs.json> --out=<dir> [--k=3]
# A job: {"id", "out", "dir", "table", "t", "keys": [[channel, [r,g,b], [r,g,b]], ...], "stone": bool}; or with "monster": <engine type> and
# "state", or "hero": <RemakeCharacter state>, the game's own nodes are shown; "object": <level object kind>, "state", "turn" shows a
# level object, and with "file": <path of a packed .res> one that is not in the game (scripts/show_blend.sh). --tall=n adds n original pixels
# on top of the box; with it the cell sits 36 above the lower edge.

const Proj = preload("res://scripts/remake/remake_projection.gd")
const Animator = preload("res://scripts/remake/character/remake_animator.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")
const Body = preload("res://scripts/remake/figures/figure_body.gd")
const Props = preload("res://scripts/remake/dungeon/cathedral_props.gd")
const Objects = preload("res://scripts/remake/objects/object_store.gd")
const BOX := Vector2i(160, 160)


func _initialize() -> void:
	create_timer(500.0).timeout.connect(func() -> void: quit(3))
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		arg[kv[0]] = kv[1] if kv.size() > 1 else ""
	var jobs: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(arg.get("list", ""))))
	if not jobs is Array:
		push_error("no job list")
		quit(2)
		return
	var k := int(arg.get("k", "3"))
	var tall := int(arg.get("tall", "0"))
	var box := BOX + Vector2i(0, tall)
	var out := str(arg["out"])
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = box * k
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.74, 0.80)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	vp.add_child(env)
	var cam := Camera3D.new()
	vp.add_child(cam)
	Proj.configure_camera(cam, box * k, float(k), Vector3.ZERO)
	cam.position += cam.transform.basis.y * ((64.0 if tall == 0 else box.y * 0.5 - 36.0) / Proj.PX_PER_UNIT)
	cam.make_current()
	var b := cam.transform.basis
	var key := DirectionalLight3D.new()
	vp.add_child(key)
	key.transform = Transform3D(Basis.looking_at(-(b.z * 0.9 + b.y * 1.0 - b.x * 0.75), Vector3.UP), Vector3.ZERO)
	key.light_energy = 1.9
	key.light_color = Color(1.0, 0.95, 0.86)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 220.0
	for job: Dictionary in jobs:
		var node := _make(job)
		if node == null:
			continue
		vp.add_child(node)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join(str(job["out"]) + ".png"))
		node.free()
	print("show_figures: %d pictures" % jobs.size())
	quit()


func _make(job: Dictionary) -> Node3D:
	if job.has("hero"):
		return (load("res://scripts/tools/show_hero.gd") as GDScript).call("make", job)
	if job.has("file"):
		var o := Node3D.new()
		Objects._data[&"draft"] = load(str(job["file"]))
		Objects.fill(o, &"draft")
		o.rotation.y = deg_to_rad(float(job.get("turn", 0.0)))
		return o
	if job.has("object"):
		var o: Node3D = Props.build(StringName(str(job["object"])), 7, int(job.get("state", 0)))
		o.rotation.y = deg_to_rad(float(job.get("turn", 0.0)))
		return o
	var d := Store.data(str(job["id"]))
	if d == null:
		push_error("no figure " + str(job["id"]))
		return null
	var h: Array = job.get("hide", [0, 0, 0, 0])
	var more := {"stone": 1.0 if bool(job.get("stone", false)) else 0.0,
		"hide": Vector4(h[0], h[1], h[2], h[3]), "aaa_hero": 1.0 if bool(job.get("aaa", false)) else 0.0}
	if bool(job.get("detail", false)):
		more["use_detail"] = 1.0
		more["detail_tex"] = load("res://assets/figures/detail_atlas.png")
	more.merge(Store.albedo_more(d))
	var body := Body.new(d, Store.new_material(job.get("keys", []), more))
	var parts := (str(job.get("table", "STAND")) + "||").split("|")
	var a := Store.data(str(job["anims"])) if job.has("anims") else d   # a hero's tiers share the light one's tables
	var pose := Animator.sample(a.table(parts[0], parts[1], parts[2] == "town"), float(job.get("t", 0.0)))
	body.apply_pose(pose)
	body.scale = Vector3.ONE * float(job.get("scale", 1.0))
	body.set_facing(Animator.dir_to_angle(int(job.get("dir", 0))))
	return body
