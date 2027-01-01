class_name RemakeDungeonLayer
extends Node

# Remake Cathedral as a live 3D layer (plan 2026-12-06-remake-cathedral.md, Task 7), the dungeon sibling of
# RemakeTownLayer: a SubViewport with its own 3D world (the builder's crypt, the hero, torch lights, low mist)
# seen through a camera synced to the game view's Camera2D, shown on a CanvasLayer behind the
# 2D world. The engine decides everything (Rule #8); this only draws.
#
# Darkness: the engine's light map (get_dungeon_light_grid, 112 x 112 dLight bytes) is uploaded as the global
# `remake_light_map` the crypt shaders read (remake_lightmap.gdshaderinc). Torches add warm OmniLight3Ds.
# Gamma (Rule #4) is applied ONCE, on the composited image (remake_layer_display.gdshader); the crypt
# materials keep palette_gamma 1.0.
# Wall fade: walls on cells in the mask the view passes (the 2D wall rule: a Transparent piece in a room the engine's
# TransList marks seen, native_25d_view _remake_wall_fade_mask()) fade to FADE_ALPHA, by swapping their stone
# surfaces onto a blend_mix twin of remake_crypt_stone.gdshader and driving its instance uniform `fade`.
# Hell's structure is merged per chunk (item 76): the same targets and timing, but a cell's fade goes into the builder's
# cell fade map and the chunk's opaque twins drop that cell's fragments on a screen pattern (remake_cell_fade.gdshaderinc).
# Sprite depth (Task 9): the 2D sprites drawn over this layer (monsters, items, corpses, missiles, objects) are cut
# where the crypt stands in front of them. A second SubViewport on the same World3D renders the same camera view;
# a full-screen quad only its camera sees (DEPTH_QUAD_LAYER) packs the opaque depth into RGBA8
# (remake_depth_pack.gdshader). depth_texture() is that viewport's texture; the sprites read it through
# remake_depth_cut.gdshaderinc. Faded walls are transparent and write no depth, so they never cut a sprite.

