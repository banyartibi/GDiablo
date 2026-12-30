extends SceneTree

# Plan item 116: the sounds of this project (tools/make_sounds.py) are there and play like the engine's. No engine needed.

const Audio = preload("res://scripts/audio_manager.gd")

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	_fails += 0 if ok else 1


func _stats(audio) -> Dictionary:
	var now: Dictionary = audio.sfx_stats.duplicate()
	audio.sfx_stats = {"received": 0, "played": 0, "no_stream": 0, "stolen": 0, "held": 0}
	return now


## Plan item 169 (owner, 2026-12-30): "I suppose it plays the same sound five times at once; the ring of fire of a chest nearly tore my speaker".
func _one_over_itself(audio) -> void:
	const FIRE := "sounds/level_up.wav"
	const OTHER := "sounds/item_broke.wav"
	var flames := func(path: String, count: int, overlap := true) -> Array:
		var all := []
		for n in count:
			all.append({"type": 3, "path": path, "has_pos": true, "tile_x": 40 + count - n, "tile_y": 40, "volume": 0, "overlap": overlap})
		return all
	var sounding := func(path: String) -> Array:
		var stream: AudioStream = audio.get_or_load_stream(path, false)
		return audio.sfx_pan_pool.filter(func(p): return p.playing and p.stream == stream).map(func(p): return p.volume_db)
	var hush := func() -> void:
		for p in audio.sfx_pan_pool + audio.sfx_2d_pool:
			p.stop()
		OS.delay_msec(audio.SAME_GAP_MS + 10)
	hush.call()
	_stats(audio)
	audio.process_audio_events(flames.call(FIRE, 20), Vector2i(40, 40))
	var now := _stats(audio)
	_check(now["received"] == 20 and now["played"] == 1 and now["held"] == 19, "a ring of twenty flames is one sound: %s" % now)
	var alone: Array = sounding.call(FIRE)
	hush.call()
	audio.process_audio_events(flames.call(FIRE, 1), Vector2i(40, 40))
	_check(alone.size() == 1 and is_equal_approx(alone[0], sounding.call(FIRE)[0]), "that of the nearest flame: %s" % [alone])
	audio.process_audio_events(flames.call(OTHER, 1), Vector2i(40, 40))
	_check(sounding.call(OTHER).size() == 1, "another sound is not kept waiting")
	_stats(audio)
	for n in 6:   # a breath of fire: a new flame every tenth of a second
		OS.delay_msec(audio.SAME_GAP_MS + 10)
		audio.process_audio_events(flames.call(FIRE, 1), Vector2i(40, 40))
	var loud: Array = sounding.call(FIRE)
	var sum := 0.0
	for db: float in loud:
		sum += db_to_linear(db - alone[0])
	_check(loud.size() <= audio.SAME_AT_ONCE and loud.size() >= 2 and sum < 2.0, "over itself %d times at most, each softer: %.2f times as loud in all" % [loud.size(), sum])
	hush.call()
	_stats(audio)
	for n in 3:
		audio.process_audio_events(flames.call(FIRE, 1, false), Vector2i(40, 40))
		OS.delay_msec(audio.SAME_GAP_MS + 10)
	now = _stats(audio)
	_check(now["played"] == 1 and now["held"] == 2, "a monster's cry does not begin again while it sounds: %s" % now)
	var ceilings := 0
	for i in AudioServer.get_bus_effect_count(0):
		ceilings += int(AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter)
	_check(ceilings == 1, "and Master has one ceiling")
	await process_frame


func _initialize() -> void:
	var audio = Audio.new()
	root.add_child(audio)
	audio.init(null)
	await process_frame
	for path in ["sounds/level_up.wav", "sounds/item_broke.wav"]:
		var stream: AudioStreamWAV = audio.get_or_load_stream(path, false)
		_check(stream != null and stream.get_length() > 0.4 and stream.get_length() < 4.0, "%s is a sound" % path)
		_check(audio.has_own(path), "%s goes into the packages" % path)
		audio.process_audio_events([{"type": 3, "path": path, "has_pos": false, "volume": 0}], Vector2i.ZERO)
	_check(audio.sfx_stats["played"] == 2 and audio.sfx_stats["no_stream"] == 0, "and is played: %s" % audio.sfx_stats)
	await _one_over_itself(audio)
	audio.queue_free()
	await process_frame
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
