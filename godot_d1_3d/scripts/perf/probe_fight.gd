extends SceneTree

## Plan item 99: what a crowd with many spells costs. Run through scripts/probe_fight.sh (a temp copy of one test hero, private
## screen, the phone's renderer and resolution). A real game: the engine puts FIGHT_MONSTERS monsters round the hero, the hero
## casts without a pause. Three parts, one [FIGHT] line each: quiet, crowd, spells; then what the view's script spent its time on.
##   FIGHT_LONG=8    and the eight worst frames of each part, by the processor's work and by the graphics chip's: what was
##                   more in them than in the middle one. An average hides the single late frame a player sees.
##   FIGHT_WALK=1    and first a part of walking alone, round the level from where the hero stands
##   FIGHT_QUALITY=2 at the phone's Low (quality_level.gd), the 3D picture at half the screen's resolution
##   FIGHT_WARLOCK=1 a new Warlock of level 50 instead of the saved hero, with his own demon and three bound ones, casting his
##                   own spells, on the level FIGHT_LEVEL (13)
##   FIGHT_SPLIT=1   then goes on casting and leaves one thing out after the other, a second each, to see what each costs

const SPELLS := [14, 12, 6, 18]     # Chain Lightning, Fireball, Fire Wall, Nova
const FrameClock = preload("res://scripts/platform/frame_clock.gd")
const GOD := 4
const SPAWN := 16
const FILL := 17
const SPELL_LEVEL := 18
const CAST_S := 0.3
const WARLOCK := 6
const HIS_SPELLS := [53, 54, 16, 55] # Blood Arrow, Drain Life, Doom Serpents, Demonic Fury
const BIND := 52
const HERO_LEVEL := 19
const LEARN := 24
const SPAWN_TYPE := 27
const WEAK_GOAT := 34 + 1000 + 1000000

var game
var bridge
var view
var _part := ""
var _views: Array[Viewport] = []
var _rows := {}                      # name -> values of this part
var _frames: Array[Dictionary] = []  # the same, frame by frame, for FIGHT_LONG
var _now := {}
var _cast := ""
var _off := ""
var _next_cast := 0.0
var _clock := 0.0
var _casts := 0
var _spells := SPELLS


func _initialize() -> void:
	game = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(game)
	_run()


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _run() -> void:
	await process_frame
	bridge = game.diablo_bridge
	var slot := int(OS.get_environment("FIGHT_SLOT"))
	await _until(func(): return bridge.is_engine_ready(), 30.0)
	bridge.menu_select_single_player()
	await _wait(1.0)
	var warlock := OS.get_environment("FIGHT_WARLOCK") == "1"
	if warlock:
		await _launch_warlock()
	else:
		bridge.launch_hero_game(slot, 0, true)
	if not await _until(func(): return bridge.is_game_running() and game.native_25d_instance != null, 30.0):
		return _end("the game did not start")
	view = game.native_25d_instance
	if not await _until(func(): return _layer() != null and _layer().rehearsed, 40.0):
		return _end("no Definitive picture came")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(OS.get_environment("FIGHT_FPS"))
	var level := int(OS.get_environment("FIGHT_QUALITY"))
	preload("res://scripts/platform/quality_level.gd").forced = level
	_layer().set_render_scale(0.7 if level == 0 else 0.5)
	if warlock:
		await _bind_three()
	bridge.dev_debug_command(GOD, 0)
	bridge.dev_debug_command(SPELL_LEVEL, 10)
	for i in _spells.size():
		bridge.bind_spell_hotkey(_spells[i], 1, i)
	await _wait(1.0)
	_collect_views()
	await _picture("_quiet")
	await _measure("quiet", 5.0)
	if OS.get_environment("FIGHT_WALK") == "1":
		_walk()
		await _measure("walk", 12.0)
		print("[FIGHT]        walked by %s" % " ".join(walked.keys().map(func(c): return "%d,%d" % [c.x, c.y])))
		_walking = false
		await _picture("_walk")
	var types := {}
	for m in bridge.get_active_monsters_data():
		if m["name"] != "Golem" and not m["is_own"]:          # the hero's own, not one to call up
			types[int(m["type"])] = true
	var n := int(OS.get_environment("FIGHT_MONSTERS"))
	for t: int in types:
		bridge.dev_debug_command(SPAWN, t + 1000 * ceili(float(n) / types.size()))
	await _wait(2.0)
	await _measure("crowd", 6.0)
	await _picture("_crowd")
	_part = "warm"
	await _wait(2.0)
	await _measure("spells", 12.0)
	if OS.get_environment("FIGHT_SPLIT") == "1":
		await _split()
	_part = "spells"
	await _picture("")
	_end("")


