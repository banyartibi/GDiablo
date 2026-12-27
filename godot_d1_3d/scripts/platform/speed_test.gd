extends RefCounted

## The speed test (plan item 88, stage 5): over the level the hero stands in it leaves out one part of the picture after
## the other, and tells how long a frame takes without it. Made for phones that are not at hand: the player sends the
## text. touch_speed_test.gd is its page. Nothing it changes stays changed.

const Quality = preload("res://scripts/platform/render_quality.gd")
const FrameClock = preload("res://scripts/platform/frame_clock.gd")
const Level = preload("res://scripts/platform/quality_level.gd")

const PARTS := ["everything", "3D at 50%", "no shadows", "no lamps", "no still world", "no 3D at all", "quality Medium",
	"quality Low", "Low, 8 ms more script",   # a frame that waits for the chip gets no longer by them
	"Low, 3D at 35%", "Low, no shadows", "Low, no lamps", "Low, no still world", "Low, no see-through walls",
	"Low, no objects", "Low, no still picture", "Low, no buttons", "Low, no 3D at all", "Low, no 3D and game view", "Low, nothing drawn",   # what a frame costs without the level
	"Low, once more", "everything, once more"]   # how much a number is worth
const AGAIN := 4                   # _time_chip
const LONGEST_WAIT := 8.0          # for the still picture to be made

var part_s := 3.0
var warm_s := 0.6                  # of them: a change costs a few frames itself
var chip_s := 0.6                  # and after them, for the chip's own time where the phone does not tell it (_time_chip)
var layer: Node = null             # remake_town_layer.gd or remake_dungeon_layer.gd
var game_view: SubViewport = null
var hud: Node = null                # touch_hud.gd, a CanvasLayer

var _place := ""
var _at := 0
var _clock := 0.0
var _waited := 0.0
var _sums := {}
var _hidden: Array[Array] = []     # [object, property, what it was]
var _away: Array[Array] = []       # [object, property, what it is now]
var _vsync := DisplayServer.VSYNC_ENABLED
var _asked := false
var _tiny := SubViewport.new()
var _timing := false
var _chip: Array[float] = []


func _init(p_layer: Node, p_view: SubViewport, p_hud: Node, place: String) -> void:
	layer = p_layer
	game_view = p_view
	hud = p_hud
	_place = place
	_vsync = DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # a phone may refuse it; the text tells
	_pace(true)
	Quality.shared().hold(Quality.shared().scale)
	_force(Level.HIGH)              # what every part is compared with
	var seen: Array[Viewport] = [layer.viewport, game_view, layer.get_tree().root]
	if layer.get("depth_viewport") != null:
		seen.append(layer.depth_viewport)
	FrameClock.shared().watch(seen)
	_tiny.size = Vector2i(2, 2)
	_tiny.render_target_update_mode = SubViewport.UPDATE_ONCE
	layer.get_tree().root.add_child(_tiny)
	_leave_out(part())


func part() -> String:
	return PARTS[_at] if _at < PARTS.size() else ""


func finished() -> bool:
	return _at >= PARTS.size()


## Every frame, from the page.
func step(delta: float) -> void:
	if finished():
		return
	if part().ends_with("more script"):
		var began := Time.get_ticks_usec()
		while Time.get_ticks_usec() - began < 8000:
			pass
	if not is_instance_valid(layer) or not is_instance_valid(game_view):   # another level
		_at = PARTS.size()
		put_back()
		return
	# Low draws its still picture first, a piece a frame: those frames are slow and gone after two seconds
	if layer.get("still") != null and layer.still.busy and _waited < LONGEST_WAIT:
		_waited += delta
		_clock = 0.0
	else:
		_clock += delta
	if _timing:
		_time_chip()
	elif _clock > warm_s:
		if not _sums.has(part()):
			_sums[part()] = FrameClock.Sum.new()
		_sums[part()].add(delta, FrameClock.shared())
	if _clock >= part_s and not _timing and chip_s > 0.0 and _sums.has(part()) and _sums[part()].of("chip") <= 0.0:
		_timing = true
	if _clock >= part_s + (chip_s if _timing else 0.0) and _sums.has(part()):
		if _timing:
			_note_chip(_sums[part()])
		_restore()
		_clock = 0.0
		_waited = 0.0
		_at += 1
		# A phone that has no "off" waits for the screen: 17, 33, 50 ms and nothing between. Mailbox does not, where there is one.
		if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_ENABLED and not _asked:
			_asked = true
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)
		if finished():
			put_back()
			return
		_leave_out(part())
	for a in _away:                # the layer sets some of them itself, every frame or now and then
		if is_instance_valid(a[0]) and a[0].get(a[1]) != a[2]:
			a[0].set(a[1], a[2])


## The chip's time on a phone that does not tell it (Doogee V20): the same frame is drawn AGAIN times without being shown,
## and a picture can only be read when the chip is done with all of it. No screen and no script is in that time, so it is
## not in whole pictures of the screen as the length of a frame is. On the PC it is within half a millisecond of the
## chip's own clock. (To read once at the end of every frame is not: a chip that had to wait for the scripts starts slowly.)
func _time_chip() -> void:
	_tiny.get_texture().get_image()      # what it still has to do
	var began := Time.get_ticks_usec()
	for i in AGAIN:
		RenderingServer.force_draw(false)
	_tiny.get_texture().get_image()
	_chip.append((Time.get_ticks_usec() - began) / 1000.0 / AGAIN)


