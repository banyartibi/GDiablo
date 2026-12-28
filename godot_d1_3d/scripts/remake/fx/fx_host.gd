class_name RemakeFxHost
extends Node3D

# The missiles of a Remake dungeon layer (plan 2026-12-13-remake-cathedral-monsters-spells.md, Task 6): one
# RemakeMissileFx per engine missile id, rebuilt when an id comes back as another graphic, freed when the engine stops
# listing it. The engine moves every missile and decides every hit (GEMINI.md Rule #8). A graphic without an effect is
# left to the view's 2D sprite; drawn_ids() names the ones this layer sees to.
#
# Heading: from the missile's own motion; a still Lightning segment turns along its chain (the nearest other
# Lightning segment). Lights: only the MAX_FX_LIGHTS effects nearest the hero keep their light (a Charged Bolt volley
# or a long Lightning chain would otherwise light dozens of omni lights).

const MissileFx = preload("res://scripts/remake/fx/missile_fx.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")

const MAX_FX_LIGHTS := 8
const VIEW_RADIUS := 18.0
const HERO_CHEST := Vector3(0, 1.1, 0)

var effects: Dictionary = {}    # key -> RemakeMissileFx; key: the engine missile id, or burst_key() for a burst
var most_lights := MAX_FX_LIGHTS
var focus := Vector3.ZERO       # the hero's world position (set by the layer)
var camera: Camera3D = null     # plan item 67: the layer's camera; null: the radius test
var _ids := PackedInt32Array()  # the engine's ids of this frame that need no 2D sprite
var _count := 0                 # of the updates: an effect that was not seen in this one goes
var _lit := []                  # those that have their light on; one of them may be gone since

func _init() -> void:
	name = "RemakeMissiles"

## On the screen plus 10 % on every side when the layer gave a camera (plan item 67), else within VIEW_RADIUS.
func in_view(w: Vector3) -> bool:
	if _has_camera():
		return RemakeProjection.on_screen(camera, w, 0.1, 1.0)
	return Vector2(w.x - focus.x, w.z - focus.z).length() <= VIEW_RADIUS

func _has_camera() -> bool:
	return camera != null and is_instance_valid(camera) and camera.is_inside_tree()

static func drawable(graphic: int) -> bool:
	return MissileFx.SUPPORTED.has(graphic)

## missiles: [{"id", "type" (MissileGraphicID), "world" (Vector3, floor), "anim_frame"}], the engine's list this frame.
func update(delta: float, missiles: Array) -> void:
	_count += 1
	var screen := RemakeProjection.Screen.new(camera, 0.1, 1.0) if _has_camera() else null
	_ids.clear()
	var chain: Array[Vector3] = []
	for m: Dictionary in missiles:
		var id: int = m.get("id", -1)
		var g := MissileFx.graphic_of(m)
		if id < 0 or not MissileFx.SUPPORTED.has(g):
			continue
		_ids.append(id)
		var w: Vector3 = m.get("world", Vector3.ZERO)
		if not (screen.has(w) if screen != null else in_view(w)):
			continue
		# The engine's missile id is its index in a std::list, so it shifts whenever an earlier missile ends. A burst
		# never moves, so it is keyed by its graphic and place instead (item 69: Apocalypse booms, one after the other
		# on every monster, kept swapping ids, so some were cut short or restarted and some never showed). So is a portal.
		var burst := MissileFx.BURST.has(g)
		var key: Variant = burst_key(g, w) if burst or MissileFx.PORTALS.has(g) else id
		var fx: MissileFx = effects.get(key)
		var af: int = m.get("anim_frame", 0)
		if fx != null and (fx.graphic != g or (burst and af < fx.seen_frame)):   # a burst whose frame went back is a new missile there
			fx.queue_free()
			fx = null
		if fx == null:
			fx = MissileFx.new(g, false)
			add_child(fx)
			effects[key] = fx
			if g == MissileFx.GFX_PACT_RITUAL:
				var wide: float = m.get("reach", 2) / 2.0   # its ring is made for two cells
				fx.scale = Vector3(wide, 1.0, wide)
			if int(m.get("dir", 0)) == 1:
				fx.open_already()
			if MissileFx.LIGHTNING_LIKE.has(g):
				if chain.is_empty():
					chain = _lightning(missiles)
				fx.heading = chain_heading(w, chain)
		else:
			var mv := w - fx.seen_at
			if mv.x * mv.x + mv.z * mv.z > 0.002 * 0.002:
				fx.heading = atan2(-mv.x, -mv.z)
		fx.missile = id
		fx.seen_at = w
		fx.seen_frame = af
		fx.seen = _count
		fx.move(delta, w, fx.heading)
		if g == MissileFx.GFX_PACT_DRAINED:
			fx.flow_to(focus + HERO_CHEST)
	for key: Variant in effects.keys():
		var fx: MissileFx = effects[key]
		if fx.played:
			fx.move(delta, fx.seen_at, fx.heading)
		if fx.is_over() if fx.played else fx.seen != _count:
			fx.queue_free()
			effects.erase(key)
	_pick_lights()

