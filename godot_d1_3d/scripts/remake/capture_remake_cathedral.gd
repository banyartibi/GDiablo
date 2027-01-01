extends SceneTree

# Remake Cathedral in the real game (plan 2026-12-06-remake-cathedral, Task 10). Run through
# scripts/capture_remake_cathedral.sh (engine libraries, save backup/restore, xvfb at 2560x1440, D1DE_DEV_WARP=1).
#
#   CAPTURE_SAVE=1          save slot to load (a Town save)
#   CAPTURE_OUT=<abs dir>   where the PNGs go (local only: the 2D sprites are the game's art, Rule #12)
#
# One launch: Town -> dev warp to levels 1..4; per level a wide and a hero shot in Remake, the same frame in
# the Legacy look, a 6-cell walk with a mid-walk shot, and a [CAPTURE] line with the build time and GPU frame time.
# Then the Rule #6 soak (warp 0 -> 1 -> 13 -> 0, ~10 s each, HUD open) and the Cathedral stairs from Town.

# CAPTURE_LEVELS="5,6,7,8" shoots other Remake bands (the Catacombs); default the Cathedral
var LEVELS: Array = _levels_from_env()

static func _levels_from_env() -> Array:
	var e := OS.get_environment("CAPTURE_LEVELS")
	if e == "":
		return [1, 2, 3, 4]
	var out: Array = []
	for p in e.split(","):
		if p.strip_edges().is_valid_int():
			out.append(int(p))
	return out
const RemakeCathedralSetPiecesRef = preload("res://scripts/remake/dungeon/cathedral_set_pieces.gd")

var ctrl = null
var bridge = null
var view = null
var out_dir := ""
var save_idx := 1
var started := false
var gpu_ms: Array = []
var frame_ms: Array = []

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

func _layer_live() -> bool:
	return view.remake_dungeon_layer != null and is_instance_valid(view.remake_dungeon_layer)

# Wait `seconds`, sampling the game view's GPU time (plus the 3D layer's) and the real frame time every frame.
func _sample(seconds: float) -> void:
	gpu_ms.clear()
	frame_ms.clear()
	var left := seconds
	var last_us := Time.get_ticks_usec()
	while left > 0.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var d := float(now - last_us) / 1.0e6
		last_us = now
		left -= d
		frame_ms.append(d * 1000.0)
		var g := RenderingServer.viewport_get_measured_render_time_gpu(ctrl.game_view.get_viewport_rid())
		if _layer_live():
			var rv: RID = view.remake_dungeon_layer.viewport.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(rv, true)
			g += RenderingServer.viewport_get_measured_render_time_gpu(rv)
		gpu_ms.append(g)

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _shot(tag: String) -> void:
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, tag])
	var w := img.get_width()
	var h := img.get_height()
	img.get_region(Rect2i(w / 2 - 480, h / 2 - 300, 960, 540)).save_png("%s/%s_crop.png" % [out_dir, tag])
	var p: Dictionary = bridge.get_player_continuous_pos()
	print("[CAPTURE] shot=%s level=%d hero=(%.2f,%.2f) hp=%d dead=%s layer=%s" % [tag, bridge.get_current_level(),
		float(p.get("pos_x", 0)), float(p.get("pos_y", 0)), bridge.get_player_hp(), str(bridge.is_player_dead()), str(_layer_live())])
	# plan item 10: the engine's monsters, how many the host can draw (enabled families), how many it draws in 3D
	if _layer_live() and view.remake_dungeon_layer.has_method("drawn_monster_ids"):
		var ms: Array = bridge.get_active_monsters_data()
		var drawable := 0
		for m: Dictionary in ms:
			if RemakeMonsterHost.drawable(int(m.get("type", -1))) and bool(m.get("is_alive", true)):
				drawable += 1
		var cs: Array = bridge.get_active_corpses() if bridge.has_method("get_active_corpses") else []
		print("[CAPTURE] monsters shot=%s engine=%d drawable=%d drawn3d=%d corpses=%d corpses3d=%d" % [tag, ms.size(), drawable,
			view.remake_dungeon_layer.drawn_monster_ids().size(), cs.size(), view.remake_dungeon_layer.drawn_corpse_cells().size()])
		var typed := 0
		var uniques := 0
		for cc: Dictionary in cs:
			if int(cc.get("monster_type", -1)) >= 0:
				typed += 1
				if RemakeMonsterFamilies.type_of_name(str(cc.get("monster_name", ""))) < 0:
					uniques += 1
		print("[CAPTURE] corpses shot=%s typed=%d uniques=%d" % [tag, typed, uniques])
		var mis: Array = bridge.get_active_missiles() if bridge.has_method("get_active_missiles") else []
		var kinds := {}
		for mm: Dictionary in mis:
			kinds[int(mm.get("type", -1))] = int(kinds.get(int(mm.get("type", -1)), 0)) + 1
		print("[CAPTURE] missiles shot=%s engine=%d by_graphic=%s drawn3d=%d" % [tag, mis.size(), str(kinds), view.remake_dungeon_layer.drawn_missile_ids().size()])

# Warp, wait for the engine level and (levels 1-4 in Remake) for the layer. Returns the seconds the layer took.
func _warp(level: int) -> float:
	var ok: bool = bridge.dev_warp_to_level(level)
	print("[CAPTURE] warp %d -> %s" % [level, str(ok)])
	_watch_loading_hold(level)   # plan item 60, runs alongside
	var t := 0.0
	while bridge.get_current_level() != level and t < 30.0:
		await _wait(0.25)
		t += 0.25
	if bridge.get_current_level() != level:
		print("[CAPTURE] FAIL: warp to %d did not arrive (level %d)" % [level, bridge.get_current_level()])
		return -1.0
	var t1 := Time.get_ticks_usec()
	var live_wait := 0.0
	# not just any live layer: the previous level's stays live until the view's next grid sync replaces it
	while level in LEVELS and view.art_style == view.ArtStyle.DEFINITIVE and (not _layer_live() or view._remake_dungeon_level != view._remake_level_key()) and view._remake_dungeon_failed_level != level and live_wait < 40.0:
		await _wait(0.1)
		live_wait += 0.1
	# Plan item 2: the build is sliced across frames; the shots wait for it to land.
	var layer = view.remake_dungeon_layer
	while layer != null and is_instance_valid(layer) and layer.building and live_wait < 60.0:
		await _wait(0.1)
		live_wait += 0.1
	return float(Time.get_ticks_usec() - t1) / 1.0e6

# Plan item 60: the Loading screen must hide only once the new level's Remake layer is built. Watches every frame
# from the warp until the screen has been up and gone again (or 60 s), and prints what the view said when it went.
func _watch_loading_hold(level: int) -> void:
	var ll = ctrl.get("loading_layer")
	if ll == null:
		print("[CAPTURE] loading-hold level=%d: no loading screen" % level)
		return
	var t0 := Time.get_ticks_usec()
	var seen := false
	var held_seen := false
	var shown_at := 0.0
	while float(Time.get_ticks_usec() - t0) / 1.0e6 < 60.0:
		await process_frame
		var now := float(Time.get_ticks_usec() - t0) / 1.0e6
		if ll.visible and not seen:
			seen = true
			shown_at = now
		if ll.visible and bridge.has_method("is_game_logic_held") and bridge.is_game_logic_held():
			held_seen = true   # plan item 63
		elif seen and not ll.visible:
			var pending: bool = view.remake_build_pending()
			var layer = view.remake_dungeon_layer if level > 0 else view.remake_layer
			var built: bool = layer != null and is_instance_valid(layer) and not layer.building
			var remake: bool = view.art_style == view.ArtStyle.DEFINITIVE
			print("[CAPTURE] loading-hold level=%d shown_s=%.2f hidden_at_s=%.2f pending_at_hide=%s layer_built=%s%s" % [
				level, now - shown_at, now, str(pending), str(built),
				"" if not remake or (built and not pending) else "  FAIL: the Loading screen went before the Remake layer was built"])
			# plan item 63: the game logic was held under the screen and lets go once it hides
			for i in 10:
				await process_frame
			var still: bool = bridge.has_method("is_game_logic_held") and bridge.is_game_logic_held()
			print("[CAPTURE] logic-hold level=%d held_under_screen=%s held_after=%s%s" % [level, str(held_seen), str(still),
				"  FAIL: the game logic is still held after the Loading screen" if still else ""])
			return
	print("[CAPTURE] loading-hold level=%d: %s" % [level, "never hid in 60 s  FAIL" if seen else "never shown"])

# Plan item 59 (diagnosis): a door drawn as a flat white slab. Per level: every mesh of the Remake layer with no
# material anywhere (Godot draws those flat white), every 2D node still visible on a door cell, and a shot after
# walking to the nearest door.
func _capture_doors() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	for level in LEVELS:
		await _warp(level)
		await _wait(1.0)
		var layer = view.remake_dungeon_layer
		var bare: Array = []
		var stack: Array = [layer] if layer != null and is_instance_valid(layer) else []
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			stack.append_array(n.get_children())
			var mi := n as MeshInstance3D
			if mi == null or not mi.is_visible_in_tree() or mi.mesh == null or mi.material_override != null:
				continue
			for si in mi.mesh.get_surface_count():
				if mi.get_surface_override_material(si) == null and mi.mesh.surface_get_material(si) == null:
					bare.append("%s@%s" % [str(layer.get_path_to(mi)), str(mi.global_position.snapped(Vector3(0.1, 0.1, 0.1)))])
					break
		print("[CAPTURE] doors level=%d bare_meshes=%d %s" % [level, bare.size(), str(bare.slice(0, 8))])
		var doors: Array = []
		for o in bridge.get_active_objects():
			var e: Dictionary = RemakeCathedralObjects.BY_TYPE.get(int(o.get("type", -1)), {})
			if str(e.get("kind", "")) == "door":
				doors.append(o)
		var p: Dictionary = bridge.get_player_continuous_pos()
		var hero := Vector2(float(p.get("pos_x", 0)), float(p.get("pos_y", 0)))
		doors.sort_custom(func(a, b): return hero.distance_to(Vector2(a["tile_x"], a["tile_y"])) < hero.distance_to(Vector2(b["tile_x"], b["tile_y"])))
		for o in doors:
			var c := Vector2i(int(o["tile_x"]), int(o["tile_y"]))
			var vis2d: Array = []
			var ts = view.tile_sprites.get(c, null)
			if ts != null and is_instance_valid(ts) and ts.is_visible_in_tree():
				vis2d.append("tile tex=%s mat=%s" % [str(ts.texture != null), str(ts.material)])
			var os = view.object_sprites.get(int(o.get("id", -1)), null)
			if os != null and is_instance_valid(os) and os.is_visible_in_tree():
				vis2d.append("object tex=%s mat=%s mod=%s" % [str(os.texture != null), str(os.material), str(os.self_modulate)])
			var leaf: bool = layer != null and is_instance_valid(layer) and layer.door_leaves.has(c)
			print("[CAPTURE] doors level=%d door type=%d cell=%s mode=%s leaf=%s visible2d=%s%s" % [level, int(o.get("type", -1)), str(c), "open" if bool(o.get("is_open", false)) else "closed", str(leaf), str(vis2d), "" if leaf else "  NO_LEAF"])
		# open the two nearest doors (the hero walks there and operates them), then list what draws in 2D around each
		for o in doors.slice(0, 2):
			bridge.interact_with_object(int(o["id"]), int(o["tile_x"]), int(o["tile_y"]))
			await _wait(9.0)
			var c := Vector2i(int(o["tile_x"]), int(o["tile_y"]))
			var opened := false
			for o2 in bridge.get_active_objects():
				if int(o2.get("id", -1)) == int(o["id"]):
					opened = bool(o2.get("is_open", false))
			var near: Array = []
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var ts = view.tile_sprites.get(c + Vector2i(dx, dy), null)
					if ts != null and is_instance_valid(ts) and ts.is_visible_in_tree():
						near.append("tile%s tex=%s mat=%s mod=%s" % [str(c + Vector2i(dx, dy)), str(ts.texture != null), str(ts.material), str(ts.modulate)])
			var os = view.object_sprites.get(int(o["id"]), null)
			if os != null and is_instance_valid(os) and os.is_visible_in_tree():
				near.append("object tex=%s mat=%s mod=%s" % [str(os.texture != null), str(os.material), str(os.self_modulate)])
			print("[CAPTURE] doors level=%d opened id=%d cell=%s open=%s visible2d=%s" % [level, int(o["id"]), str(c), str(opened), str(near)])
			_shot("door_l%d_%d" % [level, int(o["id"])])
	print("[CAPTURE] done")
	quit(0)

