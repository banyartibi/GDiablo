extends SceneTree

## Engine-free checks for the P3-4 shadow pathfinding mirror (D1PathLogic), semantics v3:
## entered-tile steps are judged only where the engine actually plans (no clear Bresenham line
## to the goal - those are steering steps, AiPlanPath never calls FindPath there), under the
## WALK legality corner rule (IsRelativeMoveOK, not FindPath's stricter path_solid_pieces) and
## an occupancy mask (monster- and solid-object-occupied tiles, IsTileAccessible). Slice 2 adds
## the read-only discrete engine tile + per-monster enemyPosition exposure: steps register on
## the engine tile flip (never mid-interpolation) and are judged against the monster's own
## target, not an assumed hero goal; target-less monsters are never judged. The 579/475
## incidental evidence that forced the v2 redesign was dominated by steering steps judged as
## planned ones plus wall-corner model mismatch.
## Run: tools/godot4/godot4 --headless --path godot_d1_3d --script res://test_pathfinding_mirror.gd

const PL := preload("res://scripts/logic/d1_path_logic.gd")
const Authority := preload("res://scripts/logic/d1_logic_authority.gd")

var failures := 0


func check(label: String, got, want) -> void:
	if got == want:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label, "  got=", got, " want=", want)


func fill_rect(grid: PackedByteArray, x0: int, y0: int, x1: int, y1: int, v: int) -> PackedByteArray:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			grid[y * PL.GRID_W + x] = v
	return grid


func open_grid() -> PackedByteArray:
	var grid := PackedByteArray()
	grid.resize(PL.GRID_W * PL.GRID_H)
	return fill_rect(grid, 10, 10, 101, 101, 1)


func make_blocked(tiles: Array) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(PL.GRID_W * PL.GRID_H)
	for t: Vector2i in tiles:
		mask[t.y * PL.GRID_W + t.x] = 1
	return mask


## Feed one observed step through mirror + record. Returns [recorded, ok, native].
func feed(auth, grid: PackedByteArray, field: PackedInt32Array, from: Vector2i, to: Vector2i, goal: Vector2i, blocked: PackedByteArray = PackedByteArray()) -> Array:
	var native: Dictionary = PL.mirror_step(grid, field, from, to, goal, blocked)
	if native.is_empty():
		return [false, true, native]
	var dd := PL.dist_at(field, to) - PL.dist_at(field, from)
	var ok: bool = auth.record("pathfinding", native, {"on_shortest": true, "entered_walkable": true},
		PL.signature_step(from, to, dd), {"from": str(from), "to": str(to)})
	return [true, ok, native]


## Feed one step through the plan-execution gates + record (slice 2c). Returns [recorded, ok].
func feed_plan(auth, from: Vector2i, to: Vector2i, row: Dictionary, last_tick: int) -> Array:
	if not PL.plan_judgeable(row, from, last_tick):
		return [false, true]
	var native: Dictionary = PL.plan_step(from, to, PL.row_plan_dir(row), PL.row_plan_jitter(row))
	if native.is_empty():
		return [false, true]
	var ok: bool = auth.record("pathfinding", native, {"plan_match": true, "jitter": PL.row_plan_jitter(row)},
		PL.signature_plan(to - from, PL.row_plan_jitter(row)), {"from": str(from), "to": str(to)})
	return [true, ok]


