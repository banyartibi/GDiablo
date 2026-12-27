extends SceneTree

# Remake Cathedral spells and missiles, Task 6 (docs/superpowers/plans/2026-12-13-remake-cathedral-monsters-spells.md):
# unknown graphics stay 2D, a volley keeps at most 8 lights, a reused id is rebuilt, an arrow turns to its motion, a
# still Lightning segment turns along its chain.

const Host = preload("res://scripts/remake/fx/fx_host.gd")
const Fx = preload("res://scripts/remake/fx/missile_fx.gd")
const Parts = preload("res://scripts/remake/fx/fx_parts.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _initialize() -> void:
	var h := Host.new()
	root.add_child(h)
	await process_frame
	h.focus = Vector3(10, 0, 10)
	h.update(0.016, [{"id": 1, "type": 99, "world": Vector3(10, 0, 10)}, {"id": 2, "type": Fx.GFX_FIREBALL, "world": Vector3(10, 0, 10)}])
	if h.drawn_ids() != PackedInt32Array([2]):
		_fail("an unknown graphic stays 2D: %s" % str(h.drawn_ids()))
	var volley: Array = []
	for i in 60:
		volley.append({"id": 100 + i, "type": Fx.GFX_CHARGED_BOLT, "world": Vector3(10.0 + 0.1 * float(i), 0, 10)})
	h.update(0.016, volley)
	if h.lit_count() > Host.MAX_FX_LIGHTS or h.effects.size() != 60:
		_fail("60 bolts drawn, at most %d lit: %d drawn, %d lit" % [Host.MAX_FX_LIGHTS, h.effects.size(), h.lit_count()])
	h.update(0.016, [{"id": 100, "type": Fx.GFX_ARROW, "world": Vector3(10, 0, 10)}])
	if (h.effects[100] as Fx).graphic != Fx.GFX_ARROW or h.effects.size() != 1:
		_fail("a reused id is rebuilt as its new graphic, the rest freed")
	h.update(0.016, [{"id": 100, "type": Fx.GFX_ARROW, "world": Vector3(11, 0, 10)}])
	var expect := atan2(-1.0, 0.0)
	if absf(angle_difference(float(h.effects[100].heading), expect)) > 0.01:
		_fail("an arrow flying +X heads %.2f, got %.2f" % [expect, float(h.effects[100].heading)])
	# Apocalypse (owner 2026-12-15, no effect / some booms missing): one boom after the other on every monster; the
	# engine id is a list index that shifts when an earlier missile ends, so a burst is keyed by its graphic and place
	h.update(0.016, [{"id": 7, "type": Fx.GFX_APOCALYPSE, "world": Vector3(10, 0, 10), "anim_frame": 1}])
	var boom1: Node = h.effect_for(7)
	h.update(0.016, [{"id": 7, "type": Fx.GFX_APOCALYPSE, "world": Vector3(10, 0, 10), "anim_frame": 9}])
	if h.effect_for(7) != boom1:
		_fail("the same boom running on keeps its effect")
	h.update(0.016, [{"id": 7, "type": Fx.GFX_APOCALYPSE, "world": Vector3(10, 0, 10), "anim_frame": 1}])
	var boom2: Node = h.effect_for(7)
	if boom2 == boom1:
		_fail("a boom whose frame went back is rebuilt")
	h.update(0.016, [{"id": 7, "type": Fx.GFX_APOCALYPSE, "world": Vector3(12, 0, 10), "anim_frame": 2}])
	if h.effect_for(7) == boom2:
		_fail("a boom on another monster is a new burst")
	# the id shift: booms A (id 3), B (id 4), C (id 5); A ends, so B becomes id 3 and C id 4
	h.update(0.016, [])
	var on_a := {"type": Fx.GFX_APOCALYPSE, "world": Vector3(20, 0, 20)}
	var on_b := {"type": Fx.GFX_APOCALYPSE, "world": Vector3(22, 0, 20)}
	var on_c := {"type": Fx.GFX_APOCALYPSE, "world": Vector3(24, 0, 20)}
	h.update(0.016, [_m(on_a, 3, 5), _m(on_b, 4, 3), _m(on_c, 5, 1)])
	var fx_b: Node = h.effect_for(4)
	var fx_c: Node = h.effect_for(5)
	h.update(0.016, [_m(on_b, 3, 4), _m(on_c, 4, 2)])
	if h.effect_for(3) != fx_b or h.effect_for(4) != fx_c or h.effects.size() != 2:
		_fail("booms keep their effects when the engine's ids shift (%d drawn)" % h.effects.size())
	if not (h.drawn_ids() as PackedInt32Array).has(3) or not (h.drawn_ids() as PackedInt32Array).has(4):
		_fail("drawn_ids reports the engine ids of this frame: %s" % str(h.drawn_ids()))
	# plan item 99: two bursts of one graphic in one place share an effect, and one off the screen has none. Both are this
	# layer's affair: named by drawn_ids(), or the view draws the original's picture for them, over the effect
	h.update(0.016, [])
	h.update(0.016, [_m(on_a, 3, 5), _m(on_a, 4, 3), {"id": 5, "type": Fx.GFX_FIREBALL, "world": Vector3(90, 0, 90)}])
	var named: PackedInt32Array = h.drawn_ids()
	named.sort()
	if h.effects.size() != 1 or named != PackedInt32Array([3, 4, 5]):
		_fail("every missile the layer sees to is named: %d effects, %s" % [h.effects.size(), str(named)])
	# plan item 99: what there can be many of is one mesh the video card moves, without a node of its own for any part,
	# and gets a lamp only when it is near enough to keep it
	h.update(0.016, [])
	h.update(0.016, volley)
	var lamps := 0
	for fx: Node in h.effects.values():
		lamps += fx.get_child_count()
	if lamps != Host.MAX_FX_LIGHTS:
		_fail("60 bolts are 60 meshes and %d lamps, not %d nodes more" % [Host.MAX_FX_LIGHTS, lamps])
	var seg: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, 0, -1), Vector3(0, 0, -2)]
	if absf(angle_difference(Host.chain_heading(Vector3.ZERO, seg), 0.0)) > 0.01:
		_fail("a Lightning segment turns toward its neighbour")
	for g in Fx.SUPPORTED:
		var fx := Fx.new(g)
		root.add_child(fx)
		fx.drive(0.1, {"world": Vector3.ZERO, "heading": 0.0})
		if not fx.is_valid():
			_fail("graphic %d builds" % g)
		fx.queue_free()
	# plan item 11 (2026-12-15): every engine MissileGraphicID has a Remake effect with something to draw. The count is
	# read from the engine's own enum when the source tree is there, so a new engine graphic fails this test.
	var enum_count := Fx.GRAPHIC_COUNT
	var misdat := ProjectSettings.globalize_path("res://").path_join("../DevilutionX/Source/misdat.h")
	if FileAccess.file_exists(misdat):
		var src := FileAccess.get_file_as_string(misdat)
		var body := src.substr(src.find("enum class MissileGraphicID"))
		body = body.substr(body.find("{") + 1, body.find("None,") - body.find("{") - 1)
		enum_count = 0
		for line in body.split("\n"):
			if line.strip_edges().ends_with(","):
				enum_count += 1
	if enum_count != Fx.GRAPHIC_COUNT:
		_fail("the engine has %d missile graphics, the Remake knows %d" % [enum_count, Fx.GRAPHIC_COUNT])
	for g in enum_count:
		var fg := Fx.new(g)
		if not Fx.SUPPORTED.has(g) or not fg.is_valid() or (fg.mesh == null and fg.get_child_count() == 0):
			_fail("engine missile graphic %d has a Remake effect" % g)
		fg.free()
	# plan item 116: what is no missile of the engine (a barrel that breaks) plays once and is gone, whatever the engine lists
	h.update(0.016, [])
	h.play(Fx.GFX_BREAK_BARREL, Vector3(10, 0, 10))
	h.play(Fx.GFX_POWDER_BLAST, Vector3(10, 0, 10))
	h.play(Fx.GFX_BREAK_URN, Vector3(500, 0, 500))
	h.update(0.1, [])
	if h.effects.size() != 2 or h.lit_count() != 1 or h.drawn_ids().size() != 0:
		_fail("a barrel that blows up: its pieces and a lit fire, and nothing far away: %d, %d lit" % [h.effects.size(), h.lit_count()])
	h.update(0.45, [])
	if h.effects.size() != 1:
		_fail("a keg of powder: the fire is over in half a second, long before the pieces are")
	h.update(1.35, [])
	if h.effects.size() != 0:
		_fail("and then they are gone")
	_powder()
	# plan item 54: the fire family. A Fireball that bursts (the engine turns the same missile into BigExplosion) is
	# rebuilt as the burst; every fire graphic lights; a burst fades out (shells and light) after its time.
	h.update(0.016, [{"id": 7, "type": Fx.GFX_FIREBALL, "world": Vector3(10, 0, 10)}])
	h.update(0.016, [{"id": 7, "type": Fx.GFX_BIG_EXPLOSION, "world": Vector3(10, 0, 10)}])
	if h.effect_for(7) == null or h.effect_for(7).graphic != Fx.GFX_BIG_EXPLOSION or h.effects.size() != 1:
		_fail("a Fireball that bursts is rebuilt as BigExplosion")
	for g in [Fx.GFX_FIRE_WALL, Fx.GFX_FIRE_ARROW, Fx.GFX_BIG_EXPLOSION, Fx.GFX_INFERNO, Fx.GFX_MAGMA_BALL, Fx.GFX_FIRE_ARROW_EXPLOSION, Fx.GFX_ELEMENTAL]:
		var f := Fx.new(g)
		if not Fx.SUPPORTED.has(g) or f.light == null:
			_fail("fire graphic %d is drawn with a light" % g)
		f.free()
	for g in Fx.BURST.keys():
		var b := Fx.new(g)
		root.add_child(b)
		for i in 60:
			b.drive(1.0 / 60.0, {"world": Vector3.ZERO, "heading": 0.0})
		if Fx.PIECES.has(g):      # splinters: they lie on the floor a little and give no light
			if b.light != null or float(b.get_instance_shader_parameter(&"age")) < 0.99 or b.is_over():
				_fail("pieces %d fly, without a light" % g)
			b.queue_free()
			continue
		if b.light.light_energy > 0.01 or float(b.get_instance_shader_parameter(&"age")) < 0.99:
			_fail("burst %d has faded out after 1 s" % g)
		if not _all_end(b.mesh, 1.0):
			_fail("burst %d: every part of it is gone after 1 s" % g)
		b.queue_free()
	# plan item 54, second batch: every listed graphic builds, the balls and bursts of other colours light, a burst of
	# every BURST graphic fades within 1 s (checked above for all BURST keys), Thin Lightning turns along its chain.
	for g in [Fx.GFX_HOLY_BOLT, Fx.GFX_ACID, Fx.GFX_BLOOD_STAR, Fx.GFX_KRULL, Fx.GFX_BONE_SPIRIT, Fx.GFX_ACID_SPLAT,
			Fx.GFX_APOCALYPSE, Fx.GFX_GUARDIAN, Fx.GFX_FLASH_BOTTOM, Fx.GFX_MANA_SHIELD, Fx.GFX_RESURRECT, Fx.GFX_RED_PORTAL]:
		var f2 := Fx.new(g)
		if not f2.is_valid() or f2.light == null:
			_fail("graphic %d is drawn with a light (plan item 54)" % g)
		f2.free()
	# owner feedback 2026-12-14: the Blood Star (every colour) is a star that drips blood, not a ball; its burst
	# flings the blades apart and spatters blood.
	for g in Fx.STARS.keys():
		if Fx.BALLS.has(g) or _count(Parts.mesh_of(g), Parts.Kind.BLADE) != Parts.STAR_BLADES or _drops(Parts.mesh_of(g), Parts.Solid.DRIP) != Parts.STAR_DRIPS:
			_fail("Blood Star %d is a spinning star with blood drips" % g)
		var bg := int((Fx.STARS[g] as Array)[4])
		if Fx.BURSTS.has(bg) or _count(Parts.mesh_of(bg), Parts.Kind.BLADE) != Parts.STAR_BLADES or _drops(Parts.mesh_of(bg), Parts.Solid.THROWN) == 0:
			_fail("Blood Star burst %d is the star's blades and a blood splash" % bg)
	h.update(0.016, [{"id": 300, "type": Fx.GFX_THIN_LIGHTNING, "world": Vector3(10, 0, 10)}, {"id": 301, "type": Fx.GFX_THIN_LIGHTNING, "world": Vector3(11, 0, 10)}])
	if absf(angle_difference(float(h.effects[300].heading), atan2(-1.0, 0.0))) > 0.01:
		_fail("a Thin Lightning segment turns toward its neighbour")
	# plan items 61/62
	var hydra := Fx.new(Fx.GFX_GUARDIAN)
	root.add_child(hydra)
	hydra.drive(0.0, {"world": Vector3.ZERO})
	var y0: float = hydra._body.position.y
	hydra.drive(Fx.GUARDIAN_RISE_S, {"world": Vector3.ZERO})
	if hydra._necks.size() != 3 or y0 > -0.5 or absf(hydra._body.position.y) > 0.01:
		_fail("the Guardian is a three-headed hydra rising out of the floor (necks %d, from %.2f to %.2f)" % [hydra._necks.size(), y0, hydra._body.position.y])
	var runner := Fx.new(Fx.GFX_ELEMENTAL)
	root.add_child(runner)
	runner.drive(0.05, {"world": Vector3.ZERO, "heading": 0.0})
	var a0: float = (runner._limbs["thigh.L"] as Node3D).rotation.x
	runner.drive(0.15, {"world": Vector3.ZERO, "heading": 0.0})
	if not is_equal_approx(runner.position.y, 0.0) or is_equal_approx(a0, (runner._limbs["thigh.L"] as Node3D).rotation.x):
		_fail("the Elemental is a figure on the floor whose legs run")
	hydra.queue_free()
	runner.queue_free()
	_portals(h)
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_remake_missile_fx")
	quit(0)

