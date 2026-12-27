extends SceneTree

# Remake Phase 1 Task 5 (docs/superpowers/plans/2026-12-03-remake-p1-town-playable.md): the day/night
# driver and the live 3D Town layer.

const RemakeDayNight = preload("res://scripts/remake/town/day_night.gd")
const RemakeTownLayer = preload("res://scripts/remake/town/remake_town_layer.gd")
const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const RemakeGround = preload("res://scripts/remake/remake_ground.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _test_day_night() -> void:
	var noon: Dictionary = RemakeDayNight.sun_at(0.5)
	var dusk: Dictionary = RemakeDayNight.sun_at(0.75)
	var night: Dictionary = RemakeDayNight.sun_at(0.0)
	for k in ["dir", "color", "energy", "ambient_color", "ambient_energy", "fog_color", "window_glow", "sky_top", "sky_horizon"]:
		if not noon.has(k):
			_fail("sun_at() lacks key %s" % k)
	if (noon["dir"] as Vector3).y <= 0.0 or (dusk["dir"] as Vector3).y <= 0.0 or (night["dir"] as Vector3).y <= 0.0:
		_fail("the light must always come from above")
	if float(night["ambient_energy"]) < 0.2 or float(night["energy"]) < 0.15:
		_fail("night must never be black: ambient %f, moon %f" % [night["ambient_energy"], night["energy"]])
	if float(night["window_glow"]) <= float(noon["window_glow"]):
		_fail("windows glow brighter at night than at noon")
	if (RemakeDayNight.sun_at(0.0)["color"] as Color).is_equal_approx(RemakeDayNight.sun_at(1.0)["color"]) == false:
		_fail("the day must wrap: t = 0 and t = 1 differ")
	var mid: Dictionary = RemakeDayNight.sun_at(0.6)
	if float(mid["energy"]) <= minf(float(noon["energy"]), float(dusk["energy"])) - 0.001 or float(mid["energy"]) >= maxf(float(noon["energy"]), float(dusk["energy"])) + 0.001:
		_fail("between noon and dusk the sun energy should be between theirs")
	if absf(RemakeDayNight.parse_time("noon", 0.3) - 0.5) > 0.0001 or absf(RemakeDayNight.parse_time("dusk", 0.3) - 0.75) > 0.0001 \
			or absf(RemakeDayNight.parse_time("", 0.3) - 0.3) > 0.0001 or absf(RemakeDayNight.parse_time("0.6", 0.3) - 0.6) > 0.0001:
		_fail("parse_time() does not map noon/dusk/empty/number")
	if not _failed:
		print("  PASS: day/night")

func _layout() -> Dictionary:
	var ground := PackedByteArray()
	ground.resize(112 * 112)
	ground.fill(RemakeGround.Ground.GRASS)
	for y in 112:
		ground[y * 112 + 60] = RemakeGround.Ground.WATER
	var houses: Array[Rect2i] = [Rect2i(20, 30, 4, 3)]
	var fences: Array[Rect2i] = [Rect2i(10, 10, 4, 1)]
	var trees: Array[Vector2i] = [Vector2i(40, 40)]
	var props: Array[Vector2i] = [Vector2i(45, 41)]
	var info := [{"door_side": Vector2i(0, 1), "door_t": 0.5, "style": "forge", "owner": "griswold"}]
	return {"ground": ground, "houses": houses, "fences": fences, "trees": trees, "props": props,
		"house_info": info, "fountain": Rect2i(70, 70, 2, 2), "rocks": [Vector2i(50, 41)], "boulders": [Rect2i(60, 60, 3, 2)]}

func _initialize() -> void:
	_test_day_night()

	var layer = RemakeTownLayer.new()
	root.add_child(layer)
	layer.build(_layout(), Vector2i(640, 360))
	await process_frame
	var w: Node3D = layer.world
	if w == null:
		_fail("build() made no world")
	else:
		var counts := {"house": 0, "fence": 0, "tree": 0, "prop": 0}
		for c in w.get_children():
			for k in counts:
				if str(c.name).begins_with("Remake_" + k):
					counts[k] += 1
		if counts != {"house": 1, "fence": 1, "tree": 1, "prop": 1}:
			_fail("built %s, want one of each" % str(counts))
		var h: Node3D = w.get_node_or_null("Remake_house_20_30")
		if h == null or not h.position.is_equal_approx(Vector3(20, 0, 30)):
			_fail("the house should stand at its footprint's corner (20, 0, 30)")
		if layer.hero == null or layer.hero.get_script() != RemakeCharacter:
			_fail("the hero should be a RemakeCharacter")
	layer.update(0.016, RemakeProjection.world_to_view2d(Vector3(50.5, 0, 50.5)), 1.5, Vector2i(640, 360),
		{"world": RemakeProjection.hero_world(50.0, 50.0), "dir": 0, "is_walking": false})
	if layer.hero != null and not layer.hero.position.is_equal_approx(Vector3(50.5, 0, 50.5)):
		_fail("the hero should stand at (50.5, 0, 50.5), got %s" % str(layer.hero.position))
	if layer.viewport.size != Vector2i(640, 360):
		_fail("the viewport should follow the view size")
	# set_hero_node: the old hero is freed, the new one is in the world with the x-ray; every class shows
	for cls in 6:
		var old: Node3D = layer.hero
		var fresh = RemakeCharacter.new(cls)
		layer.set_hero_node(fresh)
		if layer.hero != fresh or fresh.get_parent() != layer.world:
			_fail("set_hero_node(class %d) should make it the hero, in the world" % cls)
		if fresh.hero_class != cls:
			_fail("hero class %d, want %d" % [fresh.hero_class, cls])
		layer.update(0.016, Vector2.ZERO, 1.5, Vector2i(640, 360),
			{"world": Vector3(50.5, 0, 50.5), "dir": 1, "player_class": cls, "visible": true})
		if not fresh.visible or not fresh.position.is_equal_approx(Vector3(50.5, 0, 50.5)):
			_fail("class %d hero should be visible at (50.5, 0, 50.5)" % cls)
		await process_frame
		if is_instance_valid(old):
			_fail("set_hero_node should free the previous hero (class %d)" % cls)
	layer.set_hero_node(layer.hero)   # the same node: no-op
	if not is_instance_valid(layer.hero):
		_fail("set_hero_node with the current hero must not free it")
	# landmarks and townsfolk (docs/superpowers/plans/2026-12-04-remake-town-npcs.md, Task 6)
	if w != null:
		if w.get_node_or_null("Remake_fountain") == null:
			_fail("the fountain rect should build Remake_fountain")
		var hh: Node3D = w.get_node_or_null("Remake_house_20_30")
		if hh == null or hh.find_child("ForgeGlow", true, false) == null:
			_fail("house_info style forge should reach the house generator")
		# final review: only rocks skip shadows; a barrel or crate prop must keep its shadow (no floating props)
		var prop_casts := false
		for mi in w.get_node("Remake_prop_45_41").find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				prop_casts = true
		if not prop_casts:
			_fail("props must keep their shadows")
		for mi in w.get_node("Remake_rock_50_41").find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				_fail("rocks cast no shadow")
				break
	# owner (2026-12-04): boulder clusters; R-6 (plan item 5): ~350 boulder groups used to be one prop
	# node each (353 unique committed meshes inside the 3.0-3.6 s town build). They are MultiMesh
	# instances now: per-group placement and scale as before, shadows kept, one draw call per variant.
	# The headless dummy renderer makes MultiMesh transform storage a no-op (2026-12-12: the same
	# probe returns real values under xvfb), so the transform checks run only on a real display.
	if w != null:
		if w.get_node_or_null("Remake_boulder_60_60") != null:
			_fail("boulders should be MultiMesh instances, not per-group prop nodes")
		var bcount := 0
		var bscale := false
		var borigin := false
		var bshadow := false
		var bmesh := false
		for c in w.get_children():
			if not str(c.name).begins_with("Remake_boulders_mm"):
				continue
			var mmi := c as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				_fail("a Remake_boulders_mm node is not a MultiMeshInstance3D with a multimesh")
				continue
			if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				bshadow = true
			if mmi.multimesh.mesh != null and mmi.material_override != null:
				bmesh = true
			var mm := mmi.multimesh
			bcount += mm.instance_count
			if DisplayServer.get_name() != "headless":
				for i in mm.instance_count:
					var t: Transform3D = mm.get_instance_transform(i)
					if t.basis.x.length() >= 1.5:
						bscale = true
					if t.origin.distance_to(Vector3(61.5, 0.0, 61.0)) < 0.75:
						borigin = true
		if bcount != 1 or not bshadow or not bmesh or (DisplayServer.get_name() != "headless" and (not bscale or not borigin)):
			_fail("the 3x2 boulder group should build one scaled, shadowed MultiMesh instance at (61.5, 0, 61): count=%d scale=%s origin=%s shadow=%s mesh=%s (display=%s)" % [bcount, bscale, borigin, bshadow, bmesh, DisplayServer.get_name()])
	var npcs := [
		{"id": 7, "key": "griswold", "name": "Griswold the Blacksmith", "world": Vector3(23.5, 0, 34.5), "dir": 0},
		{"id": 9, "key": "cow", "world": Vector3(40.5, 0, 50.5), "dir": 3},
		{"id": 11, "key": "slain", "name": "Slain Townsman", "world": Vector3(30.5, 0, 40.5), "dir": 2},
	]
	layer.update_npcs(0.016, npcs)
	if layer.npc_nodes.size() != 3:
		_fail("update_npcs should spawn 3 bodies, has %d" % layer.npc_nodes.size())
	elif not (layer.npc_nodes[7] as Node3D).position.is_equal_approx(Vector3(23.5, 0, 34.5)):
		_fail("Griswold should stand at (23.5, 0, 34.5)")
	else:
		# the names: over the 3D picture and not in it, or they would be as coarse as that is on a phone
		var gris: Label = layer.names.get(7, null)
		var slain: Label = layer.names.get(11, null)
		if gris == null or slain == null or gris.text != "Griswold the Blacksmith" or slain.text != "Slain Townsman" or layer.names.has(9):
			_fail("Griswold and the slain man need a name, the cow none (%s)" % [layer.names])
		elif layer.viewport.is_ancestor_of(gris) or not layer.canvas.is_ancestor_of(gris):
			_fail("the names must be drawn at the screen's resolution, not in the 3D picture")
		else:
			# above the head of somebody standing, low over somebody lying down
			for c: Array in [[gris, 7, 1.8, 3.0], [slain, 11, 0.0, 1.0]]:
				var middle: Vector2 = c[0].position + c[0].size / 2.0
				var feet: Vector3 = (layer.npc_nodes[c[1]] as Node3D).global_position
				var from: Vector2 = layer.camera.unproject_position(feet + Vector3(0, c[2], 0))
				var to: Vector2 = layer.camera.unproject_position(feet + Vector3(0, c[3], 0))
				if absf(middle.x - from.x) > 1.0 or middle.y > from.y + 1.0 or middle.y < to.y - 1.0:
					_fail("%s's name should stand between %s and %s, is at %s" % [c[0].text, from, to, middle])
			layer.name_px = 27.3
			layer.update_npcs(0.016, npcs)
			var middle_was: Vector2 = layer.camera.unproject_position((layer.npc_nodes[7] as Node3D).global_position)
			if gris.get_theme_font_size("font_size") != 27 or absf(gris.position.x + gris.size.x / 2.0 - middle_was.x) > 1.0:
				_fail("a phone's names have the size the view asks for and stay in the middle, is %d at %s" % [gris.get_theme_font_size("font_size"), gris.get_rect()])
			var places: Array = layer.name_places().filter(func(p): return p[0] == gris)
			if layer.name_places().size() != 2 or places.size() != 1 or places[0][1] != gris.get_rect() or places[0][2].distance_to(middle_was) > 1.0:
				_fail("the view must be told where Griswold's name belongs and where he stands (%s, his feet %s)" % [places, middle_was])
			layer.name_px = 0.0
			layer.update_npcs(0.016, npcs.slice(1))
			if layer.names.has(7):
				_fail("Griswold's name stays behind")
			layer.update_npcs(0.016, npcs)
			# on a phone they lie on the screen itself, not in the game view, which is coarser at Low
			var names := preload("res://scripts/ui/touch/screen_names.gd").new()
			root.add_child(names)
			layer.names_on = names
			layer.update_npcs(0.016, npcs.slice(1))
			layer.update_npcs(0.016, npcs)
			if not names.is_ancestor_of(layer.names[7]) or layer.names[7].material != names.material:
				_fail("on a phone Griswold's name belongs on the screen itself")
			layer.names_on = null
			names.free()
			layer.names.erase(7)
			layer.update_npcs(0.016, npcs.slice(1))
			layer.update_npcs(0.016, npcs)
		for body in [layer.npc_nodes[7], layer.hero]:
			var has_xray := false
			for mi in (body as Node3D).find_children("*", "MeshInstance3D", true, false):
				var m := (mi as MeshInstance3D).material_override as ShaderMaterial
				if m != null and m.next_pass is ShaderMaterial and str((m.next_pass as ShaderMaterial).shader.resource_path).ends_with("remake_xray.gdshader"):
					has_xray = true
					break
			if not has_xray:
				_fail("%s should show a silhouette through walls" % str((body as Node).name))
	# the wounded townsman dies while we are in Town: another body lies there, under the same engine id
	var before: Node3D = layer.npc_nodes[11]
	npcs[2]["key"] = "wounded"
	layer.update_npcs(0.016, npcs)
	if layer.npc_nodes[11] == before or layer.npc_nodes[11].npc_key != "wounded":
		_fail("a townsman whose key changed keeps his old body")
	layer.update_npcs(0.016, [npcs[0]])
	await process_frame
	if layer.npc_nodes.size() != 1 or layer.npc_nodes.has(9) or layer.npc_nodes.has(11):
		_fail("an NPC gone from the engine list should be removed")
	if not _failed:
		print("  PASS: fountain, owner styles, townsfolk spawn / move / leave")
	# plan item 64: the Town Portal (missile graphic 6) is drawn in 3D in Town too, and goes with the engine's list
	layer.update(0.016, Vector2.ZERO, 1.0, Vector2i(640, 360), {"pos_x": 20.0, "pos_y": 30.0, "visible": true})
	layer.update_missiles(0.016, [{"id": 7, "type": 6, "anim_frame": 1, "world": layer._hero_pos + Vector3(1, 0, 0)}])
	if not layer.drawn_missile_ids().has(7):
		_fail("the Town Portal is drawn by the Remake Town layer")
	layer.update_missiles(0.016, [])
	if layer.drawn_missile_ids().has(7):
		_fail("the Town Portal goes when the engine stops listing it")
	if not _failed:
		print("  PASS: the Town Portal in Remake Town")
	layer.dispose()
	await process_frame
	await process_frame
	if is_instance_valid(layer):
		_fail("dispose() should free the layer")
	if not _failed:
		print("  PASS: town layer builds, places, follows and disposes")

	await _test_async_build()
	if _failed:
		quit(1)
	else:
		print("ALL PASS: test_remake_town_layer")
		quit(0)

# Plan item 2 (async layer builds): in a live tree build() must not run the whole content in one call —
# it returns while still building, yields between generator calls and fires build_finished exactly once
# when done. Outside a tree (no frames to yield to) the build stays synchronous and produces the same
# world, so the engine-free suites keep asserting right after build().
func _test_async_build() -> void:
	await process_frame   # the tree is live from here: build() slices its content
	var layer = RemakeTownLayer.new()
	root.add_child(layer)
	if layer.get("building") == null:
		_fail("the layer should expose a building flag")
		return
	var big := _big_layout()
	var wall0 := Time.get_ticks_usec()
	layer.build(big, Vector2i(640, 360))
	if not bool(layer.building):
		_fail("build() in a live tree returned with the build already done: %d objects in one call" % _content_count(big))
		return
	var finished := [0]
	layer.build_finished.connect(func() -> void: finished[0] += 1)
	var frames := 0
	while bool(layer.building) and frames < 4000:
		await process_frame
		frames += 1
	if bool(layer.building):
		_fail("the build never finished in %d frames" % frames)
		return
	if finished[0] != 1:
		_fail("build_finished should fire exactly once, fired %d times" % finished[0])
	if frames < 5:
		_fail("a %d-object build finished in %d frames: it never yielded" % [_content_count(big), frames])
	if float(layer.build_ms) <= 0.0:
		_fail("build_ms should report the build time")
	# the wall clock of the sliced build, not of its last slice: a build_ms that only covers the final
	# yield (the first version of the fix did) would fail this
	var wall_us := float(Time.get_ticks_usec() - wall0)
	if float(layer.build_ms) * 1000.0 < wall_us * 0.5:
		_fail("build_ms %f does not cover the %d us the sliced build took" % [float(layer.build_ms), int(wall_us)])
	var sync_layer = RemakeTownLayer.new()   # outside the tree: no frames, straight through
	sync_layer.build(big, Vector2i(640, 360))
	if bool(sync_layer.get("building")):
		_fail("a build outside the tree should not wait for frames")
	if _world_names(sync_layer.world) != _world_names(layer.world):
		_fail("the synchronous and the async build of one layout made different worlds: async=%s sync=%s" % [
			str(_world_names(layer.world)), str(_world_names(sync_layer.world))])
	layer.dispose()
	sync_layer.dispose()
	await process_frame
	await process_frame
	if not _failed:
		print("  PASS: the async build yields, finishes once and matches the synchronous build")

func _content_count(layout: Dictionary) -> int:
	var n := 0
	for k in ["houses", "fences", "trees", "rocks", "boulders", "stone_walls", "props", "porches", "bridges"]:
		n += (layout.get(k, []) as Array).size()
	return n

func _world_names(w: Node3D) -> Array:
	var names := []
	if w == null:
		return names
	for c in w.get_children():
		# the engine's auto-names ("@OmniLight3D@68") carry the global instance id, which differs between
		# two layers built one after another; the named content is what the two builds must match on
		if str(c.name).begins_with("@"):
			continue
		names.append(str(c.name))
	names.sort()
	return names

# ~95 generator calls: far over one build budget, so the sliced build has to yield many times.
func _big_layout() -> Dictionary:
	var l := _layout()
	var houses: Array[Rect2i] = []
	var trees: Array[Vector2i] = []
	var props: Array[Vector2i] = []
	for i in 30:
		houses.append(Rect2i(8 + (i % 6) * 6, 8 + (i / 6) * 6, 3, 2))
		trees.append(Vector2i(70 + (i % 5), 8 + i))
		props.append(Vector2i(100 + (i % 4), 100 + (i / 4)))
	l["houses"] = houses
	l["house_info"] = []
	l["trees"] = trees
	l["props"] = props
	return l
