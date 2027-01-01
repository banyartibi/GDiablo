extends Control
## R-5b options panel — migrated from scenes/modals/native_modal_layer.gd (build :221-380, row
## builders :695-761, handlers :533-694, number formatting :924-933) before its retirement in
## Task 3b. A full-rect input blocker with a centered box: while it is open every key and click is
## swallowed, so the engine's menu (and e.g. "Quit Game") can never be triggered by accident.
##
## Rules kept: gamma notifies BOTH brightness_host.set_gamma_pct and the bridge's palette gamma
## (Rule #4); settings come from the engine's option lists; settings writes go through set_setting_bool/list +
## save_settings. Chrome is the shared UiTheme (inherited from modal_root) — no inline gothic
## styles. Settings reads happen only in refresh_values(), called when modal_root opens the panel.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const EngineSetting = preload("res://scripts/ui/engine_setting.gd")
const FpsLine = preload("res://scripts/platform/fps_line.gd")
const ArtStylePref = preload("res://scripts/art_style_pref.gd")
const Upscaler3D = preload("res://scripts/platform/upscaler_3d.gd")
const MapLook = preload("res://scripts/ui/map/map_look.gd")
const VisualRows = preload("res://scripts/ui/visual_rows.gd")

signal close_requested

const OPT_VOLUME_MIN := -1600   # D1 volume units: -1600 = mute, 0 = max
const OPT_VOLUME_MAX := 0
const OPT_GAMMA_MIN := 30       # vanilla gamma slider range (percent)
const OPT_GAMMA_MAX := 100
const OPT_SPEED_MIN := 20       # ticks per second
const OPT_SPEED_MAX := 50
const OPT_BRIGHTNESS_MIN := 50  # Godot-native global brightness (percent), via GameView post-process
const OPT_BRIGHTNESS_MAX := 150

var is_open := false
var bridge = null
var brightness_host = null   # bridge_receiver (owns GameView + global brightness)
var close_button: Button
var rows := {}                       # of the picture, by the ids of visual_rows.gd

var _box: PanelContainer
var _opt_music_slider: HSlider
var _opt_sound_slider: HSlider
var _opt_gamma_slider: HSlider
var _opt_brightness_slider: HSlider
var _opt_speed_slider: HSlider
var _opt_hd_button: Button = null
var _opt_mist_button: Button = null
var _opt_labels_button: Button = null
var _opt_torchlight_button: Button = null
var _opt_fog_button: Button = null
var _opt_color_button: Button = null
var _opt_hdr_button: Button = null
var _opt_upscaler_button: Button = null
var _opt_upscaler_3d_button: Button = null
var _opt_quality_3d_button: Button = null
var _opt_relief_button: Button = null
var _opt_wet_floor_button: Button = null
var _opt_effects_button: Button = null
var _opt_vsync_button: Button = null
var _opt_fps_limit_button: Button = null
var _opt_autosave_button: Button = null
var _opt_autosave_interval_button: Button = null
var _opt_show_fps_button: Button = null
var _opt_music_value: Label
var _opt_sound_value: Label
var _opt_gamma_value: Label
var _opt_brightness_value: Label
var _opt_speed_value: Label
var _options_refreshing := false

func set_bridge(b) -> void:
	bridge = b

func set_brightness_host(host) -> void:
	brightness_host = host

