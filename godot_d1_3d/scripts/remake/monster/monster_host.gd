class_name RemakeMonsterHost
extends Node3D

# The monsters of a Remake dungeon layer (plan 2026-12-13-remake-cathedral-monsters-spells.md, Task 4): one
# RemakeMonsterFigure per engine monster id, created on first sight, driven every frame from the engine's state,
# freed when the engine stops listing it, and rebuilt when an id comes back as another type. The engine decides
# everything (GEMINI.md Rule #8); a monster whose type has no figure, or whose figure is still loading, is left to the
# view's 2D sprite (never invisible). drawn_ids() names the monsters this host draws, so the view hides only
# their 2D nodes.

const Figure = preload("res://scripts/remake/monster/monster_figure.gd")
const Families = preload("res://scripts/remake/monster/monster_families.gd")
const Poses = preload("res://scripts/remake/figures/figure_poses.gd")
const Silhouette = preload("res://scripts/remake/silhouette.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")

## Only monsters on the visible screen plus SCREEN_MARGIN on every side are built, posed and shown (plan item 67:
## with a fixed 16-unit radius, far corpses and monsters lit by lava showed their old 2D art). Without a camera
## (tests, captures) VIEW_RADIUS world units around the hero stand in. Beyond LOD_RADIUS they animate every other
## frame. Corpses use the same test.
const VIEW_RADIUS := 16.0
const SCREEN_MARGIN := 0.1
const LOD_RADIUS := 9.0
const DARK_RATE := 8   # a monster in the engine's full dark cannot be made out: posed in every eighth frame (plan item 88)
const HALF_RATE_DELTA := 1.0 / 100.0   # s: above 100 fps every figure poses on alternate frames (plan item 1)

const CROWD := 24       # more figures than this pose on alternate frames: 30 a second on a phone, where the original has 20 (plan item 88)

var figures: Dictionary = {}   # engine monster id -> RemakeMonsterFigure
var poses := Poses.new()       # what the figures share
var focus := Vector3.ZERO      # the hero's world position (set by the layer each frame)
var camera: Camera3D = null    # the layer's camera (set by the layer); null: the radius test
var _frame := 0
var _lod_delta: Dictionary = {}   # engine monster id -> delta saved while skipped
var _types: Dictionary = {}    # engine monster id -> engine monster type of its figure
var corpses: Dictionary = {}   # Vector2i cell -> RemakeMonsterFigure held in its last death pose
var _corpse_keys: Dictionary = {}   # Vector2i cell -> "name|dir" the corpse figure was built for

func _init() -> void:
	name = "RemakeMonsters"

## D1DE_REMAKE_MONSTERS=0 (measurement only: the frame cost with and without the figures) leaves every monster 2D.
static var _off := OS.get_environment("D1DE_REMAKE_MONSTERS") == "0"

static func drawable(monster_type: int) -> bool:
	if _off:
		return false
	return not Families.family_of(monster_type).is_empty()

## monsters: [{"id", "type", "name", "world" (Vector3), "dir", "action", "anim_frame", "mode", "is_visible", "dark", "covered", "own"}], the engine's
## list this frame. covered: a wall may stand in front of it; own: it fights for the hero.
func update(delta: float, monsters: Array) -> void:
	_frame += 1
	var seen := {}
	var screen := RemakeProjection.Screen.new(camera, SCREEN_MARGIN) if _has_camera() else null
	var crowd := figures.size() > CROWD
	for m: Dictionary in monsters:
		var id := int(m.get("id", -1))
		var t := int(m.get("type", -1))
		if id < 0 or not drawable(t) or not Figure.ready(t):   # ready() also starts loading what stands anywhere on the level
			continue
		var w: Vector3 = m.get("world", Vector3.ZERO)
		var d := Vector2(w.x - focus.x, w.z - focus.z).length()
		if not (screen.has(w) if screen != null else d <= VIEW_RADIUS):
			continue   # off screen: no figure (freed below if it had one), the 2D node stays
		seen[id] = true
		var f: Figure = figures.get(id, null)
		if f != null and int(_types.get(id, -1)) != t:
			f.queue_free()
			figures.erase(id)
			f = null
		if f == null:
			f = Figure.new(t, str(m.get("name", "")))
			f.poses = poses
			add_child(f)
			figures[id] = f
			_types[id] = t
			_lod_delta[id] = 0.0
			f.set_shape(_shape_of(m))
			f.drive(delta, m)
			continue
		f.set_shape(_shape_of(m))
		# LOD: past LOD_RADIUS, in a crowd, and for every figure while frames are shorter than HALF_RATE_DELTA (plan item 1), a
		# figure poses on alternate frames (the engine animates at 20 fps; 144 fps poses at 72 Hz) and only moves on
		# the others, so a walk stays smooth
		var rate := DARK_RATE if bool(m.get("dark", false)) else 2 if crowd or d > LOD_RADIUS or delta < HALF_RATE_DELTA else 1
		if (_frame + id) % rate != 0:
			_lod_delta[id] = float(_lod_delta.get(id, 0.0)) + delta
			f.position = w
			continue
		f.drive(delta + float(_lod_delta.get(id, 0.0)), m)
		_lod_delta[id] = 0.0
	for id: int in figures.keys():
		if not seen.has(id):
			(figures[id] as Node).queue_free()
			figures.erase(id)
			_types.erase(id)
			_lod_delta.erase(id)

