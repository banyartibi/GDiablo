class_name D1PathLogic
extends RefCounted

## Native Godot shadow mirror of the engine's monster movement (plan item P3-4).
## Pure and side-effect free: from the dungeon solidity grid the view already reads
## (DiabloBridge.get_dungeon_solidity_grid: 0 void, 1 floor, 2 solid piece, 3 archway) plus the
## occupancy the view already tracks (monster tiles, solid objects), it computes the cost
## distance to a goal and checks a tile the engine actually stepped onto against that model.
## The C++ engine stays the source of truth; this mirror never decides or blocks anything
## (AUTH_SHADOW, see D1LogicAuthority).
##
## What the engine actually does (DevilutionX/Source/monster.cpp, engine/path.cpp), and what this
## slice therefore judges:
##  - AiPlanPath only calls FindPath (AiPlanWalk) when there is NO clear Bresenham line to the
##    enemy (LineClear over IsTileAvailable). With a clear line the monster steers directly
##    (per-AI Walk/RoundWalk toward the enemy), which is not pathfinding. Those steps are out of
##    scope here: mirror_step skips them instead of judging them against path optimality.
##  - FindPath is an A* with step costs 2 orthogonal / 3 diagonal (CheckEqual) and at most 24
##    steps (MaxPathLength); beyond that AiPlanWalk fails and monsters fall back to avoidance
##    movement, so steps starting further than 24 diagonal steps of cost from the goal are not
##    recorded either.
##  - The executed step must pass Walk's legality (IsRelativeMoveOK), whose corner rule is
##    asymmetric: east needs only the south-east tile of the source non-solid, west only
##    south-west, north both northern diagonals, south both southern diagonals; diagonals have
##    no corner rule. (FindPath's own path_solid_pieces rule is stricter and governs planning;
##    entered tiles are walk outcomes, so the distance field uses the walk rule.)
##  - Planned candidates exclude occupied tiles (IsTileAccessible: other monsters, the hero,
##    solid objects, closed doors) — the caller's blocked mask carries exactly that, except the
##    goal tile, which is always enterable (GetPath's destination exception).
##
## Slice semantics (reachability/cost, not exact path-list equality): the engine's per-tick path
## list is exposed nowhere, so for a judged step the mirror expects the entered tile to lie on
## some cost-optimal path to the monster's own current enemyPosition under walk-legal movement
## and the snapshot occupancy. Slice 2 exposes the discrete engine tile and enemyPosition
## read-only (D1MonsterEntityData tileX/tileY/targetX/targetY/hasTarget), so steps are detected
## on the engine tile (no interpolation rounding) and judged against the monster's own goal
## (hero tile for player-chasers, another monster's tile for infighting/retaliation targets),
## not an assumed hero goal. Monsters without a valid target (inactive, or MFLAG_NO_ENEMY) are
## never judged.
## Known remaining mismatch sources that are NOT grid-model errors: RandomWalk jitter when the
## planned first step is blocked at step time but free in the snapshot, keep-distance/avoidance
## movement (AiAvoidance walks away from enemyPosition by design; its goal is a distance band,
## not the target tile), leader/leash constraints (DirOK), door-flagged monsters traversing
## closed doors the mask treats as blocked, and occupancy timing (the snapshot predates
## concurrent monster movement by up to a frame). All are kept visible in the recorded context;
## modelling the rest needs data the bridge does not expose (AI goal state / planned first step).
##
## Judging scope by goal (slice 2b, proven from AiPlanPath's gate in monster.cpp): FindPath
## plans execute only when goal is Normal, Move or Attack AND mode is Stand AND a tick counter
## (pathCount) reaches its planning window AND no Bresenham line to the enemy is clear. Goals
## None/Retreat/Healing/Inquiring/Talking never execute a plan step (AiPlanPath returns false
## before any FindPath), so their steps - steering, avoidance walks, fleeing, corpse-eating,
## talking idles - are never judged. Within Normal/Move/Attack the type AI also steers between
## plan ticks, so the goal scope alone does not make every judged step a plan step. The record
## path therefore judges by plan execution (slice 2c): only steps taken from a fresh, valid
## AiPlanWalk whose start tile matches (plan_judgeable) are recorded, against the direction
## RandomWalk actually walked (plan_step, jitter included). The cost model below (distance
## field, mirror_step) remains as the grid model the engine's planner uses - unit-tested here -
## but steps without a fresh plan are not cost-judged: between plan ticks the engine steers,
## and steering is not pathfinding.
##
## Scope: non-own monsters outside Town with a valid target and a plan-capable goal. The hero's
## walk target is not known in the view (clicks become engine actions), so hero steps are not
## checked in this slice.
##
## P-0 planner replica (find_path_first_step): a line-for-line replica of the engine's FindPath
## (engine/path.cpp) over the snapshot the view already has - piece solidity grid, solid-object
## mask (closed doors/chests from the object list), occupancy (monster tiles + hero tile),
## planFrom and the row target. Engine rules followed exactly: step costs 2/3 (CheckEqual),
## heuristic 2*Manhattan, both-corner path_solid_pieces for diagonal steps (ears are piece
## solidity only, out-of-dungeon counts solid), the destination tile always enterable, the
## 300-node budget (sentinels included) and the 25-entry path cap (a 25-step path fails),
## uint8 f/g/h wrap, frontier insertion sorted by f at insert time with NO repositioning on
## cost updates, equal-f LIFO pop order, PathDirs expansion order, and SetCoords propagation.
## Known divergence limits of the observable snapshot: occupancy is the flip-fetch snapshot,
## not the plan tick (other monsters have moved meanwhile; a walking monster's future tile is
## not exposed, and a southward walker's old tile reads free); door and object state is the
## flip-fetch state (MonstCheckDoors may have opened a door between plan and flip); firewall /
## lightning-wall safety (IsTileSafe) is not exposed, treated as safe; grid-0 void tiles read
## blocked here while the engine treats in-bounds piece-0 as walkable (only off generated
## rooms). The planner record is scoped to non-jittered executions, where the stored walked
## direction equals the engine's planned first step; jittered executions are not
## planner-judged (the RandomWalk coin flips are unobservable in principle). It is further
## scoped to plans whose sighting snapshot provably equals the engine occupancy at the plan
## tick (sighting fetch in the first tick after the store - the tick counter increments at
## tick end - no higher-id monster flipped meanwhile, every near-route monster fetched in
## that fetch, no unknown zero-progress future near the route): tile-level replay proved a
## single flipped or missing occupant changes the outcome, so outside that scope the
## comparison would judge snapshot timing, not the planner. Signature: planmatch:dx:dy:len
## (first-step delta and found path length; direction alone has only 8 values).

