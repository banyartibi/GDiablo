extends CanvasLayer

# R-5 new HUD root (spec 2026-12-06-r5-remake-hud-design.md, plan 2026-12-06-r5-new-hud.md Task 4). Owns the
# HudModel (the one place that reads the bridge) and the bar; routes the bar's clicks and the gameplay keys to
# the bridge's queued actions. Shown in every style but Legacy (bridge_receiver.gd hud_visibility()).
#
# It owns every panel (left: character, quest log, spellbook, stash; right: inventory), the tooltips, the speedbook
# and the held-item cursor; the gothic d1de_hud it replaced was deleted at the end of R-5 (Task 11).

const SPELL_IDENTIFY := 5   # SpellID::Identify
const RIGHT_BUTTON := 4     # the place of the spell on the right mouse button, the engine's RightButtonPlace
const HudModel = preload("res://scripts/ui/hud_model.gd")
const HudBar = preload("res://scripts/ui/hud_bar.gd")
const UiScale = preload("res://scripts/ui/ui_scale.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const ItemLogic = preload("res://scripts/logic/d1_item_logic.gd")
const RngClass = preload("res://scripts/logic/d1_rng.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")
const InventoryPanel = preload("res://scripts/ui/panels/inventory_panel.gd")
const CharacterPanel = preload("res://scripts/ui/panels/character_panel.gd")
const UiItemTooltip = preload("res://scripts/ui/components/ui_item_tooltip.gd")
const UiCursor = preload("res://scripts/ui/components/ui_cursor.gd")
const SpellbookPanel = preload("res://scripts/ui/panels/spellbook_panel.gd")
const SpeedbookPopup = preload("res://scripts/ui/speedbook_popup.gd")
const QuestPanel = preload("res://scripts/ui/panels/quest_panel.gd")
const StashPanel = preload("res://scripts/ui/panels/stash_panel.gd")
const MessageLine = preload("res://scripts/ui/message_line.gd")
const MessageLog = preload("res://scripts/ui/message_log.gd")
const CheckpointPanel = preload("res://scripts/ui/panels/checkpoint_panel.gd")

const PAD_CHOSE_PX := 160.0       # of the world: what the engine names this far from the mouse was not chosen by it
const NAME_OVER_PX := 30.0        # of the world: a name stands this much over its cell
const NAME_OVER_HERO_PX := 92.0  # and over the hero's head where he stands on it, as on a checkpoint
const KEY_OF_MENU := 27           # Escape; the engine's key codes are SDL's

var diablo_bridge = null
var model: Node = null
var bar: Control = null
var pause_label: Label = null      # the engine's own pause (P, Pause key) has no menu to show
var message_line: Control = null   # shrines, "Game saved", player lines
var message_log: Control = null    # the same, to read again (M)
var panels: Node = null           # PanelManager: left = character / quests / spellbook / stash, right = inventory
var inventory_panel: Control = null
var character_panel: Control = null
var spellbook_panel: Control = null
var quest_panel: Control = null
var stash_panel: Control = null
var checkpoint_panel: Control = null       # stands at the left while the engine has the list open
var _ground_tooltip := false    # show_ground_item_tooltip owns the tooltip while shown
var _hover_info := {}           # what the engine names in the world, and how it was last shown
var _hover_shown := {}
var _hover_at := Vector2.ZERO
var speedbook: Control = null
var _spells: Array = []
var _active_spell := Vector2i(-1, -1)
var tooltip: Control = null
var view := Callable()          # returns the game view (native_25d_view.gd) or null: where a cell is on the screen
var cursor: Control = null
var logic_authority = null
var touch := false               # set_touch()
var touch_rect := Rect2()        # with touch: where messages have room
var _map_shown := false
var _live := false               # with touch: in the game (else the bar's own visibility says so)
var _caps := {}
var _pending_prediction: Dictionary = {}
var _native_item_fallbacks_seen := -1
var _belt_items: Array = []
var ui_theme: Theme = null   # R-5b Task 1: the shared theme, assigned per panel that needs it (stash nav buttons)

func _init() -> void:
	layer = 10
	ui_theme = UiTheme.make_theme()
	model = HudModel.new()
	model.name = "HudModel"
	add_child(model)
	bar = HudBar.new()
	bar.name = "HudBar"
	add_child(bar)
	add_to_group("d1de_hud")
	model.vitals_changed.connect(bar.apply_vitals)
	model.held_changed.connect(bar.life_orb.set_held)
	model.xp_changed.connect(bar.apply_xp)
	model.belt_changed.connect(func(items: Array): _belt_items = items)
	model.hands_changed.connect(bar.apply_hands)
	model.quick_changed.connect(bar.apply_quick)
	model.skills_changed.connect(bar.apply_skills)
	model.skills_changed.connect(_on_skills_changed)
	model.target_changed.connect(bar.apply_target)
	model.durability_changed.connect(bar.apply_durability)
	model.pact_changed.connect(bar.apply_pact)
	bar.place_pressed.connect(_on_place_pressed)
	bar.level_up_pressed.connect(open_character)
	bar.demons_pressed.connect(func(): panels.toggle_left(PanelManager.LEFT_CHARACTER))
	UiTheme.no_focus(bar)
	message_line = MessageLine.new()
	add_child(message_line)
	pause_label = _make_pause_label()
	add_child(pause_label)
	model.modal_changed.connect(_on_modal_changed)

	panels = PanelManager.new()
	panels.name = "PanelManager"
	add_child(panels)
	inventory_panel = InventoryPanel.new()
	inventory_panel.name = "InventoryPanel"
	inventory_panel.visible = false
	add_child(inventory_panel)
	inventory_panel.bind(model, null, self)
	character_panel = CharacterPanel.new()
	character_panel.name = "CharacterPanel"
	character_panel.visible = false
	add_child(character_panel)
	character_panel.bind(model, null)
	spellbook_panel = SpellbookPanel.new()
	spellbook_panel.name = "SpellbookPanel"
	spellbook_panel.visible = false
	add_child(spellbook_panel)
	spellbook_panel.bind(model, null)
	spellbook_panel.close_requested.connect(func(): panels.set_left(PanelManager.LEFT_NONE))
	panels.register_left(PanelManager.LEFT_SPELLBOOK, spellbook_panel)
	quest_panel = QuestPanel.new()
	quest_panel.name = "QuestPanel"
	quest_panel.visible = false
	add_child(quest_panel)
	quest_panel.bind(model, null)
	quest_panel.close_requested.connect(func(): panels.set_left(PanelManager.LEFT_NONE))
	panels.register_left(PanelManager.LEFT_QUESTS, quest_panel)
	UiTheme.no_focus(quest_panel)
	stash_panel = StashPanel.new()
	stash_panel.name = "StashPanel"
	stash_panel.visible = false
	stash_panel.theme = ui_theme   # R-5b Task 1: without it the «‹›» nav buttons render with Godot's default
	                               # light chrome under pale-gold text — effectively invisible (owner play test).
	add_child(stash_panel)
	stash_panel.bind(model, null)
	stash_panel.close_requested.connect(func(): panels.set_left(PanelManager.LEFT_NONE))
	stash_panel.item_hovered.connect(func(item, at): tooltip.show_item(item, at))
	stash_panel.item_unhovered.connect(func(): tooltip.hide_item())
	panels.register_left(PanelManager.LEFT_STASH, stash_panel)
	UiTheme.no_focus(stash_panel)
	message_log = MessageLog.new()
	add_child(message_log)
	UiTheme.no_focus(message_log)
	message_line.entries_added.connect(message_log.add_entries)
	inventory_panel.visibility_changed.connect(place_message_log)
	model.hover_changed.connect(_on_hover_changed)
	checkpoint_panel = CheckpointPanel.new()
	add_child(checkpoint_panel)
	checkpoint_panel.chosen.connect(func(level: int): diablo_bridge.travel_to_checkpoint(level))
	checkpoint_panel.close_requested.connect(func(): diablo_bridge.close_checkpoint_list())
	checkpoint_panel.minimum_size_changed.connect(_place_checkpoints)
	model.checkpoints_changed.connect(_on_checkpoints_changed)
	speedbook = SpeedbookPopup.new()
	speedbook.name = "Speedbook"
	speedbook.visibility_changed.connect(func(): if not speedbook.visible: bar.choosing_for(bar.NOBODY))
	add_child(speedbook)
	UiTheme.no_focus(spellbook_panel)
	UiTheme.no_focus(speedbook)
	panels.right_view = inventory_panel
	panels.register_left(PanelManager.LEFT_CHARACTER, character_panel)
	inventory_panel.close_requested.connect(func(): panels.set_right(PanelManager.RIGHT_NONE))
	character_panel.close_requested.connect(func(): panels.set_left(PanelManager.LEFT_NONE))
	model.panels_changed.connect(panels.on_engine_panels)
	tooltip = UiItemTooltip.new()
	add_child(tooltip)
	inventory_panel.item_hovered.connect(tooltip.show_item)
	inventory_panel.belt_slot_pressed.connect(_on_belt_slot_pressed)
	panels.changed.connect(_light_buttons)
	inventory_panel.item_unhovered.connect(tooltip.hide_item)
	cursor = UiCursor.new()
	cursor.size_in_bag = inventory_panel.picture_size
	add_child(cursor)
	UiTheme.no_focus(inventory_panel)
	UiTheme.no_focus(character_panel)
	for p: Control in [character_panel, stash_panel, inventory_panel]:
		p.minimum_size_changed.connect(_settle_soon.bind(p))
		p.visibility_changed.connect(_settle_soon.bind(p))
	panels.changed.connect(func(_left, _right): _place_checkpoints())

func _ready() -> void:
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_on_size_changed)
		_on_size_changed()

