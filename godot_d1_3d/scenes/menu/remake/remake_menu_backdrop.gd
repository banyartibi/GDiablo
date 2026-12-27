extends SubViewportContainer

# Plan item 33: the live 3D backdrop of the Remake main menu and hero screens. Everything is drawn by code from
# the Remake kit (no game art, Rule #12): a churchyard patch of Tristram at dusk, the code-drawn church with its
# red windows behind, a campfire in front of it, and the seven Remake class heroes standing around the fire.
#
#   main menu (state 0): a wide shot of the church and the fire, the heroes resting around it;
#   hero select / create (1, 2): the camera moves in to the heroes; the focused class steps toward the fire and
#   stands in a warm light, the others stay in the firelight. Classes the game does not allow are hidden.
#
# Its own World3D in a SubViewport (the game's view is untouched) and no rendering while hidden (in game).

const RemakeGround = preload("res://scripts/remake/remake_ground.gd")
const RemakeTreeGenerator = preload("res://scripts/remake/procgen/tree_generator.gd")
const RemakeChurchGenerator = preload("res://scripts/remake/procgen/church_generator.gd")
const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const RemakeGearState = preload("res://scripts/remake/character/remake_gear.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const SH_WOOD := preload("res://shaders/remake/remake_wood.gdshader")
const SH_STONE := preload("res://shaders/remake/remake_stone.gdshader")
const VIGNETTE := preload("res://shaders/remake/remake_vignette.gdshader")

const SIZE := Vector2i(48, 48)
const FAR_SIZE := 200
const CHURCH_AT := Vector2i(10, 4)              # footprint corner; 15 x 17 cells, the porch faces +z
const CHURCH_FOOT := Vector2i(15, 17)
const FIRE := Vector3(23.0, 0.0, 29.0)
const TOWARD_CAMERA := Vector3(0.70710678, 0.0, 0.70710678)
const SCREEN_RIGHT := Vector3(0.70710678, 0.0, -0.70710678)

# Starting look per class: [weapon graphic (low nibble) | armour bits, right hand, left hand].
const CLASS_GEAR := [
	[3 | 0x20, "sword", "shield_medium"],   # Warrior: sword and shield, heavy armour
	[4 | 0x10, "", "bow"],                   # Rogue: bow
	[8, "staff", ""],                        # Sorcerer: staff
	[8, "staff", ""],                        # Monk: staff
	[2 | 0x10, "sword", "sword"],            # Bard: two swords
	[5 | 0x10, "axe_2h", ""],                # Barbarian: great axe
	[8, "staff", ""],                        # Warlock: staff
]

# Camera shots: focus point, texels per world pixel at 1080 rows, and how far the focus moves to screen right
# (world units) so the subject sits beside the menu panel instead of under it. `heroes`: how much set_room() counts.
const SHOT_MENU := {"focus": Vector3(20.5, 3.2, 22.5), "texel": 1.25, "shift": -4.5, "heroes": 0.0}
const SHOT_HEROES := {"focus": Vector3(21.6, 1.15, 27.6), "texel": 3.0, "shift": 2.6, "heroes": 1.0}

const HEROES_WIDE := 7.6      # world units: the ring of seven from edge to edge, with some air

var viewport: SubViewport
var room := Vector2.ZERO    # from, to: the part of the screen's width that a phone's panel leaves free for the heroes; the PC has none
var camera: Camera3D
var world: Node3D
var heroes := {}            # class id -> RemakeCharacter
var hero_home := {}         # class id -> Vector3 (place in the ring)
var hero_facing := {}       # class id -> float
var available: Array[int] = [0, 1, 2, 3, 4, 5, 6]
var focused := -1
var menu_state := 0

var _fire_light: OmniLight3D
var _fire_core: MeshInstance3D
var _fire_outer: MeshInstance3D
var _focus_light: SpotLight3D
var _focus_ring: MeshInstance3D
var _shot_from := SHOT_MENU
var _shot_to := SHOT_MENU
var _shot_t := 1.0
var _t := 0.0
var _step := {}             # class id -> 0..1 (how far it stepped forward)


func _init() -> void:
	name = "RemakeMenuBackdrop"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.handle_input_locally = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	world = Node3D.new()
	world.name = "World"
	viewport.add_child(world)
	camera = Camera3D.new()
	camera.name = "Camera"
	world.add_child(camera)
	_build_environment()
	_build_ground()
	_build_church()
	_build_fire()
	_build_heroes()
	_build_focus_marks()
	var post := ColorRect.new()
	post.name = "Vignette"
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	var pm := ShaderMaterial.new()
	pm.shader = VIGNETTE
	post.material = pm
	add_child(post)


func _ready() -> void:
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()
	_apply_camera()


func _on_visibility_changed() -> void:
	# In game the menu is hidden: stop drawing the backdrop (no cost to the frame budget).
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	set_process(is_visible_in_tree())


# --- public API (main_menu.gd) ---

## 0 = main menu, 1 = hero select, 2 = hero create.
func set_menu_state(state: int) -> void:
	menu_state = state
	_go_to(SHOT_MENU if state == 0 else SHOT_HEROES)
	if state == 0:
		set_hero_class(-1)


## The class in focus (-1 = none): it steps toward the fire into the warm light.
func set_hero_class(class_id: int) -> void:
	focused = class_id if heroes.has(class_id) and available.has(class_id) else -1
	_focus_light.visible = focused >= 0
	_focus_ring.visible = focused >= 0


## Only these classes stand at the fire (the Hellfire classes are hidden when the game does not allow them).
func set_available_classes(ids: Array) -> void:
	available.clear()
	for c in ids:
		available.append(int(c))
	for c in heroes:
		(heroes[c] as Node3D).visible = available.has(c)
	if focused >= 0 and not available.has(focused):
		set_hero_class(-1)


## The hero ring position of a class (tests and the capture use it).
func hero_position(class_id: int) -> Vector3:
	return (heroes[class_id] as Node3D).position if heroes.has(class_id) else Vector3.ZERO


## Jump straight to the current state's shot (no move), e.g. for a capture.
func snap_camera() -> void:
	_shot_t = 1.0
	_shot_from = _shot_to
	_apply_camera()


## A phone's panel leaves this part of the width free (0 to 1): the heroes come into its middle, all of them.
func set_room(from: float, to: float) -> void:
	room = Vector2(from, to)
	_apply_camera()


# --- per frame ---

func _process(delta: float) -> void:
	_t += delta
	if _shot_t < 1.0:
		_shot_t = minf(1.0, _shot_t + delta / 0.9)
	_apply_camera()
	_flicker()
	_drive_heroes(delta)


func _go_to(shot: Dictionary) -> void:
	if shot == _shot_to:
		return
	_shot_from = _current_shot()
	_shot_to = shot
	_shot_t = 0.0 if is_inside_tree() else 1.0


func _current_shot() -> Dictionary:
	var e := _ease(_shot_t)
	return {
		"focus": (_shot_from["focus"] as Vector3).lerp(_shot_to["focus"], e),
		"texel": lerpf(_shot_from["texel"], _shot_to["texel"], e),
		"shift": lerpf(_shot_from["shift"], _shot_to["shift"], e),
		"heroes": lerpf(_shot_from["heroes"], _shot_to["heroes"], e),
	}


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


func _apply_camera() -> void:
	var vp: Vector2i = viewport.size
	if vp.x <= 0 or vp.y <= 0:
		return
	var s := _current_shot()
	var texel: float = float(s["texel"]) * float(vp.y) / 1080.0
	var shift: float = s["shift"]
	if room != Vector2.ZERO:
		var near: float = s["heroes"]
		var fits: float = minf(texel, (room.y - room.x) * vp.x / (HEROES_WIDE * RemakeProjection.PX_PER_UNIT))
		texel = lerpf(texel, fits, near)
		var middle: float = ((room.x + room.y) * 0.5 - 0.5) * vp.x / (fits * RemakeProjection.PX_PER_UNIT)
		shift = lerpf(shift, (FIRE - SHOT_HEROES["focus"] as Vector3).dot(SCREEN_RIGHT) - middle, near)
	var focus: Vector3 = (s["focus"] as Vector3) + SCREEN_RIGHT * shift
	RemakeProjection.configure_camera(camera, vp, texel, focus)


func _flicker() -> void:
	var f := 0.82 + 0.10 * sin(_t * 11.0) + 0.06 * sin(_t * 17.3 + 1.2) + 0.04 * sin(_t * 31.0)
	_fire_light.light_energy = 4.2 * f
	_fire_core.scale = Vector3(1.0, 0.9 + 0.18 * f, 1.0)
	_fire_outer.scale = Vector3(1.0 + 0.05 * sin(_t * 7.0), 0.85 + 0.25 * f, 1.0 + 0.05 * cos(_t * 6.0))


func _drive_heroes(delta: float) -> void:
	for c in heroes:
		var ch: RemakeCharacter = heroes[c]
		if not ch.visible:
			continue
		var target := 1.0 if c == focused else 0.0
		var s: float = _step.get(c, 0.0)
		s = move_toward(s, target, delta * 2.2)
		_step[c] = s
		var home: Vector3 = hero_home[c]
		var toward_fire := (FIRE - home)
		toward_fire.y = 0.0
		var pos := home + toward_fire.normalized() * 0.55 * _ease(s)
		var state := {"action": "STAND", "town": false, "world": pos, "dir": 0, "gfx_num": CLASS_GEAR[c][0]}
		var out: Dictionary = ch.animator.update(delta, state, ch.library)
		ch.apply_pose(out["pose"])
		ch.transform = Transform3D(Basis(Vector3.UP, hero_facing[c]), pos)
		if c == focused:
			_focus_ring.position = pos + Vector3(0, 0.02, 0)
			_focus_light.position = pos + TOWARD_CAMERA * 1.6 + Vector3(0, 4.5, 0)
			_focus_light.look_at(pos + Vector3(0, 0.9, 0), Vector3.UP)


# --- building ---

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.05, 0.06, 0.11)
	sky_mat.sky_horizon_color = Color(0.48, 0.16, 0.10)
	sky_mat.ground_horizon_color = Color(0.20, 0.10, 0.09)
	sky_mat.ground_bottom_color = Color(0.05, 0.05, 0.07)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.33, 0.50)       # cold blue twilight in the shadows
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.06
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.80
	env.adjustment_contrast = 1.12
	env.adjustment_brightness = 0.96
	env.fog_enabled = true
	env.fog_density = 0.0025
	env.fog_sky_affect = 0.0
	env.fog_height = 0.35
	env.fog_height_density = 0.6
	env.fog_light_color = Color(0.20, 0.19, 0.28)
	env.fog_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.light_angular_distance = 4.0
	sun.directional_shadow_max_distance = 60.0
	sun.light_color = Color(0.95, 0.38, 0.20)               # the light dying from the left, long shadows
	sun.light_energy = 1.3
	var toward_sun := Vector3(-1.0, 0.30, 0.35).normalized()
	sun.transform = Transform3D(Basis.looking_at(-toward_sun, Vector3.UP), FIRE + toward_sun * 20.0)
	world.add_child(sun)


