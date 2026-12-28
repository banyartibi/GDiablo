extends SceneTree

# Plan item 147: the small and the big map on the screen (scripts/ui/map/game_map.gd): which one shows, where, and how
# see-through. Engine-free: a mock bridge.

const GameMap = preload("res://scripts/ui/map/game_map.gd")
const MapLook = preload("res://scripts/ui/map/map_look.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")

var _fails := 0
var bridge := Bridge.new()
var hud := Hud.new()
var map := GameMap.new()
var now := 1000


class Bridge extends RefCounted:
	var running := true
	var big := false
	var small := false
	var there := true
	var words := ["Level: 3", "Difficulty: Normal"]
	var levels := 0

	func is_game_running() -> bool:
		return running

	func get_map_level() -> Dictionary:
		levels += 1
		var cells := PackedByteArray()
		cells.resize(40 * 40 * 3)
		cells[2] = 4
		return {"level": 3, "kind": 1, "cells": cells, "words": words, "ways": [{"at": Vector2(5, 5), "msg": 0, "target_level": 0}]}

	func get_map_state() -> Dictionary:
		return {"big": big, "small": small, "scale": 100, "middle": Vector2(20, 12), "items": PackedVector2Array(),
			"players": [{"at": Vector2(7, 9), "dir": 0, "id": 1, "own": false}, {"at": Vector2(10, 12), "dir": 2, "id": 0, "own": true}]} if there else {}


class Hud extends RefCounted:
	var panels := {"right": PanelManager.RIGHT_NONE}
	var message_log := {"visible": false}


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _which() -> String:
	return "none" if not map.visible else "big" if map.big.visible and not map.frame.visible else "small" if map.frame.visible and not map.big.visible else "both"


func _is(big: bool, small: bool) -> String:
	bridge.big = big
	bridge.small = small
	now += 200
	map.follow()
	return _which()


func _initialize() -> void:
	MapLook.clear = 50
	var lit := []
	map.clock = func(): return now
	map.setup(bridge, hud, false)
	map.set_process(false)
	map.shown.connect(func(on): lit.append(on))
	root.add_child(map)
	var screen := Vector2(2560, 1440)
	map.place(screen)
	_check(_is(false, false) == "none" and lit.is_empty(), "at first there is none")
	_check(_is(false, true) == "small" and lit == [true], "the small one, and the bar's button is lit")
	_check(map.small.middle == Vector2(10, 12), "the hero in its middle")
	_check(map.name_plate.text == "Level: 3", "with the level's name: %s" % map.name_plate.text)
	var at := Rect2(map.frame.position, map.frame.size)
	_check(at.end.x > screen.x - 40.0 and at.position.y < 40.0 and at.size.x < screen.x / 5.0, "in the upper right corner: %s" % at)
	_check(_is(true, true) == "big" and lit == [true], "the big one in its place")
	_check(map.big.middle == Vector2(20, 12), "where the player has moved it")
	_check(map.big.half == 48.0 and map.big.size == screen, "over the whole screen, as large as he has zoomed it: %s" % map.big.half)
	_check(map.words.text == "Level: 3\nDifficulty: Normal" and map.words.position.x > screen.x / 2.0, "its words at the right, not in the FPS line")
	_check(_is(false, false) == "none" and lit == [true, false], "and none again")
	_is(false, true)
	hud.panels["right"] = PanelManager.RIGHT_INVENTORY
	_check(_is(false, true) == "none" and lit[-1], "the bag has the small one's place")
	_check(_is(true, true) == "big", "but not the big one's")
	hud.panels["right"] = PanelManager.RIGHT_NONE
	hud.message_log["visible"] = true
	_check(_is(false, true) == "none", "so has the message log")
	hud.message_log["visible"] = false
	bridge.levels = 0
	for i in 60:
		now += 16
		map.follow()
	_check(bridge.levels >= 4 and bridge.levels <= 8, "the level is asked a few times a second (%d)" % bridge.levels)
	bridge.words = ["Their game", "Secret", "Level: 3", "Difficulty: Normal"]
	_is(false, true)
	_check(map.name_plate.text == "Level: 3", "with others the game's name does not take the level's place")
	bridge.there = false
	_check(_is(false, true) == "none", "between two levels there is none")
	bridge.there = true
	bridge.running = false
	_check(_is(false, true) == "none", "nor in the menu")
	bridge.running = true
	_see_through()
	map.touch = true
	_check(_is(false, true) == "none", "a phone has a small one of its own")
	map._screen = Vector2.ZERO
	map.place(Vector2(2772, 1280))
	_check(_is(true, false) == "big" and not map.words.visible, "and only the big one from here, without words")
	_check(map.big.half * 40.0 > 2400.0 and map.big.letter >= 30, "larger than on a PC: 1 mm is 17 px there (%s, letters %d)" % [map.big.half, map.big.letter])
	for c in map.find_children("*", "Control", true, false):
		if c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			_check(false, "%s takes the mouse" % c)
	map.free()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _see_through() -> void:
	_is(true, true)
	var before: float = map.big.ground_alpha
	MapLook.clear = 100
	_is(true, true)
	_check(map.big.ground_alpha == 0.0 and map._shade.color.a == 0.0 and before > 0.2, "at 100% the game is seen as if there were no map but its lines")
	MapLook.clear = 0
	_is(true, true)
	_check(map.big.ground_alpha > before, "at 0% it is dense")
	MapLook.clear = 50
