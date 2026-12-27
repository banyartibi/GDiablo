extends SceneTree

# Rule #6 soak for the Remake heroes bridge fields (plan 2026-12-06-remake-heroes.md, Task 1). Run through
# scripts/soak_hero_bridge.sh. Per save (one per process): read get_player_continuous_pos() every frame while
# walking and across a level change, check the timing and hand keys exist and stay sane. [SOAK] lines.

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
	var last := Vector2i(-999, -999)
	var stuck := 0
	var tried := {}
	for step in range(400):
		await _wait(0.12)
		if bridge.get_current_level() != lvl0:
			break
		var cur := _hero()
		if absi(cur.x - goal.x) <= 1 and absi(cur.y - goal.y) <= 1:
			print("[SOAK] at the trigger: %s" % cur)
			for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1)]:
				bridge.walk_to_tile(goal.x + o.x, goal.y + o.y)
				await _wait(0.8)
				if bridge.get_current_level() != lvl0:
					break
			break
		stuck = stuck + 1 if cur == last else 0
		last = cur
		if stuck > 40:
			print("[SOAK] walk blocked at %s" % cur)
			break
		# as test_parity_soak.gd: short hops, detours (perpendicular / mirrored) when a wall blocks the line
		if stuck == 0:
			tried.clear()
		var d := goal - cur
		var dist := maxf(1.0, Vector2(d).length())
		var hop := minf(dist, 4.0)
		var cands: Array = [cur + Vector2i((Vector2(d) * hop / dist).round())]
		if stuck >= 1:
			for dd in [Vector2(-d.y, d.x), Vector2(d.y, -d.x), Vector2(d.x, -d.y), Vector2(-d.x, d.y)]:
				if dd.length() >= 1.0:
					cands.append(cur + Vector2i((dd.normalized() * 4.0).round()))
		var tgt: Vector2i = cands[0]
		for c in cands:
			if not tried.has(c):
				tgt = c
				break
		tried[tgt] = true
		bridge.walk_to_tile(tgt.x, tgt.y)   # not the mouse path: a world click with a held item would drop it
	print("[SOAK] walk ended at %s" % _hero())
	for i in range(80):
		await _wait(0.1)
		if bridge.is_game_running() and bridge.get_current_level() != lvl0 and bridge.get_hud_state_hashes().size() == 6:
			break
	return bridge.get_current_level() != lvl0


const KEYS := ["num_frames", "ticks_per_frame", "tick_in_frame", "action_frame", "gfx_num", "hand_l_type", "hand_l_idx", "hand_l_2h", "hand_r_type", "hand_r_idx", "hand_r_2h"]

func _sample(label: String, sec: float) -> void:
	var t := Time.get_ticks_msec() + int(sec * 1000.0)
	var n := 0
	var bad := 0
	var actions := {}
	var maxf_ := 0
	while Time.get_ticks_msec() < t:
		await process_frame
		var p: Dictionary = bridge.get_player_continuous_pos()
		if p.is_empty():
			continue
		n += 1
		for k in KEYS:
			if not p.has(k):
				bad += 1
		var nf: int = int(p.get("num_frames", 0))
		var af: int = int(p.get("anim_frame", 0))
		maxf_ = maxi(maxf_, nf)
		if nf > 0 and (af < 0 or af >= nf):   # anim_frame is 0-based (getFrameToUseForRendering)
			bad += 1
		actions[str(p.get("action", ""))] = "%d/%d act%d" % [af, nf, int(p.get("action_frame", 0))]
	var p2: Dictionary = bridge.get_player_continuous_pos()
	print("[SOAK] %s: %d samples, max num_frames %d, actions %s, gfx %s hands L(%s,%s,%s) R(%s,%s,%s)" % [label, n, maxf_, actions, p2.get("gfx_num"), p2.get("hand_l_type"), p2.get("hand_l_idx"), p2.get("hand_l_2h"), p2.get("hand_r_type"), p2.get("hand_r_idx"), p2.get("hand_r_2h")])
	_ok("%s keys present and frames in range" % label, n > 0 and bad == 0)

func _run() -> void:
	while ctrl.diablo_bridge == null or not ctrl.diablo_bridge.is_engine_ready():
		await process_frame
	bridge = ctrl.diablo_bridge
	for idx in saves:
		print("[SOAK] ---- save %d" % idx)
		if not await _launch(idx):
			_ok("save %d starts" % idx, false)
			continue
		await _wait(3.0)
		print("[SOAK] save %d level=%d dtype=%d class=%d" % [idx, bridge.get_current_level(), bridge.get_dungeon_type(), bridge.get_player_class()])
		await _sample("standing", 1.5)
		# level change both ways through the town portal, reading every frame while the level loads
		for leg in range(2):
			var lvl0: int = bridge.get_current_level()
			if lvl0 == 0 and leg == 0:
				print("[SOAK] in Town: portal leg skipped")
				continue
			bridge.use_smart_town_portal()
			var t_end := Time.get_ticks_msec() + 15000
			while Time.get_ticks_msec() < t_end and bridge.get_current_level() == lvl0:
				await process_frame
				bridge.get_player_continuous_pos()
			await _sample("after portal %d -> %d" % [lvl0, bridge.get_current_level()], 3.0)
			_ok("game running after portal leg %d" % leg, bridge.is_game_running())
	print("[SOAK] DONE fails=%d" % fails)
	quit(1 if fails > 0 else 0)
