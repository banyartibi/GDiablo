extends SceneTree
# Plan item 95: pools of lava, water and acid with the ground's own broken edge (scripts/remake/dungeon/shore_kit.gd).
const Shore = preload("res://scripts/remake/dungeon/shore_kit.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Terrain = preload("res://scripts/remake/dungeon/caves_terrain.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const GRID := 112

var _failed := false

func _check(ok: bool, what: String) -> void:
	if ok:
		print("  PASS: ", what)
	else:
		_failed = true
		printerr("FAIL: ", what)

func _shore_of(pool: Dictionary, c: Vector2i) -> int:
	var s := 0
	for k in Shore.DIRS.size():
		if not pool.has(c + Shore.DIRS[k]):
			s |= 1 << k
	return s

# Plan item 96: a Caves stream that turns by a corner: (20..22, 20), then (23, 21), (24, 21), then on to the rock at x 25.. / y ..19
func _stream_case() -> void:
	Kit.set_theme(Kit.THEME_CAVES)
	var cells: Array = []
	for i in GRID * GRID:
		var x := i % GRID
		var y := i / GRID
		var c := {"nw": &"", "ne": &"", "column": false, "floor": &"stone"}
		if x >= 25 or y <= 19 or x < 10 or y > 40:
			c["rock"] = true
		elif (y == 20 and x >= 20 and x <= 22) or (y == 21 and (x == 23 or x == 24)) or (x == 12 and y == 30) or (x == 13 and y == 31):
			c["floor"] = &"lava"
		cells.append(c)
	(cells[30 * GRID + 13] as Dictionary)["rail"] = 3      # a fence at the second corner: there the pools stay apart
	var f := Terrain.field(cells, Kit.theme)
	var pool := func(x: int, y: int) -> Dictionary: return Builder.pool_at(cells, f, x, y)
	var four := [Vector2i(22, 20), Vector2i(23, 20), Vector2i(22, 21), Vector2i(23, 21)]
	var closed := 0
	for c: Vector2i in four:
		var q: Dictionary = pool.call(c.x, c.y)
		if q.is_empty() or q["kind"] != &"lava" or Shore.field(c, Vector2(23, 21) - Vector2(c), q["shore"]) <= 0.0:
			closed += 1
	_check(closed == 0, "a stream runs on over a corner, through the two ground cells beside it (%d of 4 closed)" % closed)
	if closed > 0:
		return
	var worst := 0.0
	for c: Vector2i in four:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			if not four.has(c + d):
				continue
			for i in 21:
				var u := float(i) / 20.0
				var a := Vector2(1.0, u) if d.x == 1 else Vector2(u, 1.0)
				worst = maxf(worst, absf(Shore.field(c, a, pool.call(c.x, c.y)["shore"]) - Shore.field(c + d, a - Vector2(d), pool.call(c.x + d.x, c.y + d.y)["shore"])))
	_check(worst < 0.001, "the four cells of a corner agree on the bank (%.5f)" % worst)
	var spill := 0
	for c: Vector2i in [Vector2i(23, 20), Vector2i(22, 21)]:
		var s: int = pool.call(c.x, c.y)["shore"]
		if Shore.field(c, Vector2(0.5, 0.5), s) >= 0.0:
			spill += 1
		for i in 21:
			var u := float(i) / 20.0
			for p: Vector2 in ([Vector2(1.0, u), Vector2(u, 0.0)] if c.x == 23 else [Vector2(0.0, u), Vector2(u, 1.0)]):
				if Shore.field(c, p, s) >= 0.0:
					spill += 1
	_check(spill == 0, "and the hero's ground stays: the middle and the far sides of those cells are dry (%d wet)" % spill)
	var narrow := 9.0
	for q in 60:   # wherever in the world it is, the way over the corner stays open
		narrow = minf(narrow, Shore.field(Vector2i(q * 3, q * 7 % 50), Vector2(1, 1), 0b11001111 | Shore.JOINT << 3))
	_check(narrow > 0.15, "never a thread: the liquid reaches %.2f to each side at the corner" % narrow)
	var land: Dictionary = Shore.build(Vector2i(23, 20), pool.call(23, 20)["shore"])
	var far := 0
	for v: Vector3 in land["bank"][0]:
		if Vector2(v.x, v.z).distance_to(Vector2(0, 1)) > 0.95:
			far += 1
	_check(far == 0 and (land["ground"][0] as PackedVector3Array).size() > 60, "away from the edge those cells keep the level's own ground (%d points of bank)" % far)
	_check((pool.call(21, 21) as Dictionary).is_empty() and (pool.call(12, 31) as Dictionary).is_empty() and (pool.call(13, 30) as Dictionary).is_empty(), "no other ground is touched, none with a fence on it")
	# beside the rock the bank rises to the rock's foot
	var gap := 0.0
	var high := 0.0
	for t: Array in [[Vector2i(24, 21), Vector2(1, 0)], [Vector2i(21, 20), Vector2(0, -1)], [Vector2i(22, 20), Vector2(0, -1)], [Vector2i(23, 20), Vector2(0, -1)]]:
		var c: Vector2i = t[0]
		var q: Dictionary = pool.call(c.x, c.y)
		var n := 0
		var made := Shore.build(c, q["shore"], q["lift"])
		for v: Vector3 in (made["bank"][0] as PackedVector3Array) + (made["ground"][0] as PackedVector3Array):
			var on := v.x if t[1].x > 0.0 else v.z
			if absf(on - (1.0 if t[1].x > 0.0 else 0.0)) > 0.0001 or v.y < -0.001:
				continue
			n += 1
			var u := v.z if t[1].x > 0.0 else v.x
			var k := minf(floorf(u * Terrain.STEPS), Terrain.STEPS - 1.0)
			var at := func(w: float) -> float: return Terrain.height(f, Vector2(c) + (Vector2(1.0, w) if t[1].x > 0.0 else Vector2(w, 0.0))).x
			var want: float = lerpf(at.call(k / Terrain.STEPS), at.call((k + 1.0) / Terrain.STEPS), u * Terrain.STEPS - k)
			gap = maxf(gap, absf(v.y - want))
			high = maxf(high, v.y)
		_check(n > 8, "%s: the ground reaches the rock (%d points)" % [c, n])
	_check(high > 0.1 and gap < 0.002, "no gap between the bank and the foot of the rock (foot %.2f high, off by %.4f)" % [high, gap])
	var step := 0.0
	var q24: Dictionary = pool.call(24, 21)
	var b24: Array = Shore.build(Vector2i(24, 21), q24["shore"], q24["lift"])["bank"]
	for i in (b24[0] as PackedVector3Array).size():
		if (b24[2] as PackedVector2Array)[i].x > 0.99:
			step = maxf(step, b24[0][i].y)
	_check(step < 0.06, "and falls to the liquid before it breaks off: no black wall under the rock (%.2f)" % step)
	var low := 0.0
	for v: Vector3 in Shore.build(Vector2i(24, 21), pool.call(24, 21)["shore"], pool.call(24, 21)["lift"])["liquid"][0]:
		low = maxf(low, absf(v.y - Shore.LIQUID_Y))
	_check(low < 0.0001, "the liquid itself stays level")
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	for i in solid.size():
		solid[i] = 1 if bool((cells[i] as Dictionary).get("rock", false)) or (cells[i] as Dictionary)["floor"] == &"lava" or (cells[i] as Dictionary).has("rail") else 0
	var res := Builder.build(cells, solid, 7)
	_check(int(res["stats"]["liquid"]) == 7, "seven pool cells, the corner's ground cells count as floor (%s)" % res["stats"]["liquid"])
	(res["root"] as Node).free()

func _initialize() -> void:
	_stream_case()
	var pool := {}
	for y in range(3, 8):
		for x in range(3, 9):
			pool[Vector2i(x, y)] = true
	for x in range(9, 14):
		pool[Vector2i(x, 5)] = true       # a stream one cell wide
	pool.erase(Vector2i(3, 3))
	# the outline runs on over the cell borders
	var worst := 0.0
	var open := 0
	for c: Vector2i in pool:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			if not pool.has(c + d):
				continue
			for i in 21:
				var u := float(i) / 20.0
				var a := Vector2(1.0, u) if d.x == 1 else Vector2(u, 1.0)
				worst = maxf(worst, absf(Shore.field(c, a, _shore_of(pool, c)) - Shore.field(c + d, a - Vector2(d), _shore_of(pool, c + d))))
	_check(worst < 0.001, "both cells of a border agree on the bank (largest difference %.5f)" % worst)
	# the bank stays in the liquid's cell and meets the floor level; the middle of a stream stays open
	var out_of_cell := 0
	var tris := 0
	var bare := 0
	for c: Vector2i in pool:
		var s := _shore_of(pool, c)
		var b := Shore.build(c, s)
		var bank: PackedVector3Array = b["bank"][0]
		tris += bank.size() / 3 + (b["liquid"][0] as PackedVector3Array).size() / 3
		for v in bank:
			if v.y > 0.0 or (v.y == 0.0 and (v.x < 0.0 or v.x > 1.0 or v.z < 0.0 or v.z > 1.0)):
				out_of_cell += 1
		if Shore.field(c, Vector2(0.5, 0.5), s) > 0.0:
			open += 1
		if s == 0 and not bank.is_empty():
			bare += 1
	_check(out_of_cell == 0, "the ground stays in the pool's own cells, level with the floor (%d points outside)" % out_of_cell)
	_check(open == pool.size(), "every pool cell is open in its middle (%d of %d)" % [open, pool.size()])
	_check(bare == 0, "no bank out on the open pool")
	_check(tris / pool.size() < 260, "light enough: %d triangles a cell" % (tris / pool.size()))
	# where a solid cell adjoins, the bank reaches it: no gap between floor and bank
	var gaps := 0
	for c: Vector2i in pool:
		for i in 11:
			var u := float(i) / 10.0
			var s := _shore_of(pool, c)
			if s & 1 and Shore.field(c, Vector2(0.0, u), s) >= 0.0:
				gaps += 1
			if s & 4 and Shore.field(c, Vector2(u, 0.0), s) >= 0.0:
				gaps += 1
	_check(gaps == 0, "the bank reaches the solid cells (%d gaps)" % gaps)
	# the outline is no grid: the bank's width varies along a straight side
	var lo := 9.0
	var hi := 0.0
	for i in 200:
		var w := Shore.width_at(Vector2(float(i) * 0.1, 7.3))
		lo = minf(lo, w)
		hi = maxf(hi, w)
	_check(hi - lo > 0.2, "a ragged edge: the bank is %.2f to %.2f wide" % [lo, hi])
	# the kit's node: liquid and bank, no stones, and the materials of every theme
	for t: Array in [[Kit.THEME_CAVES, &"lava"], [Kit.THEME_CAVES, &"water"], [Kit.THEME_HELL, &"lava"], [Kit.THEME_HIVE, &"water"], [Kit.THEME_CRYPT, &"lava"]]:
		Kit.set_theme(t[0])
		var n := Kit.build_liquid(t[1], 7, 0b1111, Vector2i(4, 4))
		var names := n.get_children().map(func(x: Node) -> String: return x.name)
		_check(names == ["Liquid", "Bank"], "%s %s: the liquid and its bank, nothing else (%s)" % [t[0], t[1], names])
		var bank := (n.get_node("Bank") as MeshInstance3D).material_override as ShaderMaterial
		_check(bank.shader == Kit.SH_FLOOR and float(bank.get_shader_parameter("shore")) > 0.0, "%s %s: the bank is the level's own ground" % [t[0], t[1]])
		_check(bank != Kit.floor_material(0.0), "%s %s: a material of its own" % [t[0], t[1]])
		n.free()
	# no brighter than the original's: the middle colour on the screen against the palette's average (Hell: against its veins)
	for t: Array in [[Kit.THEME_CAVES, &"lava", Vector3(204, 82, 0)], [Kit.THEME_CRYPT, &"lava", Vector3(199, 72, 13)], [Kit.THEME_HELL, &"lava", Vector3(198, 0, 0)], [Kit.THEME_HIVE, &"water", Vector3(31, 65, 25)]]:
		Kit.set_theme(t[0])
		var m := Kit.liquid_material(t[1]) as ShaderMaterial
		var c: Vector3 = m.get_shader_parameter("melt_hot") * pow(float(m.get_shader_parameter("glow")), 1.0 / 2.2) if t[1] == &"lava" else (m.get_shader_parameter("deep_color") + m.get_shader_parameter("shallow_color")) * 0.5
		var luma := Vector3(0.2126, 0.7152, 0.0722)
		var ratio := c.dot(luma) * 255.0 / (t[2] as Vector3).dot(luma)
		_check(ratio > 0.8 and ratio < 1.1, "%s: %.2f times as bright as the original" % [t[0], ratio])
	# the lava let into the Crypt's stairs is the level's own, without a bank
	Kit.set_theme(Kit.THEME_CRYPT)
	var channel := Kit.channel_lava() as ShaderMaterial
	_check(channel.get_shader_parameter("melt_hot") == (Kit.liquid_material(&"lava") as ShaderMaterial).get_shader_parameter("melt_hot") and channel.get_shader_parameter("pool") == null, "the stairs' lava has the colours of the level's pools")
	# the Poisoned Water: a level just built shows its state at once, the quest's end clears it slowly
	Kit.set_theme(Kit.THEME_CAVES)
	var water := Kit.liquid_material(&"water") as ShaderMaterial
	Kit.water_clean = -1.0
	Kit.clear_water(0.01, true)
	_check(is_equal_approx(float(water.get_shader_parameter("clean")), 1.0), "a level entered after the quest has clean water at once")
	Kit.water_clean = -1.0
	Kit.clear_water(0.01, false)
	_check(is_equal_approx(float(water.get_shader_parameter("clean")), 0.0), "before the quest it is foul")
	Kit.clear_water(0.25, true)
	_check(is_equal_approx(float(water.get_shader_parameter("clean")), 0.25), "when the quest is done it clears step by step")
	Kit.water_clean = -1.0
	Kit.set_theme(Kit.THEME_CATHEDRAL)
	print("ALL PASS: test_definitive_liquids" if not _failed else "FAILED")
	quit(1 if _failed else 0)
