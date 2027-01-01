extends Node3D

# Plan item 100: the staged picture behind a loading screen, one for every map, each with the map's chief monster (owner
# 2026-12-24: "újra kéne generálni őket minden pályáról egy egy fő szörnyeteggel a képen"). Not the play view's angle: a low
# camera close in front of the monster, light from behind it, fog, the map's own stone round it. All of it is drawn by code
# from the Definitive kit and the sculpted figures (no game art, Rule #12). Rendered once by capture_loading_screens.gd; the
# game only shows the picture.

const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Props = preload("res://scripts/remake/dungeon/cathedral_props.gd")
const SetPieces = preload("res://scripts/remake/dungeon/cathedral_set_pieces.gd")
const Figure = preload("res://scripts/remake/monster/monster_figure.gd")

const AT := Vector2i(50, 50)      # the stage's middle cell; the monster stands in the middle of it, the camera on its +z side

# theme      the kit's; monster: engine type; action, frame; turn: degrees off the camera
# eye, look  the camera's place and aim from the monster's feet; lens: degrees
# key, rim   [colour, energy, place]: key from the front; rim from behind, on the monster, the floor and what stands on it, not
#            on the walls; back: a low light on the wall behind; fog: [colour, density]; ember: colour or null
# set        what stands round it, a function of this script
const SHOT := {
	&"cathedral": {"theme": &"cathedral", "monster": 51, "action": "ATTACK", "frame": 4, "turn": 16.0,
		"eye": Vector3(-0.55, 0.75, 2.5), "look": Vector3(0.22, 1.12, 0.0), "lens": 36.0,
		"key": [Color(1.0, 0.80, 0.62), 5.0, Vector3(-1.7, 2.3, 1.9)], "rim": [Color(1.0, 0.22, 0.10), 9.0, Vector3(1.4, 2.0, -1.6)],
		"back": [Color(1.0, 0.45, 0.25), 1.6, Vector3(0.9, 1.7, -1.9)], "fog": [Color(0.45, 0.16, 0.12), 0.03], "ember": null, "set": "_butchers_room"},
	&"skeleton_king": {"theme": &"cathedral", "monster": 50, "action": "STAND", "frame": 2, "turn": -20.0,
		"eye": Vector3(0.6, 0.95, 2.7), "look": Vector3(-0.25, 1.40, 0.0), "lens": 36.0,
		"key": [Color(1.0, 0.82, 0.60), 4.5, Vector3(1.9, 2.4, 1.9)], "rim": [Color(0.35, 0.60, 1.0), 10.0, Vector3(-1.3, 2.3, -1.6)],
		"back": [Color(0.35, 0.50, 1.0), 1.4, Vector3(-0.9, 1.8, -2.6)], "fog": [Color(0.18, 0.26, 0.42), 0.035], "ember": null, "set": "_tomb"},
	&"catacombs": {"theme": &"catacombs", "monster": 34, "action": "ATTACK", "frame": 8, "turn": -14.0,
		"eye": Vector3(-0.4, 0.95, 2.6), "look": Vector3(0.24, 1.26, 0.0), "lens": 36.0,
		"key": [Color(1.0, 0.82, 0.60), 4.5, Vector3(-1.8, 2.2, 1.8)], "rim": [Color(1.0, 0.52, 0.18), 9.0, Vector3(1.4, 2.2, -1.6)],
		"back": [Color(1.0, 0.50, 0.20), 0.5, Vector3(0.9, 1.4, -1.9)], "fog": [Color(0.36, 0.25, 0.14), 0.035], "ember": null, "set": "_vault"},
	&"caves": {"theme": &"caves", "monster": 85, "action": "ATTACK", "frame": 4, "turn": -16.0,
		"eye": Vector3(0.6, 1.00, 2.9), "look": Vector3(-0.32, 1.52, 0.0), "lens": 38.0,
		"key": [Color(1.0, 0.80, 0.60), 8.0, Vector3(1.4, 2.2, 2.4)], "rim": [Color(1.0, 0.40, 0.08), 11.0, Vector3(-1.2, 1.2, -1.6)],
		"back": [Color(1.0, 0.35, 0.06), 2.0, Vector3(-0.5, 0.7, -4.6)], "fog": [Color(0.50, 0.20, 0.07), 0.035], "ember": Color(1.0, 0.45, 0.10), "set": "_lava_shore"},
	&"hell": {"theme": &"hell", "monster": 110, "action": "STAND", "frame": 3, "turn": 14.0,
		"eye": Vector3(-0.6, 0.95, 3.4), "look": Vector3(0.25, 1.78, 0.0), "lens": 38.0,
		"key": [Color(1.0, 0.78, 0.56), 5.5, Vector3(-2.0, 2.6, 2.2)], "rim": [Color(1.0, 0.16, 0.05), 12.0, Vector3(1.3, 2.4, -1.7)],
		"back": [Color(1.0, 0.14, 0.05), 2.4, Vector3(0.7, 1.0, -2.6)], "fog": [Color(0.50, 0.08, 0.04), 0.04], "ember": Color(1.0, 0.30, 0.06), "set": "_hell_gate"},
	&"hive": {"theme": &"hive", "monster": 124, "action": "STAND", "frame": 3, "turn": -20.0,
		"eye": Vector3(0.6, 0.85, 3.0), "look": Vector3(-0.25, 1.35, 0.0), "lens": 38.0,
		"key": [Color(1.0, 0.90, 0.66), 5.0, Vector3(1.9, 2.4, 2.0)], "rim": [Color(0.40, 1.0, 0.20), 10.0, Vector3(-1.4, 1.8, -1.6)],
		"back": [Color(0.40, 1.0, 0.20), 1.6, Vector3(-0.6, 0.8, -4.0)], "fog": [Color(0.16, 0.36, 0.08), 0.035], "ember": Color(0.55, 1.0, 0.25), "set": "_acid_shore"},
	&"crypt": {"theme": &"crypt", "monster": 137, "action": "STAND", "frame": 1, "turn": 16.0,
		"eye": Vector3(-0.6, 1.25, 3.5), "look": Vector3(0.25, 1.86, 0.0), "lens": 38.0,
		"key": [Color(0.86, 0.80, 1.0), 5.0, Vector3(-2.0, 2.6, 2.2)], "rim": [Color(1.0, 0.52, 0.14), 12.0, Vector3(1.3, 2.4, -1.7)],
		"back": [Color(1.0, 0.50, 0.16), 1.8, Vector3(0.7, 1.2, -2.6)], "fog": [Color(0.28, 0.18, 0.32), 0.035], "ember": Color(1.0, 0.55, 0.18), "set": "_crypt"},
}
const RIM_LAYER := 1 << 1

