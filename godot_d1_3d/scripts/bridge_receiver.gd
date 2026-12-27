extends Node3D
const Native25DView = preload("res://scripts/native_25d_view.gd")
const GameLanguage = preload("res://scripts/ui/game_language.gd")
const UiFontFallbacks = preload("res://scripts/ui_font_fallbacks.gd")

const ArtStylePref = preload("res://scripts/art_style_pref.gd")
const QualityLevel = preload("res://scripts/platform/quality_level.gd")
const ScreenNames = preload("res://scripts/ui/touch/screen_names.gd")
const FatalErrorWatch = preload("res://scripts/ui/fatal_error_watch.gd")

@export var camera: Camera3D
@export var world_env: WorldEnvironment

var time_accum: float = 0.0
var had_connected: bool = false

var d1_width: int = 2560
var d1_height: int = 1440

# User Requested Defaults:
var vsync_enabled: bool = true          # Default: ON (Smooth 144Hz Monitor Sync) - menu driven, no hotkey
var show_fps: bool = false              # Default: OFF - Settings / Graphics / Show FPS drives this (no F8)
var current_fog_mode: int = 0           # Default: 0 = OFF (pause-menu driven)
var current_color_profile: int = 0      # Default: 0 = Vanilla / OFF (pause-menu driven)
var current_upscaler_mode: int = 0      # Default: 0 = AMD FidelityFX CAS Super-Resolution (FSR) (pause-menu driven)
var current_relief_mode: int = 0        # Default: 0 = OFF (pause-menu driven)
var current_hdr_level: int = 1          # Default: 1 = Balanced Gothic Glow (1.0x) (pause-menu driven)
var hero_light_enabled: bool = true     # Default: ENABLED (pause-menu driven)

@onready var game_view: SubViewport = $GameView

# Godot-native global Brightness (SubViewport post-process). Independent of the C++/palette gamma pipeline.
var current_brightness_pct := 100        # Default: 100% (neutral contrast)
var brightness_material: ShaderMaterial = null
var _screen_names: ScreenNames = null   # a phone's
var composite_rect: TextureRect = null

var wet_floor: bool = true              # Default: ON - pause menu driven (Wet & Reflective Cobblestone)
var diablo_bridge = null
var fatal_error_watch: Node = null
var hud_scene = preload("res://scenes/ui/hud_root.tscn")
var hud = null                           # R-5 HUD, in both looks
var last_is_ingame: bool = false
var last_level_idx: int = -999

# Fullscreen Loading... Screen for Level Transitions
var loading_layer: CanvasLayer = null
var loading_rect: ColorRect = null
var loading_label: Label = null
# Plan item 60: the Loading screen also covers the Remake layer's build after a level load.
const LOADING_HOLD_MIN_S := 0.25
const LOADING_HOLD_MAX_S := 20.0
var _loading_hold_s := 0.0
var _loading_hold_armed := false
# Plan items 71 and 100: in the Indie look the loading screen shows the picture of where the load is heading.
const RemakeLoadingScreen = preload("res://scripts/remake/loading/remake_loading_screen.gd")
const LOADING_FADE_S := 0.2
const LOADING_RED := Color(0.851, 0.149, 0.102)   # the 1996 screen's #d9261a
const LOADING_BONE := Color(0.90, 0.84, 0.70)     # on the pictures, which are red themselves
var loading_image: TextureRect = null
var _ld_fade := 0.0
var _ld_path := ""
var _ld_textures := {}              # path -> Texture2D (at most a few MB each, loaded on first use)
var _engine_hold_sent := false   # plan item 63: the last game-logic hold sent to the engine

# The game's one view (since plan item 90, 2026-12-22): both looks, Legacy and Indie, are drawn by it.
var native_25d_scene = preload("res://scenes/views/native_25d_view.tscn")
var native_25d_instance = null

func _apply_hud_visibility() -> void:
	if hud:
		hud.visible = _in_game()

# Native Godot modal overlay script (D1 pause/gamemenu, dialog/store, death-restart menus).
# R-5b: the modal system root (row menu / qtext / options / gold dialogs) replaced
# scenes/modals/native_modal_layer.{gd,tscn}, which is retired.
const KeyMap = preload("res://scripts/platform/key_map.gd")
const MODAL_ROOT_SCRIPT = preload("res://scripts/ui/modal_root.gd")

# Native Godot 4K Main Menu & Campfire Scene (D1DE style)
var main_menu_scene = preload("res://scenes/menu/main_menu.tscn")
var main_menu_instance = null
var menu_layer: CanvasLayer = null

# Modal Dialog & Menu Overlay (for the game view when talking to Towners, visiting shops, or in Esc menu).
# Renders D1's own menus natively with Control nodes (see scripts/ui/modal_root.gd) instead of blitting
# D1's rasterized vanilla frame onto the mesh.
var modal_layer: CanvasLayer = null
var modal_container: Control = null
var modal_root: Control = null

# Automap Overlay (for Tab map in Native 2.5D / 3D)
var automap_layer: CanvasLayer = null
var automap_rect: TextureRect = null

# Authentic Diablo 1 / Hellfire Red Death Screen Post-Process
var death_screen_layer: CanvasLayer = null
var death_screen_rect: ColorRect = null
var death_screen_mat: ShaderMaterial = null
var death_fade: float = 0.0

# HDR glow per level (Off, 1x, 2x, 3x):
var glow_intensities = [0.0, 0.75, 1.10, 1.45]
var glow_blooms = [0.0, 0.35, 0.60, 0.90]
var glow_strengths = [1.0, 1.05, 1.10, 1.20]

var hdr_names = [
	"Engine HDR Glow: OFF (0.0x)",
	"Engine HDR Glow: 1.0x (Subtle Natural Glow - Default)",
	"Engine HDR Glow: 2.0x (Warm Radiant Bloom)",
	"Engine HDR Glow: 3.0x (Intense Blazing Bloom)"
]

var upscaler_names = [
	"Upscaler: xBRZ (4x/5x Vector Smoothing)",
	"Upscaler: SDF Silhouette Smoothing",
	"Upscaler: Kuwahara / Bilateral Dither Filter",
	"Upscaler: AMD FSR 1.0 (EASU + RCAS Full-Screen)",
	"Upscaler: Native 1:1 Direct Retro Pixel-Art"
]

var color_names = [
	"Vanilla (1996 Classic 32-bit - UI Untouched - Default)",
	"Dark Gothic (Deep OLED Slate Contrast)",
	"Hellish Crimson (Warm Blood-Amber)",
	"Crypt Cyan (Gothic Cold Chill)",
	"Desaturated Noir (Grimdark Film)"
]

var fog_names = [
	"Atmospheric Fog: OFF (Default)",
	"Atmospheric Fog: Crypt Mist (Subtle Dungeon Haze)",
	"Atmospheric Fog: Dense Drift (Hellfire Smoke)"
]

var relief_names = [
	"3D Surface Relief: OFF (Flat 2D)",
	"3D Surface Relief: Mode 1 (Subtle 3D)",
	"3D Surface Relief: Mode 2 (Balanced 3D Emboss)",
	"3D Surface Relief: Mode 3 (Deep 3D Embossed Relief - Default)",
	"3D Surface Relief: Mode 4 (Extreme Sculpted 3D Relief)"
]

