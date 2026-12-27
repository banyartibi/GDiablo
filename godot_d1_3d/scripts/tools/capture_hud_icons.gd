extends SceneTree

# R-5c: one capture of the real HUD panels (inventory + spellbook + a belt-style row) fed by a mock bridge, so the
# project-made icons can be seen in place. Writes scratch/hud_icons_hud_capture.png (gitignored). Needs a display:
# run it through scripts/lib/offscreen_run.sh (private headless weston), never on the desktop.
#   scripts/lib/offscreen_run.sh 1280x760 $GODOT_BIN --display-driver wayland --path godot_d1_3d -s res://scripts/tools/capture_hud_icons.gd

const HudModel = preload("res://scripts/ui/hud_model.gd")
const InventoryPanel = preload("res://scripts/ui/panels/inventory_panel.gd")
const SpellbookPanel = preload("res://scripts/ui/panels/spellbook_panel.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const UiSlot = preload("res://scripts/ui/components/ui_slot.gd")

class MockBridge extends RefCounted:
	var backpack: Array = []
	var equipment: Array = []
	var entries: Array = []
	func is_game_running() -> bool: return true
	func is_engine_ready() -> bool: return true
	func is_text_input_active() -> bool: return false
	func set_ui_panels(_l: int, _r: int) -> void: pass
	func get_ui_panels() -> Vector2i: return Vector2i(0, 0)
	func get_hud_state_hashes() -> PackedInt64Array: return PackedInt64Array([1, 2, 3, 4, 5, 6])
	func get_last_action_seq() -> int: return 1
	func get_inventory_version() -> int: return 1
	func get_player_backpack() -> Array: return backpack
	func get_player_equipment() -> Array: return equipment
	func get_player_gold() -> int: return 4821
	func get_belt_items() -> Array: return []
	func get_cursor_id() -> int: return 1
	func get_player_mana() -> int: return 30
	func get_player_max_mana() -> int: return 40
	func get_player_spell() -> int: return 1
	func get_player_spell_type() -> int: return 1
	func get_available_spells() -> Array: return []
	func get_spell_book_page() -> int: return 0
	func set_spell_book_page(_p: int) -> void: pass
	func get_spell_book_entries() -> Array: return entries
	func get_item_texture(_c: int): return null
	func get_spell_icon_texture(_a: int, _b: int): return null

func _item(curs: int, x: int, y: int, name: String, quality: int = 0) -> Dictionary:
	var t := IconProvider.item_icon(null, {"curs_id": curs})
	var w := int(t.get_width() / 112) if t != null else 1
	var h := int(t.get_height() / 112) if t != null else 1
	return {"slot_id": 0, "name": name, "curs_id": curs, "cell_x": x, "cell_y": y, "cell_w": w, "cell_h": h,
		"quality": quality, "can_use": true, "stats": ""}

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("needs a display (offscreen_run.sh)")
		quit(2)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 760))
	var mb := MockBridge.new()
	# curs_id = item graphic + 12
	mb.backpack = [
		_item(130, 0, 0, "Short Bow"), _item(113, 2, 0, "Large Axe"), _item(163, 4, 0, "Plate Mail", 1),
		_item(77, 6, 0, "Long Sword"), _item(135, 7, 0, "Staff"), _item(76, 9, 0, "Short Sword", 2),
		_item(44, 0, 3, "Potion of Healing"), _item(51, 1, 3, "Potion of Mana"), _item(49, 2, 3, "Potion of Rejuvenation"),
		_item(24, 3, 3, "Ring"), _item(57, 4, 3, "Amulet"), _item(13, 5, 3, "Scroll"), _item(180, 6, 3, "Gold"),
	]
	var eq := [[0, 94, "Helm"], [1, 24, "Ring"], [2, 24, "Ring"], [3, 57, "Amulet"], [4, 77, "Long Sword"],
		[5, 144, "Tower Shield"], [6, 169, "Plate Mail"]]
	for e in eq:
		var d := _item(int(e[1]), 0, 0, str(e[2]), 1)
		d["slot_id"] = int(e[0])
		mb.equipment.append(d)
	var spells := [[1, "Firebolt"], [2, "Healing"], [3, "Lightning"], [12, "Fireball"], [18, "Nova"], [23, "Teleport"], [7, "Town Portal"], [14, "Chain Lightning"]]
	for s in spells:
		mb.entries.append({"spell_id": int(s[0]), "spell_type": 1, "name": str(s[1]), "level": 3, "mana": 8, "type_text": "Spell",
			"can_cast": true, "is_equipped": int(s[0]) == 1, "detail": "Damage 4-12"})

	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.08)
	bg.size = Vector2(1280, 760)
	root.add_child(bg)
	var model = HudModel.new()
	root.add_child(model)
	model.set_bridge(mb)
	var hud := Node.new()
	root.add_child(hud)
	var inv = InventoryPanel.new()
	root.add_child(inv)
	inv.bind(model, mb, hud)
	inv.position = Vector2(20, 20)
	var book = SpellbookPanel.new()
	root.add_child(book)
	book.bind(model, mb)
	book.position = Vector2(560, 20)
	inv.visible = true
	book.visible = true
	inv.apply(mb.equipment, mb.backpack, 4821)
	book.apply(0, mb.entries)
	# belt-style row of potion / scroll / rune icons from the provider
	var row := HBoxContainer.new()
	row.position = Vector2(560, 640)
	root.add_child(row)
	for tex in [IconProvider.potion_icon(0), IconProvider.potion_icon(1), IconProvider.potion_icon(2), IconProvider.potion_icon(3),
			IconProvider.potion_icon(4), IconProvider.portal_icon(), IconProvider._rune_icon("rune of fire"),
			IconProvider._rune_icon("greater rune of lightning")]:
		var s := UiSlot.new()
		row.add_child(s)
		s.set_icon(tex)
	for i in 40:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var out := ProjectSettings.globalize_path("res://").path_join("../scratch/hud_icons_hud_capture.png").simplify_path()
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	img.save_png(out)
	print("saved ", out, " ", img.get_size())
	quit(0)
