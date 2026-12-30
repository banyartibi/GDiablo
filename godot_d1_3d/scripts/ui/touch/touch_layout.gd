extends RefCounted

## Where the touch controls are (plan item 88, stage 2), in millimetres on the glass, so they fit the same thumb on every
## phone. After the owner's sketch, docs/superpowers/specs/2026-12-23-android/fight.webp.

const STICK_R := 10.5
const RING := 2.0          # life and mana round the stick
const MAIN_R := 24.0       # the attack: a quarter of a circle in the corner, 3 mm from the skills (owner, 2026-12-28)
const SKILL_R := 4.5
const POTION_R := 3.75
const PORTAL_R := 3.5      # and the switch of the things' names beside it
const ENEMY_HALF := 18.5   # the enemy's bar at the top (touch_status.gd) with a margin
const CORNER_R := 3.25
const MAP := Vector2(23.0, 17.0)
const EDGE := 2.5          # to the edge of the usable screen
const GAP := 1.0
const SKILLS := 5          # round the main button (owner, 2026-12-28; four before)
const ARC_R := 31.5        # from the corner, as near as five have room between the screen's two edges
const ARC_FROM := 171.6    # degrees, counted from the right, up is 90
const ARC_STEP := 18.3

## The room the sizes above need; a smaller screen shrinks all of them alike, down to MIN_FACTOR.
const NEEDS := Vector2(93.0, 62.5)     # high: the skills, the map, and the name of a thing between them
const MIN_FACTOR := 0.75

## The full screens (stage 3): two panels, tabs at the left edge, the button that closes in the top right corner.
const TAB := 9.0
const CLOSE_R := 3.5
const HEADER := 8.0        # above the stash's grid, or beside the close button where the width is short
const CELL := 8.0          # of the bag, at most
const HERO_W := 35.0       # at least, for what stands left of the bag
const CARD_H := 22.0       # for the item below bag and belt
const SHEET_MAX := Vector2(165.0, 100.0)       # a tablet's sheet is not stretched further
const SHEET_NEEDS := Vector2(104.0, 60.0)
const NARROW := 120.0      # below this many mm across every margin is thin

const MENU_NEEDS := Vector2(104.0, 62.0)
const MENU_WIDE := Vector2(54.0, 76.0)         # the menus' panel, at least and at most
const MENU_SHARE := 0.42                       # of the width: the seven heroes stand beside it (owner, 2026-12-27)
const MENU_HIGH := 92.0

## Screens from a small phone to a big tablet, corner to corner in inches; the owner's phone where that is not known.
const DIAGONALS := Vector2(4.5, 14.0)
const USUAL_DIAGONAL := 6.83
const MM_PER_INCH := 25.4
const WIDEST_BAR := 15.0   # mm; Android's buttons take 7 to 8


## The glass under a picture of this size: [px per mm, the part without holes, rounded corners and Android's buttons]. On the PC (D1DE_TOUCH=1)
## the window stands for it: D1DE_TOUCH_INCHES, else the owner's phone.
static func glass(screen: Vector2) -> Array:
	if OS.has_feature("android"):
		var mm := px_per_mm(screen, DisplayServer.screen_get_dpi())
		return [mm, beside_bars(Rect2(DisplayServer.get_display_safe_area()), screen, android_bars(), mm)]
	var inches := OS.get_environment("D1DE_TOUCH_INCHES").to_float()
	return [px_per_mm(screen, roundi(screen.length() / inches) if inches > 0.0 else 0), Rect2()]


## Without the strips where Android's own buttons (back, home) stand, `bars` px wide at the left and the right edge. Also
## while they are hidden: a swipe brings them back over the game, and then they take every touch there.
static func beside_bars(safe: Rect2, screen: Vector2, bars: Vector2, px_mm: float) -> Rect2:
	if bars == Vector2.ZERO or maxf(bars.x, bars.y) > WIDEST_BAR * px_mm or minf(bars.x, bars.y) < 0.0:
		return safe
	var free := Rect2(bars.x, 0.0, screen.x - bars.x - bars.y, screen.y)
	return safe.intersection(free) if safe.has_area() else free


