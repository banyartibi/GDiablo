extends Node
class_name D1AudioManager

# References
var diablo_bridge: Node = null

# Audio stream RAM cache: path -> AudioStreamWAV
var stream_cache: Dictionary = {}

# Music System (Dual-Player Crossfade)
var music_player_a: AudioStreamPlayer = null
var music_player_b: AudioStreamPlayer = null
var active_music_player: AudioStreamPlayer = null
var current_music_path: String = ""
var music_tween: Tween = null
var music_volume_db: float = 0.0

# SFX Pools
var sfx_2d_pool: Array[AudioStreamPlayer] = []
# Plan item 56: positional SFX. This pool pans and attenuates like the engine itself
# (CalculateSoundPosition: pan (dx - dy) * 256 of +-6400, -64 per tile of ApproxDistance, hundredths of a dB), each
# player on its own bus with an AudioEffectPanner, so it needs no listener.
# Options > Music / Sound (owner, 2026-12-15: the Sound slider changed nothing). The sliders set the engine's
# volumes (hundredths of a dB, VOLUME_MIN -1600 .. VOLUME_MAX 0); nothing carried them to Godot, only the minimum
# muted. The manager polls them and sets the Music and SFX bus gains: slider % -> linear_to_db(%), 0 % silent.
# Nothing else is added to either, as in the original: until 2026-12-25 the music was 22 dB under the effects, and a phone's
# speaker lost it.
const VOLUME_MIN := -1600
const VOLUME_POLL_S := 0.2
var _volume_clock := 0.0
var _last_music_vol := 99999
var _last_sound_vol := 99999

var sfx_pan_pool: Array[AudioStreamPlayer] = []
var sfx_pan_effects: Array[AudioEffectPanner] = []
var pool_size_pan: int = 16
var pool_size_2d: int = 16
var sfx_volume_db: float = 0.0

# Speech / Dialogue Player
var speech_player: AudioStreamPlayer = null

# Plan item 56 (spell sounds missing): what became of each SFX event. received = SFX_PLAY events; played = started on a
# player; no_stream = the file did not load; stolen = every player of the pool was busy and a playing one was cut;
# by_path = received per sound file. Cheap counters, read by the sound probe (CAPTURE_MODE=sound).
# held = the same sound was just begun, or enough of it is heard already.
var sfx_stats := {"received": 0, "played": 0, "no_stream": 0, "stolen": 0, "held": 0}
var sfx_by_path := {}

# One sound over itself (plan item 169; owner, 2026-12-30: "the Slayer's fire breath kills my speaker"). A ring of fire is some twenty flames
# and each asks for the same sound in the same moment: twenty times one wave is twenty times as loud. The engine of 1996 began no sound anew
# within 80 ms, and those not marked "overlap" not at all while they played. On top of that a sound is heard SAME_AT_ONCE times at most, each
# further one softer, and Master has a ceiling, so that many different sounds together do not break up either.
const SAME_GAP_MS := 80
const SAME_AT_ONCE := 3
const SAME_STEP_DB := 6.0
const CEILING_DB := -1.0
var _begun := {}      # path -> when it last began, in ms

func init(p_bridge: Node) -> void:
	diablo_bridge = p_bridge
	
	setup_audio_buses()
	setup_music_players()
	setup_speech_player()
	setup_sfx_pools()
	print("[Godot-D1 Audio] Native Godot Audio Engine initialized with panned SFX and crossfade music!")

## Engine volume (hundredths of a dB, -1600..0) -> the bus gain: the slider's percent as a linear
## gain, so 50 % is about -6 dB and 0 % is silent.
static func engine_volume_to_db(vol: int) -> float:
	var pct := clampf(float(vol - VOLUME_MIN) / 16.0, 0.0, 100.0)
	if pct <= 0.0:
		return -80.0
	return linear_to_db(pct / 100.0)

func apply_engine_volumes(music_vol: int, sound_vol: int) -> void:
	_last_music_vol = music_vol
	_last_sound_vol = sound_vol
	var m_idx := AudioServer.get_bus_index("Music")
	if m_idx != -1:
		AudioServer.set_bus_volume_db(m_idx, engine_volume_to_db(music_vol))
		AudioServer.set_bus_mute(m_idx, music_vol <= VOLUME_MIN)
	var s_idx := AudioServer.get_bus_index("SFX")
	if s_idx != -1:
		AudioServer.set_bus_volume_db(s_idx, engine_volume_to_db(sound_vol))
		AudioServer.set_bus_mute(s_idx, sound_vol <= VOLUME_MIN)

