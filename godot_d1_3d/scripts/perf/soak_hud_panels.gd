extends SceneTree

# R-5 Rule #6 soak for the two-panel bridge change (plan 2026-12-06-r5-new-hud.md, Task 6). Run through
# scripts/soak_hud_panels.sh (engine libraries, save backup/restore, xvfb).
#
# One save per process (SOAK_SAVES="1"; the wrapper loops over saves, the bridge has no quit-to-menu): load it, open character + inventory together
# (set_ui_panels(1, 1)), check the engine reports both, that the engine's screen mapping (the camera) does not
# move, that a world click on the left of the screen (where the engine's invisible left panel sits) still
# walks the hero, pick up a backpack item and change level with it held and both panels open, then
# spellbook + inventory -> G twice (Legacy and back to Definitive): panels and HUD stay.
# Prints [SOAK] lines; a FAIL line means the soak failed.

var ctrl = null
var bridge = null
var saves: Array = []
var fails := 0

func _initialize() -> void:
	var s := OS.get_environment("SOAK_SAVES")
	for t in (s if s != "" else "1 0 2 3").split(" ", false):
		saves.append(int(t))
	ctrl = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(ctrl)
	_run.call_deferred()

func _ok(label: String, cond: bool) -> void:
	print("[SOAK] %s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		fails += 1

func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < t:
		await process_frame

func _launch(idx: int) -> bool:
	for attempt in range(6):
		if bridge.is_game_running():
			return true
		bridge.menu_select_single_player()
		await _wait(1.2)
		bridge.launch_hero_game(idx, 0, true)
		for i in range(40):
			await _wait(0.1)
			if bridge.is_game_running():
				return true
	return bridge.is_game_running()

func _hero() -> Vector2i:
	var p = bridge.get_player_tile_pos()
	return Vector2i(int(p.x), int(p.y))

# Wait until the hero's tile stops changing for ~1 s. A click test must start from a standing hero:
# with residual momentum the previous click's walk passes the "the hero moved" check without this
# click doing anything (save 3's left-panel "PASS" on 2026-12-12 was momentum from the baseline-back
# click, and its right-panel FAILs ran against a hero that had stopped responding altogether).
func _settle_hero() -> Vector2i:
	var last := _hero()
	var stable := 0
	while stable < 8:
		await _wait(0.12)
		var cur := _hero()
		# A click can take the stairs (save 61 starts beside them): while the loading screen is up no click walks.
		if cur == last and not bridge.is_level_loading() and not ctrl.loading_layer.visible:
			stable += 1
		else:
			stable = 0
			last = cur
	return last

# Viewport px -> tile, through the view's own get_world_mouse_position() and the same isometric
# inversion the engine's MapIsometricToScreenCoords() performs (px = X/64 + Y/32, py = Y/32 - X/64).
func _viewport_to_tile(sp: Vector2, view) -> Vector2i:
	var iso: Vector2 = view.get_world_mouse_position(sp)
	return Vector2i(int(round(iso.x / 64.0 + iso.y / 32.0)), int(round(iso.y / 32.0 - iso.x / 64.0)))

# 4-connected flood from the hero over walkable (1) and doorway (3) cells: the cells the engine can
# actually path to. Solid (2) and void (0) block; a doorway counts as open — the hero walks through
# doorways, and a closed one is opened by walking into it.
func _reachable_cells(solid: PackedByteArray, from: Vector2i) -> PackedByteArray:
	var reach := PackedByteArray()
	reach.resize(112 * 112)
	var queue: Array[Vector2i] = [from]
	if from.x >= 0 and from.y >= 0 and from.x < 112 and from.y < 112:
		reach[from.y * 112 + from.x] = 1
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= 112 or n.y >= 112:
				continue
			var ni: int = n.y * 112 + n.x
			if reach[ni] != 0:
				continue
			var s: int = solid[ni]
			if s != 1 and s != 3:   # 1 walkable floor, 3 doorway; 2 solid wall, 0 void
				continue
			reach[ni] = 1
			queue.append(n)
	return reach

# Cells the live monsters stand on (type >= 1000 are the Town towner cells: they never attack, so
# hostile_only skips them — the click picker blocks all of them, the quiet-corner walk only the threats).
func _monster_cells(hostile_only: bool = false) -> Dictionary:
	var out := {}
	if bridge == null or not bridge.has_method("get_active_monsters_data"):
		return out
	for mon in bridge.get_active_monsters_data():
		if not bool(mon.get("isAlive", true)):
			continue
		if hostile_only and int(mon.get("type", 0)) >= 1000:
			continue
		out[Vector2i(int(round(float(mon.get("pos_x", 0.0)))), int(round(float(mon.get("pos_y", 0.0)))))] = true
	return out

func _hero_dead() -> bool:
	if bridge == null or not bridge.has_method("get_player_hp"):
		return false
	return int(bridge.get_player_hp()) <= 0

# A world-click test against a dead hero cannot run: the death is game state (monsters), not a panel
# regression — report it as a SKIP with the reason instead of a FAIL (save 3 on 2026-12-12: the hero
# died at hp 0/52 during the click phase and every world click after that failed against a corpse).
func _ok_or_skip(label: String, cond: bool, skipped: bool) -> void:
	if skipped:
		print("[SOAK] SKIP %s — the hero is dead (hp 0): monsters, not the panels, stopped the walk" % label)
		return
	_ok(label, cond)

# A screen position (viewport px) whose click walks the hero, on the asked side (-1 left panel area,
# +1 right panel area, 0 either). Three things a target must satisfy, all learned from the save-0
# failures of 2026-12-11 (plan item 41):
#  - walkable on the bridge's solidity grid AND in the hero's reachable component (_reachable_cells):
#    the grid calls a walled-off room cell "walkable", but the engine has no path there and the hero
#    never moves (save 0's hero was fenced in except to the south-east).
#  - the engine screen position of the tile — map_world_to_screen over the tile's isometric world
#    position ((x-y)*32, (x+y)*16), NOT the raw tile coordinates — inside the engine frame and above
#    the main panel strip: the engine converts a click with unbounded maths clamped at the map edges,
#    and a click on the main panel is a panel click, not a world click.
#  - the asked side means the engine's invisible panel rectangles (left: x < left panel width; right:
#    x >= right panel x) — R-5 made clicks there pass through to the world, which is what the
#    open-panel tests prove. A viewport-space side band is not the same thing: at save 0's hero
#    position the whole left viewport band mapped outside the engine frame.
# Deterministic: rings 2..10 around the hero, nearest ring first, then by y, then by x.
func _walk_target_screen(side: int, vs: Vector2, avoid: Array = []) -> Dictionary:
	var view = ctrl.native_25d_instance
	if view == null or view.camera == null or bridge == null \
			or not bridge.has_method("get_dungeon_solidity_grid") \
			or not bridge.has_method("map_world_to_screen"):
		return {}
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	if solid.size() < 112 * 112:
		return {}
	var frame := Vector2(640, 480)
	if bridge.has_method("get_frame_width"):
		frame.x = maxf(float(bridge.get_frame_width()), 1.0)
	if bridge.has_method("get_frame_height"):
		frame.y = maxf(float(bridge.get_frame_height()), 1.0)
	var panel_top := frame.y   # a click on the main panel strip is a panel click, not a world click
	var left_w := frame.x
	var right_x := 0.0
	if bridge.has_method("get_left_panel_rect"):
		var lr: Rect2 = bridge.get_left_panel_rect()
		if lr.size.y > 0 and lr.size.y < frame.y:
			panel_top = lr.size.y
		if lr.size.x > 0:
			left_w = lr.size.x
	if bridge.has_method("get_right_panel_rect"):
		var rr: Rect2 = bridge.get_right_panel_rect()
		if rr.position.x < frame.x:
			right_x = rr.position.x
	var hero := _hero()
	var comp := _reachable_cells(solid, hero)
	# Cells a live monster (or a Town towner) stands on: the engine will not path there (IsTileOccupied)
	# and a click on one attacks instead of walking. The picker skips them; a monster that moves onto a
	# picked tile is the retry's job.
	var blocked := _monster_cells()
	var cam = view.camera
	var cam_pos: Vector2 = cam.position
	var cam_z: float = cam.zoom.x
	for r in range(2, 11):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				# only the current ring: keeps the list in the scan order below
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var tx: int = hero.x + dx
				var ty: int = hero.y + dy
				if tx < 0 or ty < 0 or tx >= 112 or ty >= 112:
					continue
				if comp[ty * 112 + tx] == 0:   # walkable but fenced off from the hero: the engine will not path there
					continue
				if blocked.has(Vector2i(tx, ty)):   # a monster or towner stands there: the click would attack, not walk
					continue
				if avoid.has(Vector2i(tx, ty)):   # a tile that already failed a click: try another
					continue
				var iso := Vector2(float(tx - ty) * 32.0, float(tx + ty) * 16.0)
				var d1: Vector2 = Vector2(bridge.map_world_to_screen(iso))
				if d1.x < 0 or d1.y < 0 or d1.x >= frame.x or d1.y >= panel_top:
					continue
				if side < 0 and d1.x >= left_w:
					continue
				if side > 0 and (d1.x < right_x or d1.x >= frame.x):
					continue
				var sp: Vector2 = (iso - cam_pos) * cam_z + vs * 0.5
				if _viewport_to_tile(sp, view) != Vector2i(tx, ty):   # the click would land on another tile: skip it
					continue
				return {"pt": sp, "tile": Vector2i(tx, ty), "ring": r, "engine": d1}   # rings are scanned nearest-first: the first hit is the pick
	return {}

# A BFS route over the probe's reachable grid (solidity 1/3, 4-connected — the same model the click
# picker uses) from `from` to `goal`, or to the reachable cell nearest `goal` when the goal itself is
# not in the component (a walled-off or solid trigger cell). Empty when `from` is not walkable.
# Straight-line chunks were the 2026-12-12 drive failure: a chunk that lands inside a building or wall
# has no path — FindPath may only step onto a non-walkable cell as the destination itself, so an
# enclosed destination exhausts the 300 A* nodes and returns nothing. The diagnostics proved it: the
# hero walked fine to verified nearby cells while the chunk stood still (all three blocked drives).
# Route waypoints are always cells the hero can stand on.
func _route_to(solid: PackedByteArray, from: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	if solid.size() < 112 * 112 or from.x < 0 or from.y < 0 or from.x >= 112 or from.y >= 112:
		return []
	var comp := _reachable_cells(solid, from)
	if comp[from.y * 112 + from.x] == 0:
		return []
	var prev := PackedInt32Array()
	prev.resize(112 * 112)
	prev.fill(-1)
	var queue: Array[Vector2i] = [from]
	prev[from.y * 112 + from.x] = from.y * 112 + from.x   # self-marker: the route reconstruction stops here
	var goal_ok := goal.x >= 0 and goal.y >= 0 and goal.x < 112 and goal.y < 112 and comp[goal.y * 112 + goal.x] == 1
	var end := -1
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		var ci: int = c.y * 112 + c.x
		if goal_ok and ci == goal.y * 112 + goal.x:
			end = ci
			break
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= 112 or n.y >= 112:
				continue
			var ni: int = n.y * 112 + n.x
			if prev[ni] != -1 or comp[ni] == 0:
				continue
			prev[ni] = ci
			queue.append(n)
	if end == -1:
		# the goal is not reachable: the nearest reachable cell (Manhattan) — the drive walks there and
		# the approach loop then tries the trigger's own cells
		var best_d := 2147483647
		for i in 112 * 112:
			if prev[i] == -1 or i == from.y * 112 + from.x:
				continue
			var dd := absi(i % 112 - goal.x) + absi(i / 112 - goal.y)
			if dd < best_d:
				best_d = dd
				end = i
	if end == -1:
		return []
	var route: Array[Vector2i] = []
	var cur := end
	while cur != from.y * 112 + from.x:
		route.push_front(Vector2i(cur % 112, cur / 112))
		cur = prev[cur]
	route.push_front(from)
	return route

# Lets the hero arrive: two steps take 0.8 s, so a new target every 0.8 s could stop him just before the stairs.
func _walk_onto(cell: Vector2i, level: int) -> void:
	bridge.walk_to_tile(cell.x, cell.y)
	for i in 15:
		await _wait(0.2)
		if bridge.get_current_level() != level or _hero() == cell:
			break
	await _wait(0.4)   # on the stairs' cell the level change begins with the next steps of the engine

func _drive_transition() -> bool:
	var trigs: Array = bridge.get_level_triggers()
	if trigs.is_empty():
		print("[SOAK] no level trigger here")
		return false
	var pt := _hero()
	var best = trigs[0]
	for t in trigs:
		if Vector2(int(t.x) - pt.x, int(t.y) - pt.y).length() < Vector2(int(best.x) - pt.x, int(best.y) - pt.y).length():
			best = t
	var goal := Vector2i(int(best.x), int(best.y))
	print("[SOAK] driving to trigger %s (msg %s) from %s; triggers: %s" % [goal, best.get("msg", "?"), pt, trigs])
	var lvl0: int = bridge.get_current_level()
	# Chunked walking along a BFS route (see _route_to): the engine plans only short routes —
	# FindPath gives up after MaxPathNodes (300) A* expansions and the reconstructed walkpath holds
	# MaxPathLength (25) steps (engine/path.cpp, engine/path.h; the original Diablo's limits). So
	# walk in <= 12-route-step chunks, advancing the chunk when the hero reaches it and re-issuing
	# only after ~3 s without movement. The old 4-tile hops re-issued every 0.12 s were failure mode
	# 1: OnWalk does ClrPlrPath + MakePlrPath per command, so every re-issue cancelled the route
	# mid-stride. Straight-line chunks were failure mode 2 (2026-12-12): one landing inside a
	# building or wall has no path at all, and the hero stood still while verified nearby cells
	# walked fine (the drive diagnostics said exactly that, on all three blocked saves).
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid() if bridge.has_method("get_dungeon_solidity_grid") else PackedByteArray()
	var route := _route_to(solid, _hero(), goal)
	if route.is_empty():
		print("[SOAK] no route: the hero's cell is not walkable on the bridge grid — drive skipped")
		return false
	var last := Vector2i(-999, -999)
	var stuck := 0
	var reissues := 0
	var route_i := mini(12, route.size() - 1)
	var chunk := route[route_i]
	print("[SOAK] route: %d cells, first chunk %s (goal %s)" % [route.size(), chunk, goal])
	bridge.walk_to_tile(chunk.x, chunk.y)   # not the mouse path: a world click with a held item would drop it
	for step in range(600):
		await _wait(0.12)
		if bridge.get_current_level() != lvl0:
			break
		var cur := _hero()
		if absi(cur.x - goal.x) <= 1 and absi(cur.y - goal.y) <= 1:
			print("[SOAK] at the trigger: %s" % cur)
			for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1)]:
				await _walk_onto(goal + o, lvl0)
				if bridge.get_current_level() != lvl0:
					break
			break
		if cur == last:
			stuck += 1
			if stuck % 25 == 0:
				if reissues >= 4:
					print("[SOAK] walk blocked at %s: no path toward %s" % [cur, goal])
					await _diagnose_blocked(cur, goal)
					break
				reissues += 1
				bridge.walk_to_tile(chunk.x, chunk.y)
		else:
			stuck = 0
			reissues = 0
			last = cur
			# the hero is moving: when it reaches the chunk, advance 12 route steps along it
			if absi(cur.x - chunk.x) <= 2 and absi(cur.y - chunk.y) <= 2:
				var next_i := route_i + 12
				if next_i >= route.size():
					next_i = route.size() - 1
				if next_i == route_i:
					# at the route's end and the goal is not within 1: the trigger cell itself is not
					# reachable (walled off, solid, or behind a door the engine will not path through) —
					# try the trigger's own cells once, then stop
					print("[SOAK] route ended at %s; goal %s not reachable — trying the trigger cells" % [cur, goal])
					for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1)]:
						await _walk_onto(goal + o, lvl0)
						if bridge.get_current_level() != lvl0:
							break
					break
				route_i = next_i
				chunk = route[route_i]
				if chunk != cur:
					bridge.walk_to_tile(chunk.x, chunk.y)
	print("[SOAK] walk ended at %s" % _hero())
	for i in range(80):
		await _wait(0.1)
		if bridge.is_game_running() and bridge.get_current_level() != lvl0 and bridge.get_hud_state_hashes().size() == 6:
			break
	return bridge.get_current_level() != lvl0

