extends SceneTree

# RemakeLevelPalette (item 92): the engine's pieces say which of the theme's palettes a level has, and the kit's stone,
# floor and rock follow it. Synthetic pieces, no game data.

const Palette = preload("res://scripts/remake/dungeon/level_palette.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Terrain = preload("res://scripts/remake/dungeon/caves_terrain.gd")

var _failed := false

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failed = true

func _piece(h: int, above: Color, below: Color) -> Dictionary:
	var img := Image.create(64, h, false, Image.FORMAT_RGBA8)
	img.fill(below)
	if h > 32:
		img.fill_rect(Rect2i(0, 0, 64, h - 32), above)
	return {"width": 64, "height": h, "rgba": img.get_data()}

func _near(a: Vector3, b: Vector3, d := 0.01) -> bool:
	return (a - b).length() < d

func _initialize() -> void:
	var red := Color(0.6, 0.2, 0.2)
	var blue := Color(0.2, 0.2, 0.6)
	var dark := Color(0.2, 0.1, 0.1)
	var clear := Color(0, 0, 0, 0)
	var pics := {1: _piece(32, clear, red), 2: _piece(160, blue, red), 3: _piece(32, clear, dark)}
	var cells := [{"floor": &"stone"}, {"floor": &"stone", "nw": &"wall"}, {"floor": &"void"}, {"floor": &"lava"},
		{"floor": &"stone", "column": true}]
	var grid := PackedInt32Array([1, 2, 3, 2, 2])
	var get_pic := func(id: int) -> Dictionary: return pics.get(id, {})
	var m := Palette.measure(cells, grid, get_pic)
	_check(_near(m.get(&"floor", Vector3.ZERO), Vector3(0.6, 0.2, 0.2)), "the floor is the floor pieces' average")
	_check(_near(m.get(&"wall", Vector3.ZERO), Vector3(0.2, 0.2, 0.6)), "the wall is what stands above the floor")
	_check(_near(m.get(&"mass", Vector3.ZERO), Vector3(0.2, 0.1, 0.1)), "the mass is the solid cells' average")
	var bright := {1: _piece(32, clear, Color(pow(0.6, 0.5), pow(0.2, 0.5), pow(0.2, 0.5)))}
	var g := Palette.measure([cells[0]], PackedInt32Array([1]), func(id: int) -> Dictionary: return bright[id], 0.5)
	_check(_near(g[&"floor"], Vector3(0.6, 0.2, 0.2)), "the engine's gamma is undone, so the slider changes no factor")
	_check(Palette.measure([], PackedInt32Array(), get_pic).is_empty(), "no level, no colours")
	# the Caves and the Hive: solid rock, whose edge is a face and whose inside is the mass
	var rocks: Array = []
	var ids := PackedInt32Array()
	for y in 112:
		for x in 112:
			var rock := x >= 50
			rocks.append({"floor": &"stone", "rock": true} if rock else {"floor": &"stone"})
			ids.append(1 if not rock else (2 if x == 50 else 3))
	var k := Palette.measure(rocks, ids, get_pic)
	_check(_near(k.get(&"wall", Vector3.ZERO), Vector3(0.2, 0.2, 0.6)), "a rock beside the floor shows its face")
	_check(_near(k.get(&"mass", Vector3.ZERO), Vector3(0.2, 0.1, 0.1)), "a rock among rocks shows its top")
	var high := _piece(160, dark, clear)
	var top_only := Palette.measure([cells[2]], PackedInt32Array([3]), func(_id: int) -> Dictionary: return high)
	_check(_near(top_only.get(&"mass", Vector3.ZERO), Vector3(0.2, 0.1, 0.1)), "the Hive's mass is drawn high up in its pieces and still counts")
	# Hell: pale bones before dark flesh
	var img := Image.create(64, 160, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.3, 0.1, 0.1))
	img.fill_rect(Rect2i(0, 0, 64, 64), Color(0.6, 0.7, 0.8))
	var both := {"width": 64, "height": 160, "rgba": img.get_data()}
	var h := Palette.measure([cells[1]], PackedInt32Array([2]), func(_id: int) -> Dictionary: return both, 1.0, true)
	_check(_near(h.get(&"bone", Vector3.ZERO), Vector3(0.6, 0.7, 0.8)) and _near(h.get(&"wall", Vector3.ZERO), Vector3(0.3, 0.1, 0.1)), "Hell's bones and flesh are measured apart")
	_check(not m.has(&"bone"), "and only Hell's")

	var painted := {&"hive": {&"floor": Vector3(0.3, 0.3, 0.3), &"mass": Vector3(0.2, 0.2, 0.2)}}
	var same := Palette.factors(&"hive", {&"floor": Vector3(0.3, 0.3, 0.3)}, painted)
	_check(same == {&"floor": Vector3.ONE}, "the palette the theme was painted after changes nothing")
	var f := Palette.factors(&"hive", {&"floor": Vector3(0.39, 0.3, 0.001), &"wall": Vector3.ONE}, painted)
	_check(f[&"floor"].x > 1.2 and f[&"floor"].x < 1.3 and f[&"floor"].y == 1.0, "more red in the palette, more red in the floor")
	_check(is_equal_approx(f[&"floor"].z, 0.55) and not f.has(&"wall"), "a factor has a limit; an unpainted kind stays as it is")
	_check(Palette.factors(&"nowhere", {&"floor": Vector3.ONE}, painted).is_empty(), "an unknown theme stays as it is")

	# a palette far from the painted one: brown cannot be had from teal by factors
	var teal := Vector3(0.15, 0.37, 0.39)
	var brown := Vector3(0.138, 0.112, 0.072)
	var got := Palette.move(teal, Vector3(1.61, 0.92, 0.63), brown)
	_check(got.x > got.y and got.y > got.z, "far from the painted palette the colour takes the level's hue (%s)" % got)
	_check(absf((got.x + got.y + got.z) - (teal.x + teal.y + teal.z)) < 0.02, "and keeps its own brightness")
	_check(_near(Palette.move(teal, Vector3.ONE, brown), teal, 0.001), "in the painted palette it does not move")
	_check(_near(Palette.move(teal, Vector3(1.1, 1.0, 1.0), Vector3.ZERO), teal * Vector3(1.1, 1.0, 1.0), 0.001), "without a measured colour only the factor counts")
	var pool := Palette.measure([{"floor": &"water"}], PackedInt32Array([1]), get_pic)
	_check(_near(pool.get(&"pool", Vector3.ZERO), Vector3(0.6, 0.2, 0.2)), "a pool is measured")
	_check((Palette.look(&"hive", {&"floor": Vector3(0.3, 0.3, 0.3)}, painted)[&"seen"] as Dictionary).has(&"floor"), "the look carries what was seen")
	for theme in [Kit.THEME_CATHEDRAL, Kit.THEME_CATACOMBS, Kit.THEME_CAVES, Kit.THEME_HELL, Kit.THEME_HIVE, Kit.THEME_CRYPT]:
		_check(Palette.PAINTED_AFTER.has(theme), "%s: the level it was painted after is known" % theme)

	# the kit
	Kit.set_theme(Kit.THEME_CRYPT)
	var plain := Kit.stone_material(0.0)
	var base: Vector3 = plain.get_shader_parameter("stone_light")
	Kit.set_theme(Kit.THEME_CRYPT, {&"wall": Vector3(0.5, 1.0, 1.5), &"floor": Vector3(1.5, 1.0, 1.0), &"mass": Vector3(1.0, 0.5, 1.0)})
	var moved := Kit.stone_material(0.0)
	_check(moved != plain and _near(moved.get_shader_parameter("stone_light"), base * Vector3(0.5, 1.0, 1.5), 0.001), "the stone moves with the wall's factor")
	_check(moved.get_shader_parameter("vein_color") == plain.get_shader_parameter("vein_color"), "lava and embers keep their colour")
	_check(Kit.stone_material(0.0) == moved, "one material a palette, not one a call")
	var floor_moved: Vector3 = Kit.floor_material(0.0).get_shader_parameter("slab_light")
	_check(is_equal_approx(floor_moved.x, (Kit.THEME_FLOOR[&"crypt"]["slab_light"] as Vector3).x * 1.5), "the floor moves with its own factor")
	var mass_moved: Vector3 = Kit.mass_material().get_shader_parameter("slab_light")
	_check(is_equal_approx(mass_moved.y, (Kit.THEME_MASS[&"crypt"]["slab_light"] as Vector3).y * 0.5), "the mass moves with its own factor")
	Kit.set_theme(Kit.THEME_HIVE, {&"mass": Vector3(1.5, 0.6, 0.6), &"wall": Vector3(1.4, 1.0, 0.7)})
	var top: Vector3 = Terrain.material(&"hive").get_shader_parameter("top_light")
	_check(is_equal_approx(top.x, (Terrain.ROCK_LOOK[&"hive"]["top_light"] as Vector3).x * 1.5), "the Hive's bubbles move with the mass")
	var tube: Color = (Terrain.tube_material() as ShaderMaterial).get_shader_parameter("base_color")
	_check(is_equal_approx(tube.r, (Terrain.TUBE_LOOK[&"light"]["base_color"] as Color).r * 1.4), "its tubes with the wall")
	Kit.set_theme(Kit.THEME_HELL)
	var bone: Color = Kit._hell_bone_material().get_shader_parameter("base_color")
	Kit.set_theme(Kit.THEME_HELL, {&"bone": Vector3(1.0, 0.7, 0.8), &"wall": Vector3(0.6, 1.0, 1.0)})
	var pink: Color = Kit._hell_bone_material().get_shader_parameter("base_color")
	_check(is_equal_approx(pink.g, bone.g * 0.7) and is_equal_approx(pink.r, bone.r), "Hell's bones move with their own factor")
	Kit.set_theme(Kit.THEME_CRYPT)
	_check(Kit.stone_material(0.0) == plain, "a level without a measured palette has the painted colours")
	Kit.set_theme(Kit.THEME_CATHEDRAL)
	print("FAILED" if _failed else "ALL PASS")
	quit(1 if _failed else 0)
