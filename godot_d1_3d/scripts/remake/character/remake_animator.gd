class_name RemakeAnimator
extends RefCounted

# Engine player state -> pose for the Remake heroes (docs/superpowers/plans/2026-12-06-remake-heroes.md,
# Task 4). The engine decides every action (GEMINI.md Rule #8); this only times the pose to it, so the
# hit, the arrow release and the spell release land on the engine's action frame: the engine's progress
# through the action is remapped piecewise-linearly so its action point meets the table's `action_key`.
#
# Tables (the figures' own, DefinitiveFigureData): {"action_key": float, "keys": [[t, {bone: Quaternion}, root_offset], ...],
# "loop": bool, "length_key": float, "travel": float}. Key times run 0..1; the optional third element of a key is a
# Vector3 offset of the first body bone from its rest position, in model space (default Vector3.ZERO): sample() lerps it
# and returns it under the reserved pose key ROOT_KEY. `length_key` is the table's own duration in seconds, used when the
# engine sends no frame timing; `action_key` < 0 means no action point; `travel` is how far a walk goes in one round.
#
# update() takes the library as a Callable `(action: String, stance: String, town: bool) -> Dictionary`. An empty table
# or an invalid Callable gives the resting pose.

const RemakeEngineTables = preload("res://scripts/remake/character/remake_engine_tables.gd")

const STRIDE := 1.1        # world units per full walk cycle (two steps), for a table without `travel`
const IDLE_LENGTH := 3.2   # s, for a standing table without `length_key`
const TURN_RATE := 12.0    # rad/s
const BLEND_TIME := 0.1    # s, between actions
const RESTART_DROP := 0.5  # engine progress falling by more than this within one action = the action restarted
# (a hitch that skips past half of a short repeated action can hide a restart; the pose then holds until the action changes)
const DEFAULT_LENGTH := 0.8
const DIR_DELTAS: Array[Vector2] = [Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 0)]
const ROOT_KEY := "_root"    # reserved pose key: the authored hips offset (Vector3), not a bone
const ATTACK_ACTIONS := ["ATTACK", "RATTACK", "SPECIAL"]
const WALK_ACTIONS := ["WALK", "CHARGE"]         # posed by the distance gone
const TWO_WAY_ACTIONS := ["SPECIAL"]             # the engine also plays it backwards (a monster vanishing, healing)
const SPELL_ACTIONS := ["SPELL", "SPELL_LM", "SPELL_QM"]
const IMMEDIATE_ACTIONS := ["GOTHIT", "DEATH"]   # no blend into these, nor out of DEATH

var progress := 0.0        # engine progress through the current action, 0..1, monotonic within it
var walk_phase := 0.0      # walk cycles travelled
var idle_time := 0.0       # s; a host may start it anywhere, so that a crowd does not breathe as one
var facing := 0.0

var _action := ""
var _t := -1.0             # table time sampled last update (-1 before the first sample of an action)
var _last_pos := Vector3.ZERO
var _started := false
var _table: Dictionary = {}
var _last_pose: Dictionary = {}
var _posed := false        # _last_pose is the pose of now
var _blend_from: Dictionary = {}
var _blend_left := 0.0


## The engine's progress through its animation. anim_frame is 0-based (getFrameToUseForRendering).
static func engine_progress(anim_frame: int, num_frames: int, tick_in_frame: int, ticks_per_frame: int) -> float:
	if num_frames <= 0:
		return 0.0
	var tick := 0.0
	if ticks_per_frame > 0:
		tick = float(tick_in_frame) / float(ticks_per_frame)
	return clampf((float(anim_frame) + tick) / float(num_frames), 0.0, 1.0)


## Where the engine acts, as progress. Attacks hit at 0-based frame action_frame - 1 (player.cpp
## `currentFrame == _pAFNum - 1`); spells release at 0-based frame action_frame (`currentFrame == _pSFNum`).
## -1.0 when there is no action point.
static func engine_action_point(action: String, action_frame: int, num_frames: int) -> float:
	if num_frames <= 0 or action_frame <= 0:
		return -1.0
	if action in ATTACK_ACTIONS:
		return float(action_frame - 1) / float(num_frames)
	if action in SPELL_ACTIONS:
		return float(action_frame) / float(num_frames)
	return -1.0