const QualityLevel = preload("res://scripts/platform/quality_level.gd")
const StillPicture = preload("res://scripts/remake/dungeon/still_picture.gd")
const ObjectStore = preload("res://scripts/remake/objects/object_store.gd")
const LastRun = preload("res://scripts/platform/last_run.gd")
const RenderQuality = preload("res://scripts/platform/render_quality.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Props = preload("res://scripts/remake/dungeon/cathedral_props.gd")
const Objects = preload("res://scripts/remake/dungeon/cathedral_objects.gd")
const MonsterHost = preload("res://scripts/remake/monster/monster_host.gd")
const MonsterFigure = preload("res://scripts/remake/monster/monster_figure.gd")
const FxHost = preload("res://scripts/remake/fx/fx_host.gd")
const ItemHost = preload("res://scripts/remake/items/item_host.gd")
const Rehearsal = preload("res://scripts/remake/fx/fx_rehearsal.gd")
const GoldPile = preload("res://scripts/remake/items/gold_pile.gd")
const SetPieces = preload("res://scripts/remake/dungeon/cathedral_set_pieces.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const RemakeWarrior = preload("res://scripts/remake/character/remake_character.gd")   # every class; the old Warrior script became RemakeCharacter
const RemakeGlow = preload("res://scripts/remake/remake_glow.gd")
const DISPLAY_SHADER := preload("res://shaders/remake/remake_layer_display.gdshader")
const Silhouette = preload("res://scripts/remake/silhouette.gd")
const SH_MIST := preload("res://shaders/remake/remake_crypt_mist.gdshader")
const SH_DEPTH_PACK := preload("res://shaders/remake/remake_depth_pack.gdshader")

# Plan item 2, the Town layer's contract: in a live tree build() slices its content into
# BUILD_BUDGET_US steps so level entry and G never freeze the frame for seconds; outside a tree
# (no frames to yield to) it runs straight through.
const BUILD_BUDGET_US := 8000
## Plan item 60: the slice budget in use; the view raises it while the Loading screen covers the build.
var budget_us := BUILD_BUDGET_US

var building := false
var build_ms := 0.0
signal build_finished
signal rebuilt                      # rebuild(): the new map stands

const GRID := 112

# Environment: no sky, the approved style frame's cold ambient (cathedral_style_frame.gd), no volumetric fog, the
# Task 1 mist plane. The crypt materials multiply their albedo by the engine light map, so this ambient is what lights
# a cell the engine lights; the plan's #1a1f2a at 0.25 (17x darker) left every lit cell black in game (2026-12-07).
# RC-2 (owner): the blue ambient gave a strong blue cast everywhere away from torches (the light map scales it, so
# every cell lit only by the hero's light was blue). Now a near-neutral stone grey with only a trace of cold, at
# the same luminance (0.40/0.48/0.66 -> Rec.709 Y 0.477).
# Item 92: even ambient alone gave a wall no lit and no shaded side, so walls read as black paper. The ambient is now
# the smaller half; the key light (from the left of the picture) shapes every lit cell, and the hero's lantern shapes the
# room around it. All three only light what the engine's light map lights.
# Plan item 102: until 2026-12-24 the key light threw no shadow and nothing seemed to stand on the floor. It does now, and
# has a little more of the light, the ambient a little less: a floor cell is as bright as before, a shadow half of that.
const AMBIENT_COLOR := Color(0.49, 0.47, 0.475)
const AMBIENT_ENERGY := 0.575
const KEY_COLOR := Color(1.0, 0.98, 0.96)
const KEY_ENERGY := 0.80
const KEY_DIRECTION := Vector3(-0.12, -0.80, -0.62)   # the way it shines: onto floors and the faces that look left
# 0.3.4 (owner: the shadows are weak, and with the floor mist one does not see them): the key light comes from high above, so a figure's shadow
# lay under it, and the lantern over the hero lit it up again. Where the quality level has it (quality_level.gd), figures have a light of their
# own from the side: only they stand in its way, and it is most of the light a floor gets. The others give up as much, so a floor is as bright
# as before. The mist shows that light's shadows and no other light.
const FIGURE_LIGHT_COLOR := Color(1.0, 0.95, 0.88)
const FIGURE_LIGHT_ENERGY := 1.0
const FIGURE_LIGHT_DIRECTION := Vector3(0.72, -0.78, -0.27)   # flatter, and the Caves' floor turns to rubble
const BESIDE_IT := {"ambient": 0.37, "key": 0.24, "lantern": 0.60}   # the others' energies with it
const MIST_IN_SHADOW := 0.35
const MIST_LAYER := 1 << 8           # the mist's render layer: the key light leaves it alone
const GLOW_INTENSITY := 0.6    # at the glow option's 1x (remake_glow.gd)
const GLOW_BLOOM := 0.04
const LANTERN_COLOR := Color("#ffc07a")
const LANTERN_ENERGY := 1.5
const LANTERN_OFFSET := Vector3(0.35, 2.1, 0.35)      # above the hero, a little towards the viewer: the faces one sees are lit
const LANTERN_SPECULAR := 0.0   # half a metre over the helm: its mirror image burned plate out to a white lamp
const LANTERN_CELLS_PER_RADIUS := 0.65                # the engine's light radius (10 at the start) in cells of lantern light
const LANTERN_DARK_LEVEL := 12                        # dLight at the hero's cell from which the lantern is out
const MIST_Y := 0.15
const MIST_MAX_ALPHA := 0.55   # RC-2: 0.35 (the style frame's) barely showed in game
const CATACOMBS_DUST_COLOR := Color(0.52, 0.46, 0.38)
const HELL_AMBIENT_COLOR := Color(0.52, 0.47, 0.48)   # the original lights its ash floor near neutral   # the Cathedral's luminance, warmed toward blood red
const HELL_SMOKE_COLOR := Color(0.40, 0.18, 0.14)
const CATACOMBS_DUST_ALPHA := 0.6
const MIST_ENERGY := 0.5       # RC-2: 0.22 kept the haze darker than the floor it covers

# Sprite depth: the visual layer (1..20) of the depth quad, seen by the depth camera only.
const DEPTH_QUAD_LAYER := 20

# Wall fade: the 2D view's 0.62 wall modulate, reached over 0.15 s.
const FADE_ALPHA := 0.62
const FADE_TIME := 0.15

# Torches: the approved flame (cathedral_props.gd) at a wall torch's flame height; engine type 1 = static
# torches, braziers and candles (render_bridge.cpp GetActiveEngineLights: 0 hero, 1 static, 2 missile).
const ENGINE_TORCH_TYPE := 1
const ENGINE_HERO_TYPE := 0
const TORCH_HEIGHT := 1.6
const TORCH_RANGE_MIN := 2.0
const TORCH_RANGE_MAX := 8.0
const TORCH_SHADOWS := 4   # with the lantern's (item 92): three torches and the lantern, or four torches
const PHONE_TORCH_SHADOWS := 2
const SHADOW_PICK_INTERVAL := 0.25
const PHONE_FX_LIGHTS := 4 # spells that light the floor on a phone: eight took an eighth of its graphics time (plan item 99)
const FLICKER_DEPTH := 0.18    # energy swings +/- this fraction
const FLICKER_SPEED := 9.0

# Objects (Task 13): props at the engine objects' cells; a state change animates over OBJECT_ANIM_TIME.
const OBJECT_ANIM_TIME := 0.3
const BREAKS := {&"barrel": FxHost.MissileFx.GFX_BREAK_BARREL, &"urn": FxHost.MissileFx.GFX_BREAK_URN, &"pod": FxHost.MissileFx.GFX_BREAK_POD}
const NOTHING_IN_IT: Array[StringName] = [&"crucifix"]      # it can be struck down, and that is all
const MAX_SPAWNS_PER_UPDATE := 24
var objects_waiting := false   # some objects are not built yet: update_objects() wants to be called in the next frame too
const TORCH_SKIP_CELLS := 1   # an engine light this close (Chebyshev) to a torch prop's flame is not doubled

# The value this run last gave remake_light_map_enabled (the headless dummy server reads back null).
static var light_map_enabled_set := 0.0
static var _light_owner_id := 0   # the layer that last turned the flag on (a freed one must not turn off a newer one's)
static var _stone_fade_shader: Shader
static var _fade_twins := {}   # opaque stone ShaderMaterial -> its blend_mix twin

## The player's choice (ArtStylePref.load_mist, set by bridge_receiver.gd) for every layer built from here on.
static var mist_on := true

var viewport: SubViewport
var _quality := -1                 # the level the picture is at (take_quality())
var world: Node3D
var camera: Camera3D
var depth_viewport: SubViewport
var depth_camera: Camera3D
var hero: Node3D
var env: Environment
var canvas: CanvasLayer
var display: TextureRect
var display_mat: ShaderMaterial
var level_root: Node3D
var doors: Dictionary = {}          # Vector2i -> first door leaf (builder)
var door_leaves: Dictionary = {}    # Vector2i -> Array[Node3D]
var walls: Dictionary = {}          # Vector2i -> Array[Node3D] (one "Cell_x_y" MeshInstance3D)
var fade_cells: Dictionary = {}     # Vector2i -> true: Hell cells merged into a chunk, faded through the cell fade map
var _cell_fade_bytes := PackedByteArray()
var light_uploads := 0
var mismatches := 0                 # builder: cells where the structure and the engine's solidity disagree

var _cells: Array = []
var _level_theme := &""
var _hero_covered := true
var _owns_hero := false
var _light_img: Image
var _light_tex: ImageTexture
var _light_hash := 0
var _light_hash_valid := false
var _trans_hash := 0
var _fade_stale := true   # re-read the mask even if its hash is unchanged (the walls changed under it)
var _fade_target: Dictionary = {}   # Vector2i -> 1.0 for walls the mask asks to fade
var _fade_now: Dictionary = {}      # Vector2i -> current fade (only cells not at 0)
var key_light: DirectionalLight3D = null     # the light from above that every figure and wall stands in
var figure_light: DirectionalLight3D = null  # from the side: the shadows of figures
var lantern: OmniLight3D            # the light the hero carries (item 92)
var lantern_radius := 10.0          # the engine's light radius of the hero, from add_engine_lights
var _torches: Array[OmniLight3D] = []
var _torch_cells: Dictionary = {}   # Vector2i -> OmniLight3D (engine lights)
var _noise: FastNoiseLite
var _t := 0.0
var _shadow_clock := 0.0
var _hero_pos := Vector3.ZERO
var _props: Dictionary = {}         # engine object id -> {node, kind, state, from, t, cell, flame}
var _door_objs: Dictionary = {}     # engine object id -> {cell, open (0..1 now), target}
var _object_root: Node3D
var set_piece_root: Node3D
var _blocked := PackedByteArray()   # the engine-blocked grid of the level (1 = solid or void)
var monster_host: Node3D = null     # RemakeMonsterHost: the engine's monsters as 3D figures (plan item 10)
var fx_host: Node3D = null          # RemakeFxHost: the engine's missiles as 3D effects (plan item 11)
var item_host: Node3D = null        # the engine's floor gold as 3D coin piles (plan item 74)
# Plan item 55: the level root a sliced build has made but not put in the tree yet. A layer freed mid-build (level
# change, G, quit under the Loading screen) drops the suspended build, so this subtree would be in no tree and
# leak to exit (its cell meshes as "scene instances", vertex arrays, materials); NOTIFICATION_PREDELETE frees it.
var _pending_root: Node3D = null
var _view_px := Vector2i.ONE   # the screen; the picture may be smaller (RenderQuality.picture_px)

func build(level: Dictionary, size_px: Vector2i) -> void:
	name = "RemakeDungeonLayer"
	RemakeProjection.close_camera = RenderQuality.is_mobile()
	viewport = SubViewport.new()
	viewport.name = "RemakeDungeonViewport"
	viewport.own_world_3d = true
	_view_px = size_px
	viewport.size = RenderQuality.picture_px(size_px)
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	RenderQuality.fit(viewport)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	world = Node3D.new()
	world.name = "RemakeDungeonWorld"
	viewport.add_child(world)

	hero = RemakeWarrior.new(0)
	_owns_hero = true
	world.add_child(hero)
	_apply_xray(hero)
	camera = Camera3D.new()
	camera.name = "RemakeCamera"
	world.add_child(camera)
	camera.current = true
	camera.cull_mask &= ~(1 << (DEPTH_QUAD_LAYER - 1))
	RemakeProjection.configure_camera(camera, size_px, 1.0, Vector3.ZERO)   # the orientation is final from here on
	_build_environment(level.get("theme", Kit.THEME_CATHEDRAL))
	_build_lantern()
	_build_depth_target(size_px)

	canvas = CanvasLayer.new()
	canvas.name = "RemakeDungeonCanvas"
	canvas.layer = -1   # behind the 2D world (monsters, items, labels stay on top)
	add_child(canvas)
	display = TextureRect.new()
	display.name = "RemakeDungeonDisplay"
	display.set_anchors_preset(Control.PRESET_FULL_RECT)
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.texture = viewport.get_texture()
	display_mat = ShaderMaterial.new()
	display_mat.shader = DISPLAY_SHADER
	display.material = display_mat
	canvas.add_child(display)

	_light_img = Image.create(GRID, GRID, false, Image.FORMAT_R8)
	_light_tex = ImageTexture.create_from_image(_light_img)
	RenderingServer.global_shader_parameter_set("remake_light_map", _light_tex)
	# Readable at runtime (RemakeLightMapSync): the RenderingServer's global parameter getters are editor-only and
	# print an error every call in a game build.
	Engine.set_meta(&"remake_light_map", _light_tex)
	_set_light_map_enabled(1.0)
	_light_owner_id = get_instance_id()
	monster_host = MonsterHost.new()
	world.add_child(monster_host)
	fx_host = FxHost.new()
	if RenderQuality.is_mobile():
		fx_host.set("most_lights", PHONE_FX_LIGHTS)
	world.add_child(fx_host)
	item_host = ItemHost.new()
	world.add_child(item_host)
	GoldPile.set_light_map(_light_tex)
	MonsterFigure.set_light_map(_light_tex)   # the monsters' shared materials read the same engine light map as the hero

	LastRun.step("dungeon: the light, the hero")
	building = true
	var tree := get_tree()
	if tree == null:
		_build_content(level, null)   # no frames to yield to: straight through, as before
		return
	_build_content(level, tree)       # coroutine: slices itself, closes the flags at the end

# The content, sliced (plan item 2): the builder's rows step one at a time and, with a tree, the loop
# yields a frame whenever the slice is over budget, so the ~1.5 s build never lands as one
# main-thread hitch. Without a tree it runs straight through. The flags close here on both paths.
func _build_content(level: Dictionary, tree: SceneTree) -> void:
	var start_us := Time.get_ticks_usec()   # the wall clock of the whole build
	_cells = level.get("cells", [])
	_level_theme = level.get("theme", Kit.THEME_CATHEDRAL)
	var prof := {}   # D1DE_PERF=1 (item 82): phase -> usec of main-thread work; "frames" = slices yielded
	var made: Dictionary = await _make_level(level, tree, prof)
	var pt := Time.get_ticks_usec()
	_stand(made["built"], level)
	_object_root = Node3D.new()
	_object_root.name = "Objects"
	world.add_child(_object_root)
	pt = _phase(prof, "stand", pt)

	_noise = FastNoiseLite.new()
	_noise.seed = int(level.get("seed", 0))
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0
	update_objects(level.get("objects", []))
	pt = _phase(prof, "objects", pt)
	add_engine_lights(level.get("lights", []))
	_pick_shadows()
	pt = _phase(prof, "lights_shadows", pt)
	build_ms = float(Time.get_ticks_usec() - start_us) / 1000.0
	if Builder.profile:
		var work := 0
		var parts := PackedStringArray()
		for k in prof:
			work += int(prof[k])
			parts.append("%s %.0f" % [k, float(prof[k]) / 1000.0])
		var rows := PackedStringArray()
		var bp: Dictionary = made["prof"]
		for k in bp:
			rows.append("%s %.0f" % [k, float(bp[k]) / 1000.0])
		print("[PERF] remake build %s: wall %.0f ms, main-thread work %.0f ms over %d slices (budget %d us) | %s | rows: %s | %s" % [
			Kit.theme, build_ms, float(work) / 1000.0, int(made["slices"]) + 1, budget_us, ", ".join(parts), ", ".join(rows), str((made["built"] as Dictionary).get("stats", {}))])
	building = false
	LastRun.step("dungeon: built")
	build_finished.emit()
	if not _next_level.is_empty():
		rebuild(_next_level)

# The builder's work, sliced: {"built": Builder.finish(), "prof", "slices"}. Nothing of it is in the world yet.
func _make_level(level: Dictionary, tree: SceneTree, prof: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_usec()          # the slice timer
	# the kit's theme (cathedral_kit.gd) is static: set it before every slice, another layer may have built between
	var theme: StringName = level.get("theme", Kit.THEME_CATHEDRAL)
	var look: Dictionary = level.get("look", {})   # the level's own palette (level_palette.gd)
	Kit.set_theme(theme, look)
	var pt := Time.get_ticks_usec()
	var st := Builder.build_state(level.get("cells", []), level.get("solidity", PackedByteArray()), int(level.get("seed", 0)), level.get("tall_cells", {}), Kit.Blood.lay(level.get("pieces", PackedInt32Array()), theme))
	_pending_root = st["root"]
	pt = _phase(prof, "state", pt)
	var slices := 0
	while not bool(st["done"]):
		Kit.set_theme(theme, look)
		Builder.step_rows(st, 1)
		if tree != null and Time.get_ticks_usec() - t0 > budget_us:
			pt = _phase(prof, "rows", pt)
			slices += 1
			t0 = Time.get_ticks_usec()
			await tree.process_frame
			pt = Time.get_ticks_usec()
	pt = _phase(prof, "rows", pt)
	Kit.set_theme(theme, look)
	var built: Dictionary = Builder.finish(st)
	pt = _phase(prof, "finish", pt)
	return {"built": built, "prof": st["prof"], "slices": slices}

# Puts a finished map into the world, with all that belongs to its stone: mist, lava's glow, furniture, set pieces.
func _stand(built: Dictionary, level: Dictionary) -> void:
	var theme: StringName = level.get("theme", Kit.THEME_CATHEDRAL)
	_cells = level.get("cells", [])
	_level_theme = level.get("theme", Kit.THEME_CATHEDRAL)
	level_root = built["root"]
	world.add_child(level_root)
	_pending_root = null
	doors = built["doors"]
	door_leaves = built["door_leaves"]
	walls = built["walls"]
	fade_cells = built.get("fade_cells", {})
	_cell_fade_bytes = PackedByteArray()
	_cell_fade_bytes.resize(GRID * GRID)
	Builder.set_cell_fades(_cell_fade_bytes)
	mismatches = (built.get("mismatches", []) as Array).size()
	_add_mist(theme)
	_add_lava_lights()
	_blocked = level.get("blocked", PackedByteArray())
	_place_furniture(built["furniture"])
	_place_wall_things(built["wall_things"])
	_place_masks(built["masks"])
	_dress_set_pieces(level.get("set_pieces", []), int(level.get("seed", 0)))
	_fade_stale = true   # the mask seen while building met no walls yet: read it again now they exist

var _rebuilding := false
var _next_level := {}               # the last map asked for while one is in the making

## The map changed while the hero stands in it: a lever, a book, a quest's walls that fall (plan item 118). The new one is built beside
## the old, which stays on the screen until then. Hero, monsters, objects and the engine's lights stay as they are.
func rebuild(level: Dictionary) -> void:
	if building or _rebuilding:
		_next_level = level
		return
	_rebuilding = true
	_next_level = {}
	var made: Dictionary = await _make_level(level, get_tree() if is_inside_tree() else null, {})
	_rebuilding = false
	if not _next_level.is_empty():       # it changed once more
		_pending_root.free()
		_pending_root = null
		rebuild(_next_level)
		return
	_clear_stand()
	_stand(made["built"], level)
	for id: int in _door_objs:
		_set_leaves(_door_objs[id]["cell"], float(_door_objs[id]["open"]))
	_quality = -1                        # take_quality(): the lamps' shadows, the mist, the still picture
	_lamps_changed = true
	objects_waiting = true               # some may have come out of the rock
	rebuilt.emit()

func _clear_stand() -> void:
	_set_still(false)
	_fade_now.clear()
	_fade_target.clear()
	for l: OmniLight3D in _lava_glows + (_flames_below(set_piece_root) if set_piece_root != null else [] as Array[OmniLight3D]):
		_torches.erase(l)
	var old: Array[Node] = [level_root, set_piece_root, world.find_child("Mist", false, false)]
	old.append_array(_lava_glows)
	for n in old:
		if n != null:
			world.remove_child(n)        # its name is free for the next one
			n.queue_free()
	set_piece_root = null
	_lava_glows.clear()
	lava_lights = 0

static func _phase(prof: Dictionary, key: String, t: int) -> int:
	var now := Time.get_ticks_usec()
	prof[key] = int(prof.get(key, 0)) + now - t
	return now

# The glow option's step (Options -> Engine HDR Glow), on the layer on screen.
func set_glow_level(level: int) -> void:
	if env != null:
		RemakeGlow.apply(env, level, GLOW_INTENSITY, GLOW_BLOOM)

func _build_environment(theme: StringName = Kit.THEME_CATHEDRAL) -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = HELL_AMBIENT_COLOR if theme == Kit.THEME_HELL else AMBIENT_COLOR
	env.ambient_light_energy = AMBIENT_ENERGY
	# Full PBR, always on: a dim cold sky that is never drawn (the background stays black) but gives every
	# metal and wet surface something real to reflect, as the approved style frame has it
	# (cathedral_style_frame.gd). Without it a full metal reads black, so the shaders painted a sky into
	# the albedo; with it they set METALLIC honestly and Godot's lights and this sky do the reflecting.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.10, 0.12, 0.16)
	sky_mat.sky_horizon_color = Color(0.12, 0.13, 0.16)
	sky_mat.ground_horizon_color = Color(0.06, 0.065, 0.08)
	sky_mat.ground_bottom_color = Color(0.03, 0.03, 0.04)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.volumetric_fog_enabled = false
	# the approved style frame's grade (cathedral_style_frame.gd)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 0.5
	env.ssao_intensity = 2.5
	RemakeGlow.apply(env, RemakeGlow.level, GLOW_INTENSITY, GLOW_BLOOM)
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.92
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.light_color = KEY_COLOR
	key_light.light_energy = KEY_ENERGY
	key_light.shadow_enabled = true
	key_light.shadow_blur = 1.5             # not light_angular_distance: that one searches the map for every pixel
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 140.0      # the camera sits RemakeProjection.CAMERA_DISTANCE (100) from its focus
	key_light.basis = Basis.looking_at(KEY_DIRECTION.normalized(), Vector3.UP)
	key_light.light_cull_mask &= ~MIST_LAYER
	world.add_child(key_light)
	figure_light = DirectionalLight3D.new()
	figure_light.name = "FigureLight"
	figure_light.light_color = FIGURE_LIGHT_COLOR
	figure_light.light_energy = FIGURE_LIGHT_ENERGY
	figure_light.shadow_enabled = true
	figure_light.shadow_caster_mask = QualityLevel.FIGURES
	figure_light.shadow_blur = 0.7
	figure_light.shadow_bias = 0.02              # Godot's own (0.1 and 2.0) cut a thin figure's shadow away
	figure_light.shadow_normal_bias = 0.3
	figure_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	figure_light.directional_shadow_max_distance = 140.0
	figure_light.basis = Basis.looking_at(FIGURE_LIGHT_DIRECTION.normalized(), Vector3.UP)
	world.add_child(figure_light)
	if not QualityLevel.phone:   # four samples more for each pixel: with Godot's own number the edge is a net of dots
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	_share_light()

# With the figures' light the others are weaker, without it as strong as they were.
func _share_light() -> void:
	var on: bool = QualityLevel.value(&"figure_light")
	figure_light.visible = on
	env.ambient_light_energy = BESIDE_IT["ambient"] if on else AMBIENT_ENERGY
	key_light.light_energy = BESIDE_IT["key"] if on else KEY_ENERGY
	if lantern != null:
		lantern.light_energy = BESIDE_IT["lantern"] if on else LANTERN_ENERGY
	var mist := world.get_node_or_null(^"Mist") as MeshInstance3D
	if mist != null:
		(mist.material_override as ShaderMaterial).set_shader_parameter("in_shadow", MIST_IN_SHADOW if on else 1.0)

func _build_lantern() -> void:
	lantern = OmniLight3D.new()
	lantern.name = "Lantern"
	lantern.light_color = LANTERN_COLOR
	lantern.light_specular = LANTERN_SPECULAR
	lantern.omni_attenuation = 1.1
	lantern.shadow_enabled = true
	lantern.shadow_blur = 1.5
	lantern.light_size = 0.12
	world.add_child(lantern)
	_share_light()
	_place_lantern(PackedByteArray())

# With the hero, as wide as the engine's own light radius; out where the engine says the hero stands in the dark.
func _place_lantern(light_grid: PackedByteArray) -> void:
	lantern.position = _hero_pos + LANTERN_OFFSET
	lantern.omni_range = clampf(lantern_radius * LANTERN_CELLS_PER_RADIUS, 2.0, 10.0)
	var c := Vector2i(floori(_hero_pos.x), floori(_hero_pos.z))
	if light_grid.size() == GRID * GRID and c.x >= 0 and c.y >= 0 and c.x < GRID and c.y < GRID:
		lantern.visible = light_grid[c.y * GRID + c.x] < LANTERN_DARK_LEVEL

# The sprite depth target: same world, same camera, no lighting extras; the quad overwrites every pixel with the
# packed depth. No shadow atlas, MSAA, FXAA or debanding, so the packed bytes reach the texture unchanged.
func _build_depth_target(size_px: Vector2i) -> void:
	depth_viewport = SubViewport.new()
	depth_viewport.name = "RemakeDepthViewport"
	depth_viewport.world_3d = viewport.find_world_3d()
	depth_viewport.size = depth_size(size_px, RenderQuality.is_mobile())
	depth_viewport.msaa_3d = Viewport.MSAA_DISABLED
	depth_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	depth_viewport.use_debanding = false
	depth_viewport.positional_shadow_atlas_size = 0
	depth_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(depth_viewport)
	depth_camera = Camera3D.new()
	depth_camera.name = "RemakeDepthCamera"
	var denv := Environment.new()
	denv.background_mode = Environment.BG_COLOR
	denv.background_color = Color(1, 1, 1)
	denv.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	denv.tonemap_exposure = 1.0
	denv.glow_enabled = false
	denv.ssao_enabled = false
	denv.adjustment_enabled = false
	denv.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	denv.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	depth_camera.environment = denv
	depth_camera.cull_mask &= ~(1 << (SetPieces.NO_DEPTH_LAYER - 1))   # big set-piece props never cut sprites
	depth_viewport.add_child(depth_camera)
	depth_camera.current = true
	var mat := ShaderMaterial.new()
	mat.shader = SH_DEPTH_PACK
	mat.render_priority = Material.RENDER_PRIORITY_MAX   # after every other transparent surface
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.name = "DepthPackQuad"
	mi.mesh = quad
	mi.material_override = mat
	mi.layers = 1 << (DEPTH_QUAD_LAYER - 1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0   # the vertex shader puts it over the whole screen
	mi.position = Vector3(0.0, 0.0, -1.0)
	depth_camera.add_child(mi)
	_sync_depth_camera()

func _sync_depth_camera() -> void:
	depth_camera.projection = camera.projection
	depth_camera.keep_aspect = camera.keep_aspect
	depth_camera.size = camera.size
	depth_camera.near = camera.near
	depth_camera.far = camera.far
	depth_camera.transform = camera.transform   # both parents (the world root, the depth viewport) sit at the origin

# Caves: the lava's own glow. One warm light per LAVA_LIGHT_STEP x LAVA_LIGHT_STEP block that holds lava, on the block's
# lava cell nearest its middle, at most LAVA_LIGHTS_MAX, no shadows; they pulse with the torch flicker.
const LAVA_LIGHT_STEP := 3
const LAVA_LIGHTS_MAX := 24
const LAVA_LIGHT_COLOR := Color(1.0, 0.38, 0.08)
const HELL_LAVA_LIGHT_COLOR := Color(1.0, 0.16, 0.08)   # the blood-red sea
const LAVA_LIGHT_ENERGY := 1.1   # 1.6 washed the rock around a stream in red, which the original leaves dark
const LAVA_LIGHT_RANGE := 3.5
var lava_lights := 0
var _lava_glows: Array[OmniLight3D] = []
func _add_lava_lights() -> void:
	if _cells.size() < GRID * GRID:
		return
	var blocks := {}
	for y in GRID:
		for x in GRID:
			if (_cells[y * GRID + x] as Dictionary).get("floor", &"") != &"lava":
				continue
			var b := Vector2i(x / LAVA_LIGHT_STEP, y / LAVA_LIGHT_STEP)
			var mid := Vector2(b) * LAVA_LIGHT_STEP + Vector2.ONE * (LAVA_LIGHT_STEP * 0.5)
			var d := Vector2(x + 0.5, y + 0.5).distance_to(mid)
			if not blocks.has(b) or d < float(blocks[b][1]):
				blocks[b] = [Vector2i(x, y), d]
	for b in blocks:
		if lava_lights >= LAVA_LIGHTS_MAX:
			break
		var c: Vector2i = blocks[b][0]
		var o := OmniLight3D.new()
		o.name = "LavaGlow"
		o.light_color = LAVA_LIGHT_COLOR if Kit.theme != Kit.THEME_HELL else HELL_LAVA_LIGHT_COLOR
		o.light_energy = LAVA_LIGHT_ENERGY
		o.omni_range = LAVA_LIGHT_RANGE
		o.shadow_enabled = false
		o.position = Vector3(c.x + 0.5, 0.45, c.y + 0.5)
		world.add_child(o)
		add_torch_light(o)
		_lava_glows.append(o)
		lava_lights += 1

# One mist plane over the whole map; over void and unlit cells the light map darkens it to nothing.
func _add_mist(theme: StringName = Kit.THEME_CATHEDRAL) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SH_MIST
	mat.set_shader_parameter("max_alpha", MIST_MAX_ALPHA)
	mat.set_shader_parameter("mist_energy", MIST_ENERGY)
	if theme == Kit.THEME_CATHEDRAL:
		mat.set_shader_parameter("blood_map", Kit.Blood.map())
	if theme in [Kit.THEME_CAVES, Kit.THEME_HELL, Kit.THEME_HIVE, Kit.THEME_CRYPT]:   # no floor mist (their approved frames)
		return
	if theme == Kit.THEME_CATACOMBS:   # dry dust, not damp mist (the approved Catacombs style frame)
		mat.set_shader_parameter("mist_color", CATACOMBS_DUST_COLOR)
		mat.set_shader_parameter("max_alpha", MIST_MAX_ALPHA * CATACOMBS_DUST_ALPHA)
	var plane := PlaneMesh.new()
	plane.size = Vector2(GRID, GRID)
	var mi := MeshInstance3D.new()
	mi.name = "Mist"
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(GRID * 0.5, MIST_Y, GRID * 0.5)
	mi.layers = MIST_LAYER
	mi.visible = mist_on and QualityLevel.value(&"mist")
	world.add_child(mi)
	_share_light()

## The resolution of the 3D picture as a part of the screen's (plan item 88: a phone has as many pixels as the PC, with a
## far smaller chip). The sprites' packed depth stays at full size: its bytes must not be blended.
func set_render_scale(s: float) -> void:
	RenderQuality.shared().hold(s)
	RenderQuality.fit(viewport)

# What the phone's quality level leaves out (quality_level.gd), when built and when it changes.
func take_quality() -> void:
	_quality = QualityLevel.current()
	RenderQuality.fit(viewport)
	QualityLevel.set_casters(key_light)
	_share_light()
	if lantern != null:
		lantern.shadow_enabled = QualityLevel.value(&"lamp_shadows")
	_pick_shadows()
	set_mist(mist_on)
	set_glow_level(RemakeGlow.level)
	_set_still(QualityLevel.value(&"still"))

var still: Node3D = null         # a phone's Low level: what never moves is drawn once and kept (still_picture.gd)
var _still_chunks := {}          # Vector2i -> Hell's merged walls there
var _lamps_changed := false      # one came or went: the still picture has their light in it
var _other_lamps: Array[OmniLight3D] = []   # that stand still and are no torches: the stairs' glow

func _set_still(on: bool) -> void:
	if on == (still != null):
		return
	if not on:
		world.remove_child(still)
		still.free()
		still = null
		return
	still = StillPicture.new()
	world.add_child(still)
	still.build([camera, depth_camera] as Array[Camera3D], env, key_light)
	var doors_: Dictionary = {}
	for cell: Vector2i in door_leaves:
		for leaf: Node3D in door_leaves[cell]:
			doors_[leaf] = true
	for top: Node3D in [level_root, set_piece_root]:
		if top != null:
			still.take(top, doors_)
	_other_lamps.clear()
	for l: OmniLight3D in world.find_children("*", "OmniLight3D", true, false):
		if l != lantern and not l in _torches and not [still, hero, monster_host, fx_host, item_host, rehearsal].any(func(n): return n != null and n.is_ancestor_of(l)):
			_other_lamps.append(l)
	_lamps_changed = true
	still.lantern(lantern)
	_still_chunks.clear()
	for cell: Vector2i in fade_cells:
		var at := cell / Builder.CHUNK
		if not _still_chunks.has(at):
			_still_chunks[at] = level_root.find_child("Struct_%d_%d" % [at.x, at.y], true, false)
	for cell: Vector2i in _fade_now:
		_leave_still(cell, _fade_now[cell])

# A wall that turns see-through is drawn live, and once it is (`f` 1) it goes into the second picture. Hell's walls have no mesh of
# their own: they stay live as long as they are see-through, with their whole chunk.
func _leave_still(cell: Vector2i, f: float) -> void:
	if still == null:
		return
	if walls.has(cell):
		for g: Node3D in walls[cell]:
			still.fade(g, f)
		return
	var at := cell / Builder.CHUNK
	var others := _fade_now.keys().any(func(c: Vector2i) -> bool: return c != cell and c / Builder.CHUNK == at)
	if _still_chunks.get(at) != null:
		still.set_out(_still_chunks[at], f > 0.0 or others)

func _update_still() -> void:
	var touched: Array[Rect2] = []
	for f: Node3D in [hero] + monster_host.figures.values() + monster_host.corpses.values():
		if f != null and f.is_visible_in_tree():
			var size: Vector2 = f.reach()
			touched.append(still.shadow_of(f.global_position, size.x, size.y).grow(STEP_AHEAD))
	for fx: Node in fx_host.effects.values() + (rehearsal.get_children() if rehearsal != null else []):
		var l: OmniLight3D = fx.get("light")
		if l != null and l.is_visible_in_tree():
			touched.append(still.light_of(l.global_position, l.omni_range).grow(STEP_AHEAD))
	still.update(Vector2(viewport.size), touched)
	if _lamps_changed:               # after it: a piece drawn in the last frame does not have them
		_lamps_changed = false
		still.lamps((_torches + _other_lamps).filter(func(l: Variant) -> bool: return is_instance_valid(l) and l.is_inside_tree() and not l.is_queued_for_deletion()))

const STEP_AHEAD := 0.15         # it is asked before the frame's own step

# Floor mist on or off, now and for the levels built after this one (Options -> Floor Mist).
func set_mist(on: bool) -> void:
	mist_on = on
	var mi := world.find_child("Mist", false, false) as Node3D if world != null else null
	if mi != null:
		mi.visible = on and QualityLevel.value(&"mist")

# ---------------------------------------------------------------------------------------------------------
# Torches

# Adds a warm OmniLight3D for every static engine light (type 1) not yet lit at its cell. The hero's own
# light (type 0) and missiles (type 2) are the light map's job. The engine only lists lights near the screen,
# so lights are kept once made; calling this again with a later list adds the newly seen ones.
func add_engine_lights(lights: Array) -> void:
	for l: Dictionary in lights:
		if int(l.get("type", -1)) == ENGINE_HERO_TYPE:
			lantern_radius = float(l.get("radius", lantern_radius))
			continue
		if int(l.get("type", -1)) != ENGINE_TORCH_TYPE:
			continue
		var cell := Vector2i(int(l.get("tile_x", -1)), int(l.get("tile_y", -1)))
		if cell.x < 0 or cell.y < 0 or _torch_cells.has(cell) or _near_flame_prop(cell):
			continue
		var o := OmniLight3D.new()
		o.name = "EngineTorch_%d_%d" % [cell.x, cell.y]
		o.light_color = Props.FLAME_COLOR
		o.light_energy = Props.FLAME_ENERGY
		o.omni_range = clampf(float(l.get("radius", TORCH_RANGE_MIN)), TORCH_RANGE_MIN, TORCH_RANGE_MAX)
		o.omni_attenuation = 1.0
		o.shadow_enabled = false
		o.position = Vector3(cell.x + 0.5, TORCH_HEIGHT, cell.y + 0.5)
		world.add_child(o)
		_torch_cells[cell] = o
		add_torch_light(o)

# Registers a torch light (an engine light above, or a torch prop's "Flame" from Task 13) for flicker and
# the nearest-to-the-hero shadow budget.
func add_torch_light(l: OmniLight3D) -> void:
	l.shadow_caster_mask &= ~ObjectStore.FLAME_HOLDER
	l.set_meta(&"base_energy", l.light_energy)
	l.set_meta(&"flicker_offset", float(_torches.size()) * 17.31)
	_torches.append(l)
	_lamps_changed = true

func torch_lights() -> Array[OmniLight3D]:
	return _torches

func _near_flame_prop(cell: Vector2i) -> bool:
	for id: int in _props:
		var e: Dictionary = _props[id]
		if e["flame"] != null:
			var c: Vector2i = e["cell"]
			if maxi(absi(c.x - cell.x), absi(c.y - cell.y)) <= TORCH_SKIP_CELLS:
				return true
	return false

# A torch prop arrived: drop the engine lights it would double.
func _drop_engine_lights_near(cell: Vector2i) -> void:
	for c: Vector2i in _torch_cells.keys():
		if maxi(absi(c.x - cell.x), absi(c.y - cell.y)) <= TORCH_SKIP_CELLS:
			var o: OmniLight3D = _torch_cells[c]
			_torch_cells.erase(c)
			_torches.erase(o)
			_lamps_changed = true
			o.queue_free()

func _flicker(delta: float) -> void:
	_t += delta
	if _noise == null:
		return   # the sliced build creates the noise at its end; torches can arrive (add_engine_lights) before that
	for l in _torches:
		var base: float = l.get_meta(&"base_energy", Props.FLAME_ENERGY)
		var off: float = l.get_meta(&"flicker_offset", 0.0)
		l.light_energy = base * (1.0 + FLICKER_DEPTH * _noise.get_noise_2d(_t * FLICKER_SPEED, off))
	if still != null:                  # all as one there
		still.flames = 1.0 + FLICKER_DEPTH * _noise.get_noise_2d(_t * FLICKER_SPEED, 0.0)

# Shadows only on the TORCH_SHADOWS lights nearest the hero, the lantern first (omni shadows are the expensive part).
func _pick_shadows() -> void:
	_shadow_clock = 0.0
	var order := _torches.filter(func(l: OmniLight3D) -> bool: return is_instance_valid(l) and l.is_inside_tree())
	var hp := _hero_pos
	order.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
		return a.global_position.distance_squared_to(hp) < b.global_position.distance_squared_to(hp))
	var most := (PHONE_TORCH_SHADOWS if RenderQuality.is_mobile() else TORCH_SHADOWS) - (1 if lantern != null and lantern.visible else 0)
	for i in order.size():
		(order[i] as OmniLight3D).shadow_enabled = i < most and QualityLevel.value(&"lamp_shadows")

# ---------------------------------------------------------------------------------------------------------
# Objects (Task 13)

# objects: get_active_objects() dictionaries (id, type, tile_x, tile_y, is_open, is_broken, anim_frame). Spawns a prop
# per mapped object (Objects.BY_TYPE), swings the door leaves at a door's cell, applies state changes (animated), and
# removes what is no longer listed. Door objects are drawn only where the builder made a leaf at their cell.
## `cover`: where a wall may hide something (Silhouette.cover_of()).
func update_objects(objects: Array, cover := PackedByteArray()) -> void:
	if _object_root == null:
		return
	if cover != _object_cover:
		_object_cover = cover
		for id: int in _props:
			_shape_thing(_props[id])
	var seen := {}
	_buried.clear()
	var spawns := 0
	objects_waiting = false
	for obj: Dictionary in objects:
		var id := int(obj.get("id", -1))
		var look := Objects.look_of(obj)
		if id < 0 or look.is_empty():
			continue
		var cell := Vector2i(int(obj.get("tile_x", -1)), int(obj.get("tile_y", -1)))
		var state: int = look["state"]
		var kind: StringName = look["kind"]
		if kind == &"door":
			if not door_leaves.has(cell):
				continue
			seen[id] = true
			var d: Dictionary = _door_objs.get(id, {})
			if d.is_empty():
				d = {"cell": cell, "open": float(state), "target": float(state)}
				_door_objs[id] = d
				_set_leaves(cell, float(state))
			d["target"] = float(state)
			continue
		if _in_rock(cell):
			_buried.append(id)
			continue
		seen[id] = true
		if _props.has(id) and _props[id]["kind"] == kind:
			var e: Dictionary = _props[id]
			if bool(obj.get("selectable", false)) != e["use"]:
				e["use"] = not e["use"]
				_shape_thing(e)
			if int(e["state"]) != state:
				if BREAKS.has(kind) and state == 1:
					_break(int(obj["type"]), kind, (e["node"] as Node3D).position)
				e["from"] = int(e["state"]) if float(e["t"]) >= 1.0 else int(e["from"])
				e["state"] = state
				e["t"] = 0.0
				Props.apply_state(e["node"], e["kind"], state)
				_pose_nodes(e["node"], int(e["from"]), state, 0.0)
			continue
		if spawns >= MAX_SPAWNS_PER_UPDATE:
			objects_waiting = true
			continue
		spawns += 1
		_drop_prop(id)      # another picture made it another object (the magic circles)
		var node := Props.build(kind, id, state)
		if node == null:
			continue
		node.name = "Obj_%d" % id
		var at := Objects.place_of(kind, float(look["turn"]), cell, _is_wall, Kit.WALL_THICKNESS)
		node.position = Vector3(at.x, 0.0, at.y)
		node.rotation.y = deg_to_rad(float(look["turn"]))
		if Props.WALL_KINDS.has(kind) and _wall_edge(cell) == &"nw":
			node.rotation.y = deg_to_rad(90.0)
		_object_root.add_child(node)
		var flame := node.find_child("Flame", true, false) as OmniLight3D
		if flame != null:
			add_torch_light(flame)
			_drop_engine_lights_near(cell)
		_props[id] = {"node": node, "kind": kind, "state": state, "from": state, "t": 1.0, "cell": cell, "flame": flame, "use": bool(obj.get("selectable", false))}
		_shape_thing(_props[id])
	for id: int in _props.keys():
		if not seen.has(id):
			_drop_prop(id)
	for id: int in _door_objs.keys():
		if not seen.has(id):
			_door_objs.erase(id)

const CheckpointStone = preload("res://scripts/remake/objects/checkpoint_stone.gd")
var checkpoint_stone: Node3D = null
func update_checkpoint(checkpoint: Dictionary, cover: PackedByteArray, delta: float) -> void:
	if world != null and not building:
		checkpoint_stone = CheckpointStone.keep(checkpoint_stone, checkpoint, world, cover, delta)

# Behind a wall a chest, a barrel, a book shows through it in grey (owner, 2026-12-30) as long as the engine lets the hero use it.
var _object_cover := PackedByteArray()
func _shape_thing(e: Dictionary) -> void:
	if NOTHING_IN_IT.has(e["kind"]):
		return
	var on: bool = e["use"] and _object_cover.size() == GRID * GRID and Silhouette.may_hide(e["cell"], _object_cover)
	if on == bool(e.get("shape", false)):
		return
	e["shape"] = on
	for mi: MeshInstance3D in (e["node"] as Node).find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = Silhouette.of(Silhouette.THING) if on else null

# Where the map has nothing yet but rock: a room behind a wall that a lever opens. The original leaves what is in it black on black.
var _buried := PackedInt32Array()
func _in_rock(cell: Vector2i) -> bool:
	var i := cell.y * GRID + cell.x
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID or i >= _cells.size():
		return false
	var c: Dictionary = _cells[i]
	return c.get("floor", &"void") == &"void" and String(c.get("nw", "")) == "" and String(c.get("ne", "")) == "" \
		and not (bool(c.get("column", false)) or bool(c.get("cap", false)) or c.has("stair_part") or c.has("spiral") or c.has("stands"))

# What breaks before our eyes flies apart, and what was full of fire bursts into it (plan item 116).
func _break(type: int, kind: StringName, at: Vector3) -> void:
	if fx_host == null:
		return
	fx_host.call("play", BREAKS[kind], at)
	if type in Objects.EXPLOSIVE:
		fx_host.call("play", FxHost.MissileFx.GFX_POWDER_BLAST, at)

func _drop_prop(id: int) -> void:
	if not _props.has(id):
		return
	var e: Dictionary = _props[id]
	if e["flame"] != null:
		_torches.erase(e["flame"])
		_lamps_changed = true
	(e["node"] as Node3D).queue_free()
	_props.erase(id)

# What stands in the level's own pieces and is no object of the engine (cathedral_tiles.gd "stands"): the closed sarcophagi and the
# king's tomb in the Skeleton King's lair. It never changes, so it goes to the set pieces: the still picture takes them.
func _place_furniture(furniture: Dictionary) -> void:
	if furniture.is_empty():
		return
	_make_set_piece_root()
	for cell: Vector2i in furniture:
		var node := Props.build(furniture[cell][0], hash(cell))
		if node == null:
			continue
		var at: Vector2 = furniture[cell][1]
		node.position = Vector3(cell.x + at.x, 0.0, cell.y + at.y)
		set_piece_root.add_child(node, true)

# What stands in a wall's niche or hangs on it (cathedral_tiles.gd "wall_thing"): in the middle of the arch, which is where the wall's
# first cell ends. It belongs to that cell's wall and turns see-through with it.
# From there, along the wall and out of it: a slab on the arch's stone, a scaffold on the floor a step before the wall (over the cells it
# blocks, piece_structure.gd THINGS), all others a little before the niche.
const WALL_THING_AT := {&"burial_slabs": Vector2(0.0, 0.18), &"scaffold": Vector2(0.6, 1.3), &"broken_scaffold": Vector2(0.6, 1.3),
	&"tapestry": Vector2(0.0, 0.34), &"dead_torch": Vector2(0.0, 0.24), &"wall_breach": Vector2(0.0, 0.215), &"shoring": Vector2(0.0, 0.36), &"throne_demon": Vector2(0.0, 0.95),
	&"winged_demon": Vector2(0.0, 0.74), &"winged_demon_left": Vector2(0.0, 0.74)}
func _place_wall_things(things: Dictionary) -> void:
	if things.is_empty():
		return
	_make_set_piece_root()
	for cell: Vector2i in things:
		var kind: StringName = things[cell][0]
		var node := Props.build(kind, hash(cell))
		if node == null:
			continue
		var at: Vector2 = WALL_THING_AT.get(kind, Vector2(0.0, 0.40))
		var ne: bool = things[cell][1] == &"ne"
		node.position = Vector3(cell.x, 0.0, cell.y) + (Vector3(1.0 + at.x, 0.0, at.y) if ne else Vector3(at.y, 0.0, 1.0 + at.x))
		node.rotation.y = 0.0 if ne else PI * 0.5
		set_piece_root.add_child(node, true)
		if walls.has(cell):
			(walls[cell] as Array).append_array(node.find_children("*", "MeshInstance3D", true, false))

# The demon's masks in the middle of the Crypt's bays (item 151).
const MASK_AT := Vector2(2.08, 0.38)          # over the floor, before the edge
func _place_masks(masks: Array) -> void:
	for m: Array in masks:
		_make_set_piece_root()
		var node := Props.build(&"crypt_mask", 0)
		if node == null:
			return
		var cell: Vector2i = m[0]
		var ne: bool = m[1] == &"ne"
		node.position = Vector3(cell.x, MASK_AT.x, cell.y) + (Vector3(1.0, 0.0, MASK_AT.y) if ne else Vector3(MASK_AT.y, 0.0, 1.0))
		node.rotation.y = 0.0 if ne else PI * 0.5
		set_piece_root.add_child(node, true)
		if walls.has(cell):
			(walls[cell] as Array).append_array(node.find_children("*", "MeshInstance3D", true, false))

func _make_set_piece_root() -> void:
	if set_piece_root == null:
		set_piece_root = Node3D.new()
		set_piece_root.name = "SetPieces"
		world.add_child(set_piece_root)

# Set pieces (Tasks 14-15): static dressing for the Butcher's room and the way down to the Skeleton King's tomb. Each entry is
# {"kind": &"butcher"|&"tomb", "origin": top-left megatile, "size": size in megatiles}; the view locates them once per
# level build. Their candle flames join the torch list.
func _dress_set_pieces(pieces: Array, level_seed: int) -> void:
	if pieces.is_empty():
		return
	_make_set_piece_root()
	for sp: Dictionary in pieces:
		var kind: StringName = sp.get("kind", &"")
		var mega: Vector2i = sp.get("origin", Vector2i(-1, -1))
		var size_m: Vector2i = sp.get("size", Vector2i(6, 6))
		if mega.x < 0:
			continue
		var origin := SetPieces.cell_origin(mega)
		var size_c := size_m * 2
		if kind == &"butcher":
			SetPieces.dress_butcher(set_piece_root, origin, level_seed, size_c, _cells)
		elif kind == &"tomb":
			SetPieces.dress_tomb(set_piece_root, origin, _cells)
		elif SetPieces.RECIPES.has(kind):
			SetPieces.dress_recipe(set_piece_root, kind, origin, level_seed, size_c, _cells, _blocked)
	for l in _flames_below(set_piece_root):
		add_torch_light(l)

static func _flames_below(n: Node) -> Array[OmniLight3D]:
	var out: Array[OmniLight3D] = []
	for c in n.get_children():
		var o := c as OmniLight3D
		if o != null:
			out.append(o)
		out.append_array(_flames_below(c))
	return out

# The back edge a wall-mounted prop sits on: NE if the cell has a wall there, else NW, else NE.
func _is_wall(cell: Vector2i, edge: StringName) -> bool:
	var idx := cell.y * GRID + cell.x
	return idx >= 0 and idx < _cells.size() and (_cells[idx] as Dictionary).get(edge, &"") in [&"wall", &"wall_tall"]

func _wall_edge(cell: Vector2i) -> StringName:
	var idx := cell.y * GRID + cell.x
	if idx < 0 or idx >= _cells.size():
		return &"ne"
	var c: Dictionary = _cells[idx]
	for key in [&"ne", &"nw"]:
		var w: StringName = c.get(key, &"")
		if w == &"wall" or w == &"wall_tall":
			return key
	return &"ne"

func _set_leaves(cell: Vector2i, t: float) -> void:
	for leaf: Node3D in (door_leaves.get(cell, []) as Array):
		Kit.set_door_open(leaf, t)

# Moves the animated props and doors on by delta seconds.
func advance_objects(delta: float) -> void:
	for id: int in _door_objs:
		var d: Dictionary = _door_objs[id]
		var now: float = d["open"]
		var target: float = d["target"]
		if now != target:
			now = move_toward(now, target, delta / OBJECT_ANIM_TIME)
			d["open"] = now
			_set_leaves(d["cell"], now)
	for id: int in _props:
		var e: Dictionary = _props[id]
		var t: float = e["t"]
		if t >= 1.0:
			continue
		t = minf(t + delta / OBJECT_ANIM_TIME, 1.0)
		e["t"] = t
		if t >= 1.0:
			Props.apply_state(e["node"], e["kind"], int(e["state"]))
		else:
			_pose_nodes(e["node"], int(e["from"]), int(e["state"]), t)

# Blends every META_POSES part between its pose in state `a` and in state `b`.
func _pose_nodes(n: Node, a: int, b: int, w: float) -> void:
	for c in n.get_children():
		if c is Node3D:
			var c3: Node3D = c
			if c3.has_meta(Props.META_POSES):
				var poses: Array = c3.get_meta(Props.META_POSES)
				var xa: Transform3D = poses[mini(a, poses.size() - 1)]
				var xb: Transform3D = poses[mini(b, poses.size() - 1)]
				c3.transform = xa.interpolate_with(xb, w)
		_pose_nodes(c, a, b, w)

# The engine's monsters this frame (RemakeMonsterHost.update); a monster the host does not draw stays 2D.
func update_monsters(delta: float, monsters: Array) -> void:
	if monster_host != null and not building:
		monster_host.set("focus", _hero_pos)
		monster_host.set("camera", camera)
		if _crowd_n < 0:
			_crowd_n = AtlasCrowd.count_from_env()
		if _crowd_n > 0:   # dev-only perf run (plan item 1): REMAKE_CROWD stand-ins, never in a normal game
			if _crowd_types.is_empty():
				for t in CROWD_TYPES:
					if MonsterHost.drawable(t):
						_crowd_types.append(t)
			_crowd_t += delta
			monsters = monsters + AtlasCrowd.monster_stand_ins(_crowd_n, _hero_pos, _crowd_t, _crowd_types)
		monster_host.call("update", delta, monsters)

const AtlasCrowd = preload("res://scripts/remake/character/remake_atlas_crowd.gd")
const CROWD_TYPES := [0, 1, 4, 12, 8, 20, 24, 16, 29, 34, 42, 38, 2, 5, 9, 50, 55, 60, 65, 70, 75, 80, 85, 90, 95, 100]
static var _crowd_n := -1
var _crowd_types: Array = []
var _crowd_t := 0.0

var rehearsal: Node3D = null
var rehearsed := false
var _rehearsal_left := Rehearsal.FRAMES

## Once per frame while the Loading screen covers the built level: draws what a fight brings on (fx_rehearsal.gd). False
## as soon as that is over.
func rehearse() -> bool:
	if world == null or building:
		return true
	if _rehearsal_left <= 0 and still != null and not (still.whole and still.veils_whole):
		return true   # its first pieces come under the Loading screen too
	if _rehearsal_left <= 0:
		end_rehearsal()
		rehearsed = true
		return false
	if rehearsal == null:
		rehearsal = Rehearsal.new(_hero_pos)
		world.add_child(rehearsal)
	_rehearsal_left -= 1
	return true

## Clears the stage, also when the Loading screen goes before the rehearsal is over.
func end_rehearsal() -> void:
	if rehearsal != null:
		rehearsal.free()
		rehearsal = null

# The engine's missiles this frame (RemakeFxHost.update); a graphic without an effect stays 2D.
func update_missiles(delta: float, missiles: Array) -> void:
	if fx_host != null and not building:
		fx_host.set("focus", _hero_pos)
		fx_host.set("camera", camera)
		fx_host.call("update", delta, missiles)

func drawn_missile_ids() -> PackedInt32Array:
	if fx_host == null or building:
		return PackedInt32Array()
	return fx_host.call("drawn_ids")

# Plan items 74, 93: the engine's floor items this frame (item_host.gd update()).
func update_items(items: Array, cover := PackedByteArray()) -> void:
	if item_host != null and not building:
		item_host.call("update", items, cover)

## The graphic is drawn in 3D here; else the view shows its 2D sprite.
func draws_item(icurs: int) -> bool:
	return item_host != null and not building and ItemHost.draws(icurs)

func drawn_item_ids() -> PackedInt32Array:
	if item_host == null or building:
		return PackedInt32Array()
	return item_host.call("drawn_ids")

# The engine's corpses (get_active_corpses); the host draws the ones whose family it knows.
func update_corpses(list: Array) -> void:
	if monster_host != null and not building:
		monster_host.set("focus", _hero_pos)
		monster_host.set("camera", camera)
		monster_host.call("update_corpses", list)

func drawn_corpse_cells() -> Array:
	if monster_host == null or building:
		return []
	return monster_host.call("drawn_corpse_cells")

# Ids of the engine monsters this layer draws; the view hides their 2D nodes.
func drawn_monster_ids() -> PackedInt32Array:
	if monster_host == null or building:
		return PackedInt32Array()
	return monster_host.call("drawn_ids")

# The cell structure this layer was built from (plan item 47: the view compares a fresh grid's door edges with it).
func built_cells() -> Array:
	return _cells

# Ids of the engine objects this layer draws; the view hides their 2D sprites.
func drawn_object_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	for id: int in _props:
		out.append(id)
	for id: int in _door_objs:
		out.append(id)
	out.append_array(_buried)
	return out

# ---------------------------------------------------------------------------------------------------------
# Per frame

# hero_state: {"pos_x", "pos_y"} (or {"world": Vector3}), "dir" (engine Direction), "moving", "visible".
# light_grid: get_dungeon_light_grid (112 x 112 dLight); trans_mask: get_dungeon_trans_mask (112 x 112).
func update(delta: float, cam2d_pos: Vector2, zoom: float, view_px: Vector2i, hero_state: Dictionary,
		light_grid: PackedByteArray, trans_mask: PackedByteArray) -> void:
	if viewport == null:
		return
	if view_px.x > 0 and view_px.y > 0:
		_view_px = view_px
	if viewport.size != RenderQuality.picture_px(_view_px):
		viewport.size = RenderQuality.picture_px(_view_px)
	if not building:
		RenderQuality.follow(viewport, delta)
	if not building and _quality != QualityLevel.current():
		take_quality()
	RemakeProjection.sync_camera_to_2d(camera, _view_px, zoom, cam2d_pos)
	var depth_px := depth_size(_view_px, RenderQuality.is_mobile())
	if depth_viewport.size != depth_px:
		depth_viewport.size = depth_px
	_sync_depth_camera()
	if still != null:
		_update_still()
	var pos: Vector3
	if hero_state.has("world"):
		pos = hero_state["world"]
	else:
		pos = RemakeProjection.hero_world(float(hero_state.get("pos_x", 0.0)), float(hero_state.get("pos_y", 0.0)))
	_hero_pos = pos
	if hero != null:
		hero.visible = bool(hero_state.get("visible", true))
		if hero.has_method("drive"):
			# a RemakeCharacter (every class): the engine state dict, like the Town layer
			hero_state["world"] = pos
			hero_state["town"] = false
			hero.call("drive", delta, hero_state)
		else:
			hero.position = pos
	_upload_light_map(light_grid)
	_place_lantern(light_grid)
	_update_fade(delta, trans_mask)
	advance_objects(delta)
	_flicker(delta)
	_shadow_clock += delta
	if _shadow_clock >= SHADOW_PICK_INTERVAL:
		_pick_shadows()

func _upload_light_map(light_grid: PackedByteArray) -> void:
	if light_grid.size() != GRID * GRID:
		return
	var h := hash(light_grid)
	if _light_hash_valid and h == _light_hash:
		return
	_light_hash = h
	_light_hash_valid = true
	_light_img.set_data(GRID, GRID, false, Image.FORMAT_R8, light_grid)
	_light_tex.update(_light_img)
	light_uploads += 1

func light_texture() -> ImageTexture:
	return _light_tex

# ---------------------------------------------------------------------------------------------------------
# Wall fade

# The blend_mix twin of the opaque stone shader, built once from the same source (REMAKE_STONE_FADE turns on
# its ALPHA line).
static func stone_fade_shader() -> Shader:
	if _stone_fade_shader == null:
		var s := Shader.new()
		s.code = Kit.SH_STONE.code.replace("shader_type spatial;",
			"shader_type spatial;\nrender_mode blend_mix, depth_draw_opaque;\n#define REMAKE_STONE_FADE")
		_stone_fade_shader = s
	return _stone_fade_shader

static func _fade_twin(opaque: ShaderMaterial) -> ShaderMaterial:
	if _fade_twins.has(opaque):
		var hit: ShaderMaterial = _fade_twins[opaque]
		return hit
	var twin := opaque.duplicate() as ShaderMaterial
	twin.shader = stone_fade_shader()
	for p in opaque.shader.get_shader_uniform_list():
		var pname: String = (p as Dictionary).get("name", "")
		twin.set_shader_parameter(pname, opaque.get_shader_parameter(pname))
	twin.set_shader_parameter("fade_alpha", FADE_ALPHA)
	_fade_twins[opaque] = twin
	return twin

func _update_fade(delta: float, trans_mask: PackedByteArray) -> void:
	# update() runs during the sliced build too (item 76): the mask is often the same for the whole level, so a hash
	# taken while `walls` was still empty used to latch, and nothing faded until the mask changed
	if building:
		return
	var th := hash(trans_mask)
	if th != _trans_hash or _fade_stale:
		_trans_hash = th
		_fade_stale = false
		_fade_target.clear()
		if trans_mask.size() >= GRID * GRID:
			for cell: Vector2i in walls:
				if trans_mask[cell.y * GRID + cell.x] != 0 and not _is_column_cell(cell):
					_fade_target[cell] = 1.0
			for cell: Vector2i in fade_cells:
				if (trans_mask[cell.y * GRID + cell.x] != 0 or _between_fading(trans_mask, cell)) and not _is_column_cell(cell):
					_fade_target[cell] = 1.0
		for cell in _fade_target:
			if not _fade_now.has(cell):
				_fade_now[cell] = 0.0
	var step := delta / FADE_TIME
	var map_dirty := false
	for cell: Vector2i in _fade_now.keys():
		var before: float = _fade_now[cell]
		var f := move_toward(before, float(_fade_target.get(cell, 0.0)), step)
		if f == before and f >= 1.0:
			continue             # it stays see-through: nothing to say to the renderer, for a hundred walls a frame
		if (before <= 0.0) != (f <= 0.0) or (before >= 1.0) != (f >= 1.0):
			_leave_still(cell, f)
		if walls.has(cell):
			for mi: MeshInstance3D in walls[cell]:
				if before <= 0.0 and f > 0.0:
					_set_fading(mi, true)
				mi.set_instance_shader_parameter("fade", f)
				if f <= 0.0:
					_set_fading(mi, false)
		elif _cell_fade_bytes.size() == GRID * GRID:
			var b := int(round(f * 255.0))
			if _cell_fade_bytes[cell.y * GRID + cell.x] != b:
				_cell_fade_bytes[cell.y * GRID + cell.x] = b
				map_dirty = true
		if f <= 0.0:
			_fade_now.erase(cell)
		else:
			_fade_now[cell] = f
	if map_dirty:
		Builder.set_cell_fades(_cell_fade_bytes)

# A wall cell with a see-through cell on both sides along its run: the engine marks only some pieces of a Hell run, and
# the opaque ones between them stood out as dark stripes (item 92).
static func _between_fading(mask: PackedByteArray, c: Vector2i) -> bool:
	if c.x < 1 or c.y < 1 or c.x >= GRID - 1 or c.y >= GRID - 1:
		return false
	var i := c.y * GRID + c.x
	return (mask[i - 1] != 0 and mask[i + 1] != 0) or (mask[i - GRID] != 0 and mask[i + GRID] != 0)

# The current fade of a cell's walls (0 opaque .. 1 faded), Cathedral cell meshes and Hell chunks alike.
func cell_fade(cell: Vector2i) -> float:
	return float(_fade_now.get(cell, 0.0))

# Columns never fade (the 2D view's is_piece_pillar rule); a cell holding a column keeps all its stone.
func _is_column_cell(cell: Vector2i) -> bool:
	var idx := cell.y * GRID + cell.x
	if idx >= _cells.size():
		return false
	var c: Dictionary = _cells[idx]
	return bool(c.get("column", false))

static func _set_fading(mi: MeshInstance3D, on: bool) -> void:
	if mi.material_override != null:                  # a model in the wall's niche
		mi.material_override = ObjectStore.fading_material(FADE_ALPHA) if on else ObjectStore.material()
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s) as ShaderMaterial
		if m == null or m.shader != Kit.SH_STONE:
			continue
		mi.set_surface_override_material(s, _fade_twin(m) if on else null)

# ---------------------------------------------------------------------------------------------------------
# Hero, gamma, depth, lifetime

## The cells whose wall hides nobody: a fence's rails with air between them, and in the Caves the gate in it.
func see_through() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in _cells.size():
		var c: Dictionary = _cells[i]
		if c.has("rail") or (_level_theme == Kit.THEME_CAVES and (c.get("nw", &"") == &"door" or c.get("ne", &"") == &"door")):
			out.append(Vector2i(i % GRID, i / GRID))
	return out


# Adds `node` as the hero, replacing the current one; the old hero is freed only if this layer created it.
func set_hero_node(node: Node3D) -> void:
	if node == hero:
		return
	if hero != null and is_instance_valid(hero):
		if _owns_hero:
			hero.queue_free()
		if hero.get_parent() != null:
			hero.get_parent().remove_child(hero)
	hero = node
	_owns_hero = false
	if node != null and world != null:
		world.add_child(node)
		_apply_xray(node)
		_hero_covered = true

## Whether a wall may hide the hero. His shape reads the picture's depth, which costs a phone something: only then he has it.
func set_hero_covered(on: bool) -> void:
	if on == _hero_covered:
		return
	_hero_covered = on
	if hero != null and hero.has_method("set_xray_pass"):
		hero.call("set_xray_pass", Silhouette.of(Silhouette.OWN) if on else null)


func _apply_xray(body: Node) -> void:
	var xr := Silhouette.of(Silhouette.OWN)
	if body.has_method("set_xray_pass"):
		body.call("set_xray_pass", xr)         # also covers parts built later (gear changes)
		return
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		var m: Material = (mi as MeshInstance3D).material_override
		if m != null and m.next_pass == null:
			m.next_pass = xr

# Rule #4: the engine's palette gamma curve, applied once to the composited Remake image.
func set_palette_gamma(exponent: float) -> void:
	if display_mat:
		display_mat.set_shader_parameter("gamma_exponent", exponent)

# Plan item 88: a phone works the depth out for every fourth pixel only; the sprites read the nearest one.
static func depth_size(size_px: Vector2i, mobile: bool) -> Vector2i:
	return (size_px + Vector2i.ONE) / 2 if mobile else size_px

# The game view says every frame whether a 2D sprite on the screen reads the depth. Set before the frame is drawn, so
# the picture is there in the frame that needs it.
func set_depth_wanted(wanted: bool) -> void:
	if depth_viewport != null:
		depth_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if wanted else SubViewport.UPDATE_DISABLED

# The packed view-depth target the 2D sprites are cut by (remake_depth_cut.gdshaderinc).
func depth_texture() -> Texture2D:
	return depth_viewport.get_texture() if depth_viewport != null else null

# The camera's basis z (towards the camera); fixed from build() on, only the position follows the 2D view.
func camera_basis_z() -> Vector3:
	return camera.transform.basis.z

# The camera-space depth of a sprite's foot point: its distance in front of the camera along the view direction.
# remake_depth_cut.gdshaderinc compares the same quantity, measured from the world origin on both sides.
static func sprite_plane_depth(foot_world: Vector3, cam_xf: Transform3D) -> float:
	return (foot_world - cam_xf.origin).dot(-cam_xf.basis.z)

static func _set_light_map_enabled(v: float) -> void:
	RenderingServer.global_shader_parameter_set("remake_light_map_enabled", v)
	light_map_enabled_set = v

func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	if _pending_root != null and is_instance_valid(_pending_root) and not _pending_root.is_inside_tree():
		_pending_root.free()
		_pending_root = null
	# A layer freed without dispose() (quit: the scene tree frees it with its parent) must not leave its light map in
	# Engine's metadata or the shared monster / gold materials: Engine outlives the RenderingServer, so the texture
	# was freed after it and leaked at exit ("~ImageTexture: RenderingServer is null", a DummyTexture RID).
	if _light_tex != null:
		if Engine.has_meta(&"remake_light_map") and Engine.get_meta(&"remake_light_map") == _light_tex:
			Engine.remove_meta(&"remake_light_map")
		if MonsterFigure._light_map == _light_tex:
			MonsterFigure.set_light_map(null)
		if GoldPile._light_map == _light_tex:
			GoldPile.set_light_map(null)

# A layer freed without dispose() (its parent was freed) still switches the crypt shaders off, unless a newer
# layer has taken the flag over.
func _exit_tree() -> void:
	if _light_owner_id == get_instance_id():
		_light_owner_id = 0
		_set_light_map_enabled(0.0)

func dispose() -> void:
	if monster_host != null and is_instance_valid(monster_host):
		monster_host.call("clear")
	if fx_host != null and is_instance_valid(fx_host):
		fx_host.call("clear")
	if item_host != null and is_instance_valid(item_host):
		item_host.call("clear")
	MonsterFigure.set_light_map(null)
	GoldPile.set_light_map(null)
	if _light_owner_id == get_instance_id() or _light_owner_id == 0:
		_light_owner_id = 0
		_set_light_map_enabled(0.0)
		if Engine.has_meta(&"remake_light_map"):
			Engine.remove_meta(&"remake_light_map")
	# a caller's hero node outlives the layer
	if hero != null and is_instance_valid(hero) and not _owns_hero and hero.get_parent() != null:
		hero.get_parent().remove_child(hero)
	queue_free()