func _hud_open() -> void:
	if ctrl.get("hud") != null:
		ctrl.hud.panels.set_left(1)
		ctrl.hud.panels.set_right(1)

# A walkable cell 6 steps from the hero (8-neighbour BFS over the bridge grid: 1 floor and 3 doorway walk, 0 void and 2 solid do not).
func _walk_target() -> Vector2i:
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var p: Dictionary = bridge.get_player_continuous_pos()
	var start := Vector2i(int(round(float(p.get("pos_x", 0)))), int(round(float(p.get("pos_y", 0)))))
	var dist := {start: 0}
	var frontier: Array = [start]
	var best := start
	while not frontier.is_empty():
		var c: Vector2i = frontier.pop_front()
		var dc: int = dist[c]
		if dc >= 6:
			continue
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var n := c + Vector2i(dx, dy)
				if n.x < 0 or n.y < 0 or n.x >= 112 or n.y >= 112 or dist.has(n) or (solid[n.y * 112 + n.x] != 1 and solid[n.y * 112 + n.x] != 3):
					continue
				dist[n] = dc + 1
				frontier.append(n)
				if dc + 1 > int(dist[best]) or (dc + 1 == int(dist[best]) and (n - start).length() > (best - start).length()):
					best = n
	return best

func _capture_level(level: int) -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	var t0 := Time.get_ticks_usec()
	var build_s := await _warp(level)
	await _sample(3.0)
	var mism: int = view.remake_dungeon_layer.mismatches if _layer_live() else -1
	print("[CAPTURE] level=%d build_s=%.2f mismatches=%d gpu_ms_median=%.2f gpu_ms_p99=%.2f frame_ms_p99=%.2f draw_calls=%d total_s=%.1f" % [
		level, build_s, mism, _median(gpu_ms), _p99(gpu_ms), _p99(frame_ms),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), float(Time.get_ticks_usec() - t0) / 1.0e6])
	var zoom: Vector2 = view.camera.zoom
	_shot("l%d_remake" % level)
	if OS.get_environment("CAPTURE_DUMP") != "" and _layer_live():
		_dump_cells()
	view.camera.zoom = Vector2(0.5, 0.5)
	await _wait(0.6)
	_shot("l%d_remake_wide" % level)
	view.camera.zoom = zoom
	# the same frame in the Legacy look
	view.set_art_style(view.ArtStyle.LEGACY)
	await _wait(2.5)
	_shot("l%d_enhanced" % level)
	view.camera.zoom = Vector2(0.5, 0.5)
	await _wait(0.6)
	_shot("l%d_enhanced_wide" % level)
	view.camera.zoom = zoom
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	var rebuild_s := await _warp_wait_layer()
	print("[CAPTURE] level=%d relayer_s=%.2f" % [level, rebuild_s])
	var tgt := _walk_target()
	bridge.walk_to_tile(tgt.x, tgt.y)
	await _wait(0.8)
	_shot("l%d_walking" % level)
	await _wait(3.0)
	_shot("l%d_arrived" % level)

func _warp_wait_layer() -> float:
	var t := 0.0
	while not _layer_live() and view._remake_dungeon_failed_level < 0 and t < 40.0:
		await _wait(0.1)
		t += 0.1
	var layer = view.remake_dungeon_layer
	while layer != null and is_instance_valid(layer) and layer.building and t < 60.0:
		await _wait(0.1)
		t += 0.1
	await _wait(1.0)
	return t

