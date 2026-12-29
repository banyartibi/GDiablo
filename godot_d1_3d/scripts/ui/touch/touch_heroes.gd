extends "res://scripts/ui/touch/touch_menu_pane.gd"

## The phone's hero choice, in place of the PC's remake_character_select.gd, with its signals.

signal hero_focused(class_id: int)
signal play_requested(save_num: int, difficulty: int, load_saved: bool)
signal create_hero_requested()
signal back_requested()
signal delete_asked(hero: Dictionary)          # touch_menus.gd asks, then calls delete_hero()
signal own_save_asked(hero: Dictionary)        # and take_back()
signal round_asked(hero: Dictionary, difficulty: int)      # and start_round()
signal closed_told(difficulty: int)            # a difficulty he may not choose yet

const HeroSaves = preload("res://scenes/menu/remake/hero_saves.gd")
const List = preload("res://scripts/ui/touch/touch_list.gd")
const HeroFiles = preload("res://scripts/platform/hero_files.gd")
const Rounds = preload("res://scripts/ui/hero_rounds.gd")

const PLAY := 10.0                 # mm
const FILE := 32.0                 # a button for a hero's file, at most
const WORD := 3.2                  # the line over the difficulties

var list := List.new()
var hero_list: Array = []
var selected_index := -1
var difficulty := 0                # 0 Normal, 1 Nightmare, 2 Hell
var levels: Array[Button_] = []
var play: Button_
var create: Button_
var delete: Button_
var own_save: Button_                          # only for a hero whom the phone has saved since he saved himself
var files := HeroFiles.new()                   # a hero out as a file and in again (plan item 143)
var export: Button_
var import: Button_

var _looking := false
var _round := 0                    # an older search must not write over a newer one


func _init() -> void:
	super()
	close.pressed.connect(back_requested.emit)
	list.row_mm = 9.0
	list.text_mm = 2.8
	list.right_mm = 2.3
	list.tapped.connect(select_hero)
	add_child(list)
	for d in 3:
		levels.append(add_button(_on_level.bind(d)))
	play = add_button(_on_play, MENU_HEAD)
	create = add_button(create_hero_requested.emit)
	delete = add_button(_on_delete)
	own_save = add_button(func(): own_save_asked.emit(hero_list[selected_index]))
	export = add_button(func(): files.take_out(hero_list[selected_index]))
	import = add_button(func(): files.take_in(hero_list))
	files.came_in.connect(refresh_hero_list)
	add_child(files)
	apply_localization()
	set_heroes([])


func set_bridge(p_bridge: Object) -> void:
	bridge = p_bridge
	files.bridge = p_bridge


func apply_localization() -> void:
	title = tr("Select Hero")
	for d in 3:
		levels[d].text = Rounds.name_of(d)
	create.text = tr("New Hero")
	delete.text = tr("Delete")
	own_save.text = tr("Back to My Save")
	export.text = tr("Export Hero")
	import.text = tr("Import Hero")
	_show_rows()


func refresh_hero_list(chosen := -1) -> void:
	_round += 1
	var mine := _round
	_looking = true
	queue_redraw()
	var found: Array = await HeroSaves.fetch(bridge, self)
	if mine == _round and is_inside_tree():
		set_heroes(HeroSaves.allowed(bridge, found))
		select_hero(hero_list.map(func(h): return int(h.get("save_num", -1))).find(chosen))


## The hero chosen before stays so; one that was not there before is new, and is chosen.
func set_heroes(heroes: Array) -> void:
	_looking = false
	var before := hero_list.map(func(h): return int(h.get("save_num", -1)))
	var kept: int = before[selected_index] if selected_index >= 0 else -1
	hero_list = heroes
	var now := heroes.map(func(h): return int(h.get("save_num", -1)))
	var fresh := now.filter(func(s): return not before.has(s))
	var at := now.find(fresh[0]) if fresh.size() == 1 else now.find(kept)
	selected_index = -1
	_show_rows()
	if heroes.is_empty():
		own_save.visible = false
		hero_focused.emit(-1)
	else:
		select_hero(maxi(at, 0))
		list.show_row(selected_index)


func level_text(hero: Dictionary) -> String:
	var level := int(hero.get("level", 1))
	var kind := class_name_of(int(hero.get("class_id", 0)))
	return tr("Level %d %s") % [level, kind]