var osd_label: Label
var osd_timer: float = 0.0
var fps_label: Label
var osd_layer: CanvasLayer       # both
var fps_timer: float = 0.0
var _frame_sum := FrameClock.Sum.new()   # of the frames since the last line
var settings_poll_timer := 0.0
var frame_counter: int = 0
var current_fps: int = 0
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const VideoSoundPlayerScript = preload("res://scripts/video_sound_player.gd")
const VideoScreenScript = preload("res://scripts/ui/video_screen.gd")
const JoypadInputScript = preload("res://scripts/input/joypad_input.gd")
const GamePaths = preload("res://scripts/platform/game_paths.gd")
const PhoneSetup = preload("res://scripts/platform/phone_setup.gd")
const GameFileSearch = preload("res://scripts/platform/game_file_search.gd")
const LastRun = preload("res://scripts/platform/last_run.gd")
const PictureTest = preload("res://scripts/platform/picture_test.gd")
const FrameClock = preload("res://scripts/platform/frame_clock.gd")
const FrameEnd = preload("res://scripts/platform/frame_end.gd")
const FpsLine = preload("res://scripts/platform/fps_line.gd")
const EngineSetting = preload("res://scripts/ui/engine_setting.gd")
const LeaveSaver = preload("res://scripts/platform/leave_saver.gd")
const RenderQuality = preload("res://scripts/platform/render_quality.gd")
var audio_mgr: Node = null
## The thumb control, only on a phone (plan item 88) or with D1DE_TOUCH=1.
var video_screen: CanvasLayer = null
var touch_hud: Node = null

func _ready():
	GameLanguage.at_start()
	if LastRun.on:
		var test = PictureTest.at_start(LastRun.report, LastRun.folder.path_join(PictureTest.FILE))
		if test != null:
			LastRun.report = {}
			_show_first("res://scripts/ui/touch/touch_picture_test.gd", func(page): page.test = test)
			return
	if not LastRun.report.is_empty():
		_show_first("res://scripts/ui/touch/touch_crash_note.gd", func(page):
			page.report = LastRun.report
			page.test_asked.connect(func():
				PictureTest.new(LastRun.folder.path_join(PictureTest.FILE)).start()
				page.leave()))
		return
	if PhoneSetup.start_blocked():
		_show_first("res://scripts/ui/touch/touch_first_start.gd", func(page):
			page.on_pc = PhoneSetup.packaged()
			page.data_dir = GamePaths.data_dir()
			if page.on_pc:
				page.ready.connect(func(): page.take_found(GameFileSearch.found(GameFileSearch.places()))))
		return
	UiFontFallbacks.install()   # explicit symbol fallbacks for the UI font; see ui_font_fallbacks.gd
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	# A private headless compositor (scripts/lib/offscreen_run.sh sets D1DE_OFFSCREEN=1) has no XDG activation, and
	# Godot 4.8's Wayland driver segfaults on this call there (2026-12-13). Desktops are unchanged.
	if OS.get_environment("D1DE_OFFSCREEN") != "1":
		DisplayServer.window_move_to_foreground()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	FrameClock.pace()

# Set up the GameView SubViewport + global brightness composite (see _setup_game_view).
	
	if ClassDB.class_exists("DiabloBridge"):
		diablo_bridge = ClassDB.instantiate("DiabloBridge")
		add_child(diablo_bridge)
		fatal_error_watch = FatalErrorWatch.new()
		fatal_error_watch.bridge = diablo_bridge
		add_child(fatal_error_watch)
		var frame_end := FrameEnd.new()
		frame_end.bridge = diablo_bridge
		add_child(frame_end)
		diablo_bridge.call_deferred("init_engine", GamePaths.data_dir())
		print("[Godot-D1 Bridge] GDExtension DiabloBridge started directly in-process!")
		
		audio_mgr = AudioManagerScript.new()
		audio_mgr.name = "D1AudioManager"
		add_child(audio_mgr)
		audio_mgr.init(diablo_bridge)
		var video_sound := VideoSoundPlayerScript.new()
		video_sound.setup(diablo_bridge)
		add_child(video_sound)
		video_screen = VideoScreenScript.new()
		video_screen.setup(diablo_bridge)
		add_child(video_screen)
		var joypad_input := JoypadInputScript.new()
		joypad_input.setup(diablo_bridge, engine_takes_pads)
		add_child(joypad_input)
	else:
		# The in-process GDExtension is the ONLY transport (the old /dev/shm/d1_godot_frame
		# IPC path was removed 2026-11-28), so without it there is nothing to talk to.
		push_error("[Godot-D1 Bridge] DiabloBridge GDExtension missing -- run ./build_gdextension.sh and start again.")
		get_tree().quit()
		return
	
	if camera:
		camera.fov = 60.0
		camera.position = Vector3(0, 0, 7.8)
		camera.rotation_degrees = Vector3.ZERO
		var listener = AudioListener3D.new()
		listener.name = "D1AudioListener3D"
		camera.add_child(listener)
		listener.make_current()
		
	setup_osd()
	setup_modal_overlay()
	apply_upscaler_mode()
	update_fog_mode()
	update_torch_light()

	# Initialize Diablo IV Native CanvasLayer Modern HUD
	hud = hud_scene.instantiate()
	add_child(hud)
	if diablo_bridge:
		hud.set_bridge(diablo_bridge)
		hud.view = func(): return native_25d_instance
		hud.tooltip.keep_off = _corner_lines
		if OS.has_feature("android") or OS.get_environment("D1DE_TOUCH") == "1":
			touch_hud = load("res://scripts/ui/touch/touch_hud.gd").new()   # the PC never loads it
			touch_hud.setup(diablo_bridge, hud, engine_takes_pads, func(): return native_25d_instance)
			touch_hud.placed.connect(_place_osd_beside_touch)
			touch_hud.covered.connect(func(on: bool): osd_label.get_parent().visible = not on)
			add_child(touch_hud)
			video_screen.use_fingers(touch_hud.video)
			modal_root.use_panels(touch_hud.rows, touch_hud.speech, touch_hud.gold, touch_hud.shop, touch_hud.options)

	setup_loading_screen()

	if not PhoneSetup.probe.is_empty():
		var probe = load("res://scripts/perf/phone_probe.gd").new()
		probe.game = self
		probe.settings = PhoneSetup.probe
		add_child(probe)

	# Initialize Native Godot 4K Main Menu & D1DE Campfire Scene
	menu_layer = CanvasLayer.new()
	menu_layer.name = "NativeMainMenuLayer"
	menu_layer.layer = 130
	add_child(menu_layer)
	main_menu_instance = main_menu_scene.instantiate()
	if touch_hud != null:
		touch_hud.menus.give(main_menu_instance)
		touch_hud.menus.options.set_brightness_host(self)
		var saver := LeaveSaver.new()
		saver.bridge = func(): return diablo_bridge
		add_child(saver)
		osd_layer.visible = false
	menu_layer.add_child(main_menu_instance)
	if diablo_bridge and main_menu_instance:
		if main_menu_instance.has_method("set_bridge"):
			main_menu_instance.set_bridge(diablo_bridge)
		if main_menu_instance.has_signal("settings_saved"):
			main_menu_instance.connect("settings_saved", _on_main_menu_settings_saved)

	# Query initial D1DE & Resurrected settings from diablo.ini via bridge
	if diablo_bridge:
		if diablo_bridge.has_method("get_d1de_torchlight"):
			hero_light_enabled = bool(diablo_bridge.get_d1de_torchlight())
		elif diablo_bridge.has_method("get_resurrected_torchlight"):
			hero_light_enabled = bool(diablo_bridge.get_resurrected_torchlight())

		if diablo_bridge.has_method("get_d1de_fog_level"):
			current_fog_mode = int(diablo_bridge.get_d1de_fog_level())
		elif diablo_bridge.has_method("get_resurrected_fog_level"):
			current_fog_mode = int(diablo_bridge.get_resurrected_fog_level())

		if diablo_bridge.has_method("get_d1de_color_profile"):
			current_color_profile = int(diablo_bridge.get_d1de_color_profile())
		elif diablo_bridge.has_method("get_resurrected_color_profile"):
			current_color_profile = int(diablo_bridge.get_resurrected_color_profile())

		if diablo_bridge.has_method("get_d1de_hdr_level"):
			current_hdr_level = int(diablo_bridge.get_d1de_hdr_level())
		elif diablo_bridge.has_method("get_resurrected_hdr_level"):
			current_hdr_level = int(diablo_bridge.get_resurrected_hdr_level())

		if diablo_bridge.has_method("get_d1de_upscaler_mode"):
			current_upscaler_mode = int(diablo_bridge.get_d1de_upscaler_mode())
		elif diablo_bridge.has_method("get_resurrected_upscaler_mode"):
			current_upscaler_mode = int(diablo_bridge.get_resurrected_upscaler_mode())

		if diablo_bridge.has_method("get_d1de_relief_mode"):
			current_relief_mode = int(diablo_bridge.get_d1de_relief_mode())
		elif diablo_bridge.has_method("get_resurrected_relief_mode"):
			current_relief_mode = int(diablo_bridge.get_resurrected_relief_mode())

		if diablo_bridge.has_method("get_d1de_wet_floor"):
			wet_floor = bool(diablo_bridge.get_d1de_wet_floor())
		elif diablo_bridge.has_method("get_resurrected_wet_floor"):
			wet_floor = bool(diablo_bridge.get_resurrected_wet_floor())


	# The game view
	native_25d_instance = native_25d_scene.instantiate()
	game_view.add_child(native_25d_instance)
	native_25d_instance.diablo_bridge = diablo_bridge
	if QualityLevel.phone:
		_screen_names = ScreenNames.new()
		add_child(_screen_names)
		native_25d_instance.names_on = _screen_names
	add_to_group(ArtStylePref.GROUP)
	if ArtStylePref.enabled():   # plan item 53: the G style survives a restart
		native_25d_instance.set_art_style(ArtStylePref.load_style())
		native_25d_instance.set_floor_mist(ArtStylePref.load_mist())
		QualityLevel.load_choice(LastRun.build_id())
		FpsLine.load_choice()
	if native_25d_instance.has_method("apply_all_d1de_settings"):
		native_25d_instance.apply_all_d1de_settings(
			hero_light_enabled,
			current_fog_mode,
			current_upscaler_mode,
			current_relief_mode,
			wet_floor,
			current_hdr_level
		)
	native_25d_instance.deactivate()

	# Set up the GameView SubViewport composite + global brightness (must run so the
	# SubViewport's render target is actually displayed in the main viewport).
	_setup_game_view()

	if modal_root:
		# R-5b: the modal system routes through the HudModel's "modal" topic (data rule: the
		# panels never read the bridge themselves), so it needs the model beside the bridge.
		modal_root.call("set_bridge", diablo_bridge, hud.model if hud != null else null)
		modal_root.call("set_brightness_host", self)
	
	show_osd(tr("Diablo: Definitive Edition - in the game, %s switches between the new look and Legacy") % KeyMap.short("look"), 4.5)

