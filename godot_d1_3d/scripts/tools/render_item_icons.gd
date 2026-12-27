extends SceneTree

# Renders the bag picture of every item model (plan item 93): <out>/<icurs + 12>.png, 112 px to a bag cell, transparent
# background. Run it through scripts/render_item_icons.sh (off-screen, CPU renderer).
#   --out=<dir>  --items=<icurs,icurs,…> (default: every id of assets/icons/known_ids.json)

const Models = preload("res://scripts/remake/items/item_models.gd")

const PX := 112
const SS := 2   # rendered twice as large, then halved: clean edges

var _vp: SubViewport
var _cam: Camera3D
var _mi: MeshInstance3D


func _stage() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.90, 0.90, 0.92)
	sm.sky_horizon_color = Color(0.26, 0.26, 0.27)
	sm.ground_horizon_color = Color(0.12, 0.12, 0.12)
	sm.ground_bottom_color = Color(0.05, 0.05, 0.05)
	sm.sun_angle_max = 0.0
	sky.sky_material = sm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.5
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	we.environment = e
	_vp.add_child(we)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.position = Vector3(0, 0, 6)
	_cam.near = 0.1
	_cam.far = 12.0
	_vp.add_child(_cam)
	for l: Array in [[Vector3(-42, -38, 0), 1.55, Color(1.0, 0.98, 0.94)], [Vector3(-12, 62, 0), 0.25, Color(0.82, 0.88, 1.0)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		d.shadow_enabled = l[1] > 1.0
		d.directional_shadow_max_distance = 12.0
		_vp.add_child(d)
	_mi = MeshInstance3D.new()
	_vp.add_child(_mi)


func _shot(m: ArrayMesh, cells: Vector2i) -> Image:
	_vp.size = cells * PX * SS
	_cam.size = float(cells.y)
	_mi.mesh = m
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var im := _vp.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	im.resize(cells.x * PX, cells.y * PX, Image.INTERPOLATE_LANCZOS)
	return im


func _initialize() -> void:
	var out := ""
	var items: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--items="):
			for s in a.trim_prefix("--items=").split(","):
				items.append(int(s))
	if items.is_empty():
		var known: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../assets/icons/known_ids.json")))
		for id in known["items"]:
			items.append(int(id) - 12)
	DirAccess.make_dir_recursive_absolute(out)
	Models.Kit.material().set_shader_parameter("gain", 0.85)   # the originals are dark pictures
	_stage()
	var done := 0
	for i: int in items:
		var m := Models.mesh(i)
		if m == null:
			continue
		var im: Image = await _shot(m, Models.cells(i))
		im.save_png(out.path_join("%d.png" % (i + 12)))
		done += 1
	print("render_item_icons: %d of %d pictures" % [done, items.size()])
	quit(0)
