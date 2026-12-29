extends RefCounted

## How much of the new look's picture a phone draws (plan item 88, stage 5): High as on the PC, Medium, Low, or Automatic.
## Automatic starts at High and goes a level down only when the 3D picture is at its coarsest (render_quality.gd) and still
## does not reach 30 frames a second. What it found is kept for that package; a new one may be faster and tries High again.
## The PC always draws all of it.
##
## Only what a phone's speed test showed to cost something is in the table: on a Doogee V20 edge smoothing and HDR cost
## next to nothing, so every level has them.

enum {HIGH, MEDIUM, LOW}
const AUTOMATIC := -1
const NAMES := ["Automatic", "High", "Medium", "Low"]   # from -1 up

const VALUES := {
	&"finest": [1.0, 0.7, 0.5],                # of the screen's resolution, for the 3D picture
	&"picture": [1.0, 1.0, 0.5],               # the size at which it leaves the layer: on Low it is drawn 1:1 and enlarged once, on the screen
	&"flat": [1.0, 1.0, 0.5],                  # and of the game view it is shown in, with the brightness pass: on Low the screen only enlarges what comes out
	&"lamp_shadows": [true, false, false],     # of torches and the hero's lantern
	&"world_shadows": [true, true, false],     # walls, houses, trees in the key light or the sun; figures always
	&"figure_light": [true, true, false],      # a dungeon's light from the side, for the shadows of figures; without it they are short and weak
	&"glow": [true, true, false],
	&"mist": [true, true, false],
	&"still": [false, false, true],            # what never moves in a level is drawn once and kept (still_picture.gd)
}

## The render layer the bodies of figures are in as well, so that a light can throw the shadows of figures only.
const FIGURES := 1 << 17
const ALL := 0xFFFFFFFF

const SECTION := "view"
const KEY := "quality"
const FOUND := "quality_found"

static var phone := RenderingServer.get_current_rendering_method() == "mobile"
static var chosen := AUTOMATIC
static var forced := -1                        # the speed test's, for the time it runs
static var path := "user://d1de_view.cfg"
static var _found := HIGH
static var _package := ""


static func current() -> int:
	if not phone:
		return HIGH
	if forced >= 0:
		return forced
	return _found if chosen == AUTOMATIC else chosen


static func value(key: StringName) -> Variant:
	return VALUES[key][current()]


static func load_choice(package: String) -> void:
	_package = package
	var cfg := ConfigFile.new()
	cfg.load(path)
	chosen = clampi(int(cfg.get_value(SECTION, KEY, AUTOMATIC)), AUTOMATIC, LOW)
	var found: Array = cfg.get_value(SECTION, FOUND, [HIGH, ""])
	_found = clampi(int(found[0]), HIGH, LOW) if found[1] == package else HIGH


## The player's; choosing Automatic again starts at High.
static func choose(level: int) -> void:
	chosen = level
	_found = HIGH
	_keep()


## The coarsest picture does not reach 30 frames a second.
static func too_slow() -> void:
	if chosen != AUTOMATIC or forced >= 0 or _found >= LOW:
		return
	_found += 1
	print("[quality] too slow at the lowest resolution: %s" % NAMES[_found + 1][0])
	_keep()


static func _keep() -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other key
	cfg.set_value(SECTION, KEY, chosen)
	cfg.set_value(SECTION, FOUND, [_found, _package])
	cfg.save(path)


## The key light or the sun throws the shadows this level has.
static func set_casters(light: Light3D) -> void:
	light.shadow_caster_mask = ALL if value(&"world_shadows") else FIGURES
