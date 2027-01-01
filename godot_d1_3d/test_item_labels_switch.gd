extends SceneTree

# The names of the things on the floor (owner, 2026-12-23): Esc -> Options has a switch that keeps them shown, the
# engine's own "Show Item Labels". A phone has no key to hold, so there they are switched on once; off is kept after that.

const Pref = preload("res://scripts/art_style_pref.gd")
const OptionsPanel = preload("res://scripts/ui/panels/options_panel.gd")
const TouchHud = preload("res://scripts/ui/touch/touch_hud.gd")
const View = preload("res://scripts/native_25d_view.gd")
const FILE := "user://test_item_labels_switch.cfg"

var _failed := false

func _check(ok: bool, what: String) -> void:
	print(("  PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_failed = true

class FakeBridge extends Node:
	var labels := false
	var saved := 0
	var hungarian := false      # the engine gives its names in the game's language, the keys never change
	func get_settings_categories() -> Array:
		return [{"id": 3, "name": "Grafika"}, {"id": 7, "name": "Játékmenet"}] if hungarian else [{"id": 3, "name": "Graphics"}, {"id": 7, "name": "Gameplay"}]
	func get_settings_entries(cat: int) -> Array:
		if cat != 7:
			return []
		return [{"id": 0, "key": "Run in Town", "name": "Run in Town", "type": 0, "bool_val": false}, {"id": 21, "key": "Show Item Labels", "name": "Tárgyak címkéjének mutatása" if hungarian else "Show Item Labels", "type": 0, "bool_val": labels}]
	func set_setting_bool(cat: int, id: int, on: bool) -> void:
		if cat == 7 and id == 21:
			labels = on
	func save_settings() -> void:
		saved += 1

func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	var bridge := FakeBridge.new()
	root.add_child(bridge)

	# Esc -> Options
	var panel := OptionsPanel.new()
	panel.bridge = bridge
	root.add_child(panel)
	await process_frame
	var row := panel.find_child("ItemLabelsButton", true, false) as Button
	_check(row != null, "the Options panel has the Item Labels row")
	if row != null:
		panel.refresh_values()
		_check(row.text == "Off", "it shows what the engine has (%s)" % row.text)
		row.pressed.emit()
		_check(bridge.labels and row.text == "On" and bridge.saved == 1, "a press switches them on and keeps it")
		row.pressed.emit()
		_check(not bridge.labels and row.text == "Off", "the next one off")
		bridge.hungarian = true
		row.pressed.emit()
		_check(bridge.labels and row.text == "On", "it works in a Hungarian game too")
		bridge.labels = false
		bridge.hungarian = false
	panel.queue_free()

	# the phone
	bridge.saved = 0
	TouchHud.show_labels_once(bridge, FILE)
	_check(bridge.labels and bridge.saved == 1, "the first game on a phone switches the names on")
	bridge.labels = false
	TouchHud.show_labels_once(bridge, FILE)
	_check(not bridge.labels, "switched off by the player, they stay off")
	_check(Pref.load_mist(FILE), "the other settings of the file are untouched")
	_test_fixed_screen_size()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	bridge.queue_free()
	await process_frame
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_item_labels_switch")
	quit(0)


# Only the camera and label paths are needed. Skip the world and shader setup.
class LabelView extends View:
	func _ready() -> void:
		set_process(false)
		camera = Camera2D.new()
		add_child(camera)


func _test_fixed_screen_size() -> void:
	var view := LabelView.new()
	root.add_child(view)
	var node := Node2D.new()
	view.add_child(node)
	view.item_nodes[7] = node
	var layer := CanvasLayer.new()
	root.add_child(layer)
	for phone in [false, true]:
		view.names_on = layer if phone else null
		view.item_label_scale = 1.6 if phone else 1.0
		var lbl := Label.new()
		(layer if phone else node).add_child(lbl)
		node.set_meta(&"label", lbl)
		var reference := Vector2.ZERO
		for z: float in [1.5, 1.0 if phone else 0.75, 2.35, 5.0]:
			view.camera.zoom = Vector2.ONE * z
			if z == 1.5 or z == 5.0:  # also exercise zooming with the existing style
				view._style_item_label(lbl, "11 Gold", 0, z)
			lbl.size = lbl.get_combined_minimum_size()
			lbl.set_meta(&"at", Vector2(-lbl.size.x * 0.5 / z, -12.0 - lbl.size.y / z))
			view._snap_item_labels()
			var box := view.name_box(node)
			if z == 1.5:
				reference = box.size
			var drawn := lbl.size * lbl.scale * (1.0 if phone else z)
			_check(drawn.is_equal_approx(reference) and box.size == reference, "fixed label and hit box at %sx, phone=%s" % [z, phone])
			_check(view.item_named_at(box.get_center()) == 7 and view.item_named_at(box.end + Vector2.ONE) == -1, "hit only inside the label")
			_check(lbl.get_theme_font_size("font_size") == (29 if phone else 18), "item font at 1.5x size")
			_check(is_equal_approx(view.phone_name_px(), 28.8 if phone else 0.0), "fixed touch NPC names and viewport-sized desktop names")
		node.remove_meta(&"label")
		lbl.free()
	layer.free()
	view.free()
