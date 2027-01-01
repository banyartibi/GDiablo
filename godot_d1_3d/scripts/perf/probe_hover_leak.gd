extends SceneTree

# R-9 probe (plan 2026-12-07-r9-remake-playtest-fixes, Task 1): the hidden vanilla panel's hover strings
# must not leak into the hover-info export. Run through scripts/probe_hover_leak.sh (engine libraries,
# save backup/restore, xvfb).
#
# The leak: CheckPanelInfo (control.cpp) fills InfoString with the PanBtnStr values while the mouse is
# over the engine's main-panel rect, which is never shown, and render_bridge.cpp exports it as hover info,
# which the tooltip draws over the picture. No panel string may be exported, in either look.
# The sweep drives the engine directly (bridge.send_input, engine coords) - no view or camera math.
# Town is enough: the leak does not depend on the level.

const PANEL_STRINGS := ["Character Information", "Quests log", "Automap", "Main Menu", "Inventory",
	"Spell book", "Send Message", "Player friendly", "Player attack", "Select current spell button"]

var ctrl = null
var bridge = null
var fails := 0

func _initialize() -> void:
	ctrl = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(ctrl)
	_run.call_deferred()

func _ok(label: String, cond: bool) -> void:
	print("[HOVER] %s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		fails += 1

func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < t:
		await process_frame

func _launch(idx: int) -> bool:
	for attempt in range(6):
		if bridge.is_game_running():
			return true
		bridge.menu_select_single_player()
		await _wait(1.2)
		bridge.launch_hero_game(idx, 0, true)
		for i in range(40):
			await _wait(0.1)
			if bridge.is_game_running():
				return true
	return bridge.is_game_running()

# Sweep the engine's hidden main-panel strip (the bottom of the engine frame) and collect every
# exported hover name that is a panel-button string, plus any "Hotkey:" stats line.
func _sweep() -> Dictionary:
	var leaked: Array = []
	var hotkey_stats := 0
	var points := 0
	var w: int = bridge.get_frame_width()
	var h: int = bridge.get_frame_height()
	for yy in range(int(h * 0.6), h, maxi(1, h / 32)):
		for xx in range(w / 10, w * 9 / 10, maxi(1, w / 16)):
			bridge.send_input(1, 0, 0, xx, yy)
			points += 1
			await _wait(0.06)
			if not bridge.has_hover_item():
				continue
			var info: Dictionary = bridge.get_hover_item_info()
			var nm := str(info.get("name", ""))
			if nm in PANEL_STRINGS and not leaked.has(nm):
				leaked.append(nm)
			if str(info.get("stats", "")).begins_with("Hotkey:"):
				hotkey_stats += 1
	leaked.sort()
	return {"points": points, "leaked": leaked, "hotkeys": hotkey_stats}

func _run() -> void:
	var idx := int(OS.get_environment("PROBE_SAVE")) if OS.get_environment("PROBE_SAVE") != "" else 1
	bridge = ctrl.diablo_bridge
	if not await _launch(idx):
		_ok("save %d starts" % idx, false)
		quit(1)
		return
	# A held item or an open spellbook short-circuits the cursor update before the panel check
	# (cursor.cpp); the sweep then proves nothing. Drop a held item if the save carries one.
	if bridge.has_method("has_held_item") and bridge.has_held_item():
		bridge.drop_held_item()
		await _wait(0.5)

	# The engine's own panel is never shown, so nothing of its strings may be exported, in either look.
	for look in ["Definitive", "Legacy", "Definitive again"]:
		await _wait(2.0)
		var r := await _sweep()
		_ok("%s: %d points swept, leaked: %s, hotkey lines: %d" % [look, r["points"], r["leaked"], r["hotkeys"]],
			(r["leaked"] as Array).is_empty() and int(r["hotkeys"]) == 0)
		ctrl.toggle_graphics_style()

	print("[HOVER] %s" % ["FAIL" if fails > 0 else "PASS"])
	quit(1 if fails > 0 else 0)