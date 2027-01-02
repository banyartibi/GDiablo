extends SceneTree

## Engine-free checks for the P3-2 shadow combat mirror (D1CombatLogic), in raw 64ths: the mirror
## chains raw HP (monster rows carry hp_raw, events carry damage_raw) and must reproduce the
## engine's post-hit display HP bit-exactly, remainder included. The fire +1 cases that stopped
## the pre-raw soak (96 checks, 21 mismatches, all native = cpp + 1 on damage_type=1) are pinned
## here: seeded with the same raw values a fire hit produces, the mirror now expects the engine's
## number, not the display-rounded one. Damage-roll prediction is slice 2, not here.
## Run: tools/godot4/godot4 --headless --path godot_d1_3d --script res://test_combat_mirror.gd

const CL := preload("res://scripts/logic/d1_combat_logic.gd")
const Authority := preload("res://scripts/logic/d1_logic_authority.gd")

var failures := 0
var records := 0


func check(label: String, got, want) -> void:
	if got == want:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label, "  got=", got, " want=", want)


func ev(type: int, target_id: int, extra: Dictionary = {}) -> Dictionary:
	var e := {"type": type, "source_id": 0, "target_id": target_id, "damage": 0, "damage_raw": 0,
		"target_hp_raw": -1, "target_hp": 0, "target_max_hp": 80, "damage_type": 0, "is_crit": false,
		"exp_gained": 0, "new_level": 0}
	e.merge(extra, true)
	return e


## The engine side, read straight off the raw fields (the same independent reading the view's
## drain builds; the exp-chain condition below is mirror-side only, by design).
func engine_result(e: Dictionary) -> Dictionary:
	var damage := int(e.get("damage", 0))
	var target_hp := int(e.get("target_hp", 0))
	var target_max := int(e.get("target_max_hp", 0))
	var crit := bool(e.get("is_crit", false))
	var ok := false
	match int(e.get("type", 0)):
		1, 2:
			ok = damage >= 1 and target_max >= 1 and target_hp >= 0 and target_hp <= target_max \
				and (int(e.get("type", 0)) == 1 or not crit)
		3:
			ok = target_hp == 0 and damage == 0 and int(e.get("exp_gained", 0)) >= 0 and not crit
		4:
			ok = target_hp == 0
		5, 6:
			ok = damage == 0 and not crit
		7:
			ok = int(e.get("new_level", 0)) >= 1 and not crit
	return {"target_hp": target_hp, "damage": damage, "damage_raw": int(e.get("damage_raw", 0)),
		"target_hp_raw": int(e.get("target_hp_raw", -1)),
		"is_crit": crit, "damage_type": int(e.get("damage_type", 0)),
		"exp_gained": int(e.get("exp_gained", 0)), "new_level": int(e.get("new_level", 0)),
		"consistent": ok}


## Feed one event through mirror + record. Returns [recorded, ok, native]; recorded=false is the
## untracked case (nothing to compare yet), which must not count as a check.
func feed(auth, state: Dictionary, e: Dictionary) -> Array:
	var native: Dictionary = CL.mirror_event(e, state)
	if native.is_empty():
		return [false, true, native]
	records += 1
	var ok: bool = auth.record("combat", native, engine_result(e), CL.signature(e),
		{"target_id": int(e.get("target_id", -1)), "type": int(e.get("type", 0))})
	return [true, ok, native]