const GRID_W := 112
const GRID_H := 112
const COST_ORTHO := 2  # CheckEqual, path.cpp
const COST_DIAG := 3
## 24 planned steps at the diagonal cost: the engine's planning horizon (MaxPathLength 25).
const MAX_ENGINE_DIST := 72

const DIRS8 := [
	Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
]


static func walkable_at(grid: PackedByteArray, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= GRID_W or y >= GRID_H or grid.size() < GRID_W * GRID_H:
		return false
	var v := grid[y * GRID_W + x]
	return v == 1 or v == 3


static func solid_piece_at(grid: PackedByteArray, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= GRID_W or y >= GRID_H or grid.size() < GRID_W * GRID_H:
		return true
	return grid[y * GRID_W + x] == 2


## True when the tile is blocked in the caller's occupancy mask (monster- or solid-object-
## occupied). An empty mask blocks nothing.
static func blocked_at(blocked: PackedByteArray, x: int, y: int) -> bool:
	if blocked.size() < GRID_W * GRID_H or x < 0 or y < 0 or x >= GRID_W or y >= GRID_H:
		return false
	return blocked[y * GRID_W + x] != 0


## IsRelativeMoveOK's corner rule (monster.cpp): the south-east tile must be non-solid for an
## east step, south-west for west, both northern diagonals for north, both southern for south;
## diagonal steps have no corner rule. Out-of-bounds counts as solid.
static func walk_corner_ok(grid: PackedByteArray, from: Vector2i, to: Vector2i) -> bool:
	var dx := to.x - from.x
	var dy := to.y - from.y
	if dx != 0 and dy != 0:
		return true
	if dx == 1 and dy == 0:
		return not solid_piece_at(grid, from.x + 1, from.y + 1)
	if dx == -1 and dy == 0:
		return not solid_piece_at(grid, from.x - 1, from.y + 1)
	if dx == 0 and dy == -1:
		return not solid_piece_at(grid, from.x + 1, from.y - 1) and not solid_piece_at(grid, from.x - 1, from.y - 1)
	if dx == 0 and dy == 1:
		return not solid_piece_at(grid, from.x - 1, from.y + 1) and not solid_piece_at(grid, from.x + 1, from.y + 1)
	return true


static func step_cost(from: Vector2i, to: Vector2i) -> int:
	return COST_DIAG if from.x != to.x and from.y != to.y else COST_ORTHO


## Can a monster step from `from` onto `to` under the walk model? The goal tile is always
## enterable; every other tile must be walkable in the grid, unblocked in the occupancy mask,
## and pass the walk corner rule.
static func edge_ok(grid: PackedByteArray, from: Vector2i, to: Vector2i, goal: Vector2i, blocked: PackedByteArray) -> bool:
	if to == goal:
		return true
	return walkable_at(grid, to.x, to.y) and not blocked_at(blocked, to.x, to.y) and walk_corner_ok(grid, from, to)


static func dist_at(field: PackedInt32Array, p: Vector2i) -> int:
	if p.x < 0 or p.y < 0 or p.x >= GRID_W or p.y >= GRID_H or field.size() < GRID_W * GRID_H:
		return -1
	return field[p.y * GRID_W + p.x]


## Cost distance from every tile to `goal` (-1 = unreachable under the walk model + mask), by
## Dial's algorithm (edge costs are only 2 and 3, so buckets indexed by distance are exact and
## deterministic). The goal seeds at 0 even when its own tile is blocked or not walkable.
static func distance_field(grid: PackedByteArray, goal: Vector2i, blocked: PackedByteArray = PackedByteArray()) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(GRID_W * GRID_H)
	for i in range(dist.size()):
		dist[i] = -1
	if goal.x < 0 or goal.y < 0 or goal.x >= GRID_W or goal.y >= GRID_H or grid.size() < GRID_W * GRID_H:
		return dist
	# Plain Arrays for the buckets: PackedInt32Array elements would copy-on-write on pop.
	var buckets: Array = [[goal.y * GRID_W + goal.x]]
	dist[goal.y * GRID_W + goal.x] = 0
	var cur := 0
	while cur < buckets.size():
		var bucket: Array = buckets[cur]
		if bucket.is_empty():
			cur += 1
			continue
		var idx: int = bucket.pop_back()
		if dist[idx] != cur:
			continue  # stale entry superseded by a cheaper path
		var cell := Vector2i(idx % GRID_W, idx / GRID_W)
		for d in DIRS8:
			var pred: Vector2i = cell + d  # predecessors of cell: edge pred -> cell, walked backwards
			if pred.x < 0 or pred.y < 0 or pred.x >= GRID_W or pred.y >= GRID_H:
				continue
			if not edge_ok(grid, pred, cell, goal, blocked):
				continue
			var nd := cur + step_cost(pred, cell)
			var pidx := pred.y * GRID_W + pred.x
			if dist[pidx] < 0 or nd < dist[pidx]:
				dist[pidx] = nd
				while buckets.size() <= nd:
					buckets.append([])
				buckets[nd].append(pidx)
	return dist


## The engine's LineClear (monster.cpp) over the mirror's availability (walkable in the grid and
## not blocked): Bresenham along the major axis, checking each stepped tile; the start tile is
## never checked and reaching the end tile counts as clear regardless of its occupancy, exactly
## as in the engine. True means the monster steers instead of pathfinding (see the header).
static func line_clear(grid: PackedByteArray, blocked: PackedByteArray, from: Vector2i, to: Vector2i) -> bool:
	var position := from
	var end_point := to
	var dx := end_point.x - position.x
	var dy := end_point.y - position.y
	var available := func(p: Vector2i) -> bool:
		return walkable_at(grid, p.x, p.y) and not blocked_at(blocked, p.x, p.y)
	if absi(dx) > absi(dy):
		if dx < 0:
			var tmp := position
			position = end_point
			end_point = tmp
			dx = -dx
			dy = -dy
		var d: int
		var yinc_d: int
		var dinc_d: int
		var dinc_h: int
		if dy > 0:
			d = 2 * dy - dx
			dinc_d = 2 * dy
			dinc_h = 2 * (dy - dx)
			yinc_d = 1
		else:
			d = 2 * dy + dx
			dinc_d = 2 * dy
			dinc_h = 2 * (dx + dy)
			yinc_d = -1
		var done := false
		while not done and position != end_point:
			if (d <= 0) != (yinc_d < 0):
				d += dinc_d
			else:
				d += dinc_h
				position.y += yinc_d
			position.x += 1
			done = position != from and not available.call(position)
	else:
		if dy < 0:
			var tmp := position
			position = end_point
			end_point = tmp
			dy = -dy
			dx = -dx
		var d2: int
		var xinc_d: int
		var dinc_d2: int
		var dinc_h2: int
		if dx > 0:
			d2 = 2 * dx - dy
			dinc_d2 = 2 * dx
			dinc_h2 = 2 * (dx - dy)
			xinc_d = 1
		else:
			d2 = 2 * dx + dy
			dinc_d2 = 2 * dx
			dinc_h2 = 2 * (dx + dy)
			xinc_d = -1
		var done2 := false
		while not done2 and position != end_point:
			if (d2 <= 0) != (xinc_d < 0):
				d2 += dinc_d2
			else:
				d2 += dinc_h2
				position.x += xinc_d
			position.y += 1
			done2 = position != from and not available.call(position)
	return position == end_point


## The mirror's expected result for one observed step from `from` to `to`, or {} when this slice
## does not judge the step: same-tile/non-adjacent observations are not steps (teleport,
## knockback, first sight, or a far monster only fetched once a second); steps starting
## unreachable in the mirror or beyond the engine's 24-step planning horizon are not
## pathfinding decisions; and steps with a clear line to the goal are steering (AiPlanPath never
## calls FindPath there), not planned steps.
static func mirror_step(grid: PackedByteArray, field: PackedInt32Array, from: Vector2i, to: Vector2i, goal: Vector2i, blocked: PackedByteArray = PackedByteArray()) -> Dictionary:
	if from == to or absi(to.x - from.x) > 1 or absi(to.y - from.y) > 1:
		return {}
	var d_from := dist_at(field, from)
	if d_from < 0 or d_from > MAX_ENGINE_DIST:
		return {}
	if line_clear(grid, blocked, from, goal):
		return {}
	var d_to := dist_at(field, to)
	var on_shortest := d_to >= 0 and d_to + step_cost(from, to) == d_from
	return {"on_shortest": on_shortest, "entered_walkable": walkable_at(grid, to.x, to.y)}


## The monster row's discrete engine tile (tile_x/tile_y, slice-2 read-only exposure). Falls
## back to the rounded interpolated position on rows from an older bridge without the keys, so
## tracking never regresses to blindness; with the keys present a step registers exactly when
## the engine tile changes, never mid-interpolation.
static func row_tile(m: Dictionary) -> Vector2i:
	if m.has("tile_x") and m.has("tile_y"):
		var tx := int(m["tile_x"])
		var ty := int(m["tile_y"])
		if tx >= 0 and ty >= 0:
			return Vector2i(tx, ty)
	return Vector2i(int(round(float(m.get("pos_x", 0.0)))), int(round(float(m.get("pos_y", 0.0)))))


## Whether the row carries a valid enemyPosition target (active monster with an enemy; see
## D1MonsterEntityData.hasTarget). Rows without the key (older bridge) report false: judging
## steps against an assumed hero goal was exactly the v1 semantics slice 2 replaces.
static func row_has_target(m: Dictionary) -> bool:
	return bool(m.get("has_target", false))


static func row_target(m: Dictionary) -> Vector2i:
	return Vector2i(int(m.get("target_x", -1)), int(m.get("target_y", -1)))


## MonsterGoal values (monster.h): None=0, Normal=1, Retreat=2, Healing=3, Move=4, Attack=5,
## Inquiring=6, Talking=7. AiPlanPath executes FindPath plans only for Normal/Move/Attack.
static func row_goal(m: Dictionary) -> int:
	return int(m.get("goal", 0))


static func is_plan_goal(goal: int) -> bool:
	return goal == 1 or goal == 4 or goal == 5


## Longest plan age (game ticks) still judged fresh. The discrete tile flips at walk
## animation end, so a plan step's age at its flip is exactly that monster's walk duration:
## frames x rate for the Walk graphic, at most 24 ticks across all monster types in
## monstdat.cpp (e.g. Blood Knight 8). 32 leaves fetch/next-plan lag slack while excluding
## leftover plans from earlier visits to the same tile (an oscillating monster returning to
## planFrom 59 ticks later must not be judged against the stale plan). Combined with the
## from-tile match and once-per-planTick identity in plan_judgeable.
const MAX_PLAN_AGE := 32


static func row_plan_valid(m: Dictionary) -> bool:
	return bool(m.get("plan_valid", false))


static func row_plan_from(m: Dictionary) -> Vector2i:
	return Vector2i(int(m.get("plan_from_x", -1)), int(m.get("plan_from_y", -1)))


static func row_plan_dir(m: Dictionary) -> Vector2i:
	return Vector2i(int(m.get("plan_dir_x", 0)), int(m.get("plan_dir_y", 0)))


static func row_plan_jitter(m: Dictionary) -> bool:
	return bool(m.get("plan_jitter", false))


static func row_plan_age(m: Dictionary) -> int:
	return int(m.get("plan_age", -1))


static func row_plan_tick(m: Dictionary) -> int:
	return int(m.get("plan_tick", -1))


static func row_tick_now(m: Dictionary) -> int:
	return int(m.get("tick_now", -1))


## Whether this row's last AiPlanWalk execution may judge the step starting at from_tile:
## a valid, fresh plan (age bound above) that started exactly on from_tile and has not been
## judged yet (planTick identity; last_plan_tick is the tick of the previously judged plan
## for this monster, -1 for none). Monsters take one step at a time (Walk only starts from
## Stand), so the first tile flip after a plan executes that plan's step; later flips without
## a new plan fail the identity or from-tile test and are not judged.
static func plan_judgeable(m: Dictionary, from_tile: Vector2i, last_plan_tick: int) -> bool:
	if not row_plan_valid(m):
		return false
	var age := row_plan_age(m)
	if age < 0 or age > MAX_PLAN_AGE:
		return false
	if row_plan_tick(m) == last_plan_tick:
		return false
	return row_plan_from(m) == from_tile


## The mirror's expected result for one observed step against the executed plan: the entered
## delta must equal the direction RandomWalk actually walked (jitter already applied by the
## engine and reported via plan_jitter, so jittered steps judge by the same rule - the walked
## direction, not the pre-jitter planned one). Callers gate with plan_judgeable first, so the
## step is known to have started on the plan tile. A non-unit observed delta is not one step
## (off-rect monsters are sampled at 1 Hz and can complete two walk animations between rows):
## {} - not judged, exactly like mirror_step's adjacency rule.
static func plan_step(from_tile: Vector2i, to_tile: Vector2i, plan_dir: Vector2i, plan_jitter: bool) -> Dictionary:
	var entered := to_tile - from_tile
	if maxi(absi(entered.x), absi(entered.y)) != 1:
		return {}
	return {"plan_match": entered == plan_dir, "jitter": plan_jitter}


## Whether a seen plan's walk was aborted before its tile flip: the monster is still on the
## plan start tile but its row mode is no longer a walk mode (MoveNorthwards=1,
## MoveSouthwards=2, MoveSideways=3 - monster.h MonsterMode). Damage interrupts a walk into
## HitRecovery (friendly Succubus arrows do this in crowds; the tile never flips, and a later
## steering step from the same tile must not be judged against the dead plan). A completed
## walk flips the tile in the same row that returns to Stand, so Stand ON planFrom means the
## walk ended without flipping - aborted.
static func walk_interrupted(seen_from: Vector2i, tile: Vector2i, mode: int) -> bool:
	return tile == seen_from and mode != 1 and mode != 2 and mode != 3


## Largest game-tick gap between the previous fetch of a monster and the flip fetch in which
## at most one tile flip can hide: with the south-start guard below, gap <= 1 means the two
## row snapshots are at most one engine tick apart, so between them only one walk can have
## flipped the tile (a second walk starts no earlier than the first one's flip tick and flips
## no earlier than the tick after). Monsters fetched at 1 Hz (off-rect, ~20-tick gaps) can
## complete two walk animations between rows - their composed flips are never judged.
const MAX_FETCH_GAP := 1


static func fetch_gap_ok(prev_fetch_tick: int, flip_fetch_tick: int) -> bool:
	if prev_fetch_tick < 0 or flip_fetch_tick < 0:
		return false
	return flip_fetch_tick - prev_fetch_tick <= MAX_FETCH_GAP


## MonsterMode walk variant (monster.h: MoveNorthwards=1, MoveSouthwards=2, MoveSideways=3)
## for a TILE delta, per the Walk() dispatch in monster.cpp - Direction names are screen
## directions, rotated 45 degrees against tile deltas: North(-1,-1), NorthEast(0,-1) and
## NorthWest(-1,0) walk northwards; East(1,-1) and West(-1,1) walk sideways; South(1,1),
## SouthWest(0,1) and SouthEast(1,0) walk southwards. Northward/sideways walks flip
## position.tile at animation END; southward walks flip it at walk START (WalkSouthwards).
static func walk_mode_for_dir(tile_delta: Vector2i) -> int:
	match tile_delta:
		Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0):
			return 1
		Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1):
			return 2
		Vector2i(1, -1), Vector2i(-1, 1):
			return 3
	return -1


