class_name RemakeMonsterFigure
extends Node3D

# One Definitive monster (plan docs/superpowers/plans/2026-12-23-indie-figures.md, Task 4): its family's baked figure
# (assets/figures/<family>.res, sculpted in tools/figures/ after the original's sprite) in its type's or its own name's
# colours, posed every frame from the engine's monster state. The engine decides the action, the frame, the cell and the
# facing (engine invariant #8); this only mirrors them, so the strike pose stands on the engine's strike frame.
#
# What the original draws with its special sprites follows the engine's frame in both directions: rising, eating, special
# attacks, the Gargoyle asleep, waking and healing (stone), the Hidden and the Counselor coming and going.
# Materials are shared per figure, colours and stone; no tint, no lift (engine invariant #4).

const Families = preload("res://scripts/remake/monster/monster_families.gd")
const Animator = preload("res://scripts/remake/character/remake_animator.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")
const Body = preload("res://scripts/remake/figures/figure_body.gd")
const Poses = preload("res://scripts/remake/figures/figure_poses.gd")
const Reach = preload("res://scripts/remake/figures/figure_reach.gd")
const Silhouette = preload("res://scripts/remake/silhouette.gd")
const Wound = preload("res://scripts/remake/monster/wound.gd")

## The engine's MonsterMode, as far as it matters here (DevilutionX/Source/monster.h; the test compares them).
const MODES := {"SpecialMeleeAttack": 7, "FadeIn": 8, "FadeOut": 9, "SpecialStand": 11, "SpecialRangedAttack": 12, "Petrified": 15, "Heal": 16}
const FADING := [8, 9]
const STRIKING := [7, 12]
const SPECIAL := [7, 8, 9, 11, 12, 16]     # these play the special sprites
const FADE_RATE := 2.5                     # 1/s, for what goes out of sight
const STONE_STEPS := 4                     # shades between flesh and stone, one shared material each
const WOUND_AT := Vector3(0.0, 1.88, -0.06)   # Diablo's (plan item 153)
const BLEEDS := Vector2(0.72, 0.84)        # of his death: when it gets less, when it ends
const POOL_GROWS := Vector2(0.78, 1.0)     # and how his blood spreads on the floor
const VANISHING := [&"counselor"]          # their special movement shows them going, in smoke; the Hidden's coming

var family: Dictionary = {}
var body: DefinitiveFigureBody = null
var fade := 1.0
var poses: Poses = null     # what the host's figures share; null: each works out its own

var _animator := Animator.new()
var _tables := Callable()
var _started := false
var _last_dir := 0
var _colours := ""          # the material's variant name
var _keys: Array = []
var _stone := 0
var _smoke: MeshInstance3D = null
var _glow: ShaderMaterial = null
var _shape: ShaderMaterial = null
var _lies := false          # a corpse: it never moves again
# the engine's frame number and the time since it changed: the movement runs on between two frames
var _action := ""
var _frame := 0
var _age := 0.0
var _interval := 0.05
var _step := 0
var _shown := 0             # frames since the movement began: a long death runs through the engine's frames many times
var _wound: Wound = null
var _pool: MeshInstance3D = null
var _pool_size := 1.0


## unique_name: the engine's monster name; a named unique of the family gets its own colours. Waits for the figure's file
## if it is not loaded yet (ready()).
func _init(monster_type: int = -1, unique_name: String = "") -> void:
	name = "RemakeMonster"
	family = Families.family_of(monster_type)
	if family.is_empty():
		return
	var colours := str(monster_type)
	var id: String = family["family"]
	var d := Store.data(id)
	if d == null:
		return
	var uniques: Dictionary = d.meta.get("uniques", {})
	var variants: Dictionary = d.meta.get("variants", {})
	if uniques.has(unique_name):
		_colours = unique_name
		_keys = uniques[unique_name]
	elif variants.has(colours):
		_colours = colours
		_keys = variants[colours]
	body = Body.new(d, Store.material(id, _colours, _keys))
	add_child(body)
	_tables = d.table


func is_valid() -> bool:
	return body != null


## The figure of this type can be shown now; asks for its file the first time.
static func ready(monster_type: int) -> bool:
	var fam: Dictionary = Families.family_of(monster_type)
	return not fam.is_empty() and Store.ready(fam["family"])


