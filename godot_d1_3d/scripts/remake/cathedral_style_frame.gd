class_name RemakeCathedralStyleFrame
extends Node3D

# Cathedral style frame for the owner's look review (docs/superpowers/plans/2026-12-06-remake-cathedral.md,
# Task 4; Milestone 1's RemakeDungeonLayer replaces it): an 8 x 8 cell crypt patch built from the kit and the
# props. A corridor runs in from the north (on past the patch, into the dark) through a pointed arch into a 6 x 6 room; the room has a closed
# door in its west wall, an open one in its north wall, a column, two wall torches, blood and bones, a
# sarcophagus and a barrel, low mist, and the Warrior. A synthetic engine light map (radius ~6 cells around
# the hero, the torches' own pools) is the master darkness, as the engine's will be in game.
#
# Patch cells (lx, ly) sit at world cell (lx + OFFSET, ly + OFFSET). The room is cells 2..7 x 2..7; its south
# and east sides run on into darkness (MARGIN more floor cells), as a Diablo room does beyond the light radius.

const RemakeCathedralKit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const RemakeCathedralProps = preload("res://scripts/remake/dungeon/cathedral_props.gd")
const RemakeWarrior = preload("res://scripts/remake/character/remake_character.gd")   # every class; the old Warrior script became RemakeCharacter
const SH_MIST := preload("res://shaders/remake/remake_crypt_mist.gdshader")
const VIGNETTE := preload("res://shaders/remake/remake_vignette.gdshader")

const OFFSET := 8
const CORRIDOR_END := -7   # the corridor runs on north out of the patch, past the light radius
const PATCH := 8
const MARGIN := 8
const LIGHT_CELLS := 112

# Engine-like light levels (dLight: 0 lit .. 15 dark): full light out to *_LIT cells, then a straight ramp to
# darkness at *_DARK cells. The hero's radius is the owner's "about 6 cells", a torch's its own smaller pool.
const HERO_LIT := 2.0
const HERO_DARK := 7.5
const TORCH_LIT := 1.0
const TORCH_DARK := 4.5

# The two shots: hero cell (patch coordinates) and facing.
const SHOTS := {
	"torch": {"cell": Vector2(5.1, 3.5), "facing": -2.3},   # in the room, under the north-wall torch
	"dark": {"cell": Vector2(7.4, 8.2), "facing": -2.0},    # out past the torches, where the drag trail runs into the dark
}

# Wall torches: patch cell and the wall they hang on.
const TORCHES := [
	{"cell": Vector2i(5, 2), "edge": RemakeCathedralKit.Edge.NE},
	{"cell": Vector2i(2, 6), "edge": RemakeCathedralKit.Edge.NW},
]

var hero: Node3D
var env: Environment
var focus := Vector3.ZERO
var _t := 0.0
var _light_img: Image
var _light_tex: ImageTexture

static func world_cell(local: Vector2) -> Vector2:
	return local + Vector2(OFFSET, OFFSET)

# Engine light level 0..15 at `d` cells from a source lit out to `lit` and dark from `dark`.
static func light_level(d: float, lit: float, dark: float) -> int:
	return clampi(int(round((d - lit) / (dark - lit) * 15.0)), 0, 15)

# The synthetic light map: LIGHT_CELLS^2 bytes, cell (x, y) at y * LIGHT_CELLS + x, the brightest source wins
# (the engine keeps the minimum level too). hero and torches are world cells (cell centres at + 0.5).
static func light_levels(hero_cell: Vector2, torch_cells: Array[Vector2]) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(LIGHT_CELLS * LIGHT_CELLS)
	for y in LIGHT_CELLS:
		for x in LIGHT_CELLS:
			var c := Vector2(x + 0.5, y + 0.5)
			var lv := light_level(c.distance_to(hero_cell), HERO_LIT, HERO_DARK)
			for t in torch_cells:
				lv = mini(lv, light_level(c.distance_to(t), TORCH_LIT, TORCH_DARK))
			out[y * LIGHT_CELLS + x] = lv
	return out