func _process(delta: float) -> void:
	_volume_clock += delta
	if _volume_clock < VOLUME_POLL_S:
		return
	_volume_clock = 0.0
	if diablo_bridge == null or not diablo_bridge.has_method("get_sound_volume"):
		return
	var mv := int(diablo_bridge.get_music_volume())
	var sv := int(diablo_bridge.get_sound_volume())
	if mv != _last_music_vol or sv != _last_sound_vol:
		apply_engine_volumes(mv, sv)

func setup_audio_buses() -> void:
	var capped := false
	for i in AudioServer.get_bus_effect_count(0):
		capped = capped or AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter
	if not capped:
		var ceiling := AudioEffectHardLimiter.new()
		ceiling.ceiling_db = CEILING_DB
		AudioServer.add_bus_effect(0, ceiling)

	# Ensure "Music" bus exists (Atmospheric dungeon ambient background)
	var m_idx = AudioServer.get_bus_index("Music")
	if m_idx == -1:
		m_idx = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(m_idx, "Music")
		AudioServer.set_bus_send(m_idx, "Master")
		
	# Ensure "SFX" bus exists with subtle environmental dungeon reverb and punchy presence
	var s_idx = AudioServer.get_bus_index("SFX")
	if s_idx == -1:
		s_idx = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(s_idx, "SFX")
		AudioServer.set_bus_send(s_idx, "Master")
		
		var reverb = AudioEffectReverb.new()
		reverb.room_size = 0.18
		reverb.damping = 0.5
		reverb.wet = 0.03
		reverb.dry = 1.0
		AudioServer.add_bus_effect(s_idx, reverb)

func setup_music_players() -> void:
	music_player_a = AudioStreamPlayer.new()
	music_player_a.name = "D1_MusicPlayerA"
	music_player_a.bus = "Music"
	add_child(music_player_a)
	
	music_player_b = AudioStreamPlayer.new()
	music_player_b.name = "D1_MusicPlayerB"
	music_player_b.bus = "Music"
	add_child(music_player_b)
	
	active_music_player = music_player_a

func setup_speech_player() -> void:
	speech_player = AudioStreamPlayer.new()
	speech_player.name = "D1_SpeechPlayer"
	speech_player.bus = "SFX"
	add_child(speech_player)

func setup_sfx_pools() -> void:
	# 2D SFX Pool (UI, menus, speech, level-up, inventory)
	for i in range(pool_size_2d):
		var p = AudioStreamPlayer.new()
		p.name = "SFX2D_%02d" % i
		p.bus = "SFX"
		add_child(p)
		sfx_2d_pool.append(p)
		
	# Panned positional pool (plan item 56): one bus per player, each with a panner, sending to SFX
	for i in range(pool_size_pan):
		var bus_name := "SFXPan%02d" % i
		var b_idx := AudioServer.get_bus_index(bus_name)
		if b_idx == -1:
			b_idx = AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(b_idx, bus_name)
			AudioServer.set_bus_send(b_idx, "SFX")
			AudioServer.add_bus_effect(b_idx, AudioEffectPanner.new())
		var pp := AudioStreamPlayer.new()
		pp.name = "SFXPan_%02d" % i
		pp.bus = bus_name
		add_child(pp)
		sfx_pan_pool.append(pp)
		sfx_pan_effects.append(AudioServer.get_bus_effect(b_idx, 0) as AudioEffectPanner)

func process_audio_events(events: Array, player_tile: Vector2i) -> void:
	# of the same sound asked for more than once in a moment the nearest is played
	var nearest := {}
	for ev: Dictionary in events:
		if ev.get("type", 0) == 3 and ev.get("has_pos", false):
			var far := approx_distance(int(ev["tile_x"]) - player_tile.x, int(ev["tile_y"]) - player_tile.y)
			var path: String = ev["path"]
			if not nearest.has(path) or far < nearest[path][0]:
				nearest[path] = [far, ev]
	for ev in events:
		var type = ev.get("type", 0)
		var path = ev.get("path", "")
		if type == 1: # MUSIC_PLAY
			play_music(path)
		elif type == 2: # MUSIC_STOP
			stop_music()
		elif type == 3: # SFX_PLAY
			var has_pos = ev.get("has_pos", false)
			var tile_x = ev.get("tile_x", 0)
			var tile_y = ev.get("tile_y", 0)
			var vol = ev.get("volume", 0)
			if has_pos and not is_same(nearest[path][1], ev):
				sfx_stats["received"] += 1
				sfx_stats["held"] += 1
				var name: String = path.replace("\\", "/").strip_edges()
				sfx_by_path[name] = int(sfx_by_path.get(name, 0)) + 1
				continue
			play_sfx(path, tile_x, tile_y, has_pos, player_tile, vol, ev.get("overlap", true))
		elif type == 4: # STREAM_PLAY (Speech/Dialogue)
			var vol = ev.get("volume", 0)
			play_speech(path, vol)
		elif type == 5: # STREAM_STOP (Stop Speech/Dialogue)
			stop_speech()

