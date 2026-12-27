extends SceneTree

# Plan item 116: the sounds of this project (tools/make_sounds.py) are there and play like the engine's. No engine needed.

const Audio = preload("res://scripts/audio_manager.gd")

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	_fails += 0 if ok else 1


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
	audio.queue_free()
	await process_frame
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