func _init() -> void:
	name = "RemakeCathedralStyleFrame"
	_build_floor()
	_build_walls()
	_build_props()
	_build_mist()

	_build_void()

	hero = RemakeWarrior.new(0)
	add_child(hero)

	# A dim, cold sky that is never seen (the void plane below hides it) but gives iron, wet blood and puddles
	# something to reflect; without it every metal reads black.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.10, 0.12, 0.16)
	sky_mat.sky_horizon_color = Color(0.12, 0.13, 0.16)
	sky_mat.ground_horizon_color = Color(0.06, 0.065, 0.08)
	sky_mat.ground_bottom_color = Color(0.03, 0.03, 0.04)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# the live layer's ambient (RC-2 retired the blue one), so the frame keeps showing what the game draws
	env.ambient_light_color = RemakeDungeonLayer.AMBIENT_COLOR if RemakeCathedralKit.theme != RemakeCathedralKit.THEME_HELL else RemakeDungeonLayer.HELL_AMBIENT_COLOR
	env.ambient_light_energy = RemakeDungeonLayer.AMBIENT_ENERGY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 0.5
	env.ssao_intensity = 2.5
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.04
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.85
	env.adjustment_contrast = 1.12
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var layer := CanvasLayer.new()
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post := ShaderMaterial.new()
	post.shader = VIGNETTE
	rect.material = post
	layer.add_child(rect)
	add_child(layer)

	_light_img = Image.create(LIGHT_CELLS, LIGHT_CELLS, false, Image.FORMAT_R8)
	_light_tex = ImageTexture.create_from_image(_light_img)
	set_shot("torch")

func _enter_tree() -> void:
	RenderingServer.global_shader_parameter_set("remake_light_map", _light_tex)
	RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 1.0)

func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("remake_light_map_enabled", 0.0)

func _process(delta: float) -> void:
	_t += delta
	hero.drive(delta, {"world": hero.position, "action": "STAND", "town": false})

# Place the hero for a shot, move the camera focus onto him and recompute the light map around him.
func set_shot(shot: String) -> void:
	if not SHOTS.has(shot):
		push_error("unknown shot: %s" % shot)
		return
	var s: Dictionary = SHOTS[shot]
	var cell: Vector2 = world_cell(s["cell"])
	var facing: float = s["facing"]
	hero.position = Vector3(cell.x, 0.0, cell.y)
	hero.set_facing(facing)
	focus = hero.position + Vector3(0.0, 0.8, 0.0)
	var torch_cells: Array[Vector2] = []
	for t in TORCHES:
		var tc: Vector2i = t["cell"]
		torch_cells.append(world_cell(Vector2(tc)) + Vector2(0.5, 0.5))
	_light_img.set_data(LIGHT_CELLS, LIGHT_CELLS, false, Image.FORMAT_R8, light_levels(cell, torch_cells))
	_light_tex.update(_light_img)

# ---------------------------------------------------------------------------------------------------------
# Layout

func _place(n: Node3D, lx: int, ly: int) -> void:
	n.position = Vector3(lx + OFFSET, 0.0, ly + OFFSET)
	add_child(n)

func _place_prop(n: Node3D, lx: float, ly: float, yaw: float = 0.0) -> void:
	n.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(lx + OFFSET + 0.5, 0.0, ly + OFFSET + 0.5))
	add_child(n)

# Blood soaked into the flags: heaviest round the pools and along a drag trail that runs from the corridor
# through the room and off into the dark to the south-east.
static func _floor_blood(lx: int, ly: int) -> float:
	if lx >= 5 and lx - ly >= -1 and lx - ly <= 0 and ly <= 11:
		return 0.75   # the drag trail

	var trail := {Vector2i(4, 0): 0.5, Vector2i(4, 1): 0.6, Vector2i(4, 2): 0.7, Vector2i(4, 3): 0.6,
		Vector2i(4, 5): 0.9, Vector2i(3, 5): 0.7, Vector2i(5, 5): 0.6, Vector2i(3, 6): 0.8, Vector2i(6, 6): 0.5,
		Vector2i(5, 3): 0.4, Vector2i(2, 3): 0.5, Vector2i(4, -1): 0.6, Vector2i(4, -2): 0.4}
	return float(trail.get(Vector2i(lx, ly), 0.2))

