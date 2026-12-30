extends SceneTree
# Plan item 88: on a phone the 3D picture's resolution follows the time the graphics chip needs, in steps, so a weaker or
# a warm phone keeps its 60 frames. Pure arithmetic: a made-up chip whose time grows with the number of pixels.

const Quality := preload("res://scripts/platform/render_quality.gd")
const FrameClock := preload("res://scripts/platform/frame_clock.gd")
const FrameEnd := preload("res://scripts/platform/frame_end.gd")

var _fails := 0

func _ok(cond: bool, what: String) -> void:
	print(("  PASS: " if cond else "  FAIL: ") + what)
	if not cond:
		_fails += 1

# [scale after `seconds`, number of changes]; the chip needs `fixed` ms and `full` ms more for the 3D picture at scale 1.0
func _play(q, fixed: float, full: float, seconds: float) -> Array:
	var changes := 0
	for i in int(seconds * 60.0):
		var before: float = q.scale
		q.note(1.0 / 60.0, fixed + full * before * before)
		changes += 1 if q.scale != before else 0
	return [q.scale, changes]

# The same for a phone without that clock: only the frame's length and the processor's part of it are known.
func _blind(q, frame_ms: float, own_ms: float, seconds: float) -> Array:
	var changes := 0
	for i in int(seconds * 1000.0 / frame_ms):
		var before: float = q.scale
		q.note(frame_ms / 1000.0, 0.0, own_ms)
		changes += 1 if q.scale != before else 0
	return [q.scale, changes]

# The owner's phone, 41 frames a second in a fight: 10 ms of the processor's and 13 of the chip's, side by side, are 60. But
# Android's frame pacing, left to choose, shows each frame for three pictures of a 120 Hz screen after a few late ones.
class Asks extends Node:
	var order: Array
	func _process(_delta: float) -> void: order.append("asks")


class Engine_ extends RefCounted:
	var order := []
	func frame_read() -> void: order.append("read")


# The engine makes its steps after this, so nothing may ask for the game after it.
func _frame_end() -> void:
	var engine := Engine_.new()
	var end := FrameEnd.new()
	end.bridge = engine
	root.add_child(end)
	for i in 3:
		var n := Asks.new()
		n.order = engine.order
		root.add_child(n)
	await process_frame
	engine.order.clear()
	await process_frame
	await process_frame
	_ok(engine.order.slice(0, 4) == ["asks", "asks", "asks", "read"], "the engine is told once every node has asked: %s" % [engine.order])
	var gone := Node.new()
	end.bridge = gone
	gone.free()
	end._process(0.016)      # an engine that is gone is not told anything: a script error here fails the suite
	end.bridge = null
	end._process(0.016)


func _pace() -> void:
	_ok(int(ProjectSettings.get_setting("display/window/frame_pacing/android/swappy_mode")) == 0, "Android's frame pacing does not choose the frame rate itself")
	var before := Engine.max_fps
	FrameClock.phone = false
	FrameClock.pace()
	_ok(Engine.max_fps == before, "the PC's frame rate is left alone")
	for limit: int in [30, 60, 75, 90, 120, 144, 180, 240, 360]:
		FrameClock.limit = limit
		FrameClock.pace()
		_ok(Engine.max_fps == limit, "PC: the player's limit of %d" % limit)
	Engine.max_fps = 7
	FrameClock.pace()
	_ok(Engine.max_fps == 7, "between two changes a tool's own limit stays")
	FrameClock.unlimited = true
	FrameClock.pace()
	_ok(Engine.max_fps == 0, "PC: none while something is measured")
	FrameClock.unlimited = false
	FrameClock.limit = 0
	FrameClock.pace()
	_ok(Engine.max_fps == 0, "PC: unlimited")
	FrameClock.phone = true
	for both: Array in [[20, 20, 60.0], [24, 24, 120.0], [30, 30, 60.0], [30, 30, 120.0], [60, 60, 60.0], [60, 60, 120.0], [45, 45, 90.0], [45, 40, 120.0]]:
		FrameClock.limit = both[0]
		FrameClock.pace()
		var pictures := ceili(both[2] * 1.001 / Engine.max_fps)
		_ok(roundi(both[2] / pictures) == both[1], "a phone of %d Hz with a limit of %d shows %d" % [both[2], both[0], both[1]])
	FrameClock.limit = 0
	FrameClock.pace()
	var ns := 1000000000 / maxi(Engine.max_fps, 1)
	# whole pictures of the screen, rounded up, as the pacing does it; screens are not exact
	for hz: float in [59.9, 60.0, 60.1, 119.9, 120.0, 120.1]:
		_ok(ceili(ns / (1e9 / hz)) == (1 if hz < 100.0 else 2), "a screen of %.1f Hz: 60 frames a second" % hz)
	FrameClock.unlimited = true
	FrameClock.pace()
	_ok(Engine.max_fps == 0, "a measurement has no limit")
	FrameClock.unlimited = false
	FrameClock.phone = false
	Engine.max_fps = before
	var sum := FrameClock.Sum.new()
	for ms: float in [16.0, 33.0, 17.0]:
		sum.add(ms / 1000.0, FrameClock.shared())
	_ok(is_equal_approx(sum.longest, 33.0), "the frame-rate line knows the longest frame")