func _show_rows() -> void:
	list.set_rows(hero_list.map(func(h): return {"text": str(h.get("name", "?")), "right": level_text(h)}))
	list.chosen = selected_index
	var some := not hero_list.is_empty()
	play.enabled = some
	delete.enabled = some
	export.enabled = some
	play.lit = some
	create.lit = not some
	_show_rounds()


func select_hero(i: int) -> void:
	if i < 0 or i >= hero_list.size():
		return
	selected_index = i
	list.chosen = i
	difficulty = Rounds.first(hero_list[i])
	_show_rounds()
	own_save.visible = bridge != null and bridge.has_method("has_leave_copy") and bridge.has_leave_copy(int(hero_list[i].get("save_num", -1)))
	hero_focused.emit(int(hero_list[i].get("class_id", 0)))
	queue_redraw()


func _hero() -> Dictionary:
	return hero_list[selected_index] if selected_index >= 0 else {}


func _show_rounds() -> void:
	var h := _hero()
	play.text = Rounds.play_text(h)
	play.text_mm = 3.0 if Rounds.has_game(h) else MENU_HEAD      # the longer words get some room
	for d in 3:
		levels[d].lit = d == difficulty and not h.is_empty()
		levels[d].locked = not Rounds.is_open(h, d)
	queue_redraw()


# With a saved game a difficulty begins a new round, else it is chosen for Play.
func _on_level(d: int) -> void:
	var h := _hero()
	if h.is_empty():
		return
	if not Rounds.is_open(h, d):
		closed_told.emit(d)
	elif Rounds.has_game(h):
		round_asked.emit(h, d)
	else:
		difficulty = d
		_show_rounds()


func start_round(hero: Dictionary, d: int) -> void:
	play_requested.emit(int(hero.get("save_num", 0)), d, false)


func _on_play() -> void:
	var h := _hero()
	if not h.is_empty():
		play_requested.emit(int(h.get("save_num", 0)), difficulty, Rounds.has_game(h))


func _on_delete() -> void:
	if selected_index >= 0:
		delete_asked.emit(hero_list[selected_index])


func delete_hero(hero: Dictionary) -> void:
	if bridge != null and bridge.has_method("delete_hero"):
		bridge.delete_hero(int(hero.get("save_num", -1)))
	set_heroes(hero_list.filter(func(h): return h != hero))      # reading the saves again takes its time
	refresh_hero_list()


## His own last save in place of what the phone saved when the app was left.
func take_back(hero: Dictionary) -> void:
	bridge.take_back_leave_copy(int(hero.get("save_num", -1)))
	select_hero(selected_index)
	refresh_hero_list()


func _arrange() -> void:
	var wide := minf((free.size.x - GAP * mm) / 2.0, FILE * mm)       # above, where only the sky is: below stand the heroes
	export.put(Rect2(free.position, Vector2(wide, BUTTON * mm)), mm)
	import.put(Rect2(free.position + Vector2(wide + GAP * mm, 0), Vector2(wide, BUTTON * mm)), mm)
	own_save.put(Rect2(free.position.x, free.end.y - BUTTON * mm, minf(free.size.x, 44.0 * mm), BUTTON * mm), mm)
	var bottom := panel.end.y - PLAY * mm
	row([play, create, delete], bottom, PLAY, [1.8, 1.12, 0.85])
	bottom -= (BUTTON + GAP) * mm
	row(levels, bottom, BUTTON, [1.0, 1.0, 1.0])
	bottom -= WORD * mm
	var top := panel.position.y + (HEADER + GAP) * mm
	list.put(Rect2(panel.position.x, top, panel.size.x, bottom - GAP * mm - top), mm)


func _draw() -> void:
	super()
	if hero_list.is_empty():
		var text := tr("Looking for your heroes...") if _looking else tr("No hero yet")
		write(text, list.get_rect().get_center(), MENU_TEXT, DIM, panel.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	elif selected_index >= 0:
		var h: Dictionary = hero_list[selected_index]
		write(Rounds.heading(h), Vector2(panel.get_center().x, levels[0].position.y - WORD * 0.5 * mm), 2.2, DIM, panel.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_draw_caption([[str(h.get("name", "?")), 5.0, UiTheme.GOLD_ACTIVE, true], [level_text(h), MENU_TEXT, UiTheme.TEXT, true], [stats_text(h), 2.2, UiTheme.TEXT, true]], (BUTTON + GAP) * mm if own_save.visible else 0.0)
