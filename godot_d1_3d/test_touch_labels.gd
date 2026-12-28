extends SceneTree

# Plan item 88: no item's name on the floor stands under a touch control or over the edge of the glass. Engine-free.

const Layout := preload("res://scripts/ui/touch/touch_layout.gd")
const LabelRoom := preload("res://scripts/ui/touch/touch_label_room.gd")
const ScreenNames := preload("res://scripts/ui/touch/screen_names.gd")
const View := preload("res://scripts/native_25d_view.gd")

# name -> [screen, px per mm], as in test_touch_layout.gd
# The Town layer, with what the view asks it here.
class People:
	extends Node
	var building := false
	var places := []         # [Label, where it belongs, the feet]
	func name_places() -> Array:
		return places


const SCREENS := {
	"owner's phone": [Vector2(2772, 1280), 17.6], "small": [Vector2(1280, 720), 11.6], "20:9": [Vector2(2400, 1080), 16.0],
	"tablet, 4:3": [Vector2(2048, 1536), 10.4],
}
const CIRCLES := ["main", "skill0", "skill1", "skill2", "skill3", "skill4", "life", "rejuv", "mana", "portal", "names", "menu", "bag", "hero", "demons"]
const NAMES_MM := [Vector2(9, 3.4), Vector2(17, 3.4), Vector2(38, 3.4)]      # "Cap", "Broad Axe", a magic item's long name

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS: " if cond else "  FAIL: ") + what)
	if not cond:
		_fails += 1


# The controls a label at this place is under, or nearer to than `gap`.
func _covered_by(l: Dictionary, box: Rect2, gap := 0.0) -> Array:
	var out := []
	for part in ["stick"] + CIRCLES:
		var r: float = l["ring"] if part == "stick" else l[part]["r"]
		if l[part]["at"].distance_to(l[part]["at"].clamp(box.position, box.end)) < r + gap:
			out.append(part)
	if l["map"].grow(gap).intersects(box):
		out.append("map")
	var numbers := Rect2(l["stick"]["at"] - Vector2(l["ring"], l["ring"] + 2.6 * l["mm"]), Vector2(l["ring"] * 2.0, 2.6 * l["mm"]))
	if numbers.grow(gap).intersects(box):
		out.append("life and mana in numbers")        # touch_stick.gd writes them over its ring
	return out


# Where the view puts a label by itself: over its item.
func _over(item: Vector2, size: Vector2, mm: float) -> Rect2:
	return Rect2((item - Vector2(size.x * 0.5, size.y + 1.5 * mm)).round(), size)


func _init() -> void:
	for name: String in SCREENS:
		_test_everywhere(name, SCREENS[name][0], SCREENS[name][1])
	_test_shortest_way()
	_test_edges()
	_test_two_names()
	_run_view.call_deferred()


func _room(screen: Vector2, px_mm: float, safe := Rect2()) -> Array:
	var l := Layout.make(screen, px_mm, safe)
	return [LabelRoom.new(l, screen, safe), l]


func _test_everywhere(name: String, screen: Vector2, px_mm: float) -> void:
	var safe := Rect2(Vector2(5.0 * px_mm, 0), screen - Vector2(5.0 * px_mm, 0))
	var made := _room(screen, px_mm, safe)
	var room: LabelRoom = made[0]
	var l: Dictionary = made[1]
	var mm: float = l["mm"]
	var under := []
	var out := []
	var moved_for_nothing := []
	var far := 0.0
	var far_at := []
	var helped := 0
	for size_mm: Vector2 in NAMES_MM:
		var size := (size_mm * mm).round()
		for x in range(int(safe.position.x), int(safe.end.x), 23):
			for y in range(0, int(screen.y), 19):
				var item := Vector2(x, y)
				var plain := _over(item, size, mm)
				var to := room.place(plain, item)
				room.start()
				var needs: bool = not _covered_by(l, plain, 0.5 * mm).is_empty() or not safe.encloses(plain)
				helped += int(needs)
				if not _covered_by(l, to).is_empty():
					under.append([item, _covered_by(l, to)])
				if not safe.encloses(to):
					out.append(item)
				if not needs and to.position.distance_to(plain.position) > 1.6 * mm:
					moved_for_nothing.append(item)
				var way := to.position.distance_to(plain.position) / mm
				if way > far:
					far = way
					far_at = [size_mm, (item / mm).round(), ((to.position - plain.position) / mm).round()]
	_ok(helped > 100, "%s: places tried where a name stood under a control or over the edge: %d" % [name, helped])
	_ok(under.is_empty(), "%s: no name under a control (%d, e.g. %s)" % [name, under.size(), under.slice(0, 2)])
	_ok(out.is_empty(), "%s: whole on the glass, beside the camera (%d, e.g. %s)" % [name, out.size(), out.slice(0, 2)])
	_ok(moved_for_nothing.is_empty(), "%s: a name in nobody's way stays (%d, e.g. %s)" % [name, moved_for_nothing.size(), moved_for_nothing.slice(0, 2)])
	# the longest name, of a thing in the corner under the main button: past all five skills
	_ok(far < 42.0, "%s: farthest way %.1f mm %s" % [name, far, far_at])


