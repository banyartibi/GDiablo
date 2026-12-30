extends Control
# R-5 new HUD: the thing in the hero's hand under the mouse, with its picture of the bag and as large as there (owner,
# 2026-12-30), plus the engine's hardware cursor (golden gauntlet / targeting cursors) via Input.set_custom_mouse_cursor().
# Built once in _init().

const UiPicture = preload("res://scripts/ui/components/ui_picture.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")

const TEX_SCROLL: Texture2D = preload("res://assets/icons/items/13.png")

var bridge = null
var held: UiPicture
var size_in_bag := Callable()      # (cells wide, cells high) -> Vector2: inventory_panel.gd's picture_size()
var last_id := -1
var _held_as := []                 # what the engine said it is: its picture, and the state of the bag then
var _thing := {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	held = UiPicture.new()
	held.z_index = 250
	held.visible = false
	held.top_level = true
	held.focus_mode = Control.FOCUS_NONE
	add_child(held)

func reset() -> void:
	held.visible = false
	if last_id != -1:
		Input.set_custom_mouse_cursor(null)
		last_id = -1

# The engine writes all of a thing's lines for the answer: asked again only when another one may have come into the hand.
func _in_hand(cid: int) -> Dictionary:
	if not bridge.has_method("get_player_hold_item"):
		return {}
	var now := [cid, int(bridge.get_inventory_version()) if bridge.has_method("get_inventory_version") else 0]
	if now != _held_as or _thing.is_empty():
		_held_as = now
		_thing = bridge.get_player_hold_item()
	return _thing

func update_cursor(mouse_pos: Vector2) -> void:
	if bridge == null or not bridge.has_method("get_cursor_id"):
		reset()
		return
	var cid: int = int(bridge.get_cursor_id())
	var has_item := false
	if bridge.has_method("has_held_item"):
		has_item = bool(bridge.has_held_item())

	if has_item or cid >= 12:
		# Held item: software cursor TextureRect centred on the mouse; the hardware cursor stays
		# the authentic Diablo gauntlet pointing at the item.
		var thing := _in_hand(cid)
		var tex: Texture2D = IconProvider.item_icon(bridge, thing) if not thing.is_empty() else null
		var room := Vector2.ZERO
		if tex != null and size_in_bag.is_valid():
			room = size_in_bag.call(int(thing.get("cell_w", 1)), int(thing.get("cell_h", 1)))
		elif bridge.has_method("get_cursor_texture"):        # no picture of our own
			tex = bridge.get_cursor_texture(cid)
			room = tex.get_size() if tex != null else room
		if tex != null:
			held.size = room
			held.icon = tex
			held.global_position = (mouse_pos - room * 0.5).round()
			held.visible = true
		else:
			held.visible = false
		if last_id != 1:
			var hand: Texture2D = null
			if bridge.has_method("get_cursor_texture"):
				hand = bridge.get_cursor_texture(1)
			if hand != null:
				Input.set_custom_mouse_cursor(hand, Input.CURSOR_ARROW, Vector2(1, 1))
			else:
				Input.set_custom_mouse_cursor(null)
			last_id = 1
		return

	# No held item: hide the software cursor, then follow the engine's cursor id.
	held.visible = false
	if cid == last_id:
		return

	if cid > 1 and cid < 12:
		# Targeting cursors (2 identify .. 11 hourglass); id 2 falls back to the local scroll PNG.
		var tex: Texture2D = null
		if bridge.has_method("get_cursor_texture"):
			tex = bridge.get_cursor_texture(cid)
		if tex == null and cid == 2:
			tex = TEX_SCROLL
		if tex != null:
			last_id = cid
			var hotspot := Vector2(4, 4)
			if cid == 9:
				hotspot = tex.get_size() * 0.5
			Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, hotspot)
		else:
			last_id = -1
			Input.set_custom_mouse_cursor(null)
	else:
		# Normal gameplay cursor: the golden gauntlet.
		var hand: Texture2D = null
		if bridge.has_method("get_cursor_texture"):
			hand = bridge.get_cursor_texture(1)
		if hand != null:
			last_id = cid
			Input.set_custom_mouse_cursor(hand, Input.CURSOR_ARROW, Vector2(1, 1))
		else:
			last_id = -1
			Input.set_custom_mouse_cursor(null)

func _exit_tree() -> void:
	reset()