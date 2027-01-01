extends "res://scripts/ui/touch/touch_part.gd"

## The rest of the glass, behind every control: a tap on something in the world does what a click would, a tap on bare
## floor does nothing, so a slipped thumb never walks the hero into a fight. Two fingers zoom.

const REACH_MM := 5.0
const STILL_MM := 3.0
const ZOOM := Vector2(1.0, 5.0)
const MAX_START_ZOOM := 2.5
const ZOOM_STEP := 0.05          # labels are lettered anew for every zoom
const START_HEIGHT := 640.0       # px of the 2D world from top to bottom: closer than on the PC, the same on every screen
const LABEL_MM := 2.0            # how tall an item's name is written at that zoom
const LABEL_PX := 12.0           # native_25d_view.gd: its size at zoom 1
const REST_MS := 450             # after an answer: a trembling second tap would be an attack or a step
const PORTALS := [6, 38]         # MissileGraphicID TownPortal, RedPortal
const DISARM := 5                # cursor_id
const TELEPORT := 9              # of every scroll that is aimed
const TELEPORT_SPELL := 23       # SpellID
const DARK := 15                 # the engine's light level of a cell nobody sees
const TOWNSMAN := 1000           # get_active_monsters_data(): his type starts here
const TALL := {"monster": 56.0, "talk": 56.0, "object": 30.0, "item": 6.0, "way": 20.0}   # px of the 2D world, from the feet up
## A monster is meant before an item, an item before the rest, if they are this close to each other.
const BEFORE_MM := 1.0


## The finger that makes a tap a pinch.
class Second extends "res://scripts/ui/touch/touch_part.gd":
	var world: Control = null

	func hit(_p: Vector2) -> bool:
		return true

	func press(p: Vector2) -> void:
		world.second_down(p)

	func drag(p: Vector2) -> void:
		world.second_moved(p)

	func release(_p: Vector2) -> void:
		world.second_up()

	func cancel() -> void:
		world.second_up()


var second := Second.new()
var view := Callable()
var screen := Vector2.ZERO
var asks := 0                    # the engine's cursor_id while a scroll or a skill waits for a place here (TouchTarget), else 0
var clock := Callable()

var _bridge: Object = null
var _down_at := Vector2.ZERO
var _finger := Vector2.ZERO
var _finger2 := Vector2.ZERO
var _held := false
var _held2 := false
var _tap := false
var _apart := 0.0
var _zoom := 1.0
var _rest_until := 0


static func start_zoom(p_screen: Vector2) -> float:
	return clampf(snappedf(p_screen.y / START_HEIGHT, ZOOM_STEP), ZOOM.x, MAX_START_ZOOM)


func label_scale() -> float:
	return clampf(LABEL_MM * mm / (LABEL_PX * start_zoom(screen)), 1.0, 2.0)


func setup(bridge: Object, p_view: Callable) -> void:
	_bridge = bridge
	view = p_view
	shares = true
	second.world = self


func hit(_p: Vector2) -> bool:
	return true


func press(p: Vector2) -> void:
	_held = true
	_down_at = p
	_finger = p
	_tap = not _held2


func drag(p: Vector2) -> void:
	_finger = p
	if p.distance_to(_down_at) > STILL_MM * mm:
		_tap = false
	_pinch()


func release(p: Vector2) -> void:
	_held = false
	if _tap and clock.call() >= _rest_until:
		if asks > 0:
			_answer(p)
		elif not _bridge.has_held_item():
			_do(nearest(p))
	_tap = false


func cancel() -> void:
	_held = false
	_tap = false


func second_down(p: Vector2) -> void:
	_held2 = true
	_tap = false
	_finger2 = p
	_apart = maxf(_finger.distance_to(p), 1.0)
	_zoom = view.call().camera_zoom()


func second_moved(p: Vector2) -> void:
	_finger2 = p
	_pinch()


func second_up() -> void:
	_held2 = false


func _pinch() -> void:
	if _held and _held2:
		view.call().set_zoom(clampf(snappedf(_zoom * _finger.distance_to(_finger2) / _apart, ZOOM_STEP), ZOOM.x, ZOOM.y))


# --- what is meant -----------------------------------------------------------------------------------------------------

func _do(thing: Dictionary) -> void:
	if thing.is_empty():
		return
	var cell: Vector2i = thing["cell"]
	match thing["kind"]:
		"monster":
			_bridge.interact_with_monster(thing["id"])
		"talk":
			_bridge.talk_to_towner(thing["id"])
		"item":
			_bridge.interact_with_item(thing["id"], cell.x, cell.y)
		"object":
			_bridge.interact_with_object(thing["id"], cell.x, cell.y)
		"way":
			_bridge.walk_to_tile(cell.x, cell.y)