var eye := Vector3.ZERO
var look := Vector3.ZERO
var lens := 36.0
var env: Environment
var _rng := RandomNumberGenerator.new()


func _init(which: StringName) -> void:
	name = "LoadingPortrait"
	_rng.seed = hash(which)
	var s: Dictionary = SHOT[which]
	var feet := Vector3(AT.x + 0.5, 0.0, AT.y + 0.5)
	eye = feet + s["eye"]
	look = feet + s["look"]
	lens = s["lens"]
	call(s["set"])
	var f := Figure.new(int(s["monster"]), "")
	add_child(f)
	f.drive(0.0, {"world": feet, "dir": 0, "action": s["action"], "anim_frame": int(s["frame"]), "is_visible": true, "mode": -1})
	f.body.set_facing(PI + deg_to_rad(float(s["turn"])))
	_rimmed(f)
	_light(feet, s["key"], 0.10, 5.5, 0xFFFFF, 0.5)
	_light(feet, s["rim"], 0.05, 5.0, RIM_LAYER, 0.5)
	_light(feet, s["back"], 0.30, 5.0, 1, 1.0)
	_surround(s["fog"])
	if s["ember"] != null:
		_embers(feet, s["ember"])


static func _rimmed(n: Node) -> void:
	if n is VisualInstance3D and not n is Light3D:
		(n as VisualInstance3D).layers |= RIM_LAYER
	for c in n.get_children():
		_rimmed(c)