# CAPTURE_DIAG=1: dump the real level-1 inputs and score the builder's walkability check under a few shifts.
# CAPTURE_DIAG=<level> (e.g. 3): the same mismatch dump for that level, plus one [DIAG3] line per mismatch cell with
# the engine's data and what the builder renders there (plan item 16). The level-1 extras (shift scoring, R-9
# stairs/doors, the JSON dumps) stay level-1 only.
func _diagnose() -> void:
	var diag_level := 1
	var env_lvl := OS.get_environment("CAPTURE_DIAG").to_int()
	if env_lvl > 1:
		diag_level = env_lvl
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _warp(diag_level)
	await _wait(3.0)
	var Reader = load("res://scripts/remake/dungeon/cathedral_reader.gd")
	var Builder = load("res://scripts/remake/dungeon/cathedral_level_builder.gd")
	var grid: PackedInt32Array = bridge.get_dungeon_grid()
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var mega: PackedInt32Array = Reader.decode_megatiles(grid, view.remake_til)
	var cells: Array = Reader.cell_structure(mega)
	# The view's mapping (_sync_remake_dungeon_layer): void and solid are blocked, floor and doorway walk. This used
	# to block solid==2 only, which made the dump disagree with the live layer's mismatch count.
	var blocked := PackedByteArray()
	blocked.resize(solid.size())
	for k in solid.size():
		blocked[k] = 1 if (solid[k] == 2 or solid[k] == 0) else 0
	var mism: Array = Builder.verify_walkability(cells, blocked)
	var a := 0   # structure blocks, engine walkable
	var b := 0   # structure open, engine solid
	var nz := 0
	for m in mism:
		var c: Dictionary = cells[m.y * 112 + m.x]
		if Builder.blocks(c):
			a += 1
		else:
			b += 1
	for id in mega:
		if id != 0:
			nz += 1
	var vals := {}
	for v in solid:
		vals[v] = int(vals.get(v, 0)) + 1
	print("[DIAG] til_rows=%d megatiles_nonzero=%d mismatches=%d blocks_but_walkable=%d open_but_solid=%d solid_values=%s" % [view.remake_til.size() / 4, nz, mism.size(), a, b, str(vals)])
	var kinds := {}
	for m in mism:
		var c: Dictionary = cells[m.y * 112 + m.x]
		var key := "%s|nw=%s|ne=%s|col=%s|eng=%d" % [str(c.get("floor", "")), str(c.get("nw", "")), str(c.get("ne", "")), str(c.get("column", false)), solid[m.y * 112 + m.x]]
		kinds[key] = int(kinds.get(key, 0)) + 1
	print("[DIAG] kinds=%s" % [kinds])
	if diag_level > 1:
		# Plan item 16: every mismatch cell with the engine's data and the builder's rebuild decision. build()
		# rebuilds a mismatch cell from solidity alone (solid -> wall block, walkable -> floor), and `objects`
		# says what the 2D game had on the cell (engine object types, BY_TYPE kind).
		var Objects = load("res://scripts/remake/dungeon/cathedral_objects.gd")
		var objs: Array = bridge.get_active_objects()
		for m in mism:
			var c: Dictionary = cells[m.y * 112 + m.x]
			var idx: int = int(m.y) * 112 + int(m.x)
			var renders := "wall" if blocked[idx] != 0 else "floor"
			var here := []
			for o in objs:
				if int(o.get("tile_x", -1)) == m.x and int(o.get("tile_y", -1)) == m.y:
					var otype := int(o.get("type", -1))
					here.append("%d(%s)" % [otype, str(Objects.BY_TYPE.get(otype, {}).get("kind", "?"))])
			print("[DIAG3] level=%d cell=(%d,%d) floor=%s nw=%s ne=%s col=%s eng=%d renders=%s objects=%s" % [
				diag_level, m.x, m.y, str(c.get("floor", "")), str(c.get("nw", "")), str(c.get("ne", "")),
				str(c.get("column", false)), int(solid[idx]), renders, str(here)])
		return
	for sh: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var bad := 0
		for y in range(20, 92):
			for x in range(20, 92):
				var c: Dictionary = cells[y * 112 + x]
				var sx: int = x + sh.x
				var sy: int = y + sh.y
				var sol: bool = blocked[sy * 112 + sx] != 0
				if Builder.blocks(c) != sol and not Builder._neutral(c):
					bad += 1
		print("[DIAG] shift=%s disagreements=%d" % [str(sh), bad])

	# R-9 structural diffs: the stair megatiles (57-62 down, 63-68 up - the STAIRSDOWN/STAIRSUP/L5STAIRSUP
	# minisets' replace grids) and the engine's door OBJECTS against what the table + builder give.
	# Blocks are even-aligned at ORIGIN=16: cell (x, y) is in mega block j=(y-16)/2, i=(x-16)/2,
	# quadrant q=(x-16)%2 + 2*((y-16)%2).
	#
	# Ground truths (verified 2026-12-07, see the plan's ledger):
	#  - engine solidity: 0 void, 1 floor, 2 solid, 3 doorway/arch (native_25d_view.gd:1860). The layer's
	#    blocked mapping is solid==2 or solid==0; the build below uses it so the leaves are the live layer's.
	#  - doors: the engine's door objects, NOT dPiece - the piece grid is rewritten after generation (the
	#    43/45/50/55/213 door pieces are gone from the live grid; door cells carry 392/394 with solid==3,
	#    which arch cells also have). get_active_objects + BY_TYPE kind "door" is what the Remake layer's
	#    _door_objs and the Task 4 suppression key on: type 1 (OBJ_L1LDOOR, pieces 43/50/213) = L door = nw
	#    edge, type 2 (OBJ_L1RDOOR, pieces 45/55) = R door = ne edge (AddL1Objs, objects.cpp:3855).
	#  - stairs: each stair id occurs once per level (occ=4 cells, one per quadrant), so a quadrant is open
	#    when its raw count is > 0; the counts go to the JSON for the record.
	const DIAG_ORIGIN := 16
	const DIAG_MEGA := 40
	var Objects = load("res://scripts/remake/dungeon/cathedral_objects.gd")
	var blocked2 := PackedByteArray()
	blocked2.resize(solid.size())
	for k in solid.size():
		blocked2[k] = 1 if (solid[k] == 2 or solid[k] == 0) else 0
	var bres: Dictionary = Builder.build(cells, blocked2, 12345)
	var leaves: Dictionary = bres["door_leaves"]

	# a. stairs: per megatile id, the engine's open quadrants vs the table's
	var stair_ids := {}
	for y in range(DIAG_ORIGIN, DIAG_ORIGIN + 2 * DIAG_MEGA):
		for x in range(DIAG_ORIGIN, DIAG_ORIGIN + 2 * DIAG_MEGA):
			var id: int = mega[((y - DIAG_ORIGIN) / 2) * DIAG_MEGA + (x - DIAG_ORIGIN) / 2]
			if id < 57 or id > 68:
				continue
			if not stair_ids.has(id):
				stair_ids[id] = {"occ": 0, "eng": [0, 0, 0, 0], "tab": [0, 0, 0, 0]}
			var q: int = (x - DIAG_ORIGIN) % 2 + 2 * ((y - DIAG_ORIGIN) % 2)
			var e: Dictionary = stair_ids[id]
			e["occ"] += 1
			if solid[y * 112 + x] == 1 or solid[y * 112 + x] == 3:
				e["eng"][q] += 1
			if not Builder.blocks(cells[y * 112 + x]):
				e["tab"][q] += 1
	var stair_json := {}
	for id in stair_ids.keys():
		var e: Dictionary = stair_ids[id]
		var eng_open := []
		var tab_open := []
		for q in 4:
			eng_open.append(1 if int(e["eng"][q]) > 0 else 0)
			tab_open.append(1 if int(e["tab"][q]) > 0 else 0)
		stair_json[str(id)] = {"occ": int(e["occ"]), "eng_counts": e["eng"], "tab_counts": e["tab"],
			"eng_open_q": eng_open, "table_open_q": tab_open}
		print("[DIAG2] stair id=%d occ=%d eng_open_q=%s table_open_q=%s eng_counts=%s%s" % [id, e["occ"], eng_open, tab_open, e["eng"],
			" MISMATCH" if eng_open != tab_open else ""])

	# b. doors: engine door objects vs the builder's leaves
	var door_objs: Array = bridge.get_active_objects()
	var door_cells: Array = []
	var door_rows := {}
	var per_row_missing := {}
	var missing := 0
	for obj in door_objs:
		var entry: Dictionary = Objects.BY_TYPE.get(int(obj.get("type", -1)), {})
		if str(entry.get("kind", "")) != "door":
			continue
		var otype: int = int(obj.get("type", -1))
		var cell := Vector2i(int(obj.get("tile_x", -1)), int(obj.get("tile_y", -1)))
		var edge := "nw" if otype == 1 else "ne"   # type 1 = L door (pieces 43/50/213), type 2 = R door (45/55)
		var x: int = cell.x
		var y: int = cell.y
		var in_block: bool = x >= DIAG_ORIGIN and x < DIAG_ORIGIN + 2 * DIAG_MEGA \
			and y >= DIAG_ORIGIN and y < DIAG_ORIGIN + 2 * DIAG_MEGA
		var mid: int = mega[((y - DIAG_ORIGIN) / 2) * DIAG_MEGA + (x - DIAG_ORIGIN) / 2] if in_block else 0
		var has_leaf: bool = leaves.has(cell)
		door_cells.append({"x": x, "y": y, "mega": mid, "type": otype, "edge": edge, "leaf": has_leaf})
		if not door_rows.has(mid):
			door_rows[mid] = {"n": 0, "edges": {}}
		door_rows[mid]["n"] += 1
		door_rows[mid]["edges"][edge] = int(door_rows[mid]["edges"].get(edge, 0)) + 1
		if not has_leaf:
			missing += 1
			if not per_row_missing.has(mid):
				per_row_missing[mid] = []
			(per_row_missing[mid] as Array).append([x, y])
	var extra := 0
	var obj_cells := {}
	for dc in door_cells:
		obj_cells[Vector2i(dc["x"], dc["y"])] = true
	for cell in leaves.keys():
		if not obj_cells.has(cell):
			extra += 1
	print("[DIAG2] doors: engine=%d leaves=%d missing=%d extra=%d" % [door_cells.size(), leaves.size(), missing, extra])
	var rows_missing_json := {}
	for id in per_row_missing.keys():
		rows_missing_json[str(id)] = per_row_missing[id]
		print("[DIAG2] door rows missing: mega=%s cells=%s" % [id, per_row_missing[id]])
	print("[DIAG2] stats=%s" % [bres["stats"]])
	(bres["root"] as Node).free()

	var f := FileAccess.open(out_dir + "/diag_l1.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"grid": Array(grid), "solid": Array(solid), "mega": Array(mega), "til": Array(view.remake_til)}))
	f.close()
	var rows_json := {}
	for id in door_rows.keys():
		rows_json[str(id)] = door_rows[id]
	var leaf_list: Array = []
	for cell in leaves.keys():
		leaf_list.append([cell.x, cell.y])
	var f2 := FileAccess.open(out_dir + "/diag_structures.json", FileAccess.WRITE)
	f2.store_string(JSON.stringify({"stair_ids": stair_json, "door_cells": door_cells, "door_rows": rows_json,
		"door_rows_missing": rows_missing_json, "leaf_cells": leaf_list, "stats": bres["stats"]}))
	f2.close()
	quit(0)

# CAPTURE_MODE=objects (Task 13): level 1 in Remake, the nearest closed chest and door shot closed and opened with
# interact_with_object, plus a wide shot at a torch. Output: CAPTURE_OUT.
func _near_cell(c: Vector2i) -> Vector2i:
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var best := c
	var bd := 1e9
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var n := c + Vector2i(dx, dy)
			if n == c or n.x < 0 or n.y < 0 or n.x >= 112 or n.y >= 112:
				continue
			if solid[n.y * 112 + n.x] != 1 and solid[n.y * 112 + n.x] != 3:
				continue
			var p: Dictionary = bridge.get_player_continuous_pos()
			var d := Vector2(float(p.get("pos_x", 0)), float(p.get("pos_y", 0))).distance_to(Vector2(n))
			if d < bd:
				bd = d
				best = n
	return best

func _nearest_object(types: Array, need_closed: bool) -> Dictionary:
	var p: Dictionary = bridge.get_player_continuous_pos()
	var hp := Vector2(float(p.get("pos_x", 0)), float(p.get("pos_y", 0)))
	var best := {}
	var bd := 1e9
	for o: Dictionary in bridge.get_active_objects():
		if not (int(o.get("type", -1)) in types) or (need_closed and bool(o.get("is_open", false))):
			continue
		var d := hp.distance_to(Vector2(float(o.get("tile_x", 0)), float(o.get("tile_y", 0))))
		if d < bd:
			bd = d
			best = o
	return best

func _go_next_to(o: Dictionary) -> void:
	var c := _near_cell(Vector2i(int(o.get("tile_x", 0)), int(o.get("tile_y", 0))))
	bridge.walk_to_tile(c.x, c.y)
	var t := 0.0
	while t < 20.0:
		await _wait(0.5)
		t += 0.5
		var p: Dictionary = bridge.get_player_continuous_pos()
		if Vector2(float(p.get("pos_x", 0)), float(p.get("pos_y", 0))).distance_to(Vector2(c)) < 0.6:
			break
	await _wait(0.8)

func _object_state(id: int) -> String:
	for o: Dictionary in bridge.get_active_objects():
		if int(o.get("id", -1)) == id:
			return "is_open=%s anim_frame=%s" % [str(o.get("is_open")), str(o.get("anim_frame"))]
	return "gone"

func _capture_objects() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _warp(1)
	await _wait(3.0)
	print("[CAPTURE] objects listed=%d drawn=%d layer=%s" % [bridge.get_active_objects().size(),
		view.remake_dungeon_layer.drawn_object_ids().size() if _layer_live() else -1, str(_layer_live())])
	_shot("obj_start")
	for spec: Array in [["chest", [5, 6, 7, 68, 69, 70]], ["door", [1, 2]]]:
		var o := _nearest_object(spec[1], true)
		if o.is_empty():
			print("[CAPTURE] no closed %s listed" % spec[0])
			continue
		var id := int(o.get("id", -1))
		print("[CAPTURE] %s id=%d type=%s cell=(%s,%s) %s" % [spec[0], id, str(o.get("type")), str(o.get("tile_x")), str(o.get("tile_y")), _object_state(id)])
		await _go_next_to(o)
		_shot("obj_%s_closed" % spec[0])
		bridge.interact_with_object(id)
		await _wait(0.2)
		_shot("obj_%s_opening" % spec[0])
		await _wait(2.5)
		_shot("obj_%s_open" % spec[0])
		print("[CAPTURE] %s interact -> %s hero_hp=%d" % [spec[0], _object_state(id), bridge.get_player_hp()])
	var tor := _nearest_object([0, 3], false)
	if not tor.is_empty():
		await _go_next_to(tor)
	var zoom: Vector2 = view.camera.zoom
	view.camera.zoom = Vector2(0.6, 0.6)
	await _wait(1.0)
	_shot("obj_torch_wide")
	view.camera.zoom = zoom
	print("[CAPTURE] objects drawn=%d torches=%d" % [view.remake_dungeon_layer.drawn_object_ids().size() if _layer_live() else -1,
		view.remake_dungeon_layer.torch_lights().size() if _layer_live() else -1])
	print("[CAPTURE] done")
	quit(0)

# ---- CAPTURE_MODE=gold (plan items 74-75): a gold pile on the floor in Remake (3D coins) and its label, close up
# (zoom 2.0, where the old label was stretched most) and at zoom 1.0, plus the Legacy look at zoom 2.0 to check the label
# there. CAPTURE_LEVELS picks the levels to try (default 13, the owner's Hell). With no gold lying on a level, the
# nearest closed chests are opened until some drops. Prints the labels' font size, scale and screen-pixel offset.
func _gold_items() -> Array:
	var out: Array = []
	for it: Dictionary in bridge.get_active_items():
		if int(it.get("curs_id", -1)) in [4, 5, 6]:
			out.append(it)
	return out

func _label_report(tag: String) -> void:
	for id in view.item_nodes:
		var n: Node2D = view.item_nodes[id]
		var lbl := n.get_node_or_null("Label") as Label
		if lbl == null or not n.visible or not lbl.visible or not str(lbl.text).to_lower().contains("gold"):
			continue
		var sp: Vector2 = lbl.get_global_transform_with_canvas().origin
		var spr := n.get_node_or_null("Sprite") as Sprite2D
		print("[CAPTURE] label shot=%s text='%s' font=%d scale=%.3f zoom=%.2f screen=(%.2f,%.2f) sprite2d=%s" % [tag, lbl.text,
			lbl.get_theme_font_size("font_size"), lbl.scale.x, view.camera.zoom.x, sp.x, sp.y, str(spr != null and spr.visible)])

# The hero's own gold, through the HUD's calls (the engine does the split and the drop, Rule #8): click the backpack
# gold, set the split dialog to `amount`, confirm, drop the held pile at the hero's feet.
func _drop_hero_gold(amount: int) -> void:
	var cell := -1
	for it: Dictionary in bridge.get_player_backpack():
		if int(it.get("curs", -1)) in [4, 5, 6] or str(it.get("name", "")).to_lower().contains("gold"):
			cell = int(it.get("cell_y", 0)) * 10 + int(it.get("cell_x", 0))
			break
	print("[CAPTURE] hero gold=%d backpack_cell=%d" % [int(bridge.get_player_gold()), cell])
	if cell < 0:
		return
	bridge.click_inventory_slot(1, cell, false, false)
	await _wait(0.8)
	var info: Dictionary = bridge.get_gold_dialog_info()
	print("[CAPTURE] gold dialog %s" % str(info))
	bridge.gold_dialog_set_value(amount)
	await _wait(0.3)
	bridge.gold_dialog_confirm()
	await _wait(0.8)
	print("[CAPTURE] held=%s" % str(bridge.has_held_item()))
	if bridge.has_held_item():
		bridge.drop_held_item()
	await _wait(2.0)

func _capture_gold() -> void:
	var floor_items := OS.get_environment("CAPTURE_MODE") == "floor_items"
	view.set_art_style(view.ArtStyle.LEGACY if floor_items else view.ArtStyle.DEFINITIVE)
	await _dbg(4, 0)   # god mode: unattended
	var lv: Array = [1] if floor_items else [13]
	if OS.get_environment("CAPTURE_LEVELS") != "":
		lv = LEVELS
	var gold: Array = []
	for level: int in lv:
		await _warp(level)
		await _wait(3.0)
		gold = _gold_items()
		if gold.is_empty():
			await _drop_hero_gold(147)
			gold = _gold_items()
		var tries := 0
		var tried := {}
		while gold.is_empty() and tries < 6:
			var o := {}
			var bd := 1e9
			for ob: Dictionary in bridge.get_active_objects():
				if not (int(ob.get("type", -1)) in [5, 6, 7, 68, 69, 70]) or bool(ob.get("is_open", false)) or tried.has(int(ob.get("id", -1))):
					continue
				var d := _hero_cell().distance_to(Vector2(float(ob.get("tile_x", 0)), float(ob.get("tile_y", 0))))
				if d < bd:
					bd = d
					o = ob
			if o.is_empty():
				break
			var oid := int(o.get("id", -1))
			tried[oid] = true
			var dist := await _hop_to(Vector2i(int(o.get("tile_x", 0)), int(o.get("tile_y", 0))), 1.6, 12)
			bridge.interact_with_object(oid)
			await _wait(3.0)
			gold = _gold_items()
			print("[CAPTURE] chest id=%d dist=%.1f -> %s gold=%d" % [oid, dist, _object_state(oid), gold.size()])
			tries += 1
		print("[CAPTURE] gold level=%d piles=%d chests_tried=%d" % [level, gold.size(), tries])
		if not gold.is_empty():
			break
	if gold.is_empty():
		print("[CAPTURE] FAIL: no gold on the floor")
		quit(1)
		return
	var g: Dictionary = gold[0]
	var cell := Vector2i(int(g.get("tile_x", 0)), int(g.get("tile_y", 0)))
	print("[CAPTURE] gold id=%d curs=%d cell=%s name='%s' drawn3d=%s" % [int(g.get("id", -1)), int(g.get("curs_id", -1)), str(cell),
		str(g.get("name", "")), str(view.remake_dungeon_layer.drawn_item_ids()) if _layer_live() else "-"])
	if floor_items:
		await _capture_floor_items(cell)
		return
	await _look_at_cell(cell)
	var zoom: Vector2 = view.camera.zoom
	view.camera.zoom = Vector2(2.0, 2.0)
	await _wait(1.5)
	_label_report("gold_remake_z2")
	_shot("gold_remake_z2")
	await _lit_shot("gold_remake_z2")   # the pile's own look, without the light map's darkness
	view.camera.zoom = Vector2(1.0, 1.0)
	await _wait(1.5)
	_label_report("gold_remake_z1")
	_shot("gold_remake_z1")
	view.set_art_style(view.ArtStyle.LEGACY)
	view.camera.zoom = Vector2(2.0, 2.0)
	await _wait(2.5)
	_label_report("gold_enhanced_z2")
	_shot("gold_enhanced_z2")
	view.camera.zoom = zoom
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _wait(1.0)
	print("[CAPTURE] done")
	quit(0)

# ---- CAPTURE_MODE=floor_items (plan item 78): the same floor gold, camera on the hero, in Legacy. Prints each floor item's cell and the screen point of its node (the cell's south
# vertex), the sprite's top-left and the label's, so the 2.5D anchor can be checked against the Legacy shot.
func _item_report(tag: String) -> void:
	for id in view.item_nodes:
		var n: Node2D = view.item_nodes[id]
		if not n.visible:
			continue
		var spr := n.get_node_or_null("Sprite") as Sprite2D
		var lbl := n.get_node_or_null("Label") as Label
		var sp := n.get_global_transform_with_canvas().origin
		var tl := spr.get_global_transform_with_canvas() * spr.offset if spr else Vector2.ZERO
		var lp := lbl.get_global_transform_with_canvas().origin if lbl else Vector2.ZERO
		print("[CAPTURE] item shot=%s id=%d vertex=(%.1f,%.1f) sprite_tl=(%.1f,%.1f) tex=%s scale=%.2f label_tl=(%.1f,%.1f) text='%s'" % [tag,
			int(id), sp.x, sp.y, tl.x, tl.y, str(spr.texture.get_size()) if spr and spr.texture else "-", spr.scale.x if spr else 0.0,
			lp.x, lp.y, lbl.text if lbl else ""])

func _capture_floor_items(cell: Vector2i) -> void:
	view.camera_look_offset = Vector2.ZERO
	var zoom: Vector2 = view.camera.zoom
	print("[CAPTURE] floor_items cell=%s zoom=%.2f" % [str(cell), zoom.x])
	view.set_art_style(view.ArtStyle.LEGACY)
	await _wait(3.0)
	_item_report("items_legacy")
	_shot("items_legacy")
	print("[CAPTURE] done")
	quit(0)

# ---- CAPTURE_MODE=setpieces (Tasks 14-15): the Butcher's room (level 2), the Skeleton King's tomb (level 3), and the
# deferred Task 13 check (nearest closed chest and door on level 1, interact_with_object). One launch.

func _hero_cell() -> Vector2:
	var p: Dictionary = bridge.get_player_continuous_pos()
	return Vector2(float(p.get("pos_x", 0)), float(p.get("pos_y", 0)))

# The walkable cell (engine solidity 1 or 3) nearest to c.
func _nearest_walkable(c: Vector2) -> Vector2i:
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var best := Vector2i(int(c.x), int(c.y))
	var bd := 1e9
	for y in range(maxi(0, int(c.y) - 6), mini(112, int(c.y) + 7)):
		for x in range(maxi(0, int(c.x) - 6), mini(112, int(c.x) + 7)):
			if solid[y * 112 + x] != 1 and solid[y * 112 + x] != 3:
				continue
			var d := Vector2(x, y).distance_to(c)
			if d < bd:
				bd = d
				best = Vector2i(x, y)
	return best

# The next hop towards `goal`: BFS over the engine's walkable cells (8 neighbours) from the hero, the reachable cell
# nearest the goal, then the cell `steps` along the path to it. A cell the hero cannot reach is never asked for.
func _next_hop(goal: Vector2i, steps: int) -> Vector2i:
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var p := _hero_cell()
	var start := Vector2i(int(round(p.x)), int(round(p.y)))
	var parent := {start: start}
	var frontier: Array = [start]
	var best := start
	while not frontier.is_empty():
		var c: Vector2i = frontier.pop_front()
		if Vector2(c).distance_to(Vector2(goal)) < Vector2(best).distance_to(Vector2(goal)):
			best = c
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var n := c + Vector2i(dx, dy)
				if n.x < 0 or n.y < 0 or n.x >= 112 or n.y >= 112 or parent.has(n):
					continue
				var v := solid[n.y * 112 + n.x]
				if v != 1 and v != 3:
					continue
				parent[n] = c
				frontier.append(n)
	var path: Array[Vector2i] = [best]
	while path[0] != start:
		path.push_front(parent[path[0]])
	return path[mini(steps, path.size() - 1)]

# Walk towards `goal` in hops of at most 8 steps (walk_to_tile moves the hero about that far per call). Stops within
# `near` cells, after max_hops, or when two hops in a row make no progress. Returns the final distance.
func _hop_to(goal: Vector2i, near: float, max_hops: int) -> float:
	var stuck := 0
	for h in max_hops:
		var pos := _hero_cell()
		if pos.distance_to(Vector2(goal)) <= near:
			return pos.distance_to(Vector2(goal))
		var t := _next_hop(goal, 8)
		bridge.walk_to_tile(t.x, t.y)
		await _wait(1.8)
		if _hero_cell().distance_to(pos) < 0.5:
			stuck += 1
			if stuck >= 2:
				break
		else:
			stuck = 0
	await _wait(0.5)
	return _hero_cell().distance_to(Vector2(goal))

func _remake_vs_enhanced(tag: String) -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _wait(1.5)
	_shot(tag + "_remake")
	var zoom: Vector2 = view.camera.zoom
	view.camera.zoom = Vector2(0.5, 0.5)
	await _wait(0.8)
	_shot(tag + "_remake_wide")
	view.camera.zoom = zoom
	view.set_art_style(view.ArtStyle.LEGACY)
	await _wait(2.5)
	_shot(tag + "_enhanced")
	view.camera.zoom = Vector2(0.5, 0.5)
	await _wait(0.8)
	_shot(tag + "_enhanced_wide")
	view.camera.zoom = zoom
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _wait(1.5)

func _set_piece_level(level: int, kind: String) -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	var build_s := await _warp(level)
	await _wait(3.0)
	var catacombs := level >= 5   # every band past the Cathedral is built from piece data
	var sps: Array = []
	if _layer_live():
		sps = view._remake_piece_set_pieces(view._remake_dungeon_theme(), level, bridge.get_dungeon_grid()) if catacombs else view._remake_locate_set_pieces(level)
	var sp_root: Node = view.remake_dungeon_layer.set_piece_root if _layer_live() else null
	print("[CAPTURE] level=%d build_s=%.2f layer=%s set_pieces=%s dressed=%s" % [level, build_s, str(_layer_live()), str(sps), str(sp_root.get_children().map(func(n: Node) -> String: return n.name) if sp_root != null else "none")])
	_shot("sp_l%d_arrival" % level)
	if _layer_live() and not catacombs:
		var dun: Dictionary = view.RemakeCathedralReader.parse_dun(bridge.get_asset_bytes(RemakeCathedralSetPiecesRef.BUTCHER["path"] if kind == "butcher" else RemakeCathedralSetPiecesRef.TOMB["path"]))
		var bm: Dictionary = RemakeCathedralSetPiecesRef.best_match(view.remake_megatiles, dun)
		var diffs: Array = []
		if bm["origin"].x >= 0:
			var dsz: Vector2i = dun["size"]
			for j in dsz.y:
				for i in dsz.x:
					var want: int = dun["tiles"][j * dsz.x + i]
					var have: int = view.remake_megatiles[(bm["origin"].y + j) * 40 + bm["origin"].x + i]
					if want != 0 and want != have:
						diffs.append("(%d,%d) dun %d level %d" % [i, j, want, have])
		print("[CAPTURE] level=%d %s tile differences: %s" % [level, kind, str(diffs)])
	var goal := Vector2i(-1, -1)
	for sp: Dictionary in sps:
		if str(sp["kind"]) == kind:
			var o: Vector2i = RemakeCathedralSetPiecesRef.cell_origin(sp["origin"])
			var sz: Vector2i = sp["size"]
			goal = o + sz   # the middle of the rectangle (cells = 2 x megatiles)
	if goal.x < 0:
		print("[CAPTURE] level=%d: %s not located (generated without it, or tiles differ): shooting the arrival view only" % [level, kind])
		await _remake_vs_enhanced("sp_l%d_nomatch" % level)
		return
	var g := _nearest_walkable(Vector2(goal))
	print("[CAPTURE] level=%d %s middle cell=%s walk goal=%s hero=%s" % [level, kind, str(goal), str(g), str(_hero_cell())])
	# walk_to_tile does not move the hero in this harness (Task 10 and 13 reports; one hop attempt here did nothing either), so
	# the camera looks at the room instead: free look offset from the hero's iso position to the room's middle
	var hp := _hero_cell()
	var look := Vector2((float(goal.x) - float(goal.y)) * 32.0, (float(goal.x) + float(goal.y)) * 16.0) - Vector2((hp.x - hp.y) * 32.0, (hp.x + hp.y) * 16.0)
	view.camera_look_offset = look
	await _wait(2.5)
	print("[CAPTURE] level=%d free look at %s middle cell %s (offset %s)" % [level, kind, str(goal), str(look)])
	await _remake_vs_enhanced("sp_l%d_%s" % [level, kind])
	if catacombs:
		# the room is usually past the light radius: one extra shot with the engine light map off (capture only)
		RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 0.0)
		await _wait(1.0)
		_shot("sp_l%d_%s_lit" % [level, kind])
		RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 1.0)