## Whether the observed flip may be a composed two-step jump: a southward walk sets
## position.tile to its destination at walk START, while northward/sideways walks flip the
## tile only at animation end. When an end-flip step is immediately followed in the same
## engine tick by a southward walk, no row snapshot ever shows the intermediate tile: the
## mirror sees from-planFrom straight to the southward destination. At the flip fetch the row
## mode is then MoveSouthwards (2) while the plan step end-flips (its walk mode is not 2) -
## that flip is two steps, not the plan step, and is not judged. (A southward plan step
## itself is exempt: its own start-flip is the observed flip.)
static func south_start_ambiguous(row_mode: int, plan_dir: Vector2i) -> bool:
	return row_mode == 2 and walk_mode_for_dir(plan_dir) != 2


## Whether a tracked plan's walk has ended without an observed flip: the monster is back on
## plan_from in a mode other than the plan walk's own variant. The plan walk animates in
## exactly one walk mode; any other mode at plan_from means its animation ended (the flip
## landed intra-tick, composed with the next walk's start - see south_start_ambiguous - or
## the walk was aborted by damage/petrify into HitRecovery/other modes) and a later flip
## from plan_from is a steering step, never the plan step. Southward plan walks never
## satisfy this while animating: their tile already flipped at walk start (tile != plan_from).
static func walk_mode_mismatch(plan_dir: Vector2i, tile: Vector2i, plan_from: Vector2i, mode: int) -> bool:
	return tile == plan_from and mode != walk_mode_for_dir(plan_dir)