func _light(feet: Vector3, l: Array, blur: float, reach: float, on: int, in_fog: float) -> void:
	var o := OmniLight3D.new()
	o.light_color = l[0]
	o.light_energy = l[1]
	o.position = feet + l[2]
	o.omni_range = reach
	o.omni_attenuation = 1.3
	o.light_size = blur
	o.shadow_enabled = true
	o.shadow_blur = 1.5
	o.light_volumetric_fog_energy = in_fog
	o.light_cull_mask = on
	add_child(o)


func _surround(fog: Array) -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = (fog[0] as Color).lerp(Color(0.5, 0.55, 0.7), 0.5)
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 3.0
	env.ssil_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = fog[1]
	env.volumetric_fog_albedo = fog[0]
	env.volumetric_fog_length = 16.0
	env.volumetric_fog_ambient_inject = 0.3
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# Sparks adrift between the camera and the back wall.
func _embers(feet: Vector3, c: Color) -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(c.r * 2.6, c.g * 2.6, c.b * 2.6)
	ball.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = 130
	for i in mm.instance_count:
		var at := feet + Vector3(_rng.randf_range(-3.6, 3.6), _rng.randf_range(0.05, 3.0), _rng.randf_range(-3.0, 1.2))
		var r := _rng.randf_range(0.004, 0.014)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(r, r * _rng.randf_range(1.0, 2.6), r)), at))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)


# ---- the stages. x, z: cells from the monster's; the camera looks along -z ---------------------------------------------

func _put(n: Node3D, x: float, z: float, yaw := 0.0) -> Node3D:
	n.position = Vector3(AT.x + x, 0.0, AT.y + z)
	n.rotation.y = yaw
	add_child(n)
	return n


func _prop(kind: StringName, x: float, z: float, yaw := 0.0) -> Node3D:
	var p := Props.build(kind, _rng.randi() % 1000)
	_rimmed(p)
	return _put(p, x + 0.5, z + 0.5, yaw)


func _floor(from := -8, to := 6) -> void:
	for z in range(from, to):
		for x in range(-8, 9):
			_rimmed(_put(Kit.build_floor(_rng.randi(), 0.2), x, z))


# A wall across the back at z, and one down each side.
func _walls(back: int, side: int, tall := true, gap := false) -> void:
	for x in range(-side, side + 1):
		if gap and absi(x) <= 1:
			continue
		_put(Kit.build_wall(Kit.Edge.NE, _rng.randi(), tall, &"", Vector2i(AT.x + x, AT.y + back)), x, back)
	for z in range(back, 5):
		_put(Kit.build_wall(Kit.Edge.NW, _rng.randi(), tall, &"", Vector2i(AT.x - side, AT.y + z)), -side, z)
		var r := _put(Kit.build_wall(Kit.Edge.NW, _rng.randi(), tall, &"", Vector2i(AT.x + side, AT.y + z)), side + 1, z + 1, PI)
		r.position.z = AT.y + z + 1


func _candles(at: Array) -> void:
	for c: Vector2 in at:
		_prop(&"candle_stand", c.x, c.y)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.62, 0.28)
		l.light_energy = 1.4
		l.omni_range = 3.0
		l.position = Vector3(AT.x + c.x + 0.5, 1.45, AT.y + c.y + 0.5)
		add_child(l)


func _pool(kind: StringName, from: Vector2i, size: Vector2i, c: Color, energy: float) -> void:
	for z in size.y:
		for x in size.x:
			_put(Kit.build_liquid(kind, 0, 0, AT + from + Vector2i(x, z)), from.x + x, from.y + z)
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.omni_range = 5.0
	l.position = Vector3(AT.x + from.x + size.x * 0.5, 0.5, AT.y + from.y + size.y * 0.5)
	add_child(l)


