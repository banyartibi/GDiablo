extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 120: the Legacy look draws every archway, open doorway and column top the engine has,
# in the Cathedral, the Catacombs, the Crypt and the quest levels made of their pieces, and none in Town, the Caves, Hell and the Hive.
# needs-local: godot_d1_3d/bin (DiabloBridge)

const View = preload("res://scripts/native_25d_view.gd")
const QUESTMAP := 1   # dev command
const KINDS := {"level 2": 1, "level 5": 2, "level 8": 2, "level 10": 3, "level 14": 4, "level 18": 5, "level 21": 6, "level 24": 6,
	"the Skeleton King's lair": 1, "the Chamber of Bone": 2, "Poisoned Water": 3, "Lazarus' lair": 1, "Town": 0}
const QUEST := {"the Skeleton King's lair": 1, "the Chamber of Bone": 2, "Poisoned Water": 4, "Lazarus' lair": 5}

var _view = null


func _there(what: String) -> bool:
	return bridge.get_read_gate_state().get("safe", false) and int(bridge.get_dungeon_type()) == KINDS[what] \
		and int(bridge.get_set_level_num()) == QUEST.get(what, 0) and (QUEST.has(what) or int(bridge.get_current_level()) == what.to_int())


func _arches(what: String) -> void:
	var kind: int = KINDS[what]
	if QUEST.has(what):
		bridge.dev_debug_command(QUESTMAP, QUEST[what])
	else:
		bridge.dev_warp_to_level(what.to_int())
	if not _until(func(): return _there(what), 15000):
		_check(false, "in " + what)
		return
	_view.rebuild_dungeon_tiles()
	var special: PackedInt32Array = bridge.get_dungeon_special_grid()
	var solid: PackedByteArray = bridge.get_dungeon_solidity_grid()
	var missing := []
	var many := 0
	for i in special.size():
		if special[i] > 0 and solid[i] != 0:
			many += 1
			if not _view.special_sprites.has(Vector2i(i % 112, i / 112)):
				missing.append([i % 112, i / 112, special[i]])
	if kind in [1, 2, 6]:
		_check((many > 0 or what == "Lazarus' lair") and missing.is_empty() and _view.special_sprites.size() == many, "%s: all its %d arches and column tops (missing: %s)" % [what, many, missing.slice(0, 5)])
	else:
		_check(_view.special_sprites.is_empty(), "%s: none (%d drawn of %d special values)" % [what, _view.special_sprites.size(), many])


func _init() -> void:
	start(3)
	_view = View.new()
	_view.diablo_bridge = bridge
	_view.art_style = View.ArtStyle.LEGACY
	root.add_child(_view)
	_view.setup_scene_hierarchy()
	_view._init_bridge_caps()
	for what: String in KINDS:
		_arches(what)
	_view.free()
	finish()