func _on_size_changed() -> void:
	var vp := get_viewport()
	if vp and bar:
		var s: Vector2 = vp.get_visible_rect().size
		bar.layout_for(s)   # the bar itself is full-rect by anchors
		_layout_panels(s)
		message_line.layout(free_rect())

# The picture between the enemy bar and the lower bar, and between the open side panels.
func free_rect() -> Rect2:
	var top: float = touch_rect.position.y if touch else bar.enemy_bar.get_rect().end.y
	var left := touch_rect.position.x
	var right: float = touch_rect.end.x if touch else bar.screen.x
	var bottom: float = touch_rect.end.y if touch else bar.hud_top()
	for p in [character_panel, spellbook_panel, quest_panel, stash_panel]:
		if p.visible:
			left = maxf(left, p.get_rect().end.x)
	if inventory_panel.visible:
		right = minf(right, inventory_panel.position.x)
	if message_log.visible:
		right = minf(right, message_log.position.x)
	return Rect2(left, top, maxf(right - left, 0.0), maxf(bottom - top, 0.0))

# Side panels: left and right edges, from the top down to just above the slot blocks.
func _layout_panels(s: Vector2) -> void:
	var m := 16.0
	var k := 1.0 if touch else UiScale.of(s)
	for p: Control in [character_panel, stash_panel, spellbook_panel, quest_panel, inventory_panel, message_log, speedbook, tooltip, checkpoint_panel]:
		if p:
			UiScale.fit(p, k)
	inventory_panel.place_items(k)
	stash_panel.place_items(k)
	# Panels size to their content (height 0 = minimum); the quest log and the spellbook scroll, the book has all the space above the bar.
	for p: Control in [character_panel, stash_panel, inventory_panel]:
		if p:
			_settle(p)
	for p: Control in [spellbook_panel, quest_panel]:
		if p:
			var w: float = p.custom_minimum_size.x
			var room: float = maxf(bar.top_over(m, m + w) - 8.0 - WINDOWS_TOP, 320.0)
			p.position = Vector2(m, WINDOWS_TOP)
			p.size = Vector2(w, room if p == spellbook_panel else minf(room, 620.0 * k))
	place_message_log()
	_place_checkpoints()

