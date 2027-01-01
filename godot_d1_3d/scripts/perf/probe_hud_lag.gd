extends SceneTree

# R-5 HUD lag probe (plan 2026-12-06-r5-new-hud.md, Tasks 1 and 8). Run through scripts/probe_hud_lag.sh
# (engine libraries, save backup/restore, xvfb at 1920x1080, V-Sync off, no fps cap).
#
# Loads a Town save, then for each look (Legacy, Definitive) runs the scenarios
#   (dev env: PROBE_STYLE=definitive, PROBE_IDLE_ONLY=1, PROBE_ANY_LEVEL=1 allows a dungeon save, PROBE_WARP=<level> with
#   D1DE_DEV_WARP=1 warps there first; PROBE_RES=WxH in the .sh)
#   idle_closed  PROBE_SECS s with every panel closed
#   idle_open    PROBE_SECS s with the inventory open
#   potions      8 belt potion uses (F1..F8 path of the HUD) with the inventory open, one per 0.4 s
#   clicks       20 backpack clicks through the inventory panel's own click handler (pick up / put back)
# and prints one [PROBE] line per scenario: frame ms avg / p99 / max and frames over 16.7 / 33 ms.
# Drives the R-5 HUD (ctrl.hud: panel manager, inventory panel, belt). The old gothic HUD it was first run against
# (commit 4faf517) is gone.

var ctrl = null
var bridge = null
var view = null
var phase := "boot"
var wait := 0.0
var save_idx := 1
var secs := 30.0
var styles: Array = []
var style_i := 0
var scen := ""
var frames: Array = []
var proc: Array = []   # CPU _process time per frame (ms): not capped by the compositor's V-Sync like the frame time
var gpu: Array = []    # GPU render time per frame (ms): the root window plus every SubViewport (game view, 3D layers, depth, atlas)
var rcpu: Array = []   # render-thread CPU time per frame (ms), same viewports
var objs: Array = []   # 3D objects drawn per frame (Performance RENDER_TOTAL_OBJECTS_IN_FRAME)
var vps: Array = []
var vp_names: Array = []
var vp_gpu_sum := PackedFloat64Array()   # per viewport, summed over the scenario    # viewport RIDs summed into gpu, collected when a scenario starts
var step := 0
var step_wait := 0.0
var item_cell := -1

func _initialize() -> void:
	save_idx = int(OS.get_environment("PROBE_SAVE")) if OS.get_environment("PROBE_SAVE") != "" else 1
	secs = float(OS.get_environment("PROBE_SECS")) if OS.get_environment("PROBE_SECS") != "" else 30.0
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

# --- HUD adapters: old gothic HUD or the new R-5 HUD -------------------------------------------------------

func _new_hud():
	return ctrl.get("hud")

func _set_inventory(open: bool) -> void:
	var h = _new_hud()
	if (h.panels.right == 1) != open:
		h.panels.toggle_right(1)

func _inventory_panel():
	return _new_hud().inventory_panel

func _use_belt(idx: int) -> void:
	_new_hud()._use_hud_belt_slot(idx)

func _click_cell(cell: int) -> void:
	_inventory_panel()._on_cell_pressed(MOUSE_BUTTON_LEFT, cell)

# --- stats ---------------------------------------------------------------------------------------------------

