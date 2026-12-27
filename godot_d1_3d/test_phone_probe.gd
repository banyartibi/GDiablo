extends SceneTree

# Plan item 88, stage 1, task 6: the numbers of the phone test and the switch for the 3D picture's resolution. Engine-free.

const PhoneProbe = preload("res://scripts/perf/phone_probe.gd")
const DungeonLayer = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const TownLayer = preload("res://scripts/remake/town/remake_town_layer.gd")

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var ms := PackedFloat64Array()
	for i in 90:
		ms.append(10.0)
	for i in 8:
		ms.append(20.0)
	ms.append(40.0)
	ms.append(100.0)
	var s := PhoneProbe.summary(ms)
	_check(is_equal_approx(s["avg_ms"], 12.0), "the average is 12.0 ms (%s)" % s["avg_ms"])
	_check(is_equal_approx(s["p99_ms"], 100.0), "the 99th of 100 frames is the slowest one (%s)" % s["p99_ms"])
	_check(is_equal_approx(s["over16_pct"], 10.0), "10 %% are over 16.7 ms (%s)" % s["over16_pct"])
	_check(is_equal_approx(s["over33_pct"], 2.0), "2 %% are over 33.3 ms (%s)" % s["over33_pct"])
	_check(int(s["frames"]) == 100, "100 frames counted")
	_check(int(PhoneProbe.summary(PackedFloat64Array())["frames"]) == 0, "no frames, no division by zero")

	var dungeon = DungeonLayer.new()
	dungeon.viewport = SubViewport.new()
	dungeon.depth_viewport = SubViewport.new()
	dungeon.set_render_scale(0.5)
	_check(is_equal_approx(dungeon.viewport.scaling_3d_scale, 0.5), "a dungeon's picture is drawn at half size")
	_check(is_equal_approx(dungeon.depth_viewport.scaling_3d_scale, 1.0), "its packed depth is not: blended bytes would be wrong depths")
	dungeon.set_render_scale(3.0)
	_check(is_equal_approx(dungeon.viewport.scaling_3d_scale, 1.0), "never above full size")
	var town = TownLayer.new()
	town.viewport = SubViewport.new()
	town.set_render_scale(0.65)
	_check(absf(town.viewport.scaling_3d_scale - 0.65) < 0.001, "the Town's picture too")
	for v in [dungeon.viewport, dungeon.depth_viewport, town.viewport, dungeon, town]:
		v.free()
	print("RESULT: %s" % ("ok" if _fails == 0 else "%d failed" % _fails))
	quit(0 if _fails == 0 else 1)
