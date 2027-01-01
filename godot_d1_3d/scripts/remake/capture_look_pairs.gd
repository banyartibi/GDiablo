extends "res://scripts/remake/capture_remake_cathedral.gd"

# The same place in the Legacy and the Definitive look, for tools/look_colors.py (plan item 92). Run through
# scripts/look_pairs.sh (off-screen, on a copy of the saves).
#
#   LOOK_PLACES="town,village,cathedral,catacombs,caves,hell,hive,crypt"   which places (default all)
#   LOOK_PLACES="door_cathedral,door_catacombs,door_caves,door_hell,door_hive,door_crypt"   Town's ways down (never in the default)
#   LOOK_ONLY_DEFINITIVE=1   no Legacy shot: the pictures of an earlier run are the measure
#
# Per place: <place>_definitive.png, <place>_legacy.png without the HUD, and <place>.json with the GPU time of the Definitive
# view and the screen points of its surfaces: floor, wall and liquid in a dungeon; grass, path, cobble, water and tree in
# Town. Only cells the engine lights well count, so both looks are measured where there is something to see.

const LEVEL_OF := {"town": 0, "village": 0, "cathedral": 1, "catacombs": 6, "caves": 10, "hell": 14, "hive": 17, "crypt": 21}
const DOORS := {"door_cathedral": Vector2i(25, 29), "door_catacombs": Vector2i(49, 21), "door_caves": Vector2i(17, 69), "door_hell": Vector2i(41, 80),
	"door_hive": Vector2i(80, 62), "door_crypt": Vector2i(36, 24),   # their cells in trigs.cpp
	"door_tavern": Vector2i(54, 61), "door_forge": Vector2i(65, 61), "door_healer": Vector2i(54, 79), "door_witch": Vector2i(79, 19),
	"door_square": Vector2i(62, 70), "door_wirt": Vector2i(12, 54), "door_barn": Vector2i(52, 45), "door_gillian": Vector2i(42, 67), "door_east": Vector2i(73, 71)}   # and the buildings
const TOWN_CLASSES := ["grass", "path", "cobble", "water"]
const WELL_LIT := 5        # engine light: 0 bright .. 15 black
const WALL_MIDDLE := 1.1   # height of the point on a wall, in cells
const MAX_POINTS := 400
const GRID := 112