## Their widths at the left and the right edge, whether they are shown or not. None on a phone moved by gestures.
static func android_bars() -> Vector2:
	var runtime: Object = Engine.get_singleton("AndroidRuntime") if Engine.has_singleton("AndroidRuntime") else null
	var activity: Variant = runtime.getActivity() if runtime != null else null
	var window: Variant = activity.getWindow() if activity != null else null
	var decor: Variant = window.getDecorView() if window != null else null
	var insets: Variant = decor.getRootWindowInsets() if decor != null else null
	return Vector2(int(insets.getStableInsetLeft()), int(insets.getStableInsetRight())) if insets != null else Vector2.ZERO


static func px_per_mm(screen: Vector2, dpi: int) -> float:
	var diagonal := screen.length() / maxf(float(dpi), 1.0)
	if diagonal < DIAGONALS.x or diagonal > DIAGONALS.y:
		diagonal = USUAL_DIAGONAL
	return screen.length() / diagonal / MM_PER_INCH


## `safe`: the part of the screen without the camera hole. Circles as {"at", "r"}, the map as a Rect2, the outer edge of the ring as a radius.
static func make(screen: Vector2, px_mm: float, safe: Rect2) -> Dictionary:
	var room := (safe if safe.has_area() else Rect2(Vector2.ZERO, screen))
	var mm := px_mm * clampf(minf(room.size.x / px_mm / NEEDS.x, room.size.y / px_mm / NEEDS.y), MIN_FACTOR, 1.0)
	var l := {}
	var circle := func(name: String, at: Vector2, r: float) -> void:
		l[name] = {"at": at, "r": r * mm}
	var bottom_left := Vector2(room.position.x, room.end.y)
	var top_right := Vector2(room.end.x, room.position.y)

	var ring := STICK_R + RING
	circle.call("stick", bottom_left + Vector2(ring + EDGE, -ring - EDGE) * mm, STICK_R)
	l["ring"] = ring * mm

	var main := room.end - Vector2.ONE * EDGE * mm          # the whole circle's middle; the other three quarters are off the glass
	circle.call("main", main, MAIN_R)
	for i in SKILLS:
		var turn := deg_to_rad(ARC_FROM - ARC_STEP * i)
		circle.call("skill%d" % i, main + Vector2(cos(turn), -sin(turn)) * ARC_R * mm, SKILL_R)
	var x: float = l["skill0"]["at"].x - (SKILL_R + GAP + POTION_R) * mm
	for potion in ["mana", "rejuv", "life"]:
		circle.call(potion, Vector2(x, room.end.y - (POTION_R + EDGE) * mm), POTION_R)
		x -= (POTION_R * 2.0 + GAP) * mm

	l["map"] = Rect2(top_right + Vector2(-MAP.x - EDGE, EDGE) * mm, MAP * mm)
	circle.call("portal", l["map"].position + Vector2(-PORTAL_R - GAP * 1.5, PORTAL_R) * mm, PORTAL_R)
	var beside := Vector2(-PORTAL_R * 2.0 - GAP * 1.5, 0) * mm                       # left of the portal, or under it where
	if l["portal"]["at"].x + beside.x - PORTAL_R * mm < screen.x / 2.0 + ENEMY_HALF * mm:       # the enemy's bar would be in the way
		beside = Vector2(0, PORTAL_R * 2.0 + GAP * 1.5) * mm
	circle.call("names", l["portal"]["at"] + beside, PORTAL_R)
	x = room.position.x + (CORNER_R + EDGE) * mm
	for button in ["menu", "bag", "hero", "demons"]:
		circle.call(button, Vector2(x, room.position.y + (CORNER_R + EDGE) * mm), CORNER_R)
		x += (CORNER_R * 2.0 + GAP * 1.5) * mm
	l["mm"] = mm
	return l