# Over a potion's rim: up is nearest. At the stick's right rim: to the right.
func _test_shortest_way() -> void:
	var made := _room(Vector2(2772, 1280), 17.6)
	var l: Dictionary = made[1]
	var at: Vector2 = l["stick"]["at"]
	var size := Vector2(300, 60)
	var top := Rect2((l["life"]["at"] + Vector2(-150, -l["life"]["r"] - 40)).round(), size)
	var to: Rect2 = made[0].place(top, top.get_center() + Vector2(0, 60))
	_ok(to.position.x == top.position.x and to.position.y < top.position.y and to.position.y > top.position.y - 40, "over a potion's rim: a little up (%s)" % (to.position - top.position))
	made[0].start()
	var side := Rect2(at + Vector2(l["ring"] - 20, -30), size)
	to = made[0].place(side, side.get_center() + Vector2(0, 60))
	_ok(to.position.y == side.position.y and to.position.x > side.position.x and to.position.x < side.position.x + 40, "at its side: a little to the right (%s)" % (to.position - side.position))


# An item that walks out of the picture takes its name along: no jump, and no names of far items along the edge.
func _test_edges() -> void:
	var screen := Vector2(2772, 1280)
	var room: LabelRoom = _room(screen, 17.6)[0]
	var size := Vector2(300, 60)
	var jump := 0.0
	var last := Vector2.INF
	for x in range(400, -400, -4):
		var item := Vector2(x, 640)
		var to := room.place(_over(item, size, 17.6), item)
		room.start()
		if last != Vector2.INF:
			jump = maxf(jump, to.position.distance_to(last))
		last = to.position
	_ok(jump <= 6.0, "over the left edge without a jump (%.1f px at a time)" % jump)
	_ok(last.x + size.x < 0.0, "an item far outside has its name outside (%.0f)" % (last.x + size.x))
	var above := Vector2(1386, -200)
	_ok(room.place(_over(above, size, 17.6), above).end.y < 0.0, "above the picture too")
	room.start()
	var under_top := Vector2(1386, 20)
	_ok(room.place(_over(under_top, size, 17.6), under_top).position.y >= 0.0, "an item at the upper edge: its name is on the glass")


# Two items under the stick: their names do not end up on each other, nor on one that was there.
func _test_two_names() -> void:
	var made := _room(Vector2(2772, 1280), 17.6)
	var room: LabelRoom = made[0]
	var at: Vector2 = made[1]["stick"]["at"]
	var size := Vector2(300, 60)
	var boxes := []
	for k in 3:
		var item := at + Vector2(10 * k, 40 + 5 * k)
		boxes.append(room.place(_over(item, size, 17.6), item))
	_ok(not boxes[0].intersects(boxes[1]) and not boxes[1].intersects(boxes[2]) and not boxes[0].intersects(boxes[2]), "three names from under the stick stand apart: %s" % [boxes])
	_ok(boxes.all(func(b): return _covered_by(made[1], b).is_empty()), "and none under a control")
	room.start()
	var first := at + Vector2(0, 40)
	_ok(room.place(_over(first, size, 17.6), first) == boxes[0], "a new frame begins with an empty glass")


# --- the game view uses it ---------------------------------------------------------------------------------------------

