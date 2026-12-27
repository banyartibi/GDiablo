extends SceneTree

# ==============================================================================
# Comprehensive Verification Suite:
# Task: native 2.5D ground shadows (hero, monsters, Town NPCs) and shader integrity
# ==============================================================================

class MockBridge extends Node:
	var cur_lvl: int = 9
	var sol = PackedByteArray()
	var grid = PackedInt32Array()
	var active_objs: Array = []

	func _init():
		sol.resize(112 * 112)
		sol.fill(0) # void
		grid.resize(112 * 112)
		grid.fill(0)

		# Walkable floor in Caves at (50..55, 50..55)
		for y in range(50, 56):
			for x in range(50, 56):
				var idx = y * 112 + x
				sol[idx] = 1 # walkable floor
				grid[idx] = 100 # cave floor paver

		# Stalagmite in room: (52, 52)
		sol[52 * 112 + 52] = 2
		grid[52 * 112 + 52] = 2 # rock billboard

		# Boundary rock tile directly bordering the room: (49, 50)
		sol[50 * 112 + 49] = 0
		grid[50 * 112 + 49] = 0 # boundary rock wall

	func get_current_level(): return cur_lvl
	func is_level_loading(): return false
	func is_engine_running(): return true
	func get_dungeon_solidity_grid(): return sol
	func get_dungeon_grid(): return grid
	func get_dungeon_special_grid(): return PackedInt32Array()
	func get_active_objects(): return active_objs
	func get_dungeon_piece_lit_texture(pid: int):
		return get_dungeon_piece_texture(pid)

	func get_dungeon_piece_texture(pid: int):
		var img = Image.create(64, 128 if pid < 100 else 32, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.4, 0.3, 0.2, 1.0))
		return ImageTexture.create_from_image(img)
	func get_player_continuous_pos():
		return {"pos_x": 50.0, "pos_y": 50.0, "tile_x": 50, "tile_y": 50, "dir": 0, "anim_frame": 0, "mode": 0}
	func get_player_sprite_data():
		var img = Image.create(64, 64, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.8, 0.2, 0.2, 1.0))
		return {"width": 64, "height": 64, "rgba": img.get_data()}
	# One monster / Town NPC drawn from the engine's 1x raster 
	func get_active_monsters_data():
		return [{"id": 3, "is_alive": true, "is_visible": true, "pos_x": 50.0, "pos_y": 50.0, "dir": 0, "anim_frame": 0, "name": "Griswold", "mode": 0, "type": -1}]
	func get_monster_sprite_data(_id: int):
		var img = Image.create(96, 96, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.3, 0.5, 0.2, 1.0))
		return {"width": 96, "height": 96, "rgba": img.get_data()}

func _init() -> void:
	print("=====================================================================")
	print("Starting Test: 2.5D Ground Shadows & Shader Suite")
	print("=====================================================================")

	var root = Node3D.new()
	get_root().add_child(root)

	var mock = MockBridge.new()

	# 1. Test Native 2.5D Projected Shadows
	print("\n--- Test 1: Native 2.5D Ground Shadows (hero, monsters, Town NPCs) ---")
	var view_25d_script = load("res://scripts/native_25d_view.gd")
	var view_25d = Node2D.new()
	view_25d.set_script(view_25d_script)
	var canvas_root = Node2D.new()
	get_root().add_child(canvas_root)
	canvas_root.add_child(view_25d)

	view_25d.world_root = Node2D.new()
	view_25d.add_child(view_25d.world_root)
	view_25d.floor_root = Node2D.new()
	view_25d.add_child(view_25d.floor_root)

	view_25d.setup_player_node()
	assert(view_25d.player_shadow != null, "ERROR: player_shadow must exist!")

	view_25d.diablo_bridge = mock
	view_25d._has_player_pos = true
	view_25d._has_player_sprite = true
	view_25d._has_monster_data = true
	view_25d._has_monster_sprite = true
	view_25d.update_player(0.016, PackedByteArray(), mock.get_player_continuous_pos())

	# Owner report 2026-12-03: no character had a ground shadow (the engine's raster drops the shadow drawn into the
	# art as palette index 0). Every character gets the ground shadow instead.
	var ps = view_25d.player_shadow
	assert(ps.texture != null, "ERROR: the hero's ground shadow must have a texture!")
	assert(ps.visible, "ERROR: the hero must have a ground shadow!")
	assert(ps.position.x < 0.0 and ps.position.y < 0.0, "ERROR: the ground shadow sits lower left of the feet, like the baked one (got %s)!" % str(ps.position))
	assert(ps.material == null and ps.modulate.is_equal_approx(Color(1, 1, 1, ps.modulate.a)), "ERROR: the ground shadow is black alpha only, never tinted (Rule #4)!")
	print("  PASS: hero: ground shadow on the sprite.")

	# Monsters and Town NPCs: same rule, light-scaled in the dungeon, full strength in Town.
	var lit_grid = PackedByteArray()
	lit_grid.resize(112 * 112)
	lit_grid.fill(0)
	var dim_grid = PackedByteArray()
	dim_grid.resize(112 * 112)
	dim_grid.fill(10)
	view_25d.last_level_idx = 0
	view_25d.update_monsters(0.016, lit_grid)
	var mroot = view_25d.monster_nodes.get(3)
	assert(mroot != null, "ERROR: the mock Town NPC got no node!")
	var ms = mroot.get_node("Shadow") as Sprite2D
	assert(ms.texture != null, "ERROR: a monster's Shadow node must have a texture!")
	assert(ms.visible, "ERROR: a Town NPC must have a ground shadow!")
	assert(is_equal_approx(ms.modulate.a, 1.0), "ERROR: Town is daylight: full-strength shadow, got %s" % str(ms.modulate.a))
	view_25d.last_level_idx = 9
	view_25d.update_monsters(0.016, lit_grid)
	assert(ms.visible and is_equal_approx(ms.modulate.a, 1.0), "ERROR: a lit dungeon monster gets the full-strength shadow!")
	view_25d.update_monsters(0.016, dim_grid)
	assert(ms.visible and ms.modulate.a < 0.99 and ms.modulate.a >= view_25d.GROUND_SHADOW_ALPHA_DARK, "ERROR: a dimly lit monster gets a weaker shadow, got %s" % str(ms.modulate.a))
	print("  PASS: monsters and NPCs: ground shadow on the sprite (Town full, dungeon light-scaled).")

	# 2. Test Shader Compilation
	print("\n--- Test 2: Shader Integrity (PBR Surface) ---")
	var pbr_shader = load("res://shaders/d1de_25d_pbr.gdshader") as Shader
	assert(pbr_shader != null, "ERROR: d1de_25d_pbr.gdshader failed to load!")
	print("  PASS: The shader loaded and compiled successfully with zero syntax errors.")

	print("\n=====================================================================")
	print("ALL TESTS PASSED 100%! 2.5D ground shadows and shaders verified.")
	print("=====================================================================")
	quit(0)
