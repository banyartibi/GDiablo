extends SceneTree

## Plan item 88, stage 5, Task 4: is the still picture of a phone's Low level (still_picture.gd) the level itself? Run through
## scripts/probe_still.sh: a real level, drawn live and still from the same place, everything that moves away; prints the mean
## difference (of 255), and keeps both pictures side by side when STILL_SHOT is given.

const Level = preload("res://scripts/platform/quality_level.gd")

var game
var layer


func _initialize() -> void:
	game = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(game)
	_run()


func _until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end and not cond.call():
		await process_frame
	return cond.call()


func _layer():
	var view = game.native_25d_instance
	return view.get("remake_dungeon_layer") if view != null and is_instance_valid(view.get("remake_dungeon_layer")) else null


func _run() -> void:
	await process_frame
	var slot := int(OS.get_environment("STILL_SLOT"))
	await _until(func(): return game.diablo_bridge.is_engine_ready(), 30.0)
	game.diablo_bridge.menu_select_single_player()
	await create_timer(1.0).timeout
	Level.forced = Level.LOW
	game.diablo_bridge.launch_hero_game(slot, 0, true)
	if not await _until(func(): return _layer() != null and _layer().rehearsed, 40.0):
		print("[STILL] FAIL: no level came")
		return quit(1)
	layer = _layer()
	layer.set_render_scale(0.5)
	await create_timer(1.0).timeout
	# the same frame of every flame, no figure, no light that flickers
	for n in [layer.monster_host, layer.fx_host, layer.item_host, layer.hero]:
		if n != null:
			n.visible = false
	for n in layer._object_root.find_children("*", "GeometryInstance3D", true, false):   # their lamps stay: the still picture has that light in it
		n.visible = false
	layer._noise = null
	layer.still.flames = 1.0
	for l in layer.torch_lights():
		l.light_energy = l.get_meta(&"base_energy")
	var pieces: int = layer.still.made
	var veils: int = layer.still.veils().size()
	var still := await _shot()
	Level.forced = Level.HIGH
	await process_frame
	await process_frame
	# High with what Low leaves out left out too
	layer.key_light.shadow_caster_mask = Level.FIGURES
	layer.lantern.shadow_enabled = false
	layer.env.glow_enabled = false
	if layer.world.has_node("Mist"):
		layer.world.get_node("Mist").visible = false
	for l in layer.torch_lights():
		l.shadow_enabled = false
	layer.set_render_scale(0.5)
	var live := await _shot()
	if live.get_size() != still.get_size():      # Low's picture has fewer pixels of its own
		live.resize(still.get_width(), still.get_height(), Image.INTERPOLATE_BILINEAR)
	print("[STILL] level %d: %s, %d pieces, %d of them see-through walls" % [slot - 49, _differ(live, still), pieces, veils])
	var shot := OS.get_environment("STILL_SHOT")
	if shot != "":
		var both := Image.create(live.get_width(), live.get_height() * 2, false, live.get_format())
		both.blit_rect(live, Rect2i(Vector2i.ZERO, live.get_size()), Vector2i.ZERO)
		both.blit_rect(still, Rect2i(Vector2i.ZERO, live.get_size()), Vector2i(0, live.get_height()))
		both.save_png(shot)
	quit()


func _shot() -> Image:
	await create_timer(0.3).timeout
	layer._shadow_clock = -1000.0
	await RenderingServer.frame_post_draw
	return layer.viewport.get_texture().get_image()


func _differ(a: Image, b: Image) -> String:
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	var x := a.get_data()
	var y := b.get_data()
	var sum := 0
	var far := 0
	var light := [0, 0]
	for i in range(0, x.size(), 7):
		var d := absi(x[i] - y[i])
		sum += d
		far += 1 if d > 24 else 0
		light[0] += x[i]
		light[1] += y[i]
	var n := x.size() / 7.0
	return "mean difference %.2f of 255, %.1f %% of it over 24, brightness %.1f live, %.1f still" % [sum / n, far * 100.0 / n, light[0] / n, light[1] / n]
