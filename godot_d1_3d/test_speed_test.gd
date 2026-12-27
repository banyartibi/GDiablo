extends SceneTree

# Plan item 88, stage 5: the speed test in the app (scripts/platform/speed_test.gd). It leaves out one part of the picture
# after the other and tells how long a frame takes without it. Engine-free, on the two real layers.

const SpeedTest = preload("res://scripts/platform/speed_test.gd")
const Page = preload("res://scripts/ui/touch/touch_speed_test.gd")
const Quality = preload("res://scripts/platform/render_quality.gd")
const Level = preload("res://scripts/platform/quality_level.gd")
const FrameClock = preload("res://scripts/platform/frame_clock.gd")
const PictureTest = preload("res://scripts/platform/picture_test.gd")

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


# Everything of the layer the test may touch.
func _state(layer, view: SubViewport, hud: CanvasItem) -> Dictionary:
	var out := {"hud": hud.visible, "hdr": view.use_hdr_2d, "fxaa": view.screen_space_aa, "msaa": layer.viewport.msaa_3d, "smooth": layer.viewport.screen_space_aa,
		"scale": layer.viewport.scaling_3d_scale, "drawn": view.render_target_update_mode, "update": layer.viewport.render_target_update_mode, "glow": layer.env.glow_enabled, "fog": layer.env.fog_enabled}
	for n in layer.world.get_children():
		if n is Node3D:
			out[str(n.name)] = n.visible
	for l: Light3D in layer.world.find_children("*", "Light3D", true, false):
		out["shadow of %s" % l.get_instance_id()] = [l.shadow_enabled, l.shadow_caster_mask]
		out["light %s" % l.get_instance_id()] = l.visible
	return out


# The room is drawn once; the game goes on with the still picture every frame.
func _as_the_game(layer) -> void:
	if layer.get("still") != null:
		layer.still.update(Vector2(layer.viewport.size))


func _run(layer, what: String) -> void:
	var view := SubViewport.new()
	view.use_hdr_2d = true
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	root.add_child(view)
	var hud := Control.new()
	root.add_child(hud)
	await process_frame
	layer.take_quality()           # shares the lamps' shadows out anew, as the layer does now and then
	var before := _state(layer, view, hud)
	var t := SpeedTest.new(layer, view, hud, what)
	t.part_s = 0.06
	t.warm_s = 0.02
	t.chip_s = 0.05
	_check(Engine.max_fps == 0, "%s: no limit to the frame rate while it measures" % what)
	var changed := {}
	var end := Time.get_ticks_msec() + 20000
	var made := 0                  # frames in which the still picture was in the making
	var counted := 0               # of them
	while not t.finished() and Time.get_ticks_msec() < end:
		var part := t.part()
		var busy: bool = layer.get("still") != null and layer.still.busy
		var had: int = t._sums[part].frames if t._sums.has(part) else 0
		t.step(1.0 / 60.0)
		if busy:
			made += 1
			counted += (t._sums[part].frames if t._sums.has(part) else 0) - had
		var now := _state(layer, view, hud)
		if part == t.part() and now != before:
			changed[part] = now.keys().filter(func(k): return now[k] != before.get(k))
		_as_the_game(layer)
		await process_frame
	_check(t.finished(), "%s: it comes to its end" % what)
	if layer.has_method("_set_still"):
		_check(made > 0 and counted == 0, "%s: no frame counts in which the still picture was in the making (%d of %d)" % [what, counted, made])
	for part: String in SpeedTest.PARTS:
		_check(changed.has(part) == not part.begins_with("everything"), "%s: %s changes %s" % [what, part, changed.get(part, [])])
	_check(_state(layer, view, hud) == before and Level.forced < 0, "%s: afterwards all is as it was" % what)
	_check(Engine.max_fps == FrameClock.PHONE_FPS, "%s: and the phone's limit is back" % what)
	var text := t.text()
	_check(text.contains(what) and SpeedTest.PARTS.all(func(p): return text.contains(p)), "%s: one line a part" % what)
	_check(text.contains("script") and text.contains("wait") and text.contains("draws") and text.contains("chip ?"), "with the frame's parts: %s" % text.split("\n")[2])
	# stopped in the middle
	t = SpeedTest.new(layer, view, hud, what)
	for i in 40:
		t.step(0.1)
		if t.part() == "no still world":
			break
	t.step(0.1)
	_check(_state(layer, view, hud) != before, "%s: in the middle something is away" % what)
	t.put_back()
	_check(_state(layer, view, hud) == before and not Quality.shared()._held and Level.forced < 0, "%s: stopped there, all is back" % what)
	if layer.has_method("_set_still"):
		t = SpeedTest.new(layer, view, hud, what)
		for i in 2000:
			if t.part() == "Low, no see-through walls":
				break
			t.step(0.1)
			_as_the_game(layer)
		_check(layer.still != null and layer.still.no_veils, "%s: without see-through walls the still picture has none either" % what)
		t.put_back()
		_check(_state(layer, view, hud) == before, "%s: and all is back again" % what)
	view.free()
	hud.free()