func _init() -> void:
	name = "OptionsPanel"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # swallow all mouse input over the screen
	visible = false

	var box := PanelContainer.new()
	box.name = "OptBox"
	_box = box
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_theme_stylebox_override("panel", UiTheme.panel_style())
	add_child(box)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "OptVBox"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("v_separation", 14)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(vbox)

	var title := Label.new()
	title.name = "OptionsTitle"
	title.text = "Options"
	title.custom_minimum_size = Vector2(400, 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UiTheme.font())
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(title)

	var hint := Label.new()
	hint.name = "OptionsHint"
	hint.text = "Changes apply immediately - Close with Esc"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", UiTheme.font())
	hint.add_theme_color_override("font_color", UiTheme.KEY_TEXT)
	hint.add_theme_font_size_override("font_size", 13)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(hint)

	var music_row := _add_option_row(vbox, "Music", 0, 100)
	_opt_music_slider = music_row.get_node("Slider")
	_opt_music_value = music_row.get_node("ValueLabel")
	_opt_music_slider.value_changed.connect(_on_opt_music_changed)

	var sound_row := _add_option_row(vbox, "Sound", 0, 100)
	_opt_sound_slider = sound_row.get_node("Slider")
	_opt_sound_value = sound_row.get_node("ValueLabel")
	_opt_sound_slider.value_changed.connect(_on_opt_sound_changed)

	var gamma_row := _add_option_row(vbox, "Gamma", OPT_GAMMA_MIN, OPT_GAMMA_MAX)
	_opt_gamma_slider = gamma_row.get_node("Slider")
	_opt_gamma_value = gamma_row.get_node("ValueLabel")
	_opt_gamma_slider.value_changed.connect(_on_opt_gamma_changed)

	# Godot-native global Brightness (SubViewport post-process) - independent of C++/palette gamma.
	var brightness_row := _add_option_row(vbox, "Brightness", OPT_BRIGHTNESS_MIN, OPT_BRIGHTNESS_MAX)
	_opt_brightness_slider = brightness_row.get_node("Slider")
	_opt_brightness_value = brightness_row.get_node("ValueLabel")
	_opt_brightness_slider.value_changed.connect(_on_opt_brightness_changed)

	var speed_row := _add_option_row(vbox, "Speed", OPT_SPEED_MIN, OPT_SPEED_MAX)
	_opt_speed_slider = speed_row.get_node("Slider")
	_opt_speed_value = speed_row.get_node("ValueLabel")
	_opt_speed_slider.value_changed.connect(_on_opt_speed_changed)

	# Only those that do something in the look on screen are visible (_show_rows()).
	_opt_hd_button = _picture_row(vbox, "Visuals", "look", _on_opt_hd_toggled)
	_opt_upscaler_button = _picture_row(vbox, "Upscaler", "Upscaler Mode", _on_opt_upscaler_cycled)
	_opt_upscaler_3d_button = _picture_row(vbox, "Upscaler", "upscaler", _on_opt_upscaler_3d_cycled)
	_opt_quality_3d_button = _picture_row(vbox, "3D Quality", "quality_3d", _on_opt_quality_3d_cycled)
	_opt_mist_button = _picture_row(vbox, "Floor Mist", "mist", _on_opt_mist_toggled)
	_opt_mist_button.name = "FloorMistButton"
	_opt_effects_button = _picture_row(vbox, "Definitive Effects", "Definitive Effects", _on_opt_d1de_effects_toggled)
	_opt_torchlight_button = _picture_row(vbox, "Soft Torchlight", "Soft Torchlight", _on_opt_torchlight_toggled)
	_opt_relief_button = _picture_row(vbox, "3D Surface Relief", "Surface Relief Mode", _on_opt_relief_cycled)
	_opt_wet_floor_button = _picture_row(vbox, "Wet Floor", "Wet Floor", _on_opt_wet_floor_toggled)
	_opt_fog_button = _picture_row(vbox, "Atmospheric Fog", "Atmospheric Fog", _on_opt_fog_cycled)
	_opt_color_button = _picture_row(vbox, "Color Profile", "Color Profile", _on_opt_color_cycled)
	_opt_hdr_button = _picture_row(vbox, "Engine HDR Glow", "HDR Glow Level", _on_opt_hdr_cycled)
	rows["map"] = _add_option_row(vbox, "Map Transparency", 0, 100)
	rows["map"].get_node("Slider").value_changed.connect(_on_opt_map_changed)

	var labels_row := _add_option_button_row(vbox, "Item Labels", "Off")
	_opt_labels_button = labels_row.get_node("Button")
	_opt_labels_button.name = "ItemLabelsButton"
	_opt_labels_button.pressed.connect(_on_opt_labels_toggled)

	var vsync_row := _add_option_button_row(vbox, "V-Sync", "On")
	_opt_vsync_button = vsync_row.get_node("Button")
	_opt_vsync_button.pressed.connect(_on_opt_vsync_toggled)

	var limit_row := _add_option_button_row(vbox, "FPS Limit", "Unlimited")
	_opt_fps_limit_button = limit_row.get_node("Button")
	_opt_fps_limit_button.pressed.connect(func(): _cycle_d1de_list(_opt_fps_limit_button, "Graphics", "FPS Limit"))

	var fps_row := _add_option_button_row(vbox, "Show FPS", "Off")
	_opt_show_fps_button = fps_row.get_node("Button")
	_opt_show_fps_button.pressed.connect(_on_opt_show_fps_toggled)

	var autosave_row := _add_option_button_row(vbox, "Autosave", "Off")
	_opt_autosave_button = autosave_row.get_node("Button")
	_opt_autosave_button.pressed.connect(func(): _toggle_d1de_bool(_opt_autosave_button, "Gameplay", "Autosave"))
	var interval_row := _add_option_button_row(vbox, "Autosave Interval (min)", "5")
	_opt_autosave_interval_button = interval_row.get_node("Button")
	_opt_autosave_interval_button.pressed.connect(func(): _cycle_d1de_list(_opt_autosave_interval_button, "Gameplay", "Autosave Interval"))

	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.text = "Close [Esc]"
	close_button.custom_minimum_size = Vector2(240, 38)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	close_button.add_theme_font_size_override("font_size", 16)
	close_button.pressed.connect(_on_close_pressed)
	vbox.add_child(close_button)