const WINDOWS_TOP := 112.0          # below the FPS / OSD line (y ~ 90) in the top-left corner
var _to_settle := {}                # windows whose content asked for another size in this frame

func _settle_soon(p: Control) -> void:
	if _to_settle.is_empty():
		_settle_all.call_deferred()
	_to_settle[p] = true

func _settle_all() -> void:
	var all := _to_settle.keys()
	_to_settle.clear()
	for p: Control in all:
		if p.visible:
			_settle(p)

# A window as high as what is in it: it ends over the bar. Where it would not, it begins higher, and at last it gets smaller.
func _settle(p: Control) -> void:
	if touch or bar.screen == Vector2.ZERO:
		return
	var full := UiScale.of(bar.screen)
	for turn in 2:                    # smaller letters may change the lines
		var now := UiScale.now(p)
		var w: float = p.custom_minimum_size.x
		var left: float = bar.screen.x - 16.0 - w if p == inventory_panel else 16.0
		var limit: float = bar.top_over(left, left + w) - 8.0
		var high := p.get_combined_minimum_size().y
		var k := clampf((limit - 12.0) / maxf(high / now, 1.0), full * 0.7, full)
		if turn == 0 and absf(k - now) > 0.015 * full:
			UiScale.fit(p, k)
			if p.has_method("place_items"):
				p.place_items(k)
			continue
		p.position = Vector2(left, clampf(limit - high, 8.0, WINDOWS_TOP)).round()
		p.size = Vector2(w, 0)
		return

# The message log: right edge, left of an open inventory, as high as the quest log.
func place_message_log() -> void:
	var width: float = message_log.custom_minimum_size.x
	var right: float = inventory_panel.position.x if inventory_panel.visible else bar.screen.x
	var left: float = maxf(right - 16.0 - width, 16.0)
	var room: float = bar.top_over(left, left + width) - 8.0 - WINDOWS_TOP
	var height: float = clampf(room, 320.0, 620.0 * width / MessageLog.WIDTH)
	message_log.position = Vector2(left, WINDOWS_TOP)
	message_log.size = Vector2(width, height)

# The other windows make room for the list when it opens. The phone has its own (touch_checkpoints.gd).
func _on_checkpoints_changed(list: Dictionary) -> void:
	if touch:
		return
	if not list.is_empty() and not checkpoint_panel.visible:
		speedbook.close()
		message_log.close()
		panels.close_all()
		tooltip.hide_item()
	checkpoint_panel.apply(list)
	_place_checkpoints()

# At the left edge, over the bar, and never more than a quarter of the picture (owner, 2026-12-30).
func _place_checkpoints() -> void:
	if touch or not checkpoint_panel.visible:
		return
	var m := 16.0
	var w := minf(CheckpointPanel.WIDE * UiScale.now(checkpoint_panel), bar.screen.x / 4.0)
	checkpoint_panel.position = Vector2(m, WINDOWS_TOP)
	checkpoint_panel.size = Vector2(w, maxf(bar.top_over(m, m + w) - 8.0 - WINDOWS_TOP, 320.0))

func _make_pause_label() -> Label:
	var l := Label.new()
	l.name = "PauseLabel"
	l.text = "Pause"
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.grow_vertical = Control.GROW_DIRECTION_BOTH
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UiTheme.font())
	l.add_theme_font_size_override("font_size", 44)
	l.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	l.visible = false
	return l