func _build_floor() -> void:
	var cells: Array[Vector2i] = [Vector2i(6, 1)]   # the open door's alcove
	for ly in range(CORRIDOR_END, 2):
		cells.append(Vector2i(4, ly))
	for ly in range(2, PATCH + MARGIN):
		for lx in range(2, PATCH + MARGIN):
			cells.append(Vector2i(lx, ly))
	var caves := RemakeCathedralKit.theme in [RemakeCathedralKit.THEME_CAVES, RemakeCathedralKit.THEME_HELL, RemakeCathedralKit.THEME_HIVE]
	var hive := RemakeCathedralKit.theme == RemakeCathedralKit.THEME_HIVE
	for c in cells:
		var hell := RemakeCathedralKit.theme == RemakeCathedralKit.THEME_HELL
		if hell and HELL_LAVA.has_point(c):   # the original's blood-lava sea past a fence
			var hs := 0
			for k in RemakeCathedralKit.SHORE_DIRS.size():
				if not HELL_LAVA.has_point(c + RemakeCathedralKit.SHORE_DIRS[k]):
					hs |= 1 << k
			_place(RemakeCathedralKit.build_liquid(&"lava", c.x * 31 + c.y * 7, hs, c), c.x, c.y)
			continue
		if hive and (_caves_liquid(CAVES_LAVA, c) or _caves_liquid(CAVES_WATER, c)):   # the Hive's pools are acid
			var hr := CAVES_LAVA if CAVES_LAVA.has_point(c) else CAVES_WATER
			var hsh := 0
			for k in RemakeCathedralKit.SHORE_DIRS.size():
				if not _caves_liquid(hr, c + RemakeCathedralKit.SHORE_DIRS[k]):
					hsh |= 1 << k
			_place(RemakeCathedralKit.build_liquid(&"water", c.x * 31 + c.y * 7, hsh, c), c.x, c.y)
			continue
		if caves and not hell and (_caves_liquid(CAVES_LAVA, c) or _caves_liquid(CAVES_WATER, c)):
			var rect := CAVES_LAVA if CAVES_LAVA.has_point(c) else CAVES_WATER
			var shore := 0
			for k in RemakeCathedralKit.SHORE_DIRS.size():
				if not _caves_liquid(rect, c + RemakeCathedralKit.SHORE_DIRS[k]):
					shore |= 1 << k
			_place(RemakeCathedralKit.build_liquid(&"lava" if rect == CAVES_LAVA else &"water", c.x * 31 + c.y * 7, shore, c), c.x, c.y)
		else:
			_place(RemakeCathedralKit.build_floor(c.x * 31 + c.y * 7, _floor_blood(c.x, c.y)), c.x, c.y)
	if caves and not hive:   # the lava's own glow, as the layer gives it in game
		for lc in [Vector2(9.0, 5.5), Vector2(10.5, 7.0)]:
			var o := OmniLight3D.new()
			o.light_color = Color(1.0, 0.45, 0.12)
			o.light_energy = 2.2
			o.omni_range = 4.0
			o.position = Vector3(lc.x + OFFSET, 0.5, lc.y + OFFSET)
			add_child(o)

func _build_walls() -> void:
	var NW := RemakeCathedralKit.Edge.NW
	var NE := RemakeCathedralKit.Edge.NE
	# north wall of the room (NE edges of row 2): the arch at x 4, the open door at x 6
	var rock := RemakeCathedralKit.theme in [RemakeCathedralKit.THEME_CAVES, RemakeCathedralKit.THEME_HIVE]   # no doors there
	for lx in range(2, PATCH):
		var seed := 100 + lx
		if rock and lx == 6:
			_place(RemakeCathedralKit.build_wall(NE, seed), lx, 2)
			continue
		match lx:
			4:
				_place(RemakeCathedralKit.build_arch(NE, seed), lx, 2)
			6:
				_place(RemakeCathedralKit.build_door_frame(NE, seed), lx, 2)
				var leaf := RemakeCathedralKit.build_door_leaf(NE, seed)
				RemakeCathedralKit.set_door_open(leaf, 0.85)
				_place(leaf, lx, 2)
			7:
				_place(RemakeCathedralKit.build_wall(NE, seed, false, &"blood"), lx, 2)
			5:
				_place(RemakeCathedralKit.build_wall(NE, seed, false, &"statue" if RemakeCathedralKit.theme == RemakeCathedralKit.THEME_CRYPT else &"cracked"), lx, 2)
			_:
				_place(RemakeCathedralKit.build_wall(NE, seed), lx, 2)
	# west wall (NW edges of column 2): the closed door at y 4, chains at y 7
	for ly in range(2, PATCH):
		var seed := 200 + ly
		if rock and ly == 4:
			_place(RemakeCathedralKit.build_wall(NW, seed), 2, ly)
			continue
		match ly:
			4:
				_place(RemakeCathedralKit.build_door_frame(NW, seed), 2, ly)
				_place(RemakeCathedralKit.build_door_leaf(NW, seed), 2, ly)
			3:
				_place(RemakeCathedralKit.build_wall(NW, seed, false, &"statue" if RemakeCathedralKit.theme == RemakeCathedralKit.THEME_CRYPT else &"niche"), 2, ly)
			7:
				_place(RemakeCathedralKit.build_wall(NW, seed, false, &"chains"), 2, ly)
			_:
				_place(RemakeCathedralKit.build_wall(NW, seed), 2, ly)
	# the corridor north of the arch, and the alcove behind the open door
	for ly in range(CORRIDOR_END, 2):
		var variant: StringName = &""
		match ly:
			1:
				variant = &"blood"
			-1:
				variant = &"chains"
			-3:
				variant = &"cracked"
		_place(RemakeCathedralKit.build_wall(NW, 300 + ly, false, variant), 4, ly)
		_place(RemakeCathedralKit.build_wall(NW, 320 + ly), 5, ly)
	_place(RemakeCathedralKit.build_wall(NW, 321), 6, 1)
	_place(RemakeCathedralKit.build_wall(NW, 322), 7, 1)
	_place(RemakeCathedralKit.build_wall(NE, 323), 6, 1)
	# the room's corner, and the one free-standing column
	_place(RemakeCathedralKit.build_column(400), 2, 2)
	_place(RemakeCathedralKit.build_column(401), 3, 5)

