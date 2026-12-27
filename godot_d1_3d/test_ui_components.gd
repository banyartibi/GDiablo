extends SceneTree

# R-5 new HUD: theme, slot, orb, line and icon provider (plan 2026-12-06-r5-new-hud.md, Task 2). Engine-free.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const UiSlot = preload("res://scripts/ui/components/ui_slot.gd")
const UiOrb = preload("res://scripts/ui/components/ui_orb.gd")
const UiLine = preload("res://scripts/ui/components/ui_line.gd")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

class MockBridge extends RefCounted:
	var item_texture_calls := 0
	var spell_icon_calls := 0

	func get_item_texture(curs_id: int) -> Texture2D:
		item_texture_calls += 1
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.8, 0.5, 0.2, 1.0))
		return ImageTexture.create_from_image(img)

	func get_spell_icon_texture(spell_id: int, spell_type: int) -> Texture2D:
		spell_icon_calls += 1
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.2, 0.5, 0.8, 1.0))
		return ImageTexture.create_from_image(img)

func _count_children(n: Node) -> int:
	var c := 0
	for ch in n.get_children(true):
		c += 1 + _count_children(ch)
	return c

func _tex() -> Texture2D:
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return ImageTexture.create_from_image(img)

func _initialize() -> void:
	# --- slot ---
	var slot = UiSlot.new()
	root.add_child(slot)
	var before := _count_children(slot)
	for v in [[_tex(), "F1", 3, "12", true, false], [null, "Q", 0, "", false, true]]:
		slot.set_icon(v[0])
		slot.set_key_label(v[1])
		slot.set_count(v[2])
		slot.set_badge(v[3])
		slot.set_highlight(v[4])
		slot.set_usable(v[5])
	check("slot setters never change child count", _count_children(slot) == before and before > 0)

	slot.set_count(3)
	check("slot count shows 3", slot.count_label.visible and slot.count_label.text == "3")
	slot.set_count(0)
	check("slot count hides at zero", not slot.count_label.visible)

	slot.set_highlight(true)
	var sb = slot.get_theme_stylebox("panel")
	check("slot highlight swaps style", sb is StyleBoxFlat and sb.border_color == UiTheme.GOLD_ACTIVE)
	slot.set_highlight(false)
	sb = slot.get_theme_stylebox("panel")
	check("slot plain style has gold border", sb is StyleBoxFlat and sb.border_color == UiTheme.GOLD)

	slot.set_icon(_tex())
	slot.set_usable(false)
	check("slot unusable tints icon", slot.icon_rect.modulate == Color(1, 0.35, 0.35))
	slot.set_usable(true)
	check("slot usable restores icon", slot.icon_rect.modulate == Color(1, 1, 1))
	check("slot has no focus", slot.focus_mode == Control.FOCUS_NONE)
	# unchanged values must not touch the node (a theme override re-set relayouts the slot: R-4 lag)
	var c0: int = slot.change_count
	slot.set_highlight(slot.highlighted)
	slot.set_icon(slot.icon_rect.texture)
	slot.set_usable(slot.usable)
	slot.set_count(0)
	slot.set_badge("")
	slot.set_key_label(slot.key_label.text)
	check("unchanged values change nothing", slot.change_count == c0)
	slot.set_highlight(not slot.highlighted)
	check("a real change counts", slot.change_count == c0 + 1)

	# --- orb ---
	var orb = UiOrb.new()
	root.add_child(orb)
	orb.set_values(86, 86)
	check("orb full is 1.0", is_equal_approx(orb.fill, 1.0))
	# item 92: glass, liquid and ring are one shader; a renamed uniform would leave the globe full and red for ever
	var orb_code: String = (orb.liquid.material as ShaderMaterial).shader.code
	for uniform_name in ["fill", "top_color", "bottom_color"]:
		check("orb shader takes " + uniform_name, orb_code.contains(" %s :" % uniform_name))
	check("orb draws no second ring over the shader's", not orb.has_method("_draw") or orb.get_script().source_code.find("func _draw") == -1)
	orb.set_values(12, 27)
	check("orb fill 12/27", absf(orb.fill - 12.0 / 27.0) < 0.001)
	check("orb label text", orb.value_label.text == "12 / 27")
	orb.set_values(5, 0)
	check("orb zero max clamps to 1.0", is_equal_approx(orb.fill, 1.0))
	# the Warlock (item 105): his demons lock the top part of the glass; the liquid is counted from the whole
	orb.set_held(0.25)
	orb.set_values(60, 60)
	check("orb with a locked quarter is full at three quarters", is_equal_approx(orb.fill, 0.75) and is_equal_approx(orb.held, 0.25))
	check("orb label says what is free", orb.value_label.text == "60 / 60")
	orb.set_values(30, 60)
	check("orb half of what is free", is_equal_approx(orb.fill, 0.375))
	check("orb shader takes held", orb_code.contains(" held :"))
	orb.set_held(0.0)
	check("orb unlocked again", is_equal_approx(orb.fill, 0.5))
	orb.set_values(-3, 10)
	check("orb negative clamps to 0", is_equal_approx(orb.fill, 0.0))
	var mana_orb = UiOrb.new()
	mana_orb.kind = "mana"
	root.add_child(mana_orb)
	check("mana orb uses mana colours", mana_orb.liquid.material is ShaderMaterial and mana_orb.top_color == UiTheme.MANA_TOP)

	# --- line ---
	var line = UiLine.new()
	root.add_child(line)
	line.set_ratio(1.7)
	check("line ratio clamps high", is_equal_approx(line.ratio, 1.0))
	line.set_ratio(-1.0)
	check("line ratio clamps low", is_equal_approx(line.ratio, 0.0))
	line.set_ratio(0.25)
	check("line ratio keeps 0.25", is_equal_approx(line.ratio, 0.25))

	# --- theme ---
	check("theme font is Cinzel", UiTheme.font() != null and UiTheme.font().resource_path.ends_with("Cinzel.ttf"))
	var own: Font = UiTheme.font().duplicate()
	own.fallbacks = []
	check("it has the Hungarian letters itself", Array("áéíóöőúüűÁÉÍÓÖŐÚÜŰ".split("")).all(func(c): return own.has_char(c.unicode_at(0))))
	check("the project's theme font is the same", ProjectSettings.get_setting("gui/theme/custom_font") == UiTheme.FONT_PATH)
	var th: Theme = UiTheme.make_theme()
	check("theme label colour", th.get_color("font_color", "Label") == UiTheme.TEXT)
	check("panel style fill", UiTheme.panel_style().bg_color == UiTheme.PANEL_FILL)
	check("panel corner radius 6", UiTheme.panel_style().corner_radius_top_left == 6)
	check("slot corner radius 4", UiTheme.slot_style(false).corner_radius_top_left == 4)
	check("slot highlight shadow", UiTheme.slot_style(true).shadow_size == 6)

	# --- icon provider ---
	IconProvider.clear_cache()
	var mb := MockBridge.new()
	var item := {"curs_id": 9999, "curs": 9999, "name": "Test Thing"}
	var t1 = IconProvider.item_icon(mb, item)
	var t2 = IconProvider.item_icon(mb, item)
	check("icon provider caches item icons", t1 != null and t1 == t2 and mb.item_texture_calls == 1)
	check("icon provider no curs no icon", IconProvider.item_icon(mb, {"curs_id": 0}) == null)
	var s1 = IconProvider.spell_icon(mb, 9998, 1)
	var s2 = IconProvider.spell_icon(mb, 9998, 1)
	check("icon provider caches spell icons", s1 != null and s1 == s2 and mb.spell_icon_calls == 1)
	check("icon provider heal potion icon", IconProvider.potion_icon(0) != null)
	check("icon provider portal icon", IconProvider.portal_icon() != null)
	IconProvider.clear_cache()
	IconProvider.item_icon(mb, item)
	check("icon provider clear_cache refetches", mb.item_texture_calls == 2)

	print("test_ui_components: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
