extends SceneTree

# Plan item 144 (owner, 2026-12-28): the settings show only what does something in the look on screen. The Legacy filters are for
# Legacy; relief, wet floor and soft torchlight for Legacy with the Definitive Effects on, and go off with them; the mist and the
# 3D picture's own upscaler for the Definitive Edition, whose quality only with FSR 2. Phone: test_touch_options.gd.

const Rows = preload("res://scripts/ui/visual_rows.gd")
const Upscaler = preload("res://scripts/platform/upscaler_3d.gd")
const RenderQuality = preload("res://scripts/platform/render_quality.gd")
const MapLook = preload("res://scripts/ui/map/map_look.gd")
const Pref = preload("res://scripts/art_style_pref.gd")
const OptionsPanel = preload("res://scripts/ui/panels/options_panel.gd")
const Dialog = preload("res://scenes/menu/settings_dialog.tscn")
const Receiver = preload("res://scripts/bridge_receiver.gd")
const FILE := "user://test_visual_settings.cfg"

const EFFECT_ROWS := ["Soft Torchlight", "Surface Relief Mode", "Wet Floor"]
const ALWAYS := ["look", "Definitive Effects", "Atmospheric Fog", "Color Profile", "HDR Glow Level", "map"]

var _failed := false


func _check(ok: bool, what: String) -> void:
	print(("  PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_failed = true


class Bridge extends Node:
	var saved := 0
	var entries := [
		{"id": 0, "key": "Soft Torchlight", "name": "Soft Torchlight", "type": 0, "bool_val": true},
		{"id": 1, "key": "Atmospheric Fog", "name": "Atmospheric Fog", "type": 1, "list_index": 0, "list_options": ["OFF", "Mist"]},
		{"id": 2, "key": "Color Profile", "name": "Color Profile", "type": 1, "list_index": 0, "list_options": ["OFF", "Dark"]},
		{"id": 3, "key": "HDR Glow Level", "name": "Engine HDR Glow", "type": 1, "list_index": 0, "list_options": ["OFF", "1.0x"]},
		{"id": 4, "key": "Upscaler Mode", "name": "Upscaler", "type": 1, "list_index": 0, "list_options": ["xBRZ", "SDF", "Kuwahara", "Native"]},
		{"id": 5, "key": "Surface Relief Mode", "name": "3D Surface Relief", "type": 1, "list_index": 1, "list_options": ["OFF", "Mode 1"]},
		{"id": 6, "key": "Wet Floor", "name": "Wet Floor", "type": 0, "bool_val": true},
		{"id": 7, "key": "Definitive Effects", "name": "Definitive Effects", "type": 0, "bool_val": true}]
	func get_settings_categories() -> Array: return [{"id": 3, "key": "Definitive Edition", "name": "Definitive Edition"}]
	func get_settings_entries(cat: int) -> Array: return entries.duplicate(true) if cat == 3 else []
	func set_setting_bool(_cat: int, id: int, on: bool) -> void: entries[id]["bool_val"] = on
	func set_setting_list(_cat: int, id: int, at: int) -> void: entries[id]["list_index"] = at
	func save_settings() -> void: saved += 1
	# what bridge_receiver.gd reads
	func get_d1de_effects() -> bool: return entries[7]["bool_val"]
	func get_d1de_torchlight() -> bool: return entries[0]["bool_val"]
	func get_d1de_relief_mode() -> int: return entries[5]["list_index"]
	func get_d1de_wet_floor() -> bool: return entries[6]["bool_val"]
	func get_d1de_fog_level() -> int: return 1
	func get_d1de_upscaler_mode() -> int: return 2


class Host extends Node:
	var definitive := false
	var picture := Vector2i(0, 0)
	func get_graphics_style_label() -> String: return Pref.CHOICE_NAMES[1 if definitive else 0]
	func toggle_graphics_style() -> String:
		definitive = not definitive
		return get_graphics_style_label()
	func get_floor_mist() -> bool: return true
	func toggle_floor_mist() -> bool: return true
	func get_upscaler_3d() -> Vector2i: return picture
	func set_upscaler_3d(kind: int, quality: int) -> void: picture = Vector2i(kind, quality)


func _initialize() -> void:
	_rules()
	_kept()
	_drawn()
	_effects_lead()
	_grade_follows_theme()
	await _panel()
	await _menu()
	print("test_visual_settings FAILED" if _failed else "ALL PASS: test_visual_settings")
	quit(1 if _failed else 0)


func _grade_follows_theme() -> void:
	_check(Receiver.effective_color_profile(1, 5) == 1, "gothic outside hell")
	_check(Receiver.effective_color_profile(1, 12) == 1, "caves stay gothic")
	_check(Receiver.effective_color_profile(1, 13) == 2, "hell burns crimson")
	_check(Receiver.effective_color_profile(1, 16) == 2, "deep hell burns crimson")
	_check(Receiver.effective_color_profile(0, 15) == 0, "vanilla untouched")
	_check(Receiver.effective_color_profile(3, 15) == 3, "manual cyan untouched")
	_check(Receiver.effective_color_profile(1, -999) == 1, "no level yet: menu choice")


func _rules() -> void:
	var shown := func(definitive: bool, effects: bool, upscaler: int) -> Array:
		return Rows.ORDER.filter(func(id): return Rows.shows(id, definitive, effects, upscaler) and not id in ALWAYS)
	_check(ALWAYS.all(func(id): return id in Rows.ORDER and Rows.shows(id, true, false, -1) and Rows.shows(id, false, false, -1)), "six rows are always there")
	_check(shown.call(false, true, Upscaler.FSR2) == ["Upscaler Mode"] + EFFECT_ROWS, "Legacy, effects on: %s" % [shown.call(false, true, Upscaler.FSR2)])
	_check(shown.call(false, false, Upscaler.FSR2) == ["Upscaler Mode"], "Legacy, effects off: %s" % [shown.call(false, false, Upscaler.FSR2)])
	_check(shown.call(true, true, Upscaler.NATIVE) == ["upscaler", "mist"], "Definitive Edition: %s" % [shown.call(true, true, Upscaler.NATIVE)])
	_check(shown.call(true, false, Upscaler.FSR2) == ["upscaler", "quality_3d", "mist"], "with FSR 2: %s" % [shown.call(true, false, Upscaler.FSR2)])
	_check(shown.call(true, true, Upscaler.FINE) == ["upscaler", "mist"], "150%% has no levels: %s" % [shown.call(true, true, Upscaler.FINE)])
	_check(shown.call(true, true, -1) == ["mist"], "a phone has no upscaler of its own: %s" % [shown.call(true, true, -1)])


func _kept() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	Upscaler.load_choice(FILE)
	_check(Upscaler.chosen == Upscaler.NATIVE and Upscaler.quality == Upscaler.QUALITY, "at first the picture is as it was")
	Pref.save_style(Pref.LEGACY, FILE)
	Upscaler.choose(Upscaler.FSR2, Upscaler.PERFORMANCE, FILE)
	Upscaler.chosen = Upscaler.NATIVE
	Upscaler.quality = Upscaler.QUALITY
	Upscaler.load_choice(FILE)
	_check(Upscaler.chosen == Upscaler.FSR2 and Upscaler.quality == Upscaler.PERFORMANCE, "the choice comes back")
	_check(Pref.load_style(FILE, "user://none.ini") == Pref.LEGACY, "the look beside it is untouched")
	var cfg := ConfigFile.new()
	cfg.set_value("view", "upscaler_3d", 9)
	cfg.set_value("view", "quality_3d", -4)
	cfg.save(FILE)
	Upscaler.load_choice(FILE)
	_check(Upscaler.chosen == Upscaler.NATIVE and Upscaler.quality == Upscaler.QUALITY, "nonsense in the file is the default")
	_check(Upscaler.QUALITY_NAMES[Upscaler.PERFORMANCE] == "Performance (50%)" and Upscaler.PERFORMANCE == 2, "the numbers in players' files mean what they did before Native AA came")
	MapLook.load_choice(FILE)
	_check(MapLook.clear == 50, "the map is half see-through at first")
	MapLook.clear = 80
	MapLook.save(FILE)
	MapLook.clear = 0
	MapLook.load_choice(FILE)
	_check(MapLook.clear == 80, "how much is seen through it comes back")
	var before := [MapLook.big_ground(), MapLook.shade(), MapLook.backing(), MapLook.lines()]
	MapLook.clear = 100
	_check([MapLook.big_ground(), MapLook.shade(), MapLook.backing()] == [0.0, 0.0, 0.0] and MapLook.lines() >= 0.5, "at 100% only the lines are left")
	MapLook.clear = 20
	_check(range(4).all(func(i): return [MapLook.big_ground(), MapLook.shade(), MapLook.backing(), MapLook.lines()][i] > before[i]), "less see-through: more of everything")
	MapLook.clear = 50
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))


