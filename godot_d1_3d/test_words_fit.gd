extends SceneTree

# Plan item 137: the words of every language in the places made for the English ones. Engine-free. The panels of the PC keep
# their width whatever their labels say; on the phone a text gets smaller to fit its place, and must stay large enough to read.

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const ModalRoot = preload("res://scripts/ui/modal_root.gd")
const GameLanguage = preload("res://scripts/ui/game_language.gd")
const QuestPanel = preload("res://scripts/ui/panels/quest_panel.gd")
const FULL_HD := Vector2(1920, 1080)

const HERO := {"name": "WWWWWWWWWWWWWWW", "class": 6, "level": 50, "gold": 9999999, "exp": 1583495809, "next_exp": 1583495809, "stat_pts": 145, "dmg_min": 100, "dmg_max": 200, "to_hit": 100,
	"armor": 200, "res_magic": 75, "res_fire": 75, "res_lightning": 75, "hp": 1333, "max_hp": 1333, "mana": 1333, "max_mana": 1333}

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	var modal := ModalRoot.new()
	root.add_child(modal)
	modal.visible = true
	modal.set_anchors_preset(Control.PRESET_TOP_LEFT)
	modal.size = FULL_HD
	await process_frame
	hud.set_process(false)          # it would hide the panels: no game runs here
	var panels := {"character": hud.character_panel, "bag": hud.inventory_panel, "stash": hud.stash_panel, "quests": hud.quest_panel, "options": modal.options_panel, "gold": modal.gold_dialog_panel}
	var wide := {}
	for code: String in ["en"] + GameLanguage.CODES:
		GameLanguage.use(code)
		hud.visible = true
		_fill(panels)
		for n in 3:
			hud.bar.layout_for(FULL_HD)
			hud._layout_panels(FULL_HD)
			await process_frame
		if code == "en":
			_check(panels.values().all(func(p): return p.is_visible_in_tree()), "all of them are on the screen: %s" % [panels.keys().map(func(n): return [n, panels[n].visible, panels[n].is_visible_in_tree()])])
		for name: String in panels:
			var panel: Control = panels[name]
			if code == "en":
				wide[name] = panel.size.x
			_check(panel.size.x <= wide[name] + 2.0, "%s: %s is no wider: %d, %d%s" % [code, name, panel.size.x, wide[name], "" if panel.size.x <= wide[name] + 2.0 else " " + str(_widest(panel))])
			var small := panel.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and l.text != "" and l.get_theme_font_size("font_size") < 11)
			var tight := panel.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and b.text != "" and b.size.x - b.get_theme_font("font").get_string_size(b.tr(b.text), HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x < 12.0)
			_check(tight.is_empty(), "%s: %s: no word touches its button's edge %s" % [code, name, tight.map(func(b): return b.tr(b.text))])
			_check(small.is_empty(), "%s: %s can be read %s" % [code, name, small.map(func(l): return [l.text, l.get_theme_font_size("font_size")])])
	hud.queue_free()
	modal.queue_free()
	await _menu()
	GameLanguage.use("en")
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


class Bridge extends Node:
	var lang := "en"
	func get_language_code() -> String: return lang
	func is_hellfire() -> bool: return true
	func is_class_allowed(_c: int) -> bool: return true
	func get_hero_list() -> Array: return [{"name": "WWWWWWWWWWWWWWW", "class_id": 6, "level": 50, "strength": 112, "magic": 15, "dexterity": 60, "vitality": 85, "save_num": 4, "has_saved": true, "saved_difficulty": 1, "open_difficulty": 1}]
	func get_class_base_stats(_c: int) -> Dictionary: return {"strength": 30, "magic": 20, "dexterity": 30, "vitality": 40}
	func get_random_hero_name(_c: int) -> String: return "Hero"


# The PC's menu and hero screens: every word inside its button or panel, and all of it on the screen.
func _menu() -> void:
	root.size = Vector2i(FULL_HD)
	var bridge := Bridge.new()
	root.add_child(bridge)
	var menu = load("res://scenes/menu/main_menu.tscn").instantiate()
	root.add_child(menu)
	menu.set_bridge(bridge)
	await process_frame
	var wide := {}
	for code: String in ["en"] + GameLanguage.CODES:
		bridge.lang = code
		menu._on_settings_saved()
		for page: Control in [menu.main_buttons_panel, menu.character_select, menu.character_create]:
			page.visible = true
			for n in 2:
				await process_frame
			var bad := []
			for c: Control in page.find_children("*", "Control", true, false):
				if c.is_visible_in_tree() and (c is Label or c is Button) and c.text != "":
					var over := c.get_combined_minimum_size().x - c.size.x
					if over > 1.0 or not Rect2(Vector2.ZERO, menu.size).grow(1.0).encloses(c.get_global_rect()):
						bad.append([c.text, c.get_global_rect()])
			for c: Control in page.find_children("*", "PanelContainer", true, false):
				if code == "en":
					wide[c] = c.size.x
				elif c.size.x > wide.get(c, c.size.x) + 2.0:
					bad.append(["wider", c.name, c.size.x, wide[c]])
			_check(bad.is_empty(), "%s: %s has room for its words %s" % [code, page.name, bad])
	menu.queue_free()


func _fill(panels: Dictionary) -> void:
	for panel: Control in panels.values():
		panel.visible = true
		var over: Node = panel.get_parent()
		while over is CanvasItem:
			over.visible = true
			over = over.get_parent()
	panels["character"].apply(HERO)
	panels["character"].apply_demons({"held_life": 999, "limit": 3, "bound": [4, 5, 6], "bound_ones": range(3).map(func(i): return {"name": "Overlord", "hp": 100 + i, "max_hp": 120}), "demon_id": 0,
		"demon_hp": 278, "demon_max_hp": 278, "demon_name": "Hellspawn", "demon_alive": true, "demon_to_hit": 95, "demon_dmg_min": 16, "demon_dmg_max": 142, "demon_armor": 135})
	panels["bag"].apply([], [], 9999999)
	panels["stash"].apply({"page": 99, "gold": 999999999}, [])
	panels["gold"].apply({"kind": 1, "max": 5000})


## The rows that ask for the most room, for whoever has to find a shorter word.
func _widest(panel: Control) -> Array:
	var rows := panel.find_children("*", "HBoxContainer", true, false) + panel.find_children("*", "GridContainer", true, false) + panel.find_children("*", "Label", true, false) + panel.find_children("*", "Button", true, false)
	rows = rows.filter(func(c): return c.is_visible_in_tree())
	rows.sort_custom(func(a, b): return a.get_combined_minimum_size().x > b.get_combined_minimum_size().x)
	return rows.slice(0, 3).map(func(c): return [roundi(c.get_combined_minimum_size().x), " ".join(c.find_children("*", "Label", true, false).map(func(l): return l.text)) if c is Container else c.text])