func _run() -> void:
	view = ctrl.native_25d_instance
	RenderingServer.viewport_set_measure_render_time(ctrl.game_view.get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(5.0)
	await _dbg(4, 0)   # the monsters must not kill the hero while the camera waits
	var places := OS.get_environment("LOOK_PLACES")
	for place in (places if places != "" else ",".join(LEVEL_OF.keys())).split(","):
		if DOORS.has(place):
			await _door(place)
			continue
		if not LEVEL_OF.has(place):
			print("[CAPTURE] FAIL: no place %s" % place)
			continue
		await _pair(place)
	print("[CAPTURE] done")
	quit(0)

func _pair(place: String) -> void:
	var level: int = LEVEL_OF[place]
	LEVELS = [level]
	view.camera_look_offset = Vector2.ZERO
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	if bridge.get_current_level() != level:
		if await _warp(level) < 0.0:
			return
	await _wait_built(level)
	ctrl.hud.visible = false
	if place == "village":   # Legacy draws only what is near the hero, so the hero has to stand there
		await _walk_to(_square_cell())
	await _sample(3.0)
	var surfaces := _town_surfaces() if level == 0 else _dungeon_surfaces()
	_save("%s_definitive" % place)
	var info := {"gpu_ms": _median(gpu_ms), "zoom": view.camera.zoom.x, "surfaces": surfaces}
	var f := FileAccess.open("%s/%s.json" % [out_dir, place], FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	if OS.get_environment("LOOK_ONLY_DEFINITIVE") == "":
		view.set_art_style(view.ArtStyle.LEGACY)
		await _wait(2.5)
		_save("%s_legacy" % place)
		view.set_art_style(view.ArtStyle.DEFINITIVE)
	var counts := ""
	for s in surfaces:
		counts += " %s=%d" % [s, surfaces[s].size()]
	print("[CAPTURE] pair %s level=%d gpu_ms=%.2f%s" % [place, bridge.get_current_level(), info["gpu_ms"], counts])

# A way down in Town: the hero stands before it, never on it, and the camera looks at it.
func _door(place: String) -> void:
	var at: Vector2i = DOORS[place]
	if bridge.get_current_level() != 0 and await _warp(0) < 0.0:   # a hero saved in a dungeon goes to Town first
		return
	view.camera_look_offset = Vector2.ZERO
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _wait_built(0)
	ctrl.hud.visible = false
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var stand := Vector2i(-1, -1)
	for y in range(maxi(at.y - 6, 0), mini(at.y + 7, GRID)):
		for x in range(maxi(at.x - 6, 0), mini(at.x + 7, GRID)):
			var d := Vector2(x, y).distance_to(Vector2(at))
			if d > 3.0 and d < 6.0 and solid[y * GRID + x] == 1 and (stand.x < 0 or x + y > stand.x + stand.y):
				stand = Vector2i(x, y)
	if OS.get_environment("DOORS_NEAR") == "1":   # an open way down: on the hero's own side of it, or he falls in on his way
		var best := INF
		for y in range(at.y - 6, at.y + 7):
			for x in range(at.x - 6, at.x + 7):
				var c := Vector2i(x, y)
				if Vector2(c).distance_to(Vector2(at)) > 4.0 and solid[y * GRID + x] == 1 and _hero_cell().distance_to(Vector2(c)) < best:
					best = _hero_cell().distance_to(Vector2(c))
					stand = c
	if OS.get_environment("DOORS_DEFINITIVE") != "1":   # Legacy draws only what is near the hero; Definitive draws the whole Town
		await _hop_to(stand, 1.0, 40)
	await _look_at_cell(at)
	if OS.get_environment("DOORS_OPEN") == "1":   # no save has the Hive or the Crypt open: show Definitive's open state anyway
		_open_door(place.trim_prefix("door_"))
		await _wait(1.0)
	_save("%s_definitive" % place)
	if OS.get_environment("DOORS_DEFINITIVE") != "1":
		view.set_art_style(view.ArtStyle.LEGACY)
		await _wait(2.5)
		_save("%s_legacy" % place)
		view.set_art_style(view.ArtStyle.DEFINITIVE)
	print("[CAPTURE] pair %s hero=%s stand=%s" % [place, str(_hero_cell()), str(stand)])

func _open_door(kind: String) -> void:
	var old: Node3D = view.find_child("RemakeEntrance_%s_closed" % kind, true, false)
	if old == null:
		print("[CAPTURE] %s is open already or not here" % kind)
		return
	var e: Dictionary = preload("res://scripts/remake/town/town_layout.gd").ENTRANCES[kind]
	var shown: Node3D = preload("res://scripts/remake/procgen/entrance_generator.gd").build(kind, true, e.zone.size, e.trigger - e.zone.position, 4711)
	shown.position = old.position
	old.get_parent().add_child(shown)
	old.queue_free()

func _wait_built(level: int) -> void:
	if level > 0:
		await _wait_layer_built(level)
	var t := 0.0
	while level == 0 and t < 40.0 and (view.remake_layer == null or not is_instance_valid(view.remake_layer) or view.remake_layer.building):
		await _wait(0.2)
		t += 0.2
	await _wait(2.0)

func _save(name: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])

# Where a point of the 3D world is in the picture, by way of the 2D view both looks share.
func _screen(p: Vector3) -> Vector2:
	var size := Vector2(root.get_texture().get_size())
	return (RemakeProjection.world_to_view2d(p) - view.camera.get_screen_center_position()) * view.camera.zoom + size * 0.5

func _add(points: Array, p: Vector3) -> void:
	var s := _screen(p)
	var size := Vector2(root.get_texture().get_size())
	if points.size() < MAX_POINTS and Rect2(Vector2.ZERO, size).grow(-20.0).has_point(s):
		points.append([snappedf(s.x, 0.1), snappedf(s.y, 0.1)])

func _dungeon_surfaces() -> Dictionary:
	var out := {"floor": [], "wall": [], "liquid": []}
	if not _layer_live():
		print("[CAPTURE] FAIL: no Definitive layer on level %d" % bridge.get_current_level())
		return out
	var cells: Array = view.remake_dungeon_layer._cells
	var light: PackedByteArray = bridge.get_dungeon_light_grid()
	var hero := _hero_cell()
	for i in cells.size():
		var x := i % GRID
		var y := i / GRID
		if light[i] > WELL_LIT:
			continue
		var c: Dictionary = cells[i]
		var kind: StringName = c.get("floor", &"void")
		if kind == &"lava" or kind == &"water":
			_add(out["liquid"], Vector3(x + 0.5, 0.0, y + 0.5))
		elif kind != &"void" and not str(kind).begins_with("stairs") and not bool(c.get("column", false)) and hero.distance_to(Vector2(x, y)) > 1.5:
			_add(out["floor"], Vector3(x + 0.5, 0.0, y + 0.5))
		if c.get("nw", &"") == &"wall":
			_add(out["wall"], Vector3(x + 0.15, WALL_MIDDLE, y + 0.5))
		if c.get("ne", &"") == &"wall":
			_add(out["wall"], Vector3(x + 0.5, WALL_MIDDLE, y + 0.15))
	return out

func _town_layout() -> Dictionary:
	return RemakeTownLayout.classify(bridge.get_dungeon_grid(), bridge.get_dungeon_solidity_grid(), view.remake_piece_stats)

func _town_surfaces() -> Dictionary:
	var out := {}
	for c in TOWN_CLASSES:
		out[c] = []
	out["tree"] = []
	var lay := _town_layout()
	var ground: PackedByteArray = lay.get("ground", PackedByteArray())
	for i in ground.size():
		var x := i % GRID
		var y := i / GRID
		# only cells inside their surface: the looks draw its edge differently
		var inside := x > 0 and y > 0 and x < GRID - 1 and y < GRID - 1 and ground[i - 1] == ground[i] and ground[i + 1] == ground[i] \
			and ground[i - GRID] == ground[i] and ground[i + GRID] == ground[i]
		if inside and ground[i] < TOWN_CLASSES.size():
			_add(out[TOWN_CLASSES[ground[i]]], Vector3(x + 0.5, 0.0, y + 0.5))
	for t: Vector2i in lay.get("trees", []):
		for h in [1.6, 2.2]:
			_add(out["tree"], Vector3(t.x + 0.5, h, t.y + 0.5))
	return out

# Beside the well (or Cain), in the middle of the village: paths, paving and houses.
func _square_cell() -> Vector2i:
	for m: Dictionary in bridge.get_active_monsters_data():
		if str(m.get("name", "")).to_lower().contains("cain"):
			return Vector2i(int(m.get("tile_x", 0)), int(m.get("tile_y", 0)))
	var well: Rect2i = _town_layout().get("fountain", Rect2i())
	return well.position

func _walk_to(goal: Vector2i) -> void:
	var t := 0.0
	while t < 60.0 and _hero_cell().distance_to(Vector2(goal)) > 3.0:
		var hop := _next_hop(goal, 12)
		bridge.walk_to_tile(hop.x, hop.y)
		var left := 6.0
		while left > 0.0 and _hero_cell().distance_to(Vector2(hop)) > 0.6:
			await _wait(0.25)
			left -= 0.25
		t += 6.0 - left + 0.1
	await _wait(1.0)
	print("[CAPTURE] walked to %s, goal %s" % [str(_hero_cell()), str(goal)])

# The dungeon's 3D view is measured by the base script; the Town's here.
func _sample(seconds: float) -> void:
	if view.remake_layer == null or not is_instance_valid(view.remake_layer):
		await super(seconds)
		return
	var rv: RID = view.remake_layer.viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rv, true)
	gpu_ms.clear()
	var t := 0.0
	while t < seconds:
		await process_frame
		t += root.get_process_delta_time()
		gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rv)
			+ RenderingServer.viewport_get_measured_render_time_gpu(ctrl.game_view.get_viewport_rid()))