## A phone without the player's game files (plan item 88): their names and where they go, and no engine.
## A page before the game (how the last run crashed, a phone without the game's files); after it this scene starts afresh.
func _show_first(page: String, fill: Callable) -> void:
	set_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)
	UiFontFallbacks.install()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var layer := CanvasLayer.new()
	layer.layer = 140
	var asks = load(page).new()
	fill.call(asks)
	asks.done.connect(func(): get_tree().reload_current_scene())
	layer.add_child(asks)
	add_child(layer)
	if asks.has_method("refresh"):
		asks.refresh()

func _notification(what: int):
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if diablo_bridge != null:
			diablo_bridge.quit_engine()
		LastRun.set_mark(false)
		get_tree().quit()

func setup_osd():
	var canvas = CanvasLayer.new()
	canvas.layer = 150
	add_child(canvas)
	osd_layer = canvas
	
	osd_label = Label.new()
	osd_label.position = Vector2(40, 40)
	osd_label.add_theme_font_size_override("font_size", 22)
	osd_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	osd_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	osd_label.add_theme_constant_override("shadow_offset_x", 2)
	osd_label.add_theme_constant_override("shadow_offset_y", 2)
	canvas.add_child(osd_label)
	
	fps_label = Label.new()
	fps_label.position = Vector2(40, 75)
	fps_label.add_theme_font_size_override("font_size", 18)
	fps_label.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0, 0.85))
	fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	fps_label.visible = show_fps
	canvas.add_child(fps_label)

func setup_modal_overlay():
	modal_layer = CanvasLayer.new()
	modal_layer.layer = 120 # Above 2.5D/3D world, below OSD
	modal_layer.visible = false
	add_child(modal_layer)

	modal_container = Control.new()
	modal_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_layer.add_child(modal_container)

	# Native Godot modal overlay: renders D1's menus with Control nodes (R-5b modal system).
	modal_root = MODAL_ROOT_SCRIPT.new()
	modal_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_root.visible = false
	modal_container.add_child(modal_root)

	# Transparent Automap Layer (Layer 115: Above 2.5D/3D world, below modals)
	automap_layer = CanvasLayer.new()
	automap_layer.layer = 115
	automap_layer.visible = false
	add_child(automap_layer)

	automap_rect = TextureRect.new()
	automap_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	automap_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	automap_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	automap_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	automap_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	automap_layer.add_child(automap_rect)

	# Authentic Red Death Screen Layer (Layer 118: Above world & automap, below modal layer)
	death_screen_layer = CanvasLayer.new()
	death_screen_layer.layer = 118
	death_screen_layer.visible = false
	add_child(death_screen_layer)

	var death_shader = load("res://shaders/death_red_screen.gdshader")
	if death_shader:
		death_screen_mat = ShaderMaterial.new()
		death_screen_mat.shader = death_shader
		death_screen_mat.set_shader_parameter("intensity", 0.0)

		death_screen_rect = ColorRect.new()
		death_screen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		death_screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		death_screen_rect.material = death_screen_mat
		death_screen_layer.add_child(death_screen_rect)

func setup_loading_screen():
	loading_layer = CanvasLayer.new()
	loading_layer.name = "LoadingScreenLayer"
	loading_layer.layer = 140
	loading_layer.visible = false
	add_child(loading_layer)

	loading_rect = ColorRect.new()
	loading_rect.name = "LoadingBackground"
	loading_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	loading_layer.add_child(loading_rect)

	loading_image = TextureRect.new()
	loading_image.name = "LoadingImage"
	loading_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	loading_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	loading_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading_image.visible = false
	loading_layer.add_child(loading_image)

	loading_label = Label.new()
	loading_label.name = "LoadingLabel"
	loading_label.text = "Loading..."
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var f = load("res://assets/fonts/Cinzel.ttf")
	if f:
		loading_label.add_theme_font_override("font", f)
	loading_label.add_theme_font_size_override("font_size", 44)
	loading_label.add_theme_color_override("font_color", LOADING_RED)
	loading_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	loading_label.add_theme_constant_override("shadow_offset_x", 3)
	loading_label.add_theme_constant_override("shadow_offset_y", 3)
	loading_layer.add_child(loading_label)