# Caves style frame (STYLE_THEME=caves): a lava pool right of the torch shot, a water pool left of the dark shot.
const CAVES_LAVA := Rect2i(8, 4, 4, 4)
const CAVES_WATER := Rect2i(3, 7, 2, 3)
const HELL_LAVA := Rect2i(8, 2, 8, 14)   # the right part of the patch is a blood-lava sea
# an irregular pool: the rectangle minus two corners, so the shore is not a box
const CAVES_POOL_CUT: Array[Vector2i] = [Vector2i(11, 4), Vector2i(8, 7), Vector2i(4, 9)]

func _caves_liquid(rect: Rect2i, c: Vector2i) -> bool:
	return rect.has_point(c) and not CAVES_POOL_CUT.has(c)

func _build_props() -> void:
	if RemakeCathedralKit.theme == RemakeCathedralKit.THEME_HELL:   # blood and gore rather than furniture
		for t in TORCHES:
			var tc: Vector2i = t["cell"]
			var edge: int = t["edge"]
			_place_prop(RemakeCathedralProps.build(&"torch_wall", tc.x * 13 + tc.y, 1), tc.x, tc.y, PI * 0.5 if edge == RemakeCathedralKit.Edge.NW else 0.0)
		for b in [[4, 5, 11], [3, 7, 12], [6, 6, 13], [5, 3, 14]]:
			_place_prop(RemakeCathedralProps.build(&"blood_pool", b[2], 0), b[0], b[1])
		_place_prop(RemakeCathedralProps.build(&"skull_pile", 31, 0), 6, 4)
		_place_prop(RemakeCathedralProps.build(&"skull_pile", 32, 0), 3, 4)
		_place_prop(RemakeCathedralProps.build(&"torn_1", 41, 0), 4, 3)
		_place_prop(RemakeCathedralProps.build(&"bones", 21, 0), 5, 6)
		_place_prop(RemakeCathedralProps.build(&"bones", 22, 0), 7, 5)
		return
	if RemakeCathedralKit.theme == RemakeCathedralKit.THEME_CAVES or RemakeCathedralKit.theme == RemakeCathedralKit.THEME_HIVE:
		for t in TORCHES:
			var tc: Vector2i = t["cell"]
			var edge: int = t["edge"]
			_place_prop(RemakeCathedralProps.build(&"torch_wall", tc.x * 13 + tc.y, 1), tc.x, tc.y, PI * 0.5 if edge == RemakeCathedralKit.Edge.NW else 0.0)
		_place_prop(RemakeCathedralProps.build(&"skull_pile", 31, 0), 6, 4)
		_place_prop(RemakeCathedralProps.build(&"bones", 21, 0), 5, 6)
		_place_prop(RemakeCathedralProps.build(&"pod" if RemakeCathedralKit.theme == RemakeCathedralKit.THEME_HIVE else &"barrel", 5, 0), 3, 3)
		return
	for t in TORCHES:
		var tc: Vector2i = t["cell"]
		var edge: int = t["edge"]
		var torch := RemakeCathedralProps.build(&"torch_wall", tc.x * 13 + tc.y, 1)
		_place_prop(torch, tc.x, tc.y, PI * 0.5 if edge == RemakeCathedralKit.Edge.NW else 0.0)
	var crypt := RemakeCathedralKit.theme == RemakeCathedralKit.THEME_CRYPT
	_place_prop(RemakeCathedralProps.build(&"crypt_sarcophagus" if crypt else &"sarcophagus", 3, 0), 3, 3)
	_place_prop(RemakeCathedralProps.build(&"urn" if crypt else &"barrel", 5, 0), 7, 3)
	_place_prop(RemakeCathedralProps.build(&"blood_pool", 11, 0), 4, 5)
	_place_prop(RemakeCathedralProps.build(&"blood_pool", 12, 0), 3, 6)
	_place_prop(RemakeCathedralProps.build(&"bones", 21, 0), 3, 5)
	_place_prop(RemakeCathedralProps.build(&"bones", 22, 0), 5, 6)
	_place_prop(RemakeCathedralProps.build(&"skull_pile", 31, 0), 7, 5)
	_place_prop(RemakeCathedralProps.build(&"impaled_3", 41, 0), 6, 4)
	# RC-2: the props that read too small at play zoom
	_place_prop(RemakeCathedralProps.build(&"candle_stand", 51, 0), 4, 3)
	_place_prop(RemakeCathedralProps.build(&"beheaded_body", 52, 0), 5, 5)
	_place_prop(RemakeCathedralProps.build(&"mushroom_patch", 53, 0), 6, 7)
	_place_prop(RemakeCathedralProps.build(&"bones", 23, 0), 4, -1)
	_place_prop(RemakeCathedralProps.build(&"blood_pool", 13, 0), 4, -2)
	# what was dragged off into the dark: a trail of remains past the light
	_place_prop(RemakeCathedralProps.build(&"blood_pool", 14, 0), 8, 9)
	_place_prop(RemakeCathedralProps.build(&"bones", 24, 0), 9, 9)
	_place_prop(RemakeCathedralProps.build(&"skull_pile", 32, 0), 10, 11)
	_place_prop(RemakeCathedralProps.build(&"bones", 25, 0), 10, 10)

