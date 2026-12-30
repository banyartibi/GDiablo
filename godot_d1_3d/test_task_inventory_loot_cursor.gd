extends SceneTree

# ==============================================================================
# Verification: Inventory Functions, Playfield Item Drop, and Software/Gauntlet Cursor
# ==============================================================================

const IconProvider = preload("res://scripts/ui/icon_provider.gd")

class MockBridge extends RefCounted:
	var _has_item := false
	var _cur_id := 1
	var _dropped := false
	var _clicked_slot_type := -1
	var _clicked_slot_idx := -1
	var _inv_version := 10

	func has_held_item() -> bool:
		return _has_item

	var _hold := {}
	func get_player_hold_item() -> Dictionary:
		return _hold

	func get_cursor_id() -> int:
		return _cur_id

	func drop_held_item() -> bool:
		_dropped = true
		_has_item = false
		_cur_id = 1
		_inv_version += 1
		return true

	func get_inventory_version() -> int:
		return _inv_version

	func click_inventory_slot(slot_type: int, slot_idx: int, _shift: bool, _ctrl: bool) -> void:
		_clicked_slot_type = slot_type
		_clicked_slot_idx = slot_idx
		_inv_version += 1

	func get_player_backpack() -> Array:
		return [
			{
				"slot_id": 20, # bottom row index in devilution
				"cell_x": 0,
				"cell_y": 1,
				"cell_w": 2,
				"cell_h": 2,
				"curs_id": 14,
				"quality": 1,
				"can_use": true,
				"inv_list_index": 0
			}
		]

	func get_player_equipment() -> Array:
		return []

	func get_player_gold() -> int:
		return 5000

	func get_cursor_texture(cid: int) -> Texture2D:
		var img = Image.create(28, 28, false, Image.FORMAT_RGBA8)
		img.fill(Color.GOLD if cid == 1 else Color.WHITE)
		return ImageTexture.create_from_image(img)

	func is_game_running() -> bool:
		return true

	func is_text_input_active() -> bool:
		return false

	func get_last_action_seq() -> int:
		return 1

	func get_last_action_rng_seed() -> int:
		return 12345

	func is_hellfire() -> bool:
		return false

