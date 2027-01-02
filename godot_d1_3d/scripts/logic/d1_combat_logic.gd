class_name D1CombatLogic
extends RefCounted

## Native Godot shadow mirror of the engine's combat events (plan item P3-2).
## Pure and side-effect free: for each event the bridge reports (DiabloBridge.poll_combat_events)
## it computes what the event *should* say from the state tracked so far, and the caller compares
## that against the values the engine actually sent (D1LogicAuthority.record, AUTH_SHADOW).
## The C++ engine stays the source of truth; this mirror never decides or blocks anything.
##
## The arithmetic is post-roll but bit-exact: it works in the engine's raw 64ths, not display
## points. The bridge exposes the raw inputs read-only (P3-2 raw slice): the event's damage_raw
## (the damage exactly as applied, ApplyMonsterDamage / ApplyPlrDamage) and the event's
## target_hp_raw (the target's raw HP before the hit, read at the push site). The expected
## post-hit display HP is then the engine's own formula, max(0, (pre_raw - damage_raw) >> 6),
## remainder included. (Before the raw exposure the mirror chained display HP and fire hits
## mismatched by exactly +1 — the dropped remainder. Chaining raw HP from monster-row snapshots
## then mismatched by −1: ProcessMonsters regenerates monster HP every tick, so a snapshot is
## stale by the time the next hit lands. The event's own pre-hit value is immune to both; the
## tracked row state (hp_raw rows, get_player_hp_raw) remains only as the fallback pre-hit source
## when an event carries no target_hp_raw, and for the death expectation, which chains the raw
## post-hit value of the last hit. Trade-off, recorded honestly: the per-hit check re-derives the
## engine's arithmetic from its reported raw inputs; regeneration between hits is engine-internal
## and intentionally not modelled. No tolerance anywhere.)
## Predicting the damage roll itself (RNG-stream sync, like d1_rng.gd) remains a later slice.

## D1CombatEventType (DevilutionX/Source/engine/render_bridge.hpp).
const EV_DAMAGE_TO_MONSTER := 1
const EV_DAMAGE_TO_PLAYER := 2
const EV_MONSTER_DEATH := 3
const EV_PLAYER_DEATH := 4
const EV_PLAYER_BLOCK := 5
const EV_COMBAT_MISS := 6
const EV_PLAYER_LEVEL_UP := 7

## Mirror state: RAW (64ths) HP by monster id (seeded/refreshed by the view from monster rows,
## chained by the mirror between refreshes), the hero's raw HP (-1 = unknown), the hero's level
## (-1 = unknown) and the exp gained since the last level-up the mirror accepted.
static func new_state() -> Dictionary:
	return {"hp_raw": {}, "player_hp_raw": -1, "level": -1, "exp_since_level": 0, "exp_known": false}


static func classify(ev: Dictionary) -> String:
	match int(ev.get("type", 0)):
		EV_DAMAGE_TO_MONSTER:
			return "monster_crit" if bool(ev.get("is_crit", false)) else "monster_hit"
		EV_DAMAGE_TO_PLAYER:
			return "player_hit"
		EV_MONSTER_DEATH:
			return "monster_death"
		EV_PLAYER_DEATH:
			return "player_death"
		EV_PLAYER_BLOCK:
			return "player_block"
		EV_COMBAT_MISS:
			return "combat_miss"
		EV_PLAYER_LEVEL_UP:
			return "player_level_up"
	return "unknown"


## Distinct-case signature for D1LogicAuthority.record (a check only counts as evidence when
## the case differs), so repeated identical hits do not inflate the evidence on their own.
static func signature(ev: Dictionary) -> String:
	match int(ev.get("type", 0)):
		EV_DAMAGE_TO_MONSTER:
			return "hit_monster:dt=%d:crit=%d" % [int(ev.get("damage_type", 0)), 1 if bool(ev.get("is_crit", false)) else 0]
		EV_DAMAGE_TO_PLAYER:
			return "hit_player:dt=%d" % int(ev.get("damage_type", 0))
		EV_MONSTER_DEATH:
			return "monster_death:exp=%d" % int(ev.get("exp_gained", 0))
		EV_PLAYER_DEATH:
			return "player_death"
		EV_PLAYER_BLOCK:
			return "player_block"
		EV_COMBAT_MISS:
			return "combat_miss"
		EV_PLAYER_LEVEL_UP:
			return "player_level_up:%d" % int(ev.get("new_level", 0))
	return "unknown:%d" % int(ev.get("type", 0))


## Post-hit display HP from raw values, the engine's own formula (ApplyMonsterDamage /
## ApplyPlrDamage): max(0, (pre_raw - damage_raw) >> 6). A negative shift result clamps to 0.
static func post_damage_display(pre_raw: int, damage_raw: int) -> int:
	if pre_raw < 0:
		return -1
	return maxi(0, (pre_raw - damage_raw) >> 6)