func _launch_warlock() -> void:
	_spells = HIS_SPELLS
	bridge.create_hero("Probe", WARLOCK)
	var his := func() -> Array: return bridge.get_hero_list().filter(func(h): return h["name"] == "Probe")
	await _until(func(): return not his.call().is_empty(), 10.0)
	bridge.launch_hero_game(int(his.call()[0]["save_num"]), 0, false)
	await _until(func(): return bridge.is_game_running() and not bridge.is_level_loading(), 30.0)
	await _wait(1.0)
	bridge.dev_debug_command(HERO_LEVEL, 50)
	for spell in HIS_SPELLS:
		bridge.dev_debug_command(LEARN, spell * 100 + 10)
	var level := OS.get_environment("FIGHT_LEVEL")
	bridge.dev_warp_to_level(int(level) if level != "" else 13)
	await _until(func(): return bridge.get_current_level() != 0 and not bridge.is_level_loading(), 30.0)


# Before he cannot die: while that is on, one blow of his own demon kills what he is after.
func _bind_three() -> void:
	bridge.bind_spell_hotkey(BIND, 0, 0)
	for n in 40:
		var bound: Array = bridge.get_pact_state()["bound"]
		if bound.size() >= 3:
			break
		bridge.dev_debug_command(FILL, 0)
		var goats: Array = bridge.get_active_monsters_data().filter(func(m): return m["is_alive"] and int(m["type"]) == WEAK_GOAT % 1000 and not bound.has(m["id"]))
		if goats.is_empty():
			bridge.dev_debug_command(SPAWN_TYPE, WEAK_GOAT)
		else:
			bridge.cast_at_cell(0, Vector2i(roundi(goats[0]["pos_x"]), roundi(goats[0]["pos_y"])))
		await _wait(0.6)
	print("[FIGHT] his demons: %s" % bridge.get_pact_state())


# To one far place after the other. The engine plans short ways only, so the next is some ten steps off.
var _walking := false
var walked := {}   # the places the hero was sent to

func _walk() -> void:
	_walking = true
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var been := {}
	walked = been
	while _walking:
		var from := Vector2i(bridge.get_player_tile_pos())
		var steps := {from: 0}
		var queue: Array[Vector2i] = [from]
		var goal := from
		var fresh := -1
		while not queue.is_empty():
			var c: Vector2i = queue.pop_front()
			if steps[c] >= 9:
				var alone := 99
				for b: Vector2i in been:
					alone = mini(alone, maxi(absi(b.x - c.x), absi(b.y - c.y)))
				if alone > fresh:
					fresh = alone
					goal = c
			if steps[c] < 11:
				for o: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
					var n := c + o
					if not steps.has(n) and n.x > 0 and n.y > 0 and n.x < 111 and n.y < 111 and solid[n.y * 112 + n.x] == 1:
						steps[n] = steps[c] + 1
						queue.append(n)
		been[from] = true
		been[goal] = true
		bridge.walk_to_tile(goal.x, goal.y)
		for i in 25:
			await _wait(0.1)
			var at := Vector2i(bridge.get_player_tile_pos())
			if maxi(absi(at.x - goal.x), absi(at.y - goal.y)) <= 1:
				break


# FIGHT_SHOT=<file>.png: the crowd in <file>_crowd.png, the spells in <file>.png.
func _picture(which: String) -> void:
	var shot := OS.get_environment("FIGHT_SHOT")
	if shot != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shot.trim_suffix(".png") + which + ".png")


func _end(why: String) -> void:
	print("[FIGHT] %s" % ("done" if why.is_empty() else "FAIL: " + why))
	quit(0 if why.is_empty() else 1)


func _layer():
	return view.get("remake_dungeon_layer") if view != null and is_instance_valid(view.get("remake_dungeon_layer")) else null


func _collect_views() -> void:
	_views = [root]
	for v in root.find_children("*", "SubViewport", true, false):
		_views.append(v)
	for v in _views:
		RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)
	FrameClock.shared().watch(_views)