func _init() -> void:
	var auth = Authority.new()
	auth.set_validation_enabled(true)
	var state: Dictionary = CL.new_state()

	# Registration: combat starts in AUTH_SHADOW like every other subsystem.
	check("combat registered AUTH_SHADOW", auth.get_authority("combat"), Authority.AUTH_SHADOW)
	check("report carries combat", auth.report().has("combat"), true)

	# Classification of every event type, crit split out on damage-to-monster only.
	check("classify crit", CL.classify(ev(1, 7, {"is_crit": true, "damage": 3})), "monster_crit")
	check("classify hit", CL.classify(ev(1, 7, {"damage": 3})), "monster_hit")
	check("classify player hit", CL.classify(ev(2, 0, {"damage": 3})), "player_hit")
	check("classify death", CL.classify(ev(3, 7)), "monster_death")
	check("classify player death", CL.classify(ev(4, 0)), "player_death")
	check("classify block", CL.classify(ev(5, 0)), "player_block")
	check("classify miss", CL.classify(ev(6, 7)), "combat_miss")
	check("classify level up", CL.classify(ev(7, 0, {"new_level": 2})), "player_level_up")
	check("classify unknown", CL.classify(ev(99, 7)), "unknown")
	check("signature crit differs", CL.signature(ev(1, 7, {"is_crit": true})) != CL.signature(ev(1, 7)), true)

	# Raw post-hit display HP: the engine formula max(0, (pre_raw - damage_raw) >> 6).
	# The reproduced fire case: pre display 100 with raw remainder 10 (6410), raw damage 84
	# (display 1, remainder 20 > 10) -> display post 98, where display arithmetic said 99.
	check("fire remainder case", CL.post_damage_display(6410, 84), 98)
	check("whole-point damage", CL.post_damage_display(6400, 64), 99)
	check("two whole points", CL.post_damage_display(320, 128), 3)
	check("overkill clamps at 0", CL.post_damage_display(100, 5000), 0)
	check("unknown pre", CL.post_damage_display(-1, 5), -1)

	# Monster hits chain in raw: seeded as a refreshed monster row would seed it (100 display
	# with remainder 10), across the remainder boundary, a crit, and an overkill.
	state["hp_raw"][7] = 6410
	var r1: Array = feed(auth, state, ev(1, 7, {"damage": 1, "damage_raw": 84, "target_hp": 98, "target_max_hp": 100, "damage_type": 1}))
	check("fire hit recorded", r1[0], true)
	check("fire hit ok", r1[1], true)
	check("fire hit native post", r1[2].get("target_hp"), 98)
	check("fire hit tracked raw", state["hp_raw"][7], 6326)
	var r2: Array = feed(auth, state, ev(1, 7, {"damage": 1, "damage_raw": 65, "target_hp": 97, "target_max_hp": 100, "damage_type": 1}))
	check("chained fire hit ok", r2[1], true)
	check("chained tracked raw", state["hp_raw"][7], 6261)
	var r3: Array = feed(auth, state, ev(1, 7, {"damage": 8, "damage_raw": 512, "target_hp": 89, "target_max_hp": 100, "is_crit": true}))
	check("crit hit ok", r3[1], true)
	check("crit tracked raw", state["hp_raw"][7], 5749)
	var r4: Array = feed(auth, state, ev(1, 7, {"damage": 999, "damage_raw": 99999, "target_hp": 0, "target_max_hp": 100}))
	check("overkill ok", r4[1], true)
	check("overkill tracked raw negative", state["hp_raw"][7], 5749 - 99999)

	# Monster death after the lethal hit: tracked raw is below 64, so 0 is expected; exp lands
	# in the chain and the id leaves the track.
	var rd: Array = feed(auth, state, ev(3, 7, {"exp_gained": 35}))
	check("death ok", rd[1], true)
	check("death exp accumulated", state["exp_since_level"], 35)
	check("death untracks id", state["hp_raw"].has(7), false)

	# Mismatch: a death out of a tracked raw >= 64 cannot be the mirror's expectation.
	state["hp_raw"][9] = 44 << 6
	var rm: Array = feed(auth, state, ev(3, 9, {"exp_gained": 10}))
	check("early death recorded", rm[0], true)
	check("early death mismatches", rm[1], false)
	check("early death native alive", rm[2].get("target_hp"), 44)

	# An untracked monster's hit records nothing and seeds nothing (the raw remainder is not in
	# the display event); once a row refresh seeds the raw HP, the next hit compares.
	var checks_before := int(auth.report()["combat"]["checks"])
	var seed1: Array = feed(auth, state, ev(1, 11, {"damage": 9, "damage_raw": 576, "target_hp": 71}))
	check("untracked hit not recorded", seed1[0], false)
	check("skipping is not a check", int(auth.report()["combat"]["checks"]), checks_before)
	check("no raw seed from display event", state["hp_raw"].has(11), false)
	state["hp_raw"][11] = (80 << 6) + 5
	var seed2: Array = feed(auth, state, ev(1, 11, {"damage": 9, "damage_raw": 625, "target_hp": 70}))
	check("hit after row seed ok", seed2[1], true)
	check("row-seeded tracked raw", state["hp_raw"][11], (80 << 6) + 5 - 625)

	# Mismatch: the engine's post-hit HP disagrees with the raw formula.
	state["hp_raw"][12] = 50 << 6
	var rw: Array = feed(auth, state, ev(1, 12, {"damage": 12, "damage_raw": 768, "target_hp": 20}))
	check("wrong post hp mismatches", rw[1], false)
	check("wrong post hp native", rw[2].get("target_hp"), 38)

	# The event's own pre-hit raw HP (target_hp_raw) wins over a stale tracked snapshot: monster
	# regeneration between the row fetch and the hit must not bend the comparison. Tracked says
	# 6000, the event says the true pre-hit raw was 6415; the expectation follows the event.
	state["hp_raw"][21] = 6000
	var evp1: Array = feed(auth, state, ev(1, 21, {"damage": 2, "damage_raw": 134, "target_hp_raw": 6415, "target_hp": 98, "target_max_hp": 100, "damage_type": 1}))
	check("event-pre hit recorded despite stale track", evp1[0], true)
	check("event-pre hit ok", evp1[1], true)
	check("event-pre native from event pre", evp1[2].get("target_hp"), 98)
	check("event-pre tracked chain", state["hp_raw"][21], 6415 - 134)
	# And the check still bites with an event pre: regeneration lifted the true pre-hit raw by 15
	# over the tracked chain, the mirror follows the event, and a wrong engine post still records.
	var evp2: Array = feed(auth, state, ev(1, 21, {"damage": 2, "damage_raw": 134, "target_hp_raw": 6296, "target_hp": 99, "target_max_hp": 100, "damage_type": 1}))
	check("event-pre wrong post mismatches", evp2[1], false)
	check("event-pre wrong post native", evp2[2].get("target_hp"), 96)

	# A miss deals no damage and carries no crit.
	var rmiss: Array = feed(auth, state, ev(6, 7))
	check("miss ok", rmiss[1], true)
	check("miss native damage", rmiss[2].get("damage"), 0)

	# Hero damage chains in raw the same way (resynced from get_player_hp_raw in the view);
	# a crit flag on a hero hit is inconsistent on both sides.
	var pstate: Dictionary = CL.new_state()
	var pseed: Array = feed(auth, pstate, ev(2, 0, {"damage": 5, "damage_raw": 320, "target_hp": 75, "target_max_hp": 100}))
	check("hero untracked hit not recorded", pseed[0], false)
	check("hero not seeded from display", pstate["player_hp_raw"], -1)
	pstate["player_hp_raw"] = (80 << 6) + 20
	var pcrit_ev := ev(2, 0, {"damage": 5, "damage_raw": 320, "target_hp": 75, "target_max_hp": 100, "is_crit": true})
	check("crit on hero hit inconsistent", CL.consistent(pcrit_ev), false)
	var pcrit: Array = feed(auth, pstate, pcrit_ev)
	check("crit-flag hero hit recorded", pcrit[0], true)
	check("crit-flag native inconsistent", pcrit[2].get("consistent"), false)
	var ph1: Array = feed(auth, pstate, ev(2, 0, {"damage": 25, "damage_raw": 1600, "target_hp": 50, "target_max_hp": 100}))
	check("hero hit ok", ph1[1], true)
	check("hero tracked raw", pstate["player_hp_raw"], (80 << 6) + 20 - 320 - 1600)
	var ph2: Array = feed(auth, pstate, ev(2, 0, {"damage": 5, "damage_raw": 321, "target_hp": 45, "target_max_hp": 100}))
	check("hero chain ok", ph2[1], true)

	# Exp/level delta chain: first level-up seeds, a death feeds exp, the next level-up must be
	# exactly prev+1 and must have exp behind it.
	var lseed: Array = feed(auth, state, ev(7, 0, {"new_level": 4}))
	check("first level-up seeds", lseed[0], false)
	check("level seeded", state["level"], 4)
	var ldeath: Array = feed(auth, state, ev(3, 13, {"exp_gained": 20}))
	check("exp death ok", ldeath[1], true)
	check("exp since level", state["exp_since_level"], 20)
	var lu1: Array = feed(auth, state, ev(7, 0, {"new_level": 5}))
	check("level-up ok", lu1[1], true)
	check("level-up native", lu1[2].get("new_level"), 5)
	check("exp reset after level-up", state["exp_since_level"], 0)
	# A level-up with no exp gained since the last one fails the mirror's exp condition while
	# the raw fields alone still look fine: a recorded mismatch.
	var lu2: Array = feed(auth, state, ev(7, 0, {"new_level": 6}))
	check("level-up without exp mismatches", lu2[1], false)
	check("no-exp native inconsistent", lu2[2].get("consistent"), false)
	# A skipped level mismatches on the number itself.
	var lu3: Array = feed(auth, state, ev(7, 0, {"new_level": 8}))
	check("skipped level mismatches", lu3[1], false)
	check("skipped level native", lu3[2].get("new_level"), 7)

	# Block and an unknown future type still record (unknown is inconsistent on both sides).
	var rblock: Array = feed(auth, state, ev(5, 0))
	check("block ok", rblock[1], true)
	var runk: Array = feed(auth, state, ev(99, 7))
	check("unknown recorded", runk[0], true)
	check("unknown consistent both sides", [runk[2].get("consistent"), engine_result(ev(99, 7))["consistent"]], [false, false])

	# Counters: every recorded event above once; the mismatches are the early death, the wrong
	# post HP, the no-exp level-up and the skipped level.
	var report: Dictionary = auth.report()["combat"]
	check("combat checks", report["checks"], records)
	check("combat checks pinned", report["checks"], 20)
	check("combat mismatches", report["mismatches"], 5)
	check("combat distinct", report["distinct"], 13)
	check("mismatch log carries context", auth.log.size() >= 4 and auth.log[0].has("context"), true)

	print("test_combat_mirror: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