## The Indie look (the picture, "Loading..." in the lower right corner) or the classic black screen. Indie keeps its label while
## no picture is known yet (a saved game being opened).
func _apply_loading_look(path: String, indie: bool) -> void:
	_ld_path = path
	var tex: Texture2D = null
	if path != "":
		if not _ld_textures.has(path):
			_ld_textures[path] = load(path) if ResourceLoader.exists(path) else null
		tex = _ld_textures[path]
	loading_image.texture = tex
	loading_image.visible = tex != null
	loading_image.modulate.a = 0.0
	_ld_fade = 0.0
	loading_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM if indie else VERTICAL_ALIGNMENT_CENTER
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if indie else HORIZONTAL_ALIGNMENT_CENTER
	loading_label.offset_bottom = -40.0 if indie else 0.0
	loading_label.offset_right = -72.0 if indie else 0.0
	loading_label.add_theme_font_size_override("font_size", 40 if indie else 44)
	loading_label.add_theme_color_override("font_color", LOADING_BONE if indie else LOADING_RED)
	loading_label.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.02))
	loading_label.add_theme_constant_override("outline_size", 10 if indie else 0)

## The loading screen, every frame. It covers the engine's load, also the one that starts a game, when the engine does not
## call it a running game yet and the main menu would stand there (plan item 100); and in Indie the building of the new
## level after it (plan item 60), at least LOADING_HOLD_MIN_S, so the view has seen the new level, and at most
## LOADING_HOLD_MAX_S, so a stuck build never keeps the player out of the game.
func _update_loading_screen(delta: float) -> void:
	var nv = native_25d_instance if native_25d_instance != null and is_instance_valid(native_25d_instance) else null
	var is_ingame: bool = diablo_bridge.is_game_running()
	var to: Vector2i = diablo_bridge.get_loading_level()
	var is_loading: bool = diablo_bridge.is_level_loading() if is_ingame else to.x != -1
	var indie: bool = nv != null and int(nv.art_style) == int(nv.ArtStyle.INDIE)
	var engine_hold := false
	if is_loading:
		if not _loading_hold_armed or _loading_hold_s > 0.0 and to.x != -1:   # a new load
			_apply_loading_look("", indie)
			_loading_hold_s = 0.0
			_loading_hold_armed = true
		var path := RemakeLoadingScreen.image_path(indie, to)
		if path != "" and path != _ld_path:
			_apply_loading_look(path, indie)
			if LastRun.speaks():
				LastRun.step("the engine loads %s, %s, screen %s" % [path.get_file().get_basename(), "Indie" if indie else "Legacy", get_viewport().get_visible_rect().size])
	elif _loading_hold_armed:
		_loading_hold_s += delta
		var waits: bool = _loading_hold_s < LOADING_HOLD_MIN_S
		if is_ingame:
			waits = indie and bool(nv.is_active) and _loading_hold_s < LOADING_HOLD_MAX_S and (waits or nv.remake_build_pending())
			engine_hold = waits   # plan item 63: the engine's own load is over; only the Remake build holds the screen
		_loading_hold_armed = waits
		is_loading = waits
		if LastRun.speaks() and not waits:
			LastRun.step("the loading screen goes, level %d" % diablo_bridge.get_current_level())
	# Plan item 63: the engine's game logic waits while the screen covers the build (a queued bridge action, Rule #6; the
	# engine releases a hold older than 20 s by itself). Sent on change only.
	if engine_hold != _engine_hold_sent and diablo_bridge.has_method("set_game_logic_hold"):
		diablo_bridge.set_game_logic_hold(engine_hold)
		_engine_hold_sent = engine_hold
	if nv != null and bool(nv.remake_loading_hold) != is_loading:
		nv.set_remake_loading_hold(is_loading)
	loading_layer.visible = is_loading
	if is_loading:
		loading_label.modulate = Color(1.0, 1.0, 1.0, 0.82 + 0.18 * sin(time_accum * 4.5))
		_ld_fade += delta
		loading_image.modulate.a = clampf(_ld_fade / LOADING_FADE_S, 0.0, 1.0)

func update_torch_light():
	if native_25d_instance and native_25d_instance.has_method("set_soft_torchlight"):
		native_25d_instance.set_soft_torchlight(hero_light_enabled)

# On a phone the corner belongs to the menu, bag and hero buttons, and the middle to the enemy's health.
func _place_osd_beside_touch(layout: Dictionary) -> void:
	var mm: float = layout["mm"]
	var x: float = layout["hero"]["at"].x + layout["hero"]["r"] + 2.0 * mm
	osd_label.position = Vector2(x, 2.0 * mm)
	fps_label.position = Vector2(layout["menu"]["at"].x - layout["menu"]["r"], layout["menu"]["at"].y + layout["menu"]["r"] + 0.8 * mm)
	for label: Label in [osd_label, fps_label]:
		label.add_theme_font_size_override("font_size", roundi(1.8 * mm))

# The lines in the corner that show now, from the top down: no name of a thing or of stairs covers them.
func _corner_lines() -> Array:
	return [osd_label, fps_label].filter(func(l: Label): return l.is_visible_in_tree() and l.text != "").map(func(l: Label): return l.get_global_rect())

func show_osd(text: String, duration: float = 2.5):
	if osd_label:
		osd_label.text = text
		osd_timer = duration

func apply_upscaler_mode():
	if native_25d_instance and native_25d_instance.has_method("set_upscaler_mode"):
		native_25d_instance.set_upscaler_mode(current_upscaler_mode)

	update_shader_params()

# --- GameView SubViewport + global Brightness composite ----------------------
# All game 3D/2D content renders inside the GameView SubViewport; its render target is
# composited onto a full-screen TextureRect in the main viewport with a brightness shader.
# UI CanvasLayers (HUD=100, automap=115, modal=120, OSD=150) stay above and are unaffected.
func _setup_game_view():
	if not game_view:
		return
	var vp_size = get_viewport().get_visible_rect().size
	game_view.size = Vector2i(vp_size) if (vp_size.x > 0 and vp_size.y > 0) else Vector2i(2560, 1440)
	game_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	game_view.use_hdr_2d = true
	# Mirror the project rendering settings onto GameView (they only apply to the root window by default).
	# MSAA stays OFF on purpose: GameView is an HDR target rendered at the full window size
	# (2560x1440 here), and a 4x multisampled HDR target costs ~35ms/frame on RADV/RDNA2 once the
	# floor covers the screen (measured 26fps vs 145fps with MSAA off). FXAA below does the edge
	# smoothing for a pixel-perceptible difference instead (measured mean diff 0.16/255).
	game_view.msaa_3d = 0
	game_view.screen_space_aa = 1
	game_view.snap_2d_transforms_to_pixel = false
	game_view.snap_2d_vertices_to_pixel = false
	# Positional audio inside the subviewport (required for AudioListener3D to work there).
	game_view.audio_listener_enable_2d = true
	game_view.audio_listener_enable_3d = true

	var comp_layer = CanvasLayer.new()
	comp_layer.name = "GameComposite"
	comp_layer.layer = 0
	add_child(comp_layer)

	composite_rect = TextureRect.new()
	composite_rect.name = "GameViewTexture"
	composite_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	composite_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	composite_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	composite_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	composite_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	brightness_material = ShaderMaterial.new()
	var shd = load("res://shaders/view_brightness.gdshader")
	if shd:
		brightness_material.shader = shd
	var kept: Array = ArtStylePref.load_picture(current_brightness_pct, current_gamma_pct)
	set_brightness(kept[0])
	set_gamma_pct(kept[1])
	brightness_material.set_shader_parameter("color_profile", current_color_profile)
	composite_rect.material = brightness_material

	composite_rect.texture = game_view.get_texture()
	comp_layer.add_child(composite_rect)

