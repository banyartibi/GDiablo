extends Control

# The native main menu (both looks alike: with the Godot bridge the engine's own DiabloUI
# menus are skipped, GodotBridgeMainMenuDialog / GodotBridgeSelHeroDialog wait for these screens).
# Plan item 33 (2026-12-15): rebuilt in the Remake style, all of it drawn by code (Rule #12): a live 3D backdrop
# (RemakeMenuBackdrop: Tristram's church at dusk, a campfire, the six Remake class heroes), the title and the
# entries on the left in the R-5 HUD look, and the hero select / create panels on the right.
#
# Flows (unchanged): Single Player / Multiplayer -> menu_select_*() -> hero select (engine menu mode 2) ->
# launch_hero_game(); New Hero -> create_hero(); Delete -> delete_hero(); Back -> cancel_hero_select();
# Settings -> the native options dialog (settings_dialog.tscn, the engine's option categories incl. the
# Definitive Edition ones); Credits; Exit -> menu_exit_game().

signal game_launched(save_num: int, difficulty: int, load_saved: bool)
signal settings_saved()

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const Style = preload("res://scenes/menu/remake/remake_menu_style.gd")
const Backdrop = preload("res://scenes/menu/remake/remake_menu_backdrop.gd")
const SelectScreen = preload("res://scenes/menu/remake/remake_character_select.gd")
const CreateScreen = preload("res://scenes/menu/remake/remake_character_create.gd")
const SETTINGS_SCENE = preload("res://scenes/menu/settings_dialog.tscn")

enum MenuState { MAIN_MENU, CHARACTER_SELECT, CHARACTER_CREATE }
var current_state: int = MenuState.MAIN_MENU

var diablo_bridge: Node = null
var is_hungarian: bool = false
var is_hellfire_mode: bool = true

var backdrop: Node = null
var campfire_scene: Node = null      # = backdrop (the old name, kept for callers)
var main_buttons_panel: Control
var character_select: Control
var character_create: Control
var settings_dialog: Control

var title_label: Label
var subtitle_label: Label
var footer_label: Label
var btn_single_player: Button
var btn_multiplayer: Button
var btn_settings: Button
var btn_credits: Button
var btn_exit: Button
var _touch: RefCounted = null         # touch_menus.gd on a phone


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop = Backdrop.new()
	campfire_scene = backdrop
	add_child(backdrop)
	_build_main_panel()
	character_select = SelectScreen.new()
	character_select.visible = false
	add_child(character_select)
	character_create = CreateScreen.new()
	character_create.visible = false
	add_child(character_create)
	settings_dialog = SETTINGS_SCENE.instantiate()
	settings_dialog.name = "SettingsDialog"
	settings_dialog.visible = false
	settings_dialog.theme = Style.make_theme()
	add_child(settings_dialog)


func _build_main_panel() -> void:
	main_buttons_panel = Control.new()
	main_buttons_panel.name = "MainButtonsPanel"
	main_buttons_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_buttons_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_buttons_panel.theme = Style.make_theme()
	add_child(main_buttons_panel)
	var shade := Style.shade(true, 0.86)
	shade.anchor_right = 0.5
	shade.anchor_bottom = 1.0
	main_buttons_panel.add_child(shade)

	var v := VBoxContainer.new()
	v.name = "Column"
	v.anchor_top = 0.5
	v.anchor_bottom = 0.5
	v.offset_left = 110.0
	v.offset_right = 760.0
	v.offset_top = -330.0
	v.offset_bottom = 330.0
	v.add_theme_constant_override("separation", 6)
	main_buttons_panel.add_child(v)
	title_label = Style.title("DIABLO", 120)
	v.add_child(title_label)
	subtitle_label = Style.text("", 26, Style.TEXT)
	subtitle_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	subtitle_label.add_theme_constant_override("outline_size", 4)
	v.add_child(subtitle_label)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	v.add_child(gap)
	v.add_child(Style.rule(440.0))
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 26)
	v.add_child(gap2)

	var entries := VBoxContainer.new()
	entries.name = "Entries"
	entries.add_theme_constant_override("separation", 4)
	entries.custom_minimum_size = Vector2(460, 0)
	entries.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(entries)
	btn_single_player = Style.menu_entry("")
	btn_multiplayer = Style.menu_entry("")
	btn_settings = Style.menu_entry("")
	btn_credits = Style.menu_entry("")
	btn_exit = Style.menu_entry("")
	var names := ["BtnSinglePlayer", "BtnMultiplayer", "BtnSettings", "BtnCredits", "BtnExit"]
	var buttons := [btn_single_player, btn_multiplayer, btn_settings, btn_credits, btn_exit]
	for i in buttons.size():
		buttons[i].name = names[i]
		entries.add_child(buttons[i])

	footer_label = Style.text("", 14, Style.DIM)
	footer_label.anchor_top = 1.0
	footer_label.anchor_bottom = 1.0
	footer_label.offset_left = 110.0
	footer_label.offset_top = -56.0
	footer_label.offset_right = 900.0
	footer_label.offset_bottom = -30.0
	main_buttons_panel.add_child(footer_label)