# A pause is a modal state of the engine without rows. The modal root stays hidden for it, so that the key that ends
# the pause still reaches the engine; only the word is shown.
func _on_modal_changed(kind: int, payload: Dictionary) -> void:
	pause_label.visible = kind == HudModel.MODAL_ROUTE_ROW_MENU and int(payload.get("mtype", 0)) == 1 \
			and (payload.get("items", []) as Array).is_empty() and not bool(payload.get("dead", false))

func set_bridge(bridge) -> void:
	diablo_bridge = bridge
	_caps.clear()
	model.set_bridge(bridge)
	bar.bridge = bridge
	panels.bridge = bridge
	inventory_panel.bridge = bridge
	character_panel.bridge = bridge
	spellbook_panel.bridge = bridge
	quest_panel.bridge = bridge
	stash_panel.bridge = bridge
	speedbook.bridge = bridge
	message_line.set_bridge(bridge)
	cursor.bridge = bridge
	_held.clear()
	_tell_whose_keys()

# The engine's own key list rests while this HUD has the keyboard.
func _tell_whose_keys() -> void:
	if _bm("set_host_keys"):
		diablo_bridge.set_host_keys(not touch)

## On a phone the touch HUD (scripts/ui/touch/) stands in the bar's place; model, panels and messages stay these.
func set_touch(on: bool) -> void:
	touch = on
	_live = false
	bar.visible = false
	model.want(&"pact", not on)     # touch_demons.gd asks for itself
	_tell_whose_keys()
	if on:
		panels.left_views.clear()   # its own sheets show what PanelManager has open
		panels.right_view = null

func bar_wanted() -> bool:
	return _live if touch else bar.visible

func _bm(m: String) -> bool:
	if diablo_bridge == null:
		return false
	if not _caps.has(m):
		_caps[m] = diablo_bridge.has_method(m)
	return _caps[m]

func _in_game() -> bool:
	if diablo_bridge == null:
		return false
	if _bm("is_engine_ready") and not diablo_bridge.is_engine_ready():
		return false
	return not _bm("is_game_running") or diablo_bridge.is_game_running()

func _process(delta: float) -> void:
	bar.follow_keys()
	inventory_panel.follow_keys()
	var live := visible and _in_game()
	if bar_wanted() != live:
		_live = live
		bar.visible = live and not touch
		if live:
			model.reset()
			panels.refresh()   # panel nodes were hidden while not in game; show what the manager has open
		else:
			tooltip.hide_item()
	if not live:
		cursor.reset()
		inventory_panel.visible = false
		character_panel.visible = false
		spellbook_panel.visible = false
		quest_panel.visible = false
		stash_panel.visible = false
		speedbook.close()
		message_line.clear()
		message_log.close()
		return
	_check_native_handover()
	model.poll(delta)
	if not _hover_info.is_empty():
		_place_hover()            # the picture moves under it
	panels.tick()
	message_line.layout(free_rect())
	message_line.poll(delta)
	# A targeting cursor (identify, repair, recharge, oil ...) needs the inventory: open it, as the old HUD did.
	if not touch and panels.right == PanelManager.RIGHT_NONE and _bm("get_cursor_id"):
		var cid: int = diablo_bridge.get_cursor_id()
		if cid > 1 and cid < 12:
			panels.set_right(PanelManager.RIGHT_INVENTORY)
	var vp := get_viewport()
	cursor.update_cursor(vp.get_mouse_position() if vp else Vector2.ZERO)
	_shadow_verify()

func set_target_monster(monster_id: int) -> void:
	model.set_target_monster(monster_id)

# Tooltip of a ground item whose data the caller holds. Only suites call it since the 3D sandbox went (2026-12-22):
# the game shows the item the engine says is under the cursor.
func show_ground_item_tooltip(item_data: Dictionary, screen_pos: Vector2) -> void:
	_ground_tooltip = true
	var info: Dictionary = diablo_bridge.get_character_info() if _bm("get_character_info") else {}
	tooltip.show_ground_item(item_data, info, screen_pos)

func hide_ground_item_tooltip() -> void:
	if _ground_tooltip:
		_ground_tooltip = false
		tooltip.hide_item()

# What the engine names in the world: a thing on the floor, stairs, a portal. Inventory hovers come from the panels
# themselves; monsters have the enemy bar; a phone has touch_way.gd and the names on the floor.
func _on_hover_changed(info: Dictionary) -> void:
	_hover_info = {} if touch or bool(info.get("is_monster", false)) or bool(info.get("is_inventory", false)) else info
	if _ground_tooltip:
		return
	if _hover_info.is_empty():
		tooltip.hide_item()
		return
	_place_hover()

