extends SceneTree

# Plan item 145: the pictures of the PC's stone HUD and the frame of its windows. Engine-free.

const StoneArt = preload("res://scripts/ui/stone_art.gd")
const Places = preload("res://scripts/ui/stone_places.gd")

const SCREENS := {Vector2(1280, 720): 0.62, Vector2(1920, 1080): 0.75, Vector2(2560, 1440): 1.0, Vector2(3440, 1440): 1.0, Vector2(3840, 2160): 1.5}

var failures := 0


func check(label: String, condition: bool) -> void:
	print(("PASS  " if condition else "FAIL  ") + label)
	if not condition:
		failures += 1


func _initialize() -> void:
	for screen: Vector2 in SCREENS:
		check("%s: %.2f times the size at 1440p" % [screen, SCREENS[screen]], is_equal_approx(StoneArt.scale_of(screen), SCREENS[screen]))
	check("a narrow window gets a bar it has room for", Places.PICTURE.size.x * StoneArt.scale_of(Vector2(1100, 1440)) <= 1100.0)
	for name_ in ["bar", "medal", "frame", "plaque", "fist", "window", "slab"]:
		check("there is a picture of the " + name_, StoneArt.picture(name_, 1.0) != null)
	var one: Texture2D = StoneArt.picture("bar", 1.0)
	check("the bar's is as large as its table says %s" % one.get_size(), one.get_size() == Places.PICTURE.size)
	check("and is made once for a size", StoneArt.picture("bar", 1.0) == one and StoneArt.picture("bar", 0.75) != one)
	check("three quarters are three quarters %s" % StoneArt.picture("bar", 0.75).get_size(), StoneArt.picture("bar", 0.75).get_size() == (Places.PICTURE.size * 0.75).round())
	var frame: StyleBoxTexture = StoneArt.nine("window", 1.5)
	check("a window's corners grow with it", frame.texture_margin_left == 90.0 and frame.texture_margin_top == 90.0 and frame.texture.get_size() == Vector2(600, 600))
	check("a place's frame lies round it", StoneArt.nine("frame", 1.0).expand_margin_left == 9.0)
	_open_places()
	print("ALL PASS" if failures == 0 else "FAILED: %d" % failures)
	quit(1 if failures > 0 else 0)


## Where the table says a place is, the picture is open; between them it is stone.
func _open_places() -> void:
	var art: Image = StoneArt.picture("bar", 1.0).get_image()
	var at := func(p: Vector2) -> float: return art.get_pixelv(Vector2i(p - Places.PICTURE.position)).a
	for name_: StringName in Places.PLACES:
		var r: Rect2 = Places.PLACES[name_]
		if name_ in [&"level", &"character", &"inventory", &"spellbook", &"quests", &"automap", &"menu"]:
			check("%s: a plate, not a hole" % name_, at.call(r.get_center()) > 0.99)
		elif name_ == &"xp":
			check("the line of experience is open on both sides of the level", at.call(r.position + Vector2(100, 5)) < 0.9 and at.call(r.end - Vector2(100, 5)) < 0.9)
		else:
			check("%s: open in the middle, stone round it" % name_, at.call(r.get_center()) < 0.5 and at.call(r.position - Vector2(3, 3)) > 0.99)
	for side in [-1.0, 1.0]:
		var middle := Vector2(Places.ORB.x * side, -Places.ORB.y)
		check("the glass is open", at.call(middle) < 0.2 and at.call(middle + Vector2(0, 60)) < 0.5)
		check("and as large as the table says", at.call(middle + Vector2(Places.GLASS + 3.0, 0)) > 0.99)