func _on_close_pressed() -> void:
	close_requested.emit()

# --- refresh + slider helpers (D1 volume units <-> percent display) ---

func refresh_values() -> void:
	if bridge == null:
		return
	_options_refreshing = true
	var mv := OPT_VOLUME_MIN
	var sv := OPT_VOLUME_MIN
	var g := 50
	var s := OPT_SPEED_MIN
	if bridge.has_method("get_music_volume"):
		mv = int(bridge.get_music_volume())
	if bridge.has_method("get_sound_volume"):
		sv = int(bridge.get_sound_volume())
	if brightness_host and brightness_host.has_method("get_gamma_pct"):
		g = clampi(int(brightness_host.get_gamma_pct()), OPT_GAMMA_MIN, OPT_GAMMA_MAX)
	elif bridge.has_method("get_gamma"):
		g = clampi(int(bridge.get_gamma()), OPT_GAMMA_MIN, OPT_GAMMA_MAX)
	if bridge.has_method("get_speed"):
		s = clampi(int(bridge.get_speed()), OPT_SPEED_MIN, OPT_SPEED_MAX)

	var mp := int(round(_vol_to_pct(mv)))
	var sp := int(round(_vol_to_pct(sv)))
	_opt_music_slider.value = float(mp)
	_opt_music_value.text = _volume_label(mp)
	_opt_sound_slider.value = float(sp)
	_opt_sound_value.text = _volume_label(sp)
	_opt_gamma_slider.value = float(g)
	_opt_gamma_value.text = "%d%%" % g
	_opt_speed_slider.value = float(s)
	_opt_speed_value.text = _speed_label(s)
	var b := 100
	if brightness_host and brightness_host.has_method("get_brightness"):
		b = clampi(int(brightness_host.get_brightness()), OPT_BRIGHTNESS_MIN, OPT_BRIGHTNESS_MAX)
	_opt_brightness_slider.value = float(b)
	_opt_brightness_value.text = "%d%%" % b
	rows["map"].get_node("Slider").value = MapLook.clear
	rows["map"].get_node("ValueLabel").text = "%d%%" % MapLook.clear
	if _opt_hd_button:
		if brightness_host and brightness_host.has_method("get_graphics_style_label"):
			_opt_hd_button.text = brightness_host.get_graphics_style_label()
	if _opt_mist_button and brightness_host and brightness_host.has_method("get_floor_mist"):
		_opt_mist_button.text = "On" if brightness_host.get_floor_mist() else "Off"
	_set_row_text(_opt_labels_button, "Gameplay", "Show Item Labels")
	_set_row_text(_opt_torchlight_button, "Definitive Edition", "Soft Torchlight")
	_set_row_text(_opt_fog_button, "Definitive Edition", "Atmospheric Fog")
	_set_row_text(_opt_color_button, "Definitive Edition", "Color Profile")
	_set_row_text(_opt_hdr_button, "Definitive Edition", "HDR Glow Level")
	_set_row_text(_opt_upscaler_button, "Definitive Edition", "Upscaler Mode")
	_set_row_text(_opt_relief_button, "Definitive Edition", "Surface Relief Mode")
	_set_row_text(_opt_wet_floor_button, "Definitive Edition", "Wet Floor")
	_set_row_text(_opt_effects_button, "Definitive Edition", "Definitive Effects")
	_set_row_text(_opt_vsync_button, "Graphics", "V-Sync")
	_set_row_text(_opt_fps_limit_button, "Graphics", "FPS Limit")
	_set_row_text(_opt_autosave_button, "Gameplay", "Autosave")
	_set_row_text(_opt_autosave_interval_button, "Gameplay", "Autosave Interval")
	_show_fps_choice()
	_show_rows()
	_options_refreshing = false

