extends SceneTree
# Plan item 88, stage 2: where the touch controls are, in millimetres on the glass, on every shape of screen.

const Layout := preload("res://scripts/ui/touch/touch_layout.gd")

# name -> [screen, px per mm]
const SCREENS := {
	"owner's phone": [Vector2(2772, 1280), 17.6], "5 inch, 16:9": [Vector2(1920, 1080), 17.4], "20:9": [Vector2(2400, 1080), 16.0],
	"tablet, 4:3": [Vector2(2048, 1536), 10.4],
}
const DIAMETERS := {"stick": 21.0, "main": 48.0, "skill0": 9.0, "skill1": 9.0, "skill2": 9.0, "skill3": 9.0, "skill4": 9.0, "life": 7.5, "rejuv": 7.5,
	"mana": 7.5, "portal": 7.0, "names": 7.0, "menu": 6.5, "bag": 6.5, "hero": 6.5, "demons": 6.5}

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS: " if cond else "  FAIL: ") + what)
	if not cond:
		_fails += 1


# what a part covers: the stick with the ring of life and mana round it
func _reach(l: Dictionary, part: String) -> float:
	return l["ring"] if part == "stick" else l[part]["r"]


func _init() -> void:
	for name: String in SCREENS:
		var screen: Vector2 = SCREENS[name][0]
		var mm: float = SCREENS[name][1]
		var safe := Rect2(Vector2(80, 0), screen - Vector2(80, 0))
		var l := Layout.make(screen, mm, safe)
		_test_sizes(name, l, mm)
		_test_overlap(name, l, mm)
		_test_inside(name, l, safe)
		_test_top(name, l, screen, mm)
		_test_reach(name, l, mm, safe)
		_test_sheet_fits(name, screen, mm, safe)
	_test_order()
	_test_small()
	_test_px_per_mm()
	_test_sheet_small()
	_test_bars()
	print("ALL PASS: test_touch_layout" if _fails == 0 else "test_touch_layout FAILED")
	quit(1 if _fails > 0 else 0)


# Within a hundredth: a 5 inch screen is half a millimetre too low for the whole.
func _test_sizes(name: String, l: Dictionary, mm: float) -> void:
	var wrong := DIAMETERS.keys().filter(func(p): return absf(l[p]["r"] * 2.0 - DIAMETERS[p] * mm) > 0.01 * DIAMETERS[p] * mm)
	_ok(wrong.is_empty(), "%s: sizes on the glass (wrong: %s)" % [name, wrong])
	_ok((l["map"].size - Vector2(23, 17) * mm).length() < 0.3 * mm, "%s: map 23 x 17 mm" % name)
	_ok(absf(l["ring"] - (10.5 + 2.0) * mm) < 0.125 * mm, "%s: ring 2 mm wide" % name)


func _test_overlap(name: String, l: Dictionary, mm: float) -> void:
	var bad := []
	var parts := DIAMETERS.keys()
	for i in parts.size():
		var a: Dictionary = l[parts[i]]
		var ra := _reach(l, parts[i])
		for j in range(i + 1, parts.size()):
			var b: Dictionary = l[parts[j]]
			if a["at"].distance_to(b["at"]) - ra - _reach(l, parts[j]) < mm * 0.99:
				bad.append(parts[i] + "/" + parts[j])
		var map: Rect2 = l["map"]
		if a["at"].distance_to(a["at"].clamp(map.position, map.end)) - ra < mm * 0.99:
			bad.append(parts[i] + "/map")
	_ok(bad.is_empty(), "%s: at least 1 mm between all (too close: %s)" % [name, bad])


func _test_inside(name: String, l: Dictionary, safe: Rect2) -> void:
	var out := DIAMETERS.keys().filter(func(p): return p != "main" and not safe.grow(-_reach(l, p)).has_point(l[p]["at"]))
	var quarter := Rect2(l["main"]["at"] - Vector2.ONE * l["main"]["r"], Vector2.ONE * l["main"]["r"])
	var gaps := range(5).map(func(i): return (l["skill%d" % i]["at"].distance_to(l["main"]["at"]) - l["skill%d" % i]["r"] - l["main"]["r"]) / l["mm"])
	_ok(gaps.all(func(g): return absf(g - 3.0) < 0.05), "%s: 3 mm between the main button and the skills %s" % [name, gaps])
	_ok(safe.encloses(quarter) and safe.end.distance_to(quarter.end) < 3.6 * l["mm"], "%s: the main button is the quarter of a circle in the corner" % name)
	_ok(out.is_empty() and safe.encloses(l["map"]), "%s: clear of the camera hole and the edges (out: %s)" % [name, out])