## Field consistency of one event against what its push site guarantees: a landed hit deals
## >= 1 display damage and reports HP within [0, max]; a miss/block deals none; a death reports 0 HP
## (and monsters report the exp they are worth); a crit flag only rides on damage to a monster
## (isCrit is read out by ApplyMonsterDamage alone); a level-up reports a level >= 1.
static func consistent(ev: Dictionary) -> bool:
	var damage := int(ev.get("damage", 0))
	var target_hp := int(ev.get("target_hp", 0))
	var target_max := int(ev.get("target_max_hp", 0))
	match int(ev.get("type", 0)):
		EV_DAMAGE_TO_MONSTER:
			return damage >= 1 and target_max >= 1 and target_hp >= 0 and target_hp <= target_max
		EV_DAMAGE_TO_PLAYER:
			return damage >= 1 and target_max >= 1 and target_hp >= 0 and target_hp <= target_max \
				and not bool(ev.get("is_crit", false))
		EV_MONSTER_DEATH:
			return target_hp == 0 and damage == 0 and int(ev.get("exp_gained", 0)) >= 0 \
				and not bool(ev.get("is_crit", false))
		EV_PLAYER_DEATH:
			return target_hp == 0
		EV_PLAYER_BLOCK, EV_COMBAT_MISS:
			return damage == 0 and not bool(ev.get("is_crit", false))
		EV_PLAYER_LEVEL_UP:
			return int(ev.get("new_level", 0)) >= 1 and not bool(ev.get("is_crit", false))
	return false


## The mirror's expected result for one event, updating the tracked raw state in place.
## Returns {} when there is nothing to compare yet: a monster (or the hero) whose raw HP the
## mirror has neither from the event nor from a row/getter refresh cannot be predicted — the raw
## remainder is not recoverable from the display event alone, so the mirror waits for the next
## refresh instead of seeding a guess. The caller records the returned dict against the raw event fields with
## D1LogicAuthority.record("combat", ...).
static func mirror_event(ev: Dictionary, state: Dictionary) -> Dictionary:
	var hp_raw: Dictionary = state["hp_raw"]
	var target_id := int(ev.get("target_id", -1))
	var damage := int(ev.get("damage", 0))
	var damage_raw := int(ev.get("damage_raw", 0))
	# The event's own pre-hit raw HP wins when present (regen-proof, see the header); the tracked
	# snapshot is only the fallback for events without it.
	var pre_event := int(ev.get("target_hp_raw", -1))
	match int(ev.get("type", 0)):
		EV_DAMAGE_TO_MONSTER:
			var pre := pre_event if pre_event >= 0 else int(hp_raw.get(target_id, -1))
			if pre < 0:
				return {}
			var expected := post_damage_display(pre, damage_raw)
			hp_raw[target_id] = pre - damage_raw
			return {"target_hp": expected, "damage": damage, "damage_raw": damage_raw,
				"is_crit": bool(ev.get("is_crit", false)),
				"damage_type": int(ev.get("damage_type", 0)),
				"consistent": consistent(ev)}
		EV_DAMAGE_TO_PLAYER:
			var pre_p := pre_event if pre_event >= 0 else int(state.get("player_hp_raw", -1))
			if pre_p < 0:
				return {}
			var expected_p := post_damage_display(pre_p, damage_raw)
			state["player_hp_raw"] = pre_p - damage_raw
			return {"target_hp": expected_p, "damage": damage, "damage_raw": damage_raw,
				"is_crit": bool(ev.get("is_crit", false)),
				"damage_type": int(ev.get("damage_type", 0)),
				"consistent": consistent(ev)}
		EV_MONSTER_DEATH:
			state["exp_since_level"] = int(state.get("exp_since_level", 0)) + int(ev.get("exp_gained", 0))
			state["exp_known"] = true
			# The mirror only expects death once its tracked raw HP ran out: the engine kills when
			# (hitPoints - damage) >> 6 <= 0, i.e. tracked raw below 64 after the lethal hit. A
			# death out of a tracked raw >= 64 is a real divergence (or a stale track), so it must
			# record as one instead of echoing the engine's 0. An untracked monster expects the
			# definitional 0.
			var tracked := int(hp_raw.get(target_id, -1))
			hp_raw.erase(target_id)
			var expected_death := 0
			if tracked >= 64:
				expected_death = tracked >> 6
			return {"target_hp": expected_death,
				"exp_gained": int(ev.get("exp_gained", 0)),
				"consistent": consistent(ev)}
		EV_PLAYER_DEATH:
			state["player_hp_raw"] = 0
			return {"target_hp": 0, "consistent": consistent(ev)}
		EV_PLAYER_BLOCK, EV_COMBAT_MISS:
			return {"damage": 0, "consistent": consistent(ev)}
		EV_PLAYER_LEVEL_UP:
			var prev_level := int(state.get("level", -1))
			if prev_level < 0:
				state["level"] = int(ev.get("new_level", 0))
				state["exp_since_level"] = 0
				state["exp_known"] = false
				return {}
			var expected_level := prev_level + 1
			state["level"] = expected_level
			# A level-up is only reachable through exp gained since the last one; with the
			# exp chain known, a level-up arriving on zero gained exp cannot check out.
			var exp_ok := not bool(state.get("exp_known", false)) or int(state.get("exp_since_level", 0)) > 0
			state["exp_since_level"] = 0
			return {"new_level": expected_level,
				"consistent": consistent(ev) and exp_ok}
	return {"consistent": false}