# The place a scroll or a skill waits for. Where it needs a thing, a tap beside it leaves the question open.
func _answer(p: Vector2) -> void:
	var v = view.call() if view.is_valid() else null
	if v == null:
		return
	var thing := {}
	match asks:
		DISARM:
			thing = nearest(p, ["object"])
			if thing.is_empty():
				return
			_bridge.interact_with_object(thing["id"], thing["cell"].x, thing["cell"].y)
		TELEPORT:
			if _bridge.get_cursor_spell() != TELEPORT_SPELL:
				thing = nearest(p, ["monster"])
			_bridge.use_cursor_at(thing.get("cell", _cell_at(v, p)))
		_:
			thing = nearest(p, ["monster", "item", "object"])
			if thing.is_empty():
				return
			_bridge.use_cursor_at(thing["cell"])
	_rest_until = clock.call() + REST_MS


## The thing a tap at `p` means, or nothing within reach; of these kinds, if any are named. The lists are only read when a finger taps.
func nearest(p: Vector2, kinds := []) -> Dictionary:
	var v = view.call() if view.is_valid() else null
	if v == null:
		return {}
	var town: bool = v.is_town_level()
	var light: PackedByteArray = _bridge.get_dungeon_light_grid()
	var best := {}
	var best_mm := INF
	for thing in _things(v, town):
		if not kinds.is_empty() and not thing["kind"] in kinds:
			continue
		var cell: Vector2i = thing["cell"]
		if not town and thing["kind"] != "monster" and light.size() >= 112 * 112 and light[cell.y * 112 + cell.x] >= DARK:
			continue
		var feet := _on_screen(v, _world(thing["at"]))
		var head: Vector2 = feet - Vector2(0, TALL[thing["kind"]] * _zoom_of(v))
		var way := p.distance_to(Geometry2D.get_closest_point_to_segment(p, feet, head)) / mm
		if thing["kind"] == "item":
			way = minf(way, _to_label(v, thing["id"], p) / mm)
		if way > REACH_MM:
			continue
		way += BEFORE_MM * (["monster", "item"].find(thing["kind"]) if thing["kind"] in ["monster", "item"] else 2)
		if way < best_mm:
			best_mm = way
			best = thing
	return best


func _things(v, town: bool) -> Array:
	var out := []
	for m: Dictionary in _bridge.get_active_monsters_data():
		if m["is_alive"] and m["is_visible"] and not m.get("is_own", false):
			var at := Vector2(m["pos_x"], m["pos_y"])
			out.append({"kind": "talk" if town and int(m["type"]) >= TOWNSMAN else "monster", "id": int(m["id"]), "cell": Vector2i(at.round()), "at": at})
	for i: Dictionary in _bridge.get_active_items():
		out.append(_thing("item", int(i["id"]), i["tile_x"], i["tile_y"]))
	for o: Dictionary in _bridge.get_active_objects():
		if o["selectable"]:
			out.append(_thing("object", int(o["id"]), o["tile_x"], o["tile_y"]))
	for t: Dictionary in _bridge.get_level_triggers():
		out.append(_thing("way", -1, t["x"], t["y"]))
	for m: Dictionary in _bridge.get_active_missiles():
		if int(m["type"]) in PORTALS:
			out.append(_thing("way", -1, m["tile_x"], m["tile_y"]))
	return out.filter(func(t): return Rect2i(0, 0, 112, 112).has_point(t["cell"]))


static func _thing(kind: String, id: int, x: int, y: int) -> Dictionary:
	return {"kind": kind, "id": id, "cell": Vector2i(x, y), "at": Vector2(x, y)}


static func _world(cell: Vector2) -> Vector2:
	return Vector2((cell.x - cell.y) * 32.0, (cell.x + cell.y) * 16.0 + 16.0)


static func _zoom_of(v) -> float:
	return v.camera_zoom()


func _on_screen(v, at: Vector2) -> Vector2:
	return (at - v.camera.position) * _zoom_of(v) + screen / 2.0


func _cell_at(v, p: Vector2) -> Vector2i:
	var at: Vector2 = (p - screen / 2.0) / _zoom_of(v) + v.camera.position
	var across := at.x / 32.0
	var down := (at.y - 16.0) / 16.0
	return Vector2i(roundi((down + across) / 2.0), roundi((down - across) / 2.0))


func _to_label(v, id: int, p: Vector2) -> float:
	var node: Node2D = v.item_nodes.get(id)
	var own: bool = node != null and node.has_meta(&"label")      # on the screen itself (screen_names.gd)
	var label: Label = node.get_meta(&"label") if own else node.get_node_or_null("Label") if node != null else null
	if label == null or not label.visible or not node.visible:
		return INF
	var from := label.position if own else _on_screen(v, node.position + label.position)
	var to := from + label.size * label.scale * (1.0 if own else _zoom_of(v))
	return p.distance_to(p.clamp(from, to))
