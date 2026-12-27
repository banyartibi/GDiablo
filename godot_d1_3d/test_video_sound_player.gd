extends SceneTree

# SDL-free core, plan item 87, Task 13: the sound of a cutscene, from the engine's ring to an AudioStreamGenerator.
# Engine-free: a mock bridge. The ring itself (mono to stereo, drops) is covered by tools/host_tests/test_pcm_ring.cpp.

const Player = preload("res://scripts/video_sound_player.gd")

var _fails := 0


class MockBridge extends RefCounted:
	var state := {"active": false, "id": 0, "sample_rate": 0, "channels": 0, "volume_linear": 1.0, "dropped": 0}
	var ready_frames := 0
	var popped := 0

	func get_video_audio_state() -> Dictionary:
		return state

	func pop_video_pcm(max_frames: int) -> PackedVector2Array:
		var n := mini(max_frames, ready_frames)
		ready_frames -= n
		popped += n
		var out := PackedVector2Array()
		out.resize(n)
		out.fill(Vector2(0.1, 0.1))
		return out


class OldBridge extends RefCounted:
	pass


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _begin(bridge: MockBridge, id: int, rate: int, frames: int) -> void:
	bridge.state = {"active": true, "id": id, "sample_rate": rate, "channels": 1, "volume_linear": 0.5, "dropped": 0}
	bridge.ready_frames = frames


func _initialize() -> void:
	var bridge := MockBridge.new()
	var sound = Player.new()
	sound.setup(bridge)
	root.add_child(sound)
	await process_frame
	await process_frame
	var out: AudioStreamPlayer = sound.output
	_check(not out.playing and bridge.popped == 0, "silent while no video plays")

	_begin(bridge, 1, 22050, 4000)
	await process_frame
	await process_frame
	_check(out.playing and out.stream is AudioStreamGenerator and is_equal_approx(out.stream.mix_rate, 22050.0), "plays at the track's rate")
	_check(bridge.popped == 4000, "takes what the engine has decoded (%d frames)" % bridge.popped)
	_check(is_equal_approx(db_to_linear(out.volume_db), 0.5), "at the engine's sound volume")
	_check(out.bus == &"Master", "on Master: the SFX bus would apply the volume a second time")

	bridge.ready_frames = 100000
	await process_frame
	await process_frame
	_check(bridge.popped < 40000 and bridge.ready_frames > 0, "never takes more than its buffer holds (%d frames)" % bridge.popped)

	var first: AudioStream = out.stream
	_begin(bridge, 2, 11025, 500)
	await process_frame
	await process_frame
	_check(out.playing and out.stream != first and is_equal_approx(out.stream.mix_rate, 11025.0), "the next video starts with an empty buffer at its own rate")

	bridge.state = {"active": false, "id": 2, "sample_rate": 0, "channels": 0, "volume_linear": 0.5, "dropped": 0}
	await process_frame
	await process_frame
	_check(not out.playing and out.stream == null, "stops and clears when the video ends")

	sound.setup(OldBridge.new())
	await process_frame
	_check(not out.playing, "a bridge without video sound is ignored")

	var src := FileAccess.get_file_as_string("res://scripts/bridge_receiver.gd")
	_check(src.contains("video_sound_player.gd") and src.contains(".setup(diablo_bridge)"), "bridge_receiver creates it")

	print("video sound player: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
