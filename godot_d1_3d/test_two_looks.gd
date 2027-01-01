@tool
extends SceneTree

# needs-local: godot_d1_3d/bin/libdiablo.linux.template_debug.x86_64.so
# (the main scene only creates its view when the engine library is built; scripts/run_tests.sh skips this suite without it)

# Plan item 90: the game has two looks, Legacy (the 1996 pixels drawn and lit by Godot) and Definitive (the project's own
# art), and one switch between them, G. The main scene is loaded without starting the engine.

const Pref = preload("res://scripts/art_style_pref.gd")

# The few answers the receiver's frame loop needs from the engine.
class FakeBridge extends Node:
	var in_game := false
	func is_game_running() -> bool: return in_game
	func is_level_loading() -> bool: return false
	func get_loading_level() -> Vector2i: return Vector2i(-1, 0)
	func is_engine_ready() -> bool: return true
	func is_engine_running() -> bool: return true
	func is_quit_requested() -> bool: return false
	func is_modal_active() -> bool: return false
	func is_text_input_active() -> bool: return false

# What the view asks the engine for to draw the hero, a monster (or Town NPC), a corpse, an item, an object and a
# missile: all of them the engine's own pictures.
class FakeLevel extends Node:
	func get_player_continuous_pos() -> Dictionary:
		return {"pos_x": 50.0, "pos_y": 50.0, "tile_x": 50, "tile_y": 50, "dir": 0, "anim_frame": 0, "mode": 0}
	func get_player_class() -> int: return 0
	func get_active_monsters_data() -> Array:
		return [{"id": 3, "is_alive": true, "is_visible": true, "pos_x": 51.0, "pos_y": 50.0, "dir": 0, "anim_frame": 0,
			"name": "Griswold", "mode": 0, "type": -1}]
	func get_active_corpses() -> Array:
		return [{"tile_x": 52, "tile_y": 50, "corpse_idx": 1, "dir": 0, "frame": 0, "monster_name": "Zombie"}]
	func get_active_items() -> Array:
		return [{"id": 5, "tile_x": 50, "tile_y": 51, "curs_id": 90, "anim_frame": 0, "name": "Cap", "quality": 1}]
	func get_active_objects() -> Array:
		return [{"id": 7, "tile_x": 50, "tile_y": 52, "type": 5, "anim_frame": 1, "graphic": "chest1", "pre_flag": false}]
	func get_active_missiles() -> Array:
		return [{"id": 9, "type": 1, "tile_x": 51, "tile_y": 51, "pos_x": 0.0, "pos_y": 1600.0, "dir": 0, "anim_frame": 1,
			"cel": "arrows", "light_flag": false}]
	func _picture(w: int, h: int) -> Dictionary:
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.8, 0.2, 0.2, 1.0))
		return {"width": w, "height": h, "rgba": img.get_data()}
	func get_player_sprite_data() -> Dictionary: return _picture(96, 96)
	func get_monster_sprite_data(_id: int) -> Dictionary: return _picture(128, 128)
	func get_corpse_sprite_data(_idx: int, _dir: int) -> Dictionary: return _picture(128, 96)
	func get_ground_item_sprite_data(_id: int) -> Dictionary: return _picture(96, 160)
	func get_object_sprite_data(_id: int) -> Dictionary: return _picture(96, 128)
	func get_missile_sprite_data(_id: int) -> Dictionary: return _picture(32, 40)