func _init() -> void:
	var auth = Authority.new()
	auth.set_validation_enabled(true)
	check("pathfinding registered AUTH_SHADOW", auth.get_authority("pathfinding"), Authority.AUTH_SHADOW)
	var empty := PackedByteArray()

	# Open field: weighted costs, diagonal cheaper than two orthogonals.
	var open := open_grid()
	var goal := Vector2i(30, 50)
	var field_open: PackedInt32Array = PL.distance_field(open, goal)
	check("goal dist 0", PL.dist_at(field_open, goal), 0)
	check("two orthogonal steps cost 4", PL.dist_at(field_open, Vector2i(30, 52)), 4)
	check("two diagonal steps cost 6", PL.dist_at(field_open, Vector2i(32, 52)), 6)
	check("walkable floor", PL.walkable_at(open, 30, 52), true)
	check("void not walkable", PL.walkable_at(open, 5, 5), false)
	check("out of bounds solid for corners", PL.solid_piece_at(open, -1, 50), true)

	# Walk corner rule (IsRelativeMoveOK): north needs both northern diagonals of the SOURCE
	# non-solid; east needs only the south-east; west only south-west; diagonals nothing.
	var corner := open_grid()
	corner[51 * PL.GRID_W + 39] = 2
	check("north step corner-blocked by NW solid", PL.walk_corner_ok(corner, Vector2i(40, 52), Vector2i(40, 51)), false)
	check("diagonal exempt from corner rule", PL.walk_corner_ok(corner, Vector2i(40, 52), Vector2i(41, 51)), true)
	check("north step corner ok when flanks are floor", PL.walk_corner_ok(corner, Vector2i(41, 51), Vector2i(41, 50)), true)
	var east_wall := open_grid()
	east_wall[50 * PL.GRID_W + 41] = 2
	check("east step corner ok with NE solid", PL.walk_corner_ok(east_wall, Vector2i(40, 51), Vector2i(41, 51)), true)
	var se_wall := open_grid()
	se_wall[53 * PL.GRID_W + 41] = 2
	check("east step blocked when SE solid", PL.walk_corner_ok(se_wall, Vector2i(40, 52), Vector2i(41, 52)), false)
	var field_corner: PackedInt32Array = PL.distance_field(corner, Vector2i(40, 50))
	check("corner detour cost 6", PL.dist_at(field_corner, Vector2i(40, 52)), 6)

	# Wall with a gap at (40,50), goal (50,50). East INTO the gap is walk-blocked (the tile
	# south-east of the approach is wall), north out of the mouth tile is blocked by its
	# north-east wall tile, so the route enters diagonally and the mouth tile is a corner trap
	# (cheapest exit back west): through-gap 42, mouth 28.
	var wall := open_grid()
	wall = fill_rect(wall, 40, 10, 40, 101, 2)
	wall[50 * PL.GRID_W + 40] = 1
	var field_wall: PackedInt32Array = PL.distance_field(wall, Vector2i(50, 50))
	check("through the gap cost 42", PL.dist_at(field_wall, Vector2i(30, 50)), 42)
	check("gap mouth cost 28", PL.dist_at(field_wall, Vector2i(39, 50)), 28)
	check("diagonal gap entry cost 23", PL.dist_at(field_wall, Vector2i(39, 49)), 23)
	check("distance field deterministic", PL.distance_field(wall, Vector2i(50, 50)) == field_wall, true)

	# LineClear mirrors the engine Bresenham: straight through the gap is clear, a wall tile on
	# the line is not, and the goal tile's own occupancy never blocks the line.
	check("line through gap clear", PL.line_clear(wall, empty, Vector2i(35, 50), Vector2i(50, 50)), true)
	check("line into wall not clear", PL.line_clear(wall, empty, Vector2i(35, 49), Vector2i(50, 50)), false)
	check("open diagonal clear", PL.line_clear(open, empty, Vector2i(30, 54), Vector2i(30, 50)), true)
	var hero_blocked := make_blocked([Vector2i(30, 52)])
	check("occupied tile breaks the line", PL.line_clear(open, hero_blocked, Vector2i(30, 54), Vector2i(30, 50)), false)
	check("goal occupancy exempt", PL.line_clear(open, make_blocked([Vector2i(30, 50)]), Vector2i(30, 54), Vector2i(30, 50)), true)

	# Occupancy in the field: blocking (31,50) forces the (32,50) route from cost 4 to 6.
	var blocked_mid := make_blocked([Vector2i(31, 50)])
	check("unblocked cost 4", PL.dist_at(field_open, Vector2i(32, 50)), 4)
	check("occupancy detour cost 6", PL.dist_at(PL.distance_field(open, goal, blocked_mid), Vector2i(32, 50)), 6)
	check("goal entry bypasses mask", PL.edge_ok(open, Vector2i(31, 50), Vector2i(30, 50), goal, blocked_mid), true)

	# Sealed goal: unreachable in the model, and steps there are not recorded at all.
	var sealed := open_grid()
	for y in range(49, 52):
		for x in range(49, 52):
			if x != 50 or y != 50:
				sealed[y * PL.GRID_W + x] = 2
	var field_sealed: PackedInt32Array = PL.distance_field(sealed, Vector2i(50, 50))
	check("sealed goal unreachable", PL.dist_at(field_sealed, Vector2i(30, 50)), -1)
	check("sealed step skipped", feed(auth, sealed, field_sealed, Vector2i(30, 50), Vector2i(31, 50), Vector2i(50, 50))[0], false)
	check("goal entry bypasses grid", PL.edge_ok(sealed, Vector2i(49, 50), Vector2i(50, 50), Vector2i(50, 50), empty), true)

	# Engine planning horizon: cost 72 still records, 74 does not.
	check("horizon edge cost 72", PL.dist_at(field_open, Vector2i(30, 86)), 72)
	check("beyond horizon skipped", PL.mirror_step(open, field_open, Vector2i(30, 87), Vector2i(30, 86), goal).is_empty(), true)
	check("same tile skipped", feed(auth, wall, field_wall, Vector2i(30, 50), Vector2i(30, 50), Vector2i(50, 50))[0], false)
	check("jump skipped", feed(auth, wall, field_wall, Vector2i(30, 50), Vector2i(35, 50), Vector2i(50, 50))[0], false)

	# Steering steps are not judged: with a clear line the engine does not pathfind at all.
	check("line-clear step skipped", feed(auth, open, field_open, Vector2i(30, 54), Vector2i(30, 53), goal)[0], false)

	# Recorded planned steps on the wall map (no clear line from the west side):
	# diagonally into the gap is cost-optimal and checks out; stepping east into the wall tile
	# itself records as a mismatch on both keys.
	var good: Array = feed(auth, wall, field_wall, Vector2i(39, 49), Vector2i(40, 50), Vector2i(50, 50))
	check("gap entry recorded", good[0], true)
	check("gap entry ok", good[1], true)
	check("gap entry native", good[2], {"on_shortest": true, "entered_walkable": true})
	var into_wall: Array = feed(auth, wall, field_wall, Vector2i(39, 49), Vector2i(40, 49), Vector2i(50, 50))
	check("wall step recorded", into_wall[0], true)
	check("wall step mismatches", into_wall[1], false)
	check("wall step native unwalkable", into_wall[2].get("entered_walkable"), false)

	# Occupancy modelling: a monster standing south of the hero blocks the direct route, so the
	# engine detours diagonally. Under the occupancy-aware field that detour is optimal (checks
	# out); under the plain field the same step records as a mismatch.
	var occ_blocked := make_blocked([Vector2i(30, 51)])
	var field_occ: PackedInt32Array = PL.distance_field(open, goal, occ_blocked)
	var occ_ok: Array = feed(auth, open, field_occ, Vector2i(30, 54), Vector2i(31, 53), goal, occ_blocked)
	check("occupancy detour recorded", occ_ok[0], true)
	check("occupancy detour ok", occ_ok[1], true)
	# (Same entered tile, judged against the plain field but the real occupancy mask for the
	# line-clear scope gate: the field must be computed from the same mask it is judged with.)
	var occ_bad: Array = feed(auth, open, field_open, Vector2i(30, 54), Vector2i(31, 53), goal, occ_blocked)
	check("unmodelled detour recorded", occ_bad[0], true)
	check("unmodelled detour mismatches", occ_bad[1], false)

	# Slice 2 row exposure: the discrete engine tile wins over the interpolated position (the
	# B5 rounding case: mid-step the rounded pos already reads the next tile while the engine
	# tile has not flipped yet - tracking must wait for tile_x/tile_y), with a rounded fallback
	# for rows without the keys.
	check("discrete tile beats interpolation", PL.row_tile({"tile_x": 28, "tile_y": 82, "pos_x": 27.4, "pos_y": 81.6}), Vector2i(28, 82))
	check("rounded fallback without tile keys", PL.row_tile({"pos_x": 27.6, "pos_y": 81.4}), Vector2i(28, 81))
	check("negative tile falls back", PL.row_tile({"tile_x": -1, "tile_y": -1, "pos_x": 5.2, "pos_y": 6.7}), Vector2i(5, 7))
	check("has_target true", PL.row_has_target({"has_target": true}), true)
	check("has_target false", PL.row_has_target({"has_target": false}), false)
	check("has_target missing key", PL.row_has_target({}), false)
	check("row target read", PL.row_target({"target_x": 27, "target_y": 80}), Vector2i(27, 80))
	check("row goal read", PL.row_goal({"goal": 4}), 4)
	check("row goal missing key defaults None", PL.row_goal({}), 0)
	check("plan goals are Normal/Move/Attack", [PL.is_plan_goal(1), PL.is_plan_goal(4), PL.is_plan_goal(5)], [true, true, true])
	check("non-plan goals excluded", [PL.is_plan_goal(0), PL.is_plan_goal(2), PL.is_plan_goal(3), PL.is_plan_goal(6), PL.is_plan_goal(7)], [false, false, false, false, false])

	# Per-monster goal: a monster whose target is another monster east of the wall (50,44)
	# takes the gap diagonally - recorded ok against ITS goal. The same step against a hero
	# goal west of the wall is a clear-line steering step and is not judged at all.
	var field_monster_goal: PackedInt32Array = PL.distance_field(wall, Vector2i(50, 44))
	check("monster-goal dist 29", PL.dist_at(field_monster_goal, Vector2i(39, 49)), 29)
	var mon_goal: Array = feed(auth, wall, field_monster_goal, Vector2i(39, 49), Vector2i(40, 50), Vector2i(50, 44))
	check("monster-target step recorded", mon_goal[0], true)
	check("monster-target step ok", mon_goal[1], true)
	var field_hero_west: PackedInt32Array = PL.distance_field(wall, Vector2i(20, 50))
	check("same step vs hero goal not judged", feed(auth, wall, field_hero_west, Vector2i(39, 49), Vector2i(40, 50), Vector2i(20, 50))[0], false)

	# Slice 2c plan execution: only fresh-plan steps are judged, against the walked direction
	# (RandomWalk jitter already applied by the engine). plan_judgeable gates on validity,
	# age bound, planTick identity (each plan judged at most once) and the from-tile match.
	check("plan row helpers", [PL.row_plan_valid({"plan_valid": true}), PL.row_plan_from({"plan_from_x": 30, "plan_from_y": 50}), PL.row_plan_dir({"plan_dir_x": 1, "plan_dir_y": -1}), PL.row_plan_jitter({"plan_jitter": true}), PL.row_plan_age({"plan_age": 7}), PL.row_plan_tick({"plan_tick": 99})],
		[true, Vector2i(30, 50), Vector2i(1, -1), true, 7, 99])
	check("plan_step match", PL.plan_step(Vector2i(30, 50), Vector2i(31, 50), Vector2i(1, 0), false), {"plan_match": true, "jitter": false})
	check("plan_step differing step", PL.plan_step(Vector2i(30, 50), Vector2i(30, 51), Vector2i(1, 0), false), {"plan_match": false, "jitter": false})
	check("plan_step jittered walked dir", PL.plan_step(Vector2i(30, 50), Vector2i(31, 51), Vector2i(1, 1), true), {"plan_match": true, "jitter": true})
	check("plan_step two-tile sample not judged", PL.plan_step(Vector2i(61, 63), Vector2i(61, 65), Vector2i(0, 1), false), {})
	check("walk interrupted by hit recovery", PL.walk_interrupted(Vector2i(64, 67), Vector2i(64, 67), 5), true)
	check("walk interrupted stand on plan tile", PL.walk_interrupted(Vector2i(64, 67), Vector2i(64, 67), 0), true)
	check("walking mode not interrupted", PL.walk_interrupted(Vector2i(64, 67), Vector2i(64, 67), 1), false)
	check("flipped tile not interrupted", PL.walk_interrupted(Vector2i(64, 67), Vector2i(63, 66), 0), false)
	check("fetch gap same tick ok", PL.fetch_gap_ok(100, 100), true)
	check("fetch gap one tick ok", PL.fetch_gap_ok(100, 101), true)
	check("fetch gap two ticks rejected", PL.fetch_gap_ok(100, 102), false)
	check("fetch gap 1hz rejected", PL.fetch_gap_ok(100, 120), false)
	check("fetch gap unknown rejected", PL.fetch_gap_ok(-1, 100), false)
	check("south start after north-west plan ambiguous", PL.south_start_ambiguous(2, Vector2i(-1, -1)), true)
	check("south start after west-dir sideways plan ambiguous", PL.south_start_ambiguous(2, Vector2i(-1, 1)), true)
	check("south start after east-dir sideways plan ambiguous", PL.south_start_ambiguous(2, Vector2i(1, -1)), true)
	check("south start is plan own flip not ambiguous", PL.south_start_ambiguous(2, Vector2i(0, 1)), false)
	check("south start after south-east plan not ambiguous", PL.south_start_ambiguous(2, Vector2i(1, 0)), false)
	check("northward mode not ambiguous", PL.south_start_ambiguous(1, Vector2i(-1, -1)), false)
	check("walk mode north tile", PL.walk_mode_for_dir(Vector2i(-1, -1)), 1)
	check("walk mode north-east tile", PL.walk_mode_for_dir(Vector2i(0, -1)), 1)
	check("walk mode north-west tile", PL.walk_mode_for_dir(Vector2i(-1, 0)), 1)
	check("walk mode east tile", PL.walk_mode_for_dir(Vector2i(1, -1)), 3)
	check("walk mode west tile", PL.walk_mode_for_dir(Vector2i(-1, 1)), 3)
	check("walk mode south-east tile", PL.walk_mode_for_dir(Vector2i(1, 0)), 2)
	check("walk mode south tile", PL.walk_mode_for_dir(Vector2i(1, 1)), 2)
	check("walk mode south-west tile", PL.walk_mode_for_dir(Vector2i(0, 1)), 2)
	check("plan walk ended mode changed at plan tile", PL.walk_mode_mismatch(Vector2i(0, -1), Vector2i(63, 66), Vector2i(63, 66), 2), true)
	check("plan walk animating own mode", PL.walk_mode_mismatch(Vector2i(0, -1), Vector2i(63, 66), Vector2i(63, 66), 1), false)
	check("plan walk hit recovery at plan tile", PL.walk_mode_mismatch(Vector2i(0, -1), Vector2i(63, 66), Vector2i(63, 66), 5), true)
	check("flipped tile never mismatch", PL.walk_mode_mismatch(Vector2i(0, -1), Vector2i(63, 65), Vector2i(63, 66), 2), false)
	check("southward plan own mode at dest", PL.walk_mode_mismatch(Vector2i(0, 1), Vector2i(63, 67), Vector2i(63, 66), 2), false)
	check("plan signature", PL.signature_plan(Vector2i(1, 1), true), "plan:dx=1:dy=1:jit=1")

	var plan_row := {"plan_valid": true, "plan_from_x": 30, "plan_from_y": 50, "plan_dir_x": 1, "plan_dir_y": 0, "plan_jitter": false, "plan_age": 5, "plan_tick": 100}
	check("fresh plan judgeable", PL.plan_judgeable(plan_row, Vector2i(30, 50), -1), true)
	check("already-judged plan skipped", PL.plan_judgeable(plan_row, Vector2i(30, 50), 100), false)
	var stale_row := plan_row.duplicate()
	stale_row["plan_age"] = PL.MAX_PLAN_AGE + 1
	check("stale-age plan skipped", PL.plan_judgeable(stale_row, Vector2i(30, 50), -1), false)
	var invalid_row := plan_row.duplicate()
	invalid_row["plan_valid"] = false
	check("invalid plan skipped", PL.plan_judgeable(invalid_row, Vector2i(30, 50), -1), false)
	check("from-tile mismatch skipped", PL.plan_judgeable(plan_row, Vector2i(31, 50), -1), false)

	var plan_match: Array = feed_plan(auth, Vector2i(30, 50), Vector2i(31, 50), plan_row, -1)
	check("fresh plan step recorded", plan_match[0], true)
	check("fresh plan step ok", plan_match[1], true)
	var plan_bad: Array = feed_plan(auth, Vector2i(30, 50), Vector2i(30, 51), plan_row, -1)
	check("differing plan step recorded", plan_bad[0], true)
	check("differing plan step mismatches", plan_bad[1], false)
	var jit_row := {"plan_valid": true, "plan_from_x": 30, "plan_from_y": 50, "plan_dir_x": 1, "plan_dir_y": 1, "plan_jitter": true, "plan_age": 3, "plan_tick": 101}
	var plan_jit: Array = feed_plan(auth, Vector2i(30, 50), Vector2i(31, 51), jit_row, 100)
	check("jittered plan step recorded", plan_jit[0], true)
	check("jittered plan step ok", plan_jit[1], true)
	check("judged plan not rejudged", feed_plan(auth, Vector2i(30, 50), Vector2i(31, 50), plan_row, 100)[0], false)

	# P-0 FindPath replica (engine/path.cpp line-for-line; pure asserts, no auth records).
	var empty_mask := PackedByteArray()
	var og := open_grid()
	var rp1: Dictionary = PL.find_path_first_step(og, empty_mask, empty_mask, Vector2i(20, 20), Vector2i(24, 20))
	check("replica straight east found", rp1["found"], true)
	check("replica straight east first", rp1["first"], Vector2i(1, 0))
	check("replica straight east length", rp1["length"], 4)
	var rp2: Dictionary = PL.find_path_first_step(og, empty_mask, empty_mask, Vector2i(20, 20), Vector2i(23, 23))
	check("replica diagonal first", rp2["first"], Vector2i(1, 1))
	check("replica diagonal length", rp2["length"], 3)
	# Corner rule: ear (21,20) solid blocks the (1,1) diagonal into (21,21); detour via (20,21).
	var corner_grid := fill_rect(og.duplicate(), 21, 20, 21, 20, 2)
	var rp3: Dictionary = PL.find_path_first_step(corner_grid, empty_mask, empty_mask, Vector2i(20, 20), Vector2i(21, 21))
	check("replica corner detour found", rp3["found"], true)
	check("replica corner detour first", rp3["first"], Vector2i(0, 1))
	# Doorway in a wall: straight cardinal approach through the gap.
	var door_grid := og.duplicate()
	door_grid = fill_rect(door_grid, 25, 10, 25, 30, 2)
	door_grid = fill_rect(door_grid, 25, 20, 25, 20, 1)
	var rp4: Dictionary = PL.find_path_first_step(door_grid, empty_mask, empty_mask, Vector2i(20, 20), Vector2i(30, 20))
	check("replica doorway found", rp4["found"], true)
	check("replica doorway first", rp4["first"], Vector2i(1, 0))
	# Blocked goal tile is still enterable (GetPath destination exception).
	var rp5: Dictionary = PL.find_path_first_step(og, empty_mask, make_blocked([Vector2i(24, 20)]), Vector2i(20, 20), Vector2i(24, 20))
	check("replica blocked goal found", rp5["found"], true)
	check("replica blocked goal first", rp5["first"], Vector2i(1, 0))
	# Occupied tile sealing a 1-wide corridor: no path.
	var corr := og.duplicate()
	corr = fill_rect(corr, 10, 19, 60, 19, 2)
	corr = fill_rect(corr, 10, 21, 60, 21, 2)
	var rp6: Dictionary = PL.find_path_first_step(corr, empty_mask, make_blocked([Vector2i(22, 20)]), Vector2i(20, 20), Vector2i(24, 20))
	check("replica sealed corridor not found", rp6["found"], false)
	# Path length cap: 24 steps found, 25 steps fails (engine returns 0 at length 25).
	var rp7: Dictionary = PL.find_path_first_step(corr, empty_mask, empty_mask, Vector2i(20, 20), Vector2i(44, 20))
	check("replica length 24 found", rp7["found"], true)
	check("replica length 24 count", rp7["length"], 24)
	var rp8: Dictionary = PL.find_path_first_step(corr, empty_mask, empty_mask, Vector2i(20, 20), Vector2i(45, 20))
	check("replica length 25 fails", rp8["found"], false)
	# Tie-breaking: the (1,1) neighbour has the unique minimum f (5) at generation, expands
	# first and generates the destination at optimal cost; first step is the diagonal.
	var rp9: Dictionary = PL.find_path_first_step(og, empty_mask, empty_mask, Vector2i(20, 20), Vector2i(22, 21))
	check("replica tie found", rp9["found"], true)
	check("replica tie first", rp9["first"], Vector2i(1, 1))
	check("replica tie length", rp9["length"], 2)
	check("replica tie deterministic", PL.find_path_first_step(og, empty_mask, empty_mask, Vector2i(20, 20), Vector2i(22, 21)), rp9)
	# Sealed destination room: unreachable.
	var sealed_grid := og.duplicate()
	sealed_grid = fill_rect(sealed_grid, 29, 19, 31, 19, 2)
	sealed_grid = fill_rect(sealed_grid, 29, 21, 31, 21, 2)
	sealed_grid = fill_rect(sealed_grid, 29, 20, 29, 20, 2)
	sealed_grid = fill_rect(sealed_grid, 31, 20, 31, 20, 2)
	var rp10: Dictionary = PL.find_path_first_step(sealed_grid, empty_mask, empty_mask, Vector2i(20, 20), Vector2i(30, 20))
	check("replica sealed dest not found", rp10["found"], false)
	# Node budget: far destination in a wide open room exhausts the 300-node pool first.
	var rp11: Dictionary = PL.find_path_first_step(og, empty_mask, empty_mask, Vector2i(15, 15), Vector2i(95, 95))
	check("replica node budget fails", rp11["found"], false)
	check("planmatch signature", PL.signature_planmatch(Vector2i(1, 0), 4), "planmatch:dx=1:dy=0:len=4")
	check("soul burner can open doors", PL.can_open_door_type(104), true)
	check("blood knight cannot open doors", PL.can_open_door_type(96), false)

	var report: Dictionary = auth.report()["pathfinding"]
	check("pathfinding checks", report["checks"], 8)
	check("pathfinding mismatches", report["mismatches"], 3)
	check("pathfinding distinct", report["distinct"], 7)

	print("test_pathfinding_mirror: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