## Distinct-case signature for D1LogicAuthority.record under plan semantics.
static func signature_plan(entered: Vector2i, jitter: bool) -> String:
	return "plan:dx=%d:dy=%d:jit=%d" % [entered.x, entered.y, 1 if jitter else 0]


## Distinct-case signature for the P-0 planner record: the replica's first-step tile delta
## and the path length it found (the first-step direction alone has only 8 values; the path
## shape is the distinct-case dimension, as jitter is for the executed-step family).
static func signature_planmatch(first_delta: Vector2i, length: int) -> String:
	return "planmatch:dx=%d:dy=%d:len=%d" % [first_delta.x, first_delta.y, length]


## Monster types whose MonsterData flags include MFLAG_CAN_OPEN_DOOR (monstdat.cpp), by
## _monster_id: their IsTileWalkable ignores door objects (AiPlanPath opens doors before
## planning). All other types treat a closed door as a solid object.
const CAN_OPEN_DOOR_TYPES := [
	28, 34, 35, 36, 37, 42, 43, 44, 45, 50, 60, 61, 62, 63, 64, 65, 66, 67, 76, 77, 78, 79, 80,
	81, 82, 83, 84, 85, 86, 87, 88, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 116,
	125, 134, 137, 138, 139, 140,
]


static func can_open_door_type(monster_type: int) -> bool:
	return CAN_OPEN_DOOR_TYPES.has(monster_type)


