extends Node3D

# Plan item 71: the staged Town (Tristram) scene behind the Remake loading screen. Tristram's square at nightfall,
# drawn by code from the Remake kit (no game art, Rule #12): the fountain on the square, the tavern and the forge,
# trees and barrels. The shot (owner follow-up
# 2026-12-15) is a close street corner: the tavern's lit door, the forge's porch and the fountain, no
# hero and no one else. The light is the menu backdrop's dusk (plan item 33), darker, with the windows as the only
# warmth. Rendered once, off-screen, by capture_loading_screens.gd; the game shows only the PNG.

const RemakeGround = preload("res://scripts/remake/remake_ground.gd")
const RemakeCottageGenerator = preload("res://scripts/remake/procgen/cottage_generator.gd")
const RemakeTreeGenerator = preload("res://scripts/remake/procgen/tree_generator.gd")
const RemakeFountainGenerator = preload("res://scripts/remake/procgen/fountain_generator.gd")
const RemakeFenceGenerator = preload("res://scripts/remake/procgen/fence_generator.gd")
const VIGNETTE := preload("res://shaders/remake/remake_vignette.gdshader")

const SIZE := Vector2i(44, 44)
const FAR_SIZE := 200
const WELL := Vector2i(20, 20)          # the well's 3 x 3 footprint corner
const WELL_CENTRE := Vector3(21.5, 0.0, 21.5)

# from the square across the fountain to the tavern's lit door, and what stands behind the roofs
var eye := Vector3(25.2, 1.3, 27.6)
var look := Vector3(16.6, 5.0, 16.0)
var lens := 46.0
var env: Environment
var _t := 0.0

static func ground_classes() -> PackedByteArray:
	var c := PackedByteArray()
	c.resize(SIZE.x * SIZE.y)
	c.fill(RemakeGround.Ground.GRASS)
	for y in SIZE.y:
		for x in SIZE.x:
			var i := y * SIZE.x + x
			var d := Vector2(x + 0.5 - WELL_CENTRE.x, y + 0.5 - WELL_CENTRE.z)
			if absf(d.x) <= 5.0 and absf(d.y) <= 5.0 and d.length() < 6.3:
				c[i] = RemakeGround.Ground.DIRT        # the square round the fountain
			elif absi(x - y) <= 1 and x > 24:
				c[i] = RemakeGround.Ground.DIRT          # the road out toward the camera's lower right
			elif absi(y - 21) <= 0 and x < 16:
				c[i] = RemakeGround.Ground.DIRT          # a lane off to the west
	return c

func _init() -> void:
	name = "RemakeLoadingTown"
	add_child(RemakeGround.make_ground(ground_classes(), SIZE))
	var far_classes := PackedByteArray()
	far_classes.resize(FAR_SIZE * FAR_SIZE)
	far_classes.fill(RemakeGround.Ground.GRASS)
	var far := RemakeGround.make_ground(far_classes, Vector2i(FAR_SIZE, FAR_SIZE))
	far.position = Vector3(-FAR_SIZE * 0.5 + SIZE.x * 0.5, -0.01, -FAR_SIZE * 0.5 + SIZE.y * 0.5)
	add_child(far)

	var well: Node3D = RemakeFountainGenerator.build(Vector2i(3, 3), 5)
	well.position = Vector3(WELL.x, 0, WELL.y)
	add_child(well)

	# the tavern with its open door and the forge beside the square, as they stand in Tristram (item 92)
	for h: Array in [["tavern", Vector3(8.55, 0, 8.05)], ["forge", Vector3(20.2, 0, 9.3)], ["healer", Vector3(6.0, 0, 19.5)]]:
		var house: Node3D = RemakeCottageGenerator.build(h[0])
		house.position = h[1]
		add_child(house)
	var wl := OmniLight3D.new()   # the evening light out of the tavern
	wl.light_color = Color(1.0, 0.60, 0.28)
	wl.light_energy = 3.2
	wl.omni_range = 5.5
	wl.omni_attenuation = 1.4
	wl.shadow_enabled = true
	wl.position = Vector3(17.6, 1.5, 17.0)
	add_child(wl)
	var fl := wl.duplicate() as OmniLight3D   # and the forge's fire
	fl.position = Vector3(24.6, 1.3, 16.2)
	fl.light_energy = 2.4
	add_child(fl)

	var trees := [Vector2i(29, 23), Vector2i(19, 6), Vector2i(33, 9), Vector2i(34, 20), Vector2i(8, 27), Vector2i(15, 31),
		Vector2i(30, 31), Vector2i(26, 7), Vector2i(36, 27), Vector2i(6, 15)]
	for i in trees.size():
		var t: Node3D = RemakeTreeGenerator.build(51 + i * 7)
		t.position = Vector3(trees[i].x, 0, trees[i].y)
		add_child(t)
	var fence: Node3D = RemakeFenceGenerator.build_stone(6, true, 9)
	fence.position = Vector3(25, 0, 27)
	add_child(fence)

	_dark_lord()
	_build_environment()

	var layer := CanvasLayer.new()
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post := ShaderMaterial.new()
	post.shader = VIGNETTE
	rect.material = post
	layer.add_child(rect)
	add_child(layer)
	_set_window_glow(4.5)

# Diablo over Tristram, taller than its church: a shape in the smoke, the red sky behind him.
func _dark_lord() -> void:
	var tall := Node3D.new()
	tall.position = Vector3(-9.0, -13.0, -15.0)
	tall.scale = Vector3.ONE * 17.0
	add_child(tall)
	var f := preload("res://scripts/remake/monster/monster_figure.gd").new(110, "")
	tall.add_child(f)
	f.drive(0.0, {"world": Vector3.ZERO, "dir": 0, "action": "STAND", "anim_frame": 3, "is_visible": true, "mode": -1})
	f.body.set_facing(PI + deg_to_rad(38.0))
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.16, 0.05)
	glow.light_energy = 34.0
	glow.light_specular = 0.0
	glow.omni_range = 70.0
	glow.position = Vector3(-26.0, 22.0, -30.0)
	add_child(glow)


func _process(delta: float) -> void:
	_t += delta

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.04, 0.05, 0.09)
	sky_mat.sky_horizon_color = Color(0.40, 0.13, 0.09)
	sky_mat.ground_horizon_color = Color(0.18, 0.09, 0.08)
	sky_mat.ground_bottom_color = Color(0.04, 0.04, 0.06)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.31, 0.48)
	env.ambient_light_energy = 1.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.06
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.80
	env.adjustment_contrast = 1.12
	env.adjustment_brightness = 1.10
	env.fog_enabled = true
	env.fog_density = 0.013
	env.fog_sky_affect = 0.0
	env.fog_height = 0.35
	env.fog_height_density = 0.6
	env.fog_light_color = Color(0.26, 0.10, 0.11)
	env.fog_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.light_angular_distance = 4.0
	sun.directional_shadow_max_distance = 60.0
	sun.light_color = Color(0.92, 0.36, 0.20)
	sun.light_energy = 2.2
	var toward_sun := Vector3(-1.0, 0.26, 0.32).normalized()
	sun.transform = Transform3D(Basis.looking_at(-toward_sun, Vector3.UP), WELL_CENTRE + toward_sun * 20.0)
	add_child(sun)

func _set_window_glow(energy: float) -> void:
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == "WindowGlow" and n is MeshInstance3D and (n as MeshInstance3D).material_override is StandardMaterial3D:
			((n as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = energy
		for c in n.get_children():
			stack.append(c)
