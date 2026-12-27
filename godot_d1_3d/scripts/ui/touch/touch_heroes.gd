extends "res://scripts/ui/touch/touch_menu_pane.gd"

## The phone's hero choice, in place of the PC's remake_character_select.gd, with its signals.

signal hero_focused(class_id: int)
signal play_requested(save_num: int, difficulty: int, load_saved: bool)
signal create_hero_requested()
signal back_requested()
signal delete_asked(hero: Dictionary)          # touch_menus.gd asks, then calls delete_hero()
signal own_save_asked(hero: Dictionary)        # and take_back()

const HeroSaves = preload("res://scenes/menu/remake/hero_saves.gd")
const List = preload("res://scripts/ui/touch/touch_list.gd")

const PLAY := 10.0                 # mm

var list := List.new()
var hero_list: Array = []
var selected_index := -1
var difficulty := 0                # 0 Normal, 1 Nightmare, 2 Hell
var levels: Array[Button_] = []
var play: Button_
var create: Button_
var delete: Button_
var own_save: Button_                          # only for a hero whom the phone has saved since he saved himself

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
		levels.append(add_button(_set_difficulty.bind(d)))
	play = add_button(_on_play, MENU_HEAD)
	create = add_button(create_hero_requested.emit)
	delete = add_button(_on_delete)
	own_save = add_button(func(): own_save_asked.emit(hero_list[selected_index]))
	_set_difficulty(0)
	apply_localization(false)
	set_heroes([])


func set_bridge(p_bridge: Object) -> void:
	bridge = p_bridge


func apply_localization(is_hu: bool) -> void:
	hungarian = is_hu
	title = word("Select Hero", "Hős választás")
	var names := ["Normál", "Rémálom", "Pokol"] if is_hu else ["Normal", "Nightmare", "Hell"]
	for d in 3:
		levels[d].text = names[d]
	play.text = word("Play", "Játék")
	create.text = word("New Hero", "Új hős")
	delete.text = word("Delete", "Törlés")
	own_save.text = word("Back to My Save", "Vissza a mentésemhez")
	_show_rows()


func refresh_hero_list() -> void:
	_round += 1
	var mine := _round
	_looking = true
	queue_redraw()
	var found: Array = await HeroSaves.fetch(bridge, self)
	if mine == _round and is_inside_tree():
		set_heroes(HeroSaves.allowed(bridge, found))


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
	return "%d. szintű %s" % [level, kind] if hungarian else "Level %d %s" % [level, kind]


func _show_rows() -> void:
	list.set_rows(hero_list.map(func(h): return {"text": str(h.get("name", "?")), "right": level_text(h)}))
	list.chosen = selected_index
	var some := not hero_list.is_empty()
	play.enabled = some
	delete.enabled = some
	play.lit = some
	create.lit = not some
	queue_redraw()


func select_hero(i: int) -> void:
	if i < 0 or i >= hero_list.size():
		return
	selected_index = i
	list.chosen = i
	own_save.visible = bridge != null and bridge.has_method("has_leave_copy") and bridge.has_leave_copy(int(hero_list[i].get("save_num", -1)))
	hero_focused.emit(int(hero_list[i].get("class_id", 0)))
	queue_redraw()


func _set_difficulty(d: int) -> void:
	difficulty = d
	for i in 3:
		levels[i].lit = i == d


func _on_play() -> void:
	if selected_index >= 0:
		var h: Dictionary = hero_list[selected_index]
		play_requested.emit(int(h.get("save_num", 0)), difficulty, bool(h.get("has_saved", false)))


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
	own_save.put(Rect2(free.position.x, free.end.y - BUTTON * mm, minf(free.size.x, 44.0 * mm), BUTTON * mm), mm)
	var bottom := panel.end.y - PLAY * mm
	row([play, create, delete], bottom, PLAY, [1.7, 1.1, 0.9])
	bottom -= (BUTTON + GAP) * mm
	row(levels, bottom, BUTTON, [1.0, 1.0, 1.0])
	var top := panel.position.y + (HEADER + GAP) * mm
	list.put(Rect2(panel.position.x, top, panel.size.x, bottom - GAP * mm - top), mm)


func _draw() -> void:
	super()
	if hero_list.is_empty():
		var text := word("Looking for your heroes...", "Hősök keresése...") if _looking else word("No hero yet", "Még nincs hősöd")
		write(text, list.get_rect().get_center(), MENU_TEXT, DIM, panel.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	elif selected_index >= 0:
		var h: Dictionary = hero_list[selected_index]
		_draw_caption([[str(h.get("name", "?")), 5.0, UiTheme.GOLD_ACTIVE, true], [level_text(h), MENU_TEXT, UiTheme.TEXT, true], [stats_text(h), 2.2, UiTheme.TEXT, true]], (BUTTON + GAP) * mm if own_save.visible else 0.0)
