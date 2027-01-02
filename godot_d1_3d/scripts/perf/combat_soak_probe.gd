extends SceneTree

## Combat soak probe (P3-2 validation): a real game like probe_fight.gd, but instead of measuring
## frames it farms plausibly-real combat until the combat shadow evidence reaches the promotion
## gate (D1LogicAuthority: 200 clean checks, at least 12 distinct signatures) or a time limit.
## Run through scripts/combat_soak.sh (temp copy of one save, parity validation on).
##   COMBAT_SLOT=62       which save to copy and load (the probe hero by default)
##   COMBAT_LEVEL=5       dev-warp the hero to this dungeon level first (-1: as saved)
##   COMBAT_SECONDS=240   fight at most this long per run; counters persist across runs
##   COMBAT_MONSTERS=40   crowd size kept alive around the hero
## Exits 0 when the gate is reported clean, 1 on a mismatch or a failed start. Promotion is NOT
## done here: reaching the gate only makes combat eligible; the switch is a separate later slice.

const SPELLS := [14, 12, 6, 18]     # Chain Lightning, Fireball, Fire Wall, Nova (probe_fight.gd)
const GOD := 4
const SPAWN := 16
const FILL := 17
const SPELL_LEVEL := 18
const CAST_S := 0.3

var game
var bridge
var view
var _auth
var _clock := 0.0
var _next_cast := 0.0
var _next_check := 0.0
var _next_spawn := 0.0
var _next_melee := 0.0
var _casts := 0
var _walks := 0
var _types := {}
var _deadline_ms := 0
var _finished := false

# C-RNG-1 measurement (COMBAT_RNG_MEASURE=1): poll the engine's tick-boundary seed pairs
# (bridge.get_last_tick_rng) every frame, dedup by tick, and at finish count LCG steps per
# tick with the native D1RNG mirror. Test-side only; never touches the combat mirror queue.
const RngMirror := preload("res://scripts/logic/d1_rng.gd")
const RNG_STEP_CAP := 200000
var _rng_measure := false
var _tick_rng_ok := false
var _tick_rng_pairs := {}
var _tick_rng_last := -1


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


## The subsystem whose promotion gate ends the run (default combat). Movement-focused runs
## (pathfinding soaks) set COMBAT_WATCH_SUBSYSTEM=pathfinding so an already-promotable combat
## does not end the fight immediately; the farming behaviour is identical.
func _combat_report() -> Dictionary:
	if _auth == null:
		return {}
	var watched := OS.get_environment("COMBAT_WATCH_SUBSYSTEM")
	if watched == "":
		watched = "combat"
	return _auth.report().get(watched, {})


func _run() -> void:
	await process_frame
	bridge = game.diablo_bridge
	_auth = root.get_node_or_null("logic_authority")
	if _auth != null:
		_auth.set_validation_enabled(true)
	print("[COMBAT-SOAK] start counters: %s" % _combat_report())
	var slot := int(OS.get_environment("COMBAT_SLOT")) if OS.get_environment("COMBAT_SLOT") != "" else 62
	await _until(func(): return bridge.is_engine_ready(), 30.0)
	bridge.menu_select_single_player()
	await _wait(1.0)
	bridge.launch_hero_game(slot, 0, true)
	if not await _until(func(): return bridge.is_game_running() and game.native_25d_instance != null, 30.0):
		_finish(1, "the game did not start")
		return
	view = game.native_25d_instance
	_rng_measure = OS.get_environment("COMBAT_RNG_MEASURE") != ""
	_tick_rng_ok = _rng_measure and bridge.has_method("get_last_tick_rng")
	if _rng_measure:
		print("[COMBAT-RNG] measurement %s" % ("on" if _tick_rng_ok else "OFF (bridge has no get_last_tick_rng)"))
	var warp := int(OS.get_environment("COMBAT_LEVEL")) if OS.get_environment("COMBAT_LEVEL") != "" else -1
	if warp >= 0 and int(bridge.get_current_level()) != warp:
		bridge.dev_warp_to_level(warp)
	# The warp is a queued bridge action: the level changes on a later engine tick, so waiting for
	# "level > 0" alone races ahead and spawns the crowd on the pre-warp level. Wait for the warp
	# target itself (and for loading to finish on it).
	var level_ok := func(): return not bridge.is_level_loading() and int(bridge.get_current_level()) == (warp if warp >= 0 else int(bridge.get_current_level())) and int(bridge.get_current_level()) > 0
	if not await _until(level_ok, 40.0):
		_finish(1, "no dungeon level came (level=%d)" % int(bridge.get_current_level()))
		return
	bridge.dev_debug_command(GOD, 0)
	bridge.dev_debug_command(SPELL_LEVEL, 10)
	for i in SPELLS.size():
		bridge.bind_spell_hotkey(SPELLS[i], 1, i)
	for m in bridge.get_active_monsters_data():
		if m["name"] != "Golem" and not m["is_own"]:
			_types[int(m["type"])] = true
	_spawn_crowd()
	await _wait(2.0)
	var seconds := int(OS.get_environment("COMBAT_SECONDS")) if OS.get_environment("COMBAT_SECONDS") != "" else 240
	_deadline_ms = Time.get_ticks_msec() + seconds * 1000
	print("[COMBAT-SOAK] fighting (slot=%d level=%d types=%d, %ds limit)" % [
		slot, int(bridge.get_current_level()), _types.size(), seconds])