var _missing: Array = []

func _interact_check(names: Array, tag: String) -> void:
	_missing.clear()
	var specs := {"chest": [5, 6, 7, 68, 69, 70], "door": [1, 2]}
	for nm in names:
		var o := _nearest_object(specs[nm], true)
		if o.is_empty():
			print("[CAPTURE] %s: no closed %s listed" % [tag, nm])
			_missing.append(nm)
			continue
		var id := int(o.get("id", -1))
		print("[CAPTURE] %s: %s id=%d type=%s cell=(%s,%s) %s hero=%s" % [tag, nm, id, str(o.get("type")), str(o.get("tile_x")), str(o.get("tile_y")), _object_state(id), str(_hero_cell())])
		var c := _near_cell(Vector2i(int(o.get("tile_x", 0)), int(o.get("tile_y", 0))))
		var left := await _hop_to(c, 1.0, 14)
		print("[CAPTURE] %s: %s hero %.1f cells from the spot next to it, at %s" % [tag, nm, left, str(_hero_cell())])
		_shot("obj_%s_%s_closed" % [tag, nm])
		bridge.interact_with_object(id)
		await _wait(0.2)
		_shot("obj_%s_%s_opening" % [tag, nm])
		await _wait(2.5)
		_shot("obj_%s_%s_open" % [tag, nm])
		print("[CAPTURE] %s: %s interact -> %s drawn=%d" % [tag, nm, _object_state(id), view.remake_dungeon_layer.drawn_object_ids().size() if _layer_live() else -1])

func _capture_setpieces() -> void:
	var qi: Array = bridge.get_quests_info()
	for q in qi:
		var qd: Dictionary = q
		var nm := str(qd.get("name", qd.get("quest_name", ""))).to_lower()
		if "butcher" in nm or "skeleton" in nm or "king" in nm or "blind" in nm or "valor" in nm or "bone" in nm:
			print("[CAPTURE] quest %s" % str(qd))
	print("[CAPTURE] quests listed=%d" % qi.size())
	if OS.get_environment("CAPTURE_LEVELS") != "":
		# the Catacombs quest rooms (spec 2026-12-13): Valor on 5, the Chamber of Bone stairs on 6, Halls of the Blind on 7
		var kinds := {5: "valor", 6: "bone_stairs", 7: "blind", 10: "anvil", 15: "lazarus_room", 16: "diablo_room"}
		for level in LEVELS:
			if kinds.has(level):
				await _set_piece_level(level, kinds[level])
	else:
		await _set_piece_level(2, "butcher")
		await _set_piece_level(3, "tomb")
	view.camera_look_offset = Vector2.ZERO
	print("[CAPTURE] done")
	quit(0)

