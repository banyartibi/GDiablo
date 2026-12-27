extends SceneTree

# Remake Cathedral contact sheet (docs/superpowers/plans/2026-12-06-remake-cathedral.md): renders generated
# pieces under the Diablo camera with a warm torch over each and a cold, dim ambient, labels them, and saves a
# PNG to scratch/remake_cathedral/ (gitignored) for review. Needs a display; run under xvfb-run on a server:
#
#   xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT_BIN" --display-driver x11 --gpu-index 0 \
#       --path godot_d1_3d -s ../tools/remake_cathedral_contact_sheet.gd -- --kit
#
#   --kit     every kit builder x variant (Task 2) -> contact_kit.png
#   --props   every prop kind x state 0/1 (Task 3) -> contact_props.png; a lit torch shows by its own Flame
#             --kinds=a,b,c limits it to those kinds (a batch of Task 12)
# A later task adds --megatiles.

const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const RemakeCathedralKit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const RemakeCathedralProps = preload("res://scripts/remake/dungeon/cathedral_props.gd")

const VIEW := Vector2i(2000, 2000)
const TEXEL_SCALE := 2.0
const COLS := 6
const COL_STEP := 3.4    # world units of (x - z) between columns: 109 world px on screen
const ROW_STEP := 12.0   # world units of (x + z) between rows: 192 world px on screen (4 rows fit VIEW)
const SETTLE_FRAMES := 90

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("remake cathedral contact sheet needs a display (run without --headless, e.g. under xvfb-run)")
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	var mode := "kit" if args.has("--kit") else ("props" if args.has("--props") else "")
	if mode == "":
		print("usage: ... -s ../tools/remake_cathedral_contact_sheet.gd -- --kit | --props")
		quit(2)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(640, 360))
	# the engine light map is not running here: without this every crypt material renders black
	RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 0.0)

	var sv := SubViewport.new()
	sv.size = VIEW
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.msaa_3d = Viewport.MSAA_4X
	sv.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	root.add_child(sv)
	var world := Node3D.new()
	sv.add_child(world)
	_add_environment(world)

	var items := _kit_items() if mode == "kit" else _prop_items()
	var rows := int(ceil(float(items.size()) / float(COLS)))
	for i in items.size():
		var it: Dictionary = items[i]
		var col := i % COLS
		var row := i / COLS
		var origin := _plot_origin(col, row)
		var plot := Node3D.new()
		plot.position = origin
		world.add_child(plot)
		var floor_under: bool = it.get("floor", true)
		if floor_under:
			for fx in [-1, 0, 1]:
				for fz in [-1, 0, 1]:
					var f := RemakeCathedralKit.build_floor(i * 9 + (fx + 1) * 3 + fz + 1, 0.0)
					f.position = Vector3(fx, 0, fz)
					plot.add_child(f)
		var piece: Node3D = it.node
		plot.add_child(piece)
		var own_light: bool = it.get("own_light", false)
		if not own_light:
			var torch := OmniLight3D.new()
			torch.light_color = Color(1.0, 0.62, 0.32)
			torch.light_energy = 1.3
			torch.omni_range = 3.2
			torch.omni_attenuation = 1.2
			torch.shadow_enabled = true
			torch.position = Vector3(1.25, 1.9, 1.25)
			plot.add_child(torch)
		var label := Label3D.new()
		label.text = str(it.label)
		label.pixel_size = 0.006
		label.font_size = 40
		label.outline_size = 10
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.shaded = false
		label.modulate = Color(0.95, 0.92, 0.85)
		label.position = Vector3(1.6, -0.2, 1.6)
		plot.add_child(label)

	var cam := Camera3D.new()
	world.add_child(cam)
	var centre := (_plot_origin(0, 0) + _plot_origin(COLS - 1, rows - 1)) * 0.5 + Vector3(0.5, 1.0, 0.5)
	RemakeProjection.configure_camera(cam, VIEW, TEXEL_SCALE, centre)
	cam.current = true

	for f in SETTLE_FRAMES:
		await process_frame
	var img := sv.get_texture().get_image()
	var out_dir := ProjectSettings.globalize_path("res://").path_join("../scratch/remake_cathedral").simplify_path()
	DirAccess.make_dir_recursive_absolute(out_dir)
	var path := out_dir.path_join("contact_%s.png" % mode)
	img.save_png(path)
	print("saved %s (%d items)" % [path, items.size()])
	quit(0)