func _spawn_crowd() -> void:
	var n := int(OS.get_environment("COMBAT_MONSTERS")) if OS.get_environment("COMBAT_MONSTERS") != "" else 40
	# COMBAT_FORCE_TYPES=27,34 forces those _monster_id types (dev spawn accepts any type by
	# name; used to hunt pathfinding jitter geometries with SEARCH types on other levels).
	var forced := OS.get_environment("COMBAT_FORCE_TYPES")
	var types := _types.keys()
	if forced != "":
		types = []
		for part in forced.split(","):
			if part.strip_edges() != "":
				types.append(int(part))
	if types.is_empty():
		return
	for t: int in types:
		bridge.dev_debug_command(SPAWN, t + 1000 * ceili(float(n) / types.size()))


func _process(delta: float) -> bool:
	# _deadline_ms is 0 until the fight phase starts; acting or judging before that (while _run
	# is still loading the level) would trip the time-limit branch instantly.
	if _finished or bridge == null or view == null or _auth == null or _deadline_ms == 0:
		return false
	_clock += delta
	if _tick_rng_ok:
		var pair: Dictionary = bridge.get_last_tick_rng()
		if bool(pair.get("valid", false)):
			var ptick := int(pair.get("tick", -1))
			if ptick >= 0 and ptick != _tick_rng_last:
				_tick_rng_last = ptick
				_tick_rng_pairs[ptick] = [int(pair.get("startSeed", 0)), int(pair.get("endSeed", 0))]
	# COMBAT_NO_CAST: pursuit-focused runs (pathfinding soaks) where monsters must survive long
	# enough to complete walk animations and path around corners instead of dying mid-step.
	if _clock >= _next_cast and OS.get_environment("COMBAT_NO_CAST") == "":
		_next_cast = _clock + CAST_S
		bridge.cast_at_nearest(_casts % SPELLS.size())
		_casts += 1
		if _casts % 4 == 0:
			bridge.dev_debug_command(FILL, 0)
	if _clock >= _next_melee:
		# Walk at the nearest hostile once in a while: melee swings (and their miss/crit
		# signatures) only happen that way; spells carry the rest. COMBAT_WALK_EVERY_S shortens
		# the interval for movement-focused runs (pathfinding soaks: the hero repositioning
		# forces monsters to repath around the level geometry).
		var walk_every := 8.0
		var walk_env := OS.get_environment("COMBAT_WALK_EVERY_S")
		if walk_env != "":
			walk_every = walk_env.to_float()
		_next_melee = _clock + walk_every
		var hero := Vector2i(bridge.get_player_tile_pos())
		var nearest := Vector2i.ZERO
		var best := 1 << 30
		for m in bridge.get_active_monsters_data():
			if not m["is_alive"] or m["is_own"] or m["name"] == "Golem":
				continue
			var t := Vector2i(roundi(float(m["pos_x"])), roundi(float(m["pos_y"])))
			var d := absi(t.x - hero.x) + absi(t.y - hero.y)
			if d < best:
				best = d
				nearest = t
		var do_roam := OS.get_environment("COMBAT_ROAM") != ""
		if do_roam and OS.get_environment("COMBAT_SEEK_FIRST") != "" and _walks == 0:
			do_roam = false  # first leg seeks (activates pursuers), later legs roam away from them
		if do_roam:
			# Roam: walk a long leg across the level (cycling compass directions) so distant
			# monsters pursue around geometry instead of sealing the hero in a crowd ring -
			# the movement-focused (pathfinding) soak generation mode.
			if OS.get_environment("COMBAT_TRACE") != "":
				print("[COMBAT-TRACE] roam t=%.0f hero=%s nearest=%s dist=%d walks=%d" % [_clock, hero, nearest, best, _walks])
			var dirs := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
			var roam_dist := 18
			var roam_env := OS.get_environment("COMBAT_ROAM_DIST")
			if roam_env != "":
				roam_dist = roam_env.to_int()
			var leg: Vector2i = dirs[_walks % dirs.size()] * (roam_dist + (_walks % 3) * 4)
			_walks += 1
			# send_click_to_tile is the proven gameplay movement path (mouse-click emulation);
			# walk_to_tile's bridge action does not move the hero in this context.
			bridge.send_click_to_tile(clampi(hero.x + leg.x, 6, 105), clampi(hero.y + leg.y, 6, 105), 1)
		elif best < (1 << 30):
			if OS.get_environment("COMBAT_TRACE") != "":
				print("[COMBAT-TRACE] t=%.0f hero=%s nearest=%s dist=%d lastType=%d lastSeq=%d" % [_clock, hero, nearest, best, bridge.get_last_action_type(), bridge.get_last_action_seq()])
			# Walk to the tile next to the monster on the hero's side: the monster's own tile is
			# occupied, and the engine hero pathing refuses an occupied destination outright.
			var toward := Vector2i(signi(nearest.x - hero.x), signi(nearest.y - hero.y))
			var adj := nearest - toward
			bridge.send_click_to_tile(adj.x, adj.y, 1)
	if _clock >= _next_spawn:
		_next_spawn = _clock + 5.0
		# Count only hostiles near the hero: the level's own monsters elsewhere must not stop the
		# crowd respawn (that is how a run plateaus once the first crowd is dead).
		var hero := Vector2i(bridge.get_player_tile_pos())
		var near := 0
		for m in bridge.get_active_monsters_data():
			if not m["is_alive"] or m["is_own"]:
				continue
			var t := Vector2i(roundi(float(m["pos_x"])), roundi(float(m["pos_y"])))
			if absi(t.x - hero.x) + absi(t.y - hero.y) <= 14:
				near += 1
		if near < 6:
			_spawn_crowd()
	if _clock >= _next_check:
		_next_check = _clock + 2.0
		# Persist evidence incrementally: a crash must not lose a whole batch's accumulation.
		if _auth != null:
			_auth.save_state("res://logs/parity_state.json")
		var rep := _combat_report()
		var checks := int(rep.get("checks", 0))
		var distinct := int(rep.get("distinct", 0))
		var mismatches := int(rep.get("mismatches", 0))
		print("[COMBAT-SOAK] counters checks=%d distinct=%d mismatches=%d" % [checks, distinct, mismatches])
		if mismatches > 0:
			_finish(1, "mismatch recorded; stopping for classification")
			return true
		if checks >= 200 and distinct >= 12:
			_finish(0, "gate reached clean (200 checks, 12 distinct)")
			return true
		if Time.get_ticks_msec() >= _deadline_ms:
			_finish(2, "time limit; gate not reached clean")
			return true
	return false