# The enemy's name and bar have the top's middle (touch_status.gd: 34 mm wide, down to 10 mm).
func _test_top(name: String, l: Dictionary, screen: Vector2, mm: float) -> void:
	var enemy := Rect2(screen.x / 2.0 - 17.5 * mm, 0, 35.0 * mm, 10.0 * mm)
	var under := ["names", "portal", "hero", "demons"].filter(func(p): return l[p]["at"].distance_to(l[p]["at"].clamp(enemy.position, enemy.end)) < l[p]["r"])
	_ok(under.is_empty(), "%s: room for the enemy's bar at the top (in its way: %s)" % [name, under])
	_ok(l["names"]["at"].distance_to(l["portal"]["at"]) < 8.6 * mm, "%s: the names' switch beside the portal" % name)


func _test_reach(name: String, l: Dictionary, mm: float, safe: Rect2) -> void:
	var left := Vector2(safe.position.x, safe.end.y)
	_ok(l["stick"]["at"].distance_to(left) <= 25.0 * mm, "%s: the stick under the left thumb" % name)
	var far := ["main", "skill0", "skill1", "skill2", "skill3", "skill4", "life", "rejuv", "mana"].filter(
		func(p): return l[p]["at"].distance_to(safe.end) > 60.5 * mm)
	_ok(far.is_empty(), "%s: the rest under the right one (too far: %s)" % [name, far])


# The owner's sketch: attack in the corner, skills round it from the bottom up, potions beside them: life, rejuvenation, mana.
func _test_order() -> void:
	var l := Layout.make(Vector2(2772, 1280), 17.6, Rect2(0, 0, 2772, 1280))
	_ok(l["life"]["at"].x < l["rejuv"]["at"].x and l["rejuv"]["at"].x < l["mana"]["at"].x and l["mana"]["at"].x < l["skill0"]["at"].x, "life, rejuvenation, mana, skills")
	var high := range(Layout.SKILLS).map(func(i): return l["skill%d" % i]["at"].y)
	_ok(high.size() == 5 and range(4).all(func(i): return high[i] > high[i + 1]), "five skills (owner, 2026-12-28), 1 lowest, 5 on top")
	var away := range(5).map(func(i): return l["skill%d" % i]["at"].distance_to(l["main"]["at"]))
	_ok(away.max() - away.min() < 1.0, "all as far from the main button")
	_ok(l["map"].end.x > 2772 - 60 and l["map"].position.y < 60 and l["portal"]["at"].x < l["map"].position.x, "map in the top right corner, the portal left of it")
	_ok(l["menu"]["at"].x < l["bag"]["at"].x and l["bag"]["at"].x < l["hero"]["at"].x, "menu, bag, hero top left")
	_ok(l["demons"]["at"].x > l["hero"]["at"].x and l["demons"]["at"].y == l["hero"]["at"].y, "a Warlock's demons right beside them")


# A screen too low for the sizes shrinks everything alike, but never below three quarters.
func _test_small() -> void:
	var l := Layout.make(Vector2(1600, 720), 16.0, Rect2(0, 0, 1600, 720))   # 45 mm high
	var k: float = l["main"]["r"] / (24.0 * 16.0)
	_ok(k < 1.0 and k >= 0.75 and absf(l["life"]["r"] / (3.75 * 16.0) - k) < 0.01, "a low screen: all smaller by one factor (%.2f)" % k)
	_test_overlap("45 mm high", l, 16.0 * k)
	_ok(absf(Layout.make(Vector2(800, 360), 16.0, Rect2(0, 0, 800, 360))["main"]["r"] - 24.0 * 16.0 * 0.75) < 0.5, "never below three quarters")


# The phone's own dots per inch; a value that makes no sense is taken as a 6.8 inch phone.
func _test_px_per_mm() -> void:
	_ok(absf(Layout.px_per_mm(Vector2(2772, 1280), 447) - 17.6) < 0.05, "447 dots per inch are 17.6 a millimetre")
	for dpi in [0, 96, 2000]:
		_ok(absf(Layout.px_per_mm(Vector2(2772, 1280), dpi) - 17.6) < 0.2, "%d dots per inch are not believed" % dpi)
	_ok(absf(Layout.px_per_mm(Vector2(2048, 1536), 264) - 10.4) < 0.05, "a tablet's are")


