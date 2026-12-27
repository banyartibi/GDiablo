extends PanelContainer
# R-5 new HUD: floating item tooltip (name, divider, stats). A top-level panel that follows the
# hovered item; the border and divider are recoloured with the item's quality. Built once in
# _init(); show_item()/hide_item() only swap properties. Never takes mouse events.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const COLOR_NORMAL := Color(0.92, 0.90, 0.85)
const COLOR_MAGIC := Color(0.38, 0.68, 1.0)
const COLOR_UNIQUE := Color(1.0, 0.84, 0.30)
const COLOR_UNUSABLE := Color(1.0, 0.32, 0.32)
const KEEP_OFF_PX := 6.0

var title_label: Label
var stats_label: Label
var divider: ColorRect
var keep_off := Callable()    # returns the places (Rect2) no tooltip may cover, from the top down: the frame rate

var _style: StyleBoxFlat

func _init() -> void:
	_style = UiTheme.panel_style()
	add_theme_stylebox_override("panel", _style)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.focus_mode = Control.FOCUS_NONE
	add_child(box)

	title_label = Label.new()
	title_label.add_theme_font_override("font", UiTheme.font())
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.add_theme_color_override("font_color", COLOR_NORMAL)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.focus_mode = Control.FOCUS_NONE
	box.add_child(title_label)

	divider = ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.focus_mode = Control.FOCUS_NONE
	box.add_child(divider)

	stats_label = Label.new()
	stats_label.add_theme_font_override("font", UiTheme.font())
	stats_label.add_theme_font_size_override("font_size", 13)
	stats_label.add_theme_color_override("font_color", UiTheme.TEXT)
	stats_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_label.focus_mode = Control.FOCUS_NONE
	box.add_child(stats_label)

	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 200
	top_level = true
	focus_mode = Control.FOCUS_NONE

## Port of the old format_item_stats(): one stat per line, "Dur: ", "Indestructible" and
## " Charges: " fragments split off their leading text. Same behaviour as the original, quirks kept.
static func format_stats(raw: String) -> String:
	if raw.strip_edges() == "":
		return ""
	var lines := raw.split("\n")
	var result_lines: Array[String] = []
	for l in lines:
		var line := String(l).strip_edges()
		if line.is_empty():
			continue
		var parts := line.split("  ")
		for part in parts:
			var p := String(part).strip_edges()
			if p.is_empty():
				continue
			if " Dur: " in p:
				var idx: int = p.find(" Dur: ")
				var p1 := p.substr(0, idx).strip_edges()
				var p2 := p.substr(idx + 1).strip_edges()
				if not p1.is_empty():
					result_lines.append(p1)
				if not p2.is_empty():
					result_lines.append(p2)
			elif " Indestructible" in p:
				var idx2: int = p.find(" Indestructible")
				var p1b := p.substr(0, idx2).strip_edges()
				var p2b := p.substr(idx2 + 1).strip_edges()
				if not p1b.is_empty():
					result_lines.append(p1b)
				if not p2b.is_empty():
					result_lines.append(p2b)
			elif " Charges: " in p:
				var idx3: int = p.find(" Charges: ")
				var p1c := p.substr(0, idx3).strip_edges()
				var p2c := p.substr(idx3 + 1).strip_edges()
				if not p1c.is_empty():
					result_lines.append(p1c)
				if not p2c.is_empty():
					result_lines.append(p2c)
			else:
				result_lines.append(p)
	return "\n".join(result_lines)

## The old right-click hint for items whose stats string is blank.
static func default_stats(item: Dictionary) -> String:
	var t := int(item.get("type", 0))
	match t:
		1:
			return "Restores partial Life\n[Right Click] Drink"
		2:
			return "Restores all Life\n[Right Click] Drink"
		3:
			return "Restores partial Mana\n[Right Click] Drink"
		4:
			return "Restores all Mana\n[Right Click] Drink"
		5:
			return "Restores partial Life & Mana\n[Right Click] Drink"
		6, 7:
			return "Restores all Life & Mana\n[Right Click] Drink"
		8:
			return "Single use spell scroll\n[Right Click] Cast"
		9:
			return "Oil\n[Right Click] Apply"
		10:
			return "Rune\n[Right Click] Cast"
	var name_l := str(item.get("name", ""))
	if name_l.contains("Potion of Healing"):
		return "Restores Life\n[Right Click] Drink"
	if name_l.contains("Potion of Mana"):
		return "Restores Mana\n[Right Click] Drink"
	if name_l.contains("Rejuvenation"):
		return "Restores Life & Mana\n[Right Click] Drink"
	if name_l.contains("Scroll of"):
		return "Spell scroll\n[Right Click] Cast"
	return ""