## The engine's light map on every monster, its blood and smoke; null turns it off.
static func set_light_map(tex: Texture2D) -> void:
	Store.set_light_map(tex)
	_light_map = tex
	for m: ShaderMaterial in _extra.values():
		Store.apply_light_map(m, tex)


# --- driving ---

## How far the action is, 0..1.
func progress() -> float:
	return _animator.progress


## How far from where it stands, and how high, any part of it can be now.
func reach() -> Vector2:
	return Reach.of(family["family"], Reach.LYING if _lies else Reach.how(_action, _animator.blending()))


## state: world (Vector3), dir (int), action (the bridge's), anim_frame (0-based), mode (MonsterMode), is_visible (bool).
func drive(delta: float, state: Dictionary) -> void:
	if body == null:
		return
	position = state.get("world", position)
	var mode := int(state.get("mode", -1))
	var seen := bool(state.get("is_visible", true))
	if mode == MODES["Petrified"] and _started:
		_set_stone(1.0)
		_fade_to(1.0 if seen else 0.0, delta)
		return
	var frames: PackedInt32Array = family["frames"]
	var special := mode in SPECIAL and int(frames[5]) > 0
	var action := _action_of(str(state.get("action", "STAND")), mode, special)
	var count := int(frames[5 if special else int(Families.ACTION_INDEX.get(state.get("action", "STAND"), 0))])
	var frame := int(state.get("anim_frame", 0))
	_count_time(delta, action, frame, count)
	var dying := int(body.data.meta.get("dying", 0)) if action == "DEATH" else 0
	if dying > 0:
		count = dying
		frame = mini(_shown, dying - 1)
	if not _started:
		_started = true
		_animator.idle_time = fposmod(position.x * 0.37 + position.z * 0.61, 1.0) * 4.0
	_last_dir = int(state.get("dir", _last_dir))
	var between := clampf(_age / _interval, 0.0, 1.0) * _step
	var strike := 0
	if special:
		strike = int(family["strike_special"]) if mode in STRIKING else 0
	elif action in ["ATTACK", "RATTACK"]:
		strike = int(family["strike"])
	_animator.advance(delta, {"action": action, "dir": _last_dir, "world": position,
			"anim_frame": frame, "num_frames": count, "tick_in_frame": int(between * 1000.0), "ticks_per_frame": 1000,
			"action_frame": strike}, _tables)
	if poses == null or dying > 0 or _animator.blending():
		body.apply_pose(_animator.pose())
	else:
		body.stand_on(poses.at(body.data, action, _animator.table(), _animator.time()))
	body.set_facing(_animator.facing)
	var at := clampf((frame + between) / maxi(count, 1), 0.0, 1.0)
	if dying > 0 and not _lies:
		_bleed(at)
	if mode == MODES["Petrified"]:
		_set_stone(1.0)
	else:
		_set_stone(1.0 - smoothstep(0.55, 0.85, at) if special and family["family"] == &"gargoyle" else 0.0)
	var vanishing := special and mode in FADING and VANISHING.has(family["family"])
	if special and mode in FADING and seen:
		set_fade(1.0 - smoothstep(0.35, 0.85, at) if vanishing else at)
	else:
		_fade_to(1.0 if seen else 0.0, delta)
	_show_smoke(at if vanishing and seen else 0.0)


## The bridge's action and the engine's mode -> the figure's table.
func _action_of(action: String, mode: int, special: bool) -> String:
	if special:
		if body.data.anims.has("SPECIAL"):
			return "SPECIAL"
		return "ATTACK" if mode in STRIKING else "STAND"
	match action:
		"RANGED":
			return "RATTACK"
		"CHARGE":
			return "CHARGE" if body.data.anims.has("CHARGE") else "WALK"
		"HIT":
			return "GOTHIT"
		"ATTACK", "WALK", "DEATH":
			return action
	return "STAND"


