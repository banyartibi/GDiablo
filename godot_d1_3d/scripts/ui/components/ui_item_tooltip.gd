extends PanelContainer
# R-5 new HUD: floating item tooltip (name, divider, stats). A top-level panel that follows the
# hovered item; the border and divider are recoloured with the item's quality. Built once in
# _init(); show_item()/hide_item() only swap properties. Never takes mouse events.

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const COLOR_NORMAL := Color(0.92, 0.90, 0.85)
const COLOR_MAGIC := Color(0.38, 0.68, 1.0)
const COLOR_UNIQUE := Color(1.0, 0.84, 0.30)
const COLOR_UNUSABLE := Color(1.0, 0.32, 0.32)
const COLOR_CLASS := Color(0.98, 0.62, 0.36)     # what a thing does for this hero alone: a Warlock's flail
const KEEP_OFF_PX := 6.0
const LINES := 18
const WIDEST := 440.0           # px of a line; a longer one is broken
const LINE_PX := 13
## What the engine's text leaves out, by the engine's _iMiscId.
const ABOUT := {
	2: "Restores all life", 3: "Restores part of your life", 6: "Restores part of your mana", 7: "Restores all mana", 10: "Raises strength for good",
	11: "Raises magic for good", 12: "Raises dexterity for good", 13: "Raises vitality for good", 18: "Restores part of life and mana", 19: "Restores all life and mana",
	21: "Casts its spell once", 22: "Casts its spell once", 24: "Teaches its spell", 31: "Raises a weapon's chance to hit", 32: "Greatly raises a weapon's chance to hit",
	33: "Raises a weapon's damage", 34: "Greatly raises a weapon's damage, not a bow's", 35: "Lowers what an item asks for", 36: "Restores part of an item's durability",
	37: "Raises an item's durability", 38: "Makes an item indestructible", 39: "Raises armor", 40: "Greatly raises armor", 44: "Raises all attributes for good",
	47: "A trap of fire", 48: "A trap of lightning", 49: "A trap of much lightning", 50: "A trap of much fire", 51: "A trap that turns to stone",
}

var title_label: Label
var stat_labels: Array[Label] = []      # one for each line; the last takes what is left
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

	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 3)
	box.add_child(lines)
	for i in LINES:
		var line := Label.new()
		line.add_theme_font_override("font", UiTheme.font())
		line.add_theme_font_size_override("font_size", LINE_PX)
		line.add_theme_color_override("font_color", UiTheme.TEXT)
		line.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.focus_mode = Control.FOCUS_NONE
		line.visible = false
		lines.add_child(line)
		stat_labels.append(line)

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
	var misc := int(item.get("misc_id", 0))
	if ABOUT.has(misc):
		return ABOUT[misc] + "\n" + ("[Right Click] Read" if misc in [21, 22, 24] else "[Right Click] Use" if misc > 24 else "[Right Click] Drink")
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
	_show_lines(stats, item.get("powers", []), item.get("class_lines", []))
	divider.visible = stats != ""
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

# What a prefix, a suffix or a unique item's nature adds is blue (owner, 2026-12-27): it did not stand out from the rest.
func _show_lines(stats: String, powers: Array, class_lines: Array = []) -> void:
	var lines := stats.split("\n", false)
	if lines.size() > LINES:
		lines = lines.slice(0, LINES - 1) + PackedStringArray(["\n".join(lines.slice(LINES - 1))])
	for i in LINES:
		var label := stat_labels[i]
		label.visible = i < lines.size()
		label.text = broken(GameLanguage.line(lines[i])) if label.visible else ""
		var colour := UiTheme.TEXT
		if label.visible:
			colour = COLOR_MAGIC if is_power(lines[i], powers) else COLOR_CLASS if lines[i] in class_lines else UiTheme.TEXT
		if label.get_theme_color("font_color") != colour:
			label.add_theme_color_override("font_color", colour)

## The text with a line break wherever it would grow wider than WIDEST.
static func broken(text: String) -> String:
	if UiTheme.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LINE_PX).x <= WIDEST:
		return text
	var paragraph := TextParagraph.new()
	paragraph.width = WIDEST
	paragraph.add_string(text, UiTheme.font(), LINE_PX)
	var out := PackedStringArray()
	for i in paragraph.get_line_count():
		var part := paragraph.get_line_range(i)
		out.append(text.substr(part.x, part.y - part.x).strip_edges())
	return "\n".join(out)

static func is_power(line: String, powers: Array) -> bool:
	return line.trim_prefix(FLOOR_MARK) in powers

func stats_text() -> String:
	return "\n".join(stat_labels.filter(func(l): return l.visible).map(func(l): return l.text))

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
		"stats_formatted": "\n".join(PackedStringArray(ground_lines(item_data, char_info))), "powers": ground_powers(item_data), "can_use": true}, at)
	# centred directly above the ground label, below it near the top edge (as the old ground tooltip)
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var x := clampf(at.x - size.x * 0.5, 12.0, maxf(vp.x - size.x - 12.0, 12.0))
	var y := at.y - size.y - 14.0
	if y < 12.0:
		y = at.y + 24.0
	_stand(Vector2(x, y))

const FLOOR_MARK := "• "

static func ground_powers(d: Dictionary) -> Array:
	return Array(str(d.get("magic_desc", "")).split(" | ")).map(func(p): return p.strip_edges()).filter(func(p): return p != "")

static func ground_lines(d: Dictionary, char_info: Dictionary) -> Array:
	var lines: Array = []
	var type_desc := str(d.get("type_desc", ""))
	if type_desc != "":
		lines.append("★ %s ★" % GameLanguage.say(type_desc).to_upper())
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
	for r in [["req_str", "str_now", "Str"], ["req_dex", "dex_now", "Dex"], ["req_mag", "mag_now", "Mag"], ["req_vit", "vit_now", "Vit"]]:
		var need: int = int(d.get(r[0], 0))
		if need > 0:
			var have: int = int(char_info.get(r[1], 0))
			var txt := "%s: %d" % [GameLanguage.say(r[2]), need]
			reqs.append(("(! " + txt + " !)") if have > 0 and have < need else txt)
	if not reqs.is_empty():
		lines.append(GameLanguage.say("Requires: ") + " • ".join(PackedStringArray(reqs)))
	for power in ground_powers(d):
		lines.append(FLOOR_MARK + power)
	var val: int = int(d.get("value", 0))
	if val > 0:
		lines.append(GameLanguage.say("Sell Value: %d Gold") % val)
	lines.append("[ Left Click to Pick Up ]")
	return lines