# What the 3D picture gets.
func _drawn() -> void:
	var v := SubViewport.new()
	root.add_child(v)
	var state := func() -> Array: return [v.scaling_3d_mode, snappedf(v.scaling_3d_scale, 0.01), v.msaa_3d, v.screen_space_aa]
	var was := Upscaler.possible
	Upscaler.possible = true
	var today := [Viewport.SCALING_3D_MODE_BILINEAR, 1.0, Viewport.MSAA_2X, Viewport.SCREEN_SPACE_AA_FXAA]
	Upscaler.chosen = Upscaler.NATIVE
	RenderQuality.fit(v)
	_check(state.call() == today, "Native: every pixel, as until now %s" % [state.call()])
	Upscaler.chosen = Upscaler.FSR2
	for i in 4:
		Upscaler.quality = i
		RenderQuality.fit(v)
		_check(state.call() == [Viewport.SCALING_3D_MODE_FSR2, [0.67, 0.59, 0.5, 1.0][i], Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED], "FSR 2, level %d: %s" % [i, state.call()])
	Upscaler.chosen = Upscaler.FINE
	RenderQuality.fit(v)
	_check(state.call() == [Viewport.SCALING_3D_MODE_BILINEAR, 1.5, Viewport.MSAA_2X, Viewport.SCREEN_SPACE_AA_FXAA], "150%%: %s" % [state.call()])
	RenderQuality.shared().hold(0.75)
	RenderQuality.fit(v)
	_check(state.call() == [today[0], 0.75, today[2], today[3]], "a measurement has its own size: %s" % [state.call()])
	RenderQuality.shared().release()
	Upscaler.possible = false
	RenderQuality.fit(v)
	_check(state.call() == today, "where FSR 2 cannot run the choice does nothing: %s" % [state.call()])
	Upscaler.possible = was
	Upscaler.chosen = Upscaler.NATIVE
	Upscaler.quality = Upscaler.QUALITY
	v.free()