func _run() -> void:
	view = ctrl.native_25d_instance
	RenderingServer.viewport_set_measure_render_time(ctrl.game_view.get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(5.0)
	if OS.get_environment("CAPTURE_MODE") == "clone_heroes":
		await _clone_heroes()
		return
	if OS.get_environment("CAPTURE_MODE") == "clone_verify":
		await _clone_verify()
		return
	if OS.get_environment("CAPTURE_MODE") == "newload":
		await _capture_newload()
		return
	if OS.get_environment("CAPTURE_MODE") == "sound":
		await _capture_sound()
		return
	if OS.get_environment("CAPTURE_MODE") == "locksoak":
		await _capture_lock_soak()
		return
	if bridge.get_current_level() != 0:
		print("[CAPTURE] FAIL: save %d is not in Town (level %d)" % [save_idx, bridge.get_current_level()])
		quit(1)
		return
	if OS.get_environment("CAPTURE_MODE") == "setpieces":
		await _capture_setpieces()
		return
	if OS.get_environment("CAPTURE_MODE") == "objects":
		await _capture_objects()
		return
	if OS.get_environment("CAPTURE_MODE") in ["gold", "floor_items"]:
		await _capture_gold()
		return
	if OS.get_environment("CAPTURE_MODE") == "doors":
		await _capture_doors()
		return
	if OS.get_environment("CAPTURE_MODE") == "hellfade":
		await _capture_hellfade()
		return
	if OS.get_environment("CAPTURE_MODE") == "helltusks":
		await _capture_helltusks()
		return
	if OS.get_environment("CAPTURE_MODE") == "lair":
		await _capture_lair()
		return
	if OS.get_environment("CAPTURE_MODE") == "niches":
		await _capture_niches()
		return
	if OS.get_environment("CAPTURE_MODE") == "questmaps":
		await _capture_questmaps()
		return
	if OS.get_environment("CAPTURE_MODE") == "palettes":   # only visits the levels: the view prints each one's colours
		view.set_art_style(view.ArtStyle.DEFINITIVE)
		for level in LEVELS:
			await _warp(level)
			await _wait_layer_built(level)
		print("[CAPTURE] done")
		quit(0)
		return
	if OS.get_environment("CAPTURE_MODE") == "stairs":
		await _capture_stairs()
		return
	if OS.get_environment("CAPTURE_MODE") in ["catacombs_monsters", "band_monsters"]:
		await _capture_catacombs_monsters()
		return
	if OS.get_environment("CAPTURE_DIAG") != "":
		await _diagnose()
		return
	for level in LEVELS:
		await _capture_level(level)
	# Rule #6 soak with the HUD open: Town -> Cathedral -> Hell
	_hud_open()
	for level in [0, 1, 13, 0]:
		await _warp(level)
		_hud_open()
		await _wait(10.0)
		_shot("soak_level%d_%d" % [level, Time.get_ticks_msec() / 1000])
		print("[CAPTURE] soak level=%d reached=%d hp=%d dead=%s set_level=%d" % [level, bridge.get_current_level(), bridge.get_player_hp(), str(bridge.is_player_dead()),
			int(bridge.get_set_level_num()) if bridge.has_method("get_set_level_num") else -99])
	ctrl.hud.panels.close_all()
	# the real stairs: Town -> level 1 through the Cathedral entrance trigger
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	var down := Vector2i(-1, -1)
	for t in bridge.get_level_triggers():
		print("[CAPTURE] trigger %s" % [t])
		down = Vector2i(int(t.get("x", -1)), int(t.get("y", -1)))   # Town has one trigger: the Cathedral entrance
	if down.x < 0:
		print("[CAPTURE] no Town -> level 1 trigger found")
		quit(0)
		return
	var tries := 0
	while bridge.get_current_level() == 0 and tries < 60:
		var hp: Dictionary = bridge.get_player_continuous_pos()
		var hc := Vector2(float(hp.get("pos_x", 0)), float(hp.get("pos_y", 0)))
		var hop := hc + (Vector2(down) - hc).limit_length(8.0)
		bridge.walk_to_tile(int(round(hop.x)), int(round(hop.y)))
		await _wait(1.5)
		tries += 1
	await _wait(6.0)
	_shot("stairs_arrival")
	print("[CAPTURE] stairs: level=%d after %d hops layer=%s" % [bridge.get_current_level(), tries, str(_layer_live())])
	print("[CAPTURE] done")
	quit(0)

func _process(_delta: float) -> bool:
	if started or ctrl == null or not is_instance_valid(ctrl):
		return false
	if ctrl.diablo_bridge == null or not ctrl.diablo_bridge.is_engine_ready():
		return false
	started = true
	if OS.get_environment("CAPTURE_MODE") in ["clone_list", "clone_verify"]:
		_clone_print_heroes()
		if OS.get_environment("CAPTURE_MODE") == "clone_list":
			print("[CAPTURE] done")
			quit(0)
			return false
	if not _launch():
		print("[CAPTURE] FAIL: game did not start")
		quit(1)
		return false
	_run()
	return false

# CAPTURE_DUMP=1: an ASCII map of the layer's cells round the hero (one char per cell) with the engine solidity and
# the piece's .sol byte, to read what each rule made of a cell. Legend: . floor, ~ lava, w water, # void,
# N/E/B nw/ne/both walls, A arch, D door, C column, c cap, S stairs; lower case where the engine says solid.
func _dump_cells() -> void:
	var cells: Array = view.remake_dungeon_layer._cells
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var grid: PackedInt32Array = bridge.get_dungeon_grid()
	var hc := _hero_cell()
	var cx := int(hc.x)
	var cy := int(hc.y)
	print("[DUMP] level=%d hero=(%d,%d) rows y=%d..%d x=%d..%d" % [bridge.get_current_level(), cx, cy, cy - 14, cy + 14, cx - 20, cx + 20])
	for y in range(maxi(cy - 14, 0), mini(cy + 15, 112)):
		var line := ""
		var pieces := ""
		for x in range(maxi(cx - 20, 0), mini(cx + 21, 112)):
			var c: Dictionary = cells[y * 112 + x]
			var f: StringName = c.get("floor", &"void")
			var nw: StringName = c.get("nw", &"")
			var ne: StringName = c.get("ne", &"")
			var ch := "."
			if f == &"lava":
				ch = "~"
			elif f == &"water":
				ch = "w"
			elif f == &"stairs_down" or f == &"stairs_up":
				ch = "S"
			elif bool(c.get("column", false)):
				ch = "C"
			elif nw == &"door" or ne == &"door":
				ch = "D"
			elif nw == &"arch" or ne == &"arch":
				ch = "A"
			elif nw != &"" and ne != &"":
				ch = "B"
			elif nw != &"":
				ch = "N"
			elif ne != &"":
				ch = "E"
			elif bool(c.get("cap", false)):
				ch = "c"
			elif f == &"void":
				ch = "#"
			var sv := solid[y * 112 + x] if solid.size() > y * 112 + x else 0
			if sv == 2 and ch != "#" and ch != "~":
				ch = ch.to_lower()
			line += ch
			pieces += "%d," % grid[y * 112 + x]
		print("[DUMP] y=%3d %s" % [y, line])
		if y == cy:
			print("[DUMP] pieces y=%d: %s" % [y, pieces])

# ---- CAPTURE_MODE=questmaps (2026-12-13): the three Caves quest maps, forced with the engine's debug commands
# (bridge dev_debug_command: 1 questmap, 2 givequest, 3 restart; _DEBUG core + D1DE_DEV_WARP=1 only):
#   Anvil of Fury (Q_ANVIL 10): givequest 10, restart 10, goto 10 -> the anvil.dun room, shot dressed
#   Black Mushroom (Q_MUSHROOM 1): givequest 1, restart 9, goto 9 -> the mushroom patch object, shot
#   Poisoned Water (SL_POISONWATER 4): questmap 4 -> the set level with its water
func _dbg(cmd: int, arg: int) -> void:
	var ok: bool = bridge.dev_debug_command(cmd, arg) if bridge.has_method("dev_debug_command") else false
	print("[CAPTURE] debug command %d %d -> %s" % [cmd, arg, str(ok)])
	await _wait(1.0)

func _look_at_cell(goal: Vector2i) -> void:
	var hp := _hero_cell()
	view.camera_look_offset = Vector2((float(goal.x) - float(goal.y)) * 32.0, (float(goal.x) + float(goal.y)) * 16.0) - Vector2((hp.x - hp.y) * 32.0, (hp.x + hp.y) * 16.0)
	await _wait(2.5)

func _lit_shot(tag: String) -> void:
	RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 0.0)
	await _wait(1.0)
	_shot(tag + "_lit")
	RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 1.0)

func _capture_questmaps() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _dbg(4, 0)   # god mode: the caves' monsters killed the hero before the shots (2026-12-13)
	# Anvil of Fury
	await _dbg(2, 10)
	await _dbg(3, 10)
	await _warp(10)
	await _wait(2.0)
	var sps: Array = view._remake_piece_set_pieces(view._remake_dungeon_theme(), 10, bridge.get_dungeon_grid()) if _layer_live() else []
	print("[CAPTURE] anvil set_pieces=%s" % str(sps))
	for sp: Dictionary in sps:
		if str(sp["kind"]) == "anvil":
			await _look_at_cell(RemakeCathedralSetPiecesRef.cell_origin(sp["origin"]) + Vector2i(sp["size"]))
			await _remake_vs_enhanced("qm_anvil")
			await _lit_shot("qm_anvil")
	view.camera_look_offset = Vector2.ZERO
	# Black Mushroom
	await _dbg(2, 1)
	await _dbg(3, 9)
	await _warp(9)
	await _wait(2.0)
	var mush := _nearest_object([94], false)
	print("[CAPTURE] mushroom patch %s" % str(mush))
	if not mush.is_empty():
		await _look_at_cell(Vector2i(int(mush.get("tile_x", 0)), int(mush.get("tile_y", 0))))
		await _remake_vs_enhanced("qm_mushroom")
		await _lit_shot("qm_mushroom")
	view.camera_look_offset = Vector2.ZERO
	# Poisoned Water
	await _dbg(1, 4)
	var t := 0.0
	while (not bridge.has_method("get_set_level_num") or int(bridge.get_set_level_num()) != 4) and t < 30.0:
		await _wait(0.5)
		t += 0.5
	var lw := 0.0
	while (not _layer_live() or view.remake_dungeon_layer.building) and lw < 40.0:
		await _wait(0.5)
		lw += 0.5
	await _wait(2.0)
	print("[CAPTURE] poisoned water: set_level=%d level=%d layer=%s theme=%s" % [int(bridge.get_set_level_num()), bridge.get_current_level(), str(_layer_live()), str(view._remake_dungeon_theme())])
	await _remake_vs_enhanced("qm_poisonwater")
	await _lit_shot("qm_poisonwater")
	print("[CAPTURE] done")
	quit(0)


# ---- CAPTURE_MODE=lair (2026-12-27): the Skeleton King's lair in both looks: a closed sarcophagus and the king's tomb, which are
# part of the level's own pieces (cathedral_tiles.gd "stands").
func _capture_lair() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _dbg(4, 0)
	await _dbg(1, 1)
	var t := 0.0
	while (int(bridge.get_set_level_num()) != 1 or not _layer_live() or view.remake_dungeon_layer.building) and t < 40.0:
		await _wait(0.5)
		t += 0.5
	print("[CAPTURE] lair: set_level=%d layer=%s after %.1f s" % [int(bridge.get_set_level_num()), str(_layer_live()), t])
	RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 0.0)   # the hero is far away: the level without its dark
	for at: Array in [["lair_sarcophagus", Vector2i(30, 39)], ["lair_king", Vector2i(39, 48)]]:
		await _look_at_cell(at[1])
		_shot(at[0])
	print("[CAPTURE] done")
	quit(0)