func _measure(part: String, seconds: float) -> void:
	_rows.clear()
	_frames.clear()
	_part = part
	await _wait(seconds)
	_part = ""
	_worst(int(OS.get_environment("FIGHT_LONG")))
	var f: Array = _rows["frame"]
	f.sort()
	var line := "[FIGHT] %-6s frames=%d avg=%.2f p95=%.2f p99=%.2f max=%.1f" % [part, f.size(), _avg("frame"), f[int(f.size() * 0.95)], f[int(f.size() * 0.99)], f[-1]]
	for k: String in ["script", "render_cpu", "gpu"]:
		line += " | %s %.2f" % [k, _avg(k)]
	for k: String in ["draws", "monsters", "missiles", "effects", "lights", "corpses", "items", "nodes"]:
		line += " | %s %.0f" % [k, _avg(k)]
	print(line)
	var parts := PackedStringArray()
	for k: String in _rows:
		if k.begins_with("s_") and _avg(k) >= 0.02:
			parts.append("%s %.2f" % [k.substr(2), _avg(k)])
	print("[FIGHT]        script: " + ", ".join(parts))
	var own: Array = []
	for i in f.size():
		own.append(_rows["script"][i] + _rows["render_cpu"][i] + _rows["gpu"][i])
	var mean: float = own.reduce(func(a, b): return a + b, 0.0) / own.size()
	own.sort()
	print("[FIGHT]        a frame's own work (script, renderer, chip): avg=%.2f p99=%.2f max=%.2f, over twice the average: %d%s" % [mean, own[int(own.size() * 0.99)], own[-1],
			own.filter(func(v): return v > mean * 2.0).size(), ", still pieces %d" % _layer().still.made if _layer().get("still") != null else ""])
	parts.clear()
	for k: String in _rows:
		if k.begins_with("g_") and _avg(k) >= 0.02:
			parts.append("%s %.2f" % [k.substr(2), _avg(k)])
	print("[FIGHT]        gpu: " + ", ".join(parts))


# The worst frames, each beside the middle of all.
func _worst(n: int) -> void:
	if n <= 0:
		return
	var middle := {}
	for k: String in _rows:
		var all: Array = _rows[k].duplicate()
		all.sort()
		middle[k] = all[all.size() / 2]
	for by: String in ["work", "gpu"]:
		if not middle.has(by):
			continue
		_frames.sort_custom(func(a, b): return a[by] > b[by])
		for f in _frames.slice(0, n):
			var more := []
			for k: String in f:
				if k is String and middle.has(k) and not k in ["frame", "draws", "monsters", "missiles", "effects", "lights", "corpses", "items", "nodes"] and absf(f[k] - middle[k]) >= 0.15:
					more.append([f[k] - middle[k], k])
			more.sort_custom(func(a, b): return a[0] > b[0])
			print("[FIGHT]   long by %-4s at %6.2f s: %s %.1f (middle %.1f) %s| %s | %s" % [by, f["at"], by, f[by], middle[by], "cast %s " % f["cast"] if f["cast"] != "" else "",
				", ".join(more.map(func(m): return "%s %+.1f" % [m[1], m[0]])),
				", ".join(["draws", "monsters", "missiles", "effects", "lights", "corpses", "items", "nodes"].map(func(k): return "%s %d (%+d)" % [k, f[k], f[k] - f["before_" + k]]))])


const PIECES := ["", "lights", "torches", "shadows", "glow", "figures", "effects", "depth", "still", "smoothing", "pixels"]

# FIGHT_PIECES=still,pixels: only those, beside the whole
func _pieces() -> Array:
	var only := OS.get_environment("FIGHT_PIECES")
	return PIECES if only == "" else [""] + Array(only.split(","))


func _split() -> void:
	var sums := {}
	for turn in 3:
		for piece: String in _pieces():
			_off = piece
			_part = "warm"
			await _wait(0.35)
			_rows.clear()
			_part = "spells"
			await _wait(1.0)
			_part = ""
			for k: String in ["frame", "script", "render_cpu", "gpu", "draws"]:
				var key: String = piece + k
				sums[key] = float(sums.get(key, 0.0)) + _avg(k) / 3.0
			_put_back()
	for piece: String in _pieces():
		print("[FIGHT] without %-8s frame %.2f script %.2f render_cpu %.2f gpu %.2f draws %.0f" % [piece if piece != "" else "nothing",
				sums[piece + "frame"], sums[piece + "script"], sums[piece + "render_cpu"], sums[piece + "gpu"], sums[piece + "draws"]])


func _avg(k: String) -> float:
	var sum := 0.0
	for v: float in _rows.get(k, []):
		sum += v
	return sum / maxi((_rows.get(k, []) as Array).size(), 1)


func _note(k: String, v: float) -> void:
	if not _rows.has(k):
		_rows[k] = []
	_rows[k].append(v)
	_now[k] = v


# FIGHT_LONG: every script's own _process, called from here with a clock beside it: who had the long frame.
var _mine: Array[Node] = []
var _spent := {}

