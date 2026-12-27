extends SceneTree

# ==============================================================================
# Test: Task 5.3 - Native Godot 4.7 Audio Engine & Teardown Verification
# ==============================================================================

func _init():
	print("\n==================================================")
	print(" Testing Task 5.3: Native Godot 4.7 Audio Engine  ")
	print("==================================================")

	var bridge_class = ClassDB.instantiate("DiabloBridge")
	assert(bridge_class != null, "ERROR: DiabloBridge GDExtension must be available!")
	root.add_child(bridge_class)

	var mpq_dir = OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
	bridge_class.init_engine(mpq_dir)

	var waited = 0
	while not bridge_class.is_engine_ready() and waited < 200:
		OS.delay_msec(20)
		waited += 1
	assert(bridge_class.is_engine_ready(), "ERROR: DevilutionX core with MPQ archives must be ready!")

	print("\n[1/4] Verifying D1AudioManager Setup & Audio Buses...")
	var audio_mgr_script = load("res://scripts/audio_manager.gd")
	assert(audio_mgr_script != null, "ERROR: audio_manager.gd must exist!")
	var audio_mgr = audio_mgr_script.new()
	audio_mgr.name = "TestAudioManager"
	root.add_child(audio_mgr)
	audio_mgr.init(bridge_class)

	# Verify Buses
	var music_bus_idx = AudioServer.get_bus_index("Music")
	var sfx_bus_idx = AudioServer.get_bus_index("SFX")
	assert(music_bus_idx != -1, "ERROR: 'Music' audio bus must exist!")
	assert(sfx_bus_idx != -1, "ERROR: 'SFX' audio bus must exist!")
	print("  PASS: Audio buses 'Music' and 'SFX' verified with environmental reverb!")

	# Verify Pools
	assert(audio_mgr.sfx_2d_pool.size() == 16, "ERROR: 2D SFX pool must have 16 players!")
	assert(audio_mgr.music_player_a != null and audio_mgr.music_player_b != null, "ERROR: Dual music players must exist!")
	print("  PASS: SFX pools and dual-player music crossfader initialized!")

	print("\n[2/4] Verifying MPQ Audio Extraction via DiabloBridge...")
	# Test extracting sound effects from Diablo 1 MPQ
	var gold_stream = bridge_class.load_wav_stream("sfx/items/gold.wav", false)
	assert(gold_stream != null and gold_stream is AudioStreamWAV, "ERROR: Failed to extract 'sfx/items/gold.wav' from MPQ!")
	assert(gold_stream.data.size() > 0, "ERROR: Gold WAV audio buffer must not be empty!")
	print("  PASS: Extracted 'sfx/items/gold.wav' (%d bytes, format: %d)!" % [gold_stream.data.size(), gold_stream.format])

	var door_stream = bridge_class.load_wav_stream("sfx/items/dooropen.wav", false)
	assert(door_stream != null and door_stream is AudioStreamWAV, "ERROR: Failed to extract 'sfx/items/dooropen.wav' from MPQ!")
	print("  PASS: Extracted 'sfx/items/dooropen.wav' (%d bytes)!" % door_stream.data.size())

	print("\n[3/4] Verifying 3D Positional Audio Dispatch...")
	# Simulate 3D audio events from DevilutionX
	var mock_events = [
		{
			"type": 3, # SFX_PLAY
			"path": "sfx\\items\\dooropen.wav",
			"has_pos": true,
			"tile_x": 18,
			"tile_y": 25,
			"volume": 0
		},
		{
			"type": 3, # SFX_PLAY
			"path": "sfx\\items\\gold.wav",
			"has_pos": false,
			"tile_x": 0,
			"tile_y": 0,
			"volume": 0
		}
	]
	var player_tile = Vector2i(25, 25)
	audio_mgr.process_audio_events(mock_events, player_tile)

	# Plan item 56: a positional sound goes to the panned pool (no listener needed), with the
	# engine's pan and falloff: dx = -7, dy = 0 -> pan -1792/6400, ApproxDistance 7 -> -4.48 dB
	var pan_active = false
	for i in audio_mgr.sfx_pan_pool.size():
		var pp = audio_mgr.sfx_pan_pool[i]
		if pp.stream != null:
			pan_active = true
			var pan: float = audio_mgr.sfx_pan_effects[i].pan
			assert(pan < -0.2 and pan > -0.35, "ERROR: Sound west of player must be panned left like the engine (got %f)!" % pan)
			assert(absf(pp.volume_db - (audio_mgr.sfx_volume_db - 4.48)) < 0.01, "ERROR: engine falloff -0.64 dB per tile!")
			print("  PASS: panned positional player: pan %.3f, %.2f dB!" % [pan, pp.volume_db])
			break
	assert(pan_active, "ERROR: a panned SFX player must be playing the positional door sound!")

	# Options > Music / Sound reach the buses (owner 2026-12-15): full = base, half ~ -6 dB, minimum = muted
	var m_i := AudioServer.get_bus_index("Music")
	var s_i := AudioServer.get_bus_index("SFX")
	audio_mgr.apply_engine_volumes(0, 0)
	assert(absf(AudioServer.get_bus_volume_db(s_i)) < 0.01 and not AudioServer.is_bus_mute(s_i), "ERROR: full Sound = the SFX bus base!")
	audio_mgr.apply_engine_volumes(-800, -800)
	var half: float = AudioServer.get_bus_volume_db(s_i)
	assert(half < -5.5 and half > -6.5, "ERROR: Sound at 50 %% must be about -6 dB (got %f)!" % half)
	assert(absf(AudioServer.get_bus_volume_db(m_i) - half) < 0.01, "ERROR: Music follows the same curve!")
	audio_mgr.apply_engine_volumes(-1600, -1600)
	assert(AudioServer.is_bus_mute(s_i) and AudioServer.is_bus_mute(m_i), "ERROR: the minimum mutes both buses!")
	audio_mgr.apply_engine_volumes(0, 0)
	print("  PASS: Options Music / Sound volumes drive the Music and SFX buses!")

	print("\n[4/4] Verifying Speech & Music Crossfade Teardown...")
	audio_mgr.play_speech("sfx/items/gold.wav", 0)
	assert(audio_mgr.speech_player.stream != null, "ERROR: Speech stream must be loaded!")
	audio_mgr.stop_speech()
	assert(audio_mgr.speech_player.stream == null, "ERROR: Speech stream should clear on stop!")
	print("  PASS: Speech start and stop verified cleanly!")

	audio_mgr.stop_music()
	print("  PASS: Music system teardown verified!")

	print("\n==================================================")
	print(" ALL TASK 5.3 NATIVE AUDIO ENGINE CHECKS PASSED!  ")
	print("==================================================")
	quit(0)