func _init() -> void:
	await process_frame
	await _frame_end()
	_pace()
	_ok(Quality.picture_scale(false) == 1.0 and Quality.new(false).scale == 1.0, "the PC draws every pixel")
	var pc = Quality.new(false)
	_play(pc, 5.0, 100.0, 30.0)
	_ok(pc.scale == 1.0, "and never changes that")
	var q = Quality.new(true)
	_ok(q.scale == 0.7, "a phone starts at 0.7")
	_ok(_play(q, 3.0, 18.0, 60.0) == [0.7, 0], "12 ms a frame: it stays")
	_ok(_play(q, 3.0, 26.0, 60.0) == [0.6, 1], "15.7 ms: one step down is enough and it stays there (got %s)" % str([q.scale]))
	var fight = Quality.new(true)
	_ok(_play(fight, 3.0, 36.0, 1.1) == [0.6, 1], "20.6 ms, a crowd: a step down after one second, not two (got %s)" % str(fight.scale))
	_ok(absf(fight.last_ms - 20.64) < 0.1, "it tells what a frame took (%.1f ms)" % fight.last_ms)
	var slow = Quality.new(true)
	_ok(_play(slow, 3.0, 90.0, 20.0)[0] == Quality.STEPS[0], "a weak phone goes to the lowest step")
	var fast = Quality.new(true)
	var up := _play(fast, 1.0, 4.0, 60.0)
	_ok(up == [1.0, 2], "a strong one goes up to every pixel (got %s)" % str(up))
	var edge = Quality.new(true)
	var many := _play(edge, 2.0, 24.5, 300.0)
	_ok(many[1] <= 3, "no swinging to and fro at the edge (%d changes in five minutes)" % many[1])
	var hitch = Quality.new(true)
	for i in 600:
		hitch.note(1.0 / 60.0, 200.0 if i % 120 == 0 else 11.0)
	_ok(hitch.scale == 0.7, "a single long frame now and then changes nothing")
	var idle = Quality.new(true)
	_play(idle, 0.0, 0.0, 60.0)
	_ok(idle.scale == 0.7, "a phone that does not tell its time stays where it is")
	# Plan item 88, stage 5: a phone that does not tell its graphics chip's time (Doogee V20: 0 ms, 10 frames a second)
	var blind = Quality.new(true)
	_ok(_blind(blind, 100.0, 20.0, 5.0) == [0.5, 2], "100 ms a frame, 20 of them the processor's: down to the lowest step at once (got %s)" % blind.scale)
	var short = Quality.new(true)
	_ok(_blind(short, 25.0, 6.0, 1.1) == [0.7, 0] and _blind(short, 25.0, 6.0, 1.1) == [0.6, 1], "40 frames a second: a step after two seconds (got %s)" % short.scale)
	var busy = Quality.new(true)
	_ok(_blind(busy, 100.0, 85.0, 30.0) == [0.7, 0], "the processor is the slow one: fewer pixels would not help")
	var well = Quality.new(true)
	_ok(_blind(well, 16.7, 6.0, 60.0) == [0.7, 0], "60 frames: it stays, how much room there is cannot be known")
	_blind(well, 40.0, 6.0, 1.5)
	_ok(well.scale == 0.6, "a crowd takes it down")
	_ok(_blind(well, 16.7, 6.0, Quality.SETTLE_S + 10.0) == [0.7, 1], "two good minutes bring it back up")
	_blind(well, 40.0, 6.0, 1.5)
	_ok(_blind(well, 16.7, 6.0, Quality.SETTLE_S + 10.0) == [0.6, 0], "the second time it waits longer")
	var kept = Quality.new(true)
	kept.hold(0.35)
	_ok(_blind(kept, 100.0, 20.0, 5.0)[0] == 0.35, "a measurement chooses for itself")
	kept.release()
	_ok(kept.scale == 0.7 and _blind(kept, 100.0, 20.0, 5.0)[0] == 0.5, "and gives it back afterwards")
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