## The full screens' places: `left` and `right` panels, `tabs` (Rect2), `close` (a circle), `grid` and `cell` for the bag, all in px.
## `trade`: with the stash or a shop on the left; no tabs, and `stash`, `stash_cell` for the stash's ten columns.
static func sheet(screen: Vector2, px_mm: float, safe: Rect2, trade := false) -> Dictionary:
	var room := (safe if safe.has_area() else Rect2(Vector2.ZERO, screen))
	var mm := px_mm * clampf(minf(room.size.x / px_mm / SHEET_NEEDS.x, room.size.y / px_mm / SHEET_NEEDS.y), MIN_FACTOR, 1.0)
	var narrow := room.size.x / mm < NARROW
	var edge := 1.0 if narrow else 2.0
	var gap := 1.0 if narrow else 1.5
	var pad := 0.6 if narrow else 1.5
	var all := (room.size / mm - Vector2.ONE * edge * 2.0).min(SHEET_MAX)      # everything below in mm, from its corner
	var l := {"mm": mm, "tabs": [], "pad": pad * mm, "gap": gap * mm, "glass": room}

	var stash_cell := minf((all.y - HEADER - pad * 2.0) / 10.0, ((all.x - gap) / 2.0 - pad * 2.0) / 10.0)
	var from := 0.0 if trade else TAB + gap
	var least := stash_cell * 10.0 + pad * 2.0 if trade else HERO_W
	var wide := all.x - from - gap - least - pad * 2.0
	var high := all.y - pad * 2.0 - CARD_H - gap * 2.0
	var beside := minf((wide - CLOSE_R * 2.0 - 1.0) / 10.0, high / 5.0)          # the close button right of the bag
	var above := minf(wide / 10.0, (high - HEADER) / 5.0)                      # or over its last column
	var cell := minf(maxf(beside, above), CELL)
	var right_w := cell * 10.0 + pad * 2.0 + (CLOSE_R * 2.0 + 1.0 if beside >= above else 0.0)
	var left_w := all.x - from - gap - right_w
	if trade:
		var spare := left_w - least                                             # a wide screen: both panels grow alike
		left_w = least + spare / 2.0
		right_w += spare / 2.0

	var corner := room.position + (room.size - all * mm) / 2.0
	var box := func(at: Vector2, size: Vector2) -> Rect2:
		return Rect2(corner + at * mm, size * mm)
	if not trade:
		for i in 4:
			l["tabs"].append(box.call(Vector2(0, (TAB + gap) * i), Vector2.ONE * TAB))
	l["left"] = box.call(Vector2(from, 0), Vector2(left_w, all.y))
	l["right"] = box.call(Vector2(all.x - right_w, 0), Vector2(right_w, all.y))
	l["close"] = {"at": corner + Vector2(all.x - CLOSE_R, CLOSE_R) * mm, "r": CLOSE_R * mm}
	l["cell"] = cell * mm
	l["grid"] = l["right"].position + Vector2(pad, pad if beside >= above else HEADER) * mm
	l["stash_cell"] = stash_cell * mm
	l["stash"] = l["left"].position + Vector2((left_w - stash_cell * 10.0) / 2.0, HEADER) * mm
	return l


## The menus' places (stage 4): `panel` at the right edge, `free` beside it, `close` in the panel's corner, in px.
static func menu(screen: Vector2, px_mm: float, safe: Rect2) -> Dictionary:
	var whole := (safe if safe.has_area() else Rect2(Vector2.ZERO, screen))
	var mm := px_mm * clampf(minf(whole.size.x / px_mm / MENU_NEEDS.x, whole.size.y / px_mm / MENU_NEEDS.y), MIN_FACTOR, 1.0)
	var room := whole.grow(-2.0 * mm)
	var wide := clampf(room.size.x * MENU_SHARE, MENU_WIDE.x * mm, MENU_WIDE.y * mm)
	var high := minf(room.size.y, MENU_HIGH * mm)
	var panel := Rect2(room.end.x - wide, room.position.y + (room.size.y - high) / 2.0, wide, high)
	return {"mm": mm, "panel": panel, "free": Rect2(room.position, Vector2(room.size.x - wide - 3.0 * mm, room.size.y)),
		"close": {"at": Vector2(panel.end.x - CLOSE_R * mm, panel.position.y + CLOSE_R * mm), "r": CLOSE_R * mm}}