# ---- CAPTURE_MODE=niches (plan item 111) with CAPTURE_LEVELS=1,2,...: what stands in the Cathedral's wall niches, one of each kind and
# edge, without the dark and in both looks; then one with the hero beside it. Prints how many a level has.
func _capture_niches() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _dbg(4, 0)
	var seen := {}
	for level: int in LEVELS:
		await _warp(level)
		await _wait(1.5)
		if not _layer_live():
			print("[CAPTURE] FAIL: level %d has no layer" % level)
			continue
		var cells: Array = view.remake_dungeon_layer._cells
		var count := {}
		var todo := []
		for i in cells.size():
			var c: Dictionary = cells[i]
			var kind: String = str(c.get("wall_thing", "")) + ("_ne" if c.get("ne", &"") == &"wall" else "_nw")
			if c.has("wall_thing"):
				count[kind] = int(count.get(kind, 0)) + 1
				if not seen.has(kind):
					seen[kind] = true
					todo.append([kind, Vector2i(i % 112, i / 112)])
		print("[CAPTURE] niches level=%d %s" % [level, str(count)])
		for at: Array in todo:
			await _look_at_cell(at[1])
			RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 0.0)      # a new look switches it on again
			await _wait(0.3)
			_shot("l%d_%s" % [level, at[0]])
			view.set_art_style(view.ArtStyle.LEGACY)
			await _wait(1.5)
			_shot("l%d_%s_legacy" % [level, at[0]])
			view.set_art_style(view.ArtStyle.DEFINITIVE)
			await _wait(0.5)
		RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 1.0)
		view.camera_look_offset = Vector2.ZERO
		if not todo.is_empty() and OS.get_environment("CAPTURE_WALK") != "":
			var left := await _hop_to(todo[0][1] + Vector2i(1, 1), 2.5, 25)
			print("[CAPTURE] beside %s, %.1f cells away" % [todo[0][0], left])
			_shot("l%d_hero_%s" % [level, todo[0][0]])
	print("[CAPTURE] done")
	quit(0)


# Plan item 53: Remake on, then the in-game Esc menu's Load Game and New Game (back to the hero list, load again)
# several times; after each one a [CAPTURE] newload line says whether the Town or dungeon layer stands.
func _newload_state(tag: String) -> void:
	var t := 0.0
	# give a build time to start and finish (the town build is sliced across frames)
	while t < 20.0:
		var town_ok: bool = view._remake_layer_live() and not view.remake_layer.get("building")
		var dun_ok: bool = _layer_live() and not view.remake_dungeon_layer.building
		if (bridge.get_current_level() == 0 and town_ok) or (bridge.get_current_level() != 0 and dun_ok):
			break
		await _wait(0.25)
		t += 0.25
	var grid: PackedInt32Array = bridge.get_dungeon_grid()
	print("[CAPTURE] newload %s level=%d running=%s style=%d active=%s town_live=%s dungeon_live=%s view_level=%d grid_hash_match=%s tiles=%d failed=%d pending=%s waited=%.1f" % [
		tag, bridge.get_current_level(), str(bridge.is_game_running()), view.art_style, str(view.is_active),
		str(view._remake_layer_live()), str(_layer_live()), view.last_level_idx, str(hash(grid) == view.last_dungeon_hash),
		view.tile_sprites.size(), view._remake_dungeon_failed_level, str(view.pending_dungeon_rebuild), t])
	_shot("newload_%s" % tag)

func _esc_menu_item(index: int) -> bool:
	for attempt in 5:
		bridge.send_key_event(KEY_ESCAPE, true)
		bridge.send_key_event(KEY_ESCAPE, false)
		await _wait(0.6)
		if bridge.get_modal_type() == 1:
			break
	if bridge.get_modal_type() != 1:
		print("[CAPTURE] newload: the game menu did not open")
		return false
	bridge.activate_modal_item(index)
	return true

func _wait_running(want: bool, limit: float = 30.0) -> void:
	var t := 0.0
	while bridge.is_game_running() != want and t < limit:
		await _wait(0.25)
		t += 0.25

func _capture_newload() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	var home: int = bridge.get_current_level()
	var away := 2 if home != 2 else 3
	await _newload_state("start_l%d" % home)
	for round in 3:
		# in-game Load Game (sgSingleMenu index 3) on the save's own level (no level change), then from another level
		for from_away in [false, true]:
			if from_away:
				await _warp(away)
				await _newload_state("r%d_away" % round)
			if await _esc_menu_item(3):
				await _wait(1.0)
				await _wait_running(true)
				var t := 0.0
				while bridge.get_current_level() != home and t < 20.0:
					await _wait(0.25)
					t += 0.25
				await _newload_state("r%d_loadgame_%s" % [round, "away" if from_away else "same"])
		# in-game New Game (index 2): back to the menus, then load the hero again (or start it new on round 2)
		if await _esc_menu_item(2):
			await _wait_running(false)
			await _wait(2.0)
			bridge.menu_select_single_player()
			OS.delay_msec(1200)
			bridge.launch_hero_game(save_idx, 0, round != 2)
			await _wait_running(true)
			await _wait(1.0)
			await _newload_state("r%d_%s" % [round, "launch_new" if round == 2 else "launch_load"])
	quit(0)


# ---- CAPTURE_MODE=sound (plan item 56: spell sounds often missing): on the save's level, in HD 2x and then in Remake,
# casts the hero's spells (or attacks when it has none) CAST_N times each at a point beside the hero and prints what
# the audio manager made of the engine's SFX events: received / played / no_stream / stolen, per sound file, and the
# busy players of the pools once a second. No screenshots.
const CAST_N := 6

func _pool_busy() -> String:
	var am = ctrl.audio_mgr
	var b2 := 0
	var bp := 0
	for p in am.sfx_2d_pool:
		if p.playing:
			b2 += 1
	for p in am.sfx_pan_pool:
		if p.playing:
			bp += 1
	return "busy2d=%d/%d busypan=%d/%d" % [b2, am.sfx_2d_pool.size(), bp, am.sfx_pan_pool.size()]

func _capture_sound() -> void:
	var am = ctrl.audio_mgr
	print("[CAPTURE] sound heroes %s" % str(bridge.get_hero_list().map(func(h: Dictionary) -> String: return "%d:%s:L%d" % [h["save_num"], h["class_name"], h["level"]])))
	print("[CAPTURE] sound level=%d audio_driver=%s mix_rate=%d" % [bridge.get_current_level(), AudioServer.get_driver_name() if AudioServer.has_method("get_driver_name") else "?", AudioServer.get_mix_rate()])
	var spells: Array = []
	for i in 60:
		spells = bridge.get_available_spells()
		if not spells.is_empty():
			break
		if i % 10 == 0:
			print("[CAPTURE] sound waiting for spells: dead=%s loading=%s running=%s hp=%d" % [str(bridge.is_player_dead()), str(bridge.is_level_loading()), str(bridge.is_game_running()), bridge.get_player_hp()])
			# plan item 57: which part of the bridge's read gate keeps the level "loading"
			print("[CAPTURE] sound read gate %s held=%s" % [str(bridge.get_read_gate_state()), str(bridge.is_game_logic_held()) if bridge.has_method("is_game_logic_held") else "?"])
		await _wait(0.5)
	print("[CAPTURE] sound spells %s" % str(spells.map(func(sp: Dictionary) -> String: return "%d/%d %s" % [sp["id"], sp["type"], sp["name"]])))
	if OS.get_environment("CAPTURE_SOUND_LOAD_ONLY") != "":   # plan item 57: only the load, no casts
		print("[CAPTURE] sound load-only: spells=%d read gate %s" % [spells.size(), str(bridge.get_read_gate_state())])
		print("[CAPTURE] done")
		quit(0 if not spells.is_empty() else 1)
		return
	for style in [view.ArtStyle.LEGACY, view.ArtStyle.DEFINITIVE]:
		view.set_art_style(style)
		await _wait(3.0)
		for sp: Dictionary in spells:
			if not [1, 3, 6, 12, 15, 20, 30].has(int(sp["id"])) or int(sp["type"]) != 1:
				continue   # Firebolt, Lightning, Fire Wall, Fireball, Flame Wave, Inferno, Charged Bolt
			bridge.select_spell(int(sp["id"]), int(sp["type"]))
			await _wait(0.5)
			am.sfx_stats = {"received": 0, "played": 0, "no_stream": 0, "stolen": 0}
			am.sfx_by_path = {}
			var mana0: int = bridge.get_player_mana()
			var missiles_seen := 0
			for i in CAST_N:
				# a floor point three cells east of the hero (iso px, as the view's mouse), turned into engine screen coords
				var hc := _hero_cell() + Vector2(3.0 if i % 2 == 0 else 2.0, -1.0 if i % 3 == 0 else 1.0)
				var target: Vector2i = bridge.map_world_to_screen(Vector2((hc.x - hc.y) * 32.0, (hc.x + hc.y) * 16.0))
				bridge.send_input(1, 0, 0, target.x, target.y)
				bridge.send_input(2, 3, 1, target.x, target.y)
				await _wait(0.1)
				bridge.send_input(2, 3, 0, target.x, target.y)
				await _wait(0.4)
				missiles_seen = maxi(missiles_seen, bridge.get_active_missiles().size())
				await _wait(1.0)
				if i == 0:
					print("[CAPTURE] sound   first cast at %s: %s" % [str(target), _pool_busy()])
			await _wait(1.5)
			print("[CAPTURE] sound style=%d spell=%s casts=%d mana %d->%d missiles<=%d stats=%s %s by_path=%s" % [style, sp["name"], CAST_N, mana0, bridge.get_player_mana(), missiles_seen, str(am.sfx_stats), _pool_busy(), str(am.sfx_by_path)])
	quit(0)


# ---- CAPTURE_MODE=catacombs_monsters (plan item 10, Catacombs band live): from the Town save, levels 5-8 in Remake.
# For each level: every engine monster by family, how many are in the host's view radius, how many the host draws in
# 3D, and any in-radius monster of an enabled family left 2D (a FAIL line); one shot per level.
const MonsterFamilies = preload("res://scripts/remake/monster/monster_families.gd")
const MonsterHost = preload("res://scripts/remake/monster/monster_host.gd")

func _capture_catacombs_monsters() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	# CAPTURE_MODE=band_monsters takes CAPTURE_LEVELS (the Caves: 9,10,11,12); catacombs_monsters is levels 5-8
	var band_levels: Array = LEVELS if OS.get_environment("CAPTURE_MODE") == "band_monsters" else [5, 6, 7, 8]
	for level in band_levels:
		var build_s := await _warp(level)
		await _wait(4.0)
		var layer = view.remake_dungeon_layer
		var host = layer.monster_host if layer != null and is_instance_valid(layer) else null
		if host == null:
			print("[CAPTURE] FAIL: level %d has no monster host (layer live=%s)" % [level, str(_layer_live())])
			continue
		var drawn: PackedInt32Array = host.drawn_ids()
		var per := {}
		var left_2d := 0
		for m: Dictionary in bridge.get_active_monsters_data():
			if not bool(m.get("is_alive", true)):
				continue
			var t := int(m.get("type", -1))
			var fam: StringName = MonsterFamilies.family_of(t).get("family", &"(none)")
			var key := "%s" % fam
			if fam == &"(none)":   # plan item 66: name every monster the Remake has no family for
				print("[CAPTURE] no-family level=%d id=%d monster_type=%d monster_name=%s keys=%s" % [level, int(m.get("id", -1)), t, str(m.get("name", "?")), str(m.keys())])
			if not per.has(key):
				per[key] = [0, 0, 0]
			per[key][0] += 1
			var w: Vector3 = RemakeProjection.hero_world(float(m.get("pos_x", 0.0)), float(m.get("pos_y", 0.0)))
			if Vector2(w.x - host.focus.x, w.z - host.focus.z).length() <= MonsterHost.VIEW_RADIUS - 1.0:
				per[key][1] += 1
				if drawn.has(int(m.get("id", -1))):
					per[key][2] += 1
				elif MonsterHost.drawable(t):
					left_2d += 1
		print("[CAPTURE] band level=%d build_s=%.2f live=%s families(total/in_radius/drawn)=%s" % [level, build_s, str(_layer_live()), str(per)])
		if left_2d > 0:
			print("[CAPTURE] FAIL: level %d: %d in-radius monsters of enabled families left 2D" % [level, left_2d])
		_shot("l%d_monsters" % level)
	print("[CAPTURE] done")
	quit(0)

