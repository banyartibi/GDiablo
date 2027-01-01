@tool
extends SceneTree

# Owner, 2026-12-23: the Sorcerer's helm shone like a lamp, and "Engine HDR Glow" (0..3) changed nothing about it.
# Two causes: the hero's lantern hangs half a metre above the helm, so its mirror image burned the plate out to white;
# and the option only reached the main picture, while each Definitive 3D layer has an environment of its own.

const Glow = preload("res://scripts/remake/remake_glow.gd")
const Dungeon = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const Town = preload("res://scripts/remake/town/remake_town_layer.gd")
const Ground = preload("res://scripts/remake/remake_ground.gd")
const View = preload("res://scripts/native_25d_view.gd")

var _failed := false

func _check(ok: bool, what: String) -> void:
	print(("  PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_failed = true

func _level() -> Dictionary:
	var cells := []
	cells.resize(112 * 112)
	for i in cells.size():
		cells[i] = {}
	return {"cells": cells, "seed": 1, "theme": &"cathedral"}

func _town() -> Dictionary:
	var ground := PackedByteArray()
	ground.resize(112 * 112)
	ground.fill(Ground.Ground.GRASS)
	var none: Array[Rect2i] = []
	var no_cells: Array[Vector2i] = []
	return {"ground": ground, "houses": none, "fences": none, "trees": no_cells, "props": no_cells}

# The option's four steps on one layer: off, the look the owner approved, and two stronger ones.
func _check_steps(layer, name: String, intensity: float, bloom: float) -> void:
	layer.set_glow_level(1)
	var e: Environment = layer.env
	_check(e.glow_enabled and is_equal_approx(e.glow_intensity, intensity) and is_equal_approx(e.glow_bloom, bloom),
		"%s: 1x is the approved look (%.2f / %.2f)" % [name, e.glow_intensity, e.glow_bloom])
	layer.set_glow_level(2)
	var i2 := e.glow_intensity
	var b2 := e.glow_bloom
	layer.set_glow_level(3)
	_check(e.glow_enabled and i2 > intensity and e.glow_intensity > i2 and b2 > bloom and e.glow_bloom > b2, "%s: 2x and 3x glow more, in that order" % name)
	layer.set_glow_level(0)
	_check(not e.glow_enabled, "%s: 0 switches the glow off" % name)

func _initialize() -> void:
	_check(Glow.level == 1, "the glow starts at 1x")
	var d := Dungeon.new()
	d.build(_level(), Vector2i(320, 200))
	_check(d.lantern.light_specular == 0.0, "the hero's lantern leaves no mirror image on plate (got %.2f)" % d.lantern.light_specular)
	_check(d.lantern.light_energy > 0.0, "and still lights the room")
	_check_steps(d, "dungeon", 0.6, 0.04)
	d.free()
	var t := Town.new()
	t.build(_town(), Vector2i(320, 200))
	_check_steps(t, "Town", 0.45, 0.05)
	t.free()

	# the option reaches the layers through the view: the living one and every later one
	var v := View.new()
	var living := Dungeon.new()
	living.build(_level(), Vector2i(320, 200))
	v.remake_dungeon_layer = living
	v.set_hdr_level(3)
	_check(living.env.glow_intensity > 0.65, "the option changes the layer on screen")
	v.set_hdr_level(0)
	_check(not living.env.glow_enabled, "off reaches the layer on screen")
	living.free()
	var later := Dungeon.new()
	later.build(_level(), Vector2i(320, 200))
	_check(not later.env.glow_enabled, "a layer built after it starts without glow")
	later.free()
	v.remake_dungeon_layer = null
	v.set_hdr_level(1)
	v.free()
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_definitive_glow_level")
	quit(0)