# The name stands above the mouse; over the stairs or the portal it speaks of; and over the thing itself when a pad chose
# it, because the mouse lies anywhere then.
func _place_hover() -> void:
	if _ground_tooltip:
		return
	var vp := get_viewport()
	var mp: Vector2 = vp.get_mouse_position() if vp else Vector2.ZERO
	var at := mp + Vector2(-20, -6)
	var by_mouse := true
	var v = view.call() if view.is_valid() else null
	var target: Dictionary = diablo_bridge.get_cursor_target() if v != null and _bm("get_cursor_target") else {}
	if not target.is_empty():
		var zoom: float = v.camera_zoom()
		var cell: Vector2 = v.screen_of_cell(Vector2(target["x"], target["y"]))
		by_mouse = cell.distance_to(mp) <= PAD_CHOSE_PX * zoom
		var is_way: bool = target["item"] < 0 and target["object"] < 0 and target["monster"] < 0 and target["player"] < 0
		if is_way or not by_mouse:
			var he: Vector2i = diablo_bridge.get_player_tile_pos() if is_way and _bm("get_player_tile_pos") else Vector2i(-9, -9)
			var stands_there := maxi(absi(he.x - int(target["x"])), absi(he.y - int(target["y"]))) <= 1
			at = cell + Vector2(-20, -(NAME_OVER_HERO_PX if stands_there else NAME_OVER_PX) * zoom)
	if checkpoint_panel.visible or _over_hud(mp if by_mouse else at):
		tooltip.hide_item()
	elif tooltip.visible and at == _hover_at and _hover_info == _hover_shown:
		pass
	else:
		_hover_at = at
		_hover_shown = _hover_info
		tooltip.show_item(_hover_info, at)

## Where a line of the upper left corner stands so that no window covers it: on a low screen they reach up there.
func beside_windows(line: Rect2) -> Vector2:
	for c in [character_panel, spellbook_panel, quest_panel, stash_panel]:
		if c.visible and c.get_rect().intersects(line):
			return Vector2(c.get_rect().end.x + 12.0, line.position.y)
	return line.position

func _over_hud(p: Vector2) -> bool:
	for c in [inventory_panel, character_panel, spellbook_panel, quest_panel, stash_panel, speedbook, message_log]:
		if c.visible and c.get_global_rect().has_point(p):
			return true
	return bar.covers(p)

# Optimistic potion delta from a native item-use prediction (_shadow_use); other nodes find the HUD by the d1de_hud group.
func apply_optimistic_item_delta(hp_delta: int, mana_delta: int, seq_at_push: int) -> void:
	if hp_delta == 0 and mana_delta == 0:
		return
	model.note_optimistic(hp_delta, mana_delta, seq_at_push)

# --- panels still owned by the old HUD (replaced in Tasks 8-11) ----------------------------------------------

# The bar's buttons of the open windows are lit.
func _light_buttons(left: int, right: int) -> void:
	var open := [{PanelManager.LEFT_CHARACTER: &"character", PanelManager.LEFT_SPELLBOOK: &"spellbook", PanelManager.LEFT_QUESTS: &"quests"}.get(left, &"")]
	if right == PanelManager.RIGHT_INVENTORY:
		open.append(&"inventory")
	if _map_shown:
		open.append(&"automap")
	bar.show_open(open)

## From game_map.gd: the small or the big map is on the screen.
func map_is_shown(on: bool) -> void:
	_map_shown = on
	_light_buttons(panels.left, panels.right)

func open_character() -> void:
	panels.set_left(PanelManager.LEFT_CHARACTER)

func open_inventory() -> void:
	panels.set_right(PanelManager.RIGHT_INVENTORY)

func _is_inventory_open() -> bool:
	return panels.right == PanelManager.RIGHT_INVENTORY

func _toggle_speedbook() -> void:
	if speedbook.visible:
		speedbook.close()
	else:
		_choose_for(speedbook.READY)

## The Speedbook for one place of the bar: speedbook.READY (the right mouse button) or 0 to 3. The same place again closes it.
## A place without a spell asks for one this way, by its key and by a click (owner, 2026-12-28).
func _choose_for(which: int) -> void:
	if speedbook.visible and speedbook.place == which:
		speedbook.close()
		return
	speedbook.set_spells(_spells, _active_spell.x, _active_spell.y)
	speedbook.open_for(which, bar.speedbook_place())
	bar.choosing_for(which)

func _on_skills_changed(active_spell: int, active_type: int, spells: Array) -> void:
	_spells = spells
	_active_spell = Vector2i(active_spell, active_type)
	if speedbook.visible:
		speedbook.set_spells(spells, active_spell, active_type)

# --- input ---------------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible or not bar_wanted():
		return
	if event is InputEventMouseButton and (_handle_mouse(event) or _leaves_speedbook(event)):
		var vpm := get_viewport()
		if vpm:
			vpm.set_input_as_handled()
		return
	if event is InputEventKey and _handle_key(event):
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()

# The keys of the game (Rule #7), as the player set them (KeyMap). Returns true when handled.
func _handle_key(ev: InputEventKey) -> bool:
	if not ev.pressed:
		return _let_go(KeyMap.code_of(ev))
	if ev.echo:
		return false
	if _bm("is_game_running") and not diablo_bridge.is_game_running():
		return false
	if _bm("is_text_input_active") and diablo_bridge.is_text_input_active():
		return false
	var action := KeyMap.action_for(ev)
	if action != "" and action != "look":        # that one is bridge_receiver.gd's
		return _do(action, KeyMap.code_of(ev))
	var kc := ev.keycode
	if kc == KEY_ESCAPE and _cancel_targeting():
		return true
	if kc == KEY_ESCAPE and checkpoint_panel.visible and not _modal_active():
		diablo_bridge.close_checkpoint_list()
		return true
	if kc == KEY_ESCAPE and speedbook.visible:
		speedbook.close()
		return true
	if kc == KEY_ESCAPE and message_log.visible and not _modal_active():
		message_log.close()
		if panels.any_open():
			panels.close_all()
		return true
	if kc == KEY_ESCAPE and panels.any_open():
		_cancel_targeting()
		panels.close_all()
		return true
	return false

