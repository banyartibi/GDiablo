extends RefCounted

## "Show FPS" (plan item 88): Off, Short, how many pictures a second, or Long, which also tells where a frame's time goes, so
## that one screenshot of a phone shows what holds it up. Whether it shows is the engine's setting (diablo.ini, Graphics); how
## much it says is kept here.

const RenderQuality = preload("res://scripts/platform/render_quality.gd")

enum {OFF, SHORT, LONG}
const NAMES := [["Off", "Ki"], ["Short", "Rövid"], ["Long", "Hosszú"]]
const SECTION := "view"
const KEY := "fps_line_long"

static var path := "user://d1de_view.cfg"
static var long := false


static func load_choice() -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	long = bool(cfg.get_value(SECTION, KEY, false))


## Off keeps which of the two it was.
static func choose(line: int) -> void:
	if line == OFF:
		return
	long = line == LONG
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other key
	cfg.set_value(SECTION, KEY, long)
	cfg.save(path)


## `sum`: frame_clock.gd's, of the last second.
static func text(fps: int, sum: RefCounted) -> String:
	if not long:
		return "%d FPS" % fps
	return "%d FPS | %s | 3D %d%%\nlongest %d ms, %d Hz" % [fps, sum.text(), roundi(RenderQuality.shared().scale * 100.0), roundi(sum.longest),
		roundi(DisplayServer.screen_get_refresh_rate())]