# After every change that brings or takes rows: the look, the Definitive Effects, the upscaler.
func _show_rows() -> void:
	var definitive: bool = not (brightness_host and brightness_host.has_method("get_graphics_style_label")) \
			or brightness_host.get_graphics_style_label() == ArtStylePref.CHOICE_NAMES[ArtStylePref.DEFINITIVE]
	var effects = _get_bridge_entry("Definitive Edition", "Definitive Effects")
	var picture := _upscaler_3d()
	for id in rows:
		rows[id].visible = VisualRows.shows(id, definitive, effects == null or bool(effects["bool_val"]), picture.x)
	if picture.x >= 0:
		_opt_upscaler_3d_button.text = Upscaler3D.NAMES[picture.x]
		_opt_quality_3d_button.text = Upscaler3D.QUALITY_NAMES[picture.y]
	_box.reset_size.call_deferred()      # it grows by itself, but does not shrink

func _upscaler_3d() -> Vector2i:
	return brightness_host.get_upscaler_3d() if brightness_host and brightness_host.has_method("get_upscaler_3d") else Vector2i(-2, -2)

func _pct_to_vol(pct: int) -> int:
	var v := OPT_VOLUME_MIN + pct * 16
	return clampi(v, OPT_VOLUME_MIN, OPT_VOLUME_MAX)

func _vol_to_pct(vol: int) -> float:
	return clampf((vol - OPT_VOLUME_MIN) / 16.0, 0.0, 100.0)

func _volume_label(pct: int) -> String:
	return "Off" if pct <= 0 else "%d%%" % pct

func _speed_label(rate: int) -> String:
	if rate >= 50:
		return tr("%d - Fastest") % rate
	elif rate >= 40:
		return tr("%d - Faster") % rate
	elif rate >= 30:
		return tr("%d - Fast") % rate
	return tr("%d - Normal") % rate

# --- engine settings access (the "Definitive Edition" category was named "Resurrected" upstream) ---

func _get_bridge_entry(cat_name: String, entry_name: String) -> Variant:
	var info = EngineSetting.find(bridge, cat_name, entry_name)
	if info == null and cat_name == "Definitive Edition":
		info = EngineSetting.find(bridge, "Resurrected", "Resurrected Effects" if entry_name == "Definitive Effects" else entry_name)
	return info

func _set_row_text(btn: Button, cat_name: String, entry_name: String) -> void:
	var info = _get_bridge_entry(cat_name, entry_name)
	if btn == null or info == null:
		return
	if int(info["type"]) == 0:
		btn.text = "On" if bool(info["bool_val"]) else "Off"
	elif int(info["type"]) == 1:
		var opts = info["list_options"]
		var idx := int(info["list_index"])
		if idx >= 0 and idx < opts.size():
			btn.text = str(opts[idx])