const REPLICA_MAX_NODES := 300  # MaxPathNodes, engine/path.cpp (sentinels included)
const REPLICA_MAX_PATH := 25  # MaxPathLength: a found path of this length fails (returns 0)
const REPLICA_PATH_DIRS := [
	Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1),
	Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1),
]  # PathDirs order, engine/path.h


## path_solid_pieces (engine/path.cpp): a diagonal step needs BOTH corner-ear tiles of the
## destination non-solid (piece solidity only; outside the 112x112 dungeon counts solid).
## Cardinal steps always pass.
static func replica_solid_pieces(grid: PackedByteArray, a: Vector2i, b: Vector2i) -> bool:
	var d := b - a
	var ears: Array = []
	match d:
		Vector2i(-1, -1):
			ears = [Vector2i(0, 1), Vector2i(1, 0)]
		Vector2i(1, -1):
			ears = [Vector2i(0, 1), Vector2i(-1, 0)]
		Vector2i(1, 1):
			ears = [Vector2i(0, -1), Vector2i(-1, 0)]
		Vector2i(-1, 1):
			ears = [Vector2i(1, 0), Vector2i(0, -1)]
		_:
			return true
	for e: Vector2i in ears:
		var p: Vector2i = b + e
		if p.x < 0 or p.y < 0 or p.x >= GRID_W or p.y >= GRID_H:
			return false
		if solid_piece_at(grid, p.x, p.y):
			return false
	return true


