extends Node
class_name VideoSoundPlayer

## Plays the sound of the engine's cutscenes (SDL-free core, plan item 87). The engine decodes it into a ring while
## the video runs; each frame this moves what is there into an AudioStreamGenerator.
## The player is on Master, not SFX: the volume from the bridge already is the engine's sound volume, and the SFX
## bus would apply it a second time, with its reverb.

const BUFFER_S := 0.5

var output := AudioStreamPlayer.new()

var _bridge: Object = null
var _playback: AudioStreamGeneratorPlayback = null
var _video_id := -1


func _init() -> void:
	output.name = "VideoSound"
	output.bus = &"Master"
	add_child(output)


func setup(bridge: Object) -> void:
	_stop()
	_bridge = bridge if bridge != null and bridge.has_method("get_video_audio_state") else null


func _process(_delta: float) -> void:
	if _bridge == null:
		return
	var state: Dictionary = _bridge.get_video_audio_state()
	if not state["active"]:
		_stop()
		return
	if _playback == null or int(state["id"]) != _video_id:
		_start(state)
	output.volume_db = linear_to_db(maxf(float(state["volume_linear"]), 0.0001))
	var pcm: PackedVector2Array = _bridge.pop_video_pcm(_playback.get_frames_available())
	if not pcm.is_empty():
		_playback.push_buffer(pcm)


func _start(state: Dictionary) -> void:
	_stop()
	_video_id = int(state["id"])
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = float(state["sample_rate"])
	generator.buffer_length = BUFFER_S
	output.stream = generator
	output.play()
	_playback = output.get_stream_playback()


func _stop() -> void:
	if _playback == null:
		return
	output.stop()
	output.stream = null
	_playback = null
