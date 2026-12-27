@tool
extends SceneTree

func _init():
	call_deferred("_run_tests")

func _run_tests():
	await process_frame
	print("--- Testing Native 2.5D View Activation, Deactivation and Reactivation ---")

	# Mock bridge
	var bridge_script = GDScript.new()
	bridge_script.source_code = """
extends RefCounted
var cur_level: int = 0 # Town initially
var sol = PackedByteArray()
var grid = PackedInt32Array()
var light = PackedByteArray()

func _init():
	sol.resize(112 * 112)
	sol.fill(1)
	grid.resize(112 * 112)
	grid.fill(2) # Grass path
	light.resize(112 * 112)
	light.fill(0)

	# Place some town scenery at (25, 25): house wall (pid=150), fence (pid=168)
	sol[25 * 112 + 25] = 2
	grid[25 * 112 + 25] = 150 # Scenery piece (th > floor_h)
	sol[25 * 112 + 26] = 2
	grid[25 * 112 + 26] = 168 # Fence piece (th > floor_h)

func get_current_level(): return cur_level
func is_level_loading(): return false
func is_game_running(): return true
func get_dungeon_solidity_grid(): return sol
func get_dungeon_grid(): return grid
func get_dungeon_light_grid(): return light
func get_dungeon_flags_grid(): return PackedByteArray()
func get_dungeon_trans_grid(): return PackedByteArray()
func get_dungeon_trans_mask(): return PackedByteArray()
func get_trans_list(): return PackedByteArray()
func get_dungeon_special_grid(): return PackedInt32Array()
func get_active_monsters_data(): return []
func get_active_objects(): return []
func get_active_lights(): return []
func get_active_items(): return []
func get_player_continuous_pos(): return {"pos_x": 25.0, "pos_y": 25.0, "dir": 0, "anim_frame": 0}
func get_player_sprite_data(): return {"width": 96, "height": 96, "frame": 0, "rgba": PackedByteArray()}

func get_dungeon_piece_lit_texture(pid):
	return get_dungeon_piece_texture(pid)

func get_dungeon_piece_texture(pid):
	# Return a 64x128 image for scenery pieces (pid >= 100), 64x32 for floor pieces
	var tw = 64
	var th = 128 if pid >= 100 else 32
	var img = Image.create(tw, th, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.5, 0.2, 1.0))
	return ImageTexture.create_from_image(img)
"""
	var err = bridge_script.reload()
	if err != OK:
		print("Failed to reload bridge script: ", err)
		quit(1)
		return
	var bridge = bridge_script.new()
	print("\n[Step 1: Test Native 2.5D View Fast-Path Reactivation]")
	var view_script = load("res://scripts/native_25d_view.gd")
	var view_25d = view_script.new()
	view_25d.diablo_bridge = bridge
	root.add_child(view_25d)
	view_25d.activate()
	assert(view_25d.is_active, "ERROR: Native 2.5D view must be active!")
	var initial_tile_count = view_25d.tile_sprites.size()
	print("  Initial 2.5D tile sprites: %d" % initial_tile_count)
	assert(initial_tile_count > 0, "ERROR: Native 2.5D view must build tiles on first activation!")

	# Simulate deactivation and fast-path reactivation (mode switch 2.5D -> Blit -> 2.5D)
	view_25d.deactivate()
	assert(not view_25d.is_active, "ERROR: Native 2.5D view must be deactivated!")
	view_25d.activate()
	assert(view_25d.is_active, "ERROR: Native 2.5D view must be reactivated!")
	assert(view_25d.tile_sprites.size() == initial_tile_count, "ERROR: Fast-path reactivation must preserve tile sprites without re-wiping!")
	print("  [PASS] Fast-path reactivation preserved %d tiles instantly without wiping textures!" % view_25d.tile_sprites.size())

	view_25d.queue_free()
	print("\n--- All Native 2.5D View Activation Tests Passed 100%! ---")
	quit(0)
