extends SceneTree

# Remake Town in the real game (plan 2026-12-03-remake-p1-town-playable.md, Task 7). Run through
# scripts/capture_remake_town.sh (engine libraries, save backup/restore, xvfb at 2560x1440).
#
#   CAPTURE_SAVE=1          save slot to load (a Town save)
#   CAPTURE_OUT=<abs dir>   where the PNGs go (local only: the 2D NPCs are the game's art, Rule #12)
#   CAPTURE_SQUARE_NPC=griswold  towner the square shots walk to (default cain); CAPTURE_SQUARE_WAIT=<s> walk budget (60)
#
# CAPTURE_MODE=church (R-10 / R-7): after the build, reports the entrance states and the church / entrance
# nodes, walks to the church door and captures it at noon (near and wide), at night, and in the Legacy look.
#
# Loads the save, switches to the Definitive look, then captures the Town at
# morning, noon, dusk and night, walks the hero four cells east (DiabloBridge.walk_to_tile) capturing mid-walk
# and after, and prints [CAPTURE] lines with the GPU frame time of the game view at 1440p.

var ctrl = null
var bridge = null
var view = null
var phase := "boot"
var wait := 0.0
var save_idx := 1
var out_dir := ""
var times := ["morning", "noon", "dusk", "night"]
var time_i := 0
var gpu_ms: Array = []
var frame_ms: Array = []   # real frame times, V-Sync off and no fps cap
var start_cell := Vector2i.ZERO
var wide_zoom := Vector2.ZERO
var walk_target := Vector2i.ZERO
var panels_shot := false

func _initialize() -> void:
	save_idx = int(OS.get_environment("CAPTURE_SAVE")) if OS.get_environment("CAPTURE_SAVE") != "" else 1
	out_dir = OS.get_environment("CAPTURE_OUT")
	if out_dir == "":
		print("[CAPTURE] FAIL: CAPTURE_OUT not set")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	ctrl = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(ctrl)

func _launch() -> bool:
	bridge = ctrl.diablo_bridge
	for attempt in range(6):
		if bridge.is_game_running():
			break
		bridge.menu_select_single_player()
		OS.delay_msec(1200)
		bridge.launch_hero_game(save_idx, 0, true)
		for i in range(40):
			OS.delay_msec(100)
			if bridge.is_game_running():
				break
	return bridge.is_game_running()

func _median(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2]

