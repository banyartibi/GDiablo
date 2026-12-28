extends RefCounted
## The size of the PC's panels (plan item 116). They are built once, in the pixels of a 720p picture; on a larger one all they
## are made of is that much larger: the room they ask for, letters, gaps, places. Laid out anew and not stretched, so that the
## letters stay sharp. Of each control the first sizes are kept, so fit() can be called with any factor at any time.

const BASE := &"ui_base"
const FACTOR := &"ui_factor"
const FONT_SIZES: Array[StringName] = [&"font_size", &"normal_font_size"]
const GAPS: Array[StringName] = [&"separation", &"h_separation", &"v_separation", &"paragraph_separation", &"margin_left", &"margin_right",
	&"margin_top", &"margin_bottom"]
const SIDES := [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]


## How large the panels are on this screen.
static func of(screen: Vector2) -> float:
	return clampf(minf(screen.y / 900.0, screen.x / 1600.0), 1.0, 3.0)


## Makes a control and all in it `k` times as large as they were built. Its own place stays with whoever puts it there.
static func fit(root: Control, k: float) -> void:
	_fit(root, k, true)


## How large it is now.
static func now(c: Control) -> float:
	return float(c.get_meta(FACTOR, 1.0))


## A size that code changes later, in the pixels it was built in: "minimum", or a font size by its name.
static func put(c: Control, what: StringName, value: Variant) -> void:
	if c.has_meta(BASE):
		(c.get_meta(BASE) as Dictionary)[what] = value
		_apply(c, float(c.get_meta(FACTOR)))
	elif what == &"minimum":
		c.custom_minimum_size = value
	else:
		c.add_theme_font_size_override(what, value)


static func _fit(c: Control, k: float, root: bool) -> void:
	if not c.has_meta(BASE):
		if k != 1.0:
			c.set_meta(BASE, _sizes(c, root))
	if c.has_meta(BASE) and float(c.get_meta(FACTOR, 0.0)) != k:
		_apply(c, k)
	for child in c.get_children():
		if child is Control:
			_fit(child, k, false)


static func _sizes(c: Control, root: bool) -> Dictionary:
	var out := {&"minimum": c.custom_minimum_size}
	for n in FONT_SIZES:
		if c.has_theme_font_size_override(n) or (n == &"font_size" and (c is Button or c is Label)):
			out[n] = c.get_theme_font_size(n)
	for n in GAPS:
		if c.has_theme_constant_override(n):
			out[n] = c.get_theme_constant(n)
	if not root and not c.get_parent() is Container:
		out[&"offsets"] = SIDES.map(func(side: Side) -> float: return c.get_offset(side))
	var box := c.get_theme_stylebox(&"panel") if c.has_theme_stylebox_override(&"panel") else null
	if box != null and box.content_margin_left > 0.0:
		out[&"box"] = [box, SIDES.map(func(side: Side) -> float: return box.get_content_margin(side))]
	return out


static func _apply(c: Control, k: float) -> void:
	var base: Dictionary = c.get_meta(BASE)
	c.set_meta(FACTOR, k)
	for what: StringName in base:
		if what == &"minimum":
			c.custom_minimum_size = base[what] * k
		elif what == &"offsets":
			for side: Side in SIDES:
				c.set_offset(side, roundf(base[what][side] * k))
		elif what == &"box":
			for side: Side in SIDES:
				(base[what][0] as StyleBox).set_content_margin(side, base[what][1][side] * k)
		elif what in FONT_SIZES:
			c.add_theme_font_size_override(what, roundi(base[what] * k))
			c.update_minimum_size()   # a label that also got a new text in this frame would keep the room of its old letters
		else:
			c.add_theme_constant_override(what, roundi(base[what] * k))
	if c.has_method(&"scaled_to"):
		c.scaled_to(k)               # it draws its own frame