func _write_rng_measurement() -> void:
	if not _rng_measure:
		return
	var attr_map: Dictionary = {}
	if view != null:
		var vm: Variant = view.get("_combat_attr_rolls")
		if vm is Dictionary:
			attr_map = vm
	var ticks: Array = _tick_rng_pairs.keys()
	ticks.sort()
	var steps_list: Array = []
	var sample: Array = []
	var reseeded := 0
	var gaps := 0
	var steps_total := 0
	var attr_total := 0
	var prev_tick := -2
	for t_v in ticks:
		var t := int(t_v)
		if t - prev_tick > 1:
			gaps += 1
		prev_tick = t
		var pair_seeds: Array = _tick_rng_pairs[t_v]
		var rng = RngMirror.new(int(pair_seeds[0]) & 0xFFFFFFFF)
		var end_seed := int(pair_seeds[1]) & 0xFFFFFFFF
		var steps := 0
		while int(rng.seed) != end_seed and steps < RNG_STEP_CAP:
			rng.generate_seed()
			steps += 1
		if int(rng.seed) == end_seed:
			steps_list.append(steps)
			steps_total += steps
			var attr := int(attr_map.get(t, 0))
			attr_total += attr
			if sample.size() < 300:
				sample.append({"tick": t, "steps": steps, "attributable": attr})
		else:
			reseeded += 1  # endSeed not reached from startSeed (SetRndSeed reseed inside the tick, or cap)
	steps_list.sort()
	var stats := {"min": 0, "median": 0, "p95": 0, "max": 0, "mean": 0.0}
	var hist := {"0": 0, "1-10": 0, "11-50": 0, "51-200": 0, "201-1000": 0, "1001+": 0}
	if not steps_list.is_empty():
		var sum := 0
		for s_v in steps_list:
			sum += int(s_v)
			var s := int(s_v)
			if s == 0:
				hist["0"] += 1
			elif s <= 10:
				hist["1-10"] += 1
			elif s <= 50:
				hist["11-50"] += 1
			elif s <= 200:
				hist["51-200"] += 1
			elif s <= 1000:
				hist["201-1000"] += 1
			else:
				hist["1001+"] += 1
		stats = {
			"min": steps_list[0],
			"median": steps_list[steps_list.size() / 2],
			"p95": steps_list[mini(steps_list.size() - 1, int(0.95 * float(steps_list.size())))],
			"max": steps_list[steps_list.size() - 1],
			"mean": float(sum) / float(steps_list.size()),
		}
	var report := {
		"ticks_seen": ticks.size(),
		"ticks_continuous": steps_list.size(),
		"ticks_reseeded_or_unreached": reseeded,
		"tick_gaps_missed_pairs": gaps,
		"steps_per_tick": stats,
		"steps_histogram": hist,
		"steps_total_continuous": steps_total,
		"attributable_rolls_proven_lower_bound": attr_total,
		"unattributed_rolls": steps_total - attr_total,
		"unattributed_ratio": float(steps_total - attr_total) / float(maxi(steps_total, 1)),
		"per_tick_sample": sample,
	}
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "")
	var out_path := ProjectSettings.globalize_path("res://../scratch/rng-measurement-%s.json" % stamp)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("[COMBAT-RNG] ticks=%d continuous=%d reseeded=%d gaps=%d steps_total=%d attr=%d unattributed_ratio=%.4f path=%s" % [
		ticks.size(), steps_list.size(), reseeded, gaps, steps_total, attr_total,
		float(steps_total - attr_total) / float(maxi(steps_total, 1)), out_path])


func _finish(code: int, why: String) -> void:
	_finished = true
	_write_rng_measurement()
	if bridge != null and bridge.has_method("get_staged_plan_stats"):
		print("[PF-STAGE] %s" % bridge.get_staged_plan_stats())
	var rep := _combat_report()
	print("[COMBAT-SOAK] %s counters=%s" % [why, rep])
	if _auth != null:
		_auth.save_state("res://logs/parity_state.json")
	print("[COMBAT-SOAK] done" if code == 0 else "[COMBAT-SOAK] FAIL: %s" % why)
	quit(code)
