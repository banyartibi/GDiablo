extends "res://test_touch_play_engine.gd"

# Engine-driven (run_tests.sh --all). Plan item 100: into every level of the game, the four quest levels and Town, and on every
# way the loading screen shows that place's picture, not a black screen (owner 2026-12-24: "néhány pályának nincs loading képe").
# needs-local: godot_d1_3d/bin (DiabloBridge)

const QUEST_MAP := 1
const BLACK := 0.25      # seconds before the picture stands, its own fading in counted (owner: "javítsd a 0,6 másodperc fekete képernyőt is")
const THEMES := ["cathedral", "catacombs", "caves", "hell", "hive", "crypt"]
const QUEST_LEVELS := {1: "skeleton_king", 2: "catacombs", 4: "caves", 5: "cathedral"}   # 3, the Maze, is in no quest

var _pictures := {}     # picture -> frames, the picture well visible
var _black := 0.0       # seconds of the loading screen without one


func _init() -> void:
	_save = 50


func _play() -> void:
	await _start(false)
	process_frame.connect(_watch)
	for level in range(1, 25):
		await _way("level %d" % level, func(): bridge.dev_warp_to_level(level), THEMES[(level - 1) / 4])
	for q: int in QUEST_LEVELS:
		await _way("quest level %d" % q, func(): bridge.dev_debug_command(QUEST_MAP, q), QUEST_LEVELS[q])
	await _way("Town", func(): bridge.dev_warp_to_level(0), "town")
	await _way("level 1 once more", func(): bridge.dev_warp_to_level(1), "cathedral")
	_end()


func _watch() -> void:
	if not game.loading_layer.visible:
		return
	if game.loading_image.visible and game.loading_image.modulate.a > 0.5:
		var name: String = game._ld_path.get_file().get_basename()
		_pictures[name] = _pictures.get(name, 0) + 1
	else:
		_black += root.get_process_delta_time()


func _way(what: String, go: Callable, picture: String) -> void:
	_pictures.clear()
	_black = 0.0
	var t := Time.get_ticks_msec()
	go.call()
	var began := await _until(func(): return game.loading_layer.visible, 5.0)
	var done := await _until(func(): return not game.loading_layer.visible, 30.0)
	_check(began and done and _pictures.keys() == [picture] and _black < BLACK, "%s: %s (%s, %.2f s without, %d ms)" % [what, picture, _pictures, _black, Time.get_ticks_msec() - t])
	await _wait(0.1)