func _note_chip(sum: FrameClock.Sum) -> void:
	_timing = false
	if DisplayServer.get_name() != "headless" and not _chip.is_empty():
		_chip.sort()
		sum.chip_waited = _chip[_chip.size() / 2]
	_chip.clear()


func put_back() -> void:
	_at = PARTS.size()
	_timing = false
	if is_instance_valid(_tiny):
		_tiny.free()
	_restore()
	if Quality.shared()._held:
		Quality.shared().release()
		_force(-1)
		DisplayServer.window_set_vsync_mode(_vsync)
		_pace(false)


func _pace(unlimited: bool) -> void:
	FrameClock.unlimited = unlimited
	FrameClock.pace()


func _restore() -> void:
	_away.clear()
	for h in _hidden:
		if is_instance_valid(h[0]):
			h[0].set(h[1], h[2])
	_hidden.clear()


func _hide(o: Object, property: String, value: Variant) -> void:
	if o != null and o.get(property) != value:
		_hidden.append([o, property, o.get(property)])
		_away.append([o, property, value])
		o.set(property, value)


func _leave_out(what: String) -> void:
	var view: SubViewport = layer.viewport
	if what.begins_with("Low, "):
		_force(Level.LOW, 0.35 if what == "Low, 3D at 35%" else 1.0)
		what = what.trim_prefix("Low, ")
	match what:
		"3D at 50%":
			_hide(view, "scaling_3d_scale", 0.5)
		"3D at 35%", "8 ms more script", "once more":   # the first is done above, the second in step()
			pass
		"no shadows":
			_no_shadows()
		"no lamps":
			for l: Light3D in _lights():
				if not l is DirectionalLight3D:
					_hide(l, "visible", false)
		"no still world":
			for n in layer.world.get_children():
				if n is Node3D and not (n is Light3D or n is Camera3D) and not n in _living() and n.name != &"Mist":
					_hide(n, "visible", false)
		"no see-through walls":          # in the still picture's second one, or live where that is not made yet
			_hide(layer.get("still"), "no_veils", true)
			for n: MeshInstance3D in layer.world.find_children("*", "MeshInstance3D", true, false):
				if n.get_surface_override_material_count() > 0 and n.get_surface_override_material(0) != null:
					_hide(n, "visible", false)
		"no objects":                    # barrels, chests, torches; not their light
			for n: GeometryInstance3D in layer.world.find_children("*", "GeometryInstance3D", true, false):
				if layer.get("_object_root") != null and layer._object_root.is_ancestor_of(n):
					_hide(n, "visible", false)
		"no still picture":
			_hide(layer.get("still"), "visible", false)
		"no buttons":
			_hide(hud, "visible", false)
		"no 3D at all":
			_no_3d()
		"no 3D and game view":
			_no_3d()
			_hide(game_view, "render_target_update_mode", SubViewport.UPDATE_DISABLED)
		"nothing drawn":
			_no_3d()
			_hide(game_view, "render_target_update_mode", SubViewport.UPDATE_DISABLED)
			_hide(hud, "visible", false)
		"quality Medium":
			_force(Level.MEDIUM)
		"quality Low":
			_force(Level.LOW)
		_:
			_force(Level.HIGH)


func _force(level: int, finest := 1.0) -> void:
	Level.forced = level
	if not is_instance_valid(layer):
		return
	layer.take_quality()
	if level > Level.HIGH:
		var part := minf(minf(Quality.shared().scale, Level.value(&"finest")), finest)
		_hide(layer.viewport, "scaling_3d_scale", minf(part / float(Level.value(&"picture")), 1.0))


func _lights() -> Array[Node]:
	return layer.world.find_children("*", "Light3D", true, false)


func _living() -> Array:
	var npcs: Dictionary = layer.get("npc_nodes") if layer.get("npc_nodes") != null else {}
	return ([layer.hero, layer.get("monster_host"), layer.fx_host, layer.item_host] + npcs.values()).filter(func(n): return n != null and is_instance_valid(n))


func _no_3d() -> void:
	_hide(layer.viewport, "render_target_update_mode", SubViewport.UPDATE_DISABLED)
	_hide(layer.get("depth_viewport"), "render_target_update_mode", SubViewport.UPDATE_DISABLED)


func _no_shadows() -> void:
	for l in _lights():
		_hide(l, "shadow_enabled", false)


func text() -> String:
	var out := PackedStringArray(["Speed test, %s, screen %s, %d Hz, V-Sync %d, 3D %d%%" % [_place, DisplayServer.window_get_size(), roundi(DisplayServer.screen_get_refresh_rate()),
		DisplayServer.window_get_vsync_mode(), roundi(Quality.shared().scale * 100.0)]])
	for p: String in PARTS:
		if not _sums.has(p):
			out.append("%s: not measured" % p)
			continue
		var s: FrameClock.Sum = _sums[p]
		out.append("%s: %.1f ms (%.1f FPS): %s, %d draws; %s" % [p, s.of("frame"), 1000.0 / maxf(s.of("frame"), 0.01), s.text(), roundi(s.of("draws")),
			s.spread(DisplayServer.screen_get_refresh_rate() if DisplayServer.screen_get_refresh_rate() > 0.0 else 60.0)])
	return "\n".join(out)