## Piecewise linear: [0, engine_action] -> [0, table_action], [engine_action, 1] -> [table_action, 1].
## (Inside this class call _remap_progress(): a bare remap() resolves to @GlobalScope.remap.)
static func remap(p: float, engine_action: float, table_action: float) -> float:
	return _remap_progress(p, engine_action, table_action)


static func _remap_progress(p: float, engine_action: float, table_action: float) -> float:
	if engine_action < 0.0 or table_action < 0.0:
		return p
	if p <= engine_action:
		if engine_action <= 0.0:
			return table_action
		if p >= engine_action:
			return table_action   # exactly on the action point: no rounding below the key (it would fire a frame late)
		return table_action * (p / engine_action)
	if engine_action >= 1.0:
		return table_action
	return table_action + (1.0 - table_action) * (p - engine_action) / (1.0 - engine_action)


## The pose at table time t: slerp between the surrounding keys; `loop` wraps (last key -> first key).
static func sample(table: Dictionary, t: float) -> Dictionary:
	var keys: Array = table.get("keys", [])
	if keys.is_empty():
		return {}
	var loop: bool = table.get("loop", false)
	var first: Array = keys[0]
	var last: Array = keys[keys.size() - 1]
	var t0: float = first[0]
	var t1: float = last[0]
	if keys.size() == 1:
		return _key_pose(first)
	var a: Array = first
	var b: Array = first
	var w := 0.0
	if loop:
		t = fposmod(t, 1.0)
	if t <= t0 and not loop:
		return _key_pose(first)
	if t >= t1:
		if not loop:
			return _key_pose(last)
		# between the last key and the first key of the next cycle
		var span := (t0 + 1.0) - t1
		a = last
		b = first
		w = (t - t1) / span if span > 0.0 else 0.0
	elif t < t0:
		# loop, before the first key: still between the last key of the previous cycle and the first
		var span2 := t0 + 1.0 - t1
		a = last
		b = first
		w = (t + 1.0 - t1) / span2 if span2 > 0.0 else 1.0
	else:
		for i in range(keys.size() - 1):
			var k0: Array = keys[i]
			var k1: Array = keys[i + 1]
			var kt0: float = k0[0]
			var kt1: float = k1[0]
			if t >= kt0 and t <= kt1:
				a = k0
				b = k1
				w = (t - kt0) / (kt1 - kt0) if kt1 > kt0 else 1.0
				break
	return _between(a, b, clampf(w, 0.0, 1.0))


## A key's pose (a copy), with its root offset under ROOT_KEY when the key has one.
static func _key_pose(key: Array) -> Dictionary:
	var pose: Dictionary = key[1]
	var out := pose.duplicate()
	if key.size() > 2:
		var offset: Vector3 = key[2]
		out[ROOT_KEY] = offset
	return out


## Between two keys; reads the keys' own dictionaries (a copy of each per figure and frame was a third of the crowd's
## animator, plan item 1).
static func _between(a: Array, b: Array, w: float) -> Dictionary:
	var out := _slerp_pose(a[1], b[1], w)
	if a.size() > 2 or b.size() > 2:
		var oa: Vector3 = a[2] if a.size() > 2 else Vector3.ZERO
		var ob: Vector3 = b[2] if b.size() > 2 else Vector3.ZERO
		out[ROOT_KEY] = oa.lerp(ob, w)
	return out


## Bones slerp (a missing bone is at rest); ROOT_KEY lerps (missing = Vector3.ZERO).
static func _slerp_pose(pa: Dictionary, pb: Dictionary, w: float) -> Dictionary:
	var out := {}
	for k in pa:
		var a: Variant = pa[k]
		if a is Quaternion:   # a bone (or "root"): _mix's result, without its two key compares and the call
			var qa: Quaternion = a
			out[k] = qa.slerp(pb.get(k, Quaternion.IDENTITY), w)
		else:
			out[k] = _mix(k, a, pb.get(k, _neutral(k)), w)
	for k in pb:
		if not pa.has(k):
			out[k] = _mix(k, _neutral(k), pb[k], w)
	return out