# The Definitive Effects are the master switch of three others.
func _effects_lead() -> void:
	var receiver = load("res://scripts/bridge_receiver.gd").new()
	var bridge := Bridge.new()
	receiver.diablo_bridge = bridge
	var on: Dictionary = receiver.picture_settings()
	_check(on["torch"] and on["relief"] == 1 and on["wet"] and on["fog"] == 1 and on["upscaler"] == 2, "with the effects on as each is set: %s" % [on])
	bridge.entries[7]["bool_val"] = false
	var off: Dictionary = receiver.picture_settings()
	_check(not off["torch"] and off["relief"] == 0 and not off["wet"], "off, these three are off: %s" % [off])
	_check(off["fog"] == 1 and off["upscaler"] == 2 and off["color"] == on["color"] and off["hdr"] == on["hdr"], "the others stay")
	receiver.free()
	bridge.free()


func _panel() -> void:
	var host := Host.new()
	root.add_child(host)
	var bridge := Bridge.new()
	host.add_child(bridge)
	var panel := OptionsPanel.new()
	panel.brightness_host = host
	panel.bridge = bridge
	root.add_child(panel)
	await process_frame
	panel.show()
	panel.refresh_values()
	var shown := func() -> Array: return Rows.ORDER.filter(func(id): return not id in ALWAYS and panel.rows.has(id) and panel.rows[id].visible)
	var press := func(id: String) -> void: panel.rows[id].find_children("*", "Button", true, false)[0].pressed.emit()
	var text := func(id: String) -> String: return panel.rows[id].find_children("*", "Button", true, false)[0].text
	_check(Rows.ORDER.all(func(id): return panel.rows.has(id)), "the panel has every row: %s" % [panel.rows.keys()])
	_check(shown.call() == ["Upscaler Mode"] + EFFECT_ROWS, "Esc, Options in Legacy: %s" % [shown.call()])
	await process_frame
	var high: float = panel.find_child("OptBox", true, false).size.y
	press.call("Definitive Effects")
	_check(shown.call() == ["Upscaler Mode"], "effects off, three rows less: %s" % [shown.call()])
	await process_frame
	await process_frame
	_check(panel.find_child("OptBox", true, false).size.y < high - 60, "and the box is lower: %.0f, before %.0f" % [panel.find_child("OptBox", true, false).size.y, high])
	press.call("Definitive Effects")
	_check(shown.call() == ["Upscaler Mode"] + EFFECT_ROWS, "and back")
	press.call("look")
	_check(host.definitive and shown.call() == ["upscaler", "mist"], "Definitive Edition: %s" % [shown.call()])
	_check(text.call("upscaler") == "Native", "its picture is as it was: %s" % text.call("upscaler"))
	press.call("upscaler")
	_check(host.picture == Vector2i(Upscaler.FSR2, 0) and text.call("upscaler") == "AMD FSR 2" and shown.call() == ["upscaler", "quality_3d", "mist"], "FSR 2 brings its levels: %s" % [shown.call()])
	press.call("quality_3d")
	_check(host.picture == Vector2i(Upscaler.FSR2, 1) and text.call("quality_3d") == "Balanced (59%)", "the next level: %s" % text.call("quality_3d"))
	press.call("upscaler")
	_check(host.picture == Vector2i(Upscaler.FINE, 1) and shown.call() == ["upscaler", "mist"], "150%% has none: %s" % [shown.call()])
	press.call("upscaler")
	_check(host.picture == Vector2i(Upscaler.NATIVE, 1), "round again")
	host.picture = Vector2i(Upscaler.FSR2, Upscaler.PERFORMANCE)
	press.call("quality_3d")
	_check(host.picture.y == Upscaler.NATIVE_AA, "after the last level comes the first: %s" % text.call("quality_3d"))
	var slider: HSlider = panel.rows["map"].get_node("Slider")
	_check(slider.value == MapLook.clear, "the map's slider stands where it is")
	slider.value = 90
	_check(MapLook.clear == 90 and panel.rows["map"].get_node("ValueLabel").text == "90%", "and moves it at once")
	MapLook.clear = 50
	host.picture = Vector2i(-2, -2)
	panel.refresh_values()
	_check(shown.call() == ["mist"], "without FSR 2 on this computer no such row: %s" % [shown.call()])
	panel.queue_free()
	host.queue_free()