## On a phone, before the menu enters the tree: its own panes (scripts/ui/touch/touch_menus.gd) in place of the PC's.
func use_panes(panes: RefCounted) -> void:
	_touch = panes
	character_select.free()
	character_select = panes.heroes
	character_create.free()
	character_create = panes.new_hero
	for pane: Control in [panes.main, character_select, character_create, panes.options, panes.question]:
		pane.visible = false
		add_child(pane)
	panes.main.chosen.connect(_on_touch_entry)
	panes.options.language_changed.connect(_read_bridge_flags)
	panes.options.exit_requested.connect(_on_exit_pressed)
	panes.options.close_requested.connect(func():
		panes.options.hide()
		_on_settings_saved())


func _on_touch_entry(what: StringName) -> void:
	match what:
		&"single": _on_single_player_pressed()
		&"settings": _on_settings_pressed()
		&"credits": _on_credits_pressed()
		&"exit": _on_exit_pressed()


## Android's Back: one step back, and out of the game only after a question.
func back() -> void:
	if _touch.options.visible:
		_touch.options.back()
	elif current_state == MenuState.CHARACTER_CREATE:
		character_create.leave()
	elif current_state == MenuState.CHARACTER_SELECT:
		_on_select_back_pressed()
	else:
		_touch.question.ask("Kilépés" if is_hungarian else "Exit", "Kilépsz a játékból?" if is_hungarian else "Leave the game?",
			"Igen" if is_hungarian else "Yes", "Mégsem" if is_hungarian else "Cancel", _on_exit_pressed)


## The main-menu entries in order (tests use it).
func menu_entries() -> Array[Button]:
	return [btn_single_player, btn_multiplayer, btn_settings, btn_credits, btn_exit]


func _update_logo() -> void:
	var de := "DEFINITIVE EDITION"
	subtitle_label.text = ("HELLFIRE  ·  " + de) if is_hellfire_mode else de
	if _touch != null:
		_touch.main.hellfire = is_hellfire_mode


func apply_localization(is_hu: bool) -> void:
	is_hungarian = is_hu
	btn_single_player.text = "EGYJÁTÉKOS" if is_hu else "SINGLE PLAYER"
	btn_multiplayer.text = "TÖBBJÁTÉKOS" if is_hu else "MULTIPLAYER"
	btn_settings.text = "BEÁLLÍTÁSOK" if is_hu else "SETTINGS"
	btn_credits.text = "KÉSZÍTŐK" if is_hu else "CREDITS"
	btn_exit.text = "KILÉPÉS" if is_hu else "EXIT"
	footer_label.text = "Godot 4.8  ·  DevilutionX"
	_update_logo()
	if _touch != null:
		_touch.main.apply_localization(is_hu)
	if character_select and character_select.has_method("apply_localization"):
		character_select.apply_localization(is_hu)
	if character_create and character_create.has_method("apply_localization"):
		character_create.apply_localization(is_hu)
	if settings_dialog and settings_dialog.has_method("apply_localization"):
		settings_dialog.apply_localization(is_hu)


func _read_bridge_flags() -> void:
	if diablo_bridge and diablo_bridge.has_method("is_hellfire"):
		is_hellfire_mode = diablo_bridge.is_hellfire()
	_update_logo()
	if diablo_bridge and diablo_bridge.has_method("get_language_code"):
		GameLanguage.follow(diablo_bridge)
		apply_localization(GameLanguage.hungarian())


func _available_classes() -> Array:
	var out := []
	for c in range(7):
		if diablo_bridge and diablo_bridge.has_method("is_class_allowed"):
			if diablo_bridge.is_class_allowed(c):
				out.append(c)
		elif c < 3 or c == 6 or is_hellfire_mode:
			out.append(c)
	return out


func set_bridge(bridge: Node) -> void:
	diablo_bridge = bridge
	_read_bridge_flags()
	if character_select and character_select.has_method("set_bridge"):
		character_select.set_bridge(diablo_bridge)
	if character_create and character_create.has_method("set_bridge"):
		character_create.set_bridge(diablo_bridge)
	if settings_dialog and settings_dialog.has_method("set_bridge"):
		settings_dialog.set_bridge(diablo_bridge)
	if _touch != null:
		_touch.options.set_bridge(diablo_bridge)
	backdrop.set_available_classes(_available_classes())