func _call_nodes(delta: float) -> void:
	_spent.clear()
	for n in root.find_children("*", "", true, false):
		if n.is_processing() and n.get_script() != null and n.has_method("_process") and n.name != "FrameEnd":
			n.set_process(false)
			_mine.append(n)
	for n in _mine:
		if is_instance_valid(n) and n.is_inside_tree() and n.can_process():
			var since := Time.get_ticks_usec()
			n._process(delta)
			var who: String = "n_" + (n.get_script().resource_path.get_file().get_basename() if n.get_script().resource_path != "" else str(n.name))
			_spent[who] = float(_spent.get(who, 0.0)) + (Time.get_ticks_usec() - since) / 1000.0


func _process(delta: float) -> bool:
	if int(OS.get_environment("FIGHT_LONG")) > 0 and view != null and _views.size() > 0:
		_call_nodes(delta)
	if _part.is_empty():
		return false
	_clock += delta
	if _part in ["spells", "warm"] and _clock >= _next_cast:
		_next_cast = _clock + CAST_S
		_casts += 1
		bridge.cast_at_nearest(_casts % _spells.size())
		_cast = str(_spells[_casts % _spells.size()])
		if _casts % 4 == 0:
			bridge.dev_debug_command(FILL, 0)
	var layer = _layer()
	_leave_out(layer)
	if _part == "warm":
		return false
	var last := _now
	_now = {"at": _clock, "cast": _cast}
	_cast = ""
	for k: String in last:
		if k in ["draws", "monsters", "missiles", "effects", "lights", "corpses", "items", "nodes"]:
			_now["before_" + k] = last[k]
	_note("frame", delta * 1000.0)
	var work := 0.0
	for who: String in _spent:
		_note(who, _spent[who])
		work += _spent[who]
	if not _spent.is_empty():
		_note("work", work)
	_note("script", view.perf_process_usec / 1000.0)
	for i in view.PERF_SECTIONS.size():
		_note("s_" + view.PERF_SECTIONS[i], view.perf_section_usec[i] / 1000.0)
	var gpu := 0.0
	var cpu := RenderingServer.get_frame_setup_time_cpu()
	for v in _views:
		var g := RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid())
		_note("g_" + str(v.name), g)
		gpu += g
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(v.get_viewport_rid())
	_note("gpu", gpu)
	_note("render_cpu", cpu)
	_note("draws", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_note("nodes", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_note("monsters", layer.monster_host.figures.size())
	_note("missiles", bridge.get_active_missiles().size())
	_note("effects", layer.fx_host.effects.size())
	_note("lights", layer.fx_host.lit_count())
	_note("corpses", layer.monster_host.corpses.size())
	_note("items", view.item_nodes.size())
	if _now.size() > 0 and last.has("draws"):
		_frames.append(_now)
	return false


var _hidden: Array = []      # [object, property, value before]

func _hide(o: Object, property: String, value: Variant) -> void:
	if o != null and o.get(property) != value:
		_hidden.append([o, property, o.get(property)])
		o.set(property, value)


func _put_back() -> void:
	for h in _hidden:
		if is_instance_valid(h[0]):
			h[0].set(h[1], h[2])
	_hidden.clear()
	_off = ""


func _leave_out(layer) -> void:
	match _off:
		"lights":
			_hide(layer.fx_host, "most_lights", 0)
		"torches":
			for l in layer.torch_lights():
				_hide(l, "visible", false)
		"glow":
			for e in layer.world.find_children("*", "WorldEnvironment", false, false):
				_hide(e.environment, "glow_enabled", false)
		"shadows":
			for l in layer.torch_lights() + [layer.lantern]:
				_hide(l, "shadow_enabled", false)
		"figures":
			_hide(layer.monster_host, "visible", false)
		"effects":
			_hide(layer.fx_host, "visible", false)
		"depth":
			_hide(layer.depth_viewport, "render_target_update_mode", SubViewport.UPDATE_DISABLED)
		"still":   # what never moves: floor, walls, columns, things that stand
			_hide(layer.level_root, "visible", false)
			_hide(layer.set_piece_root, "visible", false)
			_hide(layer.still, "visible", false)
		"smoothing":
			_hide(layer.viewport, "msaa_3d", Viewport.MSAA_DISABLED)
			_hide(layer.viewport, "screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED)
		"pixels":   # half of the screen's resolution each way instead of 0.7
			_hide(layer.viewport, "scaling_3d_scale", 0.5 / float(preload("res://scripts/platform/quality_level.gd").value(&"picture")))
