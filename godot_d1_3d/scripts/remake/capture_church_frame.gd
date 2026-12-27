extends SceneTree

# R-10 / R-7 style frame, offline: builds the Remake Town layer from a local dump of the engine's Town inputs
# (scripts/remake/capture_remake_town.gd writes town_inputs.json; numbers from the player's own game data, kept
# in scratch/, never committed) and renders the church and every entrance, closed and then forced open,
# without the engine. Run through scripts/capture_remake_church_frame.sh (xvfb).
#
#   CAPTURE_INPUT=<abs town_inputs.json>   CAPTURE_OUT=<abs dir>   CAPTURE_ONLY=church (optional: church shots only)

const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const RemakeTownLayerScript = preload("res://scripts/remake/town/remake_town_layer.gd")

const VIEW := Vector2i(1600, 1000)
const SETTLE_FIRST := 90
const SETTLE := 12

var out_dir := ""

func _layout(open_all: bool) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CAPTURE_INPUT")))
	var grid := PackedInt32Array(d.grid)
	var solid := PackedByteArray(d.solid)
	var stats := {}
	for k in d.stats:
		var s = d.stats[k]
		stats[int(k)] = {"tall": s.tall, "height": s.h, "floor_color": Color(s.floor[0], s.floor[1], s.floor[2]),
			"top_color": Color(s.top[0], s.top[1], s.top[2]), "green": s.green}
	var lay: Dictionary = RemakeTownLayout.classify(grid, solid, stats)
	lay = RemakeTownLayout.place_town_pieces(lay, grid, solid)
	lay = RemakeTownLayout.place_landmarks(lay, solid, [])
	if open_all:
		for k in lay.entrances:
			lay.entrances[k].open = true
	print("[CHURCH] church=%s yard=%s headstones=%d entrances=%s" % [str(lay.church), str(lay.churchyard),
		lay.headstones.size(), str(lay.entrances.keys())])
	return lay

func _shot(layer, focus: Vector3, texel: float, tod: float, name: String, settle: int) -> void:
	layer.fixed_time = tod
	layer.time01 = tod
	layer._apply_time(tod)
	RemakeProjection.configure_camera(layer.camera, VIEW, texel, focus)
	for i in settle:
		await process_frame
	var img: Image = layer.viewport.get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	img.save_png(path)
	print("[CHURCH] saved ", path)

func _initialize() -> void:
	out_dir = OS.get_environment("CAPTURE_OUT")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(640, 400))
	_run.call_deferred()

func _run() -> void:
	var only := OS.get_environment("CAPTURE_ONLY")
	var first := true
	for open_all in [false, true]:
		if open_all and only == "church":
			break
		var layer = RemakeTownLayerScript.new()
		layer.external_hero = true
		root.add_child(layer)
		layer.build(_layout(open_all), VIEW)
		# plan item 2: in a live tree the build is sliced across frames; the shots wait for it to land
		var guard := 0
		while layer.building and guard < 4000:
			await process_frame
			guard += 1
		layer.viewport.msaa_3d = Viewport.MSAA_4X
		var tag := "open" if open_all else "closed"
		if not open_all:
			await _shot(layer, Vector3(23.0, 6.5, 20.5), 0.78, 0.5, "church_noon", SETTLE_FIRST if first else SETTLE)
			first = false
			await _shot(layer, Vector3(23.0, 6.5, 20.5), 0.78, 0.80, "church_dusk", SETTLE)
			await _shot(layer, Vector3(30.0, 1.5, 26.0), 1.6, 0.5, "church_door_yard_noon", SETTLE)
		if only != "church":
			var spots := {"catacombs": Vector3(49.5, 1.0, 20.0), "caves": Vector3(16.5, 1.0, 69.5),
				"hell": Vector3(41.0, 0.5, 79.5), "hive": Vector3(81.0, 1.0, 62.5), "crypt": Vector3(36.0, 0.5, 23.0)}
			for k in spots:
				await _shot(layer, spots[k], 2.0, 0.85 if k == "hell" else 0.5, "entrance_%s_%s" % [k, tag], SETTLE)
		layer.queue_free()
		await process_frame
	quit(0)