func play_music(raw_path: String) -> void:
	var clean_path = raw_path.replace("\\", "/").strip_edges()
	if clean_path.is_empty():
		return
		
	# If already playing this track, ensure volume is up and don't re-trigger crossfade
	if clean_path == current_music_path and active_music_player and active_music_player.playing:
		if not music_tween or not music_tween.is_valid():
			active_music_player.volume_db = music_volume_db
		return
		
	var stream = get_or_load_stream(clean_path, true)
	if not stream:
		print("[Godot-D1 Audio] Warning: could not load music stream (MPQ not ready or missing): ", clean_path)
		return
		
	current_music_path = clean_path
	var incoming_player = music_player_b if active_music_player == music_player_a else music_player_a
	var outgoing_player = active_music_player
	
	incoming_player.stream = stream
	incoming_player.volume_db = -80.0
	if incoming_player.is_inside_tree():
		incoming_player.play()
	
	if music_tween and music_tween.is_valid():
		music_tween.kill()
		
	music_tween = create_tween().set_parallel(true)
	music_tween.tween_property(incoming_player, "volume_db", music_volume_db, 0.8).set_trans(Tween.TRANS_SINE)
	if outgoing_player and outgoing_player.playing:
		music_tween.tween_property(outgoing_player, "volume_db", -80.0, 0.8).set_trans(Tween.TRANS_SINE)
		music_tween.chain().tween_callback(outgoing_player.stop)
		
	active_music_player = incoming_player
	print("[Godot-D1 Audio] Crossfading to Music Track: ", clean_path)

func stop_music() -> void:
	current_music_path = ""
	if music_tween and music_tween.is_valid():
		music_tween.kill()
		music_tween = null
	var is_a_playing = music_player_a and music_player_a.playing
	var is_b_playing = music_player_b and music_player_b.playing
	if not is_a_playing and not is_b_playing:
		return
	music_tween = create_tween().set_parallel(true)
	if is_a_playing:
		music_tween.tween_property(music_player_a, "volume_db", -80.0, 0.6).set_trans(Tween.TRANS_SINE)
		music_tween.chain().tween_callback(music_player_a.stop)
	if is_b_playing:
		music_tween.tween_property(music_player_b, "volume_db", -80.0, 0.6).set_trans(Tween.TRANS_SINE)
		music_tween.chain().tween_callback(music_player_b.stop)

func play_speech(raw_path: String, vol_offset: int = 0) -> void:
	stop_speech()
	var clean_path = raw_path.replace("\\", "/").strip_edges()
	if clean_path.is_empty():
		return
	var stream = get_or_load_stream(clean_path, false)
	if not stream:
		return
	if speech_player:
		speech_player.volume_db = sfx_volume_db + clamp(float(vol_offset) / 100.0, -20.0, 6.0)
		speech_player.stream = stream
		if speech_player.is_inside_tree():
			speech_player.play()

func stop_speech() -> void:
	if speech_player:
		if speech_player.playing:
			speech_player.stop()
		speech_player.stream = null

## How much softer a sound begins that is heard already, in dB; NAN: not at all. db: how loud it would be alone.
func _over_itself(path: String, stream: AudioStream, db: float, overlap: bool) -> float:
	var now := Time.get_ticks_msec()
	if now - int(_begun.get(path, -SAME_GAP_MS)) < SAME_GAP_MS:
		return NAN
	var heard: Array[AudioStreamPlayer] = []
	for p: AudioStreamPlayer in sfx_pan_pool + sfx_2d_pool:
		if p.playing and p.stream == stream:
			heard.append(p)
	if not overlap and not heard.is_empty():
		return NAN
	if heard.size() >= SAME_AT_ONCE:
		heard.sort_custom(func(a: AudioStreamPlayer, b: AudioStreamPlayer) -> bool: return a.volume_db < b.volume_db)
		if heard[0].volume_db > db - 2.0 * SAME_STEP_DB:
			return NAN
		heard.pop_front().stop()       # one far away makes room for one near him
	_begun[path] = now
	return -SAME_STEP_DB * heard.filter(func(p: AudioStreamPlayer) -> bool: return p.volume_db > db - 2.0 * SAME_STEP_DB).size()

