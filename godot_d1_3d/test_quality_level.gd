extends SceneTree

# Plan item 88, stage 5: how much of the picture a phone draws (scripts/platform/quality_level.gd): High, Medium, Low, or
# Automatic, which goes down only when the coarsest 3D picture is still too slow. On the two real layers, engine-free.

const Level = preload("res://scripts/platform/quality_level.gd")
const Quality = preload("res://scripts/platform/render_quality.gd")
const PictureTest = preload("res://scripts/platform/picture_test.gd")
const Glow = preload("res://scripts/remake/remake_glow.gd")

const FILE := "user://test_quality_level.cfg"

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _init() -> void:
	await process_frame
	Level.path = FILE
	DirAccess.remove_absolute(FILE)
	_test_choice()
	_test_too_slow()
	for room: String in ["the game's town", "the game's catacombs"]:
		await _test_layer(room)
	Level.phone = false
	DirAccess.remove_absolute(FILE)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails else 0)


func _test_choice() -> void:
	Level.phone = false
	Level.choose(Level.LOW)
	_check(Level.current() == Level.HIGH and Level.value(&"glow"), "the PC draws all of it, whatever is stored")
	Level.phone = true
	_check(Level.current() == Level.LOW, "a phone what its player chose")
	Level.load_choice("a")
	_check(Level.chosen == Level.LOW, "and it is kept")
	Level.too_slow()
	Level.choose(Level.HIGH)
	Level.too_slow()
	_check(Level.current() == Level.HIGH, "nothing changes the player's own choice")
	Level.choose(Level.AUTOMATIC)
	_check(Level.current() == Level.HIGH, "Automatic starts at High")
	Level.too_slow()
	_check(Level.current() == Level.MEDIUM, "too slow: Medium")
	Level.load_choice("a")
	_check(Level.chosen == Level.AUTOMATIC and Level.current() == Level.MEDIUM, "the next start knows it")
	Level.too_slow()
	Level.too_slow()
	_check(Level.current() == Level.LOW, "then Low, and no further")
	Level.load_choice("b")
	_check(Level.current() == Level.HIGH, "a new package tries High again")
	Level.too_slow()
	Level.choose(Level.AUTOMATIC)
	_check(Level.current() == Level.HIGH, "so does choosing Automatic")


# frames of `ms`, of which the processor's own are `own`
func _play(q, ms: float, own: float, seconds: float, gpu := 0.0) -> void:
	for i in int(seconds * 1000.0 / ms):
		q.note(ms / 1000.0, gpu, own)


func _test_too_slow() -> void:
	for gpu: float in [0.0, 78.0]:
		var calls := []
		var q = Quality.new(true)
		q.still_too_slow = func(): calls.append(q.scale)
		_play(q, 78.0, 25.0, 2.0, gpu)
		_check(calls.is_empty(), "first the resolution goes down (chip's time %d)" % gpu)
		_play(q, 78.0, 25.0, 6.0, gpu)
		_check(calls.size() >= 1 and calls[0] == 0.5, "not even 30 at the lowest resolution: told (%s)" % [calls])
	var fair := []
	var f = Quality.new(true)
	f.still_too_slow = func(): fair.append(1)
	_play(f, 28.0, 8.0, 60.0)
	_check(f.scale == 0.5 and fair.is_empty(), "35 frames a second at the lowest resolution keep the picture as it is")
	var busy := []
	var b = Quality.new(true)
	b.scale = 0.5
	b.still_too_slow = func(): busy.append(1)
	_play(b, 50.0, 45.0, 20.0)
	_check(busy.is_empty(), "nor is it the picture's fault when the processor holds it up")
	var m = Quality.new(true)
	m.set_finest(0.5)
	_play(m, 16.6, 4.0, 400.0, 2.0)
	_check(m.scale == 0.5, "Low stays at half the resolution, however fast it is")
	m.set_finest(1.0)
	_check(m.scale == Quality.PHONE_SCALE, "High starts again where a phone starts")
	_play(m, 16.6, 4.0, 400.0, 2.0)
	_check(m.scale == 1.0, "and may go up to every pixel (%s)" % m.scale)


func _casts(l: Light3D, n: VisualInstance3D) -> bool:
	return l.shadow_enabled and (l.shadow_caster_mask & n.layers) != 0