func _butchers_room() -> void:
	var pieces := PackedInt32Array()
	pieces.resize(112 * 112)
	pieces.fill(383)
	Kit.Blood.lay(pieces)
	Kit.gory = true
	_floor()
	_walls(-3, 4)
	Kit.gory = false
	for b: Array in [[&"impaled_1", -2.6, -1.6, 0.4], [&"torn_2", 2.5, -1.9, -0.5], [&"chained_body", 1.2, -2.4, 0.0], [&"skull_pile", -1.9, 0.6, 0.0]]:
		_prop(b[0], b[1], b[2], b[3])


func _tomb() -> void:
	_floor()
	_walls(-4, 4)
	_candles([Vector2(-1.8, -1.2), Vector2(1.7, -1.6), Vector2(2.4, 0.6)])
	for b: Array in [[&"sarcophagus", 1.6, -2.8, 0.0], [&"skull_pile", -2.0, 0.5, 0.0], [&"bones", 1.3, 0.9, 0.6], [&"skull_pile", 2.4, -0.8, 0.0]]:
		_prop(b[0], b[1], b[2], b[3])


func _vault() -> void:
	_floor()
	_walls(-3, 4, false)
	_put(Kit.build_column(5), -2.6, -1.6)
	_put(Kit.build_column(9), 1.9, -1.8)
	_candles([Vector2(-1.4, -1.9), Vector2(2.3, 0.0)])
	for b: Array in [[&"skull_pile", -2.1, 0.3, 0.0], [&"bones", 1.1, 0.9, 0.4], [&"skull_pile", 1.1, -1.8, 0.0]]:
		_prop(b[0], b[1], b[2], b[3])


func _lava_shore() -> void:
	_floor(-2, 6)
	_pool(&"lava", Vector2i(-8, -7), Vector2i(17, 5), Color(1.0, 0.36, 0.06), 9.0)
	_walls(-7, 6)
	_prop(&"skull_pile", 1.7, 0.4)
	_prop(&"bones", -2.0, 0.7)


func _hell_gate() -> void:
	_floor()
	_walls(-4, 4)
	SetPieces._pentagram(self, Vector3(AT.x + 0.5, 0.01, AT.y + 0.5), 1.7)
	for b: Array in [[&"impaled_skeleton", -2.7, -1.9, 0.3], [&"impaled_skeleton", 2.8, -2.1, -0.4], [&"skull_pile", 2.1, 0.6, 0.0], [&"skull_pile", -2.2, 0.2, 0.0]]:
		_prop(b[0], b[1], b[2], b[3])
	_candles([Vector2(-1.7, 1.0), Vector2(1.7, -1.2)])


func _acid_shore() -> void:
	_floor(-2, 6)
	_pool(&"acid", Vector2i(-8, -6), Vector2i(17, 4), Color(0.35, 1.0, 0.20), 6.0)
	_walls(-6, 5)
	_prop(&"pod", -2.3, -0.6)
	_prop(&"pod", 2.4, -1.0)
	_prop(&"bones", 1.6, 0.9)


func _crypt() -> void:
	var pieces := PackedInt32Array()
	pieces.resize(112 * 112)
	for c: Vector2i in [Vector2i(-1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(3, -1), Vector2i(-3, 0), Vector2i(-4, 2)]:
		pieces[(AT.y + c.y) * 112 + AT.x + c.x] = 285          # a lava flower
	Kit.Blood.lay(pieces, Kit.THEME_CRYPT)
	_floor()
	_walls(-4, 4)
	_put(Kit.build_column(5), -2.8, -2.0)
	_put(Kit.build_column(9), 2.1, -2.0)
	_candles([Vector2(-1.7, -0.9), Vector2(1.9, 0.2)])
	_prop(&"skull_pile", -2.2, 0.6)
	_prop(&"bones", 1.2, 1.0)