# Two of everything: 1 is drawn by the Definitive layer in 3D, 2 is not. It notes for which of them a picture is asked.
class CountingLevel extends FakeLevel:
	var asked := []
	func _two(d: Dictionary, x: String, px := "") -> Array:
		var a := d.duplicate()
		var b := d.duplicate()
		a["id"] = 1
		b["id"] = 2
		b[x] = d[x] + 1
		if px != "":
			b[px] = d[px] + 32.0
		return [a, b]
	func get_active_monsters_data() -> Array:
		var far := {"id": 3, "is_alive": true, "is_visible": true, "pos_x": 90.0, "pos_y": 20.0, "dir": 0, "anim_frame": 0, "name": "Zombie", "mode": 0, "type": 0}
		return _two({"is_alive": true, "is_visible": true, "pos_x": 51.0, "pos_y": 50.0, "dir": 0, "anim_frame": 0, "name": "Zombie", "mode": 0, "type": 0}, "pos_x").map(func(m): m["name"] = "Zombie %d" % m["id"]; return m) + [far]
	func get_active_corpses() -> Array:
		return _two({"tile_x": 52, "tile_y": 50, "corpse_idx": 1, "dir": 0, "frame": 0, "monster_name": "Zombie"}, "tile_x").map(func(c): c["corpse_idx"] = c["id"]; return c)
	func get_active_objects() -> Array:
		return _two({"tile_x": 50, "tile_y": 52, "type": 5, "anim_frame": 1, "graphic": "chest1", "pre_flag": false}, "tile_x").map(func(o): o["type"] = 4 + o["id"]; return o)
	func get_active_missiles() -> Array:
		return _two({"type": 1, "tile_x": 51, "tile_y": 51, "pos_x": 0.0, "pos_y": 1600.0, "dir": 0, "anim_frame": 1, "cel": "arrows", "light_flag": false}, "tile_x", "pos_x").map(func(m): m["type"] = m["id"]; return m)
	func get_monster_sprite_data(id: int) -> Dictionary: asked.append("monster %d" % id); return super(id)
	func get_corpse_sprite_data(idx: int, dir: int) -> Dictionary: asked.append("corpse %d" % idx); return super(idx, dir)
	func get_object_sprite_data(id: int) -> Dictionary: asked.append("object %d" % id); return super(id)
	func get_missile_sprite_data(id: int) -> Dictionary: asked.append("missile %d" % id); return super(id)

## Plan item 164: the light of a magic thing rises from the middle of the thing, where one clicks it.
func _test_loot_light(item: Node2D, where: String) -> void:
	var spr := _sprite(item)
	var light: Node2D = item.get_node_or_null("LootBeam")
	_check(light != null and light.visible, "a magic thing has its light in %s" % where)
	if light == null:
		return
	var middle := spr.transform * spr.get_rect().get_center()
	_check(light.position.distance_to(middle) < 1.0 and middle.y < -20.0, "it stands at the thing's middle, %s, in %s (%s)" % [middle, where, light.position])
	for part in ["GroundFlare", "Pillar", "Particles"]:
		_check((light.get_node(part) as Node2D).position == Vector2.ZERO, "%s starts there" % part)

class SteppingLevel extends FakeLevel:
	var tick := 5
	var rects: Array[Rect2] = []
	func get_game_tick() -> int: return tick
	func get_active_monsters_data(near := Rect2()) -> Array:
		rects.append(near)
		return []

class FakeLayer extends Node:
	var building := false
	var budget_us := 0
	var rehearsed := false
	func end_rehearsal() -> void: rehearsed = true
	var frames_to_rehearse := 2
	func rehearse() -> bool:
		frames_to_rehearse -= 1
		rehearsed = frames_to_rehearse < 0
		return not rehearsed
	var door_leaves := {}
	var objects_waiting := false
	func update_monsters(_d: float, _m: Array) -> void: pass
	func update_corpses(_c: Array) -> void: pass
	func update_objects(_o: Array, _cover := PackedByteArray()) -> void: pass
	func update_missiles(_d: float, _m: Array) -> void: pass
	var monsters_in_3d := PackedInt32Array([1])
	func drawn_monster_ids() -> PackedInt32Array: return monsters_in_3d
	func drawn_corpse_cells() -> Array: return [Vector2i(52, 50)]
	func drawn_object_ids() -> PackedInt32Array: return PackedInt32Array([1])
	func drawn_missile_ids() -> PackedInt32Array: return PackedInt32Array([1])

var _failed := false