func _ready() -> void:
	btn_single_player.pressed.connect(_on_single_player_pressed)
	btn_multiplayer.pressed.connect(_on_multiplayer_pressed)
	btn_settings.pressed.connect(_on_settings_pressed)
	btn_credits.pressed.connect(_on_credits_pressed)
	btn_exit.pressed.connect(_on_exit_pressed)
	character_select.hero_focused.connect(_on_hero_focused)
	character_select.play_requested.connect(_on_play_requested)
	character_select.create_hero_requested.connect(_on_create_hero_requested)
	character_select.back_requested.connect(_on_select_back_pressed)
	character_create.class_focused.connect(_on_hero_focused)
	character_create.hero_created.connect(_on_hero_created_done)
	character_create.cancelled.connect(_on_create_cancelled)
	if settings_dialog.has_signal("settings_saved"):
		settings_dialog.connect("settings_saved", _on_settings_saved)
	apply_localization(is_hungarian)
	_apply_state(MenuState.MAIN_MENU)


func _on_settings_saved() -> void:
	_read_bridge_flags()
	backdrop.set_available_classes(_available_classes())
	if character_create.has_method("update_available_classes"):
		character_create.update_available_classes()
	if current_state == MenuState.CHARACTER_SELECT:
		character_select.refresh_hero_list()
	settings_saved.emit()


func _apply_state(state: int) -> void:
	current_state = state
	main_buttons_panel.visible = (state == MenuState.MAIN_MENU) and _touch == null
	if _touch != null:
		_touch.main.visible = (state == MenuState.MAIN_MENU)
	character_select.visible = (state == MenuState.CHARACTER_SELECT)
	character_create.visible = (state == MenuState.CHARACTER_CREATE)
	if state == MenuState.MAIN_MENU:
		_read_bridge_flags()
	backdrop.set_menu_state(state)
	if state == MenuState.CHARACTER_SELECT:
		character_select.refresh_hero_list()
	elif state == MenuState.CHARACTER_CREATE:
		character_create.update_available_classes()
	if state == MenuState.MAIN_MENU and is_inside_tree() and btn_single_player.is_visible_in_tree():
		btn_single_player.grab_focus()


func _on_single_player_pressed() -> void:
	if not diablo_bridge:
		return
	if diablo_bridge.has_method("menu_select_single_player"):
		diablo_bridge.menu_select_single_player()
	_apply_state(MenuState.CHARACTER_SELECT)


func _on_multiplayer_pressed() -> void:
	if diablo_bridge and diablo_bridge.has_method("menu_select_multiplayer"):
		diablo_bridge.menu_select_multiplayer()
		_apply_state(MenuState.CHARACTER_SELECT)


func _on_settings_pressed() -> void:
	if _touch != null:
		_touch.options.refresh_values()
		_touch.options.show()
		return
	settings_dialog.show()
	if settings_dialog.has_method("refresh_categories"):
		settings_dialog.refresh_categories()


func _on_exit_pressed() -> void:
	if diablo_bridge and diablo_bridge.has_method("menu_exit_game"):
		diablo_bridge.menu_exit_game()
	get_tree().quit()


func _on_hero_focused(class_id: int) -> void:
	if current_state != MenuState.MAIN_MENU:   # the screens also emit while they are set up in the background
		backdrop.set_hero_class(class_id)


func _on_play_requested(save_num: int, difficulty: int, load_saved: bool) -> void:
	if diablo_bridge and diablo_bridge.has_method("launch_hero_game"):
		diablo_bridge.launch_hero_game(save_num, difficulty, load_saved)
	game_launched.emit(save_num, difficulty, load_saved)
	hide()


func _on_create_hero_requested() -> void:
	_apply_state(MenuState.CHARACTER_CREATE)


func _on_select_back_pressed() -> void:
	if diablo_bridge and diablo_bridge.has_method("cancel_hero_select"):
		diablo_bridge.cancel_hero_select()
	_apply_state(MenuState.MAIN_MENU)


func _on_hero_created_done(_save_num: int) -> void:
	_apply_state(MenuState.CHARACTER_SELECT)


func _on_create_cancelled() -> void:
	_apply_state(MenuState.CHARACTER_SELECT)


func credits_text() -> String:
	if is_hungarian:
		return "DIABLO: DEFINITIVE EDITION\n\nFejlesztő: biti\nMotor: Godot 4.8 + DevilutionX\n\n" \
			+ "Köszönet a DevilutionX csapatnak\naz eredeti Diablo motor\nnyílt forráskódú újraírásáért."
	return "DIABLO: DEFINITIVE EDITION\n\nDeveloper: biti\nEngine: Godot 4.8 + DevilutionX\n\n" \
		+ "Special thanks to the DevilutionX team\nfor the open-source reimplementation\nof the original Diablo engine."


func _on_credits_pressed() -> void:
	if diablo_bridge and diablo_bridge.has_method("menu_show_credits"):
		diablo_bridge.menu_show_credits()
	if _touch != null:
		_touch.question.ask("Készítők" if is_hungarian else "Credits", credits_text().get_slice("\n\n", 1) + "\n \n" + credits_text().get_slice("\n\n", 2), "OK")
		return
	var dlg := AcceptDialog.new()
	dlg.theme = Style.make_theme()
	dlg.title = "Készítők" if is_hungarian else "Credits"
	dlg.dialog_text = credits_text()
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()