func _do(action: String, keycode: int) -> bool:
	match action:
		"potion_life", "potion_mana", "potion_rejuv":
			if _bm("use_smart_potion"):
				diablo_bridge.use_smart_potion(["potion_life", "potion_mana", "potion_rejuv"].find(action))
		"town_portal":
			if _bm("use_smart_town_portal"):
				diablo_bridge.use_smart_town_portal()
		"speedbook":
			_toggle_speedbook()
		"character":
			panels.toggle_left(PanelManager.LEFT_CHARACTER)
		"inventory":
			panels.toggle_right(PanelManager.RIGHT_INVENTORY)
		"spellbook":
			panels.toggle_left(PanelManager.LEFT_SPELLBOOK)
		"quests":
			panels.toggle_left(PanelManager.LEFT_QUESTS)
		"messages":
			if not _modal_active():
				message_log.toggle()
		_ when action.begins_with("quick_") and action.get_slice("_", 1).is_valid_int():
			var slot := int(action.get_slice("_", 1)) - 1
			if slot < 4 and _speedbook_bind(slot):
				pass
			elif slot < 4 and bar.visible and bar.quick_spell_data[slot].is_empty() and not _modal_active():
				_choose_for(slot)
			elif _bm("quick_cast_hotkey"):
				diablo_bridge.quick_cast_hotkey(slot)
		_ when action.begins_with("belt_"):
			_use_hud_belt_slot(int(action.get_slice("_", 1)) - 1)
		_:
			if action == "close":
				if _modal_active():
					return false              # it is a key of the dialog then
				speedbook.close()
				message_log.close()
				panels.close_all()
			_hold(KeyMap.engine_action(action), keycode)
	return true

# What the engine does itself hears of the key's press and of its end: some last as long as the key is held.
var _held := {}            # keycode -> the engine's action

func _hold(name_there: String, keycode: int) -> void:
	if not _held.has(keycode) and _bm("run_key_action"):
		_held[keycode] = name_there
		diablo_bridge.run_key_action(name_there, true)

func _let_go(keycode: int) -> bool:
	if not _held.has(keycode):
		return false
	diablo_bridge.run_key_action(_held[keycode], false)
	_held.erase(keycode)
	return true

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:      # the end of a key is not told to a window in the back
		for keycode in _held.keys():
			_let_go(keycode)

# A store, a dialog, the game menu, the gold question.
func _modal_active() -> bool:
	return _bm("is_modal_active") and diablo_bridge.is_modal_active()

# A right click while a targeting cursor (identify, repair, ...) is up cancels it (DevilutionX parity).
func _handle_mouse(ev: InputEventMouseButton) -> bool:
	if not ev.pressed or ev.button_index != MOUSE_BUTTON_RIGHT:
		return false
	if _bm("is_text_input_active") and diablo_bridge.is_text_input_active():
		return false
	return _cancel_targeting()

# A click outside the speedbook and the bar closes the speedbook (as the old ribbon did). A right one does no more than that:
# the next one casts.
func _leaves_speedbook(ev: InputEventMouseButton) -> bool:
	if not ev.pressed or not speedbook.visible or speedbook.get_global_rect().has_point(ev.position) or bar.covers(ev.position):
		return false
	speedbook.close()
	return ev.button_index == MOUSE_BUTTON_RIGHT

