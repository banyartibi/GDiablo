extends RefCounted

## How the Definitive Edition's 3D picture is drawn on a PC (plan item 144, owner 2026-12-28): every pixel of the screen, as
## always; fewer, enlarged by AMD FSR 2, which is lighter for the graphics card; or more than the screen has, the sharpest and
## the heaviest. Figures, items and the interface have their own pictures and stay as sharp as they are. FSR 2 is what Godot
## brings along; it needs the desktop renderer. A phone follows its own quality level (quality_level.gd).

const ArtStylePref = preload("res://scripts/art_style_pref.gd")

enum {NATIVE, FSR2, FINE}
const NAMES := ["Native", "AMD FSR 2", "Supersampling (150%)"]
const FINE_SCALE := 1.5
enum {QUALITY, BALANCED, PERFORMANCE, NATIVE_AA}      # as kept in players' files; Native AA came later (owner, 2026-12-28)
const QUALITY_NAMES := ["Quality (67%)", "Balanced (59%)", "Performance (50%)", "Native AA (100%)"]
const PARTS := [0.67, 0.59, 0.5, 1.0]  # of the screen's width and height, what FSR 2 itself calls so; at 100% it only smooths
const QUALITY_ORDER := [NATIVE_AA, QUALITY, BALANCED, PERFORMANCE]     # as the settings show them

const SECTION := "view"
const KEY := "upscaler_3d"
const QUALITY_KEY := "quality_3d"

static var possible := RenderingServer.get_current_rendering_method() == "forward_plus"
static var chosen := NATIVE
static var quality := QUALITY


static func load_choice(path := ArtStylePref.PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	chosen = int(cfg.get_value(SECTION, KEY, NATIVE))
	quality = int(cfg.get_value(SECTION, QUALITY_KEY, QUALITY))
	if not chosen in range(NAMES.size()):
		chosen = NATIVE
	if not quality in range(PARTS.size()):
		quality = QUALITY


static func choose(kind: int, level: int, path := ArtStylePref.PATH) -> void:
	chosen = kind
	quality = level
	if path == ArtStylePref.PATH and not ArtStylePref.enabled():
		return
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other key
	cfg.set_value(SECTION, KEY, chosen)
	cfg.set_value(SECTION, QUALITY_KEY, quality)
	cfg.save(path)


## (what is chosen, FSR 2's level), or (-2, -2) where there is nothing to choose.
static func state() -> Vector2i:
	return Vector2i(chosen, quality) if possible else Vector2i(-2, -2)


## Of the screen's width and height, so much is drawn.
static func part() -> float:
	return 1.0 if not possible else [1.0, PARTS[quality], FINE_SCALE][chosen]


## The 3D picture as chosen; `size` of the screen's resolution instead when something measures.
static func dress(viewport: SubViewport, size := -1.0) -> void:
	var fsr := possible and chosen == FSR2 and size <= 0.0
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = size if size > 0.0 else part()
	# FSR 2 smooths the edges itself. 4x MSAA costs about 1 ms more at 1440p; FXAA covers the rest.
	viewport.msaa_3d = Viewport.MSAA_DISABLED if fsr else Viewport.MSAA_2X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if fsr else Viewport.SCREEN_SPACE_AA_FXAA