# Screen columns run along (x - z), rows along (x + z): the plots line up with the image's axes.
func _plot_origin(col: int, row: int) -> Vector3:
	var a := float(col) * COL_STEP
	var b := float(row) * ROW_STEP
	return Vector3((a + b) * 0.5, 0.0, (b - a) * 0.5)

func _add_environment(world: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.035, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.52)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	# a faint cold moonlight from the camera side so the unlit faces still read
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.55, 0.65, 0.85)
	fill.light_energy = 0.35
	fill.rotation_degrees = Vector3(-50.0, 20.0, 0.0)
	world.add_child(fill)

func _kit_items() -> Array:
	var K := RemakeCathedralKit
	var nw: int = K.Edge.NW
	var ne: int = K.Edge.NE
	var items: Array = []
	for e in [ne, nw]:
		var en := "NE" if e == ne else "NW"
		items.append({"label": "wall " + en, "node": K.build_wall(e, 1)})
	items.append({"label": "wall NE tall", "node": K.build_wall(ne, 2, true)})
	items.append({"label": "wall NW tall", "node": K.build_wall(nw, 2, true)})
	for v in [&"niche", &"cracked", &"chains", &"sconce", &"blood"]:
		items.append({"label": "wall NE " + str(v), "node": K.build_wall(ne, 3, false, v)})
	items.append({"label": "wall NW niche", "node": K.build_wall(nw, 4, false, &"niche")})
	var corner := Node3D.new()
	corner.add_child(K.build_wall(ne, 5))
	corner.add_child(K.build_wall(nw, 6))
	corner.add_child(K.build_column(5))
	items.append({"label": "corner + column", "node": corner})
	var col := Node3D.new()
	var c := K.build_column(7)
	c.position = Vector3(0.5, 0, 0.5)
	col.add_child(c)
	items.append({"label": "column", "node": col})
	items.append({"label": "arch NE", "node": K.build_arch(ne, 1)})
	items.append({"label": "arch NW", "node": K.build_arch(nw, 2)})
	for e in [ne, nw]:
		var en := "NE" if e == ne else "NW"
		var d := Node3D.new()
		d.add_child(K.build_door_frame(e, 1))
		d.add_child(K.build_door_leaf(e, 1))
		items.append({"label": "door %s closed" % en, "node": d})
		var o := Node3D.new()
		o.add_child(K.build_door_frame(e, 2))
		var leaf := K.build_door_leaf(e, 2)
		K.set_door_open(leaf, 1.0)
		o.add_child(leaf)
		items.append({"label": "door %s open" % en, "node": o})
	items.append({"label": "floor", "node": K.build_floor(1, 0.0), "floor": false})
	items.append({"label": "floor blood 0.8", "node": K.build_floor(2, 0.8), "floor": false})
	items.append({"label": "stairs down NE", "node": K.build_stairs(ne, true, 1), "floor": false})
	items.append({"label": "stairs down NW", "node": K.build_stairs(nw, true, 2), "floor": false})
	items.append({"label": "stairs up NE", "node": K.build_stairs(ne, false, 1)})
	items.append({"label": "stairs up NW", "node": K.build_stairs(nw, false, 2)})
	return items

# Each prop on the plot's centre cell (props' origin is the cell centre); a wall torch on a NE wall of that cell.
func _prop_items() -> Array:
	var P := RemakeCathedralProps
	var items: Array = []
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kinds="):
			only = a.trim_prefix("--kinds=").split(",")
	for kind in P.KINDS:
		if not only.is_empty() and not only.has(str(kind)):
			continue
		for state in [0, 1]:
			var holder := Node3D.new()
			if kind in [&"torch_wall", &"wall_trap", &"banner"]:
				holder.add_child(RemakeCathedralKit.build_wall(RemakeCathedralKit.Edge.NE, 3))
			var prop: Node3D = P.build(kind, 3, state)
			prop.position = Vector3(0.5, 0.0, 0.5)
			holder.add_child(prop)
			var lit: bool = state == 1 and prop.find_child("Flame", true, false) != null
			items.append({"label": "%s %d" % [kind, state], "node": holder, "own_light": lit})
	return items