## Plays a burst that is no missile of the engine, once: what breaks (plan item 116).
func play(graphic: int, at: Vector3) -> void:
	if not in_view(at):
		return
	var fx := MissileFx.new(graphic, false)
	fx.played = true
	fx.seen_at = at
	fx.heading = at.x * 2.4 + at.z      # no two barrels fly apart alike
	add_child(fx)
	fx.move(0.0, at, fx.heading)
	effects[fx] = fx

static func _lightning(missiles: Array) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for m: Dictionary in missiles:
		if MissileFx.LIGHTNING_LIKE.has(int(m.get("type", -1))):
			out.append(m.get("world", Vector3.ZERO))
	return out

## A burst's key: its graphic and its place (half-cell steps), stable while the engine's list index shifts.
static func burst_key(graphic: int, w: Vector3) -> Vector3i:
	return Vector3i(graphic, roundi(w.x * 2.0), roundi(w.z * 2.0))

## The effect drawn for engine missile `id` this frame (null: none).
func effect_for(id: int) -> MissileFx:
	for fx: MissileFx in effects.values():
		if fx.missile == id:
			return fx
	return null

## The heading along a Lightning chain at `w`: toward the nearest other segment (0 if it is alone).
static func chain_heading(w: Vector3, segments: Array[Vector3]) -> float:
	var best := INF
	var to := Vector3.ZERO
	for p in segments:
		var d := Vector2(p.x - w.x, p.z - w.z).length()
		if d > 0.01 and d < best:
			best = d
			to = p - w
	return atan2(-to.x, -to.z) if best < INF else 0.0

func _pick_lights() -> void:
	var lamps: Array[MissileFx] = []
	var far := PackedVector2Array()        # how far, and which
	for fx: MissileFx in effects.values():
		if fx.gives_light():
			far.append(Vector2(fx.position.distance_squared_to(focus), lamps.size()))
			lamps.append(fx)
	if far.size() > most_lights:
		far.sort()
	var near: Array[MissileFx] = []
	for i in mini(far.size(), most_lights):
		near.append(lamps[int(far[i].y)])
	for fx: Variant in _lit:
		if is_instance_valid(fx) and not fx in near:
			fx.light_up(false)
	for fx in near:
		fx.light_up()
	_lit = near

func lit_count() -> int:
	var n := 0
	for fx: MissileFx in effects.values():
		if fx.light != null and fx.light.visible:
			n += 1
	return n

## The missiles this layer sees to, also those that share an effect and those off the screen: the view has no 2D sprite for
## them.
func drawn_ids() -> PackedInt32Array:
	return _ids

func clear() -> void:
	for fx in effects.values():
		(fx as Node).queue_free()
	effects.clear()
	_ids.clear()
	_lit.clear()
