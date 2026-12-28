extends RefCounted

## Where the names of the things on the floor may stand on a phone (plan item 88): beside the touch controls and whole on
## the glass. The game view (native_25d_view.gd) asks once a frame for every name; all in px of the screen.

const CIRCLES := ["main", "skill0", "skill1", "skill2", "skill3", "skill4", "life", "rejuv", "mana", "portal", "names", "menu", "bag", "hero", "demons"]
const GAP_MM := 0.5          # between a name and a control
const EDGE_MM := 1.0
const NUMBERS_MM := 2.6      # life and mana in numbers over the stick's ring (touch_stick.gd)

var _glass := Rect2()        # without the camera's strip
var _open := Rect2()         # the middle, where no control is: most names are there, and nothing more is looked at
var _at := PackedVector2Array()
var _r := PackedFloat32Array()
var _boxes: Array[Rect2] = [] # the minimap, the numbers
var _taken: Array[Rect2] = []


## `layout`: TouchLayout.make()'s places.
func _init(layout: Dictionary, screen: Vector2, safe: Rect2) -> void:
	var mm: float = layout["mm"]
	_glass = (safe if safe.has_area() else Rect2(Vector2.ZERO, screen)).grow(-EDGE_MM * mm)
	var stick: Vector2 = layout["stick"]["at"]
	var ring: float = layout["ring"]
	var numbers := Rect2(stick - Vector2(ring, ring + NUMBERS_MM * mm), Vector2(ring * 2.0, NUMBERS_MM * mm))
	_boxes = [layout["map"].grow(GAP_MM * mm), numbers.grow(GAP_MM * mm)]
	_at.append(stick)
	_r.append(ring + GAP_MM * mm)
	for part: String in CIRCLES:
		_at.append(layout[part]["at"])
		_r.append(layout[part]["r"] + GAP_MM * mm)
	var middle := _glass.get_center().x
	var left := _glass.position.x
	var right := minf(_glass.end.x, _boxes[0].position.x)
	for i in _at.size():
		if _at[i].x < middle:
			left = maxf(left, _at[i].x + _r[i])
		else:
			right = minf(right, _at[i].x - _r[i])
	_open = Rect2(left, _glass.position.y, maxf(right - left, 0.0), _glass.size.y)


## A new frame: no name is anywhere yet.
func start() -> void:
	_taken.clear()


## True when the name can stay where it is; the names that cannot are placed after all of these.
func stays(label: Rect2) -> bool:
	if not _open.encloses(label) and (not _glass.encloses(label) or _hit(label)):
		return false
	_taken.append(label)
	return true


## The nearest place for a name: whole on the glass as long as its item is, not under a control, not on another name.
## `item`: where the thing lies. One that walks out of the picture takes its name along.
func place(label: Rect2, item: Vector2) -> Rect2:
	var room := _glass.expand(item)
	var to := Rect2(label.position.clamp(room.position, (room.end - label.size).max(room.position)), label.size)
	if to.intersects(_glass):
		var free := _nearest(to, label.position, _taken)
		if free == Vector2.INF:
			free = _nearest(to, label.position, [])      # rather on another name than under a control
		if free != Vector2.INF:
			to.position = free
	to.position = to.position.round()
	_taken.append(to)
	return to


func _hit(label: Rect2) -> bool:
	for box in _boxes:
		if box.intersects(label):
			return true
	for i in _at.size():
		if _at[i].distance_squared_to(_at[i].clamp(label.position, label.end)) < _r[i] * _r[i]:
			return true
	return false


# Straight up or down, or straight to a side: what ends nearer to where the name belongs. INF: there is no free place.
func _nearest(label: Rect2, belongs: Vector2, names: Array[Rect2]) -> Vector2:
	var side := label.position + Vector2(_slide(label, 0, names), 0)
	var high := label.position + Vector2(0, _slide(label, 1, names))
	var to := side if side.distance_squared_to(belongs) < high.distance_squared_to(belongs) else high
	return to if to.is_finite() else Vector2.INF


# How far the name must go along one axis (0 across, 1 down) until nothing covers it; INF: there is no such place.
func _slide(label: Rect2, axis: int, names: Array[Rect2]) -> float:
	var other := 1 - axis
	var size := label.size[axis]
	var spans := PackedVector2Array()        # from where to where its corner must not be
	for i in _at.size():
		var aside := _at[i][other] - clampf(_at[i][other], label.position[other], label.end[other])
		if absf(aside) < _r[i]:
			var reach := sqrt(_r[i] * _r[i] - aside * aside)
			spans.append(Vector2(_at[i][axis] - reach - size, _at[i][axis] + reach))
	for box: Rect2 in _boxes + names:
		if box.position[other] < label.end[other] and box.end[other] > label.position[other]:
			spans.append(Vector2(box.position[axis] - size, box.end[axis]))
	var from := label.position[axis]
	var best := INF
	for k in spans.size() * 2 + 1:
		var to := from if k == spans.size() * 2 else (floorf(spans[k >> 1].x) if k % 2 == 0 else ceilf(spans[k >> 1].y))
		if absf(to - from) >= absf(best) or (to != from and (to < _glass.position[axis] or to + size > _glass.end[axis])):
			continue
		var free := true
		for s in spans:
			if to > s.x and to < s.y:
				free = false
				break
		if free:
			best = to - from
	return best