# When the drive gives up: can the hero walk at all? A short walk command to a verified reachable
# cell tells "no path to the chunk" (the engine's limits: 25 walkpath steps, 300 A* nodes, closed
# doors, towners and monsters block PosOkPlayer) apart from "walk commands ignored" (a dead hero,
# a stuck state). With a held item, one drop-and-retry separates the item from the state.
func _diagnose_blocked(cur: Vector2i, goal: Vector2i) -> void:
	var held := bool(bridge.has_held_item()) if bridge.has_method("has_held_item") else false
	var hp: int = int(bridge.get_player_hp()) if bridge.has_method("get_player_hp") else -1
	var hp_max: int = int(bridge.get_player_max_hp()) if bridge.has_method("get_player_max_hp") else -1
	print("[SOAK] drive diagnostic: hero %s hp=%s/%s held=%s; stuck toward %s" % [cur, hp, hp_max, held, goal])
	if hp == 0:
		print("[SOAK] drive diagnostic: the hero is dead — walk commands are ignored; the click tests above ran against a dying hero")
		return
	var vs: Vector2 = ctrl.native_25d_instance.get_viewport().get_visible_rect().size
	var pick := _walk_target_screen(0, vs, [])
	var d := goal - cur
	var dist := maxf(1.0, Vector2(d).length())
	var near_t: Vector2i = pick.get("tile", cur + Vector2i((Vector2(d) * (5.0 / dist)).round()))
	var pre := _hero()
	bridge.walk_to_tile(near_t.x, near_t.y)
	await _wait(2.5)
	var moved := _hero() != pre
	print("[SOAK] drive diagnostic: walk_to_tile %s (%s): moved=%s" % [near_t,
		"verified reachable cell" if pick.has("tile") else "5 steps toward the goal", moved])
	if moved:
		print("[SOAK] drive diagnostic: the hero walks — the chunk had no path (engine pathfinding limits, doors, towners or monsters)")
	elif held and bridge.has_method("drop_held_item"):
		bridge.drop_held_item()
		await _wait(0.5)
		bridge.walk_to_tile(near_t.x, near_t.y)
		await _wait(2.5)
		print("[SOAK] drive diagnostic: after dropping the held item: moved=%s" % (_hero() != pre))
	else:
		print("[SOAK] drive diagnostic: walk commands are ignored with a clean state — hero state, not pathfinding")