## The game view has the screen's size, but half of its lines at a phone's Low, where all it shows is the 3D picture with as
## many. It still counts in the screen's pixels. Legacy keeps them all: its tiles are drawn in the game view itself.
func _size_game_view(screen: Vector2i) -> void:
	var part := 1.0
	if native_25d_instance != null and native_25d_instance.indie_layer() != null:
		part = QualityLevel.value(&"flat")
	var px := Vector2i((Vector2(screen) * part).ceil())
	if game_view.size == px:
		return
	game_view.size = px
	game_view.size_2d_override = screen if part < 1.0 else Vector2i.ZERO
	game_view.size_2d_override_stretch = part < 1.0
	if composite_rect != null:       # without the engine library (the checks on GitHub) there is no picture
		_brighten_small(part < 1.0, px)

# A phone's screen has so many pixels that every pass over all of them costs it 5 to 13 ms (a Doogee V20, plan item 88): a small
# game view gets its brightness at its own size, and the screen only enlarges it.
var _bright_view: SubViewport = null

func _brighten_small(small: bool, px: Vector2i) -> void:
	if _bright_view != null and not small:
		_bright_view.free()
		_bright_view = null
	if small and _bright_view == null:
		_bright_view = SubViewport.new()
		_bright_view.name = "BrightView"
		_bright_view.disable_3d = true
		_bright_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_bright_view)          # after the game view, so it is drawn after it
		var rect := TextureRect.new()
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.texture = game_view.get_texture()
		rect.material = brightness_material
		_bright_view.add_child(rect)
	if small:
		_bright_view.size = px
		(_bright_view.get_child(0) as TextureRect).size = px
	composite_rect.material = null if small else brightness_material
	composite_rect.stretch_mode = TextureRect.STRETCH_SCALE if small else TextureRect.STRETCH_KEEP_ASPECT_CENTERED   # half of an odd number is not half
	composite_rect.texture = (_bright_view if small else game_view).get_texture()

## The options were closed: both are there again at the next start.
func save_picture() -> void:
	ArtStylePref.save_picture(current_brightness_pct, current_gamma_pct)

func get_brightness() -> int:
	return current_brightness_pct

# Godot-native global brightness (percent). Independent of the C++/palette gamma pipeline.
func set_brightness(pct: int) -> void:
	current_brightness_pct = clampi(pct, 50, 150)
	_apply_brightness()

func _apply_brightness():
	if brightness_material:
		var b_uniform := 1.30
		if current_brightness_pct >= 100:
			b_uniform = remap(float(current_brightness_pct), 100.0, 150.0, 1.30, 1.90)
		else:
			b_uniform = remap(float(current_brightness_pct), 50.0, 100.0, 0.70, 1.30)
		brightness_material.set_shader_parameter("brightness", b_uniform)

var current_gamma_pct: int = 50

func get_gamma_pct() -> int:
	return current_gamma_pct

func set_gamma_pct(pct: int) -> void:
	current_gamma_pct = clampi(pct, 30, 100)
	_apply_gamma()

func _apply_gamma():
	if brightness_material:
		var g_uniform := 1.30
		if current_gamma_pct >= 50:
			g_uniform = remap(float(current_gamma_pct), 50.0, 100.0, 1.30, 2.10)
		else:
			g_uniform = remap(float(current_gamma_pct), 30.0, 50.0, 0.85, 1.30)
		brightness_material.set_shader_parameter("gamma", g_uniform)

# Settings > Definitive Edition > Visuals stored a new look (ArtStylePref.GROUP): apply it now.
func apply_art_style_pref() -> void:
	if native_25d_instance == null or not ArtStylePref.enabled():
		return
	native_25d_instance.set_floor_mist(ArtStylePref.load_mist())
	var style := ArtStylePref.load_style()
	if style != int(native_25d_instance.get_art_style()):
		native_25d_instance.set_art_style(style)

# The two looks (native_25d_view.gd ArtStyle): G goes to the other one.
func cycle_art_style() -> int:
	var next: int = int(native_25d_instance.next_art_style())
	native_25d_instance.set_art_style(next)
	if ArtStylePref.enabled():
		ArtStylePref.save_style(native_25d_instance.get_art_style())
	return next

# G and Esc -> Options -> Visuals share this toggle. Returns the new look's name.
func toggle_graphics_style() -> String:
	if native_25d_instance:
		cycle_art_style()
	return get_graphics_style_label()

## The phone's Options -> Picture -> Quality (quality_level.gd): (the choice, the level drawn), or (-2, -2) on a PC.
func get_quality() -> Vector2i:
	return Vector2i(QualityLevel.chosen, QualityLevel.current()) if QualityLevel.phone else Vector2i(-2, -2)

func set_quality(choice: int) -> void:
	QualityLevel.choose(choice)

## Options -> Show FPS: FpsLine.OFF, SHORT or LONG.
func get_fps_line() -> int:
	if diablo_bridge == null or not diablo_bridge.get_show_fps():
		return FpsLine.OFF
	return FpsLine.LONG if FpsLine.long else FpsLine.SHORT

func set_fps_line(line: int) -> void:
	FpsLine.choose(line)
	EngineSetting.set_bool(diablo_bridge, "Graphics", "Show FPS", line != FpsLine.OFF)
	show_fps = line != FpsLine.OFF
	fps_label.text = FpsLine.text(current_fps, _frame_sum)
	_update_fps_label()

## The phone's Options -> Picture -> Speed Test (plan item 88, stage 5).
func can_test_speed() -> bool:
	return touch_hud != null and native_25d_instance != null and native_25d_instance.indie_layer() != null

func start_speed_test() -> void:
	if not can_test_speed():
		return
	var layer := CanvasLayer.new()
	layer.name = "SpeedTest"
	layer.layer = 160
	var page = load("res://scripts/ui/touch/touch_speed_test.gd").new()
	page.test = load("res://scripts/platform/speed_test.gd").new(native_25d_instance.indie_layer(), game_view, touch_hud, "level %d" % diablo_bridge.get_current_level())
	page.may_run = func() -> bool: return not diablo_bridge.is_modal_active()
	page.done.connect(layer.queue_free)
	layer.add_child(page)
	add_child(layer)
	if diablo_bridge.is_modal_active():
		touch_hud.back()               # the pause menu the options were opened from

# Esc -> Options -> Floor Mist (Indie's Cathedral and Catacombs).
func get_floor_mist() -> bool:
	return native_25d_instance == null or native_25d_instance.get_floor_mist()

func toggle_floor_mist() -> bool:
	var on := not get_floor_mist()
	if native_25d_instance:
		native_25d_instance.set_floor_mist(on)
	ArtStylePref.save_mist(on)
	return on

func get_graphics_style_label() -> String:
	if native_25d_instance == null:
		return ""
	return str(native_25d_instance.ART_STYLE_NAMES[native_25d_instance.get_art_style()])

func _apply_environment_glow():
	if not world_env or not world_env.environment:
		return
	var env = world_env.environment
	env.glow_enabled = current_hdr_level > 0
	if not env.glow_enabled:
		return
	# Rich, multi-octave vibrant bloom on torches, braziers, spells and loot beams
	env.glow_hdr_threshold = 0.90
	env.glow_hdr_scale = 2.0
	env.glow_intensity = glow_intensities[current_hdr_level]
	env.glow_bloom = glow_blooms[current_hdr_level]
	env.glow_strength = glow_strengths[current_hdr_level]
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set("glow_levels/1", 0.45)
	env.set("glow_levels/2", 0.35)
	env.set("glow_levels/3", 0.25)
	env.set("glow_levels/4", 0.15)
	env.set("glow_levels/5", 0)

