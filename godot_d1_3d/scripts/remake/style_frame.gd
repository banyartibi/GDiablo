class_name RemakeStyleFrame
extends Node3D

# Throwaway style frame for the owner's look review (Remake M0; milestone 1 replaces it): a 12 x 12 cell
# patch of Tristram drawn live in 3D: grass, a two-cell dirt path running down the screen, a cobbled square
# in front of a house, a strip of river, a tree beside the path, and the Warrior idling on the path.

const RemakeGround = preload("res://scripts/remake/remake_ground.gd")
const RemakeHouseGenerator = preload("res://scripts/remake/procgen/house_generator.gd")
const RemakeTreeGenerator = preload("res://scripts/remake/procgen/tree_generator.gd")
const RemakeAnimator = preload("res://scripts/remake/character/remake_animator.gd")
const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const VIGNETTE := preload("res://shaders/remake/remake_vignette.gdshader")

# The scene is a 12 x 12 cell layout placed in the middle of a 28 x 28 grass field (OFFSET), so the
# ground fills the whole 1600 x 900 frame at 2 texels per world pixel instead of floating in the sky.
const SIZE := Vector2i(28, 28)
const OFFSET := 8
const CENTER := Vector3(14, 0, 14)

var sun: DirectionalLight3D
var window_light: OmniLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var hero: RemakeCharacter
var _t := 0.0

static func patch_classes() -> PackedByteArray:
	var c := PackedByteArray()
	c.resize(SIZE.x * SIZE.y)
	c.fill(RemakeGround.Ground.GRASS)
	for y in SIZE.y:
		for x in SIZE.x:
			var i := y * SIZE.x + x
			var lx := x - OFFSET
			var ly := y - OFFSET
			if lx - ly == 0 or lx - ly == 1:
				c[i] = RemakeGround.Ground.DIRT        # path: a vertical band on screen
			if lx >= 6 and lx <= 9 and ly >= 3 and ly <= 6:
				c[i] = RemakeGround.Ground.COBBLE      # square in front of the house
			if lx >= 11 and lx <= 12:
				c[i] = RemakeGround.Ground.WATER       # a river two cells wide on the right
	return c

func _init() -> void:
	name = "RemakeStyleFrame"
	add_child(RemakeGround.make_ground(patch_classes(), SIZE))

	var house: Node3D = RemakeHouseGenerator.build(Vector2i(4, 3), 7)
	house.position = Vector3(6 + OFFSET, 0, OFFSET)   # cells x 6..9, y 0..2: the far side of the square
	add_child(house)

	var tree: Node3D = RemakeTreeGenerator.build(3)
	tree.position = Vector3(3 + OFFSET, 0, 6 + OFFSET)
	add_child(tree)

	hero = RemakeCharacter.new(0)
	hero.position = Vector3(5.5 + OFFSET, 0, 5.5 + OFFSET)
	hero.set_facing(-2.75)   # toward the camera's lower left
	add_child(hero)

	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR   # a dark sky gives no usable fill; set per time of day
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.05
	# dark fantasy grade: drained colour, firmer contrast, a slightly crushed low end
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.78
	env.adjustment_contrast = 1.12
	env.adjustment_brightness = 0.96
	# haze over everything and a mist that pools on the ground
	env.fog_enabled = true
	env.fog_density = 0.0025   # tuned for RemakeProjection.CAMERA_DISTANCE = 100 (the haze integrates over the camera distance)
	env.fog_sky_affect = 0.0
	env.fog_height = 0.35
	env.fog_height_density = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.light_angular_distance = 4.0
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)

	# warm light spilling from the house's windows and door onto the square (on at dusk)
	window_light = OmniLight3D.new()
	window_light.name = "WindowLight"
	window_light.light_color = Color(1.0, 0.62, 0.30)
	window_light.omni_range = 4.5
	window_light.omni_attenuation = 1.4
	window_light.shadow_enabled = true
	window_light.position = Vector3(8 + OFFSET, 1.5, 3.4 + OFFSET)   # just in front of the house's door wall
	add_child(window_light)

	# vignette and a touch of film grain, drawn over the frame
	var layer := CanvasLayer.new()
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post := ShaderMaterial.new()
	post.shader = VIGNETTE
	rect.material = post
	layer.add_child(rect)
	add_child(layer)
	set_time_of_day("noon")

func _process(delta: float) -> void:
	_t += delta
	hero.apply_pose(RemakeAnimator.sample(hero.library("STAND", "sword_shield", true), fmod(_t / 3.4, 1.0)))

func _aim_sun(toward_sun: Vector3) -> void:
	sun.transform = Transform3D(Basis.looking_at(-toward_sun.normalized(), Vector3.UP), CENTER + toward_sun.normalized() * 20.0)

func _set_window_glow(energy: float) -> void:
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == "WindowGlow" and n is MeshInstance3D:
			((n as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = energy
		for c in n.get_children():
			stack.append(c)

func set_time_of_day(tod: String) -> void:
	match tod:
		"noon":
			# overcast: a weak, cold sun through cloud, very soft shadows, grey-green mist
			_aim_sun(Vector3(-0.55, 1.6, 0.35))   # high, from the upper left: +Z walls lit, +X walls in shade
			sun.light_color = Color(0.90, 0.92, 0.95)
			sun.light_energy = 0.8
			sky_mat.sky_top_color = Color(0.20, 0.23, 0.27)
			sky_mat.sky_horizon_color = Color(0.36, 0.37, 0.37)
			sky_mat.ground_horizon_color = Color(0.25, 0.25, 0.23)
			sky_mat.ground_bottom_color = Color(0.12, 0.12, 0.11)
			env.ambient_light_color = Color(0.62, 0.66, 0.68)
			env.ambient_light_energy = 0.6
			env.fog_light_color = Color(0.40, 0.43, 0.42)
			env.fog_light_energy = 0.9
			window_light.light_energy = 0.0
			_set_window_glow(0.6)
		"dusk":
			# blood-red sky, the light dying from the left, deep blue shadows; the windows are the only warmth
			_aim_sun(Vector3(-1.0, 0.24, 0.3))    # low from the left: long shadows to the right
			sun.light_color = Color(0.95, 0.38, 0.20)
			sun.light_energy = 1.7
			sky_mat.sky_top_color = Color(0.05, 0.06, 0.11)
			sky_mat.sky_horizon_color = Color(0.48, 0.16, 0.10)
			sky_mat.ground_horizon_color = Color(0.20, 0.10, 0.09)
			sky_mat.ground_bottom_color = Color(0.05, 0.05, 0.07)
			env.ambient_light_color = Color(0.30, 0.33, 0.50)   # cold blue twilight in the shadows
			env.ambient_light_energy = 0.55
			env.fog_light_color = Color(0.20, 0.19, 0.28)
			env.fog_light_energy = 0.8
			window_light.light_energy = 2.2
			_set_window_glow(4.5)
		_:
			push_error("unknown time of day: %s" % tod)