static func _neutral(k: String) -> Variant:
	if k == ROOT_KEY:
		return Vector3.ZERO
	return Quaternion.IDENTITY


static func _mix(k: String, a: Variant, b: Variant, w: float) -> Variant:
	if k == ROOT_KEY:
		var va: Vector3 = a
		var vb: Vector3 = b
		return va.lerp(vb, w)
	var qa: Quaternion = a
	var qb: Quaternion = b
	return qa.slerp(qb, w)


## Engine Direction (0=S .. 7=SE in cell axes) to rotation.y, for a figure that faces -Z at rest.
static func dir_to_angle(dir: int) -> float:
	var d: Vector2 = DIR_DELTAS[posmod(dir, 8)]
	return atan2(-d.x, -d.y)


## Bridge action string -> library action. The bridge sends "HIT" for PM_GOTHIT; NEWLVL/QUIT/unknown stand.
static func normalize_action(action: String) -> String:
	match action:
		"HIT", "GOTHIT":
			return "GOTHIT"
		"STAND", "WALK", "CHARGE", "ATTACK", "RATTACK", "SPECIAL", "BLOCK", "DEATH", "SPELL", "SPELL_LM", "SPELL_QM":
			return action
	return "STAND"


## Stance name (RemakeEngineTables.WEAPON_GFX) from the bridge's gfx_num; missing -> "sword_shield".
static func stance_of(state: Dictionary) -> String:
	if not state.has("gfx_num"):
		return "sword_shield"
	var g: int = RemakeEngineTables.weapon_gfx(int(state["gfx_num"]))
	if g < 0 or g >= RemakeEngineTables.WEAPON_GFX.size():
		return "sword_shield"
	var gfx_name: String = RemakeEngineTables.WEAPON_GFX[g]
	return gfx_name


## [num_frames, action_frame] the engine would use for this action, from PlayersAnimData. The fallback
## when an old bridge sends anim_frame but no num_frames.
static func expected_frames(action: String, hero_class: int, stance: String, town: bool) -> Array:
	var cls := clampi(hero_class, 0, RemakeEngineTables.CLASSES.size() - 1)
	var t: Dictionary = RemakeEngineTables.anim_frames(cls)
	if action in ATTACK_ACTIONS:
		var attack: Dictionary = t["attack"]
		var fa: Array = attack.get(stance, attack["sword_shield"])
		return [int(fa[0]), int(fa[1])]
	if action in SPELL_ACTIONS:
		return [int(t["cast"]), int(t["cast_action_frame"])]
	match action:
		"BLOCK":
			return [int(t["block"]), 0]
		"GOTHIT":
			return [int(t["recovery"]), 0]
		"DEATH":
			return [int(t["death"]), 0]
		"WALK":
			return [int(t["town_walk"] if town else t["walk"]), 0]
	return [int(t["town_idle"] if town else t["idle"]), 0]


static func _lookup(library: Callable, action: String, stance: String, town: bool) -> Dictionary:
	if not library.is_valid():
		return {}
	var got: Variant = library.call(action, stance, town)
	if got is Dictionary:
		var table: Dictionary = got
		return table
	return {}


## One frame: state keys from get_player_continuous_pos() plus `town: bool` and `world: Vector3`.
## Returns {"pose": {bone: Quaternion}, "facing": float, "action_key_passed": bool}, plus "action" and
## "progress" for the caller's convenience.
func update(delta: float, state: Dictionary, library: Callable) -> Dictionary:
	var passed := advance(delta, state, library)
	return {"pose": pose(), "facing": facing, "action_key_passed": passed, "action": _action, "progress": progress}