func update_shader_params():
	if brightness_material:
		brightness_material.set_shader_parameter("color_profile", current_color_profile)
		brightness_material.set_shader_parameter("upscaler_mode", current_upscaler_mode)
		var is_town = (last_level_idx == 0) if last_level_idx != -999 else (diablo_bridge != null and diablo_bridge.has_method("get_current_level") and diablo_bridge.get_current_level() == 0)
		brightness_material.set_shader_parameter("is_town", is_town)
		_apply_brightness()
		_apply_gamma()

	_apply_environment_glow()

	if native_25d_instance:
		if native_25d_instance.has_method("set_relief_mode"):
			native_25d_instance.set_relief_mode(current_relief_mode)
		if native_25d_instance.has_method("set_wet_floor"):
			native_25d_instance.set_wet_floor(wet_floor)
		if native_25d_instance.has_method("set_hdr_level"):
			native_25d_instance.set_hdr_level(current_hdr_level)

func update_fog_mode():
	if native_25d_instance and native_25d_instance.has_method("set_atmospheric_fog"):
		native_25d_instance.set_atmospheric_fog(current_fog_mode)

# --- DEBUG (dev only): external screenshot + state dump trigger --------------
# Touch /tmp/d1_dbg_shot_req to capture a viewport PNG and log the current
# modal/options state. Used by automated runtime tests of the native Options
# panel; the file is never created during normal play.
var _dbg_shot_count := 0

func _dbg_capture() -> void:
	_dbg_shot_count += 1
	var out_path := "/tmp/d1_dbg_shot_%02d.png" % _dbg_shot_count
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_path)
	print("[D1-DEBUG] screenshot saved: ", out_path)
	if diablo_bridge != null and diablo_bridge.has_method("is_modal_active"):
		var modal: bool = diablo_bridge.is_modal_active()
		var mtype := -1
		var sel := -1
		var item_texts := ""
		if modal:
			if diablo_bridge.has_method("get_modal_type"):
				mtype = diablo_bridge.get_modal_type()
			if diablo_bridge.has_method("get_modal_selection_index"):
				sel = diablo_bridge.get_modal_selection_index()
			if diablo_bridge.has_method("get_current_menu_items"):
				for d in diablo_bridge.get_current_menu_items():
					item_texts += str(d.get("text", "")) + " | "
		print("[D1-DEBUG] modal=%s type=%d sel=%d items=[%s]" % [modal, mtype, sel, item_texts])
	if diablo_bridge != null and diablo_bridge.has_method("get_music_volume"):
		print("[D1-DEBUG] options music_vol=%d sound_vol=%d gamma=%d speed=%d brightness=%d" % [
			diablo_bridge.get_music_volume(),
			diablo_bridge.get_sound_volume(),
			diablo_bridge.get_gamma(),
			diablo_bridge.get_speed(),
	current_brightness_pct])
	DirAccess.remove_absolute("/tmp/d1_dbg_shot_req")

var _pf_n := 0
var _pf_total := 0
var _gv_ovr_size := Vector2i(0, 0)

func _process(delta: float):
	var _t0 = Time.get_ticks_usec()
	_process_body(delta)
	if OS.get_environment("PROFILE") == "1":
		_pf_total += Time.get_ticks_usec() - _t0
		_pf_n += 1
		if _pf_n >= 240:
			print("[BR] receiver_process=%.2f ms/frame" % (_pf_total / float(_pf_n) / 1000.0))
			_pf_total = 0
			_pf_n = 0

