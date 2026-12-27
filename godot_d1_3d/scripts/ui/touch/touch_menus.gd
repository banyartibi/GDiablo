extends RefCounted

## The phone's menus together (plan item 88, stage 4): main_menu.gd keeps the flow and takes these panes for the PC's.

const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const MainMenu = preload("res://scripts/ui/touch/touch_main_menu.gd")
const Heroes = preload("res://scripts/ui/touch/touch_heroes.gd")
const NewHero = preload("res://scripts/ui/touch/touch_new_hero.gd")
const Question = preload("res://scripts/ui/touch/touch_question.gd")
const Options = preload("res://scripts/ui/touch/touch_options.gd")

var main: MainMenu = null
var heroes: Heroes = null
var new_hero: NewHero = null
var question: Question = null
var options: Options = null

var _menu: Control = null
var _glass := []                   # the last screen, px per mm, safe part


## Before the menu enters the tree.
func give(menu: Control) -> void:
	_menu = menu
	main = MainMenu.new()
	heroes = Heroes.new()
	new_hero = NewHero.new()
	question = Question.new()
	options = Options.new()
	options.in_game = false
	menu.use_panes(self)
	heroes.delete_asked.connect(_ask_delete)
	heroes.own_save_asked.connect(_ask_own_save)
	if not _glass.is_empty():
		place(_glass[0], _glass[1], _glass[2])


func place(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	_glass = [screen, px_mm, safe]
	if _menu == null:
		return
	for pane in [main, heroes, new_hero]:
		pane.place(Layout.menu(screen, px_mm, safe))
	# the seven heroes stand in the middle of what the panel leaves of the scene
	_menu.backdrop.set_room(heroes.free.position.x / screen.x, heroes.shade().x / screen.x)
	question.place(Layout.sheet(screen, px_mm, safe, true))
	options.place(screen, px_mm, safe)


## Android's Back. False when no menu is there.
func back() -> bool:
	if _menu == null or not is_instance_valid(_menu) or not _menu.is_visible_in_tree():
		return false
	if question.visible:
		question.hide()
	else:
		_menu.back()
	return true


func _ask_own_save(hero: Dictionary) -> void:
	question.ask(heroes.word("Back to My Save", "Vissza a mentésemhez"),
		heroes.word("The game saved %s by itself when you left the app.\nGo back to your own last save? What came after it is lost.",
			"A játék magától mentette %s hőst, amikor kiléptél az appból.\nVisszatérsz a saját utolsó mentésedhez? Ami utána történt, elvész.") % str(hero.get("name", "?")),
		heroes.word("Yes, go back", "Igen, vissza"), heroes.word("Cancel", "Mégsem"), heroes.take_back.bind(hero))


func _ask_delete(hero: Dictionary) -> void:
	var hero_name := str(hero.get("name", "?"))
	question.ask(heroes.word("Delete Hero", "Hős törlése"),
		heroes.word("Delete %s?\nThis cannot be undone.", "Biztosan törlöd %s hőst?\nEz nem vonható vissza.") % hero_name,
		heroes.word("Yes, delete", "Igen, törlöm"), heroes.word("Cancel", "Mégsem"), heroes.delete_hero.bind(hero))