func _init() -> void:
	await process_frame
	Level.phone = true
	FrameClock.phone = true
	FrameClock.pace()
	Level.chosen = Level.AUTOMATIC
	for room: String in ["the game's town", "the game's catacombs"]:
		var v := PictureTest.room(room, Vector2i(64, 64))
		root.add_child(v)
		var layers := v.find_children("*", "", true, false).filter(func(n): return n.has_method("update") and n.get("world") != null and n.get("viewport") != null)
		_check(layers.size() == 1, "%s has its layer" % room)
		if layers.size() == 1:
			while layers[0].building:
				await process_frame
			await _run(layers[0], room)
		v.free()
	await _test_layer_gone()
	await _test_page()
	_test_late_frames()
	await _test_more_script()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails else 0)


# The hero fell down the stairs: the layer is no more.
func _test_layer_gone() -> void:
	var v := PictureTest.room("the game's catacombs", Vector2i(64, 64))
	root.add_child(v)
	var layer = v.find_children("RemakeDungeonLayer", "", true, false)[0]
	while layer.building:
		await process_frame
	var hud := Control.new()
	var t := SpeedTest.new(layer, v, hud, "gone")
	for i in 12:
		t.step(0.1)
	v.free()
	t.step(0.1)
	_check(t.finished() and not Quality.shared()._held, "the level went away: the test is over")
	hud.free()


func _test_page() -> void:
	var v := PictureTest.room("the game's catacombs", Vector2i(64, 64))
	root.add_child(v)
	var layer = v.find_children("RemakeDungeonLayer", "", true, false)[0]
	while layer.building:
		await process_frame
	var hud := Control.new()
	root.add_child(hud)
	var page := Page.new()
	page.test = SpeedTest.new(layer, v, hud, "level 5")
	page.test.part_s = 0.04
	page.test.warm_s = 0.0
	page.test.chip_s = 0.0
	root.add_child(page)
	page.place(Vector2(2400, 1080), 16.0, Rect2(90, 0, 2166, 1080))
	var ended := []
	page.done.connect(func(): ended.append(true))
	_check(page.stop.visible and not page.copy.visible, "while it runs it can be stopped")
	var end := Time.get_ticks_msec() + 20000
	while not page.copy.visible and Time.get_ticks_msec() < end:
		_as_the_game(layer)
		await process_frame
	var copied := []
	page.put_on_clipboard = func(s: String) -> void: copied.append(s)
	page.copy.pressed.emit()
	_check(copied.size() == 1 and copied[0].contains("no still world") and copied[0].contains("package"), "Copy takes the numbers and the phone")
	page.go_on.pressed.emit()
	_check(ended.size() == 1, "Continue goes back to the game")
	page.free()
	hud.free()
	v.free()


# A clock that tells what the test wants.
class Clock extends RefCounted:
	var frame_ms := 0.0
	var script_ms := 0.0
	func render_ms() -> float: return 3.0
	func wait_ms() -> float: return 10.0
	func gpu_ms() -> float: return 0.0


# A screen of 60 Hz shows a frame for whole pictures of its own: 17, 33 or 50 ms. The middle of them says neither how many
# were late nor whether the scripts were.
func _test_late_frames() -> void:
	var sum := FrameClock.Sum.new()
	var clock := Clock.new()
	for i in 20:
		clock.frame_ms = 50.2 if i % 10 == 0 else 33.1
		clock.script_ms = 26.0 if i % 10 == 0 else 11.0
		sum.add(clock.frame_ms / 1000.0, clock)
	_check(sum.spread(60.0) == "1/2/3/more screens 0/90/10/0 %, late ones' script 26, others' 11", "how many frames were late, and their script: %s" % sum.spread(60.0))
	sum = FrameClock.Sum.new()
	clock.frame_ms = 33.4
	for i in 5:
		sum.add(0.0334, clock)
	_check(sum.spread(60.0) == "1/2/3/more screens 0/100/0/0 %", "no late ones: %s" % sum.spread(60.0))
	_check(FrameClock.Sum.new().spread(60.0) == "", "no frames, no words")
	sum.chip_waited = 24.4
	_check(sum.text().contains("chip ~24.4 ms"), "a chip without a clock of its own: the time waited for it (%s)" % sum.text())


# Does the scripts' time count at all, or does the frame wait for the chip anyway? A part with more of it tells.
func _test_more_script() -> void:
	var v := PictureTest.room("the game's catacombs", Vector2i(64, 64))
	root.add_child(v)
	var layer = v.find_children("RemakeDungeonLayer", "", true, false)[0]
	while layer.building:
		await process_frame
	var hud := Control.new()
	var t := SpeedTest.new(layer, v, hud, "more")
	t._at = SpeedTest.PARTS.find("Low, 8 ms more script")
	var began := Time.get_ticks_usec()
	t.step(0.01)
	_check(Time.get_ticks_usec() - began >= 8000, "8 ms more script are 8 ms more")
	t.put_back()
	hud.free()
	v.free()