# The bridge tells the frame, not the ticks in it: they are counted here from how long the last frame took. A special
# movement may run backwards or be held (the sleeping Gargoyle), so it only runs on once the engine has moved it.
func _count_time(delta: float, action: String, frame: int, count: int) -> void:
	_age += delta
	if action != _action:
		_action = action
		_step = 0 if action == "SPECIAL" else 1
		_interval = 0.05
		_shown = maxi(frame, 0)
	elif frame == _frame:
		return
	else:
		var d := frame - _frame
		_shown += posmod(d, maxi(count, 1))
		_step = signi(d) if action == "SPECIAL" and absi(d) * 2 <= count else 1
		_interval = clampf(_age, 0.02, 0.3)
	_frame = frame
	_age = 0.0


## The last pose of its death, for a corpse.
func hold_death() -> void:
	_lies = true
	poses = null
	var last := maxi(int((family["frames"] as PackedInt32Array)[4]), int(body.data.meta.get("dying", 0)) if body != null else 0)
	drive(0.0, {"action": "DEATH", "anim_frame": last, "dir": _last_dir, "world": position})


# Diablo at `at` of his long death: the wound, and the pool he falls into.
func _bleed(at: float) -> void:
	if _wound == null:
		_wound = Wound.new(_light_map)
		_wound.position = WOUND_AT
		body.add_child(_wound)
	var beat := 0.75 + 0.25 * sin(at * TAU * 6.0)
	_wound.bleed(smoothstep(0.0, 0.03, at) * (1.0 - smoothstep(BLEEDS.x, BLEEDS.y, at)) * beat)
	if at > POOL_GROWS.x:
		if _pool == null:
			add_blood_pool(pool_seed(position))
		var grown := 0.05 + 0.95 * smoothstep(POOL_GROWS.x, POOL_GROWS.y, at)
		_pool.scale = Vector3(_pool_size * grown, 1.0, _pool_size * grown)


## The same for the one who dies in a cell and for the body that lies there after him.
static func pool_seed(world: Vector3) -> int:
	return floori(world.x) * 131 + floori(world.z) * 17


# --- coming and going ---

## 0 gone .. 1 solid.
func set_fade(v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if v == fade:
		return
	fade = v
	body.mesh.transparency = 1.0 - fade
	body.visible = fade > 0.0


## What lies over the whole figure: a glow (Demonic Fury), and its shape through the wall in front of it. null: neither.
func set_glow(glow: ShaderMaterial) -> void:
	_lay_over(glow, _shape)


func set_shape(shape: ShaderMaterial) -> void:
	_lay_over(_glow, shape)


func _lay_over(glow: ShaderMaterial, shape: ShaderMaterial) -> void:
	if body == null or (glow == _glow and shape == _shape):
		return
	_glow = glow
	_shape = shape
	body.mesh.material_overlay = shape if glow == null else glow if shape == null else Silhouette.over(glow, shape)


func _fade_to(target: float, delta: float) -> void:
	set_fade(move_toward(fade, target, FADE_RATE * delta))


func _show_smoke(at: float) -> void:
	var on := at > 0.0 and at < 1.0
	if _smoke == null:
		if not on:
			return
		_smoke = MeshInstance3D.new()
		_smoke.name = "Smoke"
		var q := QuadMesh.new()
		q.size = Vector2(1.9, 2.1)
		q.center_offset = Vector3(0.0, 0.85, 0.0)
		_smoke.mesh = q
		_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = SMOKE
		Store.apply_light_map(m, _light_map)
		_smoke.material_override = m
		add_child(_smoke)
	_smoke.visible = on
	if on:
		(_smoke.material_override as ShaderMaterial).set_shader_parameter("progress", at)


func _set_stone(amount: float) -> void:
	var s := roundi(amount * STONE_STEPS)
	if s == _stone:
		return
	_stone = s
	var id: String = family["family"]
	body.mesh.material_override = Store.material(id, _colours, _keys) if s == 0 else \
			Store.material(id, "%s|stone%d" % [_colours, s], _keys, {"stone": float(s) / STONE_STEPS})


# --- the blood under a corpse (plan item 51) ---
# An irregular puddle with a few splashes where the original's last death sprite shows one; bones, stone, ash and what
# falls apart lie dry. Shapes are built once and shared; each corpse picks one by its seed and turns it.

const SMOKE := preload("res://shaders/remake/remake_smoke.gdshader")
const PUDDLE := preload("res://shaders/remake/remake_puddle.gdshader")
const POOL_SHAPES := 4
const RED := Color(0.46, 0.03, 0.02)
const YELLOW := Color(0.58, 0.56, 0.05)
const POOLS := {      # family -> [colour, size]
	&"zombie": [RED, 0.8], &"fallen_spear": [RED, 0.7], &"fallen_sword": [RED, 0.7], &"scavenger": [RED, 0.8], &"hidden": [RED, 0.9],
	&"goat_mace": [RED, 1.2], &"goat_bow": [RED, 1.2], &"fiend": [RED, 0.6], &"butcher": [RED, 1.2], &"overlord": [RED, 1.1],
	&"horned": [RED, 1.1], &"acid": [YELLOW, 1.1], &"psychorb": [RED, 0.9], &"necromorb": [RED, 0.9], &"arachnon": [YELLOW, 0.8],
	&"hork_spawn": [RED, 0.6], &"hork_demon": [RED, 0.9], &"defiler": [Color(0.75, 0.42, 0.03), 1.2], &"kin_brute": [RED, 1.0],
	&"gravedigger": [RED, 0.8], &"nakrul": [Color(0.55, 0.08, 0.02), 1.7],
	&"diablo": [RED, 1.8],
}
static var _pool_meshes: Array[Mesh] = []
static var _extra := {}                    # Color -> the puddle's ShaderMaterial
static var _light_map: Texture2D = null


func add_blood_pool(seed_value: int) -> void:
	if body == null or not POOLS.has(family["family"]):
		return
	var mi := blood_pool(POOLS[family["family"]][0], seed_value)
	var size: float = float(POOLS[family["family"]][1]) * (0.85 + 0.3 * float(posmod(seed_value * 7, 5)) / 4.0)
	var middle := Vector3.ZERO             # under the body as it lies
	var bones := body.posed()
	for i in range(1, bones.size()):
		middle += bones[i].origin / float(bones.size() - 1)
	mi.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(posmod(seed_value, 360))).scaled(Vector3(size, 1.0, size)), Vector3(middle.x, 0.015, middle.z))
	body.add_child(mi)
	_pool = mi
	_pool_size = size