func _toggle_d1de_bool(btn: Button, cat_name: String, entry_name: String) -> void:
	if _options_refreshing or bridge == null:
		return
	var info = _get_bridge_entry(cat_name, entry_name)
	if info == null:
		return
	EngineSetting.set_bool(bridge, cat_name, entry_name, not bool(info["bool_val"]))
	_set_row_text(btn, cat_name, entry_name)

func _toggle_resurrected_bool(btn: Button, cat_name: String, entry_name: String) -> void:
	_toggle_d1de_bool(btn, cat_name, entry_name)

func _cycle_d1de_list(btn: Button, cat_name: String, entry_name: String) -> void:
	if _options_refreshing or bridge == null:
		return
	var info = _get_bridge_entry(cat_name, entry_name)
	if info == null:
		return
	var opts = info["list_options"]
	var sz := int(opts.size())
	if int(info["type"]) != 1 or sz <= 0:
		return
	var next_idx := (int(info["list_index"]) + 1) % sz
	if bridge.has_method("set_setting_list"):
		bridge.set_setting_list(int(info["cat_id"]), int(info["id"]), int(next_idx))
	if bridge.has_method("save_settings"):
		bridge.save_settings()
	_set_row_text(btn, cat_name, entry_name)

func _cycle_resurrected_list(btn: Button, cat_name: String, entry_name: String) -> void:
	_cycle_d1de_list(btn, cat_name, entry_name)

# --- effect / graphics row handlers (menu-driven; no hotkeys, Rule #7) ---

func _on_opt_hd_toggled() -> void:
	if _options_refreshing:
		return
	# The same switch as G.
	if brightness_host and brightness_host.has_method("toggle_graphics_style"):
		var label: String = brightness_host.toggle_graphics_style()
		if _opt_hd_button:
			_opt_hd_button.text = label
		_show_rows()

## The Definitive Edition's 3D picture (upscaler_3d.gd); the Legacy filters are the engine's "Upscaler Mode".
func _on_opt_upscaler_3d_cycled() -> void:
	var now := _upscaler_3d()
	if not _options_refreshing and now.x >= 0:
		brightness_host.set_upscaler_3d((now.x + 1) % Upscaler3D.NAMES.size(), now.y)
		_show_rows()

func _on_opt_quality_3d_cycled() -> void:
	var now := _upscaler_3d()
	if not _options_refreshing and now.x >= 0:
		var order := Upscaler3D.QUALITY_ORDER
		brightness_host.set_upscaler_3d(now.x, order[(order.find(now.y) + 1) % order.size()])
		_show_rows()

func _on_opt_mist_toggled() -> void:
	if _options_refreshing:
		return
	if brightness_host and brightness_host.has_method("toggle_floor_mist"):
		_opt_mist_button.text = "On" if brightness_host.toggle_floor_mist() else "Off"

## The names of the things on the floor: always, or only while the key is held (Alt).
func _on_opt_labels_toggled() -> void:
	_toggle_d1de_bool(_opt_labels_button, "Gameplay", "Show Item Labels")

func _on_opt_torchlight_toggled() -> void:
	_toggle_d1de_bool(_opt_torchlight_button, "Definitive Edition", "Soft Torchlight")

func _on_opt_fog_cycled() -> void:
	_cycle_d1de_list(_opt_fog_button, "Definitive Edition", "Atmospheric Fog")

func _on_opt_color_cycled() -> void:
	_cycle_d1de_list(_opt_color_button, "Definitive Edition", "Color Profile")

func _on_opt_hdr_cycled() -> void:
	_cycle_d1de_list(_opt_hdr_button, "Definitive Edition", "HDR Glow Level")

func _on_opt_upscaler_cycled() -> void:
	_cycle_d1de_list(_opt_upscaler_button, "Definitive Edition", "Upscaler Mode")

func _on_opt_relief_cycled() -> void:
	_cycle_d1de_list(_opt_relief_button, "Definitive Edition", "Surface Relief Mode")

func _on_opt_wet_floor_toggled() -> void:
	_toggle_d1de_bool(_opt_wet_floor_button, "Definitive Edition", "Wet Floor")