## Owner, 2026-12-27: the portals "much better than the original, but like it; there is a red one too".
func _portals(h: Host) -> void:
	h.update(0.016, [])
	var colours := []
	for g: int in [Fx.GFX_TOWN_PORTAL, Fx.GFX_RED_PORTAL]:
		var m := {"id": 5, "type": g, "world": Vector3(10, 0, 10), "anim_frame": 1, "dir": 0}
		h.update(0.016, [m])
		var fx: Fx = h.effect_for(5)
		var gate: MeshInstance3D = fx.gate
		var box := gate.transform * gate.get_aabb()
		if box.size.y < 2.4 or absf(box.position.y) > 0.02:
			_fail("a portal is taller than a man and stands on the floor: %s" % box)
		if not absf(gate.basis.z.normalized().dot(Vector3(0.70710678, 0, 0.70710678))) > 0.999:
			_fail("and is seen from its front")
		var young := float(gate.get_instance_shader_parameter(&"age"))
		h.update(0.4, [m])
		if young > 0.1 or absf(float(gate.get_instance_shader_parameter(&"age")) - young - 0.4) > 0.001:
			_fail("it opens")
		m["id"] = 4               # an earlier missile of the engine's list has ended
		h.update(0.4, [m])
		if h.effect_for(4) != fx:
			_fail("and does not begin anew when its number changes")
		if fx.light == null or not fx.light.visible:
			_fail("it gives light")
		colours.append((gate.material_override as ShaderMaterial).get_shader_parameter(&"body"))
		h.update(0.016, [])
		m["dir"] = 1
		h.update(0.016, [m])
		if float((h.effect_for(4) as Fx).gate.get_instance_shader_parameter(&"age")) < 5.0:
			_fail("one the hero comes back to is open already")
		h.update(0.016, [])
	if not (colours[0].b > colours[0].r * 2.0 and colours[1].r > colours[1].b * 2.0):
		_fail("a blue one and a red one: %s" % [colours])
	# The owner's picture, 2026-12-27: square frames round the portal in Town. What is added as it is, whatever ALPHA says, must
	# not be given the fog's colour, or its whole mesh shows.
	for dir: String in ["res://shaders/", "res://shaders/remake/"]:
		for file in DirAccess.get_files_at(dir):
			var code := FileAccess.get_file_as_string(dir + file) if file.ends_with(".gdshader") else ""
			if "blend_premul_alpha" in code and not "fog_disabled" in code:
				_fail("%s would show its mesh in the fog" % file)


