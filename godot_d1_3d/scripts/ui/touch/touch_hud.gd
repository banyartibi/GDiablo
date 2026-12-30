extends CanvasLayer

## The phone's HUD (plan item 88, stage 2), shown instead of the PC's bar: spec 2026-12-23-android-design.md, "The fight
## screen". It reads HudModel and sends bridge actions; what a strike or a spell does is the engine's (Rule #8).

const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const Fingers = preload("res://scripts/ui/touch/touch_fingers.gd")
const Stick = preload("res://scripts/ui/touch/touch_stick.gd")
const Main = preload("res://scripts/ui/touch/touch_main.gd")
const Skill = preload("res://scripts/ui/touch/touch_skill.gd")
const SpellChoice = preload("res://scripts/ui/touch/touch_spell_choice.gd")
const Small = preload("res://scripts/ui/touch/touch_small.gd")
const Minimap = preload("res://scripts/ui/touch/touch_minimap.gd")
const World = preload("res://scripts/ui/touch/touch_world.gd")
const LabelRoom = preload("res://scripts/ui/touch/touch_label_room.gd")
const Status = preload("res://scripts/ui/touch/touch_status.gd")
const Way = preload("res://scripts/ui/touch/touch_way.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const EngineSetting = preload("res://scripts/ui/engine_setting.gd")
const ViewPref = preload("res://scripts/art_style_pref.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")
const Sheet = preload("res://scripts/ui/touch/touch_sheet.gd")
const Bag = preload("res://scripts/ui/touch/touch_bag.gd")
const Demons = preload("res://scripts/ui/touch/touch_demons.gd")
const Stash = preload("res://scripts/ui/touch/touch_stash.gd")
const Character = preload("res://scripts/ui/touch/touch_character.gd")
const Spells = preload("res://scripts/ui/touch/touch_spells.gd")
const Quests = preload("res://scripts/ui/touch/touch_quests.gd")
const Rows = preload("res://scripts/ui/touch/touch_rows.gd")
const Speech = preload("res://scripts/ui/touch/touch_text.gd")
const Shop = preload("res://scripts/ui/touch/touch_shop.gd")
const Gold = preload("res://scripts/ui/touch/touch_gold.gd")
const Target = preload("res://scripts/ui/touch/touch_target.gd")
const AimMark = preload("res://scripts/ui/touch/touch_aim_mark.gd")
const Checkpoints = preload("res://scripts/ui/touch/touch_checkpoints.gd")
const Menus = preload("res://scripts/ui/touch/touch_menus.gd")
const Options = preload("res://scripts/ui/touch/touch_options.gd")
const Video = preload("res://scripts/ui/touch/touch_video.gd")

## Who the glass belongs to: a menu, a talk or death; one of the HUD's own panels; the fight.
enum Turn { NONE, PANEL, FIGHT }

const ESC := 27                 # the engine's key codes are SDL's
const SCROLL := 2                # SpellType
const PAD_MOVED := 0.3          # less is a worn stick's trembling
const MOUSE_FINGER := 99       # no real finger has this number
const LOOK_AGAIN_S := 1.0

## A full screen or a question lies over the game's top, or no longer does: lines of text there (frame rate) go meanwhile.
signal covered(on: bool)
## After every change of the screen's shape, with TouchLayout's places.
signal placed(layout: Dictionary)

var bridge: Object = null
var hud: Node = null            # hud_root.gd
var fingers := Fingers.new()
var layout := {}
var stick: Stick = null
var main: Main = null
var skills: Array[Skill] = []
var choice: SpellChoice = null
var aim_mark := AimMark.new()
var life: Small = null
var rejuv: Small = null
var mana: Small = null
var portal: Small = null
var names: Small = null         # the names of the things on the floor, on and off
var menu: Small = null
var bag: Small = null
var hero: Small = null
var demons := Demons.new()       # only a Warlock has it
var minimap: Minimap = null
var world: World = null
var target := Target.new()      # a scroll or a skill asks for a place
var status := Status.new()
var way := Way.new()             # where the stairs lead that the big button would take
var sheet := Sheet.new()         # the full screens
var rows := Rows.new()           # these four stand in modal_root.gd for the PC's
var speech := Speech.new()
var gold := Gold.new()
var shop := Shop.new()
var checkpoints := Checkpoints.new()
var menus := Menus.new()         # the main menu and its screens
var options := Options.new()     # the game's; the main menu has its own
var video := Video.new()         # stands in video_screen.gd, over everything
var clock: Callable = Time.get_ticks_msec

var _label_room: LabelRoom = null
var _engine_turn := Callable()
var _view := Callable()
var _turn := Turn.NONE
var _screen := Vector2.ZERO
var ask_glass: Callable = Layout.glass
var _glass := []                # its last answer
var _since := 0.0
var _dead := false
var _over := false
var _top_taken := false
var _asks := 0                  # the engine's cursor_id while it waits for a target: an item in the bag, or a place in the world
var _asks_gold := false         # the engine asks how much; the bag or the stash stays behind the question
var _pad := false               # a real pad is in the hand; the next touch ends that


## `engine_turn` returns true while the engine takes the pads: in the game, with no menu or talk open. `view` returns the
## game view (native_25d_view.gd), which comes later than the HUD.
func setup(p_bridge: Object, p_hud: Node, engine_turn: Callable, view := Callable()) -> void:
	bridge = p_bridge
	hud = p_hud
	_engine_turn = engine_turn
	_view = view
	layer = 11
	visible = false
	hud.set_touch(true)

	video.bridge = bridge
	video.visibility_changed.connect(func(): if video.is_visible_in_tree(): fingers.release_all())
	status.clock = clock
	add_child(status)
	way.setup(bridge)
	add_child(way)
	stick = Stick.new()
	stick.setup(bridge)
	add_part(stick)
	main = Main.new()
	main.setup(bridge)
	main.clock = clock
	add_part(main)
	choice = SpellChoice.new()
	choice.setup(bridge)
	for i in Layout.SKILLS:
		var skill := Skill.new()
		skill.setup(bridge, i)
		skill.clock = clock
		skill.aim_mark = aim_mark
		skill.choose.connect(choice.open)
		skills.append(skill)
		add_part(skill)
	life = _small("life", func(): bridge.use_smart_potion(0))
	rejuv = _small("rejuv", func(): bridge.use_smart_potion(2))
	mana = _small("mana", func(): bridge.use_smart_potion(1))
	life.picture = IconProvider.potion_icon(0)
	rejuv.picture = IconProvider.potion_icon(2)
	mana.picture = IconProvider.potion_icon(1)
	for potion: Small in [life, rejuv, mana]:
		potion.at_once = true
	portal = _small("portal", func(): bridge.use_smart_town_portal())
	portal.picture = IconProvider.portal_icon()
	names = _small("names", func(): EngineSetting.set_bool(bridge, "Gameplay", "Show Item Labels", not bridge.is_item_label_highlight_enabled()))
	menu = _small("menu", func(): hud.send_key(ESC))
	bag = _small("bag", func(): hud.panels.show_both(PanelManager.LEFT_NONE, PanelManager.RIGHT_INVENTORY))
	hero = _small("hero", func(): hud.panels.show_both(PanelManager.LEFT_CHARACTER, PanelManager.RIGHT_NONE))
	for corner: Small in [menu, bag, hero]:
		corner.glyph = corner.name
	demons.name = "demons"
	demons.bridge = bridge
	demons.act = hero.act
	add_part(demons)
	minimap = Minimap.new()
	minimap.setup(bridge)
	minimap.clock = clock
	minimap.send_key = hud.send_key
	add_part(minimap)                   # with the big map open it takes what no control takes
	world = World.new()
	world.setup(bridge, _view)
	world.clock = clock
	target.act = func(): bridge.cancel_targeting_cursor()
	add_part(target)
	add_part(world)                     # behind everything
	add_part(world.second)
	add_child(choice)
	sheet.setup(hud.panels)
	add_child(sheet)
	_page(&"bag", Bag.new())
	_page(&"stash", Stash.new())
	shop.setup(bridge, hud)
	_page(&"hero", Character.new())
	_page(&"book", Spells.new())
	_page(&"quests", Quests.new())
	fingers.parts.push_front(choice)    # while it is open every finger is its own
	hud.model.vitals_changed.connect(_on_vitals)
	hud.model.held_changed.connect(stick.set_held)
	hud.model.modal_changed.connect(func(kind: int, _payload): _asks_gold = kind == hud.model.MODAL_ROUTE_GOLD)
	hud.model.skills_changed.connect(_on_skills)
	hud.model.quick_changed.connect(_on_quick)
	hud.model.xp_changed.connect(_on_xp)
	hud.model.target_changed.connect(status.set_target)
	hud.model.durability_changed.connect(status.set_worn)
	hud.model.cursor_changed.connect(_on_cursor)
	hud.model.want(&"cursor", true)
	add_child(checkpoints)
	checkpoints.chosen.connect(func(level: int): bridge.travel_to_checkpoint(level))
	checkpoints.leave_requested.connect(func(): bridge.close_checkpoint_list())
	hud.model.checkpoints_changed.connect(checkpoints.apply)
	hud.panels.changed.connect(_on_panels)      # after the sheet, which turns its page


func _page(p_name: StringName, page: Sheet.Page) -> void:
	page.setup(bridge, hud)
	sheet.add_page(p_name, page)


func _small(p_name: String, act: Callable) -> Small:
	var part := Small.new()
	part.name = p_name
	part.act = act
	add_part(part)
	return part


func add_part(part: Control) -> void:
	part.visible = _turn == Turn.FIGHT
	add_child(part)
	var behind: int = fingers.parts.find(world) if world != null and part != world.second else -1
	fingers.parts.insert(behind if behind >= 0 else fingers.parts.size(), part)


func remove_part(part: Control) -> void:
	fingers.parts.erase(part)
	part.queue_free()


func place(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	_screen = screen
	layout = Layout.make(screen, px_mm, safe)
	stick.ring_radius = layout["ring"]
	stick.put(layout["stick"], layout["mm"])
	main.put(layout["main"], layout["mm"])
	for skill in skills:
		skill.put(layout["skill%d" % skill.slot], layout["mm"])
	for small: Small in [life, rejuv, mana, portal, names, menu, bag, hero, demons]:
		small.put(layout[String(small.name)], layout["mm"])
	choice.fit(screen, layout["mm"])
	sheet.place(screen, px_mm, safe)
	for dialog in [rows, speech, gold, shop, checkpoints]:
		dialog.place(Layout.sheet(screen, px_mm, safe, true))
	menus.place(screen, px_mm, safe)
	options.place(screen, px_mm, safe)
	video.mm = layout["mm"]
	minimap.fit(layout["map"], layout["mm"])
	target.fit(screen, layout["mm"], layout["map"])
	world.mm = layout["mm"]
	world.screen = screen
	status.put(screen, layout["mm"], layout["map"], layout["life"]["at"].x - layout["life"]["r"])
	_label_room = LabelRoom.new(layout, screen, safe)
	way.mm = layout["mm"]
	if aim_mark.get_parent() != null:
		_view.call().label_room = _label_room
	# Messages stand between the thumbs, below the enemy and over the hero's level.
	var mm: float = layout["mm"]
	var left: float = stick.at.x + stick.ring_radius + mm
	hud.touch_rect = Rect2(left, 10.0 * mm, life.at.x - life.radius - mm - left, screen.y - 13.5 * mm)
	hud.message_line.min_font = roundi(1.9 * mm)
	hud.message_line.narrow = true
	placed.emit(layout)


func _process(delta: float) -> void:
	look_again(delta, get_viewport().get_visible_rect().size)
	tick()


## The camera and Android's buttons change sides when the phone is turned round, and the picture keeps its size.
func look_again(delta: float, screen: Vector2) -> void:
	_since += delta
	if screen == _screen and (_glass.is_empty() or _since < LOOK_AGAIN_S):
		return
	_since = 0.0
	var glass: Array = ask_glass.call(screen)
	if screen != _screen or glass != _glass:
		_glass = glass
		place(screen, glass[0], glass[1])


## A finger has no key to hold for the names of the things on the floor, so they are on from the first game; the player's
## own choice (Options) counts after that.
static func show_labels_once(p_bridge: Object, path := ViewPref.PATH) -> void:
	if EngineSetting.find(p_bridge, "Gameplay", "Show Item Labels") != null and ViewPref.first_labels(path):
		EngineSetting.set_bool(p_bridge, "Gameplay", "Show Item Labels", true)


func tick() -> void:
	var now := _whose_turn()
	if now != _turn:
		_turn = now
		fingers.release_all()
		choice.close()
		if now == Turn.FIGHT:
			bridge.set_touch_controls(true)
			show_labels_once(bridge)
	if aim_mark.get_parent() == null and _view.is_valid() and _view.call() != null:
		_view.call().world_root.add_child(aim_mark)
		_view.call().item_label_scale = world.label_scale()
		_view.call().label_room = _label_room
		_view.call().set_zoom(World.start_zoom(_screen))
	var asked := world.asks > 0
	for part in fingers.parts:
		if part == choice:
			continue
		var there: bool = asked if part == target else (part in [stick, minimap] or (not _pad and (not asked or part in [world, world.second])))
		part.visible = now == Turn.FIGHT and there and (part != demons or demons.there())
		if part.visible:
			part.tick()
	fingers.release_hidden()
	status.aside = asked
	sheet.visible = hud.panels.any_open() and (now == Turn.PANEL or _asks_gold)
	visible = now != Turn.NONE or sheet.visible
	var over: bool = now == Turn.PANEL or (now == Turn.NONE and bridge.is_game_running())
	if over != _over:
		_over = over
		hud.message_line.modulate.a = 0.0 if over else 1.0       # no lines of the fight behind a page
	var top_taken := over or target.visible
	if top_taken != _top_taken:
		_top_taken = top_taken
		covered.emit(top_taken)
	stick.bare = _pad
	if names.visible:
		names.show_glyph("tag" if bridge.is_item_label_highlight_enabled() else "tag_off")
	way.follow(main.visible and main.kind == "stairs", main.cell, status.enemy_name != "", _screen)
	status.visible = now == Turn.FIGHT
	if status.visible:
		status.tick()


func _whose_turn() -> Turn:
	if _dead or not _engine_turn.call():
		return Turn.NONE
	return Turn.PANEL if hud.panels.any_open() or not checkpoints.list.is_empty() else Turn.FIGHT


func _on_vitals(hp: int, max_hp: int, now_mana: int, max_mana: int) -> void:
	_dead = hp <= 0 and max_hp > 0
	if _dead:
		hud.panels.close_all()
	stick.set_vitals(hp, max_hp, now_mana, max_mana)
	status.set_life(hp, max_hp)
	for skill in skills:
		skill.set_mana(now_mana)
		skill.set_life(hp)


func _on_quick(potions: Dictionary, p: Dictionary) -> void:
	for pair in [[life, "hp_count"], [rejuv, "rejuv_count"], [mana, "mana_count"]]:
		var n := int(potions.get(pair[1], 0))
		pair[0].show_count(n, n > 0)
	var n := int(p.get("scroll_count", 0)) + int(p.get("charge_count", 0))
	portal.show_count(n, n > 0 or (bool(p.get("has_spell", false)) and bool(p.get("can_cast_spell", false))))


func _on_xp(level: int, xp: int, next_xp: int, points: int) -> void:
	status.set_xp(level, xp, next_xp)
	hero.mark(points > 0)


# A scroll or a skill waits for a target: an item is chosen in the bag, everything else in the world.
func _on_cursor(id: int) -> void:
	_asks = id if Bag.ASKS.has(id) or Target.ASKS.has(id) else 0
	world.asks = _asks if Target.ASKS.has(_asks) else 0
	if _asks == 0:
		return
	choice.close()
	if world.asks > 0:
		var words: String = Target.ASKS[_asks]
		target.ask(words % bridge.get_spell_info(bridge.get_cursor_spell(), SCROLL).get("name", "") if "%s" in words else words)
		hud.panels.close_all()
	elif not _in_bag():
		hud.panels.show_both(PanelManager.LEFT_NONE, PanelManager.RIGHT_INVENTORY)


func _in_bag() -> bool:
	return sheet.page in [&"bag", &"stash"]


# The bag goes away without an answer: the question goes too.
func _on_panels(_left: int, _right: int) -> void:
	if Bag.ASKS.has(_asks) and not _in_bag():
		_asks = 0
		bridge.cancel_targeting_cursor()


## Android's back: closes what is on top; with nothing open, or a menu, it is the PC's Esc key. False: nothing to do.
func back() -> bool:
	if options.is_visible_in_tree():
		options.back()
		return true
	if _dead:
		return true                     # the choices after death have no way round them
	if choice.visible:
		choice.close()
	elif _asks_gold:
		gold.cancel_requested.emit()
	elif _asks > 0:
		bridge.cancel_targeting_cursor()
	elif checkpoints.is_visible_in_tree():
		checkpoints.leave_requested.emit()
	elif hud.panels.any_open():
		hud.panels.close_all()
	elif bridge.is_game_running():
		for pressed in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.physical_keycode = KEY_ESCAPE
			key.pressed = pressed
			Input.parse_input_event(key)
	else:
		return false
	return true


func _on_skills(active: int, type: int, spells: Array) -> void:
	choice.set_spells(spells, [active, type])
	for skill in skills:
		skill.set_spell(Skill.on_place(skill.slot, spells, [active, type]))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(aim_mark):
		aim_mark.free()             # it lives in the view's world, or nowhere yet
	if what == NOTIFICATION_PREDELETE and is_instance_valid(video):
		video.free()                # and this one in video_screen.gd
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if video.is_visible_in_tree():
			video.skipped.emit()
		elif not menus.back():
			back()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		fingers.release_all()
		video.forget()


func _input(event: InputEvent) -> void:
	if handle(event):
		get_viewport().set_input_as_handled()


# A real mouse is one more finger while the fight controls are there: on the PC they are tried with it.
func _mouse(event: InputEventMouse) -> bool:
	if event is InputEventMouseMotion:
		fingers.move(MOUSE_FINGER, event.position)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			fingers.down(MOUSE_FINGER, event.position)
		else:
			fingers.up(MOUSE_FINGER, event.position)
	return not (event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN])


## True when the finger belongs to a part of the touch HUD.
func handle(event: InputEvent) -> bool:
	if video.is_visible_in_tree():
		return video.take(event)
	# The stick's own pad events go straight to the engine, so one that arrives here is a real pad's.
	if (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > PAD_MOVED):
		if not _pad:
			_pad = true
			fingers.release_all()
			choice.close()
		return false
	if event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION and _turn == Turn.FIGHT:
		return _mouse(event)
	if event is InputEventScreenTouch and event.pressed and _pad and _turn == Turn.FIGHT:
		_pad = false
		fingers.swallow(event.index)
		return true
	if event is InputEventScreenTouch:
		return fingers.down(event.index, event.position) if event.pressed else fingers.up(event.index, event.position)
	if event is InputEventScreenDrag:
		return fingers.move(event.index, event.position)
	return false