# ---- CAPTURE_MODE=hellfade (plan items 76-77, 2026-12-15). Run with CAPTURE_LEVELS=13,1.
# Level 13 in Remake: the frame cost on arrival (draw calls, GPU ms; the same spot every run, so before/after compare),
# then the hero walks up to the nearest monster that stands behind a wall on the camera side (a wall or fence on one of
# its +x/+y neighbours) and a shot shows whether that wall fades. Level 1: the hero walks into the nearest doorway.
func _wall_cell(c: Vector2i) -> bool:
	var layer = view.remake_dungeon_layer
	if c.x < 0 or c.y < 0 or c.x >= 112 or c.y >= 112 or layer._cells.size() < 112 * 112:
		return false
	var d: Dictionary = layer._cells[c.y * 112 + c.x]
	for k in ["nw", "ne"]:
		if StringName(d.get(k, &"")) in [&"wall", &"wall_tall", &"fence"]:
			return true
	return false

func _front_walls(m: Vector2i) -> Array:
	var out: Array = []
	for d in [Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 2), Vector2i(2, 1), Vector2i(1, 2)]:
		if _wall_cell(m + d):
			out.append(m + d)
	return out

func _fade_report(tag: String, cells: Array) -> void:
	var layer = view.remake_dungeon_layer
	var mask: PackedByteArray = bridge.get_dungeon_trans_mask()
	var grid: PackedByteArray = bridge.get_dungeon_trans_grid()
	var tl: PackedByteArray = bridge.get_trans_list()
	var st: Array = []
	for c: Vector2i in cells:
		var f := -1.0
		if layer.has_method("cell_fade"):
			f = layer.cell_fade(c)
		var tv := int(grid[c.y * 112 + c.x]) if grid.size() >= 112 * 112 else -1
		st.append("%s mask=%d room=%d seen=%d merged=%s fade=%.2f" % [str(c), mask[c.y * 112 + c.x] if mask.size() >= 112 * 112 else -1,
			tv, int(tl[tv]) if tv >= 0 and tv < tl.size() else -1, str(layer.get("fade_cells") != null and (layer.fade_cells as Dictionary).has(c)), f])
	var faded := 0
	for c in layer.get("_fade_now"):
		if float(layer._fade_now[c]) > 0.99:
			faded += 1
	st.append("cells_faded=%d" % faded)
	print("[CAPTURE] hellfade %s front_walls=%s" % [tag, str(st)])