func _check(ok: bool, what: String) -> void:
	print(("  PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_failed = true

func _initialize() -> void:
	var main_node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main_node)
	await process_frame
	var view = main_node.native_25d_instance
	if view == null:
		print("FAIL: no game view")
		quit(1)
		return
	_check(main_node.find_children("FrameEnd", "", false, false).any(func(n): return n.bridge == main_node.diablo_bridge), "the engine is told when a frame has read all it wants")
	_test_names(view)
	_test_view_basics(view, "at the start")
	_test_switch(main_node, view)
	_test_layers(view)
	for look in [Pref.LEGACY, Pref.DEFINITIVE]:
		view.set_art_style(look)
		_test_view_basics(view, "in " + Pref.CHOICE_NAMES[look])
	_test_one_source(view)
	_test_legacy_sprites(view)
	_test_no_hidden_work(view)
	_test_rehearsal(view)
	_test_one_game_view(main_node, view)
	print("ALL PASS: test_two_looks" if not _failed else "test_two_looks FAILED")
	quit(1 if _failed else 0)

func _test_names(view) -> void:
	_check(view.ArtStyle == {"LEGACY": 0, "DEFINITIVE": 1}, "the view knows two looks")
	_check(view.ART_STYLE_NAMES == Pref.CHOICE_NAMES, "the view and the menu use the same names")
	_check(view.DEFAULT_ART_STYLE == Pref.DEFAULT_STYLE and view.get_art_style() == Pref.DEFINITIVE, "the game starts in Definitive")

func _test_switch(main_node, view) -> void:
	var seen := [main_node.cycle_art_style(), main_node.cycle_art_style()]
	_check(seen == [Pref.LEGACY, Pref.DEFINITIVE], "G goes Definitive, Legacy, Definitive (got %s)" % str(seen))
	view.set_art_style(Pref.LEGACY)
	view.set_art_style(99)
	_check(view.get_art_style() == Pref.DEFINITIVE, "an unknown look is the default")
	var labels := [main_node.toggle_graphics_style(), main_node.toggle_graphics_style()]
	_check(labels == ["Legacy", "Definitive Edition"], "the Visuals option goes the same way and names the look (got %s)" % str(labels))

# Definitive's own 3D layers belong to Definitive only.
func _test_layers(view) -> void:
	view.is_active = true
	view.last_level_idx = 0
	view.set_art_style(Pref.LEGACY)
	_check(not view._remake_town_active() and not view.remake_build_pending(), "Legacy never builds the Definitive town")
	view.set_art_style(Pref.DEFINITIVE)
	_check(view._remake_town_active(), "Definitive draws its own town")
	view.is_active = false
	view.last_level_idx = -999

func _test_view_basics(view, when: String) -> void:
	_check(view.player_light != null, "the hero carries a light %s" % when)
	_check(view._tile_filter() == CanvasItem.TEXTURE_FILTER_LINEAR and view.dungeon_tile_material.get_shader_parameter("pixel_art_aa") == true,
		"the tile shader smooths the original pixels %s" % when)

# The engine's pictures are the only source of Legacy: no file of upscaled or exported art is ever looked for.
func _test_one_source(view) -> void:
	var src := FileAccess.get_file_as_string("res://scripts/native_25d_view.gd")
	for word in ["hd_sprite_provider", "HdSpriteProvider", "UpscalerModelConfig", "Image.load_from_file", "dungeon_pbr", "occluder", "_is_hd", "_hd_pending", "baked_shadow"]:
		_check(not src.contains(word), "the view's source has no %s" % word)
	for gone in ["scripts/hd_sprite_provider.gd", "scripts/upscaler_model_config.gd", "scripts/pending_raster_cache.gd", "scripts/monster_family_table.gd", "shaders/realistic_25d_shadow.gdshader"]:
		_check(not FileAccess.file_exists("res://" + gone), "%s is gone" % gone)
	for sh in ["d1de_25d_pbr.gdshader", "entity_color_step.gdshaderinc"]:
		var code := FileAccess.get_file_as_string("res://shaders/" + sh)
		_check(not code.contains("palette_gamma") and not code.contains("hd_enabled"), "%s has no branch for upscaled art" % sh)
	_check(not view.has_method("set_tile_model"), "there is no tile model to choose")

func _sprite(node: Node) -> Sprite2D:
	return node.get_node_or_null("Sprite") as Sprite2D if node != null else null

# Legacy draws every kind of sprite from the engine's picture at its own size; the characters are lit like the floor
# and stand on a soft shadow.
func _test_legacy_sprites(view) -> void:
	var real = view.diablo_bridge
	var fake := FakeLevel.new()
	view.set_art_style(Pref.LEGACY)
	view.diablo_bridge = fake
	view._init_bridge_caps()
	var light := PackedByteArray()
	light.resize(112 * 112)
	var pos := fake.get_player_continuous_pos()
	for level in [0, 2]:
		view.last_level_idx = level
		var where := "Town" if level == 0 else "the Cathedral"
		view.update_player(0.016, light, pos)
		view.update_monsters(0.016, light)
		view.update_objects(light, pos)
		view.update_corpses(light)
		view.update_ground_items(light)
		view.update_missiles(light)
		var hero: Sprite2D = view.player_sprite
		var npc := _sprite(view.monster_nodes.get(3))
		for c: Array in [["the hero", hero, view.player_shadow, 96], ["a monster or NPC", npc, view.monster_nodes[3].get_node("Shadow"), 128]]:
			var spr: Sprite2D = c[1]
			_check(spr.texture != null and spr.texture.get_height() == c[3] and spr.scale == Vector2.ONE, "%s is the engine's picture in %s" % [c[0], where])
			_check(spr.material == view.char_lit_material, "%s is lit like the floor in %s" % [c[0], where])
			_check(c[2].visible and c[2].texture != null, "%s has a soft shadow in %s" % [c[0], where])
		for c: Array in [["a corpse", view.corpse_sprites.get(Vector2i(52, 50)), 96], ["an item", _sprite(view.item_nodes.get(5)), 160],
				["an object", view.object_sprites.get(7), 128], ["a missile", _sprite(view.missile_nodes.get(9)), 40]]:
			var spr: Sprite2D = c[1]
			_check(spr != null and spr.texture != null and spr.texture.get_height() == c[2] and spr.scale == Vector2.ONE, "%s is the engine's picture in %s" % [c[0], where])
		_test_loot_light(view.item_nodes[5], where)
	view.diablo_bridge = real
	view.last_level_idx = -999
	view._init_bridge_caps()
	view.set_art_style(Pref.DEFINITIVE)
	fake.free()

# One view in the game for both looks, and the main menu outside it; the old display modes are gone.
# Between two steps of the engine nothing is asked again (plan item 88), with the exceptions a player would notice.
func _test_engine_steps(view, layer) -> void:
	var real = view.diablo_bridge
	var engine := SteppingLevel.new()
	view.diablo_bridge = engine
	view._init_bridge_caps()
	view._last_game_tick = -1
	var step := func(delta: float) -> bool: return view._engine_stepped(delta)
	_check(step.call(0.01) and not step.call(0.01), "the first frame looks, the next one of the same step does not")
	engine.tick += 1
	_check(step.call(0.01) and not step.call(0.01), "a new step is looked at once")
	layer.objects_waiting = true
	_check(step.call(0.01), "objects still to be built are asked for in every frame")
	layer.objects_waiting = false
	view._forget_sprite_pictures()
	_check(step.call(0.01), "after another gamma or look everything is asked again")
	_check(not step.call(0.1) and step.call(0.2), "and at the latest after a quarter of a second")
	_test_step_work(view, layer, engine)
	view._all_monsters_clock = view.ALL_MONSTERS_S
	engine.rects.clear()
	for i in 3:
		view._monsters_near(0.01)
	_check(engine.rects[0] == Rect2() and engine.rects[1].has_area() and engine.rects[2].has_area(), "all monsters once, then those near the screen")
	view.diablo_bridge = real
	view._init_bridge_caps()
	engine.free()

# What a step brings is shared out over the frames after it (scripts/perf/step_share.gd), and nobody may see that.
func _test_step_work(view, layer, engine) -> void:
	var frame := func() -> Array:
		view._engine_stepped(0.016)
		view.update_monsters(0.016, PackedByteArray())
		return [view._due(&"objects"), view._due(&"lying")]
	frame.call()
	view._last_game_tick = -1
	_check(frame.call() == [true, true], "another level or look: everything in its first frame")
	frame.call()
	engine.tick += 1
	var got := [frame.call(), frame.call(), frame.call(), frame.call()]
	_check(got == [[false, false], [true, false], [false, true], [false, false]], "a step: nothing in its own frame, then the objects, then what lies on the floor (got %s)" % str(got))
	layer.monsters_in_3d = PackedInt32Array()
	got = [frame.call(), frame.call()]
	_check(got == [[false, true], [false, false]], "a monster falls: its body lies there in the same frame, looked at once (got %s)" % str(got))
	layer.monsters_in_3d = PackedInt32Array([1])
	# the sprites cut by the depth picture: those of the last step count until this step's work has been done
	var spr := Sprite2D.new()
	view._remake_depth_cut_on = true
	view._remake_foot(spr, Vector3.ZERO)
	engine.tick += 1
	frame.call()
	_check(spr in view._cut_sprites(), "a sprite keeps its depth until it is its turn again")
	engine.tick += 1
	frame.call()
	_check(not spr in view._cut_sprites(), "one that is no longer drawn does not")
	view._remake_depth_cut_on = false
	spr.free()

func _forget_sprites(view) -> void:
	for nodes: Dictionary in [view.monster_nodes, view.object_sprites, view.corpse_sprites, view.missile_nodes]:
		for n in nodes.values():
			n.free()
		nodes.clear()
	view._forget_sprite_pictures()

# Plan item 88: the Loading screen stays until the level has drawn once what its fights bring on.
func _test_rehearsal(view) -> void:
	var real = view.diablo_bridge
	var layer := FakeLayer.new()
	view.diablo_bridge = CountingLevel.new()
	view._init_bridge_caps()
	view.set_art_style(Pref.DEFINITIVE)
	view.is_active = true
	view.last_level_idx = 2
	view.pending_dungeon_rebuild = false
	view.level_stabilize_frames = 0
	view.remake_dungeon_layer = layer
	view._remake_dungeon_level = view._remake_level_key()
	_check(view._remake_dungeon_active(), "level 2 is drawn in 3D")
	_check(not view.remake_build_pending(), "with no Loading screen nothing is rehearsed")
	view.set_remake_loading_hold(true)
	var sprays: int = view.world_root.get_child_count()
	for i in 2:
		_check(view.remake_build_pending(), "the screen stays, frame %d" % (i + 1))
		view._rehearse()
		_check(view.world_root.get_child_count() == sprays + 3, "blood, bone and fire are drawn")
	view._rehearse()
	_check(not view.remake_build_pending(), "then it goes")
	_check(view.world_root.get_child_count() == sprays, "and no spray is left")
	view.set_remake_loading_hold(false)
	view.remake_dungeon_layer = null
	view._remake_dungeon_level = -1
	view.is_active = false
	view.last_level_idx = -999
	view.diablo_bridge = real
	view._init_bridge_caps()
	layer.free()

# Plan item 88: what the Definitive layer draws in 3D costs nothing in 2D: no picture is asked for a sprite that is hidden, and
# none for a monster off the screen. When the layer goes, the sprites are back.
func _test_no_hidden_work(view) -> void:
	var real = view.diablo_bridge
	var fake := CountingLevel.new()
	var layer := FakeLayer.new()
	view.set_art_style(Pref.DEFINITIVE)
	_forget_sprites(view)
	view.diablo_bridge = fake
	view._init_bridge_caps()
	view.last_level_idx = 2
	view.remake_dungeon_layer = layer
	view.camera.position = Vector2(0, 1600)
	var light := PackedByteArray()
	light.resize(112 * 112)
	var draw := func() -> void:
		fake.asked.clear()
		view.update_monsters(0.016, light)
		view.update_objects(light, fake.get_player_continuous_pos())
		view.update_corpses(light)
		view.update_missiles(light)
	draw.call()
	_check(fake.asked == ["monster 2", "object 2", "corpse 2", "missile 2"], "a picture is asked only for what is drawn in 2D and on the screen (got %s)" % str(fake.asked))
	var shown := func() -> Array:
		return [view.monster_nodes[1].visible, view.monster_nodes[2].visible, view.monster_nodes[3].visible] if view.monster_nodes.size() == 3 else []
	_check(shown.call() == [false, true, false], "the 3D one and the one off the screen are hidden (got %s)" % str(shown.call()))
	view.remake_dungeon_layer = null
	draw.call()
	_check(fake.asked == ["monster 1", "monster 3", "object 1", "corpse 1", "missile 1"], "without the layer the rest comes back (got %s)" % str(fake.asked))
	_check(shown.call() == [true, true, true], "and is shown (got %s)" % str(shown.call()))
	view.remake_dungeon_layer = layer
	_test_engine_steps(view, layer)
	view.remake_dungeon_layer = null
	_forget_sprites(view)
	view.last_level_idx = -999
	view.diablo_bridge = real
	view._init_bridge_caps()
	layer.free()
	fake.free()

func _test_one_game_view(main_node, view) -> void:
	for gone in ["current_display_mode", "sandbox_instance", "mesh_instance", "hero_light"]:
		_check(not gone in main_node, "the receiver has no %s" % gone)
	_check(not main_node.has_method("switch_display_mode"), "nothing switches display modes")
	for node in ["D1DisplayMesh", "GothicAngledLight", "HeroTorchLight", "TorchLightsContainer", "ShadowCastersContainer", "EffectsContainer", "DungeonEmbers3D"]:
		_check(main_node.get_node_or_null("GameView/" + node) == null, "the scene has no %s" % node)
	var real = main_node.diablo_bridge
	var fake := FakeBridge.new()
	main_node.diablo_bridge = fake
	for look in [Pref.LEGACY, Pref.DEFINITIVE]:
		var name: String = Pref.CHOICE_NAMES[look]
		view.set_art_style(look)
		fake.in_game = true
		main_node._process_body(0.016)
		_check(view.is_active and main_node.hud.visible and not main_node.menu_layer.visible, "%s: in the game the view and the HUD show" % name)
		main_node.toggle_graphics_style()
		main_node.toggle_graphics_style()
		_check(view.is_active and main_node.hud.visible, "%s: G twice changes nothing else" % name)
		fake.in_game = false
		main_node._process_body(0.016)
		_check(not view.is_active and not main_node.hud.visible and main_node.menu_layer.visible, "%s: outside the game the menu shows" % name)
	main_node.diablo_bridge = real
	fake.free()