func _run_view() -> void:
	root.size = Vector2i(2400, 1080)
	var screen := root.get_visible_rect().size
	var view = View.new()
	view.set_process(false)
	root.add_child(view)
	view.set_process(false)
	var camera := Camera2D.new()
	view.add_child(camera)
	view.camera = camera
	camera.zoom = Vector2(2, 2)
	camera.position = Vector2(1000, 3000)
	var px_mm := screen.length() / 6.83 / 25.4
	var l := Layout.make(screen, px_mm, Rect2())
	# item 1 under the stick, item 2 free, both with a 200 x 40 px name; item 3 is free, its name is under the stick's rim
	var spots := {1: l["stick"]["at"], 2: screen / 2.0}
	for id in spots:
		var node := Node2D.new()
		node.position = (spots[id] - screen / 2.0) / 2.0 + camera.position
		var label := Label.new()
		label.name = "Label"
		label.scale = Vector2(0.5, 0.5)
		label.size = Vector2(200, 40)
		label.set_meta(&"at", Vector2(-50, -30))
		node.add_child(label)
		view.add_child(node)
		view.item_nodes[id] = node
	var boxes := func() -> Dictionary:
		view._snap_item_labels()
		var out := {}
		for id in spots:
			var node: Node2D = view.item_nodes[id]
			var label: Label = node.get_node("Label")
			out[id] = Rect2(((node.global_position + label.position - camera.position) * 2.0 + screen / 2.0), label.size)
		return out
	var pc: Dictionary = boxes.call()
	_ok(not _covered_by(l, pc[1]).is_empty() and pc[1].position.distance_to(spots[1] + Vector2(-100, -60)) < 1.0, "on the PC a name stays over its item")
	view.label_room = LabelRoom.new(l, screen, Rect2())
	var phone: Dictionary = boxes.call()
	_ok(_covered_by(l, phone[1]).is_empty(), "with the touch controls it comes out from under the stick (%s)" % phone[1])
	_ok(phone[2].position.distance_to(pc[2].position) < 0.01, "the other stays where it was")
	_ok(phone[1].position.distance_to(phone[1].position.round()) < 0.01, "on whole pixels, so its letters stay sharp")
	var again: Dictionary = boxes.call()
	_ok(again[1].position.distance_to(phone[1].position) < 0.01, "the next frame puts it at the same place")
	# on a phone the names lie on the screen itself (screen_names.gd): the same places, one to one
	var names := ScreenNames.new()
	root.add_child(names)
	view.names_on = names
	for id in spots:
		var node: Node2D = view.item_nodes[id]
		var label: Label = node.get_node("Label")
		node.remove_child(label)
		label.scale = Vector2.ONE
		names.take(label)
		node.set_meta(&"label", label)
	view._snap_item_labels()
	for id in spots:
		var label: Label = view.item_nodes[id].get_meta(&"label")
		_ok(label.visible and label.get_global_rect().position.distance_to(phone[id].position) < 0.01, "on the screen itself name %d is at the same place (%s)" % [id, label.get_global_rect()])
	view.item_nodes[2].visible = false
	view._snap_item_labels()
	_ok(not view.item_nodes[2].get_meta(&"label").visible and view.item_nodes[1].get_meta(&"label").visible, "and goes when its item goes")
	# the townsmen's, which the Town layer writes over their heads
	view.item_nodes[2].visible = true
	view.item_nodes[2].get_meta(&"label").visible = true
	var town := People.new()
	view.add_child(town)
	view.remake_layer = town
	var size := Vector2(320, 44)
	var mm: float = l["mm"]
	var heads := {"in the open": screen * Vector2(0.45, 0.3), "under the menu": l["bag"]["at"] + Vector2(0, 6) * mm, "under the stick": l["stick"]["at"] + Vector2(0, -4) * mm,
		"under the main button": l["main"]["at"], "under the map": l["map"].get_center(), "cut off on the left": Vector2(40, screen.y * 0.35)}
	for who: String in heads:
		var label := Label.new()
		names.take(label)
		label.size = size
		town.places.append([label, Rect2((heads[who] - size / 2.0).round(), size), heads[who] + Vector2(0, 5) * mm])
	for frame in 2:
		for p: Array in town.places:
			p[0].position = p[1].position       # as the layer puts them, every frame
		view._snap_item_labels()
	var i := 0
	for who: String in heads:
		var got := Rect2(town.places[i][0].position, size)
		_ok(_covered_by(l, got).is_empty() and Rect2(Vector2.ZERO, screen).encloses(got), "a townsman's name %s can be read (%s)" % [who, got])
		if who == "in the open":
			_ok(got == town.places[i][1], "and there it stays over the head")
		for j in i:
			_ok(not got.intersects(Rect2(town.places[j][0].position, size)), "nor is it on another's (%s, %s)" % [who, heads.keys()[j]])
		i += 1
	# a thing on the floor whose name is just where the one from under the main button went
	var main: Array = town.places[heads.keys().find("under the main button")]
	var there := Rect2(main[0].position, size)
	view.item_nodes[2].position = (there.position + Vector2(100, 60) - screen / 2.0) / 2.0 + camera.position
	view._snap_item_labels()
	var thing := Rect2(view.item_nodes[2].get_meta(&"label").position, view.item_nodes[2].get_meta(&"label").size)
	_ok(thing.intersects(there) and not thing.intersects(Rect2(main[0].position, size)), "nor on that of a thing on the floor (%s, %s)" % [thing, main[0].position])
	town.places = [[town.places[0][0], Rect2(Vector2(-900, 300), size), Vector2(-740, 400)]]
	view._snap_item_labels()
	_ok(town.places[0][0].position.x < -size.x, "who is far outside keeps the name there (%s)" % town.places[0][0].position)
	view.label_room = null
	town.places[0][0].position = Vector2(-5, -5)
	view._snap_item_labels()
	_ok(town.places[0][0].position == Vector2(-5, -5), "without the touch controls nobody's name is moved")
	view.remake_layer = null
	names.free()
	view.free()
	print("ALL PASS: test_touch_labels" if _fails == 0 else "test_touch_labels FAILED")
	quit(1 if _fails > 0 else 0)