# The full screens (stage 3): tabs, a panel on each side, the bag's grid, the button that closes. With the stash or a shop
# there are no tabs, so the ten columns of both fit even a 5 inch screen.
func _test_sheet_fits(name: String, screen: Vector2, mm: float, safe: Rect2) -> void:
	for trade in [false, true]:
		var l := Layout.sheet(screen, mm, safe, trade)
		var what := "%s, %s" % [name, "stash" if trade else "bag"]
		var boxes := {"left": l["left"], "right": l["right"], "close": _box(l["close"])}
		for i in l["tabs"].size():
			boxes["tab%d" % i] = l["tabs"][i]
		_ok(l["tabs"].size() == (0 if trade else 4), "%s: %d tabs" % [what, l["tabs"].size()])
		_ok(boxes.values().all(func(b): return safe.encloses(b)), "%s: inside the safe area" % what)
		var bad := []
		for a in boxes:
			for b in boxes:
				if a < b and boxes[a].intersects(boxes[b]) and not (a == "close" and b == "right"):
					bad.append(a + "/" + b)
		var bag: Rect2 = Rect2(l["grid"], Vector2(10, 4) * l["cell"])
		_ok(bad.is_empty() and not bag.intersects(boxes["close"]) and l["right"].encloses(bag), "%s: nothing lies over another thing (%s)" % [what, bad])
		_ok(l["cell"] >= 5.0 * mm and l["cell"] <= 8.0 * mm + 0.01, "%s: cells of %.1f mm" % [what, l["cell"] / mm])
		var card: float = l["right"].end.y - (l["grid"].y + 5 * l["cell"])
		_ok(card >= 20.0 * mm, "%s: %.1f mm for the item under bag and belt" % [what, card / mm])
		_ok(absf(l["close"]["r"] - 3.5 * mm) < 1.0, "%s: a close button of 7 mm" % what)
		if trade:
			var stash := Rect2(l["stash"], Vector2.ONE * 10 * l["stash_cell"])
			_ok(l["stash_cell"] >= 5.0 * mm and l["left"].encloses(stash) and stash.position.y - l["left"].position.y >= 7.99 * mm, "%s: ten rows of %.1f mm under its buttons" % [what, l["stash_cell"] / mm])
		else:
			_ok(l["tabs"][0].size.x >= 9.0 * mm - 0.01 and l["left"].size.x >= 34.0 * mm, "%s: tabs of 9 mm, %.0f mm for the hero" % [what, l["left"].size.x / mm])


func _box(circle: Dictionary) -> Rect2:
	return Rect2(circle["at"] - Vector2.ONE * circle["r"], Vector2.ONE * circle["r"] * 2.0)


func _test_sheet_small() -> void:
	var l := Layout.sheet(Vector2(1600, 720), 16.0, Rect2(), false)   # 45 mm high
	_ok(l["mm"] < 16.0 and l["mm"] >= 12.0 and Rect2(0, 0, 1600, 720).encloses(l["left"]) and Rect2(0, 0, 1600, 720).encloses(l["right"]), "a low screen: the sheet shrinks too (%.1f)" % l["mm"])
	var big := Layout.sheet(Vector2(2732, 2048), 9.3, Rect2(), false)
	_ok(big["left"].size.x < 75 * 9.3 and absf(big["tabs"][0].position.x + big["right"].end.x - 2732) < 2.0, "a big tablet: in the middle, not stretched")


# Android's own buttons stand at the right edge, or at the left one when the phone is held the other way round. They take
# every touch there: on a Doogee V20 the X of the options was under them.
func _test_bars() -> void:
	var screen := Vector2(2400, 1080)
	var hole := Rect2(80, 0, 2320, 1080)
	_ok(Layout.beside_bars(hole, screen, Vector2(0, 132), 16.0) == Rect2(80, 0, 2188, 1080), "clear of the buttons at the right")
	_ok(Layout.beside_bars(hole, screen, Vector2(132, 0), 16.0) == Rect2(132, 0, 2268, 1080), "and at the left, where the camera is too")
	_ok(Layout.beside_bars(Rect2(), screen, Vector2(0, 132), 16.0) == Rect2(0, 0, 2268, 1080), "without a word about the camera too")
	_ok(Layout.beside_bars(hole, screen, Vector2.ZERO, 16.0) == hole, "a phone moved by gestures loses nothing")
	_ok(Layout.beside_bars(hole, screen, Vector2(0, 900), 16.0) == hole, "an answer that cannot be is not believed")
	var safe := Layout.beside_bars(hole, screen, Vector2(0, 132), 16.0)
	var bar := Rect2(2268, 0, 132, 1080)
	var options = load("res://scripts/ui/touch/touch_options.gd").new()
	options.place(screen, 16.0, safe)
	var under: Array = [options.close.get_rect()]
	for l: Dictionary in [Layout.menu(screen, 16.0, safe), Layout.sheet(screen, 16.0, safe, false)]:
		under.append(Rect2(l["close"]["at"] - Vector2.ONE * l["close"]["r"], Vector2.ONE * l["close"]["r"] * 2.0))
	_ok(under.all(func(r): return not r.intersects(bar)), "no X is under them: %s" % [under])
	options.free()