func play_sfx(raw_path: String, tile_x: int, tile_y: int, has_pos: bool, player_tile: Vector2i, vol_offset: int = 0, overlap := true) -> void:
	var clean_path = raw_path.replace("\\", "/").strip_edges()
	if clean_path.is_empty():
		return
	sfx_stats["received"] += 1
	sfx_by_path[clean_path] = int(sfx_by_path.get(clean_path, 0)) + 1
		
	var stream = get_or_load_stream(clean_path, false)
	if not stream:
		sfx_stats["no_stream"] += 1
		return

	if has_pos:
		# Panned 2D pool, the engine's own pan and distance falloff (plan item 56)
		var dx := tile_x - player_tile.x
		var dy := tile_y - player_tile.y
		var att := approx_distance(dx, dy) * -64
		if att <= -6400:   # ATTENUATION_MIN: the engine drops it too
			return
		var softer := _over_itself(clean_path, stream, sfx_volume_db + float(att) / 100.0, overlap)
		if is_nan(softer):
			sfx_stats["held"] += 1
			return
		var idx := get_idle_pan_index()
		var pp := sfx_pan_pool[idx]
		sfx_pan_effects[idx].pan = clampf(float((dx - dy) * 256) / 6400.0, -1.0, 1.0)
		pp.volume_db = sfx_volume_db + float(att) / 100.0 + softer
		pp.stream = stream
		if pp.is_inside_tree():
			pp.play()
			sfx_stats["played"] += 1
	else:
		# Play via 2D Non-Positional Pool (UI, menus, speech, or fallback)
		var softer := _over_itself(clean_path, stream, sfx_volume_db + clampf(float(vol_offset) / 220.0, -7.0, 3.0), overlap)
		if is_nan(softer):
			sfx_stats["held"] += 1
			return
		var p2 = get_idle_2d_player()
		if not p2:
			return
		p2.volume_db = sfx_volume_db + clampf(float(vol_offset) / 220.0, -7.0, 3.0) + softer
		p2.stream = stream
		if p2.is_inside_tree():
			p2.play()
			sfx_stats["played"] += 1

## Point::ApproxDistance of the engine (tiles).
static func approx_distance(dx: int, dy: int) -> int:
	var a := absi(dx)
	var b := absi(dy)
	var mn := mini(a, b)
	var mx := maxi(a, b)
	var approx := mx * 1007 + mn * 441
	if mx < mn * 16:
		approx -= mx * 40
	return (approx + 512) / 1024

func get_idle_pan_index() -> int:
	for i in sfx_pan_pool.size():
		if not sfx_pan_pool[i].playing:
			return i
	sfx_stats["stolen"] += 1
	return 0

func get_idle_2d_player() -> AudioStreamPlayer:
	for p in sfx_2d_pool:
		if not p.playing:
			return p
	# Pool full: steal first player
	sfx_stats["stolen"] += 1
	return sfx_2d_pool[0]

func has_own(path: String) -> bool:
	return path.begins_with("sounds/") and ResourceLoader.exists("res://assets/" + path)

func get_or_load_stream(path: String, is_music: bool) -> AudioStreamWAV:
	if stream_cache.has(path):
		return stream_cache[path]
		
	var stream: AudioStreamWAV = null
	
	# 1. Check for HD asset override in local workspace
	var override_paths = [
		"res://assets/" + path
	]
	for op in override_paths:
		if FileAccess.file_exists(op):
			var file = FileAccess.open(op, FileAccess.READ)
			if file:
				var bytes = file.get_buffer(file.get_length())
				stream = AudioStreamWAV.load_from_buffer(bytes)
				if stream:
					print("[Godot-D1 Audio] Loaded HD Audio Override from disk: ", op)
					break
					
	# This project's own sounds (assets/sounds/), which a package holds in Godot's own form.
	if not stream and has_own(path):
		stream = load("res://assets/" + path) as AudioStreamWAV

	# 2. Load directly from MPQ via DiabloBridge GDExtension
	if not stream and diablo_bridge != null and diablo_bridge.has_method("load_wav_stream"):
		stream = diablo_bridge.load_wav_stream(path, is_music)
		
	if stream:
		if is_music:
			var bytes_per_sample = 2 if stream.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var channels = 2 if stream.stereo else 1
			var frame_size = bytes_per_sample * channels
			var total_frames = int(stream.data.size() / frame_size) if frame_size > 0 else 0
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = total_frames
		stream_cache[path] = stream
		return stream
		
	return null