func _click_screen(pos: Vector2, tag: String = "") -> void:
	var view = ctrl.native_25d_instance
	if tag != "" and view != null and view.camera != null and bridge != null:
		# the engine coordinates this click maps to, through the same chain handle_input() uses
		var d1: Vector2 = Vector2.ZERO
		if bridge.has_method("map_world_to_screen"):
			d1 = Vector2(bridge.map_world_to_screen(view.get_world_mouse_position(pos)))
		print("[SOAK] click %s: viewport %s -> engine %s (cursor=%s held=%s spell=%s)" % [tag, pos, d1,
			bridge.get_cursor_id() if bridge.has_method("get_cursor_id") else -1,
			bridge.has_held_item() if bridge.has_method("has_held_item") else false,
			bridge.get_player_spell() if bridge.has_method("get_player_spell") else -1])
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		view.handle_input(ev)
		await _wait(0.05)

func _run() -> void:
	while ctrl.diablo_bridge == null or not ctrl.diablo_bridge.is_engine_ready():
		await process_frame
	bridge = ctrl.diablo_bridge
	for idx in saves:
		print("[SOAK] ---- save %d" % idx)
		if not await _launch(idx):
			_ok("save %d starts" % idx, false)
			continue
		await _wait(4.0)
		print("[SOAK] save %d level=%d dtype=%d" % [idx, bridge.get_current_level(), bridge.get_dungeon_type()])
		var hashes: PackedInt64Array = bridge.get_hud_state_hashes()
		_ok("hashes readable (6)", hashes.size() == 6)

		# character + inventory together; the engine's view mapping must not move
		var probe := Vector2(40.0, 40.0)
		var before: Vector2 = Vector2(bridge.map_world_to_screen(probe)) if bridge.has_method("map_world_to_screen") else Vector2.ZERO
		bridge.set_ui_panels(1, 1)
		await _wait(0.6)
		_ok("set_ui_panels(1,1) -> get_ui_panels (1,1)", bridge.get_ui_panels() == Vector2i(1, 1))
		var after: Vector2 = Vector2(bridge.map_world_to_screen(probe)) if bridge.has_method("map_world_to_screen") else Vector2.ZERO
		_ok("view does not move when panels open (%s -> %s)" % [before, after], before == after)
		var h2: PackedInt64Array = bridge.get_hud_state_hashes()
		_ok("panels alone do not change the inventory hash", h2.size() == 6 and h2[0] == hashes[0])

		# a world click on the left of the screen (inside the engine's invisible left panel) still walks;
		# baseline first with the panels closed, so a blocked tile is not mistaken for a swallowed click.
		# vs is the view's own viewport size: handle_input() -> get_world_mouse_position() consumes click
		# positions in that space, and the grid targets are computed in it too.
		var view = ctrl.native_25d_instance
		var vs: Vector2 = view.get_viewport().get_visible_rect().size
		print("[SOAK] save %d click phase: viewport %s modal=%s text_input=%s hero=%s" % [idx, vs,
			bridge.is_modal_active() if bridge.has_method("is_modal_active") else "?",
			bridge.is_text_input_active() if bridge.has_method("is_text_input_active") else "?", _hero()])
		print("[SOAK] save %d state: cursor=%s spell=%s/%s held=%s hp=%s/%s ui_panel=%s left_rect=%s right_rect=%s" % [idx,
			bridge.get_cursor_id() if bridge.has_method("get_cursor_id") else -1,
			bridge.get_player_spell() if bridge.has_method("get_player_spell") else -1,
			bridge.get_player_spell_type() if bridge.has_method("get_player_spell_type") else -1,
			bridge.has_held_item() if bridge.has_method("has_held_item") else false,
			bridge.get_player_hp() if bridge.has_method("get_player_hp") else -1,
			bridge.get_player_max_hp() if bridge.has_method("get_player_max_hp") else -1,
			bridge.get_active_ui_panel() if bridge.has_method("get_active_ui_panel") else -1,
			bridge.get_left_panel_rect() if bridge.has_method("get_left_panel_rect") else "?",
			bridge.get_right_panel_rect() if bridge.has_method("get_right_panel_rect") else "?"])
		# A save can load with a spell readied (_pRSpell != Null): every left click then casts it instead of
		# walking (save 0 on 2026-12-11 had spell 46 readied and no click ever moved the hero). The click
		# tests need the neutral hand; select_spell(0, 0) readies nothing (SpellID::Null = 0).
		var spell0: int = int(bridge.get_player_spell()) if bridge.has_method("get_player_spell") else 0
		if spell0 != 0 and bridge.has_method("select_spell"):
			bridge.select_spell(0, 0)
			await _wait(0.4)
			print("[SOAK] save %d cleared the readied spell %d before the click tests" % [idx, spell0])
		# A quiet corner for the click tests: Cathedral monsters chip a low-hp hero down while the
		# probe stands still for ~40 s (save 3 on 2026-12-12: the hero died at (82,65), hp 0/52, and
		# every world click after that failed against a corpse). With a live hostile monster within
		# 6 tiles, walk the hero to the reachable cell farthest from the monsters, <= 12 steps away —
		# one engine command. Town towner cells are not threats: hostile_only skips them.
		var threats := _monster_cells(true)
		if not threats.is_empty():
			var h0 := _hero()
			var nearest_threat := 999999
			for tc: Vector2i in threats.keys():
				nearest_threat = mini(nearest_threat, maxi(absi(tc.x - h0.x), absi(tc.y - h0.y)))
			if nearest_threat <= 6:
				var solid0: PackedByteArray = bridge.get_dungeon_solidity_grid() if bridge.has_method("get_dungeon_solidity_grid") else PackedByteArray()
				var safe := Vector2i(-999, -999)
				var safe_score := nearest_threat   # only move to a cell farther from the monsters than here
				if solid0.size() >= 112 * 112:
					var comp0 := _reachable_cells(solid0, h0)
					for r in range(1, 13):
						for dy in range(-r, r + 1):
							for dx in range(-r, r + 1):
								if maxi(absi(dx), absi(dy)) != r:
									continue
								var c := Vector2i(h0.x + dx, h0.y + dy)
								if c.x < 0 or c.y < 0 or c.x >= 112 or c.y >= 112 or comp0[c.y * 112 + c.x] == 0:
									continue
								var md := 999999
								for tc: Vector2i in threats.keys():
									md = mini(md, maxi(absi(tc.x - c.x), absi(tc.y - c.y)))
								if md > safe_score:
									safe_score = md
									safe = c
				if safe.x > -900:
					print("[SOAK] save %d: monsters within %d tiles — walking the hero to the quiet cell %s (min monster distance %d)" % [idx, nearest_threat, safe, safe_score])
					bridge.walk_to_tile(safe.x, safe.y)
					await _wait(3.0)
					await _settle_hero()
		bridge.set_ui_panels(0, 0)
		await _wait(0.4)
		await _settle_hero()
		var start := _hero()
		var left_pt := Vector2.ZERO
		var how := "no click moved the hero"
		var avoid: Array = []
		var grid_fails := 0
		var click_no := 0
		for cand in [Vector2(0.22, 0.45), Vector2(0.25, 0.3), Vector2(0.25, 0.62), Vector2(0.3, 0.4), Vector2(0.3, 0.55), Vector2(0.18, 0.5)]:
			var tgt := Vector2.ZERO
			var desc := ""
			if grid_fails < 3:   # up to 3 reachable walkable tiles first; then the old fixed fractions
				var pick := _walk_target_screen(0, vs, avoid)   # any side: the baseline only proves a world click walks
				if pick.has("pt"):
					tgt = pick["pt"]
					desc = "grid tile %s ring %d engine %s" % [pick["tile"], pick["ring"], pick["engine"]]
					avoid.append(pick["tile"])
					grid_fails += 1
			if tgt == Vector2.ZERO:
				tgt = Vector2(vs.x * cand.x, vs.y * cand.y)
				desc = (desc + " did not walk; " if desc != "" else "") + "fixed %s" % [cand]
			start = _hero()
			click_no += 1
			await _click_screen(tgt, "baseline-%d %s" % [click_no, desc])
			await _wait(1.5)
			if _hero() != start:
				left_pt = tgt
				how = desc + ", walked %s -> %s" % [start, _hero()]
				# walk back toward the middle so the same click has room to move again: a grid pick
				# (verified walkable and unoccupied). The old mirrored screen fraction landed on the
				# engine's main panel strip at save 3 (engine (438, 390), y >= 352): a panel click,
				# not a world walk, and its residual momentum then faked the next test's PASS.
				var back := _walk_target_screen(0, vs, avoid)
				var back_pt: Vector2 = back.get("pt", Vector2(vs.x - tgt.x, vs.y - tgt.y))
				await _click_screen(back_pt, "baseline-back %s" % ("grid tile %s" % back["tile"] if back.has("tile") else "mirrored fraction"))
				await _wait(1.5)
				break
		_ok_or_skip("baseline: a left-side world click walks with panels closed (%s)" % how, left_pt != Vector2.ZERO, _hero_dead())
		if left_pt == Vector2.ZERO:
			# isolation: the engine walks to a tile when asked through the action queue even though the
			# clicks above did not move the hero — tells a swallowed click from an unwalkable target
			var pick_dbg := _walk_target_screen(0, vs, avoid)
			if pick_dbg.has("tile"):
				var t: Vector2i = pick_dbg["tile"]
				var pre := _hero()
				bridge.walk_to_tile(t.x, t.y)
				await _wait(2.5)
				print("[SOAK] isolation: walk_to_tile %s moved the hero %s -> %s" % [t, pre, _hero()])
		bridge.set_ui_panels(1, 1)
		await _wait(0.4)
		await _settle_hero()
		# The engine's invisible panel rectangles with the panels open: R-5 made clicks there pass
		# through to the world. Up to 3 picks/clicks per side: a pick the engine will not walk to costs
		# one attempt (save 3 on 2026-12-12 failed its right-panel test twice on a tile a monster stood
		# on; the picker now skips monster cells, so retries cover monsters that moved in after the
		# pick). When no reachable target exists on the asked side (save 0's hero was fenced in away
		# from every left-panel-area cell), the other side proves the same pass-through; with no target
		# anywhere, the click that walked in the baseline phase is the last resort (left) / a fixed
		# right-of-screen fraction (right).
		var side_l := -1
		var pick_l := _walk_target_screen(side_l, vs, avoid)
		if not pick_l.has("pt"):
			side_l = 1
			pick_l = _walk_target_screen(side_l, vs, avoid)
		var lside := "left" if side_l < 0 else "right"
		var tried_l: Array = avoid.duplicate()
		var left2 := left_pt
		var ldesc := "baseline point (no grid target here)"
		if pick_l.has("pt"):
			tried_l.append(pick_l["tile"])
			left2 = pick_l["pt"]
			ldesc = "%s-panel tile %s engine %s" % [lside, pick_l["tile"], pick_l["engine"]]
		var l_moved := false
		var l_start := _hero()
		for attempt in range(3):
			if attempt > 0:
				if not pick_l.has("pt"):
					break   # the baseline-point click is the one chance when no grid target exists
				var next_l := _walk_target_screen(side_l, vs, tried_l)
				if not next_l.has("pt"):
					break
				pick_l = next_l
				tried_l.append(pick_l["tile"])
				left2 = pick_l["pt"]
				ldesc = "%s-panel tile %s engine %s (retry)" % [lside, pick_l["tile"], pick_l["engine"]]
				l_start = _hero()
			await _click_screen(left2, "panels-left %s" % ldesc)
			await _wait(1.5)
			if _hero() != l_start:
				l_moved = true
				break
		_ok_or_skip("world click in the %s panel area walks with both panels open (%s -> %s, %s)" % [lside, l_start, _hero(), ldesc], l_moved, _hero_dead())
		await _settle_hero()
		var side_r := 1
		var pick_r := _walk_target_screen(side_r, vs, avoid)
		if not pick_r.has("pt"):
			side_r = -1
			pick_r = _walk_target_screen(side_r, vs, avoid)
		var rside := "right" if side_r > 0 else "left"
		var tried_r: Array = avoid.duplicate()
		var right2 := Vector2(vs.x * 0.78, vs.y * 0.55)
		var rdesc := "fixed (0.78, 0.55) (no grid target here)"
		if pick_r.has("pt"):
			tried_r.append(pick_r["tile"])
			right2 = pick_r["pt"]
			rdesc = "%s-panel tile %s engine %s" % [rside, pick_r["tile"], pick_r["engine"]]
		var r_moved := false
		var r_start := _hero()
		for attempt in range(3):
			if attempt > 0:
				if not pick_r.has("pt"):
					break
				var next_r := _walk_target_screen(side_r, vs, tried_r)
				if not next_r.has("pt"):
					break
				pick_r = next_r
				tried_r.append(pick_r["tile"])
				right2 = pick_r["pt"]
				rdesc = "%s-panel tile %s engine %s (retry)" % [rside, pick_r["tile"], pick_r["engine"]]
				r_start = _hero()
			await _click_screen(right2, "panels-right %s" % rdesc)
			await _wait(1.5)
			if _hero() != r_start:
				r_moved = true
				break
		_ok_or_skip("world click in the %s panel area walks with both panels open (%s -> %s, %s)" % [rside, r_start, _hero(), rdesc], r_moved, _hero_dead())

		await _settle_hero()   # this click can take the stairs too
		# pick up a backpack item, change level holding it, both panels open
		var picked := false
		var inv_hash: PackedInt64Array = bridge.get_hud_state_hashes()
		for it in bridge.get_player_backpack():
			bridge.click_inventory_slot(1, int(it.cell_x) + 10 * int(it.cell_y), false, false)
			await _wait(0.5)
			picked = bridge.has_held_item()
			break
		print("[SOAK] holding an item: %s" % picked)
		if picked:
			var h3: PackedInt64Array = bridge.get_hud_state_hashes()
			_ok("picking up changes the inventory hash", h3.size() == 6 and h3[0] != inv_hash[0])
		var lvl0: int = bridge.get_current_level()
		var moved := await _drive_transition()
		print("[SOAK] transition %d -> %d (%s), running=%s" % [lvl0, bridge.get_current_level(), moved, bridge.is_game_running()])
		_ok("game still running after the level change", bridge.is_game_running())
		_ok("hashes readable after the level change", bridge.get_hud_state_hashes().size() == 6)
		print("[SOAK] panels after level change: %s, holding: %s" % [bridge.get_ui_panels(), bridge.has_held_item()])
		# put a held item back (closing the inventory drops it on the floor; do it explicitly here)
		bridge.set_ui_panels(0, 0)
		await _wait(0.6)
		_ok("closing both -> (0,0)", bridge.get_ui_panels() == Vector2i(0, 0))
		_ok("closing the inventory leaves no held item", not bridge.has_held_item())

		# spellbook left + inventory right, then Legacy: the panels stay
		bridge.set_ui_panels(3, 1)
		await _wait(0.6)
		_ok("spellbook + inventory together (3,1)", bridge.get_ui_panels() == Vector2i(3, 1))
		for look in ["Legacy", "Definitive Edition"]:   # G twice: the look changes, the panels and the HUD stay
			_ok("G switches to %s" % look, ctrl.toggle_graphics_style() == look)
			await _wait(2.0)
			_ok("%s keeps the open panels (3,1)" % look, bridge.get_ui_panels() == Vector2i(3, 1))
			_ok("%s keeps the HUD" % look, ctrl.hud != null and ctrl.hud.visible)
		bridge.set_ui_panels(0, 0)
		await _wait(0.5)
	print("[SOAK] done fails=%d" % fails)
	quit(1 if fails > 0 else 0)