func _stats(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	var n := b.size()
	var sum := 0.0
	for v in b:
		sum += v
	return [sum / max(n, 1), b[mini(n - 1, int(n * 0.99))] if n > 0 else 0.0, b[n - 1] if n > 0 else 0.0]

func _remake_building() -> bool:
	var layer = view.get("remake_dungeon_layer") if view != null else null
	return layer != null and is_instance_valid(layer) and bool(layer.building)

func _report() -> void:
	var ps := _stats(proc)
	var b := frames.duplicate()
	b.sort()
	var n := b.size()
	var sum := 0.0
	var over16 := 0
	var over33 := 0
	for v in b:
		sum += v
		if v > 16.7: over16 += 1
		if v > 33.3: over33 += 1
	var avg: float = sum / max(n, 1)
	var p99: float = b[mini(n - 1, int(n * 0.99))] if n > 0 else 0.0
	var mx: float = b[n - 1] if n > 0 else 0.0
	var gs := _stats(gpu)
	var rs := _stats(rcpu)
	var os_ := _stats(objs)
	print("[PROBE] style=%s scenario=%s frames=%d avg_ms=%.2f p99_ms=%.2f max_ms=%.2f over16=%d over33=%d process_ms avg=%.2f p99=%.2f max=%.2f gpu_ms avg=%.2f p99=%.2f max=%.2f render_cpu_ms avg=%.2f p99=%.2f objects avg=%.0f max=%.0f viewports=%d hud=%s" % [
		styles[style_i][0], scen, n, avg, p99, mx, over16, over33, ps[0], ps[1], ps[2], gs[0], gs[1], gs[2], rs[0], rs[1], os_[0], os_[2], vps.size(), "new"])
	# the Remake layer's 3D monster figures at the end (plan item 1: proves a REMAKE_CROWD run drew its stand-ins)
	var layer = view.get("remake_dungeon_layer") if view != null else null
	if layer != null and is_instance_valid(layer) and layer.monster_host != null:
		print("[PROBE] remake monster figures=%d" % (layer.monster_host.figures as Dictionary).size())
	# dev: PROBE_DUMP_DEPTH=<png path> saves the Remake Cathedral's packed sprite-depth target (a before/after check
	# that a depth-pass change leaves the bytes the sprites read unchanged)
	var dump := OS.get_environment("PROBE_DUMP_DEPTH")
	if dump != "" and view != null and view.get("remake_dungeon_layer") != null and is_instance_valid(view.remake_dungeon_layer):
		var dimg: Image = view.remake_dungeon_layer.depth_viewport.get_texture().get_image()
		print("[PROBE] depth dump %s -> %s" % [dump, error_string(dimg.save_png(dump))])
	var per := PackedStringArray()
	for i in vps.size():
		per.append("%s=%.2f" % [vp_names[i], vp_gpu_sum[i] / max(n, 1)])
	print("[PROBE] gpu_ms avg per viewport: %s" % ", ".join(per))
	frames.clear()
	proc.clear()
	gpu.clear()
	rcpu.clear()
	objs.clear()

func _start(s: String, w: float) -> void:
	scen = s
	wait = w
	step = 0
	step_wait = 0.0
	frames.clear()
	proc.clear()
	gpu.clear()
	rcpu.clear()
	objs.clear()
	vps = [root.get_viewport_rid()]
	vp_names = ["root"]
	for v in root.find_children("*", "SubViewport", true, false):
		vps.append(v.get_viewport_rid())
		vp_names.append(str(v.name))
	vp_gpu_sum.resize(vps.size())
	vp_gpu_sum.fill(0.0)
	for r in vps:
		RenderingServer.viewport_set_measure_render_time(r, true)

func _process(delta: float) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	if phase != "boot" and phase != "settle" and phase != "style":
		frames.append(delta * 1000.0)
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		var g := 0.0
		for i in vps.size():
			var gi := RenderingServer.viewport_get_measured_render_time_gpu(vps[i])
			vp_gpu_sum[i] += gi
			g += gi
		gpu.append(g)
		var c := 0.0
		for r in vps:
			c += RenderingServer.viewport_get_measured_render_time_cpu(r)
		rcpu.append(c)
		objs.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	match phase:
		"boot":
			if ctrl.diablo_bridge == null or not ctrl.diablo_bridge.is_engine_ready():
				return false
			if not _launch():
				print("[PROBE] FAIL: game did not start")
				quit(1)
				return false
			view = ctrl.native_25d_instance
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 0
			styles = [["legacy", view.ArtStyle.LEGACY], ["definitive", view.ArtStyle.DEFINITIVE]]
			var only := OS.get_environment("PROBE_STYLE")   # dev: one style only, by name (legacy or definitive)
			if only != "":
				styles = styles.filter(func(st: Array) -> bool: return st[0] == only)
			phase = "settle"
			wait = 5.0
		"settle":
			wait -= delta
			if wait <= 0.0:
				if bridge.get_current_level() != 0 and OS.get_environment("PROBE_ANY_LEVEL") != "1":
					print("[PROBE] FAIL: save %d is not in Town (level %d)" % [save_idx, bridge.get_current_level()])
					quit(1)
					return false
				for it in bridge.get_player_backpack():
					if int(it.get("cell_w", 1)) == 1 and int(it.get("cell_h", 1)) == 1:
						item_cell = int(it.get("cell_x", 0)) + 10 * int(it.get("cell_y", 0))
						break
				print("[PROBE] belt=%d backpack=%d click_cell=%d" % [bridge.get_belt_items().size(), bridge.get_player_backpack().size(), item_cell])
				phase = "style"
				wait = 0.0
				# dev: PROBE_WARP=<level> (needs D1DE_DEV_WARP=1 and a debug core) measures another level from a Town save
				var warp := OS.get_environment("PROBE_WARP")
				if warp.is_valid_int() and bridge.has_method("dev_warp_to_level"):
					print("[PROBE] warp %s -> %s" % [warp, str(bridge.dev_warp_to_level(warp.to_int()))])
					wait = 8.0
		"style":
			wait -= delta
			if wait <= 0.0 and scen == "":
				view.set_art_style(styles[style_i][1])
				scen = "_settling"
				wait = 5.0
			elif wait <= 0.0 and _remake_building():
				pass   # item 82: a Remake dungeon layer can take seconds to build; measure the level, not the build
			elif wait <= 0.0:
				_set_inventory(false)
				phase = "run"
				_start("idle_closed", secs)
		"run":
			wait -= delta
			match scen:
				"idle_closed", "idle_open":
					if wait <= 0.0:
						_report()
						if OS.get_environment("PROBE_IDLE_ONLY") == "1":   # dev: the idle scenario only, per style
							style_i += 1
							if style_i >= styles.size():
								print("[PROBE] done")
								quit(0)
								return false
							phase = "style"
							scen = ""
							wait = 0.5
							return false
						if scen == "idle_closed":
							_set_inventory(true)
							_start("idle_open", secs)
						else:
							_start("potions", 8 * 0.4 + 1.5)
				"potions":
					step_wait -= delta
					if step < 8 and step_wait <= 0.0:
						_use_belt(step)
						step += 1
						step_wait = 0.4
					if wait <= 0.0:
						_report()
						_start("clicks", 20 * 0.3 + 1.5)
				"clicks":
					step_wait -= delta
					if step < 20 and step_wait <= 0.0:
						_click_cell(item_cell if item_cell >= 0 else 39)
						step += 1
						step_wait = 0.3
					if wait <= 0.0:
						_report()
						_set_inventory(false)
						style_i += 1
						if style_i >= styles.size():
							print("[PROBE] done")
							quit(0)
							return false
						phase = "style"
						scen = ""
						wait = 0.5
	return false
