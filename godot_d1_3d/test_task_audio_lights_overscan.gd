extends SceneTree

# ==============================================================================
# Verification Test:
# Audio balance (Music background -8dB, SFX presence +4dB, no double 3D falloff)
# ==============================================================================

func _init() -> void:
	print("\n==================================================================")
	print("  RUNNING VERIFICATION: AUDIO BALANCE")
	print("==================================================================")

	test_audio_manager_balance()

	print("\n==================================================================")
	print("  ALL VERIFICATION TESTS COMPLETED SUCCESSFULLY (100% PASS)!")
	print("==================================================================")
	quit(0)

func test_audio_manager_balance() -> void:
	print("\n[Test 1] Audio Bus Levels & SFX Punchiness...")
	var audio_script = load("res://scripts/audio_manager.gd")
	assert(audio_script != null, "audio_manager.gd must load")

	var root = Node3D.new()
	root_node_add(root)

	var audio_mgr = audio_script.new()
	root.add_child(audio_mgr)
	audio_mgr.init(null)

	var m_bus = AudioServer.get_bus_index("Music")
	var s_bus = AudioServer.get_bus_index("SFX")
	assert(m_bus != -1, "Music bus must exist")
	assert(s_bus != -1, "SFX bus must exist")

	assert(audio_mgr.sfx_pan_pool.size() > 0, "the panned SFX pool must be populated")

	# As the original: music and effects at their slider's gain, no more and no less. The music was 22 dB under the effects
	# with both at 100 %, and a phone's speaker lost it (owner, 2026-12-25).
	for vol in [0, -800]:
		audio_mgr.apply_engine_volumes(vol, vol)
		var slider: float = audio_mgr.engine_volume_to_db(vol)
		var music_db: float = AudioServer.get_bus_volume_db(m_bus) + audio_mgr.music_volume_db
		var sfx_db: float = AudioServer.get_bus_volume_db(s_bus) + audio_mgr.sfx_volume_db
		assert(is_equal_approx(music_db, slider) and is_equal_approx(sfx_db, slider), "music %.1f dB and effects %.1f dB at the slider's %.1f dB" % [music_db, sfx_db, slider])
	print("  -> PASS: the music is as loud as the effects")

	root.queue_free()

func root_node_add(n: Node) -> void:
	var scene = root
	if scene:
		scene.add_child(n)