func _m(base: Dictionary, id: int, frame: int) -> Dictionary:
	var m := base.duplicate()
	m["id"] = id
	m["anim_frame"] = frame
	return m

# How many glowing parts of a kind a mesh has.
func _count(mesh: ArrayMesh, kind: int) -> int:
	var n := 0
	var about: PackedFloat32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	for i in about.size() / 4:
		n += int(int(about[i * 4 + 3]) == kind)
	return n / (3 if kind == Parts.Kind.BLADE else 6)

# How many drops of blood of a kind.
func _drops(mesh: ArrayMesh, kind: int) -> int:
	var n := 0
	var about: PackedFloat32Array = mesh.surface_get_arrays(mesh.get_surface_count() - 1)[Mesh.ARRAY_CUSTOM0]
	for i in about.size() / 4:
		n += int(int(about[i * 4 + 3]) == kind)
	return n / 24

# Does every glowing part of a burst end within `seconds`?
# Plan item 123 (owner, 2026-12-27: "a slowed sphere is a joke, it should be fiery like a keg of powder"): a flash that is gone
# at once, ragged puffs of fire flung out to the next cells, many sparks, and no shell that swells.
func _powder() -> void:
	var arrays := Parts.mesh_of(Fx.GFX_POWDER_BLAST).surface_get_arrays(0)
	var about: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var more: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM2]
	var many := {}
	var flash := 0.0
	var slowest := INF
	for i in range(0, about.size() / 4, 6):       # a part is six corners
		var kind := int(about[i * 4 + 3])
		many[kind] = many.get(kind, 0) + 1
		if kind == Parts.Kind.SHELL:
			flash = maxf(flash, more[i * 4])
		elif kind == Parts.Kind.PUFF:
			slowest = minf(slowest, Vector3(more[i * 4], more[i * 4 + 1], more[i * 4 + 2]).length())
	if many.get(Parts.Kind.PUFF, 0) < 14 or many.get(Parts.Kind.STREAK, 0) < 20 or slowest < 0.9:
		_fail("puffs of fire and sparks fly out of a keg (%s, the slowest puff %.1f)" % [many, slowest])
	if flash <= 0.0 or flash > 0.15:
		_fail("its flash is gone at once (%.2f s)" % flash)
	if float(Fx.BURST[Fx.GFX_POWDER_BLAST][0]) > 0.5 or float(Fx.LAMPS[Fx.GFX_POWDER_BLAST][1]) <= float(Fx.LAMPS[Fx.GFX_BIG_EXPLOSION][1]):
		_fail("shorter than a Fireball's impact, and brighter")


func _all_end(mesh: ArrayMesh, seconds: float) -> bool:
	var a := mesh.surface_get_arrays(0)
	var about: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
	var more: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM2]
	for i in about.size() / 4:
		var end := 0.0
		match int(about[i * 4 + 3]):
			Parts.Kind.SHELL:
				end = more[i * 4]
			Parts.Kind.SPARK, Parts.Kind.BLADE, Parts.Kind.STRAND, Parts.Kind.RING, Parts.Kind.PUFF, Parts.Kind.STREAK:
				end = more[i * 4 + 3]
		if end <= 0.0 or end > seconds:
			return false
	return true
