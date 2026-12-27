extends "res://warlock_play.gd"

# The two quest levels made of the Cathedral's pieces, as the engine loads them: our structure table agrees with every cell the
# engine calls solid. Where it does not, the builder puts a plain wall, and so walls stood in the Skeleton King's lair in the place
# of the closed sarcophagi and of his own tomb (owner, 2026-12-27).

const Reader = preload("res://scripts/remake/dungeon/cathedral_reader.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const LAIR := 1       # SL_SKELKING
const LAZARUS := 5    # SL_VILEBETRAYER
const QUESTMAP := 1   # dev command


func _cells_agree(map: int, what: String) -> Array:
	bridge.dev_debug_command(QUESTMAP, map)
	if not _until(func(): return int(bridge.get_set_level_num()) == map and bridge.get_read_gate_state().get("safe", false), 15000):
		_check(false, "in " + what)
		return []
	var til := Reader.parse_til(bridge.get_asset_bytes("levels\\l1data\\l1.til"))
	var cells := Reader.cell_structure(Reader.decode_megatiles(bridge.get_dungeon_grid(), til))
	var solid := PackedByteArray()
	for v in bridge.get_dungeon_solidity_grid():
		solid.append(1 if v == 0 or v == 2 else 0)
	var bad := Builder.verify_walkability(cells, solid)
	_check(bad.is_empty(), "%s: %d cells are solid to the engine and open to us, or the other way round %s" % [what, bad.size(), str(bad.slice(0, 6))])
	return cells


func _init() -> void:
	start(3)
	var cells := _cells_agree(LAIR, "the Skeleton King's lair")
	var stand := {}
	for c: Dictionary in cells:
		if c.has("stands"):
			stand[c["stands"]] = int(stand.get(c["stands"], 0)) + 1
	_check(stand == {&"sealed_sarcophagus": 6, &"king_tomb": 1}, "six closed sarcophagi and the king's tomb stand in it (%s)" % str(stand))
	_cells_agree(LAZARUS, "Lazarus' lair")
	finish()
