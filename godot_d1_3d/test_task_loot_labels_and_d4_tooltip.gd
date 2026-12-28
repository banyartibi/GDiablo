extends SceneTree

class MockLootBridge:
	var items: Array = []
	var char_info: Dictionary = {
		"str_now": 25,
		"dex_now": 18,
		"mag_now": 10,
		"level": 3
	}

	func get_active_items() -> Array: return items
	func get_character_info() -> Dictionary: return char_info
	func get_current_level() -> int: return 1
	func get_gamma() -> int: return 100
	func is_engine_ready() -> bool: return true
	func is_game_running() -> bool: return true
	func get_player_hp() -> int: return 100
	func get_player_max_hp() -> int: return 100
	func get_player_mana() -> int: return 50
	func get_player_max_mana() -> int: return 50
	func get_player_xp() -> int: return 1000
	func get_player_next_level_xp() -> int: return 2000
	func get_target_monster_id() -> int: return -1
	func has_hover_item() -> bool: return false
	func get_player_level() -> int: return 3
	func get_player_next_xp() -> int: return 2000
	func get_player_gold() -> int: return 500
	func get_last_action_seq() -> int: return 0
	func get_player_continuous_pos() -> Dictionary:
		return { "pos_x": 25.0, "pos_y": 25.0, "dir": 0, "anim_frame": 0, "action": "IDLE" }
	func get_dungeon_solidity_grid() -> PackedByteArray:
		var arr = PackedByteArray()
		arr.resize(112 * 112)
		return arr
	func get_monsters() -> Array: return []
	func get_active_lights() -> Array: return []
	func get_wall_occluders() -> Array: return []
	func get_active_objects() -> Array: return []
	func get_active_corpses() -> Array: return []
	func get_active_missiles() -> Array: return []
	func poll_combat_events() -> Array: return []

func _init():
	print("==================================================================")
	print("  TEST: MODERN ARPG D4 GROUND ITEM TOOLTIP VERIFICATION")
	print("==================================================================")
	call_deferred("_run_tests")

func _run_tests():
	await process_frame
	root.size = Vector2i(1280, 720)

	var mock_bridge = MockLootBridge.new()

	# Setup mock HUD
	var hud_scene = load("res://scenes/ui/hud_root.tscn")   # R-5 HUD
	var hud = hud_scene.instantiate()
	hud.set_bridge(mock_bridge)
	root.add_child(hud)
	hud.set_process(false)
	hud.set_physics_process(false)
	await process_frame

	# Define 3 rich test items: Normal Bow, Magic Sword, Unique Cleaver
	mock_bridge.items = [
		{
			"id": 101,
			"tile_x": 24,
			"tile_y": 25,
			"curs_id": 1,
			"quality": 0,
			"quality_name": "NORMAL",
			"name": "Short Bow",
			"item_type": 2,
			"type_desc": "Two-Handed Bow",
			"min_dam": 1,
			"max_dam": 4,
			"ac": 0,
			"durability": 30,
			"max_dur": 30,
			"req_str": 0,
			"req_dex": 20, # Higher than player's 18 -> should trigger unmet warning
			"req_mag": 0,
			"value": 35,
			"magic_desc": ""
		},
		{
			"id": 102,
			"tile_x": 26,
			"tile_y": 25,
			"curs_id": 2,
			"quality": 1,
			"quality_name": "MAGIC",
			"name": "Amber Broad Sword",
			"item_type": 0,
			"type_desc": "One-Handed Sword",
			"min_dam": 4,
			"max_dam": 12,
			"ac": 0,
			"durability": 45,
			"max_dur": 50,
			"req_str": 20,
			"req_dex": 0,
			"req_mag": 0,
			"value": 480,
			"magic_desc": "+18% Resist Lightning | +10 to Attack Rating"
		},
		{
			"id": 103,
			"tile_x": 25,
			"tile_y": 26,
			"curs_id": 3,
			"quality": 2,
			"quality_name": "UNIQUE",
			"name": "The Butcher's Cleaver",
			"item_type": 1,
			"type_desc": "One-Handed Axe",
			"min_dam": 4,
			"max_dam": 24,
			"ac": 0,
			"durability": 10,
			"max_dur": 10,
			"req_str": 25,
			"req_dex": 0,
			"req_mag": 0,
			"value": 2400,
			"magic_desc": "+10 to Strength | Steals 20% Life | Indestructible"
		}
	]

	print("[1/1] Testing Diablo IV Style Tooltip Card on Hover...")
	var bow_screen = Vector2(640, 360)
	hud.show_ground_item_tooltip(mock_bridge.items[0], bow_screen)
	await process_frame

	assert(hud.tooltip != null, "HUD item_tooltip must exist")
	assert(hud.tooltip.visible == true, "Diablo IV tooltip card must become visible on hover")
	assert(hud.tooltip.title_label.text == "Short Bow", "Tooltip title must be 'Short Bow'")

	var stats_text = hud.tooltip.stats_text()
	assert(stats_text.contains("TWO-HANDED BOW"), "Tooltip must display category banner 'TWO-HANDED BOW'")
	assert(stats_text.contains("DAMAGE: 1 - 4"), "Tooltip must display primary stat 'DAMAGE: 1 - 4'")
	assert(stats_text.contains("Durability: 30 / 30"), "Tooltip must display durability 'Durability: 30 / 30'")
	assert(stats_text.contains("Dex: 20"), "Tooltip must display Dexterity requirement")
	assert(stats_text.contains("(! Dex: 20 !)"), "Unmet Dexterity requirement (18 < 20) must trigger warning indicator")
	assert(stats_text.contains("Left Click to Pick Up"), "Tooltip must display '[ Left Click to Pick Up ]'")
	print("  PASS: Diablo IV Tooltip Card populated with full combat stats, durability, unmet requirement warning, and pickup prompt.")

	# Test Unhover hides Tooltip Card
	hud.hide_ground_item_tooltip()
	await process_frame
	assert(hud.tooltip.visible == false, "Tooltip card must hide cleanly on unhover")
	print("  PASS: Tooltip card hides cleanly on unhover.")

	# A book of Blood Star asks a Warlock for Vitality (owner, 2026-12-28)
	var book := {"name": "Book of Blood Star", "req_mag": 0, "req_vit": 70}
	var needs := func(vitality: int) -> String: return "\n".join(PackedStringArray(hud.tooltip.ground_lines(book, {"mag_now": 10, "vit_now": vitality})))
	assert(needs.call(69).contains("(! Vit: 70 !)"), "69 Vitality is too little for 70")
	assert(needs.call(70).contains("Vit: 70") and not needs.call(70).contains("(!"), "70 is enough")
	print("  PASS: a book that needs Vitality says so, and warns below it.")

	print("\n==================================================================")
	print("  ALL D4 TOOLTIP TESTS PASSED 100%!")
	print("==================================================================")
	hud.queue_free()
	quit(0)