func _process_body(delta: float):
	# The player reads an engine error before anything else happens, above all before the game quits because of it.
	if fatal_error_watch != null and fatal_error_watch.poll():
		return

	time_accum += delta
	frame_counter += 1
	fps_timer += delta
	if show_fps:
		_frame_sum.add(delta, FrameClock.shared())

	# DEBUG trigger (see _dbg_capture above)
	if FileAccess.file_exists("/tmp/d1_dbg_shot_req"):
		_dbg_capture()
	
	if fps_timer >= 1.0:
		current_fps = frame_counter
		frame_counter = 0
		fps_timer = 0.0
		FrameClock.pace()
		if fps_label and fps_label.visible:
			fps_label.text = FpsLine.text(current_fps, _frame_sum)
			_frame_sum = FrameClock.Sum.new()

	# Poll Definitive Edition (D1DE) + Graphics settings from C++ (~4 Hz). Menu-driven changes
	# (pause menu / Game Settings) apply directly - no effect hotkeys left.
	if diablo_bridge != null and diablo_bridge.has_method("get_vsync_enabled"):
		settings_poll_timer += delta
		if settings_poll_timer >= 0.25:
			settings_poll_timer = 0.0
			var new_vs = bool(diablo_bridge.get_vsync_enabled())
			if new_vs != vsync_enabled:
				vsync_enabled = new_vs
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if new_vs else DisplayServer.VSYNC_DISABLED)
				show_osd("V-Sync: ENABLED (144Hz Smooth)" if new_vs else "V-Sync: DISABLED (Uncapped FPS)", 2.5)
			var new_fps = bool(diablo_bridge.get_show_fps())
			if new_fps != show_fps:
				show_fps = new_fps
				_update_fps_label()

			var new_torch = hero_light_enabled
			if diablo_bridge.has_method("get_d1de_torchlight"):
				new_torch = bool(diablo_bridge.get_d1de_torchlight())
			elif diablo_bridge.has_method("get_resurrected_torchlight"):
				new_torch = bool(diablo_bridge.get_resurrected_torchlight())
			if new_torch != hero_light_enabled:
				hero_light_enabled = new_torch
				update_torch_light()
				show_osd("Dungeon Soft Torchlight: ENABLED (Warm Candlelight)" if new_torch else "Dungeon Soft Torchlight: DISABLED", 2.5)

			var new_fog = current_fog_mode
			if diablo_bridge.has_method("get_d1de_fog_level"):
				new_fog = int(diablo_bridge.get_d1de_fog_level())
			elif diablo_bridge.has_method("get_resurrected_fog_level"):
				new_fog = int(diablo_bridge.get_resurrected_fog_level())
			if new_fog != current_fog_mode and new_fog >= 0 and new_fog < fog_names.size():
				current_fog_mode = new_fog
				update_fog_mode()
				show_osd(fog_names[current_fog_mode], 2.5)

			var new_color = current_color_profile
			if diablo_bridge.has_method("get_d1de_color_profile"):
				new_color = int(diablo_bridge.get_d1de_color_profile())
			elif diablo_bridge.has_method("get_resurrected_color_profile"):
				new_color = int(diablo_bridge.get_resurrected_color_profile())
			if new_color != current_color_profile and new_color >= 0 and new_color < color_names.size():
				current_color_profile = new_color
				update_shader_params()
				show_osd(tr("Color Profile: %s") % tr(color_names[current_color_profile]), 2.5)

			var new_hdr = current_hdr_level
			if diablo_bridge.has_method("get_d1de_hdr_level"):
				new_hdr = int(diablo_bridge.get_d1de_hdr_level())
			elif diablo_bridge.has_method("get_resurrected_hdr_level"):
				new_hdr = int(diablo_bridge.get_resurrected_hdr_level())
			if new_hdr != current_hdr_level and new_hdr >= 0 and new_hdr < hdr_names.size():
				current_hdr_level = new_hdr
				update_shader_params()
				show_osd(hdr_names[current_hdr_level], 2.5)

			var new_ups = current_upscaler_mode
			if diablo_bridge.has_method("get_d1de_upscaler_mode"):
				new_ups = int(diablo_bridge.get_d1de_upscaler_mode())
			elif diablo_bridge.has_method("get_resurrected_upscaler_mode"):
				new_ups = int(diablo_bridge.get_resurrected_upscaler_mode())
			if new_ups != current_upscaler_mode and new_ups >= 0 and new_ups < upscaler_names.size():
				current_upscaler_mode = new_ups
				apply_upscaler_mode()
				show_osd(upscaler_names[current_upscaler_mode], 2.5)

			var new_relief = current_relief_mode
			if diablo_bridge.has_method("get_d1de_relief_mode"):
				new_relief = int(diablo_bridge.get_d1de_relief_mode())
			elif diablo_bridge.has_method("get_resurrected_relief_mode"):
				new_relief = int(diablo_bridge.get_resurrected_relief_mode())
			if new_relief != current_relief_mode and new_relief >= 0 and new_relief < relief_names.size():
				current_relief_mode = new_relief
				update_shader_params()
				show_osd(relief_names[current_relief_mode], 2.5)

			var new_wet = wet_floor
			if diablo_bridge.has_method("get_d1de_wet_floor"):
				new_wet = bool(diablo_bridge.get_d1de_wet_floor())
			elif diablo_bridge.has_method("get_resurrected_wet_floor"):
				new_wet = bool(diablo_bridge.get_resurrected_wet_floor())
			if new_wet != wet_floor:
				wet_floor = new_wet
				update_shader_params()
	if osd_timer > 0.0:
		osd_timer -= delta
		if osd_timer <= 0.0 and osd_label:
			osd_label.text = ""

	if _screen_names != null and brightness_material != null:
		_screen_names.follow(brightness_material)
	if game_view:
		var _gv_ovr = OS.get_environment("GV_SIZE")
		var root_vp_size = Vector2i(get_viewport().get_visible_rect().size)
		if _gv_ovr != "" and "x" in _gv_ovr:
			if _gv_ovr_size == Vector2i(0, 0):
				_gv_ovr_size = Vector2i(int(_gv_ovr.split("x")[0]), int(_gv_ovr.split("x")[1]))
			if game_view.size != _gv_ovr_size:
				game_view.size = _gv_ovr_size
		elif root_vp_size.x > 0 and root_vp_size.y > 0:
			_size_game_view(root_vp_size)

	# Authentic Red Death Screen post-processing update
	if diablo_bridge and diablo_bridge.has_method("is_player_dead"):
		var is_dead = diablo_bridge.is_player_dead()
		if is_dead:
			death_fade = minf(death_fade + delta * 2.5, 1.0)
			if death_screen_layer:
				death_screen_layer.visible = true
			if death_screen_mat:
				death_screen_mat.set_shader_parameter("intensity", death_fade)
		else:
			death_fade = maxf(death_fade - delta * 3.0, 0.0)
			if death_fade <= 0.0 and death_screen_layer:
				death_screen_layer.visible = false
			elif death_screen_mat:
				death_screen_mat.set_shader_parameter("intensity", death_fade)

	if diablo_bridge != null and loading_layer != null:
		_update_loading_screen(delta)

	if diablo_bridge != null:
		var quit_req = diablo_bridge.is_quit_requested()
		var eng_run = diablo_bridge.is_engine_running()
		# The engine stores a fatal error before it asks to quit, so one that came in during this frame is here now.
		if quit_req and fatal_error_watch.poll():
			return
		if quit_req or (had_connected and not eng_run):
			print("[Godot-D1 Bridge] DevilutionX engine requested exit. Terminating Godot process cleanly... [diag: is_quit_requested=%s, is_engine_running=%s, had_connected=%s]" % [quit_req, eng_run, had_connected])
			diablo_bridge.quit_engine()
			LastRun.set_mark(false)
			get_tree().quit()
			return

		# Poll and process native Godot audio events
		if audio_mgr and diablo_bridge.has_method("poll_audio_events"):
			var audio_events = diablo_bridge.poll_audio_events()
			if audio_events.size() > 0:
				var player_tile = diablo_bridge.get_player_tile_pos() if diablo_bridge.has_method("get_player_tile_pos") else Vector2i(25, 25)
				audio_mgr.process_audio_events(audio_events, player_tile)

		if diablo_bridge.is_engine_ready():
			if not had_connected:
				had_connected = true
				print("[Godot-D1 Bridge] In-Process Engine Connected!")
				if hud:
					hud.set_bridge(diablo_bridge)
				_apply_hud_visibility()
				if native_25d_instance:
					native_25d_instance.diablo_bridge = diablo_bridge
				if modal_root:
					modal_root.call("set_bridge", diablo_bridge, hud.model if hud != null else null)
				if main_menu_instance and main_menu_instance.has_method("set_bridge"):
					main_menu_instance.set_bridge(diablo_bridge)

			var is_ingame = diablo_bridge.is_game_running() if diablo_bridge.has_method("is_game_running") else false
			if menu_layer:
				menu_layer.visible = not is_ingame
			if main_menu_instance:
				main_menu_instance.visible = not is_ingame
				# a phone's menus and options need its corner
				osd_layer.visible = touch_hud == null or (is_ingame and not touch_hud.options.is_visible_in_tree())

			if is_ingame != last_is_ingame:
				last_is_ingame = is_ingame
				apply_game_view()
			if diablo_bridge.has_method("get_current_level"):
				var cur_lvl = diablo_bridge.get_current_level()
				if cur_lvl != last_level_idx:
					last_level_idx = cur_lvl
					if brightness_material:
						brightness_material.set_shader_parameter("is_town", cur_lvl == 0)
			# Modal dialog & menu overlay for the game view.
			# It renders D1's authentic UI (pause/death/talk/store) with Godot Control nodes
			# (scripts/ui/modal_root.gd); the world view does not need to rebuild. is_modal_active
			# includes the gold-dialog flags (R-5b Task 2), so the layer covers those too.
			if modal_layer and diablo_bridge.has_method("is_modal_active"):
				var modal_active = diablo_bridge.is_modal_active()
				if modal_layer.visible != modal_active:
					modal_layer.visible = modal_active

			# Transparent Automap Overlay for Native 2.5D / 3D views
			if automap_layer and diablo_bridge.has_method("is_automap_active"):
				var map_active = diablo_bridge.is_automap_active()
				# The engine paints the whole map anew on every request: ten times a second is enough on a phone.
				var map_due: bool = touch_hud == null or not automap_layer.visible or Engine.get_process_frames() % 6 == 0
				if map_active:
					automap_layer.visible = true
					if map_due and diablo_bridge.has_method("get_automap_texture"):
						var map_tex = diablo_bridge.get_automap_texture()
						if map_tex:
							automap_rect.texture = map_tex
				else:
					automap_layer.visible = false

		return

func get_game_mouse_pos(screen_pos: Vector2, vp_size: Vector2) -> Vector2i:
	var norm_x = screen_pos.x / vp_size.x
	var norm_y = screen_pos.y / vp_size.y
	var game_x = int(clamp(norm_x * float(d1_width), 0.0, float(d1_width - 1)))
	var game_y = int(clamp(norm_y * float(d1_height), 0.0, float(d1_height - 1)))
	return Vector2i(game_x, game_y)

func _update_fps_label() -> void:
	if fps_label:
		fps_label.visible = show_fps

func _in_game() -> bool:
	return diablo_bridge != null and diablo_bridge.has_method("is_game_running") and diablo_bridge.is_game_running()