static func blood_pool(colour: Color, seed_value: int) -> MeshInstance3D:
	if not _extra.has(colour):
		var m := ShaderMaterial.new()
		m.shader = PUDDLE
		m.set_shader_parameter("color", colour)
		Store.apply_light_map(m, _light_map)
		_extra[colour] = m
	var mi := MeshInstance3D.new()
	mi.name = "BloodPool"
	mi.mesh = pool_mesh(seed_value)
	mi.material_override = _extra[colour]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func pool_mesh(i: int) -> Mesh:
	if _pool_meshes.is_empty():
		for k in POOL_SHAPES:
			var rng := RandomNumberGenerator.new()
			rng.seed = 7700 + k
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_puddle(st, Vector3.ZERO, Vector2(0.62, 0.48), rng, 22)
			for j in 4:
				var a := rng.randf_range(0.0, TAU)
				var d := rng.randf_range(0.6, 0.85)
				_puddle(st, Vector3(cos(a) * d, 0.001 * float(j + 1), sin(a) * d * 0.8), Vector2.ONE * rng.randf_range(0.06, 0.13), rng, 9)
			_pool_meshes.append(st.commit())
	return _pool_meshes[posmod(i, POOL_SHAPES)]


# A flat fan with a wobbly rim.
static func _puddle(st: SurfaceTool, c: Vector3, r: Vector2, rng: RandomNumberGenerator, n: int) -> void:
	var rim: Array[Vector3] = []
	var phase := rng.randf_range(0.0, TAU)
	for i in n:
		var a := TAU * float(i) / float(n)
		var k := 0.78 + 0.16 * sin(a * 3.0 + phase) + 0.1 * sin(a * 5.0 + phase * 2.0) + rng.randf_range(-0.06, 0.06)
		rim.append(c + Vector3(cos(a) * r.x * k, 0.0, sin(a) * r.y * k))
	for i in n:
		for p: Vector3 in [c, rim[i], rim[(i + 1) % n]]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