## The pose of now.
func pose() -> Dictionary:
	if not _posed:
		_posed = true
		_last_pose = sample(_table, _t)
		if _blend_left > 0.0:
			_last_pose = _slerp_pose(_blend_from, _last_pose, 1.0 - _blend_left / BLEND_TIME)
	return _last_pose


## Between two movements: the pose is no moment of a table.
func blending() -> bool:
	return _blend_left > 0.0


## The table the figure moves by, and where in it it is (looped tables: the rounds gone).
func table() -> Dictionary:
	return _table


func time() -> float:
	return _t


## One frame without working out the pose. True when the action point was passed in it.
func advance(delta: float, state: Dictionary, library: Callable) -> bool:
	var action := normalize_action(str(state.get("action", "STAND")))
	var stance := stance_of(state)
	var town: bool = state.get("town", false)
	var world: Vector3 = state.get("world", _last_pos)
	var dir: int = state.get("dir", 0)
	var walking: bool = state.get("is_walking", false) or action in WALK_ACTIONS

	var table := _lookup(library, action, stance, town)

	# facing and walk distance
	if not _started:
		_started = true
		_last_pos = world
		facing = dir_to_angle(dir)
	var move := world - _last_pos
	move.y = 0.0
	var target := dir_to_angle(dir)
	if walking:
		if move.length() > 0.0001:
			target = atan2(-move.x, -move.z)
		walk_phase += move.length() / float(table.get("travel", STRIDE))
	_last_pos = world
	var step := clampf(angle_difference(facing, target), -TURN_RATE * delta, TURN_RATE * delta)
	facing = wrapf(facing + step, -PI, PI)
	idle_time += delta

	# engine progress through the action
	var num_frames: int = state.get("num_frames", 0)
	var action_frame: int = state.get("action_frame", 0)
	var timed := true
	if num_frames <= 0 and state.has("anim_frame"):
		var ef := expected_frames(action, int(state.get("player_class", 0)), stance, town)
		num_frames = ef[0]
		action_frame = ef[1]
	if num_frames <= 0 or not state.has("anim_frame"):
		timed = false
	var p := 0.0
	if timed:
		p = engine_progress(int(state["anim_frame"]), num_frames, int(state.get("tick_in_frame", 0)), int(state.get("ticks_per_frame", 0)))
		if action == "DEATH" and int(state["anim_frame"]) >= num_frames - 1:
			p = 1.0   # the engine holds its last death frame; the pose holds the table's last key
	else:
		var length: float = table.get("length_key", DEFAULT_LENGTH)
		if length <= 0.0:
			length = DEFAULT_LENGTH
		p = (progress if action == _action else 0.0) + delta / length
		if not bool(table.get("loop", false)):
			p = minf(p, 1.0)

	# a new action (or the same one restarting): reset progress, blend from the last pose
	var changed := action != _action
	var restarted := not changed and timed and p < progress - RESTART_DROP and action != "DEATH"
	var two_way := action in TWO_WAY_ACTIONS
	if changed or restarted:
		var immediate: bool = action in IMMEDIATE_ACTIONS or _action == "DEATH" or pose().is_empty()
		if immediate:
			_blend_left = 0.0
			_blend_from = {}
		else:
			_blend_from = pose()
			_blend_left = BLEND_TIME
		_action = action
		_t = -1.0
		progress = p
	else:
		progress = maxf(progress, p) if timed and not two_way else p
		if action == "DEATH" and progress >= 1.0:
			progress = 1.0

	# table time
	var t := progress
	var action_key: float = table.get("action_key", -1.0)
	if action in WALK_ACTIONS:
		t = walk_phase
	elif action == "STAND":
		var stand_len: float = table.get("length_key", IDLE_LENGTH)
		t = idle_time / (stand_len if stand_len > 0.0 else IDLE_LENGTH)
	elif timed:
		t = _remap_progress(progress, engine_action_point(action, action_frame, num_frames), action_key)

	var passed := action_key >= 0.0 and _t < action_key and t >= action_key
	_t = t
	_table = table
	_posed = false
	_blend_left = maxf(0.0, _blend_left - delta)
	return passed