static func ground_classes() -> PackedByteArray:
	var c := PackedByteArray()
	c.resize(SIZE.x * SIZE.y)
	c.fill(RemakeGround.Ground.GRASS)
	var door_x := CHURCH_AT.x + 9
	var porch_z := CHURCH_AT.y + CHURCH_FOOT.y
	for y in SIZE.y:
		for x in SIZE.x:
			var i := y * SIZE.x + x
			var d := Vector2(x + 0.5 - FIRE.x, y + 0.5 - FIRE.z)
			if y >= porch_z and y <= porch_z + 2 and absi(x - door_x) <= 3:
				c[i] = RemakeGround.Ground.COBBLE             # the church steps' paving
			elif y > porch_z and absi(x - door_x - (y - porch_z) / 3) <= 1:
				c[i] = RemakeGround.Ground.DIRT               # the path from the church down past the fire
			if d.length() < 3.6:
				c[i] = RemakeGround.Ground.DIRT               # the trampled clearing around the fire
	return c


func _build_ground() -> void:
	world.add_child(RemakeGround.make_ground(ground_classes(), SIZE))
	# plain grass far around the patch, so no edge of the world shows at the widest shot
	var far_classes := PackedByteArray()
	far_classes.resize(FAR_SIZE * FAR_SIZE)
	far_classes.fill(RemakeGround.Ground.GRASS)
	var far := RemakeGround.make_ground(far_classes, Vector2i(FAR_SIZE, FAR_SIZE))
	far.name = "FarGround"
	far.position = Vector3(-FAR_SIZE * 0.5 + SIZE.x * 0.5, -0.01, -FAR_SIZE * 0.5 + SIZE.y * 0.5)
	world.add_child(far)
	var trees := [Vector2i(5, 24), Vector2i(7, 31), Vector2i(31, 17), Vector2i(33, 26), Vector2i(14, 36),
		Vector2i(29, 36), Vector2i(4, 14), Vector2i(36, 34)]
	for i in trees.size():
		var t: Node3D = RemakeTreeGenerator.build(31 + i * 7)
		t.position = Vector3(trees[i].x, 0, trees[i].y)
		world.add_child(t)