func show_item(item: Dictionary, at: Vector2) -> void:
	var item_name := str(item.get("name", "")).strip_edges()
	if item_name == "":
		hide_item()
		return
	var raw_stats := str(item.get("stats", ""))
	var stats := default_stats(item) if raw_stats.strip_edges() == "" else format_stats(raw_stats)
	if item.has("stats_formatted"):
		stats = str(item.stats_formatted)
	var quality := int(item.get("quality", 0))
	var col := COLOR_NORMAL
	if quality == 1:
		col = COLOR_MAGIC
	elif quality == 2:
		col = COLOR_UNIQUE
	if not bool(item.get("can_use", true)):
		col = COLOR_UNUSABLE
	title_label.text = item_name
	title_label.add_theme_color_override("font_color", col)
	stats_label.text = stats
	stats_label.visible = stats != ""
	divider.visible = stats_label.visible
	divider.color = Color(col.r, col.g, col.b, 0.6)
	if _style != null:
		_style.border_color = Color(col.r, col.g, col.b, 0.8)
	visible = true
	reset_size()
	var x := at.x + 20.0 - size.x * 0.5
	var y := at.y - size.y - 10.0
	if y < 15.0:
		y = at.y + 45.0
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var max_x := maxf(vp.x - size.x - 12.0, 12.0)
	x = clampf(x, 12.0, max_x)
	_stand(Vector2(x, y))

func _stand(at: Vector2) -> void:
	if keep_off.is_valid():
		for place: Rect2 in keep_off.call():
			if place.grow(KEEP_OFF_PX).intersects(Rect2(at, size)):
				at.y = place.end.y + KEEP_OFF_PX
	global_position = at

func hide_item() -> void:
	visible = false

# A ground item from its data dictionary (HUDRoot.show_ground_item_tooltip).
# `char_info` (get_character_info) marks unmet requirements.
func show_ground_item(item_data: Dictionary, char_info: Dictionary, at: Vector2) -> void:
	show_item({"name": str(item_data.get("name", "Item")), "quality": int(item_data.get("quality", 0)),
		"stats_formatted": "\n".join(PackedStringArray(ground_lines(item_data, char_info))), "can_use": true}, at)
	# centred directly above the ground label, below it near the top edge (as the old ground tooltip)
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var x := clampf(at.x - size.x * 0.5, 12.0, maxf(vp.x - size.x - 12.0, 12.0))
	var y := at.y - size.y - 14.0
	if y < 12.0:
		y = at.y + 24.0
	_stand(Vector2(x, y))

static func ground_lines(d: Dictionary, char_info: Dictionary) -> Array:
	var lines: Array = []
	var type_desc := str(d.get("type_desc", ""))
	if type_desc != "":
		lines.append("★ %s ★" % type_desc.to_upper())
	var min_dam: int = int(d.get("min_dam", 0))
	var max_dam: int = int(d.get("max_dam", 0))
	var ac: int = int(d.get("ac", 0))
	if max_dam > 0:
		lines.append(("DAMAGE: %d" % min_dam) if min_dam == max_dam else ("DAMAGE: %d - %d" % [min_dam, max_dam]))
	elif ac > 0:
		lines.append("ARMOR: %d" % ac)
	var max_dur: int = int(d.get("max_dur", 0))
	if max_dur > 0:
		lines.append("Durability: %d / %d" % [int(d.get("durability", 0)), max_dur])
	var reqs: Array = []
	for r in [["req_str", "str_now", "Str"], ["req_dex", "dex_now", "Dex"], ["req_mag", "mag_now", "Mag"]]:
		var need: int = int(d.get(r[0], 0))
		if need > 0:
			var have: int = int(char_info.get(r[1], 0))
			var txt := "%s: %d" % [r[2], need]
			reqs.append(("(! " + txt + " !)") if have > 0 and have < need else txt)
	if not reqs.is_empty():
		lines.append("Requires: " + " • ".join(PackedStringArray(reqs)))
	var magic := str(d.get("magic_desc", ""))
	for mp in magic.split(" | "):
		if mp.strip_edges() != "":
			lines.append("• " + mp.strip_edges())
	var val: int = int(d.get("value", 0))
	if val > 0:
		lines.append("Sell Value: %d Gold" % val)
	lines.append("[ Left Click to Pick Up ]")
	return lines