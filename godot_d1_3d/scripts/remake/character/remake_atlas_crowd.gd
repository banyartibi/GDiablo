extends RefCounted

# Dev-only stand-in crowd for the atlas perf run (plan 2026-12-06-remake-heroes, Tasks 7 and 15).
# REMAKE_CROWD=<n> (an environment variable, never a key: GEMINI.md Rule #7) puts n RemakeCharacters of mixed
# classes and gear in the shared atlas at LOD 1, standing on a ring around the hero, each walking a small circle,
# then attacking, then standing, in a CYCLE-second loop (phases staggered). They are not engine monsters: they
# only cost what 30+ atlas characters cost (stage render, drive, sprites, shadow discs). Built once; update()
# allocates nothing.

const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const RemakeGearState = preload("res://scripts/remake/character/remake_gear.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")

const MAX_COUNT := 64
const LOD := 1
const CYCLE := 4.0          # s: walk, attack, stand
const WALK_END := 2.5
const ATTACK_END := 3.5
const WALK_RADIUS := 0.6    # cells
const HANDS := [["sword", "shield_small"], ["sword", "shield_large"], ["sword_2h", ""], ["sword", ""], ["sword", "shield_medium"]]


class Entry:
	var slot := -1
	var node: Node2D
	var sprite: Sprite2D
	var shadow: Sprite2D
	var tex := AtlasTexture.new()
	var state := {"action": "STAND", "dir": 0, "is_walking": false, "world": Vector3.ZERO, "town": false}
	var base := Vector2.ZERO   # cell offset from the hero
	var phase := 0.0


var entries: Array[Entry] = []
var _atlas: Node = null
var _t := 0.0


static func count_from_env() -> int:
	var v := OS.get_environment("REMAKE_CROWD")
	if v == "" or not v.is_valid_int():
		return 0
	return clampi(v.to_int(), 0, MAX_COUNT)


## Plan item 1 (2026-12-21): the atlas crowd above runs only while no Remake 3D layer draws the hero, which since
## every dungeon theme has a layer is never in a dungeon. There REMAKE_CROWD feeds the layer's monster host n
## stand-in monsters instead (RemakeDungeonLayer.update_monsters), so the crowd run measures what 30 characters
## cost today: 3D monster figures in the real level. `types`: engine monster types to cycle through (the drawable
## ones); each stand-in walks a small circle on a ring 2-5 cells round the hero, every third one attacks in place.
## Ids start at STAND_IN_ID, far above the engine's monster ids, so no 2D node is ever hidden for one.
const STAND_IN_ID := 100000

static func monster_stand_ins(n: int, centre: Vector3, t: float, types: Array) -> Array:
	var out: Array = []
	if types.is_empty():
		return out
	for i in n:
		var ring := 2.0 + 3.0 * float(i % 4) / 3.0
		var a := TAU * float(i) / float(n)
		var home := centre + Vector3(cos(a) * ring, 0.0, sin(a) * ring)
		var attack := i % 3 == 0
		var w := t * 0.8 + float(i)
		var pos := home if attack else home + Vector3(cos(w), 0.0, sin(w)) * WALK_RADIUS
		var face := Vector2(-sin(w), cos(w)) if not attack else Vector2(centre.x - home.x, centre.z - home.z)
		var dir := posmod(int(round((face.angle() + PI * 0.75) / (PI * 0.25))), 8)
		out.append({"id": STAND_IN_ID + i, "type": int(types[i % types.size()]), "world": pos, "dir": dir,
			"action": "ATTACK" if attack else "WALK", "anim_frame": 1 + int(t * 12.0 + float(i)) % 8, "is_visible": true,
			"mode": -1, "name": ""})
	return out

## n stand-ins in `atlas`, their sprites under `parent` (the y-sorted 2D world) with `material`;
## make_shadow(name) -> Sprite2D builds each ground disc (native_25d_view.gd _new_ground_shadow).
func build(atlas: Node, parent: Node2D, n: int, material: Material, make_shadow: Callable) -> void:
	_atlas = atlas
	for i in n:
		var e := Entry.new()
		var c = RemakeCharacter.new(i % 6)
		var g := RemakeGearState.new()
		g.tier = (i / 6) % 3
		var hands: Array = HANDS[i % HANDS.size()]
		g.right = hands[0]
		g.left = hands[1]
		c.set_gear(g)
		e.slot = atlas.call("add", c, LOD)
		var ang := float(i) * 2.39996   # golden angle: an even ring
		var r := 2.5 + 1.5 * float(i % 4)
		e.base = Vector2(cos(ang), sin(ang)) * r
		e.phase = fposmod(float(i) * 0.37, 1.0) * CYCLE
		e.state["dir"] = i % 8
		e.node = Node2D.new()
		e.node.name = "RemakeCrowd%d" % i
		e.shadow = make_shadow.call("Shadow")
		e.node.add_child(e.shadow)
		e.sprite = Sprite2D.new()
		e.sprite.name = "Sprite"
		e.sprite.material = material
		e.sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		e.node.add_child(e.sprite)
		parent.add_child(e.node)
		entries.append(e)


## One frame: each stand-in's action and position from the loop, driven through the atlas and shown on its sprite.
func update(delta: float, hero_world: Vector3, feet_lift_px: float, pad_meta: String) -> void:
	if _atlas == null or not is_instance_valid(_atlas):
		return
	_t += delta
	for e in entries:
		var t := fposmod(_t + e.phase, CYCLE)
		var centre := hero_world + Vector3(e.base.x, 0.0, e.base.y)
		var ang := TAU * minf(t, WALK_END) / WALK_END
		var world := centre + Vector3(cos(ang), 0.0, sin(ang)) * WALK_RADIUS
		if t < WALK_END:
			e.state["action"] = "WALK"
			e.state["is_walking"] = true
		elif t < ATTACK_END:
			e.state["action"] = "ATTACK"
			e.state["is_walking"] = false
		else:
			e.state["action"] = "STAND"
			e.state["is_walking"] = false
		e.state["world"] = world
		_atlas.call("drive", e.slot, delta, e.state)
		_atlas.call("apply_to_sprite", e.slot, e.sprite, e.tex, feet_lift_px, pad_meta)
		var pos := RemakeProjection.world_to_view2d(world) + Vector2(0.0, feet_lift_px)
		if e.node.position != pos:
			e.node.position = pos


func dispose() -> void:
	for e in entries:
		if _atlas != null and is_instance_valid(_atlas):
			_atlas.call("remove", e.slot)
		if is_instance_valid(e.node):
			e.node.queue_free()
	entries.clear()
	_atlas = null