# Black under everything: beyond the walls and the light radius the screen is the void, as in Diablo.
func _build_void() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 400.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.0, 0.0, 0.0)
	var mi := MeshInstance3D.new()
	mi.name = "Void"
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(OFFSET + 4.0, RemakeCathedralKit.STAIRWELL_BOTTOM - 0.5, OFFSET + 4.0)
	add_child(mi)

# Low mist over the floor only (room and corridor), never over the void behind the walls.
func _build_mist() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SH_MIST
	mat.set_shader_parameter("max_alpha", RemakeDungeonLayer.MIST_MAX_ALPHA)
	mat.set_shader_parameter("mist_energy", RemakeDungeonLayer.MIST_ENERGY)
	if RemakeCathedralKit.theme in [RemakeCathedralKit.THEME_CAVES, RemakeCathedralKit.THEME_CRYPT, RemakeCathedralKit.THEME_HIVE]:
		return   # caves: the lava is the haze; crypt and hive: the originals have none
	if RemakeCathedralKit.theme == RemakeCathedralKit.THEME_HELL:   # the original has no haze over the ash floor
		return
	if RemakeCathedralKit.theme == RemakeCathedralKit.THEME_CATACOMBS:   # dry dust, not damp mist
		mat.set_shader_parameter("mist_color", RemakeDungeonLayer.CATACOMBS_DUST_COLOR)
		mat.set_shader_parameter("max_alpha", RemakeDungeonLayer.MIST_MAX_ALPHA * RemakeDungeonLayer.CATACOMBS_DUST_ALPHA)
	var room := float(PATCH + MARGIN - 2)
	_add_mist(mat, Rect2(2, 2, room, room))
	_add_mist(mat, Rect2(4, CORRIDOR_END, 1, 2 - CORRIDOR_END))

func _add_mist(mat: ShaderMaterial, cells: Rect2) -> void:
	var plane := PlaneMesh.new()
	plane.size = cells.size
	var mi := MeshInstance3D.new()
	mi.name = "Mist"
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var c := cells.get_center()
	mi.position = Vector3(c.x + OFFSET, 0.12, c.y + OFFSET)
	add_child(mi)