func _init():
	print("\n=======================================================")
	print(" Testing Inventory, Item Drop & Cursor Architecture   ")
	print("=======================================================\n")

	var bridge = MockBridge.new()

	# --------------------------------------------------------------------------
	# Test 1: Software Cursor & Golden Gauntlet
	# --------------------------------------------------------------------------
	print("[1/3] Verifying Software Cursor & Authentic Gauntlet Cursor...")
	# R-5: the cursor, the held-item drop and the inventory live in the new HUD (scripts/ui/).
	var hud_scene = load("res://scenes/ui/hud_root.tscn")
	var hud = hud_scene.instantiate()
	root.add_child(hud)
	hud.set_bridge(bridge)
	var cur = hud.cursor

	# Normal cursor (cid == 1)
	bridge._cur_id = 1
	bridge._has_item = false
	cur.update_cursor(Vector2(100, 100))
	assert(cur.held != null, "ERROR: held-item cursor should be initialized!")
	assert(cur.held.visible == false, "ERROR: software cursor must be hidden when not holding item!")
	assert(cur.last_id == 1, "ERROR: gauntlet cursor must be active!")
	print("  PASS: Normal gameplay uses golden gauntlet cursor and hides software cursor!")

	# Held item cursor (cid >= 12, has_held_item == true)
	bridge._cur_id = 15
	bridge._has_item = true
	cur.update_cursor(Vector2(100, 100))
	assert(cur.held.visible == true, "ERROR: software cursor must be visible when holding item!")
	assert(cur.held.texture != null, "ERROR: software cursor must have item texture assigned!")
	assert(cur.held.mouse_filter == Control.MOUSE_FILTER_IGNORE, "ERROR: software cursor must ignore mouse filter!")
	# owner, 2026-12-30: taken up with the mouse, a thing turned into its picture of 1996
	bridge._hold = {"name": "Potion of Healing", "curs_id": 44, "cell_w": 1, "cell_h": 1, "quality": 0}
	bridge._cur_id = 44
	cur.update_cursor(Vector2(100, 100))
	var bag_picture: Vector2 = hud.inventory_panel.picture_size(1, 1)
	assert(cur.held.icon == IconProvider.item_icon(bridge, bridge._hold), "ERROR: the thing in the hand must have its picture of the bag!")
	assert(cur.held.size == bag_picture and bag_picture.x > 10.0, "ERROR: it must be as large as in the bag! Got: %s, there: %s" % [cur.held.size, bag_picture])
	assert(cur.held.global_position == (Vector2(100, 100) - bag_picture * 0.5).round(), "ERROR: the mouse must be in its middle! Got: %s" % cur.held.global_position)
	bridge._hold = {"name": "Great Axe", "curs_id": 143, "cell_w": 2, "cell_h": 3, "quality": 0}
	bridge._cur_id = 143
	cur.update_cursor(Vector2(100, 100))
	assert(cur.held.icon == IconProvider.item_icon(bridge, bridge._hold) and cur.held.size == hud.inventory_panel.picture_size(2, 3), "ERROR: the next thing must have its own picture and size!")
	print("  PASS: A thing in the hand looks as it does in the bag")
	print("  PASS: Held items use dedicated Software Cursor TextureRect (bypassing OS cursor size limits)!")

	# --------------------------------------------------------------------------
	# Test 2: Backpack cells and clicks (every cell is its own slot now)
	# --------------------------------------------------------------------------
	print("\n[2/3] Verifying backpack cells, multi-cell items and clicks...")
	var inv = hud.inventory_panel
	inv.apply([], bridge.get_player_backpack(), 5000)
	assert(inv.cell_owner[21] == 10, "ERROR: a 2x2 item at (0,1) must cover cell 21 (owner 10)! Got: %d" % inv.cell_owner[21])
	bridge._has_item = false
	inv.cells[21].pressed.emit(MOUSE_BUTTON_LEFT)
	assert(bridge._clicked_slot_type == 1, "ERROR: Must click backpack slot type (1)!")
	assert(bridge._clicked_slot_idx == 21, "ERROR: Must click the exact cell! Got: %d, expected: 21" % bridge._clicked_slot_idx)
	print("  PASS: Clicking a cell inside a multi-cell item routes to that grid cell (21)!")
	assert(inv.mouse_filter == Control.MOUSE_FILTER_STOP, "ERROR: the inventory panel must take its clicks (never the world)!")
	bridge._has_item = true
	bridge._dropped = false
	var empty_area_click = InputEventMouseButton.new()
	empty_area_click.button_index = MOUSE_BUTTON_LEFT
	empty_area_click.pressed = true
	inv.gui_input.emit(empty_area_click)   # the panel itself has no drop path
	assert(bridge._dropped == false, "ERROR: Clicking empty inventory dialog background must NEVER drop items to the ground!")
	print("  PASS: Clicking empty inventory dialog area does NOT accidentally drop items to ground!")

	# --------------------------------------------------------------------------
	# Test 3: Playfield Item Drop
	# --------------------------------------------------------------------------
	print("\n[3/3] Verifying Playfield Item Drop Integration...")
	bridge._has_item = true
	bridge._dropped = false
	var playfield_click = InputEventMouseButton.new()
	playfield_click.button_index = MOUSE_BUTTON_LEFT
	playfield_click.pressed = true
	hud.bar.visible = true
	hud._unhandled_input(playfield_click)
	assert(bridge._dropped == true, "ERROR: Playfield left click via HUD must trigger diablo_bridge.drop_held_item()!")
	print("  PASS: Left-clicking playfield while holding item successfully drops item to dungeon floor!")

	# Cleanup
	hud.queue_free()

	print("\n=======================================================")
	print(" ALL INVENTORY, DROP & CURSOR TESTS PASSED 100%!")
	print("=======================================================\n")
	quit(0)