func send_key(sdl_key: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if _bm("send_key_event"):
		diablo_bridge.send_key_event(sdl_key, true)
		if tree:
			tree.create_timer(0.06).timeout.connect(func():
				if diablo_bridge:
					diablo_bridge.send_key_event(sdl_key, false))
	elif _bm("send_input"):
		diablo_bridge.send_input(3, sdl_key, 1, sdl_key, 0)
		if tree:
			tree.create_timer(0.06).timeout.connect(func():
				if diablo_bridge:
					diablo_bridge.send_input(3, sdl_key, 0, sdl_key, 0))

# A left click the GUI did not take (the world) while an item is on the cursor drops it (moved from d1de_hud.gd).
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not bar_wanted():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _bm("has_held_item") and diablo_bridge.has_held_item() and _bm("drop_held_item"):
			diablo_bridge.drop_held_item()
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if bar.visible and bar.right_is_empty() and not _modal_active() and not (_bm("has_held_item") and diablo_bridge.has_held_item()):
			if not speedbook.visible:
				_choose_for(speedbook.READY)
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()

# 1-4 while hovering a spell in the speedbook binds it to that quick slot (and selects it), as before.
func _speedbook_bind(slot_idx: int) -> bool:
	if not speedbook.visible:
		return false
	var sp: Dictionary = speedbook.hovered_spell()
	if sp.is_empty():
		return false
	var sid := int(sp.get("id", 0))
	var stype := int(sp.get("type", 0))
	if _bm("bind_spell_hotkey"):
		diablo_bridge.bind_spell_hotkey(sid, stype, slot_idx)
	if _bm("select_spell"):
		diablo_bridge.select_spell(sid, stype)
	return true

func _cancel_targeting() -> bool:
	if _bm("get_cursor_id"):
		var cid: int = diablo_bridge.get_cursor_id()
		if cid > 1 and cid < 12:
			if _bm("cancel_targeting_cursor"):
				diablo_bridge.cancel_targeting_cursor()
			return true
	return false

# A place of the bar: what its key does. A skill is cast by a left click, at the nearest enemy, for the pointer is on the bar;
# a right click brings the Speedbook for this place, and a second one takes it away (owner, 2026-12-30).
func _on_place_pressed(name_: StringName, button: int) -> void:
	if diablo_bridge == null or name_ == &"attack" or button not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if _cancel_targeting():
		return
	if name_ == &"right" or name_ in bar.QUICK:
		var place: int = speedbook.READY if name_ == &"right" else bar.QUICK.find(name_)
		var nothing_there: bool = bar.right_is_empty() if place == speedbook.READY else bar.quick_spell_data[place].is_empty()
		if button == MOUSE_BUTTON_RIGHT or nothing_there:
			_choose_for(place)
			return
		speedbook.close()
		if _bm("cast_from_bar"):
			diablo_bridge.cast_from_bar(RIGHT_BUTTON if place == speedbook.READY else place)
	elif button != MOUSE_BUTTON_LEFT:
		return
	elif name_ == &"menu":
		send_key(KEY_OF_MENU)
	else:
		_do(name_, KEY_NONE)
		_let_go(KEY_NONE)         # a click is a key pressed and let go

# Belt: LMB drinks, or moves the item while the inventory is open / an item is held / Shift; RMB drinks.
func _on_belt_slot_pressed(idx: int, button: int, shift: bool) -> void:
	if diablo_bridge == null:
		return
	if _cancel_targeting():
		return
	if button == MOUSE_BUTTON_LEFT:
		var has_held := false
		if _bm("get_player_hold_item"):
			has_held = not diablo_bridge.get_player_hold_item().is_empty()
		if _is_inventory_open() or has_held or shift:
			if _bm("click_belt_slot"):
				diablo_bridge.click_belt_slot(idx)
		else:
			_use_hud_belt_slot(idx)
	elif button == MOUSE_BUTTON_RIGHT:
		_use_hud_belt_slot(idx)

# --- belt use with the native handover / shadow authority path (moved from d1de_hud.gd, Rule #8) -------------

func use_belt_item(idx: int) -> void:
	_use_hud_belt_slot(idx)

func _use_hud_belt_slot(idx: int) -> void:
	if diablo_bridge == null or not _bm("use_belt_slot"):
		return
	var items: Array = diablo_bridge.get_belt_items() if _bm("get_belt_items") else []
	var fx: Dictionary = {}
	if idx >= 0 and idx < items.size():
		var item: Dictionary = items[idx]
		var type = item.get("type", 0)
		var iname = str(item.get("name", "")).to_lower()
		# Scrolls of Identify and oils target an item in the inventory: open it right away.
		if not touch and ((type == 8 and (int(item.get("spell_id", 0)) == SPELL_IDENTIFY or "identify" in iname)) or type == 9):
			open_inventory()
		_shadow_use(item)
		fx = _native_handover(item)
	if not fx.is_empty():
		diablo_bridge.use_belt_slot_native(idx,
			int(fx.misc_id), int(fx.hp_mode), int(fx.hp_delta),
			int(fx.mana_mode), int(fx.mana_delta),
			int(fx.str), int(fx.mag), int(fx.dex), int(fx.vit))
	else:
		diablo_bridge.use_belt_slot(idx)
	_shadow_verify()

# Right-click use from the inventory panel (moved from d1de_inventory.gd _push_use_inventory). slot_type 0 = equipment
# slot, 1 = backpack cell, 2 = inventory list index. Same shadow / native-handover path as the belt (Rule #8).
func use_inventory_item(slot_type: int, idx: int, item: Dictionary) -> void:
	if diablo_bridge == null or not _bm("use_inventory_slot"):
		return
	_shadow_use(item)
	var fx := _native_handover(item)
	if not fx.is_empty() and _bm("use_inventory_slot_native"):
		diablo_bridge.use_inventory_slot_native(slot_type, idx,
			int(fx.misc_id), int(fx.hp_mode), int(fx.hp_delta),
			int(fx.mana_mode), int(fx.mana_delta),
			int(fx.str), int(fx.mag), int(fx.dex), int(fx.vit))
	else:
		diablo_bridge.use_inventory_slot(slot_type, idx)
	_shadow_verify()

func _player_state() -> Dictionary:
	if diablo_bridge == null:
		return {}
	return {
		"hp": diablo_bridge.get_player_hp() if _bm("get_player_hp") else 0,
		"max_hp": diablo_bridge.get_player_max_hp() if _bm("get_player_max_hp") else 1,
		"mana": diablo_bridge.get_player_mana() if _bm("get_player_mana") else 0,
		"max_mana": diablo_bridge.get_player_max_mana() if _bm("get_player_max_mana") else 1,
		"hp_raw": diablo_bridge.get_player_hp_raw() if _bm("get_player_hp_raw") else 0,
		"max_hp_raw": diablo_bridge.get_player_max_hp_raw() if _bm("get_player_max_hp_raw") else 0,
		"mana_raw": diablo_bridge.get_player_mana_raw() if _bm("get_player_mana_raw") else 0,
		"max_mana_raw": diablo_bridge.get_player_max_mana_raw() if _bm("get_player_max_mana_raw") else 0,
		"item_flags": diablo_bridge.get_player_item_flags() if _bm("get_player_item_flags") else 0,
		"class": diablo_bridge.get_player_class() if _bm("get_player_class") else 0,
		"spell_levels": {},
	}

func _auth() -> Node:
	if logic_authority == null:
		if is_inside_tree():
			logic_authority = get_node_or_null("/root/logic_authority")
		if logic_authority == null:
			logic_authority = preload("res://scripts/logic/d1_logic_authority.gd").new()
	return logic_authority

func _shadow_use(item: Dictionary) -> void:
	if diablo_bridge == null or item.is_empty():
		return
	var auth = _auth()
	if auth == null or auth.get_authority("inventory_item_use") == auth.AUTH_CPP:
		return
	var ctx = {"hellfire": diablo_bridge.is_hellfire() if _bm("is_hellfire") else false}
	if not ItemLogic.is_usable(item, ctx):
		return
	var seq_now = diablo_bridge.get_last_action_seq() if _bm("get_last_action_seq") else 0
	var pstate = _player_state()
	if auth.is_validation_enabled():
		_pending_prediction = {"item": item, "before": pstate, "seq_before": seq_now,
			"deadline": Time.get_ticks_msec() + 2000}
	# AUTH_NATIVE: the native prediction drives the orbs at once (optimistic delta until the engine catches up)
	if auth.get_authority("inventory_item_use") == auth.AUTH_NATIVE:
		var seed_val = diablo_bridge.get_rng_seed() if _bm("get_rng_seed") else 12345
		var pred_now = ItemLogic.predict_use_item(item, pstate, RngClass.new(seed_val), ctx)
		var d_hp := int(pred_now.get("effects", {}).get("hp", 0))
		var d_mana := int(pred_now.get("effects", {}).get("mana", 0))
		apply_optimistic_item_delta(d_hp, d_mana, seq_now)

func _shadow_verify() -> void:
	var auth = _auth()
	if auth != null and not auth.validation_enabled:
		_pending_prediction = {}
		return
	if _pending_prediction.is_empty() or diablo_bridge == null:
		return
	var seq_before := int(_pending_prediction.get("seq_before", 0))
	var cur_seq = diablo_bridge.get_last_action_seq() if _bm("get_last_action_seq") else 0
	if cur_seq <= seq_before:
		if Time.get_ticks_msec() > int(_pending_prediction.get("deadline", 0)):
			_pending_prediction = {}
		return
	var item: Dictionary = _pending_prediction.get("item", {})
	var before: Dictionary = _pending_prediction.get("before", {})
	var ctx = {"hellfire": diablo_bridge.is_hellfire() if _bm("is_hellfire") else false}
	var act_seed = diablo_bridge.get_last_action_rng_seed() if _bm("get_last_action_rng_seed") else 12345
	var pred = ItemLogic.predict_use_item(item, before, RngClass.new(act_seed), ctx)
	var after = _player_state()
	var native_result = {"hp": pred["effects"]["hp"], "mana": pred["effects"]["mana"]}
	var cpp_result = {"hp": after["hp"] - before["hp"], "mana": after["mana"] - before["mana"]}
	var ok = _auth().record("inventory_item_use", native_result, cpp_result)
	print("[PARITY] %s  native=%s cpp=%s seed=%d%s" % [
		"OK" if ok else "MISMATCH", native_result, cpp_result, act_seed,
		"  [rng]" if pred["rng_dependent"] else "  [deterministic]"])
	_pending_prediction = {}

## Native item-use handover: ask the mirror what this consumable does; {} means the engine decides.
## Only AUTH_NATIVE + deterministic effects (d1_item_logic.NATIVE_HANDOVER_MISC); the engine still mutates.
func _native_handover(item: Dictionary) -> Dictionary:
	if item.is_empty() or diablo_bridge == null:
		return {}
	var auth = _auth()
	if auth == null or auth.get_authority("inventory_item_use") != auth.AUTH_NATIVE:
		return {}
	var ctx = {"hellfire": diablo_bridge.is_hellfire() if _bm("is_hellfire") else false}
	return ItemLogic.native_handover_request(item, _player_state(), ctx)

## Watchdog: a non-zero delta in the engine's dropped-decision counter demotes the subsystem to AUTH_SHADOW.
func _check_native_handover() -> void:
	if diablo_bridge == null or not _bm("get_native_item_fallbacks"):
		return
	var seen := int(diablo_bridge.get_native_item_fallbacks())
	if _native_item_fallbacks_seen < 0:
		_native_item_fallbacks_seen = seen
		return
	if seen == _native_item_fallbacks_seen:
		return
	_native_item_fallbacks_seen = seen
	var auth = _auth()
	if auth != null:
		auth.set_authority("inventory_item_use", auth.AUTH_SHADOW)
	print("[HUD] NATIVE item-use fallback #%d -> inventory_item_use demoted to SHADOW" % seen)
