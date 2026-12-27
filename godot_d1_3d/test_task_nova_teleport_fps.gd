extends SceneTree

# ==============================================================================
# VERIFICATION TEST: 2.5D SPELL LIGHT SHADOW IMMUNITY
# Tests:
# 1. 2.5D Mode Spell Light Shadow Immunity (spell lights never cast 2D wall shadows, capped at 4)
# ==============================================================================

class MockBridgeForNova:
	var missiles_called: int = 0
	var monsters_called: int = 0
	var corpses_called: int = 0
	var player_pos = {"pos_x": 25.0, "pos_y": 25.0, "dir": 0, "anim_frame": 0}
	var missiles_list = []
	var monsters_list = []
	var corpses_list = []
	var lights_list = []

	func is_game_running(): return true
	func is_level_loading(): return false
	func get_current_level(): return 1
	func get_player_continuous_pos(): return player_pos
	func get_player_sprite_data(): return {"width": 64, "height": 64, "rgba": PackedByteArray()}
	func get_player_class(): return 2 # Sorcerer
	func get_active_monsters_data(): return monsters_list
	func get_active_corpses(): return corpses_list
	func get_active_missiles(): return missiles_list
	func get_active_lights(): return lights_list
	func get_active_objects(): return []
	func get_active_items(): return []
	func poll_visual_events(): return []
	func get_dungeon_solidity_grid():
		var b = PackedByteArray()
		b.resize(112 * 112)
		return b
	func get_dungeon_grid():
		var a = PackedInt32Array()
		a.resize(112 * 112)
		return a

	func get_missile_sprite_data(mid: int):
		missiles_called += 1
		var arr = PackedByteArray()
		arr.resize(32 * 32 * 4)
		return {"width": 32, "height": 32, "rgba": arr}

	func get_monster_sprite_data(mid: int):
		monsters_called += 1
		var arr = PackedByteArray()
		arr.resize(64 * 64 * 4)
		return {"width": 64, "height": 64, "rgba": arr}

	func get_corpse_sprite_data(c_idx: int, c_dir: int):
		corpses_called += 1
		var arr = PackedByteArray()
		arr.resize(64 * 64 * 4)
		return {"width": 64, "height": 64, "rgba": arr}

func _init():
	print("\n=======================================================")
	print("  TEST TASK: 2.5D SPELL LIGHTS")
	print("=======================================================")

	var root = Node3D.new()
	var b = MockBridgeForNova.new()

	# -------------------------------------------------------------
	# Test 1: 2.5D Mode Spell Light Shadow Immunity & Capping
	# -------------------------------------------------------------
	var view_25d_script = load("res://scripts/native_25d_view.gd")
	var view_25d = Node2D.new()
	view_25d.set_script(view_25d_script)
	root.add_child(view_25d)
	view_25d.diablo_bridge = b
	view_25d._ready()

	# Set up 20 lights: index 0 = player, 1..3 = env torches, 4..19 = spell lights (type 2)
	b.lights_list.clear()
	b.lights_list.append({"tile_x": 25, "tile_y": 25, "radius": 10, "type": 0})
	for i in range(1, 4):
		b.lights_list.append({"tile_x": 25 + i, "tile_y": 25, "radius": 7, "type": 1})
	for i in range(4, 20):
		b.lights_list.append({"tile_x": 25, "tile_y": 25 + i, "radius": 6, "type": 2}) # Spell/Nova

	var dummy_light_grid = PackedByteArray()
	dummy_light_grid.resize(112 * 112)
	view_25d.update_torches(dummy_light_grid, {"pos_x": 25.0, "pos_y": 25.0})

	var spell_lights_with_shadows = 0
	var visible_spell_lights = 0
	for i in range(1, view_25d.torch_lights.size()):
		var pl = view_25d.torch_lights[i] as PointLight2D
		if pl and pl.visible:
			if i >= 4:
				visible_spell_lights += 1
				if pl.shadow_enabled:
					spell_lights_with_shadows += 1

	assert(spell_lights_with_shadows == 0, "Spell/Nova lights must NEVER have shadow_enabled=true!")
	assert(visible_spell_lights <= 4, "Active spell lights in 2.5D must be capped at <= 4, got %d" % visible_spell_lights)
	print("  [PASS] Test 1: In 2.5D, spell lights strictly have shadow_enabled=false and are capped at %d (<=4)" % visible_spell_lights)

	print("\n=======================================================")
	print("  RESULTS: ALL SPELL LIGHT TESTS PASSED 100%!")
	print("=======================================================\n")
	root.queue_free()
	quit(0)