# 0.3.4 (owner: "the shadows are very weak, with the floor mist on one does not see them"): a light of their own, from the side, throws the
# shadows of figures; the other lights leave them dark, the mist too. Low keeps the lights it had: its still picture is drawn with them.
func _check_figure_light(layer: Node, bodies: Array, still: Array, mist: Node3D, on: bool, what: String) -> void:
	var l: DirectionalLight3D = layer.figure_light
	_check(l.visible == on, "%s: the figures' light is %s" % [what, "on" if on else "off"])
	var others: float = layer.key_light.light_energy + layer.env.ambient_light_energy
	if not on:
		_check(is_equal_approx(layer.key_light.light_energy, layer.KEY_ENERGY) and is_equal_approx(layer.env.ambient_light_energy, layer.AMBIENT_ENERGY)
				and is_equal_approx(layer.lantern.light_energy, layer.LANTERN_ENERGY), "%s: the other lights are as strong as before" % what)
		return
	_check(bodies.all(func(n): return _casts(l, n)) and not still.any(func(n): return _casts(l, n)), "%s: only figures stand in its way" % what)
	var way: Vector3 = -l.basis.z
	var length: float = Vector2(way.x, way.z).length() / -way.y
	_check(length > 0.9 and length < 1.6, "%s: a shadow is about as long as its figure is tall (%.2f)" % [what, length])
	var seen := Vector3(way.x, 0.0, way.z)   # as it lies on the floor
	_check(absf(seen.dot(layer.camera.basis.x)) > absf(seen.dot(layer.camera.basis.y)), "%s: it falls to the side in the picture, not behind the figure" % what)
	_check(l.light_energy > others, "%s: most of a floor's light is gone in it (%.2f of %.2f)" % [what, l.light_energy, l.light_energy + others])
	var mat: ShaderMaterial = mist.material_override
	_check(float(mat.get_shader_parameter("in_shadow")) < 0.5, "%s: the mist is dark in it too" % what)
	_check((l.light_cull_mask & mist.layers) != 0 and (layer.key_light.light_cull_mask & mist.layers) == 0, "%s: and only this light counts for the mist" % what)


func _test_layer(room: String) -> void:
	Level.choose(Level.HIGH)
	Glow.level = 1
	var v := PictureTest.room(room, Vector2i(64, 64))
	root.add_child(v)
	var layer = v.find_children("*", "", true, false).filter(func(n): return n.has_method("update") and n.get("world") != null and n.get("viewport") != null)[0]
	while layer.building:
		await process_frame
	var town: bool = layer.get("sun") != null
	var key: DirectionalLight3D = layer.sun if town else layer.key_light
	var bodies: Array = layer.hero.find_children("*", "MeshInstance3D", true, false)
	var still: Array = layer.world.find_children("*", "MeshInstance3D", true, false).filter(func(n): return not layer.hero.is_ancestor_of(n) and n.layers == 1)
	_check(not bodies.is_empty() and not still.is_empty(), "%s has a hero (%d parts) and a world (%d)" % [room, bodies.size(), still.size()])
	var mist: Node3D = layer.world.get_node_or_null("Mist")
	for level: int in [Level.HIGH, Level.MEDIUM, Level.LOW, Level.HIGH]:
		Level.choose(level)
		layer.take_quality()
		var what := "%s, %s" % [room, Level.NAMES[level + 1]]
		_check(bodies.all(func(n): return _casts(key, n)), "%s: the hero throws a shadow" % what)
		_check(still.any(func(n): return _casts(key, n)) == (level != Level.LOW), "%s: the world %s" % [what, "does not" if level == Level.LOW else "too"])
		var lamps: Array = layer.world.find_children("*", "OmniLight3D", true, false).filter(func(l): return l.shadow_enabled)
		if not town:
			_check(lamps.is_empty() == (level != Level.HIGH), "%s: %d lamps throw shadows" % [what, lamps.size()])
			_check(mist != null and mist.visible == (level != Level.LOW), "%s: the mist" % what)
			_check_figure_light(layer, bodies, still, mist, level != Level.LOW, what)
		_check(layer.env.glow_enabled == (level != Level.LOW), "%s: the glow" % what)
	# without being asked, with the next frame's update
	Level.choose(Level.LOW)
	if town:
		layer.update(0.016, Vector2.ZERO, 1.0, Vector2i(64, 64), {})
	else:
		layer.update(0.016, Vector2.ZERO, 1.0, Vector2i(64, 64), {}, PackedByteArray(), PackedByteArray())
	_check(not layer.env.glow_enabled, "%s: a change comes with the next frame" % room)
	# At Low the 3D picture is no larger than it is drawn: the screen's size comes once, in the game view, not twice. The same world on it.
	var px := Vector2i(1200, 540)
	var seen := {}
	for level: int in [Level.HIGH, Level.LOW]:
		Level.choose(level)
		for i in 2:
			if town:
				layer.update(0.016, Vector2(40, 900), 2.0, px, {})
				layer.update_npcs(0.016, [{"id": 7, "key": "smith", "name": "Griswold", "world": Vector3(23.5, 0, 34.5), "dir": 0}])
			else:
				layer.update(0.016, Vector2(40, 900), 2.0, px, {}, PackedByteArray(), PackedByteArray())
		var drawn: float = layer.viewport.size.y * layer.viewport.scaling_3d_scale
		seen[level] = [layer.camera.size, layer.camera.position, layer.names[7].position if town else layer.depth_viewport.size, drawn]
		_check(layer.viewport.size == (px if level == Level.HIGH else px / 2), "%s, %s: the picture has %s" % [room, Level.NAMES[level + 1], layer.viewport.size])
	_check(is_equal_approx(seen[Level.LOW][3], 270.0), "%s, Low: 270 lines are drawn, as before (%.0f)" % [room, seen[Level.LOW][3]])
	_check(seen[Level.LOW].slice(0, 2) == seen[Level.HIGH].slice(0, 2), "%s: the camera is the same" % room)
	if town:
		_check(seen[Level.LOW][2].distance_to(seen[Level.HIGH][2]) <= 1.5, "%s: the names stay where they were: %s, %s" % [room, seen[Level.LOW][2], seen[Level.HIGH][2]])
	else:
		_check(seen[Level.LOW][2] == seen[Level.HIGH][2], "%s: and the sprites' depth" % room)
	v.free()
