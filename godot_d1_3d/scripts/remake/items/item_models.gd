extends RefCounted

# The model of every item graphic (plan item 93), by the engine's _iCurs. The same mesh lies on the floor
# (item_host.gd) and is rendered as the bag picture (scripts/tools/render_item_icons.gd). Picture file and bridge curs_id
# are icurs + 12 (CURSOR_FIRSTITEM).
#
# A model takes 2 to 12 ms to build, so the game builds them on a background thread: request() asks for one, collect()
# (once per frame, main thread) turns finished ones into meshes, ready() tells whether one can be shown. mesh() builds on
# the spot, for tools and tests.

const Kit = preload("res://scripts/remake/items/item_kit.gd")
const Floor = preload("res://scripts/remake/items/item_floor.gd")
const FAMILIES := [
	preload("res://scripts/remake/items/models/weapons.gd"),
	preload("res://scripts/remake/items/models/armour.gd"),
	preload("res://scripts/remake/items/models/headgear.gd"),
	preload("res://scripts/remake/items/models/small.gd"),
]
const COLLECT_PER_FRAME := 3

static var _meshes := {}   # icurs -> ArrayMesh, or null when no family knows the graphic
static var _cells := {}    # icurs -> Vector2i, its size in the bag
static var _poses := {}    # icurs -> Transform3D, how it lies on the floor

static var _asked := {}    # icurs -> true, asked for in the background
static var _mutex := Mutex.new()   # guards the three below
static var _queue: Array[int] = []
static var _built: Array = []      # [icurs, built parts]
static var _stop := false
static var _task := -1


static func has(icurs: int) -> bool:
	return mesh(icurs) != null


static func mesh(icurs: int) -> ArrayMesh:
	if not _meshes.has(icurs):
		_take(icurs, _build(icurs))
	return _meshes[icurs]


static func cells(icurs: int) -> Vector2i:
	mesh(icurs)
	return _cells.get(icurs, Vector2i.ONE)


static func floor_pose(icurs: int) -> Transform3D:
	mesh(icurs)
	return _poses.get(icurs, Transform3D.IDENTITY)


## Can be shown now, without building anything.
static func ready(icurs: int) -> bool:
	return _meshes.get(icurs) != null


## An item that can be shown now, or -1.
static func any_ready() -> int:
	for icurs: int in _meshes:
		if _meshes[icurs] != null:
			return icurs
	return -1


## `first`: before everything that waits already (an item that lies on the floor now).
static func request(icurs: int, first := true) -> void:
	if _meshes.has(icurs):
		return
	if _asked.has(icurs) and not first:
		return
	_mutex.lock()
	var at := _queue.find(icurs)
	if at >= 0 and first:
		_queue.remove_at(at)
		_queue.push_front(icurs)
	elif not _asked.has(icurs):
		if first:
			_queue.push_front(icurs)
		else:
			_queue.append(icurs)
	_mutex.unlock()
	_asked[icurs] = true
	_start()


## Everything the engine can drop, while the level opens: a dropped item is there from its first frame.
static func warm() -> void:
	for icurs in Floor.KIND_OF.size():
		request(icurs, false)


## Main thread, once per frame.
static func collect() -> void:
	if _task < 0:
		return
	for i in COLLECT_PER_FRAME:
		_mutex.lock()
		var row: Array = [] if _built.is_empty() else _built.pop_front()
		_mutex.unlock()
		if row.is_empty():
			break
		if not _meshes.has(row[0]):
			_take(row[0], row[1])
	if WorkerThreadPool.is_task_completed(_task):
		_mutex.lock()
		var left := not _queue.is_empty()
		var done := _built.is_empty()
		_mutex.unlock()
		if left or done:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			if left:
				_start()


## The game closes: at most the model in hand is finished.
static func stop() -> void:
	if _task < 0:
		return
	_mutex.lock()
	_stop = true
	_queue.clear()
	_mutex.unlock()
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_stop = false
	for row: Array in _built:
		if not _meshes.has(row[0]):
			_take(row[0], row[1])
	_built.clear()
	_asked.clear()


static func _start() -> void:
	if _task < 0:
		_task = WorkerThreadPool.add_task(_work, false, "Definitive item models")


static func _work() -> void:
	while true:
		_mutex.lock()
		var icurs := -1 if _stop or _queue.is_empty() else _queue.pop_front() as int
		_mutex.unlock()
		if icurs < 0:
			return
		var parts := _build(icurs)
		_mutex.lock()
		_built.append([icurs, parts])
		_mutex.unlock()


static func _build(icurs: int) -> Dictionary:
	for family: GDScript in FAMILIES:
		var k: Kit = family.build(icurs)
		if k != null:
			var surface := k.arrays()
			return {"surface": surface, "cells": k.cells(), "pose": Floor.pose(icurs, surface[Mesh.ARRAY_VERTEX])}
	return {}


static func _take(icurs: int, parts: Dictionary) -> void:
	_meshes[icurs] = null if parts.is_empty() else Kit.mesh_of(parts["surface"])
	if not parts.is_empty():
		_cells[icurs] = parts["cells"]
		_poses[icurs] = parts["pose"]
