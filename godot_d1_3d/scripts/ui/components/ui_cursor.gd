extends Control
# R-5 new HUD: the held-item software cursor, a port of the old d1de_hud cursor. A full-rect
# IGNORE overlay holding one TextureRect for the held item, plus the engine's hardware cursor
# (golden gauntlet / targeting cursors) via Input.set_custom_mouse_cursor(). Built once in _init().

const TEX_SCROLL: Texture2D = preload("res://assets/icons/items/13.png")

var bridge = null
var held: TextureRect
var last_id := -1

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	held = TextureRect.new()
	held.mouse_filter = Control.MOUSE_FILTER_IGNORE
	held.z_index = 250
	held.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	held.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	held.visible = false
	held.top_level = true
	held.focus_mode = Control.FOCUS_NONE
	add_child(held)

func reset() -> void:
	held.visible = false
	if last_id != -1:
		Input.set_custom_mouse_cursor(null)
		last_id = -1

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
		var tex: Texture2D = null
		if bridge.has_method("get_cursor_texture"):
			tex = bridge.get_cursor_texture(cid)
		if tex != null:
			held.texture = tex
			held.size = tex.get_size()
			held.global_position = mouse_pos - tex.get_size() * 0.5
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