# Its shape through the wall, only where the hero could see it.
static func _shape_of(m: Dictionary) -> ShaderMaterial:
	if not bool(m.get("covered", false)) or bool(m.get("dark", false)) or not bool(m.get("is_visible", true)):
		return null
	return Silhouette.of(Silhouette.OWN if bool(m.get("own", false)) else Silhouette.ENEMY, true)

## On the screen (plus SCREEN_MARGIN) when the layer gave a camera, else within VIEW_RADIUS of the hero.
func in_view(w: Vector3, dist: float) -> bool:
	return RemakeProjection.on_screen(camera, w, SCREEN_MARGIN) if _has_camera() else dist <= VIEW_RADIUS

func _has_camera() -> bool:
	return camera != null and is_instance_valid(camera) and camera.is_inside_tree()

## Ids of the monsters drawn here (in the tree, visible or still fading); the view hides their 2D nodes.
func drawn_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	for id: int in figures:
		var f: Figure = figures[id]
		if is_instance_valid(f) and f.is_inside_tree():
			out.append(id)
	return out

## corpses: get_active_corpses() ({tile_x, tile_y, dir, monster_name, monster_type}). One still figure per cell, in its
## family's last death pose, on a blood pool (flesh families). The engine's monster type picks the family, so a unique
## (Bonehead Keenaxe, Gharbad) lies as its base type (plan item 50); an old bridge without the type falls back to the
## name. Anything else is left to the 2D corpse.
func update_corpses(list: Array) -> void:
	var seen := {}
	for c: Dictionary in list:
		var cell := Vector2i(int(c.get("tile_x", -1)), int(c.get("tile_y", -1)))
		var t := int(c.get("monster_type", -1))
		if t < 0:
			t = Families.type_of_name(str(c.get("monster_name", "")))
		if cell.x < 0 or not drawable(t) or not Figure.ready(t):
			continue
		var cw := RemakeProjection.hero_world(float(cell.x), float(cell.y))
		if not in_view(cw, Vector2(cw.x - focus.x, cw.z - focus.z).length()):
			continue
		seen[cell] = true
		var key := "%d|%d" % [t, int(c.get("dir", 0))]
		if corpses.has(cell) and _corpse_keys.get(cell, "") == key:
			continue
		if corpses.has(cell):
			(corpses[cell] as Node).queue_free()
		var f := Figure.new(t, str(c.get("monster_name", "")))
		add_child(f)
		f.drive(0.0, {"action": "STAND", "anim_frame": 0, "dir": int(c.get("dir", 0)), "world": RemakeProjection.hero_world(float(cell.x), float(cell.y))})
		f.hold_death()
		f.add_blood_pool(cell.x * 131 + cell.y * 17)
		corpses[cell] = f
		_corpse_keys[cell] = key
	for cell: Vector2i in corpses.keys():
		if not seen.has(cell):
			(corpses[cell] as Node).queue_free()
			corpses.erase(cell)
			_corpse_keys.erase(cell)

## Cells whose corpse is drawn here; the view hides those 2D corpses.
func drawn_corpse_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in corpses:
		if is_instance_valid(corpses[cell]) and (corpses[cell] as Node).is_inside_tree():
			out.append(cell)
	return out

func clear() -> void:
	for f in figures.values():
		(f as Node).queue_free()
	figures.clear()
	_types.clear()
	for f in corpses.values():
		(f as Node).queue_free()
	corpses.clear()
	_corpse_keys.clear()
	poses.clear()