## A game began or ended: in a game the native view draws, outside it the main menu covers everything.
func apply_game_view():
	_update_fps_label()
	_apply_hud_visibility()
	RenderingServer.set_default_clear_color(Color(0.0, 0.0, 0.0, 1.0))
	if world_env and world_env.environment:
		world_env.environment.background_mode = Environment.BG_COLOR
		world_env.environment.background_color = Color(0.0, 0.0, 0.0, 1.0)
	if native_25d_instance:
		native_25d_instance.deactivate()

	if not _in_game():
		if modal_layer:
			modal_layer.visible = false
		if automap_layer:
			automap_layer.visible = false
		if world_env and world_env.environment:
			world_env.environment.glow_enabled = false
		if camera:
			camera.make_current()
		return

	if camera:
		camera.current = false
	if game_view:   # a 2D view: no 3D anti-aliasing on the SubViewport (saves GPU time)
		game_view.msaa_3d = 0
		game_view.screen_space_aa = 0
	if modal_layer and diablo_bridge.has_method("is_modal_active"):
		modal_layer.visible = diablo_bridge.is_modal_active()
	if native_25d_instance:
		native_25d_instance.apply_all_d1de_settings(
			hero_light_enabled,
			current_fog_mode,
			current_upscaler_mode,
			current_relief_mode,
			wet_floor,
			current_hdr_level
		)
		native_25d_instance.activate()
	apply_upscaler_mode()

## True while one of our own panels (shop, dialog, options, gold) is up: it owns the keyboard. Raw keys must not go on
## to the engine then, whose hidden game menu and gold dialog would handle them a second time (R-5b final review C1/C2),
## and G must not switch the look behind the panel (plan item 13).
func modal_panel_owns_keyboard() -> bool:
	return modal_root != null and modal_root.visible

## Gamepads belong to the engine in the game and during its videos. In the main menu and on our own panels they
## drive Godot's focus instead: the engine's own menu behind them must not move along.
func engine_takes_pads() -> bool:
	if diablo_bridge == null:
		return false
	if diablo_bridge.has_method("is_video_playing") and diablo_bridge.is_video_playing():
		return true
	return diablo_bridge.is_game_running() \
			and not modal_panel_owns_keyboard()

func _unhandled_input(event: InputEvent):
	var is_ingame = diablo_bridge.is_game_running() if (diablo_bridge and diablo_bridge.has_method("is_game_running")) else false
	# Godot turns a finger into a mouse as well. Panels and menus live on that, but in the game a tap must not send the
	# hero walking behind the thumb control.
	if touch_hud != null and is_ingame and event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var is_text_active = diablo_bridge.is_text_input_active() if (diablo_bridge and diablo_bridge.has_method("is_text_input_active")) else false

	if event is InputEventKey:
		# If user is entering text (character name, chat, IP, password) or NOT in-game:
		# DO NOT intercept letter keys such as G! They must type characters!
		if not is_text_active and is_ingame:
			if KeyMap.action_for(event) == "look":
				if event.pressed and not event.echo and not modal_panel_owns_keyboard():
					show_osd("[%s] %s" % [KeyMap.short("look"), toggle_graphics_style()])
				return

	# R-5b final review (C1/C2): the modal keyboard gate — see modal_panel_owns_keyboard(). Not
	# consumed here: modal_root._unhandled_key_input still receives the event and drives the panel
	# through the bridge's own actions (select/activate/dismiss/set_value/confirm/cancel).
	if event is InputEventKey and modal_panel_owns_keyboard():
		return

	if is_ingame:
		if native_25d_instance != null:
			if native_25d_instance.handle_input(event):
				return

	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x <= 0 or vp_size.y <= 0:
		return
		
	if event is InputEventMouseMotion:
		var mpos = get_game_mouse_pos(event.position, vp_size)
		send_input_to_d1(1, 0, 0, mpos.x, mpos.y)
	elif event is InputEventMouseButton:
		# The wheel zooms the game view, which has handled it; behind a panel it does nothing.
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			return

		var mpos = get_game_mouse_pos(event.position, vp_size)
		var btn = 1
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if diablo_bridge and diablo_bridge.has_method("has_held_item") and diablo_bridge.has_held_item():
				if diablo_bridge.has_method("drop_held_item"):
					diablo_bridge.drop_held_item()   # the HUD sees the drop through its inventory hash (R-5)
					return
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			btn = 3
			if event.pressed and diablo_bridge and diablo_bridge.has_method("get_cursor_id"):
				var cid = diablo_bridge.get_cursor_id()
				if cid > 1 and cid < 12:
					if diablo_bridge.has_method("cancel_targeting_cursor"):
						diablo_bridge.cancel_targeting_cursor()
					return
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			btn = 2
		send_input_to_d1(2, btn, Native25DView._button_state(event), mpos.x, mpos.y)
	elif event is InputEventKey:
		var raw_code = event.keycode
		if raw_code == 0:
			raw_code = event.physical_keycode
		if raw_code == 0:
			raw_code = event.key_label

		var key = diablo_bridge.godot_to_host_key(raw_code) if diablo_bridge else raw_code
		var state = 1 if event.pressed else 0
		var uni = event.unicode if event.pressed else 0
		var mod_mask = 0
		if event.shift_pressed: mod_mask |= 1
		if event.ctrl_pressed: mod_mask |= 2
		if event.alt_pressed: mod_mask |= 4
		send_input_to_d1(3, key, state, uni, mod_mask)

func send_input_to_d1(msg_type: int, code: int, state: int, x: int, y: int):
	if diablo_bridge != null:
		diablo_bridge.send_input(msg_type, code, state, x, y)

func _on_main_menu_settings_saved() -> void:
	if diablo_bridge:
		if diablo_bridge.has_method("get_d1de_torchlight"):
			hero_light_enabled = bool(diablo_bridge.get_d1de_torchlight())
		elif diablo_bridge.has_method("get_resurrected_torchlight"):
			hero_light_enabled = bool(diablo_bridge.get_resurrected_torchlight())

		if diablo_bridge.has_method("get_d1de_fog_level"):
			current_fog_mode = int(diablo_bridge.get_d1de_fog_level())
		elif diablo_bridge.has_method("get_resurrected_fog_level"):
			current_fog_mode = int(diablo_bridge.get_resurrected_fog_level())

		if diablo_bridge.has_method("get_d1de_color_profile"):
			current_color_profile = int(diablo_bridge.get_d1de_color_profile())
		elif diablo_bridge.has_method("get_resurrected_color_profile"):
			current_color_profile = int(diablo_bridge.get_resurrected_color_profile())

		if diablo_bridge.has_method("get_d1de_hdr_level"):
			current_hdr_level = int(diablo_bridge.get_d1de_hdr_level())
		elif diablo_bridge.has_method("get_resurrected_hdr_level"):
			current_hdr_level = int(diablo_bridge.get_resurrected_hdr_level())

		if diablo_bridge.has_method("get_d1de_upscaler_mode"):
			current_upscaler_mode = int(diablo_bridge.get_d1de_upscaler_mode())
		elif diablo_bridge.has_method("get_resurrected_upscaler_mode"):
			current_upscaler_mode = int(diablo_bridge.get_resurrected_upscaler_mode())

		if diablo_bridge.has_method("get_d1de_relief_mode"):
			current_relief_mode = int(diablo_bridge.get_d1de_relief_mode())
		elif diablo_bridge.has_method("get_resurrected_relief_mode"):
			current_relief_mode = int(diablo_bridge.get_resurrected_relief_mode())

		if diablo_bridge.has_method("get_d1de_wet_floor"):
			wet_floor = bool(diablo_bridge.get_d1de_wet_floor())
		elif diablo_bridge.has_method("get_resurrected_wet_floor"):
			wet_floor = bool(diablo_bridge.get_resurrected_wet_floor())


		if native_25d_instance and native_25d_instance.has_method("apply_all_d1de_settings"):
			native_25d_instance.apply_all_d1de_settings(
				hero_light_enabled,
				current_fog_mode,
				current_upscaler_mode,
				current_relief_mode,
				wet_floor,
				current_hdr_level
			)
		update_torch_light()
		update_fog_mode()
		apply_upscaler_mode()
		update_shader_params()

