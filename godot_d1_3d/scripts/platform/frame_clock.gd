extends RefCounted

## Where a frame's time goes (plan item 88, stage 5): the scripts, the renderer's own work, and the wait for the graphics
## chip and the screen. Godot's TIME_PROCESS holds all three, so it cannot tell a slow processor from a slow graphics
## chip; and some phones do not tell the chip's time at all (Doogee V20: 0 ms). There the wait is what is left to go by.

## A phone's frame rate (item 88, stage 5). Android's frame pacing (Swappy) shows each frame for whole pictures of the
## screen: two of a 120 Hz screen are 60 frames a second. In Godot's default mode it chooses their number itself: once a
## tenth of the frames in two seconds are late it goes to three, 40 a second, and comes back only after two seconds without
## a single late one, in a fight never (the owner's phone: 41, with 10 ms of the processor's work and 13 of the chip's, side
## by side). So project.godot has mode 0, a late frame is one late frame, and the number is told from here.
## 61 and not 60, because the pacing rounds up: a screen of 120.1 Hz would show 60 frames a second for three pictures each. The
## player's own limit (plan item 159) gets the same one more. What does not go into the screen's rate comes out as the next lower
## one that does: 45 is 40 on a screen of 120 Hz.
const PHONE_FPS := 61

static var phone := OS.has_feature("mobile")
static var unlimited := false    # while something is measured
static var limit := 0            # the player's, frames a second (Options, below V-Sync); 0: none
static var _set := 0             # the last one given to a PC, where tools may set another
static var _shared: RefCounted = null

var frame_ms := 0.0          # the last whole frame. Godot's own delta is smoothed
var script_ms := 0.0         # of the last frame: everything before drawing begins
var draw_ms := 0.0           # drawing, the wait in it
var _views: Array[Viewport] = []
var _began := 0
var _drawing := 0


static func shared() -> RefCounted:
	if _shared == null:
		_shared = new()
	return _shared


func _init() -> void:
	(Engine.get_main_loop() as SceneTree).process_frame.connect(func():
		var now := Time.get_ticks_usec()
		frame_ms = (now - _began) / 1000.0 if _began > 0 else 0.0
		_began = now)
	RenderingServer.frame_pre_draw.connect(func():
		_drawing = Time.get_ticks_usec()
		script_ms = (_drawing - _began) / 1000.0)
	RenderingServer.frame_post_draw.connect(func(): draw_ms = (Time.get_ticks_usec() - _drawing) / 1000.0)


## Now and then, not only once: a new surface, after the app was away, may start with the screen's own rate.
static func pace() -> void:
	if phone:
		Engine.max_fps = 0 if unlimited else limit + 1 if limit > 0 else PHONE_FPS
		return
	var wanted := 0 if unlimited else limit
	if wanted != _set:
		_set = wanted
		Engine.max_fps = wanted


## The pictures whose times are asked for.
func watch(views: Array[Viewport]) -> void:
	_views = views
	for v in views:
		if not v.has_meta(&"measured"):
			v.set_meta(&"measured", true)
			RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)


## The renderer's own work for the frame.
func render_ms() -> float:
	var ms := RenderingServer.get_frame_setup_time_cpu()
	for v in _views:
		if is_instance_valid(v):
			ms += RenderingServer.viewport_get_measured_render_time_cpu(v.get_viewport_rid())
	return ms


## The graphics chip's time, 0 where the phone does not tell it.
func gpu_ms() -> float:
	var ms := 0.0
	for v in _views:
		if is_instance_valid(v):
			ms += RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid())
	return ms


func wait_ms() -> float:
	return maxf(draw_ms - render_ms(), 0.0)


## The middle of many frames.
class Sum extends RefCounted:
	var frames := 0
	var longest := 0.0
	var chip_waited := 0.0       # for a phone that does not tell the chip's time: what speed_test.gd found
	var _of := {}
	var _each: Array[Vector2] = []   # (frame, script) of every frame

	func add(delta: float, clock: RefCounted) -> void:
		frames += 1
		longest = maxf(longest, delta * 1000.0)
		_each.append(Vector2(clock.frame_ms, clock.script_ms))
		for part: Array in [["frame", delta * 1000.0], ["script", clock.script_ms], ["draw", clock.render_ms()], ["wait", clock.wait_ms()], ["chip", clock.gpu_ms()],
				["draws", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]]:
			_of[part[0]] = float(_of.get(part[0], 0.0)) + part[1]

	func of(part: String) -> float:
		return float(_of.get(part, 0.0)) / maxi(frames, 1)

	func chip_text() -> String:
		if of("chip") > 0.0:
			return "%d ms" % roundi(of("chip"))
		return "~%.1f ms" % chip_waited if chip_waited > 0.0 else "?"

	func text() -> String:
		return "script %d, draw %d, wait %d ms, chip %s" % [roundi(of("script")), roundi(of("draw")), roundi(of("wait")), chip_text()]

	## A screen shows every frame for whole pictures of its own. How many frames had one, two, three or more of them; and,
	## for those longer than most, whether it was the scripts.
	func spread(hz: float) -> String:
		if _each.is_empty():
			return ""
		var count: Array[int] = [0, 0, 0, 0]
		for f in _each:
			count[_shown(f.x, hz)] += 1
		var most := count.find(count.max())
		var script := [0.0, 0.0]     # of the others, of the late ones
		var of_them := [0, 0]
		for f in _each:
			var late := int(_shown(f.x, hz) > most)
			script[late] += f.y
			of_them[late] += 1
		var out := "1/2/3/more screens %s %%" % "/".join(count.map(func(n): return str(roundi(100.0 * n / _each.size()))))
		if of_them[1] > 0:
			out += ", late ones' script %d, others' %d" % [roundi(script[1] / of_them[1]), roundi(script[0] / of_them[0])]
		return out

	func _shown(ms: float, hz: float) -> int:
		return clampi(roundi(ms * hz / 1000.0), 1, 4) - 1