func _menu() -> void:
	var bridge := Bridge.new()
	root.add_child(bridge)
	var dlg = Dialog.instantiate()
	root.add_child(dlg)
	await process_frame
	Upscaler.possible = true
	Upscaler.chosen = Upscaler.NATIVE
	dlg.set_bridge(bridge)
	dlg.refresh_categories()
	var shown := func() -> Array: return Rows.ORDER.filter(func(id): return not id in ALWAYS and dlg.rows.has(id))
	var option := func(id: String) -> OptionButton: return dlg.rows[id].find_children("*", "OptionButton", true, false)[0]
	var pick := func(id: String, at: int) -> void:
		option.call(id).select(at)
		option.call(id).item_selected.emit(at)
	_check(dlg.rows.keys().filter(func(id): return id in Rows.ORDER) == Rows.ORDER.filter(func(id): return dlg.rows.has(id)), "one order everywhere: %s" % [dlg.rows.keys()])
	_check(shown.call() == ["upscaler", "mist"], "Settings, Definitive Edition: %s" % [shown.call()])
	pick.call("upscaler", Upscaler.FSR2)
	_check(Upscaler.chosen == Upscaler.FSR2 and shown.call() == ["upscaler", "quality_3d", "mist"], "FSR 2 brings its levels: %s" % [shown.call()])
	_check(option.call("quality_3d").item_count == 4 and option.call("quality_3d").selected == 1, "four of them, the second at first")
	pick.call("quality_3d", 0)
	_check(Upscaler.quality == Upscaler.NATIVE_AA and Upscaler.part() == 1.0, "the first: every pixel, only smoother (owner, 2026-12-28)")
	pick.call("quality_3d", 3)
	_check(Upscaler.quality == Upscaler.PERFORMANCE and option.call("quality_3d").selected == 3, "the last is taken")
	pick.call("map", 2)
	_check(MapLook.clear == 20 and option.call("map").item_count == 11, "the map, in tens")
	MapLook.clear = 50
	pick.call("look", 0)
	_check(shown.call() == ["Upscaler Mode"] + EFFECT_ROWS, "Legacy: %s" % [shown.call()])
	var check: CheckBox = dlg.rows["Definitive Effects"].find_children("*", "CheckBox", true, false)[0]
	check.button_pressed = false
	_check(not bridge.entries[7]["bool_val"] and shown.call() == ["Upscaler Mode"], "effects off: %s" % [shown.call()])
	pick.call("look", 1)
	_check(shown.call() == ["upscaler", "quality_3d", "mist"], "and back in the Definitive Edition: %s" % [shown.call()])
	Upscaler.chosen = Upscaler.NATIVE
	Upscaler.quality = Upscaler.QUALITY
	Upscaler.possible = false
	dlg.refresh_categories()
	_check(shown.call() == ["mist"], "no upscaler where it cannot run: %s" % [shown.call()])
	dlg.queue_free()
	bridge.queue_free()
	await process_frame
