extends SceneTree

## Proves the AUTH_NATIVE handover is real: the HUD's behaviour must depend on the authority mode,
## and the optimistic value must come from the native mirror, not from the engine.

const HudRootScript = preload("res://scripts/ui/hud_root.gd")   # R-5: the orbs live in the new HUD
const AuthorityScript = preload("res://scripts/logic/d1_logic_authority.gd")

var failures := 0


func check(name: String, got, want) -> void:
	if got == want:
		print("PASS  %s" % name)
	else:
		failures += 1
		print("FAIL  %s  got=%s want=%s" % [name, got, want])


class MockBridge extends RefCounted:
	var seq := 7

	func get_player_hp() -> int: return 50
	func get_player_max_hp() -> int: return 100
	func get_player_mana() -> int: return 20
	func get_player_max_mana() -> int: return 60
	func get_player_hp_raw() -> int: return 50 * 64
	func get_player_max_hp_raw() -> int: return 100 * 64
	func get_player_mana_raw() -> int: return 20 * 64
	func get_player_max_mana_raw() -> int: return 60 * 64
	func get_player_item_flags() -> int: return 0
	func get_player_class() -> int: return 1
	func get_last_action_seq() -> int: return seq
	func get_last_action_rng_seed() -> int: return 12345
	func get_rng_seed() -> int: return 12345
	func is_hellfire() -> bool: return false


class MockHud extends Node:
	var calls := []

	func _ready() -> void:
		add_to_group("d1de_hud")

	func apply_optimistic_item_delta(hp: int, mana: int, seq: int) -> void:
		calls.append([hp, mana, seq])


func _init() -> void:
	var bridge = MockBridge.new()

	# --- 1. the HUD applies the offset only while the engine action is still queued ---
	var hud = HudRootScript.new()
	hud.set_bridge(bridge)
	hud.apply_optimistic_item_delta(30, 0, 7)
	hud.model.poll()
	check("HUD shows predicted value while action queued", hud.bar.life_orb.value_label.text, "80 / 100")
	bridge.seq = 8  # engine drained the action; its own value now contains the change
	hud.model.poll()
	check("HUD drops offset once engine caught up", hud.bar.life_orb.value_label.text, "50 / 100")
	hud.apply_optimistic_item_delta(0, 0, 8)
	check("zero delta pushes nothing", hud.model._optimistic.is_empty(), true)

	# --- 2. an item use only drives the HUD when the subsystem is AUTH_NATIVE (R-5: the inventory's
	# right-click goes through hud_root.use_inventory_item -> _shadow_use, the same path as the belt) ---
	var auth = AuthorityScript.new()
	hud.logic_authority = auth
	var potion = {"misc_id": 2, "can_use": true}  # Potion of Full Healing

	auth.set_authority("inventory_item_use", auth.AUTH_SHADOW)
	hud.model._optimistic = {}
	hud._shadow_use(potion)
	check("shadow mode does not drive the HUD", hud.model._optimistic.is_empty(), true)

	auth.set_authority("inventory_item_use", auth.AUTH_NATIVE)
	hud._pending_prediction = {}
	hud._shadow_use(potion)
	check("native mode drives the HUD", hud.model._optimistic.is_empty(), false)
	if not hud.model._optimistic.is_empty():
		check("predicted hp delta", int(hud.model._optimistic.hp) > 0, true)
		check("offset tagged with the push sequence", int(hud.model._optimistic.seq), bridge.seq)

	if failures > 0:
		print("--------------------------------------------------")
		print("%d FAILURES" % failures)
		quit(1)
	else:
		print("ALL NATIVE CONSUMER TESTS PASS.")
		quit(0)
