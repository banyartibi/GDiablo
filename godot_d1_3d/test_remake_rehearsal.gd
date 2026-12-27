extends SceneTree

# Plan item 88: what a fight brings on is drawn once under the Loading screen, so that its first firebolt, first dead
# monster and first item on the floor do not hold up the game. Engine-free.

const Rehearsal = preload("res://scripts/remake/fx/fx_rehearsal.gd")
const RemakeDungeonLayer = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const Fx = preload("res://scripts/remake/fx/missile_fx.gd")
const Host = preload("res://scripts/remake/fx/fx_host.gd")
const ItemModels = preload("res://scripts/remake/items/item_models.gd")
const ItemKit = preload("res://scripts/remake/items/item_kit.gd")
const GoldPile = preload("res://scripts/remake/items/gold_pile.gd")

const GRID := 112

var _failed := false


func _check(ok: bool, what: String) -> void:
	print(("  PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_cast()
	await _test_layer()
	print("RESULT: " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


func _test_cast() -> void:
	ItemModels.mesh(0)
	var r := Rehearsal.new(Vector3(10, 0, 10))
	root.add_child(r)
	var graphics := {}
	var lit := 0
	for fx in r.find_children("*", "Node3D", true, false).filter(func(n): return n is Fx):
		graphics[fx.graphic] = true
		lit += int(fx.light != null and fx.light.visible)
		_near(fx, "effect %d" % fx.graphic)
	_check(graphics.size() == Fx.SUPPORTED.size(), "every effect the game has: %d of %d" % [graphics.size(), Fx.SUPPORTED.size()])
	_check(lit > 0 and lit <= Host.MAX_FX_LIGHTS, "with light on the walls, no more lamps than in a fight: %d" % lit)
	var materials := {}
	for mi: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
		materials[mi.material_override] = true
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				materials[mi.mesh.surface_get_material(s)] = true
	_check(materials.has(ItemKit.material()), "an item on the floor")
	_check(materials.has(GoldPile.material()), "a pile of gold")
	_check(not r.find_children("BloodPool", "MeshInstance3D", true, false).is_empty(), "the blood under a dead monster")
	r.free()


func _room() -> Dictionary:
	var cells: Array = []
	cells.resize(GRID * GRID)
	var solidity := PackedByteArray()
	solidity.resize(GRID * GRID)
	solidity.fill(1)
	for y in GRID:
		for x in GRID:
			var inside := x >= 10 and x < 14 and y >= 10 and y < 14
			cells[y * GRID + x] = {"floor": &"stone" if inside else &"void", "nw": &"", "ne": &"", "column": false}
			solidity[y * GRID + x] = 0 if inside else 1
	return {"cells": cells, "solidity": solidity, "seed": 1, "objects": [], "lights": []}


func _near(n: Node3D, what: String) -> void:
	if n.global_position.distance_to(Vector3(10, 0, 10)) > 3.0:
		_check(false, "%s stands where the camera looks: %s" % [what, n.global_position])


func _test_layer() -> void:
	var layer := RemakeDungeonLayer.new()
	root.add_child(layer)
	_check(layer.rehearse(), "nothing is through before the level is built")
	_check(layer.rehearsal == null, "and nothing is drawn yet")
	layer.build(_room(), Vector2i(320, 180))
	_check(layer.building and layer.rehearse() and layer.rehearsal == null, "nor while it is being built")
	await layer.build_finished
	var frames := 0
	while layer.rehearse() and frames < 60:
		frames += 1
		_check(layer.rehearsal != null and layer.rehearsal.is_inside_tree(), "frame %d: on the stage" % frames)
		await process_frame
	_check(frames >= 2 and frames <= 6, "a few frames are enough: %d" % frames)
	_check(layer.rehearsal == null, "then the stage is empty")
	await process_frame
	_check(layer.find_children("*", "Node3D", true, false).filter(func(n): return n is Fx).is_empty(), "nothing is left behind")
	_check(not layer.rehearse(), "once for a level")
	layer.rehearsed = false
	layer._rehearsal_left = 3
	layer.rehearse()
	layer.end_rehearsal()
	_check(layer.rehearsal == null, "a Loading screen that goes early leaves an empty stage")
	layer.dispose()