func _build_church() -> void:
	var church: Node3D = RemakeChurchGenerator.build(CHURCH_FOOT, 11)
	church.position = Vector3(CHURCH_AT.x, 0, CHURCH_AT.y)
	world.add_child(church)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in 11:   # the churchyard east of the church
		var hs: Node3D = RemakeChurchGenerator.build_headstone(1000 + i)
		hs.position = Vector3(CHURCH_AT.x + CHURCH_FOOT.x + 1.5 + (i % 4) * 1.4 + rng.randf_range(-0.2, 0.2), 0,
			CHURCH_AT.y + 4.0 + (i / 4) * 2.2 + rng.randf_range(-0.3, 0.3))
		world.add_child(hs)


static func _mat(shader: Shader, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


static func _flame_material(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = 0.85
	return m


func _build_fire() -> void:
	var root := Node3D.new()
	root.name = "Campfire"
	root.position = FIRE
	world.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var stones := SurfaceTool.new()
	stones.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 11:
		var a := TAU * float(i) / 11.0 + rng.randf_range(-0.1, 0.1)
		var r := 0.62 + rng.randf_range(-0.04, 0.05)
		RemakeMeshKit.add_blob(stones, Vector3(cos(a) * r, 0.07, sin(a) * r),
			Vector3(0.14, 0.10, 0.12) * rng.randf_range(0.85, 1.2), rng, 1, 0.25)
	_part(root, "Stones", stones, _mat(SH_STONE, {"base_color": Color(0.33, 0.32, 0.34), "course_height": 0.5, "block_width": 0.6}))
	for i in 4:   # four logs laid as spokes, their inner ends raised on the middle
		var logs := SurfaceTool.new()
		logs.begin(Mesh.PRIMITIVE_TRIANGLES)
		RemakeMeshKit.add_bevel_box(logs, Vector3(0, 0.0, 0.24), Vector3(0.12, 0.11, 0.62), 0.03)
		var mi := _part(root, "Log%d" % i, logs, _mat(SH_WOOD, {"base_color": Color(0.20, 0.13, 0.08)}))
		mi.rotation = Vector3(0.28, TAU * float(i) / 4.0 + 0.4, 0.0)
		mi.position = Vector3(0, 0.14, 0)
	var embers := SurfaceTool.new()
	embers.begin(Mesh.PRIMITIVE_TRIANGLES)
	RemakeMeshKit.add_blob(embers, Vector3(0, 0.04, 0), Vector3(0.36, 0.05, 0.36), rng, 1, 0.3)
	_part(root, "EmberBed", embers, _flame_material(Color(1.0, 0.32, 0.06), 3.0))
	var outer := SurfaceTool.new()
	outer.begin(Mesh.PRIMITIVE_TRIANGLES)
	RemakeMeshKit.add_blob(outer, Vector3(0, 0.30, 0), Vector3(0.30, 0.34, 0.30), rng, 2, 0.35)
	RemakeMeshKit.add_blob(outer, Vector3(0.05, 0.62, -0.03), Vector3(0.14, 0.30, 0.14), rng, 1, 0.4)
	_fire_outer = _part(root, "FlameOuter", outer, _flame_material(Color(1.0, 0.36, 0.08), 4.0))
	var core := SurfaceTool.new()
	core.begin(Mesh.PRIMITIVE_TRIANGLES)
	RemakeMeshKit.add_blob(core, Vector3(0, 0.22, 0), Vector3(0.17, 0.24, 0.17), rng, 1, 0.25)
	_fire_core = _part(root, "FlameCore", core, _flame_material(Color(1.0, 0.78, 0.35), 6.0))
	for mi in [_fire_outer, _fire_core]:
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fire_light = OmniLight3D.new()
	_fire_light.name = "FireLight"
	_fire_light.light_color = Color(1.0, 0.55, 0.24)
	_fire_light.light_energy = 3.2
	_fire_light.omni_range = 11.0
	_fire_light.omni_attenuation = 1.3
	_fire_light.shadow_enabled = true
	_fire_light.position = Vector3(0, 0.9, 0)
	root.add_child(_fire_light)
	var sparks := CPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = 28
	sparks.lifetime = 1.8
	sparks.position = Vector3(0, 0.4, 0)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.22
	sparks.direction = Vector3.UP
	sparks.spread = 18.0
	sparks.gravity = Vector3(0.15, 0.6, 0.0)
	sparks.initial_velocity_min = 0.6
	sparks.initial_velocity_max = 1.4
	sparks.scale_amount_min = 0.6
	sparks.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	var sm := _flame_material(Color(1.0, 0.62, 0.2), 8.0)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = sm
	sparks.mesh = q
	root.add_child(sparks)


static func _part(parent: Node3D, part_name: String, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Where class `c` stands: a ring on the far side of the fire, facing the camera and a little toward the fire.
static func ring_place(c: int) -> Vector3:
	var off := float(c) - 3.0
	var far := -TOWARD_CAMERA
	return FIRE + far * (2.35 - 0.12 * off * off) + SCREEN_RIGHT * off * 1.05


static func ring_facing(c: int) -> float:
	var p := ring_place(c)
	var to_fire := FIRE - p
	to_fire.y = 0.0
	var d := (TOWARD_CAMERA * 0.75 + to_fire.normalized() * 0.25).normalized()
	return atan2(-d.x, -d.z)


func _build_heroes() -> void:
	for c in CLASS_GEAR.size():
		var ch := RemakeCharacter.new(c)
		ch.name = "Hero%d" % c
		var g := RemakeGearState.new()
		var gear: Array = CLASS_GEAR[c]
		g.read_bridge({"gfx_num": gear[0]})
		g.right = gear[1]
		g.left = gear[2]
		ch.set_gear(g)
		hero_home[c] = ring_place(c)
		hero_facing[c] = ring_facing(c)
		ch.transform = Transform3D(Basis(Vector3.UP, hero_facing[c]), hero_home[c])
		world.add_child(ch)
		heroes[c] = ch
		_step[c] = 0.0


func _build_focus_marks() -> void:
	_focus_light = SpotLight3D.new()
	_focus_light.name = "FocusLight"
	_focus_light.light_color = Color(1.0, 0.80, 0.52)
	_focus_light.light_energy = 9.0
	_focus_light.spot_range = 9.0
	_focus_light.spot_angle = 18.0
	_focus_light.shadow_enabled = true
	_focus_light.visible = false
	world.add_child(_focus_light)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.47
	ring.rings = 48
	ring.ring_segments = 6
	_focus_ring = MeshInstance3D.new()
	_focus_ring.name = "FocusRing"
	_focus_ring.mesh = ring
	_focus_ring.scale = Vector3(1.0, 0.08, 1.0)
	var m := _flame_material(Color(0.91, 0.76, 0.48), 2.5)
	m.albedo_color.a = 0.75
	_focus_ring.material_override = m
	_focus_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_focus_ring.visible = false
	world.add_child(_focus_ring)