func _p99(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return b[mini(b.size() - 1, int(b.size() * 0.99))]

func _shot(tag: String) -> void:
	var img: Image = root.get_texture().get_image()
	var path := "%s/remake_town_%s.png" % [out_dir, tag]
	img.save_png(path)
	var w := img.get_width()
	var h := img.get_height()
	var crop := img.get_region(Rect2i(w / 2 - 480, h / 2 - 300, 960, 540))
	crop.save_png("%s/remake_town_%s_crop.png" % [out_dir, tag])
	var p: Dictionary = bridge.get_player_continuous_pos()
	var layers := 0
	for c in view.get_children():
		if str(c.name).begins_with("RemakeTownLayer"):
			layers += 1
	print("[CAPTURE] remake_layers_in_tree=%d" % layers)
	print("[CAPTURE] shot=%s size=%dx%d level=%d hero=(%.2f,%.2f) dir=%d action=%s class=%d layer=%s gpu_ms_median=%.2f gpu_ms_p99=%.2f frame_ms_median=%.2f frame_ms_p99=%.2f draw_calls=%d" % [
		tag, w, h, bridge.get_current_level(), float(p.get("pos_x", 0)), float(p.get("pos_y", 0)), int(p.get("dir", 0)),
		str(p.get("action", "")), int(bridge.get_player_class()), str(view.remake_layer != null and is_instance_valid(view.remake_layer)),
		_median(gpu_ms), _p99(gpu_ms), _median(frame_ms), _p99(frame_ms),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])

# Local debug data for tuning the Town classifier: per-cell piece id, solidity, special, and the piece stats.
# Numbers derived from the player's own game data: they stay in scratch/ (gitignored), never committed.
func _dump_layout_inputs() -> void:
	var grid: PackedInt32Array = bridge.get_dungeon_grid()
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var special: PackedInt32Array = bridge.get_dungeon_special_grid()
	var stats := {}
	for id in view.remake_piece_stats:
		var s: Dictionary = view.remake_piece_stats[id]
		var fc: Color = s.get("floor_color", Color())
		var tc: Color = s.get("top_color", Color())
		stats[str(id)] = {"tall": s.get("tall", false), "green": s.get("green", 0.0),
			"floor": [fc.r, fc.g, fc.b], "top": [tc.r, tc.g, tc.b], "h": s.get("height", -1)}
	var f := FileAccess.open(out_dir + "/town_inputs.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"grid": Array(grid), "solid": Array(solid), "special": Array(special), "stats": stats}))
	f.close()
	print("[CAPTURE] dumped town_inputs.json (%d pieces)" % stats.size())

# R-10 / R-7: what the live layer built for the church and the entrances (CAPTURE_MODE=church).
func _report_church() -> void:
	var grid: PackedInt32Array = bridge.get_dungeon_grid()
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var ents := RemakeTownLayout.entrances(grid, solid)
	var states: Array = []
	for k in ents:
		states.append("%s=%s" % [k, "open" if ents[k].open else "closed"])
	print("[CAPTURE] entrances: %s" % ", ".join(states))
	var world: Node3D = view.remake_layer.world
	var church := world.get_node_or_null("Remake_church")
	var pieces: Array = []
	for c in world.get_children():
		if str(c.name).begins_with("RemakeEntrance_"):
			pieces.append(str(c.name))
	var stones := 0
	for c in world.get_children():
		if str(c.name).begins_with("Remake_headstone_"):
			stones += 1
	print("[CAPTURE] church node: %s at %s; headstones: %d; entrance pieces: %s" % [
		"yes" if church != null else "MISSING", str(church.position) if church != null else "-", stones, str(pieces)])

func _set_time(name: String) -> void:
	var layer = view.remake_layer
	if layer != null and is_instance_valid(layer):
		var t: float = layer.RemakeDayNight.parse_time(name, 0.5)
		layer.fixed_time = t
		layer.time01 = t
		layer._apply_time(t)

func _process(delta: float) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	match phase:
		"boot":
			if ctrl.diablo_bridge == null or not ctrl.diablo_bridge.is_engine_ready():
				return false
			if not _launch():
				print("[CAPTURE] FAIL: game did not start")
				quit(1)
				return false
			view = ctrl.native_25d_instance
			RenderingServer.viewport_set_measure_render_time(ctrl.game_view.get_viewport_rid(), true)
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 0
			phase = "settle"
			wait = 5.0
		"settle":
			if view.perf_process_usec == 0:
				return false
			wait -= delta
			if wait <= 0.0:
				if bridge.get_current_level() != 0:
					print("[CAPTURE] FAIL: save %d is not in Town (level %d)" % [save_idx, bridge.get_current_level()])
					quit(1)
					return false
				_shot("before_enhanced")
				view.set_art_style(view.ArtStyle.DEFINITIVE)
				phase = "build"
				wait = 4.0
		"build":
			wait -= delta
			if wait <= 0.0:
				if view.remake_layer == null or not is_instance_valid(view.remake_layer):
					print("[CAPTURE] FAIL: no Remake Town layer after switching to Remake in Town")
					quit(1)
					return false
				if view.remake_layer.building:
					# plan item 2: the build is sliced across frames; the shots wait for it to land,
					# and give up a minute past the old deadline so a stuck build still fails the run
					if wait > -60.0:
						return false
					print("[CAPTURE] FAIL: the Remake Town build never finished")
					quit(1)
					return false
				_dump_layout_inputs()
				if OS.get_environment("CAPTURE_MODE") == "church":
					_report_church()
					_set_time("noon")
					walk_target = Vector2i(28, 32)   # south-east of the church door: the church, the yard and the tower in view
					phase = "to_church"
					wait = 90.0
					return false
				_set_time(times[0])
				phase = "time"
				wait = 1.5
				gpu_ms.clear()
		"time":
			var rv = view.remake_layer.viewport.get_viewport_rid() if view.remake_layer != null and is_instance_valid(view.remake_layer) else RID()
			if rv.is_valid():
				RenderingServer.viewport_set_measure_render_time(rv, true)
			frame_ms.append(delta * 1000.0)
			gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(ctrl.game_view.get_viewport_rid()) + (RenderingServer.viewport_get_measured_render_time_gpu(rv) if rv.is_valid() else 0.0))
			wait -= delta
			if wait <= 0.0:
				_shot(times[time_i])
				if times[time_i] == "noon" and not panels_shot and ctrl.get("hud") != null:
					# R-5: the new HUD with the character sheet (left) and the inventory (right) open together
					panels_shot = true
					ctrl.hud.panels.set_left(1)
					ctrl.hud.panels.set_right(1)
					phase = "panels"
					wait = 1.0
					return false
				if times[time_i] == "noon" and wide_zoom == Vector2.ZERO:
					wide_zoom = view.camera.zoom
					view.camera.zoom = Vector2(0.5, 0.5)
					phase = "wide"
					wait = 0.5
					return false
				time_i += 1
				if time_i < times.size():
					_set_time(times[time_i])
					wait = 1.5
					gpu_ms.clear()
					frame_ms.clear()
				else:
					_set_time("morning")
					var p: Dictionary = bridge.get_player_continuous_pos()
					start_cell = Vector2i(int(round(float(p.get("pos_x", 0)))), int(round(float(p.get("pos_y", 0)))))
					bridge.walk_to_tile(start_cell.x + 4, start_cell.y)
					phase = "walk"
					wait = 0.45
		"panels":
			wait -= delta
			if wait <= 0.0:
				_shot("noon_panels")
				ctrl.hud.panels.close_all()
				phase = "time"
				wait = 0.6
		"wide":
			wait -= delta
			if wait <= 0.0:
				_shot("noon_wide")
				view.camera.zoom = wide_zoom
				phase = "time"
				wait = 0.0
				time_i += 1
				_set_time(times[time_i])
				wait = 1.5
				gpu_ms.clear()
		"walk":
			wait -= delta
			if wait <= 0.0:
				_shot("walking")
				phase = "arrive"
				wait = 2.5
		"arrive":
			wait -= delta
			if wait <= 0.0:
				_shot("arrived")
				# soak: Legacy and back (G twice): the layer goes and is built again with an unchanged Town grid
				view.set_art_style(view.ArtStyle.LEGACY)
				phase = "legacy"
				wait = 1.0
		"legacy":
			wait -= delta
			if wait <= 0.0:
				view.set_art_style(view.ArtStyle.DEFINITIVE)
				phase = "back"
				wait = 4.0
		"back":
			wait -= delta
			if wait <= 0.0:
				var live: bool = view.remake_layer != null and is_instance_valid(view.remake_layer)
				_shot("after_legacy_roundtrip")
				if not live:
					print("[CAPTURE] FAIL: no Remake Town layer after Legacy and back")
					quit(1)
					return false
				# walk to the square (next to Cain) for a close look at doors, the well and the townsfolk
				var target := Vector2i(-1, -1)
				var square_npc := OS.get_environment("CAPTURE_SQUARE_NPC").to_lower()
				if square_npc == "":
					square_npc = "cain"
				for m in bridge.get_active_monsters_data():
					if str(m.get("name", "")).to_lower().contains(square_npc):
						target = Vector2i(int(round(float(m.get("pos_x", 0)))) + 2, int(round(float(m.get("pos_y", 0)))) + 2)
				if target.x < 0:
					print("[CAPTURE] done (no Cain found for the square shot)")
					quit(0)
					return false
				bridge.send_click_to_tile(target.x, target.y)
				walk_target = target
				phase = "to_square"
				wait = float(OS.get_environment("CAPTURE_SQUARE_WAIT")) if OS.get_environment("CAPTURE_SQUARE_WAIT") != "" else 60.0
		"to_square":
			wait -= delta
			var hp: Dictionary = bridge.get_player_continuous_pos()
			var hc := Vector2(float(hp.get("pos_x", 0)), float(hp.get("pos_y", 0)))
			if hc.distance_to(Vector2(walk_target)) < 1.5 or wait <= 0.0:
				_set_time("noon")
				phase = "square"
				wait = 1.5
			elif fmod(wait, 0.6) < delta:
				var hop := hc + (Vector2(walk_target) - hc).limit_length(8.0)   # the engine path search gives up on long routes
				bridge.send_click_to_tile(int(round(hop.x)), int(round(hop.y)))
		"square":
			wait -= delta
			if wait <= 0.0:
				_shot("square_noon")
				_set_time("dusk")
				phase = "square_dusk"
				wait = 1.5
		"square_dusk":
			wait -= delta
			if wait <= 0.0:
				_shot("square_dusk")
				for m in bridge.get_active_monsters_data():
					print("[CAPTURE] towner %s at (%s,%s)" % [m.get("name", "?"), m.get("pos_x", 0), m.get("pos_y", 0)])
				if view.remake_layer != null and is_instance_valid(view.remake_layer):
					var bodies: Array = []
					for id in view.remake_layer.npc_nodes:
						var b: Node3D = view.remake_layer.npc_nodes[id]
						bodies.append("%s@%s%s" % [b.name, b.position.round(), "" if b.visible else " (hidden)"])
					print("[CAPTURE] 3D townsfolk: %s" % [bodies])
				# then over to Wirt at the west edge (owner, 2026-12-04: "Wirt isn't visible")
				var wirt := Vector2i(-1, -1)
				for m in bridge.get_active_monsters_data():
					if str(m.get("name", "")).to_lower().contains("wirt"):
						wirt = Vector2i(int(round(float(m.get("pos_x", 0)))) + 2, int(round(float(m.get("pos_y", 0)))) + 2)
				if wirt.x < 0:
					print("[CAPTURE] done (no Wirt found)")
					quit(0)
					return false
				_set_time("noon")
				walk_target = wirt
				phase = "to_wirt"
				wait = 90.0
		"to_church":
			wait -= delta
			var hp: Dictionary = bridge.get_player_continuous_pos()
			var hc := Vector2(float(hp.get("pos_x", 0)), float(hp.get("pos_y", 0)))
			if hc.distance_to(Vector2(walk_target)) < 1.5 or wait <= 0.0:
				print("[CAPTURE] hero at %s for the church shots" % str(hc))
				phase = "church"
				wait = 1.5
			elif fmod(wait, 0.6) < delta:
				var hop := hc + (Vector2(walk_target) - hc).limit_length(8.0)
				bridge.send_click_to_tile(int(round(hop.x)), int(round(hop.y)))
		"church":
			wait -= delta
			if wait <= 0.0:
				_shot("church_noon")
				wide_zoom = view.camera.zoom
				view.camera.zoom = Vector2(0.6, 0.6)
				phase = "church_wide"
				wait = 1.5
		"church_wide":
			wait -= delta
			if wait <= 0.0:
				_shot("church_wide_noon")
				_set_time("night")
				phase = "church_night"
				wait = 1.5
		"church_night":
			wait -= delta
			if wait <= 0.0:
				_shot("church_wide_night")
				view.set_art_style(view.ArtStyle.LEGACY)   # the engine's own art of the same spot, to compare
				phase = "church_original"
				wait = 1.5
		"church_original":
			wait -= delta
			if wait <= 0.0:
				_shot("church_wide_original")
				view.camera.zoom = wide_zoom
				print("[CAPTURE] done")
				quit(0)
		"to_wirt":
			wait -= delta
			var hp: Dictionary = bridge.get_player_continuous_pos()
			var hc := Vector2(float(hp.get("pos_x", 0)), float(hp.get("pos_y", 0)))
			if hc.distance_to(Vector2(walk_target)) < 1.5 or wait <= 0.0:
				phase = "wirt"
				wait = 1.5
			elif fmod(wait, 0.6) < delta:
				var hop := hc + (Vector2(walk_target) - hc).limit_length(8.0)
				bridge.send_click_to_tile(int(round(hop.x)), int(round(hop.y)))
		"wirt":
			wait -= delta
			if wait <= 0.0:
				_shot("wirt_noon")
				view.set_art_style(view.ArtStyle.LEGACY)   # the engine's own art of the same spot, to compare
				phase = "wirt_original"
				wait = 1.5
		"wirt_original":
			wait -= delta
			if wait <= 0.0:
				_shot("wirt_original")
				print("[CAPTURE] done")
				quit(0)
	return false
