extends SceneTree

# Engine-driven (run_tests.sh --all). SDL-free core, plan item 87, Task 13: the engine plays its start-up videos and
# their sound reaches Godot. The logo runs to its end, the intro is skipped after a few seconds.
#   - sound arrives in real time at the track's rate and is not silence,
#   - nothing is dropped,
#   - the state ends with the video, and the next video gets its own id,
#   - is_video_playing() says when to show the picture, and the picture is not black.
# Runs on an empty save folder and a temp copy of diablo.ini.
# needs-local: godot_d1_3d/bin

const VideoSoundPlayer = preload("res://scripts/video_sound_player.gd")
static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const KEY_ESC := 4194305

var _fails := 0


# Passes the player's calls on to the engine and remembers what went through.
class Tap extends RefCounted:
	var bridge: Object
	var frames := 0
	var peak := 0.0
	var dropped := 0

	func get_video_audio_state() -> Dictionary:
		var state: Dictionary = bridge.get_video_audio_state()
		dropped = maxi(dropped, int(state["dropped"]))
		return state

	func pop_video_pcm(max_frames: int) -> PackedVector2Array:
		var pcm: PackedVector2Array = bridge.pop_video_pcm(max_frames)
		frames += pcm.size()
		for v in pcm:
			peak = maxf(peak, maxf(absf(v.x), absf(v.y)))
		return pcm


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _initialize() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_video_sound_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	var ini := FileAccess.get_file_as_string(MPQ_DIR.path_join("diablo.ini"))
	var changed := RegEx.create_from_string("(?m)^(Hellfire Intro|Diablo Intro|Splash)=.*$").sub(ini, "$1=2", true)
	var out := FileAccess.open(tmp.path_join("diablo.ini"), FileAccess.WRITE)
	out.store_string(changed)
	out.close()
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.unset_environment("D1DE_SKIP_INTRO")

	var bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	var tap := Tap.new()
	tap.bridge = bridge
	var sound = VideoSoundPlayer.new()
	sound.setup(tap)
	root.add_child(sound)
	bridge.init_engine(MPQ_DIR)

	_check(await _wait_until(func(): return bridge.get_video_audio_state()["active"], 20000), "the first video has sound")
	_check(bridge.has_method("is_video_playing") and bridge.is_video_playing(), "is_video_playing() is true")
	var first: Dictionary = bridge.get_video_audio_state()
	var start := Time.get_ticks_msec()
	print("video %d: %d Hz, %d channel(s)" % [first["id"], first["sample_rate"], first["channels"]])
	_check(await _wait_until(func(): return int(bridge.get_video_audio_state()["id"]) > int(first["id"]), 30000), "the second video has its own id")
	var seconds := (Time.get_ticks_msec() - start) / 1000.0
	print("first video: %.1f s, %d frames of sound, peak %.2f" % [seconds, tap.frames, tap.peak])
	_check(tap.peak > 0.01, "its sound is not silence")

	tap.frames = 0
	tap.peak = 0.0
	await create_timer(6.0).timeout
	var state: Dictionary = bridge.get_video_audio_state()
	var played: float = tap.frames / float(maxi(1, int(state["sample_rate"])))
	print("second video: %.1f s of sound in 6 s, peak %.2f" % [played, tap.peak])
	_check(state["active"] and sound.output.playing, "the second video plays with sound")
	_check(played > 5.0 and played < 9.0, "in real time")
	_check(tap.dropped == 0, "nothing dropped (%d)" % tap.dropped)

	var bytes: PackedByteArray = bridge.get_frame_bytes()
	var lit := 0
	for i in range(0, bytes.size() - 4, 4 * 37):
		if bytes[i] > 16 or bytes[i + 1] > 16 or bytes[i + 2] > 16:
			lit += 1
	_check(lit > 500, "its picture is exported (%d lit samples)" % lit)

	bridge.send_key_event(KEY_ESC, true)
	bridge.send_key_event(KEY_ESC, false)
	_check(await _wait_until(func(): return not bridge.get_video_audio_state()["active"], 3000), "skipping the video ends its sound")
	await process_frame
	await process_frame
	_check(not sound.output.playing, "and the player stops")
	_check(await _wait_until(func(): return bridge.has_method("is_video_playing") and not bridge.is_video_playing(), 3000), "is_video_playing() is false again")

	bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("video sound engine: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
