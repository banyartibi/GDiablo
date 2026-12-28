extends RefCounted
## Words on the stone HUD's plates (plan item 145): exactly in their place, on whole pixels, never too small to be read.

const LEAST := 9                 # no letter is smaller, in px


## `at`: the middle of the capital letters; with `align` right their right end, with left their left one. Letters of `px`; where
## `room` is given, smaller ones if they need more, and at last fewer.
static func write(label: Label, at: Vector2, px_wanted: float, room := 0.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := label.get_theme_font(&"font")
	var px := maxi(roundi(px_wanted), LEAST)
	if room > 0.0:
		while px > LEAST and wide(font, label.text, px) > room:
			px -= 1
		while label.text.length() > 1 and wide(font, label.text, px) > room:
			label.text = label.text.left(-1)
	label.add_theme_font_size_override(&"font_size", px)
	label.add_theme_constant_override(&"line_spacing", 0)       # half of it would stand over the line
	label.horizontal_alignment = align
	label.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
	label.custom_minimum_size = Vector2.ZERO
	label.size = Vector2(maxf(ceilf(wide(font, label.text, px)), room) + 2.0, 0)
	var left := at.x - (label.size.x / 2.0 if align == HORIZONTAL_ALIGNMENT_CENTER else label.size.x if align == HORIZONTAL_ALIGNMENT_RIGHT else 0.0)
	label.position = Vector2(roundf(left), roundf(at.y + 0.35 * px - font.get_ascent(px)))      # a Label counts with the highest of the fallback fonts too


static func wide(font: Font, text: String, px: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