func _capture_hellfade() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	if not (13 in LEVELS):   # CAPTURE_LEVELS=1: the doorway only
		await _dbg(4, 0)
		await _capture_hellfade_door()
		return
	await _warp(13)
	await _wait(2.0)
	await _sample(4.0)
	await _dbg(4, 0)   # god mode after the timing (the first run's hero died to a Succubus before the door shot)
	print("[CAPTURE] hellfade perf level=13 gpu_ms_median=%.2f gpu_ms_p99=%.2f frame_ms_median=%.2f frame_ms_p99=%.2f draw_calls=%d objects=%d primitives=%d" % [
		_median(gpu_ms), _p99(gpu_ms), _median(frame_ms), _p99(frame_ms),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	var hero := _hero_cell()
	var best := {}
	var bd := 1e9
	for m: Dictionary in bridge.get_active_monsters_data():
		if not bool(m.get("is_alive", true)):
			continue
		var mc := Vector2i(int(round(float(m.get("pos_x", 0.0)))), int(round(float(m.get("pos_y", 0.0)))))
		if _front_walls(mc).is_empty():
			continue
		var d := hero.distance_to(Vector2(mc))
		if d < bd:
			bd = d
			best = m
	if best.is_empty():
		print("[CAPTURE] hellfade no monster behind a wall")
	else:
		var mc := Vector2i(int(round(float(best.get("pos_x", 0.0)))), int(round(float(best.get("pos_y", 0.0)))))
		print("[CAPTURE] hellfade monster id=%s name='%s' cell=%s dist=%.1f" % [str(best.get("id")), str(best.get("name", "")), str(mc), bd])
		# stand on the room side of the monster, away from the camera, so its front wall is between it and the camera
		await _hop_to(_nearest_walkable(Vector2(mc - Vector2i(2, 2))), 2.5, 14)
		for m: Dictionary in bridge.get_active_monsters_data():
			if m.get("id") == best.get("id"):
				mc = Vector2i(int(round(float(m.get("pos_x", 0.0)))), int(round(float(m.get("pos_y", 0.0)))))
		await _wait(0.6)
		_fade_report("monster=%s" % str(mc), _front_walls(mc))
		_shot("hell_wall_monster")
	await _capture_hellfade_door()

func _capture_hellfade_door() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _warp(1)
	await _wait(1.5)
	var door := _nearest_object([1, 2], false)
	if door.is_empty():
		print("[CAPTURE] hellfade no door on level 1")
	else:
		var c := Vector2i(int(door["tile_x"]), int(door["tile_y"]))
		if not bool(door.get("is_open", false)):
			bridge.interact_with_object(int(door["id"]), c.x, c.y)
			await _wait(8.0)
		await _hop_to(c, 0.4, 12)
		await _wait(1.0)
		print("[CAPTURE] hellfade door id=%d cell=%s %s hero=%s" % [int(door["id"]), str(c), _object_state(int(door["id"])), str(_hero_cell())])
		_fade_report("doorway", [c])
		_shot("cathedral_doorway")
	print("[CAPTURE] done")
	quit(0)

# ---- CAPTURE_MODE=locksoak (plan item 30, Rule #6): the bridge-lock proof during REAL level loads. The old
# tests_archive/test_bridge_lock_soak.gd walked to stairs from a dungeon save and never caught a load
# (transition_frames=0). Here a Town save dev-warps Town -> Cathedral -> Hell -> Town (each warp is the engine's own
# StartNewLvl -> ShowProgress -> LoadGameLevel under ScopedLevelTransitionGuard) with the HUD open, while this thread
# hammers the locked readers in a tight loop. A frame counts as a transition frame when the read gate reports the
# guard (transitioning) or the gate is closed (safe == false) in a running game. PASS needs every warp to arrive,
# transition_frames > 0 and the game still running with the hero alive; a lock fault would crash (SIGSEGV/SIGABRT).
const LOCK_SOAK_LEVELS := [1, 13, 0]

func _lock_hammer(stats: Dictionary) -> void:
	var gate: Dictionary = bridge.get_read_gate_state()
	if bool(gate.get("transitioning", false)):
		stats["transitioning"] += 1
	if bridge.is_game_running() and not bool(gate.get("safe", true)):
		stats["closed"] += 1
	bridge.get_belt_items()
	bridge.get_available_spells()
	bridge.get_quests_info()
	bridge.get_qtext_lines()
	bridge.is_qtext_active()
	bridge.get_level_triggers()
	bridge.get_player_continuous_pos()
	bridge.get_active_corpses()
	bridge.is_level_loading()
	stats["calls"] += 10

func _hero_sig() -> String:
	return "class=%d maxhp=%d clvl=%d" % [bridge.get_player_class(), bridge.get_player_max_hp_raw(), bridge.get_player_level()]

func _capture_lock_soak() -> void:
	_hud_open()
	var stats := {"calls": 0, "transitioning": 0, "closed": 0}
	var arrived := 0
	print("[CAPTURE] locksoak start level=%d" % bridge.get_current_level())
	# Plan item 57: get_hero_list() in a running game used to unpack every save into Players[0] (the live hero) on
	# this thread; the engine's next draw then asserted and the game stayed "loading". Now it must leave the hero alone.
	var hero_before := _hero_sig()
	for i in 3:
		bridge.get_hero_list()
		await _wait(0.5)
	var hero_after := _hero_sig()
	var gate_ok := false
	for i in 40:
		if bool(bridge.get_read_gate_state().get("safe", false)):
			gate_ok = true
			break
		await _wait(0.25)
	var hero_ok: bool = hero_before == hero_after and gate_ok
	print("[CAPTURE] locksoak hero-list in game: before=%s after=%s gate_open=%s %s" % [hero_before, hero_after, str(gate_ok), "PASS" if hero_ok else "FAIL"])
	for level in LOCK_SOAK_LEVELS:
		var before := stats.duplicate()
		var ok: bool = bridge.dev_warp_to_level(level)
		var t0 := Time.get_ticks_msec()
		var settled_at := -1
		# read hard until the warp has arrived and the gate has stayed open for 2 s (or 40 s)
		while Time.get_ticks_msec() - t0 < 40000:
			for i in 20:
				_lock_hammer(stats)
				OS.delay_usec(500)
			await process_frame   # the HUD and the 2.5D view read through the same bridge every frame
			var open: bool = bridge.get_current_level() == level and bool(bridge.get_read_gate_state().get("safe", false))
			if not open:
				settled_at = -1
			elif settled_at < 0:
				settled_at = Time.get_ticks_msec()
			elif Time.get_ticks_msec() - settled_at > 2000:
				break
			_hud_open()
		var reached: bool = bridge.get_current_level() == level
		if reached:
			arrived += 1
		print("[CAPTURE] locksoak warp %d sent=%s reached=%s after_ms=%d transitioning_frames=%d closed_frames=%d calls=%d hp=%d dead=%s" % [
			level, str(ok), str(reached), Time.get_ticks_msec() - t0, stats["transitioning"] - before["transitioning"],
			stats["closed"] - before["closed"], stats["calls"] - before["calls"], bridge.get_player_hp(), str(bridge.is_player_dead())])
		_shot("locksoak_level%d" % level)
	var tf: int = int(stats["transitioning"]) + int(stats["closed"])
	var pass_: bool = hero_ok and arrived == LOCK_SOAK_LEVELS.size() and tf > 0 and bridge.is_game_running() and not bridge.is_player_dead()
	print("[CAPTURE] locksoak SUMMARY calls=%d transition_frames=%d (guard=%d gate_closed=%d) arrived=%d/%d running=%s %s" % [
		stats["calls"], tf, stats["transitioning"], stats["closed"], arrived, LOCK_SOAK_LEVELS.size(),
		str(bridge.is_game_running()), "PASS" if pass_ else "FAIL"])
	print("[CAPTURE] done")
	quit(0 if pass_ else 1)

# ---- CAPTURE_MODE=stairs (plan item 83, 2026-12-16): every stairs trigger of CAPTURE_LEVELS, the camera on the trigger
# (the hero never walks onto it), shot in Remake and in HD 2x at the same spot, plus stairs.json: the piece grid and the
# layer's cells round each trigger, to check the Remake stairs footprint against the engine's.
# After a style switch back to Remake the layer rebuilds (Hell: several seconds): wait for it, as _warp does.
func _wait_layer_built(level: int) -> void:
	var t := 0.0
	while (not _layer_live() or view._remake_dungeon_level != view._remake_level_key()) and view._remake_dungeon_failed_level != level and t < 40.0:
		await _wait(0.1)
		t += 0.1
	var layer = view.remake_dungeon_layer
	while layer != null and is_instance_valid(layer) and layer.building and t < 60.0:
		await _wait(0.1)
		t += 0.1
	await _wait(0.5)

func _capture_stairs() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	var dump := {}
	var god := false
	for level in LEVELS:
		# the up stairs (and a town warp, if near): `goto` arrives at them
		await _warp(level)
		await _wait(1.5)
		if not god:
			await _dbg(4, 0)
			god = true
		if OS.get_environment("CAPTURE_STAIRS_DOWN_ONLY") == "":
			await _stairs_shots(level, ["up", "town"], dump)
		# the down stairs: come up from below; the engine puts the hero next to them
		await _warp(level + 1)
		await _wait(1.5)
		var up := Vector2i(-1, -1)
		var tw := 0.0
		while up.x < 0 and tw < 30.0:   # the level is still loading when currlevel changes: wait for its triggers
			for t: Dictionary in bridge.get_level_triggers():
				if int(t.get("msg", -1)) == 1:
					up = Vector2i(int(t.get("x", -1)), int(t.get("y", -1)))
			if up.x < 0:
				await _wait(0.5)
				tw += 0.5
		print("[CAPTURE] stairs: level %d up trigger %s after %.1f s" % [level + 1, str(up), tw])
		if up.x >= 0:
			await _wait(2.0)
			for attempt in 6:
				print("[CAPTURE] stairs: up from %d, hero %s -> trigger %s" % [level + 1, str(_hero_cell()), str(up)])
				var step := _next_hop(up, 8)
				bridge.walk_to_tile(step.x, step.y)
				var w := 0.0
				while bridge.get_current_level() != level and w < 4.0:
					await _wait(0.25)
					w += 0.25
				if bridge.get_current_level() == level:
					break
		if bridge.get_current_level() != level:
			print("[CAPTURE] stairs: could not come up from %d to %d" % [level + 1, level])
			continue
		await _wait(1.5)
		await _wait_layer_built(level)
		await _stairs_shots(level, ["down", "town"], dump)   # a town warp is often nearer from here than from the way up
		if level == 15:   # the gate to 16 has no trigger while it is shut; the engine puts the hero next to it
			await _stairs_pair("stairs_L15_gate_%d_%d" % [int(_hero_cell().x), int(_hero_cell().y)], Vector2i(_hero_cell()), level)
	view.camera_look_offset = Vector2.ZERO
	var f := FileAccess.open(out_dir + "/stairs.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(dump, " "))
	f.close()
	print("[CAPTURE] done")
	quit(0)

# ---- CAPTURE_MODE=helltusks (plan item 80, 2026-12-16): level 13, the frame cost on arrival (the same spot as
# hellfade, so before/after compare), the whole level's pieces, engine solidity and layer cells to hell_cells.json,
# then Remake vs HD 2x at the arrival spot and at the nearest tusk/pier cell.
func _capture_helltusks() -> void:
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _warp(13)
	await _wait(2.0)
	await _sample(4.0)
	await _dbg(4, 0)
	var layer = view.remake_dungeon_layer
	print("[CAPTURE] helltusks perf level=13 gpu_ms_median=%.2f gpu_ms_p99=%.2f frame_ms_median=%.2f frame_ms_p99=%.2f draw_calls=%d objects=%d primitives=%d" % [
		_median(gpu_ms), _p99(gpu_ms), _median(frame_ms), _p99(frame_ms),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	var cells: Array = layer._cells
	var out := []
	var pier := Vector2i(-1, -1)
	var pd := 1e9
	var hero := _hero_cell()
	for i in cells.size():
		var c: Dictionary = cells[i]
		var d := {}
		for k in c:
			d[str(k)] = str(c[k]) if c[k] is StringName else c[k]
		out.append(d)
		if bool(c.get("column", false)) or int(c.get("tusks", 0)) > 0:
			var dd := hero.distance_to(Vector2(i % 112, i / 112))
			if dd < pd and dd > 2.0:
				pd = dd
				pier = Vector2i(i % 112, i / 112)
	var grid: PackedInt32Array = bridge.get_dungeon_grid()
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var fa := FileAccess.open(out_dir + "/hell_cells.json", FileAccess.WRITE)
	fa.store_string(JSON.stringify({"hero": [hero.x, hero.y], "pieces": Array(grid), "solid": Array(solid), "cells": out}))
	fa.close()
	print("[CAPTURE] helltusks dumped hell_cells.json hero=%s nearest_pier=%s" % [str(hero), str(pier)])
	for spot in ["arrival", "pier"]:
		if spot == "pier":
			if pier.x < 0:
				break
			await _look_at_cell(pier)
		for pair in [[view.ArtStyle.DEFINITIVE, "definitive"], [view.ArtStyle.LEGACY, "legacy"]]:
			view.set_art_style(pair[0])
			await _wait(3.0 if pair[0] == view.ArtStyle.DEFINITIVE else 4.0)
			if pair[0] == view.ArtStyle.DEFINITIVE:
				while _layer_live() and view.remake_dungeon_layer.building:
					await _wait(0.2)
				await _wait(1.0)
			_shot("hell_%s_%s" % [spot, pair[1]])
	view.camera_look_offset = Vector2.ZERO
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	print("[CAPTURE] done")
	quit(0)

# Shots of the level's stairs of the given kinds (msg 0 down, 1 up, 6 town) within reach of the hero: Remake, then
# HD 2x at the same spot, plus the cells round the trigger into `dump`.
func _stairs_shots(level: int, kinds: Array, dump: Dictionary) -> void:
	var grid: PackedInt32Array = bridge.get_dungeon_grid()
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var trigs: Array = bridge.get_level_triggers()
	print("[CAPTURE] stairs level=%d kinds=%s triggers=%s hero=%s" % [level, str(kinds), str(trigs), str(_hero_cell())])
	for t: Dictionary in trigs:
		var c := Vector2i(int(t.get("x", -1)), int(t.get("y", -1)))
		var m := int(t.get("msg", -1))
		var kind := "down" if m == 0 else ("town" if m == 6 else "up")
		if kind not in kinds:
			continue
		var tag := "stairs_L%d_%s_%d_%d" % [level, kind, c.x, c.y]
		if dump.has(tag):
			continue
		if _hero_cell().distance_to(Vector2(c)) > 12.0:
			view.camera_look_offset = Vector2.ZERO
			await _hop_to(_nearest_walkable(Vector2(c) + Vector2(2.5, 2.5)), 2.0, 40 if kind == "town" else 6)
			if bridge.get_current_level() != level:
				print("[CAPTURE] stairs: the walk took a trigger; skipping the rest of level %d" % level)
				return
			if _hero_cell().distance_to(Vector2(c)) > 12.0:
				print("[CAPTURE] stairs: %s out of reach (hero %s)" % [tag, str(_hero_cell())])
				view.set_art_style(view.ArtStyle.DEFINITIVE)   # Definitive can still be looked at without the engine's light
				await _wait_layer_built(level)
				await _look_at_cell(c)
				await _lit_shot(tag)
				view.camera_look_offset = Vector2.ZERO
				continue
		var rows: Array = []
		var cells: Array = []
		for y in range(c.y - 6, c.y + 7):
			var pr: Array = []
			var cr := ""
			for x in range(c.x - 6, c.x + 7):
				if x < 0 or y < 0 or x >= 112 or y >= 112:
					pr.append(-1)
					cr += " "
					continue
				pr.append(grid[y * 112 + x])
				var ch := "?"
				if _layer_live() and view.remake_dungeon_layer._cells.size() == 112 * 112:
					var d: Dictionary = view.remake_dungeon_layer._cells[y * 112 + x]
					var f: StringName = d.get("floor", &"void")
					ch = "S" if str(f).begins_with("stairs") else ("C" if bool(d.get("column", false)) or d.has("spiral") else \
						("B" if d.get("nw", &"") != &"" and d.get("ne", &"") != &"" else ("N" if d.get("nw", &"") != &"" else \
						("E" if d.get("ne", &"") != &"" else ("#" if f == &"void" else ("~" if f == &"lava" else "."))))))
				if solid[y * 112 + x] == 2:
					ch = ch.to_lower()
				cr += ch
			rows.append(pr)
			cells.append(cr)
		dump[tag] = {"level": level, "trigger": [c.x, c.y], "kind": kind, "msg": m, "pieces_from": [c.x - 6, c.y - 6], "pieces": rows, "cells": cells}
		await _stairs_pair(tag, c, level)
	view.camera_look_offset = Vector2.ZERO

func _stairs_pair(tag: String, c: Vector2i, level: int) -> void:
	for k in 5:   # a quest's speech (the Hive's on level 17) would cover the picture
		if not bridge.is_qtext_active():
			break
		bridge.dismiss_qtext()
		await _wait(0.5)
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _wait_layer_built(level)
	await _look_at_cell(c)
	_shot(tag + "_remake")
	view.set_art_style(view.ArtStyle.LEGACY)
	await _wait(3.0)
	_shot(tag + "_legacy")
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	await _wait_layer_built(level)

# ---- Hero clones (2026-12-16, the owner's test heroes): one copy of a hero per dungeon level, each saved standing on
# the level's arrival point (dev warp = the engine's `goto N`, the same entry as the stairs from the level above).
# Driven by scripts/capture_remake_cathedral.sh, which picks the slots and keeps the new ones (see its header).
#   clone_list    character select only: print every hero (slot, name, class, level) and quit
#   clone_heroes  CAPTURE_SAVE = a scratch copy of the source hero; per level in CAPTURE_LEVELS: warp, settle, then
#                 dev_save_hero_copy(CLONE_FIRST_SLOT + level - 1, level) = the engine's SaveGame() into a NEW slot
#                 with the hero named <name>_<level> (C++ pfile_dev_save_hero_copy; never overwrites a slot)
#   clone_verify  print the hero list (names), then load every clone (dev_load_save_slot = the game menu's Load
#                 Game from that slot) and print the level and position it stands on

func _clone_print_heroes() -> void:
	bridge = ctrl.diablo_bridge
	bridge.menu_select_single_player()
	var heroes: Array = []
	for i in 50:   # plan item 57: the list is scanned in character select only
		OS.delay_msec(200)
		heroes = bridge.get_hero_list()
		if not heroes.is_empty():
			break
	for h: Dictionary in heroes:
		print("[CAPTURE] hero slot=%d name=%s class=%s level=%d" % [int(h.get("save_num", -1)), str(h.get("name", "")),
			str(h.get("class_name", h.get("class_id", "?"))), int(h.get("level", 0))])
	print("[CAPTURE] heroes listed=%d" % heroes.size())

func _clone_settle(level: int) -> bool:
	var t := 0.0
	while (bridge.get_current_level() != level or bridge.is_level_loading()) and t < 40.0:
		await _wait(0.25)
		t += 0.25
	await _wait(2.0)
	return bridge.get_current_level() == level and not bridge.is_level_loading()

func _clone_heroes() -> void:
	var first := int(OS.get_environment("CLONE_FIRST_SLOT"))
	if first <= 0 or not bridge.has_method("dev_save_hero_copy"):
		print("[CAPTURE] FAIL: CLONE_FIRST_SLOT not set or the extension has no dev_save_hero_copy")
		quit(1)
		return
	view.set_art_style(view.ArtStyle.LEGACY)   # no Remake builds: only the engine state matters here
	await _dbg(4, 0)   # god mode (not saved): nothing kills the hero while it waits on a level
	print("[CAPTURE] clone source loaded: level=%d hero=%s char_level=%d" % [bridge.get_current_level(), str(_hero_cell()), bridge.get_player_level()])
	var ok_n := 0
	for level in LEVELS:
		if bridge.get_current_level() == level:
			await _warp(0)   # `goto N` does nothing on the level the hero already stands on
			await _clone_settle(0)
		await _warp(level)
		if not await _clone_settle(level):
			print("[CAPTURE] FAIL: clone level=%d not reached (level %d)" % [level, bridge.get_current_level()])
			continue
		var slot: int = first + level - 1
		var at := _hero_cell()
		bridge.dev_save_hero_copy(slot, level)
		var st := 0
		var t := 0.0
		while st == 0 and t < 30.0:
			await _wait(0.2)
			t += 0.2
			st = bridge.get_dev_save_hero_status()
		if st == 1:
			ok_n += 1
		print("[CAPTURE] clone level=%d slot=%d status=%d at=(%d,%d)%s" % [level, slot, st, int(round(at.x)), int(round(at.y)), "" if st == 1 else "  FAIL"])
	print("[CAPTURE] clones saved=%d of %d" % [ok_n, LEVELS.size()])
	print("[CAPTURE] done")
	quit(0)

func _clone_verify() -> void:
	var first := int(OS.get_environment("CLONE_FIRST_SLOT"))
	view.set_art_style(view.ArtStyle.LEGACY)
	var ok_n := 0
	for level in LEVELS:
		var slot: int = first + level - 1
		if slot != save_idx:
			bridge.dev_load_save_slot(slot)
		var ok := await _clone_settle(level)
		if ok:
			ok_n += 1
		print("[CAPTURE] verify slot=%d want_level=%d level=%d hero=%s char_level=%d hp=%d%s" % [slot, level, bridge.get_current_level(),
			str(_hero_cell()), bridge.get_player_level(), bridge.get_player_hp(), "" if ok else "  FAIL"])
	print("[CAPTURE] verified=%d of %d" % [ok_n, LEVELS.size()])
	print("[CAPTURE] done")
	quit(0)
