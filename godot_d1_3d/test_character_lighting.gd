@tool
extends SceneTree

# needs-local: godot_d1_3d/bin/libdiablo.linux.template_debug.x86_64.so
# (the main scene only creates its views when the engine library is built; scripts/run_tests.sh skips this suite without it)

# Character lighting (docs/superpowers/specs/2026-12-02-character-lighting-design.md):
#   1. the Town sun is one set of values shared by the tile shader and the characters:
#      set_town_sun() reaches the tile material's sun_dir / sun_color / sun_strength uniforms and the
#      character materials' too.
#   2. in both looks the lit character materials use entity_lit.gdshader,
#      share the tile light map and get the unmasked one, the texel ratio of the style and Rule #4 gamma.
#   9. ground shadows (owner report 2026-12-03): hero, monsters and Town NPCs get one in both styles where
#      their sprite has no baked shadow (the engine's 1x raster drops it), sized in world px, never tinted.

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	quit(1)

func _initialize() -> void:
	var main_node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main_node)
	await process_frame
	var view = main_node.native_25d_instance
	if view == null:
		_fail("no Definitive Edition view")
		return

	# 1. the Town sun reaches the tile material
	view.set_town_sun(Vector3(0.2, -0.5, 0.8), Color(0.9, 0.8, 0.7), 0.6)
	var mat: ShaderMaterial = view.dungeon_tile_material
	var strength = mat.get_shader_parameter("sun_strength")
	var col = mat.get_shader_parameter("sun_color")
	var dir = mat.get_shader_parameter("sun_dir")
	if strength == null or absf(float(strength) - 0.6) > 0.0001:
		_fail("tile sun_strength should be 0.6, got %s" % str(strength))
		return
	if not (col is Vector3) or not col.is_equal_approx(Vector3(0.9, 0.8, 0.7)):
		_fail("tile sun_color should be (0.9, 0.8, 0.7), got %s" % str(col))
		return
	if not (dir is Vector3) or not dir.is_equal_approx(Vector3(0.2, -0.5, 0.8)):
		_fail("tile sun_dir should be (0.2, -0.5, 0.8), got %s" % str(dir))
		return
	for cm in [view.char_lit_material, view.char_lit_remake_material]:
		if cm == null:
			_fail("character material missing")
			return
		for p in ["sun_dir", "sun_color", "sun_strength"]:
			if cm.get_shader_parameter(p) != mat.get_shader_parameter(p):
				_fail("character %s %s != tile %s" % [p, str(cm.get_shader_parameter(p)), str(mat.get_shader_parameter(p))])
				return
	view.set_town_sun(view.SUN_DIR, view.SUN_COLOR, 1.0)
	print("  PASS: Town sun reaches the tile and character materials")

	# 2. lit character materials in every art style
	for style in view.ArtStyle.values():
		view.set_art_style(style)
		var lit: ShaderMaterial = view.char_lit_material
		var atlas: ShaderMaterial = view.char_lit_remake_material   # Definitive's own rendered characters
		for m in [lit, atlas]:
			if m.shader == null or m.shader.resource_path != "res://shaders/entity_lit.gdshader":
				_fail("style %d: lit material shader is %s" % [style, str(m.shader.resource_path if m.shader else null)])
				return
			var mode = 4 if m == atlas else view.entity_hd_material.get_shader_parameter("upscaler_mode")   # no smoothing on a render
			if m.get_shader_parameter("upscaler_mode") != mode:
				_fail("style %d: lit upscaler_mode %s should be %s" % [style, str(m.get_shader_parameter("upscaler_mode")), str(mode)])
				return
			if m.get_shader_parameter("light_map") != view.light_map_texture:
				_fail("style %d: light_map is not the tile light map" % style)
				return
			if view.light_map_raw_texture == null or m.get_shader_parameter("light_map_raw") != view.light_map_raw_texture:
				_fail("style %d: light_map_raw is not the unmasked light map" % style)
				return
		var tpw = lit.get_shader_parameter("texels_per_world_px")
		if tpw == null or absf(float(tpw) - 1.0) > 0.0001:
			_fail("style %d: 1x texels_per_world_px should be 1.0, got %s" % [style, str(tpw)])
			return
		view._apply_palette_gamma(80)   # slider 80 = the engine's pow(c, 0.5)
		var g_up = atlas.get_shader_parameter("gamma")
		var g = lit.get_shader_parameter("gamma")
		view._apply_palette_gamma(30)
		if g_up == null or absf(float(g_up) - view.CHAR_LIT_GAMMA / 0.5) > 0.0001:
			_fail("style %d: the gamma of Definitive's own art at slider 80 should be %s, got %s" % [style, str(view.CHAR_LIT_GAMMA / 0.5), str(g_up)])
			return
		if g == null or absf(float(g) - view.CHAR_LIT_GAMMA) > 0.0001:
			_fail("style %d: 1x gamma should be %s, got %s" % [style, str(view.CHAR_LIT_GAMMA), str(g)])
			return
	print("  PASS: lit character materials in every art style")

	# 3. the hand-tuned character tints are gone; the engine's visibility rule stays
	var src = FileAccess.get_file_as_string("res://scripts/native_25d_view.gd")
	for fn in ["func update_player(", "func update_monsters("]:
		var i = src.find(fn)
		if i < 0:
			_fail("%s not found" % fn)
			return
		var j = src.find("\nfunc ", i + 1)
		var body = src.substr(i, (j if j > 0 else src.length()) - i)
		for bad in ["self_modulate = Color(1.5", "Color(1.48", "* m_bright"]:
			if body.contains(bad):
				_fail("%s still contains '%s'" % [fn, bad])
				return
		if fn == "func update_monsters(" and not body.contains("m_light >= 15"):
			_fail("update_monsters lost the m_light >= 15 visibility rule")
			return
	print("  PASS: character tints retired, visibility rule kept")

	# 4. the hero starts on the lit material
	if view.player_sprite.material != view.char_lit_material:
		_fail("player_sprite should use char_lit_material after setup")
		return
	print("  PASS: hero on the lit material")

	# 5. one path writes is_town to the tile and character materials
	for t in [true, false]:
		view._set_town_uniforms(t)
		for cm in view._character_materials():
			if cm.get_shader_parameter("is_town") != view.dungeon_tile_material.get_shader_parameter("is_town") or cm.get_shader_parameter("is_town") != t:
				_fail("is_town %s did not reach the character materials" % str(t))
				return
	print("  PASS: _set_town_uniforms drives tile and character materials")

	# 6. a monster sprite gets the lit material (no Town NPC node path exists besides this one)
	var m_root = view.get_or_create_monster_node(-1)
	var m_spr = m_root.get_node("Sprite") if m_root else null
	if m_spr == null or m_spr.material != view.char_lit_material:
		_fail("monster sprite should use char_lit_material")
		return
	m_root.queue_free()
	view.monster_nodes.erase(-1)
	print("  PASS: monster sprite on the lit material")

	# 7. one floor light curve: both shaders include it and neither keeps its own min_amb literal
	for sh in ["res://shaders/d1de_25d_pbr.gdshader", "res://shaders/entity_lit.gdshader"]:
		var ssrc = FileAccess.get_file_as_string(sh)
		if not ssrc.contains("#include \"res://shaders/floor_light_curve.gdshaderinc\""):
			_fail("%s does not include floor_light_curve.gdshaderinc" % sh)
			return
		var rx = RegEx.new()
		rx.compile("min_amb\\s*=\\s*[0-9]")
		if rx.search(ssrc) != null:
			_fail("%s defines its own min_amb literal" % sh)
			return
	print("  PASS: floor and characters share floor_light_curve.gdshaderinc")

	# 8. items, corpses and objects (unlit shader): no squared colour, no lift, the floor's light curve
	# (owner report 2026-12-03: objects next to the lit hero read too dark).
	var usrc = FileAccess.get_file_as_string("res://shaders/entity_hd_upscaler.gdshader")
	if not usrc.contains("v_modulate = COLOR") or not usrc.contains("entity_color_step(TEXTURE, UV, v_modulate)"):
		_fail("entity_hd_upscaler.gdshader must pass the vertex COLOR (fragment COLOR already holds the texture)")
		return
	if absf(float(view.entity_hd_material.get_shader_parameter("brightness")) - 1.0) > 0.0001:
		_fail("unlit material brightness lift should be 1.0, got %s" % str(view.entity_hd_material.get_shader_parameter("brightness")))
		return
	if absf(float(view.entity_hd_material.get_shader_parameter("gamma")) - 1.0) > 0.0001:
		_fail("entity_hd_material gamma lift should be 1.0, got %s" % str(view.entity_hd_material.get_shader_parameter("gamma")))
		return
	view._apply_palette_gamma(80)
	var ug = float(view.entity_hd_material.get_shader_parameter("gamma"))
	view._apply_palette_gamma(30)
	if absf(ug - 1.0) > 0.0001:
		_fail("the engine's pictures already carry the palette gamma: entity_hd_material gamma at slider 80 should be 1.0, got %s" % str(ug))
		return
	var inc = FileAccess.get_file_as_string("res://shaders/floor_light_curve.gdshaderinc")
	var rx_amb = RegEx.new()
	rx_amb.compile("FLOOR_MIN_AMB\\s*=\\s*([0-9.]+)\\s*;")
	var rx_tint = RegEx.new()
	rx_tint.compile("FLOOR_LIGHT_TINT\\s*=\\s*vec3\\(\\s*([0-9.]+)\\s*,\\s*([0-9.]+)\\s*,\\s*([0-9.]+)\\s*\\)")
	var m_amb = rx_amb.search(inc)
	var m_tint = rx_tint.search(inc)
	if m_amb == null or m_tint == null:
		_fail("floor_light_curve.gdshaderinc: FLOOR_MIN_AMB / FLOOR_LIGHT_TINT not found")
		return
	var inc_tint = Color(float(m_tint.get_string(1)), float(m_tint.get_string(2)), float(m_tint.get_string(3)))
	if absf(float(m_amb.get_string(1)) - view.FLOOR_MIN_AMB) > 0.0001 or not inc_tint.is_equal_approx(view.FLOOR_LIGHT_TINT):
		_fail("view FLOOR_MIN_AMB / FLOOR_LIGHT_TINT differ from floor_light_curve.gdshaderinc")
		return
	for v in range(16):
		var l = float(view.DUNGEON_LIGHT_LUT[v]) / 255.0
		var want = Color(view.FLOOR_MIN_AMB, view.FLOOR_MIN_AMB, view.FLOOR_MIN_AMB).lerp(view.FLOOR_LIGHT_TINT, l)
		var got: Color = view.floor_light_color(v, false)
		if not got.is_equal_approx(want):
			_fail("floor_light_color(%d) dungeon %s != floor %s" % [v, str(got), str(want)])
			return
	view.set_town_sun(Vector3(-0.35, -0.55, 0.75), Color(1.10, 1.08, 1.02), 1.0)
	if not view.floor_light_color(5, true).is_equal_approx(Color(1.10, 1.08, 1.02)):
		_fail("floor_light_color in Town should be the sun colour x strength, got %s" % str(view.floor_light_color(5, true)))
		return
	for fn in ["func update_objects(", "func update_ground_items(", "func update_corpses("]:
		var i2 = src.find(fn)
		var j2 = src.find("\nfunc ", i2 + 1)
		var body2 = src.substr(i2, (j2 if j2 > 0 else src.length()) - i2)
		for bad in ["Color(1.50, 1.46, 1.38)", "Color(1.45, 1.42, 1.35)", "Color(0.040, 0.042, 0.055)", "Color(1.05, 1.02, 0.98)", "Color(0.25, 0.24, 0.23)", "Color(0.20, 0.19, 0.18)"]:
			if body2.contains(bad):
				_fail("%s still contains the hand tint %s" % [fn, bad])
				return
	print("  PASS: items, corpses and objects: no squared colour, no lift, floor light curve")

	# 9. ground shadows: the Shadow nodes are real (textured), a sprite gets one in both styles at the same world
	# size whatever its texel size, and update_player / update_monsters never force the shadow off.
	if view.player_shadow == null or view.player_shadow.texture == null:
		_fail("the hero's PlayerShadow node needs a texture")
		return
	var m9 = view.get_or_create_monster_node(-1)
	var m9_shadow = m9.get_node_or_null("Shadow") as Sprite2D
	if m9_shadow == null or m9_shadow.texture == null:
		_fail("a monster root's Shadow node needs a texture")
		return
	m9.queue_free()
	view.monster_nodes.erase(-1)
	for style in view.ArtStyle.values():
		view.set_art_style(style)
		var probe := Sprite2D.new()
		var sh = view._new_ground_shadow("ProbeShadow")
		# the engine's 1x raster
		probe.texture = ImageTexture.create_from_image(Image.create(96, 96, false, Image.FORMAT_RGBA8))
		probe.scale = Vector2(1, 1)
		view._update_ground_shadow(sh, probe)
		if not sh.visible:
			_fail("style %d: a raster sprite must get a ground shadow" % style)
			return
		var raster_scale: Vector2 = sh.scale
		var want_x: float = view.GROUND_SHADOW_SIZE.x / float(sh.texture.get_width())
		if absf(raster_scale.x - want_x) > 0.0001:
			_fail("style %d: a 96 px frame's shadow should be %s wide in world px, scale %s != %s" % [style, str(view.GROUND_SHADOW_SIZE.x), str(raster_scale.x), str(want_x)])
			return
		if sh.position.x >= 0.0 or sh.position.y >= 0.0:
			_fail("style %d: the shadow sits lower left of the feet like the baked one, got %s" % [style, str(sh.position)])
			return
		if sh.material != null or not sh.modulate.is_equal_approx(Color(1, 1, 1, sh.modulate.a)):
			_fail("style %d: the ground shadow is black alpha only (Rule #4: no tint)" % style)
			return
		# the same figure with twice the texels at half the scale: the same size
		probe.texture = ImageTexture.create_from_image(Image.create(192, 192, false, Image.FORMAT_RGBA8))
		probe.scale = Vector2(0.5, 0.5)
		view._update_ground_shadow(sh, probe)
		if not sh.scale.is_equal_approx(raster_scale):
			_fail("style %d: shadow size must follow the sprite's world height, not its texel size (%s vs %s)" % [style, str(sh.scale), str(raster_scale)])
			return
		# the soles, not the frame bottom: 1x frames have empty rows under the feet
		var padded := Image.create(96, 96, false, Image.FORMAT_RGBA8)
		padded.fill_rect(Rect2i(30, 10, 36, 70), Color(1, 1, 1, 1))   # opaque rows 10..79, 16 empty rows below
		var ptex: ImageTexture = view._char_raster_texture(padded)
		if absf(float(ptex.get_meta(view.GROUND_SHADOW_PAD_META, -1.0)) - 16.0) > 0.0001:
			_fail("style %d: _char_raster_texture should record 16 empty rows under the soles, got %s" % [style, str(ptex.get_meta(view.GROUND_SHADOW_PAD_META, -1.0))])
			return
		probe.texture = ptex
		probe.scale = Vector2(1, 1)
		view._update_ground_shadow(sh, probe)
		if absf(sh.position.y - (view.GROUND_SHADOW_CENTER.y - 16.0)) > 0.0001:
			_fail("style %d: the shadow must sit at the soles (16 rows above the frame bottom), y %s" % [style, str(sh.position.y)])
			return
		# a sprite without a picture has none
		probe.texture = null
		view._update_ground_shadow(sh, probe)
		if sh.visible:
			_fail("style %d: a sprite without a picture must not get a ground shadow" % style)
			return
		# light-scaled strength
		probe.texture = ptex
		view._update_ground_shadow(sh, probe, 0.5)
		if not sh.visible or absf(sh.modulate.a - 0.5) > 0.0001:
			_fail("style %d: strength 0.5 should give alpha 0.5, got %s" % [style, str(sh.modulate.a)])
			return
		sh.free()
		probe.free()
	for fn in ["func update_player(", "func update_monsters("]:
		var i3 = src.find(fn)
		var j3 = src.find("\nfunc ", i3 + 1)
		var body3 = src.substr(i3, (j3 if j3 > 0 else src.length()) - i3)
		for bad in ["player_shadow.visible = false", "m_shadow.visible = false"]:
			if body3.contains(bad):
				_fail("%s forces the ground shadow off again ('%s')" % [fn, bad])
				return
		if not body3.contains("_update_ground_shadow("):
			_fail("%s does not drive the ground shadow" % fn)
			return
	print("  PASS: ground shadows: hero, monsters and Town NPCs in both styles")

	print("ALL CHARACTER LIGHTING CHECKS PASSED")
	quit(0)