static func _replica_cost(a: Vector2i, b: Vector2i) -> int:
	return 2 if a.x == b.x or a.y == b.y else 3


## Line-for-line replica of engine FindPath (engine/path.cpp) returning the FIRST step's tile
## delta: {"found": bool, "first": Vector2i, "length": int}. posOk mirrors AiPlanWalk's
## IsTileAccessible over the snapshot masks: walkable piece, no solid object, not occupied
## (the destination enters regardless, per GetPath). f/g/h wrap at uint8 exactly as the
## engine's PathNode fields; the frontier keeps insert-time order (cost updates never
## reposition a node), which is what makes equal-f tie-breaking come out identical.
static func find_path_first_step(grid: PackedByteArray, solid_objects: PackedByteArray, occupied: PackedByteArray, start: Vector2i, dest: Vector2i) -> Dictionary:
	var not_found := {"found": false, "first": Vector2i(0, 0), "length": 0}
	if grid.size() < GRID_W * GRID_H:
		return not_found
	if start.x < 0 or start.y < 0 or start.x >= GRID_W or start.y >= GRID_H:
		return not_found
	if dest.x < 0 or dest.y < 0 or dest.x >= GRID_W or dest.y >= GRID_H:
		return not_found
	var nx: Array = []
	var ny: Array = []
	var nparent: Array = []
	var nnext: Array = []
	var nchildren: Array = []
	var nf: Array = []
	var ng: Array = []
	var nh: Array = []
	var cur := [0]
	var new_step := func() -> int:
		if int(cur[0]) >= REPLICA_MAX_NODES:
			return -1
		var idx := int(cur[0])
		cur[0] = idx + 1
		nx.append(0)
		ny.append(0)
		nparent.append(-1)
		nnext.append(-1)
		nchildren.append([-1, -1, -1, -1, -1, -1, -1, -1])
		nf.append(0)
		ng.append(0)
		nh.append(0)
		return idx
	var frontier_sentinel: int = new_step.call()
	var visited_sentinel: int = new_step.call()
	new_step.call()  # start node index reserved after the sentinels, as in the engine (index 2)
	var start_idx := 2
	nx[start_idx] = start.x
	ny[start_idx] = start.y
	# Engine order: f is stored BEFORE h is assigned (both still 0), so f stays 0.
	nf[start_idx] = (int(nh[start_idx]) + int(ng[start_idx])) & 0xFF
	nh[start_idx] = (2 * (absi(start.x - dest.x) + absi(start.y - dest.y))) & 0xFF
	ng[start_idx] = 0
	nnext[frontier_sentinel] = start_idx
	var get_node1 := func(target: Vector2i) -> int:
		var r := int(nnext[frontier_sentinel])
		while r != -1:
			if Vector2i(int(nx[r]), int(ny[r])) == target:
				return r
			r = int(nnext[r])
		return -1
	var get_node2 := func(target: Vector2i) -> int:
		var r := int(nnext[visited_sentinel])
		while r != -1:
			if Vector2i(int(nx[r]), int(ny[r])) == target:
				return r
			r = int(nnext[r])
		return -1
	var next_node := func(front: int) -> void:
		if int(nnext[frontier_sentinel]) == -1:
			nnext[frontier_sentinel] = front
			return
		var current := frontier_sentinel
		var nxt := int(nnext[frontier_sentinel])
		var max_f := int(nf[front])
		while nxt != -1 and int(nf[nxt]) < max_f:
			current = nxt
			nxt = int(nnext[current])
		nnext[front] = nxt
		nnext[current] = front
	var get_next_path := func() -> int:
		var r := int(nnext[frontier_sentinel])
		if r == -1:
			return -1
		nnext[frontier_sentinel] = int(nnext[r])
		nnext[r] = int(nnext[visited_sentinel])
		nnext[visited_sentinel] = r
		return r
	var add_child := func(p: int, c: int) -> void:
		var slots: Array = nchildren[p]
		for i in range(8):
			if int(slots[i]) == -1:
				slots[i] = c
				return
	var set_coords := func(root: int) -> void:
		var stack: Array = [root]
		while not stack.is_empty():
			var old_idx: int = stack.pop_back()
			for child_v in nchildren[old_idx]:
				var child_idx := int(child_v)
				if child_idx == -1:
					break
				var old_pos := Vector2i(int(nx[old_idx]), int(ny[old_idx]))
				var child_pos := Vector2i(int(nx[child_idx]), int(ny[child_idx]))
				if int(ng[old_idx]) + _replica_cost(old_pos, child_pos) < int(ng[child_idx]) and replica_solid_pieces(grid, old_pos, child_pos):
					nparent[child_idx] = old_idx
					ng[child_idx] = (int(ng[old_idx]) + _replica_cost(old_pos, child_pos)) & 0xFF
					nf[child_idx] = (int(ng[child_idx]) + int(nh[child_idx])) & 0xFF
					stack.append(child_idx)
	var parent_path := func(path_index: int, candidate: Vector2i, destination: Vector2i) -> bool:
		var path_pos := Vector2i(int(nx[path_index]), int(ny[path_index]))
		var next_g := int(ng[path_index]) + _replica_cost(path_pos, candidate)
		var hit: int = get_node1.call(candidate)
		if hit != -1:
			add_child.call(path_index, hit)
			if next_g < int(ng[hit]) and replica_solid_pieces(grid, path_pos, candidate):
				nparent[hit] = path_index
				ng[hit] = next_g & 0xFF
				nf[hit] = (next_g + int(nh[hit])) & 0xFF
			return true
		hit = get_node2.call(candidate)
		if hit != -1:
			add_child.call(path_index, hit)
			if next_g < int(ng[hit]) and replica_solid_pieces(grid, path_pos, candidate):
				nparent[hit] = path_index
				ng[hit] = next_g & 0xFF
				nf[hit] = (next_g + int(nh[hit])) & 0xFF
				set_coords.call(hit)
			return true
		hit = new_step.call()
		if hit == -1:
			return false
		nparent[hit] = path_index
		ng[hit] = next_g & 0xFF
		nh[hit] = (2 * (absi(candidate.x - destination.x) + absi(candidate.y - destination.y))) & 0xFF
		nf[hit] = (next_g + int(nh[hit])) & 0xFF
		nx[hit] = candidate.x
		ny[hit] = candidate.y
		next_node.call(hit)
		add_child.call(path_index, hit)
		return true
	while true:
		var next_idx: int = get_next_path.call()
		if next_idx == -1:
			return not_found
		var node_pos := Vector2i(int(nx[next_idx]), int(ny[next_idx]))
		if node_pos == dest:
			var chain: Array = []
			var current := next_idx
			while int(nparent[current]) != -1:
				if chain.size() >= REPLICA_MAX_PATH:
					break
				var p := int(nparent[current])
				chain.append(Vector2i(int(nx[current]), int(ny[current])) - Vector2i(int(nx[p]), int(ny[p])))
				current = p
			if chain.size() >= REPLICA_MAX_PATH or chain.is_empty():
				return not_found
			return {"found": true, "first": chain[chain.size() - 1], "length": chain.size()}
		# GetPath expansion (engine/path.cpp): PathDirs order, destination always enterable.
		for dir: Vector2i in REPLICA_PATH_DIRS:
			var base := Vector2i(int(nx[next_idx]), int(ny[next_idx]))
			var tile: Vector2i = base + dir
			var ok: bool = walkable_at(grid, tile.x, tile.y) and not blocked_at(solid_objects, tile.x, tile.y) and not blocked_at(occupied, tile.x, tile.y)
			if (ok and replica_solid_pieces(grid, base, tile)) or (not ok and tile == dest):
				if not parent_path.call(next_idx, tile, dest):
					return not_found
	return not_found


## Distinct-case signature for D1LogicAuthority.record.
static func signature_step(from: Vector2i, to: Vector2i, dist_delta: int) -> String:
	return "step:dx=%d:dy=%d:dd=%d" % [to.x - from.x, to.y - from.y, dist_delta]