func _on_opt_d1de_effects_toggled() -> void:
	_toggle_d1de_bool(_opt_effects_button, "Definitive Edition", "Definitive Effects")
	_show_rows()

func _on_opt_resurrected_effects_toggled() -> void:
	_on_opt_d1de_effects_toggled()

func _on_opt_vsync_toggled() -> void:
	_toggle_d1de_bool(_opt_vsync_button, "Graphics", "V-Sync")

func _on_opt_show_fps_toggled() -> void:
	if _options_refreshing or not _has_fps_line():
		return
	brightness_host.set_fps_line((brightness_host.get_fps_line() + 1) % FpsLine.NAMES.size())
	_show_fps_choice()

func _has_fps_line() -> bool:
	return brightness_host != null and brightness_host.has_method("get_fps_line")

func _show_fps_choice() -> void:
	if _opt_show_fps_button and _has_fps_line():
		_opt_show_fps_button.text = FpsLine.NAMES[brightness_host.get_fps_line()]

# --- slider handlers ---

func _on_opt_map_changed(v: float) -> void:
	if _options_refreshing:
		return
	MapLook.clear = roundi(v)
	rows["map"].get_node("ValueLabel").text = "%d%%" % MapLook.clear

func _on_opt_music_changed(v: float) -> void:
	if _options_refreshing:
		return
	var pct := int(round(v))
	_opt_music_value.text = _volume_label(pct)
	if bridge and bridge.has_method("set_music_volume"):
		bridge.set_music_volume(_pct_to_vol(pct))

func _on_opt_sound_changed(v: float) -> void:
	if _options_refreshing:
		return
	var pct := int(round(v))
	_opt_sound_value.text = _volume_label(pct)
	if bridge and bridge.has_method("set_sound_volume"):
		bridge.set_sound_volume(_pct_to_vol(pct))

func _on_opt_gamma_changed(v: float) -> void:
	if _options_refreshing:
		return
	var g := int(round(v))
	_opt_gamma_value.text = "%d%%" % g
	# Rule #4: both the Godot post-process gamma and the engine's palette gamma.
	if brightness_host and brightness_host.has_method("set_gamma_pct"):
		brightness_host.set_gamma_pct(g)
	if bridge and bridge.has_method("set_gamma"):
		bridge.set_gamma(g)

func _on_opt_brightness_changed(v: float) -> void:
	if _options_refreshing:
		return
	var pct := int(round(v))
	_opt_brightness_value.text = "%d%%" % pct
	if brightness_host and brightness_host.has_method("set_brightness"):
		brightness_host.set_brightness(pct)

func _on_opt_speed_changed(v: float) -> void:
	if _options_refreshing:
		return
	var s := int(round(v))
	_opt_speed_value.text = _speed_label(s)
	if bridge and bridge.has_method("set_speed"):
		bridge.set_speed(s)

# --- row builders (chrome comes from the shared theme inherited from modal_root) ---

func _picture_row(parent: Control, text: String, id: String, on_pressed: Callable) -> Button:
	rows[id] = _add_option_button_row(parent, text, "-")
	var button: Button = rows[id].get_node("Button")
	button.pressed.connect(on_pressed)
	return button

func _add_option_button_row(parent: Control, text: String, default_btn_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "OptionButtonRow"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_PASS

	var lbl := Label.new()
	lbl.name = "Label"
	lbl.text = text
	lbl.custom_minimum_size = Vector2(130, 0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UiTheme.font())
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)

	var btn := Button.new()
	btn.name = "Button"
	btn.text = default_btn_text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 32)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 14)
	row.add_child(btn)

	parent.add_child(row)
	return row

func _add_option_row(parent: Control, text: String, min_v: float, max_v: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "OptionRow"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_PASS

	var lbl := Label.new()
	lbl.name = "Label"
	lbl.text = text
	lbl.custom_minimum_size = Vector2(130, 0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UiTheme.font())
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.name = "Slider"
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)

	var val := Label.new()
	val.name = "ValueLabel"
	val.custom_minimum_size = Vector2(110, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val.add_theme_font_override("font", UiTheme.font())
	val.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(val)

	parent.add_child(row)
	return row