@tool
extends SceneTree

# Plan item 92: the floor mist of the Definitive dungeons (Cathedral, Catacombs) can be switched off in both menus. The
# choice is kept beside the look, in user://d1de_view.cfg, and never touches it.

const Pref = preload("res://scripts/art_style_pref.gd")
const Layer = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const FILE := "user://test_floor_mist_switch.cfg"

var _failed := false

func _check(ok: bool, what: String) -> void:
	print(("  PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_failed = true

class FakeHost extends Node:
	var on := true
	func get_floor_mist() -> bool: return on
	func toggle_floor_mist() -> bool:
		on = not on
		return on

func _level(theme: StringName) -> Dictionary:
	var cells := []
	cells.resize(112 * 112)
	for i in cells.size():
		cells[i] = {}
	return {"cells": cells, "seed": 1, "theme": theme}

func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	_check(Pref.load_mist(FILE), "the mist is on by default")
	Pref.save_style(Pref.LEGACY, FILE)
	Pref.save_mist(false, FILE)
	_check(not Pref.load_mist(FILE), "off is kept in the file")
	_check(Pref.load_style(FILE, "user://none.ini") == Pref.LEGACY, "the look beside it is untouched")
	Pref.save_style(Pref.DEFINITIVE, FILE)
	_check(not Pref.load_mist(FILE), "a changed look leaves the mist as it was")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))

	# owner, 2026-12-30: straight edges in the fog of the options. The cells that share a corner each worked out its height with
	# broken numbers, and a graphics card may round them differently for each; whole numbers are the same on every card
	var fog := FileAccess.get_file_as_string("res://shaders/atmospheric_fog_2d.gdshader")
	var noise := fog.substr(fog.find("float hash("), fog.find("float fbm(") - fog.find("float hash("))
	_check(noise.contains("hash(ivec2 cell)") and noise.contains("ivec2 i") and not noise.contains("sin("), "the fog's pattern is worked out in whole numbers")

	# a layer built after "off" has no visible mist; the switch works on a living one
	Layer.mist_on = false
	var off := Layer.new()
	off.build(_level(&"cathedral"), Vector2i(320, 200))
	var m := off.world.find_child("Mist", true, false) as Node3D
	_check(m != null and not m.visible, "a layer built with the mist off does not show it")
	off.set_mist(true)
	_check(m != null and m.visible, "switched on, the same layer shows it")
	off.set_mist(false)
	_check(m != null and not m.visible, "and hides it again")
	off.free()
	Layer.mist_on = true
	var hell := Layer.new()
	hell.build(_level(&"hell"), Vector2i(320, 200))
	hell.set_mist(true)
	_check(hell.world.find_child("Mist", true, false) == null, "Hell has no floor mist to switch")
	hell.free()

	# Esc -> Options
	var panel = load("res://scripts/ui/panels/options_panel.gd").new()
	var host := FakeHost.new()
	root.add_child(host)
	panel.brightness_host = host
	panel.bridge = Node.new()
	host.add_child(panel.bridge)
	root.add_child(panel)
	await process_frame
	var row: Node = panel.find_child("FloorMistButton", true, false)
	_check(row is Button, "the Options panel has the Floor Mist row")
	if row is Button:
		panel._opt_mist_button.text = "?"
		panel.refresh_values()
		_check((row as Button).text == "On", "it shows the current choice (got %s)" % (row as Button).text)
		(row as Button).pressed.emit()
		_check(not host.on and (row as Button).text == "Off", "a press switches it off")
	panel.queue_free()

	# the main menu's settings
	var dlg = load("res://scenes/menu/settings_dialog.tscn").instantiate()
	root.add_child(dlg)
	await process_frame
	dlg._add_mist_row()
	var opt := dlg.find_child("FloorMistOption", true, false) as OptionButton
	_check(opt != null and opt.item_count == 2 and opt.selected == 1, "the settings menu lists Off and On, On chosen")
	dlg.queue_free()
	host.queue_free()
	await process_frame
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_floor_mist_switch")
	quit(0)
