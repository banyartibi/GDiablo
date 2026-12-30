class_name RemakeTownLayer
extends Node

# Remake Town as a live 3D layer (plan 2026-12-03-remake-p1-town-playable.md, Task 5): a SubViewport with
# its own 3D world (class-map ground, generated houses, fences, props, trees, the live hero (a RemakeCharacter), sun, mist)
# seen through a camera synced to the game view's Camera2D, shown on a CanvasLayer behind the
# 2D world. Town NPCs, items and labels stay 2D on top. The engine decides everything; this only draws.

const QualityLevel = preload("res://scripts/platform/quality_level.gd")
const LastRun = preload("res://scripts/platform/last_run.gd")
const RenderQuality = preload("res://scripts/platform/render_quality.gd")
const RemakeCottageGenerator = preload("res://scripts/remake/procgen/cottage_generator.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const RemakeGround = preload("res://scripts/remake/remake_ground.gd")
const RemakeHouseGenerator = preload("res://scripts/remake/procgen/house_generator.gd")
const RemakeTreeGenerator = preload("res://scripts/remake/procgen/tree_generator.gd")
const RemakeFenceGenerator = preload("res://scripts/remake/procgen/fence_generator.gd")
const Scatter = preload("res://scripts/remake/town/scatter.gd")
const RemakePropGenerator = preload("res://scripts/remake/procgen/prop_generator.gd")
const RemakeGroundCover = preload("res://scripts/remake/town/ground_cover.gd")
const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const RemakeDayNight = preload("res://scripts/remake/town/day_night.gd")
const RemakeFountainGenerator = preload("res://scripts/remake/procgen/fountain_generator.gd")
const RemakeTownsfolk = preload("res://scripts/remake/town/townsfolk.gd")
const RemakeChurchGenerator = preload("res://scripts/remake/procgen/church_generator.gd")
const RemakeEntranceGenerator = preload("res://scripts/remake/procgen/entrance_generator.gd")
const FxHost = preload("res://scripts/remake/fx/fx_host.gd")
const ItemHost = preload("res://scripts/remake/items/item_host.gd")
const RemakeGlow = preload("res://scripts/remake/remake_glow.gd")
const Silhouette = preload("res://scripts/remake/silhouette.gd")
const NAME_FONT := preload("res://assets/fonts/Cinzel.ttf")
const DISPLAY_SHADER := preload("res://shaders/remake/remake_layer_display.gdshader")

# Plan item 2: the town build is seconds of generator calls; in a live tree it is sliced into
# BUILD_BUDGET_US steps so level entry and G never freeze the frame for seconds. Outside a tree
# (no frames to yield to) the build runs straight through, as before.
const BUILD_BUDGET_US := 8000
## Plan item 60: the slice budget in use; the view raises it while the Loading screen covers the build.
var budget_us := BUILD_BUDGET_US

var building := false
var build_ms := 0.0
signal build_finished

const MAP := Vector2i(112, 112)
const GROUND_COVER_SEED := 92
const START_TIME := 0.32        # the game opens on a misty morning
const WINDOW_LIGHT_SCALE := 0.5
const GLOW_INTENSITY := 0.45    # at the glow option's 1x (remake_glow.gd)
const GLOW_BLOOM := 0.05

var viewport: SubViewport
var _quality := -1                 # the level the picture is at (take_quality())
var world: Node3D
var fx_host: Node3D = null   # plan item 64: the engine's missiles in Town (the Town Portal) as 3D effects
var item_host: Node3D = null  # plan item 74: the engine's floor gold as 3D coin piles
var _hero_pos := Vector3.ZERO
var camera: Camera3D
var hero: Node3D
## True when the host supplies the hero (set_hero_node) before the first update(): build() then makes none.
var external_hero := false
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var canvas: CanvasLayer
var display: TextureRect
var display_mat: ShaderMaterial
var time01 := START_TIME
var fixed_time := -1.0
var npc_nodes := {}             # engine monster id -> live townsfolk body
var names := {}                 # the same id -> the Label with the name
var _view_px := Vector2i.ONE   # the screen; the picture may be smaller (RenderQuality.picture_px)
var names_on: CanvasLayer = null   # screen_names.gd: on a phone they lie on the screen itself; null: on the 3D picture
var name_px := 0.0              # the names' font size on a phone, that of the things on the floor; 0: NAME_SIZE
var _npc_time := 0.0
var _window_mats: Array[StandardMaterial3D] = []
var _window_lights: Array[OmniLight3D] = []
var _heat_lights: Array[OmniLight3D] = []   # lava and pit glows (R-7), flickered in update()
var _heat_time := 0.0

const FOG_DENSITY := 0.0005
const PHONE_SHADOW_BLUR := 2.0

static func _seed(kind: String, c: Vector2i) -> int:
	return absi(hash(Vector3i(c.x, c.y, kind.hash())))

func build(layout: Dictionary, size_px: Vector2i) -> void:
	name = "RemakeTownLayer"
	RemakeProjection.close_camera = RenderQuality.is_mobile()
	viewport = SubViewport.new()
	viewport.name = "RemakeTownViewport"
	viewport.own_world_3d = true
	_view_px = size_px
	viewport.size = RenderQuality.picture_px(size_px)
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	RenderQuality.fit(viewport)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	world = Node3D.new()
	world.name = "RemakeTownWorld"
	viewport.add_child(world)
	fx_host = FxHost.new()
	world.add_child(fx_host)
	item_host = ItemHost.new()
	world.add_child(item_host)

	layout = layout.duplicate()
	Silhouette.town_is(Array(layout.get("hides", []), TYPE_VECTOR2I, &"", null))
	layout["ground"] = RemakeGround.without_puddles(layout.get("ground", PackedByteArray()), MAP)
	world.add_child(RemakeGround.make_ground(layout["ground"], MAP))
	if not external_hero:
		set_hero_node(RemakeCharacter.new(0))   # standalone default; the view sets external_hero and supplies the class
	camera = Camera3D.new()
	camera.name = "RemakeCamera"
	world.add_child(camera)
	camera.current = true
	_build_environment()

	canvas = CanvasLayer.new()
	canvas.name = "RemakeTownCanvas"
	canvas.layer = -1   # behind the 2D world (NPCs, items, labels stay on top)
	add_child(canvas)
	display = TextureRect.new()
	display.name = "RemakeTownDisplay"
	display.set_anchors_preset(Control.PRESET_FULL_RECT)
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.texture = viewport.get_texture()
	display_mat = ShaderMaterial.new()
	display_mat.shader = DISPLAY_SHADER
	display.material = display_mat
	canvas.add_child(display)

	fixed_time = RemakeDayNight.fixed_time_from_env()
	if fixed_time >= 0.0:
		time01 = fixed_time
	_apply_time(time01)

	LastRun.step("Town: the ground, the light, the hero")
	building = true
	var tree := get_tree()
	if tree == null:
		_build_content(layout, null)   # no frames to yield to: straight through, as before
		return
	_build_content(layout, tree)       # coroutine: slices itself, closes the flags at the end

# The content, one generator call per step, in the order the old build() ran them. With a tree it
# yields a frame whenever the slice is over budget (plan item 2); without one it runs straight
# through. The flags close here on both paths.
func _build_content(layout: Dictionary, tree: SceneTree) -> void:
	var start_us := Time.get_ticks_usec()   # the wall clock of the whole build; t0 is only the slice timer
	var t0 := start_us
	var houses: Array = layout.get("houses", [])
	var infos: Array = layout.get("house_info", [])
	LastRun.step("Town: houses")
	for hi in houses.size():
		var r: Rect2i = houses[hi]
		var info: Dictionary = infos[hi] if hi < infos.size() else {}
		var side: Vector2i = info.get("door_side", Vector2i.ZERO)
		var storeys := 2 if mini(r.size.x, r.size.y) >= 4 and not info.get("low", false) else 1
		var h: Node3D = RemakeHouseGenerator.build(r.size, _seed("house", r.position), storeys, side,
			float(info.get("door_t", -1.0)), str(info.get("style", "")), float(info.get("setback", 0.0)),
			bool(info.get("awning", false)))
		h.name = "Remake_house_%d_%d" % [r.position.x, r.position.y]
		h.position = Vector3(r.position.x, 0, r.position.y)
		world.add_child(h)
		_collect_windows(h)
		_add_window_light(r, side)
		t0 = await _maybe_yield(tree, t0)
	LastRun.step("Town: cottages")
	for kind: String in layout.get("buildings", []):
		var spot: Rect2i = RemakeCottageGenerator.SPOTS[kind]
		var co: Node3D = RemakeCottageGenerator.build(kind)
		co.name = "Remake_building_" + kind
		co.position = Vector3(spot.position.x, 0, spot.position.y)
		world.add_child(co)
		t0 = await _maybe_yield(tree, t0)
	LastRun.step("Town: well, church, graves")
	var fr: Rect2i = layout.get("fountain", Rect2i())
	if fr.size.x > 0 and fr.size.y > 0:
		var fo: Node3D = RemakeFountainGenerator.build(fr.size, _seed("fountain", fr.position))
		fo.name = "Remake_fountain"
		fo.position = Vector3(fr.position.x, 0, fr.position.y)
		world.add_child(fo)
	var church: Rect2i = layout.get("church", Rect2i())
	if church.size.x > 0 and church.size.y > 0:
		var trig: Vector2i = RemakeTownLayout.CATHEDRAL_TRIGGER - church.position
		var ch: Node3D = RemakeChurchGenerator.build(church.size, _seed("church", church.position), trig)
		ch.name = "Remake_church"
		ch.position = Vector3(church.position.x, 0, church.position.y)
		world.add_child(ch)
	for c: Vector2i in layout.get("headstones", []):
		var hs: Node3D = RemakeChurchGenerator.build_headstone(_seed("headstone", c))
		hs.name = "Remake_headstone_%d_%d" % [c.x, c.y]
		hs.position = Vector3(c.x + (1.0 if c in layout.get("wide_headstones", []) else 0.5), 0, c.y + 0.5)
		_no_shadow_cast(hs)
		world.add_child(hs)
		t0 = await _maybe_yield(tree, t0)
	LastRun.step("Town: entrances, fences, walls")
	var ents: Dictionary = layout.get("entrances", {})
	for kind in ents:
		var e: Dictionary = ents[kind]
		var zone: Rect2i = e.get("zone", Rect2i())
		var trig_e: Vector2i = e.get("trigger", zone.position)
		var en: Node3D = RemakeEntranceGenerator.build(str(kind), bool(e.get("open", false)), zone.size, trig_e - zone.position,
			_seed("entrance_" + str(kind), zone.position))
		en.position = Vector3(zone.position.x, 0, zone.position.y)
		world.add_child(en)
		for l in en.find_children("HeatLight", "OmniLight3D", true, false):
			_heat_lights.append(l)
	for r: Rect2i in layout.get("fences", []):
		var along_x := r.size.x >= r.size.y
		var f: Node3D = RemakeFenceGenerator.build(maxi(r.size.x, r.size.y), along_x, _seed("fence", r.position))
		f.name = "Remake_fence_%d_%d" % [r.position.x, r.position.y]
		f.position = Vector3(r.position.x, 0, r.position.y)
		world.add_child(f)
		t0 = await _maybe_yield(tree, t0)
	for r: Rect2i in layout.get("stone_walls", []):
		var along := r.size.x >= r.size.y
		var sw: Node3D = RemakeFenceGenerator.build_stone(maxi(r.size.x, r.size.y), along, _seed("stone_wall", r.position))
		sw.name = "Remake_stone_wall_%d_%d" % [r.position.x, r.position.y]
		sw.position = Vector3(r.position.x, 0, r.position.y)
		world.add_child(sw)
		t0 = await _maybe_yield(tree, t0)
	for r: Rect2i in layout.get("bridges", []):
		var b_along := r.size.x >= r.size.y
		var br: Node3D = RemakeFenceGenerator.build_bridge(maxi(r.size.x, r.size.y), b_along, _seed("bridge", r.position))
		br.name = "Remake_bridge_%d_%d" % [r.position.x, r.position.y]
		br.position = Vector3(r.position.x, 0, r.position.y)
		world.add_child(br)
		t0 = await _maybe_yield(tree, t0)
	LastRun.step("Town: trees")
	for c: Vector2i in layout.get("trees", []):
		var tree_seed := _seed("tree", c)
		var kind: Array = layout.get("tree_kinds", {}).get(c, [-1, 0.0])
		while kind[0] < 0 and _hides_entrance(c, layout) and RemakeTreeGenerator.shape_of(tree_seed) != RemakeTreeGenerator.BARE_SHAPE:
			tree_seed += 1   # a bare one, as the original has there: the crown would cover the way down
		var t: Node3D = RemakeTreeGenerator.build(tree_seed, kind[0] if not (kind[0] >= 0 and _hides_entrance(c, layout)) else RemakeTreeGenerator.BARE_SHAPE, kind[1])
		t.name = "Remake_tree_%d_%d" % [c.x, c.y]
		t.position = Vector3(c.x, 0, c.y)
		world.add_child(t)
		t0 = await _maybe_yield(tree, t0)
	LastRun.step("Town: rocks")
	for c: Vector2i in layout.get("rocks", []):
		var rk: Node3D = RemakePropGenerator.build(_seed("rock", c), RemakePropGenerator.Kind.ROCKS)
		rk.name = "Remake_rock_%d_%d" % [c.x, c.y]
		rk.position = Vector3(c.x, 0, c.y)
		_no_shadow_cast(rk)   # hundreds of small rocks: their shadows cost a frame budget and barely show
		world.add_child(rk)
		t0 = await _maybe_yield(tree, t0)
	LastRun.step("Town: boulders, grass")
	_build_boulders_multimesh(world, layout.get("boulders", []))
	world.add_child(RemakeGroundCover.build(layout, GROUND_COVER_SEED, MAP))
	t0 = await _maybe_yield(tree, t0)
	LastRun.step("Town: barrels, crates")
	for c: Vector2i in layout.get("props", []):
		var p: Node3D = RemakePropGenerator.build(_seed("prop", c))
		p.name = "Remake_prop_%d_%d" % [c.x, c.y]
		p.position = Vector3(c.x, 0, c.y)
		world.add_child(p)   # props keep their shadows: a barrel or crate without one floats
		t0 = await _maybe_yield(tree, t0)
	build_ms = float(Time.get_ticks_usec() - start_us) / 1000.0
	building = false
	LastRun.step("Town: built")
	build_finished.emit()

# One line of the build loops: yields a frame when the slice is over budget and hands back the new
# slice start; without a tree (or under budget) it never suspends and changes nothing.
func _maybe_yield(tree: SceneTree, t0: int) -> int:
	if tree == null or Time.get_ticks_usec() - t0 <= budget_us:
		return t0
	await tree.process_frame
	return Time.get_ticks_usec()

static func _no_shadow_cast(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadow_cast(c)

func _collect_windows(n: Node) -> void:
	if n.name == "WindowGlow" and n is MeshInstance3D:
		var m := (n as MeshInstance3D).material_override as StandardMaterial3D
		if m:
			_window_mats.append(m)
	for c in n.get_children():
		_collect_windows(c)

# Warm light spilling from the door side (+Z for houses wider than deep, +X otherwise: the generator's rule).
func _add_window_light(r: Rect2i, door_side: Vector2i = Vector2i.ZERO) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.30)
	l.omni_range = 4.5
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	var c := Vector3(r.position.x + r.size.x * 0.5, 1.6, r.position.y + r.size.y * 0.5)
	if door_side != Vector2i.ZERO:
		# in front of the door the owner stands at
		l.position = c + Vector3(door_side.x * (r.size.x * 0.5 + 0.4), 0.0, door_side.y * (r.size.y * 0.5 + 0.4))
	elif r.size.x >= r.size.y:
		l.position = Vector3(r.position.x + r.size.x * 0.5, 1.6, r.position.y + r.size.y + 0.4)
	else:
		l.position = Vector3(r.position.x + r.size.x + 0.4, 1.6, r.position.y + r.size.y * 0.5)
	world.add_child(l)
	_window_lights.append(l)

# True for a tree that stands between the camera (in the south-east) and an entrance's trigger.
static func _hides_entrance(c: Vector2i, layout: Dictionary) -> bool:
	var ents: Dictionary = layout.get("entrances", {})
	for kind in ents:
		var d: Vector2i = c - (ents[kind].trigger as Vector2i)
		if absi(d.x - d.y) <= 4 and d.x + d.y > 1 and d.x + d.y <= 14:
			return true
	return false

# R-6 (plan item 5): some 500 boulders; MultiMeshes (scatter.gd) of a few shared stones (RemakePropGenerator.boulder_mesh) draw them
# all, each with its own place, size and turn.
func _build_boulders_multimesh(parent: Node3D, groups: Array) -> void:
	if groups.is_empty():
		return
	var per_variant: Array = []
	per_variant.resize(RemakePropGenerator.ROCK_SHAPES)
	for k in RemakePropGenerator.ROCK_SHAPES:
		per_variant[k] = []
	for bo: Rect2i in groups:
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed("boulder", bo.position)   # the same seed the per-group prop used: the choice is deterministic
		var k := rng.randi() % RemakePropGenerator.ROCK_SHAPES
		# scale about the origin, then turn: a square one anyhow, a long one only end for end, or it lies across the way beside it
		var turn := rng.randf_range(0.0, TAU) if bo.size.x == bo.size.y else PI * float(rng.randi() % 2) + rng.randf_range(-0.12, 0.12)
		var tall := 0.98 * sqrt(float(bo.get_area())) * rng.randf_range(0.85, 1.2)
		var b := Basis(Vector3.UP, turn) * Basis(Vector3(bo.size.x, 0, 0), Vector3(0, tall, 0), Vector3(0, 0, bo.size.y))
		var center := Vector3(float(bo.position.x) + bo.size.x * 0.5, 0.0, float(bo.position.y) + bo.size.y * 0.5)
		per_variant[k].append(Transform3D(b, center))
	for k in RemakePropGenerator.ROCK_SHAPES:
		Scatter.build(parent, "Remake_boulders_mm_%d" % k, RemakePropGenerator.boulder_mesh(k), RemakePropGenerator.rock_material(k), per_variant[k], true)

# What the phone's quality level leaves out (quality_level.gd), when built and when it changes.
func take_quality() -> void:
	_quality = QualityLevel.current()
	RenderQuality.fit(viewport)
	QualityLevel.set_casters(sun)
	set_glow_level(RemakeGlow.level)

# The glow option's step (Options -> Engine HDR Glow), on the layer on screen.
func set_glow_level(level: int) -> void:
	if env != null:
		RemakeGlow.apply(env, level, GLOW_INTENSITY, GLOW_BLOOM)

func _build_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.0
	RemakeGlow.apply(env, RemakeGlow.level, GLOW_INTENSITY, GLOW_BLOOM)
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.95
	env.adjustment_contrast = 1.12
	env.adjustment_brightness = 0.96
	env.fog_enabled = true
	env.fog_density = FOG_DENSITY   # tuned for RemakeProjection.CAMERA_DISTANCE = 100 (the haze integrates over the camera distance)
	env.fog_sky_affect = 0.0
	env.fog_height = 0.35
	env.fog_height_density = 0.15   # item 92: 0.6 laid a fifth of the fog's grey over the ground, twice the original's brightness
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	if RenderQuality.is_mobile():
		# once instead of four times (three of them for the air between the camera and the ground), and soft without a
		# search of the map for every pixel
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.shadow_blur = PHONE_SHADOW_BLUR
	else:
		sun.light_angular_distance = 4.0
	sun.directional_shadow_max_distance = 140.0   # the camera sits RemakeProjection.CAMERA_DISTANCE (100) from its focus
	world.add_child(sun)

func _apply_time(t01: float) -> void:
	var s: Dictionary = RemakeDayNight.sun_at(t01)
	var d: Vector3 = s["dir"]
	sun.transform = Transform3D(Basis.looking_at(-d, Vector3.UP), Vector3.ZERO)
	sun.light_color = s["color"]
	sun.light_energy = s["energy"]
	env.ambient_light_color = s["ambient_color"]
	env.ambient_light_energy = s["ambient_energy"]
	env.fog_light_color = s["fog_color"]
	sky_mat.sky_top_color = s["sky_top"]
	sky_mat.sky_horizon_color = s["sky_horizon"]
	sky_mat.ground_horizon_color = (s["sky_horizon"] as Color).darkened(0.4)
	sky_mat.ground_bottom_color = (s["sky_top"] as Color).darkened(0.5)
	var glow: float = s["window_glow"]
	for m in _window_mats:
		m.emission_energy_multiplier = glow
	for l in _window_lights:
		l.light_energy = glow * WINDOW_LIGHT_SCALE if glow > 1.0 else 0.0

## The hero this layer draws: `c` joins the 3D world (feet at its origin, driven by update()) with the x-ray
## silhouette, and the previous hero is freed. The same method is expected on any other 3D host (the Remake
## Cathedral's layer). A node that is already the hero is left alone.
func set_hero_node(c: Node3D) -> void:
	if c == null or c == hero or world == null:
		return
	var old := hero
	hero = c
	if hero.get_parent() != world:
		world.add_child(hero)
	if hero.has_method("set_xray_pass"):
		hero.call("set_xray_pass", Silhouette.of(Silhouette.OWN, true))   # also covers parts built later (gear changes)
	else:
		apply_xray(hero, Silhouette.OWN)
	if old != null and is_instance_valid(old):
		hero.visible = old.visible
		hero.transform = old.transform
		if old.get_parent() != null:
			old.get_parent().remove_child(old)
		old.queue_free()

## The resolution of the 3D picture as a part of the screen's (plan item 88: a phone has as many pixels as the PC, with a
## far smaller chip). The interface stays sharp.
func set_render_scale(s: float) -> void:
	RenderQuality.shared().hold(s)
	RenderQuality.fit(viewport)

# hero_state: the engine's player state (get_player_continuous_pos()) plus "world" (Vector3; or pos_x / pos_y
# cells) and "visible"; update() adds "town" = true and hands it to RemakeCharacter.drive().
func update(delta: float, cam2d_pos: Vector2, zoom: float, view_px: Vector2i, hero_state: Dictionary) -> void:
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
	env.fog_density = FOG_DENSITY * RemakeProjection.CAMERA_DISTANCE / RemakeProjection.camera_distance(camera.size)
	var pos: Vector3
	if hero_state.has("world"):
		pos = hero_state["world"]
	else:
		pos = RemakeProjection.hero_world(float(hero_state.get("pos_x", 0.0)), float(hero_state.get("pos_y", 0.0)))
	_hero_pos = pos
	if hero != null:
		hero.visible = bool(hero_state.get("visible", true))
		hero_state["world"] = pos
		hero_state["town"] = true
		hero.call("drive", delta, hero_state)
	if not _heat_lights.is_empty():
		_heat_time += delta
		for i in _heat_lights.size():
			var hl := _heat_lights[i]
			var f := 0.82 + 0.12 * sin(_heat_time * 7.3 + float(i) * 1.7) + 0.06 * sin(_heat_time * 17.9 + float(i))
			hl.light_energy = float(hl.get_meta("base_energy", 1.0)) * f
	if fixed_time < 0.0:
		time01 = fposmod(time01 + delta / RemakeDayNight.DAY_SECONDS, 1.0)
		_apply_time(time01)

# Silhouettes through walls: the x-ray pass on every material of a character (hero, townsfolk).
func apply_xray(body: Node, color: Color) -> void:
	var xr := Silhouette.of(color, true)
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		var m: Material = (mi as MeshInstance3D).material_override
		if m != null and m.next_pass == null:
			m.next_pass = xr

const NAME_SIZE := 0.0135        # a name's font size, of the picture's height

# The NPC's name above its head, like a modern ARPG; over roofs too, so hidden townsfolk can be found. It lies on the 3D
# picture at the screen's own resolution: in it, as a Label3D, no name could be read where a phone draws it at half (item 88).
func _add_name(id: int, text: String) -> void:
	if text == "":
		return
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", NAME_FONT)
	l.add_theme_color_override("font_color", Color(0.92, 0.84, 0.62))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if names_on != null:
		names_on.take(l)
	else:
		canvas.add_child(l)
	names[id] = l

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for l in names.values():            # those on the screen itself are not under this layer
			if is_instance_valid(l):
				l.queue_free()

func _drop_name(id: int) -> void:
	if names.has(id):
		names[id].queue_free()
		names.erase(id)

func _place_names() -> void:
	var px := maxi(roundi(name_px if name_px > 0.0 else _view_px.y * NAME_SIZE), 8)
	for id: int in names:
		var l: Label = names[id]
		var body: Node3D = npc_nodes[id]
		if l.get_theme_font_size("font_size") != px:
			l.add_theme_font_size_override("font_size", px)
			l.add_theme_constant_override("outline_size", maxi(roundi(px * 0.27), 2))
			l.reset_size()
		var at := camera.unproject_position(body.position + Vector3(0, float(body.get("label_height")), 0)) * Vector2(_view_px) / Vector2(viewport.size)
		l.position = (at - l.size / 2.0).round()      # whole pixels: the glyphs stay sharp

## For the view, which keeps the names out from under a phone's controls: [the Label, where it belongs, the feet], on the screen.
func name_places() -> Array:
	var out := []
	var px := Vector2(_view_px) / Vector2(viewport.size)
	for id: int in names:
		out.append([names[id], Rect2(names[id].position, names[id].size), camera.unproject_position(npc_nodes[id].position) * px])
	return out

# Town NPCs in 3D: one body per engine monster id ({id, key, world, dir} from the view each frame); bodies of
# NPCs no longer listed are freed. The engine decides where they stand and face (Rule #8).
func update_npcs(delta: float, npcs: Array) -> void:
	if world == null:
		return
	_npc_time += delta
	var seen := {}
	for n: Dictionary in npcs:
		var id := int(n.get("id", -1))
		var key := str(n.get("key", ""))
		if id < 0 or key == "":
			continue
		seen[id] = true
		var body: Node3D = npc_nodes.get(id, null)
		if body != null and is_instance_valid(body) and body.npc_key != key:   # a quest changed them: the wounded man died
			body.queue_free()
			body = null
			_drop_name(id)
		if body == null or not is_instance_valid(body):
			body = RemakeTownsfolk.new(key)
			body.name = "Remake_npc_%s_%d" % [key, id]
			world.add_child(body)
			npc_nodes[id] = body
			apply_xray(body, Silhouette.TOWNSFOLK)
			_add_name(id, str(n.get("name", "")))
		body.place(n.get("world", Vector3.ZERO), int(n.get("dir", 0)))
		body.idle(_npc_time + float(id) * 0.37)   # out of step with each other
	for id in npc_nodes.keys():
		if not seen.has(id):
			var gone: Node3D = npc_nodes[id]
			if is_instance_valid(gone):
				gone.queue_free()
			npc_nodes.erase(id)
			_drop_name(id)
	_place_names()

# Rule #4: the palette gamma curve the engine applies to its own art, applied to the Remake image too.
func set_palette_gamma(exponent: float) -> void:
	if display_mat:
		display_mat.set_shader_parameter("gamma_exponent", exponent)

# Plan item 64: the engine's missiles in Town this frame (the Town Portal); a graphic without an effect stays 2D.
func update_missiles(delta: float, missiles: Array) -> void:
	if fx_host != null and not building:
		fx_host.set("focus", _hero_pos)
		fx_host.call("update", delta, missiles)

func drawn_missile_ids() -> PackedInt32Array:
	if fx_host == null or building:
		return PackedInt32Array()
	return fx_host.call("drawn_ids")

# Plan items 74, 93: the engine's floor items this frame (item_host.gd update()).
const CheckpointStone = preload("res://scripts/remake/objects/checkpoint_stone.gd")
var checkpoint_stone: Node3D = null
func update_checkpoint(checkpoint: Dictionary, cover: PackedByteArray, delta: float) -> void:
	if world != null and not building:
		checkpoint_stone = CheckpointStone.keep(checkpoint_stone, checkpoint, world, cover, delta)

func update_items(items: Array, _cover := PackedByteArray()) -> void:
	if item_host != null and not building:
		item_host.call("update", items, PackedByteArray(), true)

## The graphic is drawn in 3D here; else the view shows its 2D sprite.
func draws_item(icurs: int) -> bool:
	return item_host != null and not building and ItemHost.draws(icurs)

func drawn_item_ids() -> PackedInt32Array:
	if item_host == null or building:
		return PackedInt32Array()
	return item_host.call("drawn_ids")

func dispose() -> void:
	if fx_host != null and is_instance_valid(fx_host):
		fx_host.call("clear")
	if item_host != null and is_instance_valid(item_host):
		item_host.call("clear")
	queue_free()
