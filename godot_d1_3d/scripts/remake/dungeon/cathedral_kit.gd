class_name RemakeCathedralKit
extends RefCounted

# Remake Cathedral kit (docs/superpowers/plans/2026-12-06-remake-cathedral.md, Task 2): code-built Gothic crypt
# pieces the level builder assembles cell by cell. Every builder returns a detached Node3D whose origin is the
# cell's north corner (world (x, 0, y) of cell (x, y)); geometry stays inside the cell [0, 1] x [0, 1] (columns:
# around the corner), and the same seed always gives the same mesh.
#
# Edges: NW is the cell's x-min edge (runs along z), NE its z-min edge (runs along x). Those are the two edges
# the Diablo camera (from +X +Z) looks at, so a wall's room face is +x (NW) or +z (NE). Geometry is written in
# edge space (along the edge, height, depth into the cell) and mapped by _p(); the mapping for NW is a mirror,
# which is fine because RemakeMeshKit winds every triangle by the normal it is given.
#
# The stone is world-space (remake_crypt_stone.gdshader), so courses run on across neighbouring pieces. The
# geometric course grooves sit on multiples of COURSE_HEIGHT, the same course height the material is given,
# so the carved joints and the painted mortar lines agree. Materials are shared per kind (one stone material
# per blood level), so a whole level batches.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const SH_STONE := preload("res://shaders/remake/remake_crypt_stone.gdshader")
const LevelPalette := preload("res://scripts/remake/dungeon/level_palette.gd")
const SH_FLOOR := preload("res://shaders/remake/remake_crypt_floor.gdshader")
const SH_RING_FLOOR := preload("res://shaders/remake/remake_ring_floor.gdshader")   # the Crypt's own
const SH_WOOD := preload("res://shaders/remake/remake_wood.gdshader")
const SH_METAL := preload("res://shaders/remake/remake_metal.gdshader")
const SH_PROP := preload("res://shaders/remake/remake_crypt_prop.gdshader")

enum Edge { NW, NE }

# Starting values: 2.45 x 39.19 px = 96 px above the floor diamond's top (the engine's 160 px wall piece),
# 3.27 for the 4-row pieces (128 px). Task 10 re-measures them against an Enhanced 1x capture.
const WALL_HEIGHT := 2.45
const TALL_WALL_HEIGHT := 3.27
const WALL_THICKNESS := 0.32

# Large ashlar: five courses to a wall. The material's block size is set to match (the shader's defaults,
# 0.36 x 0.66, read as small bricks at this scale).
const COURSE_HEIGHT := 0.49
const BLOCK_WIDTH := 1.05
const COURSE_BEVEL := 0.022
const PLINTH_HEIGHT := COURSE_HEIGHT   # one full course, proud of the face
const PLINTH_PROUD := 0.07
const CORNICE_HEIGHT := 0.16
const CORNICE_PROUD := 0.04
const BASE_BLOOD := 0.12               # every crypt wall carries a little old blood
const BLOOD_WALL := 0.85               # the &"blood" variant

# Pointed (two-centred) arch through a wall: opening ARCH_A0..ARCH_A1 along the edge, springing at
# ARCH_SPRING, arc radius ARCH_RADIUS (apex at ARCH_SPRING + 0.57).
const ARCH_A0 := 0.12
const ARCH_A1 := 0.88
const ARCH_SPRING := 1.55
const ARCH_RADIUS := 0.62
const ARCHIVOLT_WIDTH := 0.08
const ARCHIVOLT_PROUD := 0.035

const DOOR_A0 := 0.14
const DOOR_A1 := 0.86
# Item 77 (owner 2026-12-15): at 1.95 the tallest hero (the Barbarian, 1.98) did not fit under the lintel.
# 2.2 gives him 0.2 of headroom; the lintel and keystone rise into the cornice band but stay under WALL_HEIGHT.
const DOOR_HEIGHT := 2.2
const DOOR_LINTEL_TOP := 2.36   # the lintel block, proud of the cornice it crosses
const DOOR_KEYSTONE_TOP := 2.42
const LEAF_THICKNESS := 0.08

const NICHE_DEPTH := 0.15
const STAIR_STEPS := 6
const STAIR_RISE := 0.2
const STAIRWELL_BOTTOM := -1.45

const IRON := Color(0.24, 0.23, 0.23)
const OAK := Color(0.17, 0.11, 0.07)
const CHAR := Color(0.05, 0.04, 0.035)

static var _materials: Dictionary = {}
# true while a cell is built that has blood on its stone in the original: its floor and walls read cathedral_blood.gd's map
static var gory := false
const Blood = preload("res://scripts/remake/dungeon/cathedral_blood.gd")

# Themes (Catacombs spec 2026-12-13): the same builders draw every dungeon band; the theme picks the stone and floor
# materials and a few shapes (round arches, square piers, burial niches in the Catacombs). The dungeon layer sets it
# before each slice of its build (one dungeon layer exists at a time); the default is the Cathedral, so nothing that
# never sets it changes.
const THEME_CATHEDRAL := &"cathedral"
const THEME_CATACOMBS := &"catacombs"
const THEME_CAVES := &"caves"
const THEME_HELL := &"hell"
const THEME_HIVE := &"hive"     # Hellfire's Nest (nlevels\l6data), caves-built
const THEME_CRYPT := &"crypt"   # Hellfire's Crypt (nlevels\l5data), cathedral-built
const SH_LAVA := preload("res://shaders/remake/remake_lava.gdshader")
const SH_WATER := preload("res://shaders/remake/remake_water.gdshader")
static var theme: StringName = THEME_CATHEDRAL
const THEME_STONE := {
	# Every theme's stone and floor (item 92, 2026-12-22): measured against the original with scripts/look_pairs.sh.
	# The Cathedral's walls: the original's lavender grey (blue/red 1.09; RC-2 found 1.19 too blue).
	&"cathedral": {"moss_amount": 0.55, "wetness": 0.45, "course_height": COURSE_HEIGHT, "block_width": BLOCK_WIDTH,
		"stone_light": Vector3(0.430, 0.435, 0.470), "stone_dark": Vector3(0.270, 0.272, 0.300),
		"mortar_color": Vector3(0.100, 0.100, 0.108)},
	# dry sandstone-brown burial vaults, brick-sized courses (a third of the carved course, so the grooves still agree)
	&"catacombs": {"moss_amount": 0.12, "wetness": 0.12, "course_height": COURSE_HEIGHT / 3.0, "block_width": 0.40, "joint_width": 0.5,
		"stone_light": Vector3(0.530, 0.480, 0.450), "stone_dark": Vector3(0.315, 0.280, 0.265),
		"mortar_color": Vector3(0.120, 0.105, 0.098), "mould_color": Vector3(0.30, 0.27, 0.22)},
	# rough cave rock: courses and blocks so large that no joint ever shows, only weathered stone
	&"caves": _CAVES_STONE,
	# Hell: blackened, heat-cracked blocks with embers glowing in the joints
	# Hive (after the original): blue-grey chitin, wet, no courses
	&"hive": {"moss_amount": 0.25, "wetness": 0.7, "course_height": 40.0, "block_width": 40.0,
		"stone_light": Vector3(0.225, 0.325, 0.325), "stone_dark": Vector3(0.080, 0.128, 0.135),
		"mortar_color": Vector3(0.04, 0.05, 0.06), "mould_color": Vector3(0.10, 0.22, 0.12)},
	# Crypt (after the original): cool grey dressed stone in great blocks, carved (item 151), warm above the lava in the floor
	&"crypt": {"moss_amount": 0.05, "wetness": 0.12, "streaks": 0.6, "course_height": COURSE_HEIGHT, "block_width": 1.0, "joint_width": 0.7, "warm_foot": 1.0, "cracks": 0.7, "sheen": 1.0,
		"stone_light": Vector3(0.560, 0.545, 0.610), "stone_dark": Vector3(0.372, 0.362, 0.412),
		"mortar_color": Vector3(0.068, 0.068, 0.078), "hollow_color": Vector3(0.310, 0.135, 0.045), "mould_color": Vector3(0.14, 0.13, 0.12)},
	# Hell (owner 2026-12-13: "bones, in the walls too, lava and blood, not bricks"): a dark, blood-wet organic mass,
	# no courses; embers in its cracks
	&"hell": {"moss_amount": 0.0, "wetness": 0.6, "course_height": 40.0, "block_width": 40.0,
		"stone_light": Vector3(0.440, 0.150, 0.120), "stone_dark": Vector3(0.170, 0.050, 0.040),
		"mortar_color": Vector3(0.070, 0.018, 0.012), "mould_color": Vector3(0.20, 0.03, 0.02), "vein_glow": 2.0},
}
const _CAVES_STONE := {"moss_amount": 0.2, "wetness": 0.3, "streaks": 0.15, "course_height": 40.0, "block_width": 40.0,
	"stone_light": Vector3(0.345, 0.250, 0.250), "stone_dark": Vector3(0.175, 0.122, 0.124),
	"mortar_color": Vector3(0.06, 0.05, 0.045), "mould_color": Vector3(0.18, 0.17, 0.12)}
const THEME_FLOOR := {
	&"cathedral": {"moss_amount": 0.4, "wetness": 0.45,
		"slab_light": Vector3(0.375, 0.362, 0.345), "slab_dark": Vector3(0.215, 0.206, 0.196),
		"joint_color": Vector3(0.057, 0.056, 0.055), "rubble_color": Vector3(0.208, 0.204, 0.198)},
	# square stone tiles under dust, grey with a mauve cast
	&"catacombs": {"moss_amount": 0.08, "wetness": 0.1, "slab_size": 0.5, "slab_length_jitter": 0.0, "row_stagger": 0.0,
		"slab_light": Vector3(0.490, 0.442, 0.388), "slab_dark": Vector3(0.302, 0.272, 0.238),
		"joint_color": Vector3(0.108, 0.096, 0.084), "rubble_color": Vector3(0.40, 0.37, 0.33)},
	# a packed earth-and-stone cave floor: big irregular plates, grit in the cracks
	# Hive: scaly blue-grey organic ground (natural, no slabs)
	&"hive": {"moss_amount": 0.2, "wetness": 0.5, "natural": 1.0, "normal_strength": 2.2, "scales": 1.0,
		"slab_light": Vector3(0.360, 0.450, 0.345), "slab_dark": Vector3(0.150, 0.202, 0.165), "dust_color": Vector3(0.25, 0.31, 0.25),
		"joint_color": Vector3(0.025, 0.045, 0.045), "rubble_color": Vector3(0.25, 0.31, 0.27)},
	# Crypt: rings of blue-grey stone round brown insets (dust_color), lava flowers in some (SH_RING_FLOOR, item 151)
	&"crypt": {"moss_amount": 0.0, "wetness": 0.2, "slab_size": 0.5, "slab_length_jitter": 0.0, "row_stagger": 0.0,
		"slab_light": Vector3(0.336, 0.330, 0.372), "slab_dark": Vector3(0.200, 0.197, 0.228), "dust_color": Vector3(0.236, 0.132, 0.090),
		"joint_color": Vector3(0.070, 0.052, 0.052), "rubble_color": Vector3(0.30, 0.29, 0.32)},
	# the original's Hell floor: grainy ash-grey rock with a mauve cast (owner: "look at the original")
	&"hell": {"moss_amount": 0.0, "wetness": 0.1, "natural": 1.0, "normal_strength": 1.8,
		"slab_light": Vector3(0.400, 0.360, 0.350), "slab_dark": Vector3(0.205, 0.183, 0.180), "dust_color": Vector3(0.345, 0.315, 0.305),
		"joint_color": Vector3(0.06, 0.05, 0.05), "rubble_color": Vector3(0.26, 0.23, 0.24)},
	&"caves": {"moss_amount": 0.05, "wetness": 0.08, "natural": 1.0, "normal_strength": 1.6,
		"slab_light": Vector3(0.385, 0.288, 0.275), "slab_dark": Vector3(0.210, 0.153, 0.148), "dust_color": Vector3(0.360, 0.275, 0.262),
		"joint_color": Vector3(0.090, 0.065, 0.066), "rubble_color": Vector3(0.36, 0.28, 0.285)},
}
# The top of the solid rock behind the walls (item 92), after the original: brown earth, violet stone, dark red rock,
# a skin of teal rings, brown cobbles. The floor's shader; Hell has none (its lava sea).
const THEME_MASS := {
	&"cathedral": {"moss_amount": 0.2, "wetness": 0.1, "natural": 1.0, "normal_strength": 2.0,
		"slab_light": Vector3(0.215, 0.195, 0.185), "slab_dark": Vector3(0.120, 0.108, 0.104), "dust_color": Vector3(0.190, 0.172, 0.165),
		"joint_color": Vector3(0.050, 0.045, 0.043), "rubble_color": Vector3(0.200, 0.185, 0.175)},
	&"catacombs": {"moss_amount": 0.0, "wetness": 0.05, "natural": 1.0, "normal_strength": 1.6,
		"slab_light": Vector3(0.400, 0.340, 0.455), "slab_dark": Vector3(0.255, 0.215, 0.310), "dust_color": Vector3(0.370, 0.315, 0.430),
		"joint_color": Vector3(0.150, 0.125, 0.185), "rubble_color": Vector3(0.340, 0.290, 0.390)},
	&"caves": {"moss_amount": 0.0, "wetness": 0.05, "natural": 1.0, "normal_strength": 2.6,
		"slab_light": Vector3(0.330, 0.225, 0.240), "slab_dark": Vector3(0.200, 0.132, 0.144), "dust_color": Vector3(0.280, 0.190, 0.203),
		"joint_color": Vector3(0.090, 0.058, 0.064), "rubble_color": Vector3(0.380, 0.300, 0.300)},
	&"hive": {"moss_amount": 0.0, "wetness": 0.4, "natural": 1.0, "normal_strength": 2.6, "scales": 2.0,
		"slab_light": Vector3(0.125, 0.310, 0.320), "slab_dark": Vector3(0.060, 0.165, 0.185), "dust_color": Vector3(0.080, 0.190, 0.205),
		"joint_color": Vector3(0.020, 0.036, 0.055), "rubble_color": Vector3(0.100, 0.200, 0.210)},
	&"crypt": {"moss_amount": 0.0, "wetness": 0.1, "natural": 1.0, "normal_strength": 2.2, "scales": 3.0,
		"slab_light": Vector3(0.330, 0.170, 0.105), "slab_dark": Vector3(0.165, 0.080, 0.050), "dust_color": Vector3(0.230, 0.120, 0.078),
		"joint_color": Vector3(0.050, 0.026, 0.020), "rubble_color": Vector3(0.280, 0.150, 0.100)},
}
const CATACOMBS_NICHE_CHANCE := 0.22   # walls drawn with a burial niche holding a skull
const CATACOMBS_CRACKED_CHANCE := 0.12
const CATACOMBS_NICHE_DEPTH := 0.22
const BONE_COLOR := Color(0.48, 0.46, 0.35)

# Item 92: the Cathedral's stone is dressed (remake_crypt_stone.gdshader): x - 100 is how much of the joints shows, y the
# tone. Plinths, cornices, arch stones and capitals are lighter than the wall, a blind arch's back is darker.
const DRESS_FACE := Vector2(100.5, 1.16)
const DRESS_TRIM := Vector2(100.0, 1.38)
const DRESS_BACK := Vector2(100.45, 0.90)
const CRYPT_DRESS := Vector2(1.0, 0.74)         # the Crypt's trims are of the wall's own grey
static func _dress(kind := Vector2.INF) -> void:
	RemakeMeshKit.flat_uv = kind if theme == THEME_CATHEDRAL else (kind * CRYPT_DRESS if theme == THEME_CRYPT else Vector2.INF)

# look: RemakeLevelPalette.factors(), how far this level's palette is from the one the theme was painted after.
static func set_theme(t: StringName, look := {}) -> void:
	theme = t if THEME_STONE.has(t) else THEME_CATHEDRAL
	level_look = look

static var level_look := {}   # {kind of RemakeLevelPalette.KINDS: Vector3, &"seen": {kind: Vector3}}
const PALETTE_COLORS: Array[String] = ["stone_light", "stone_dark", "mortar_color", "slab_light", "slab_dark", "dust_color",
	"joint_color", "rubble_color", "ground_light", "ground_dark", "top_light", "top_dark", "base_color"]

# The key's ending for materials that move with the palette: one material a palette.
static func look_key(kind: StringName) -> String:
	return "" if not level_look.has(kind) or level_look[kind] == Vector3.ONE else "_%s" % str(level_look[kind])

# A copy of `params` with its stone colours moved by the level's factor; lava, embers and blood keep theirs.
static func with_look(params: Dictionary, kind: StringName, names := PALETTE_COLORS) -> Dictionary:
	var out := params.duplicate()
	if look_key(kind) != "":
		var f: Vector3 = level_look[kind]
		var seen: Vector3 = (level_look.get(&"seen", {}) as Dictionary).get(kind, Vector3.ZERO)
		for k in names:
			var v: Variant = out.get(k)
			if v is Vector3:
				out[k] = LevelPalette.move(v, f, seen)
			elif v is Color:
				var c := LevelPalette.move(Vector3((v as Color).r, (v as Color).g, (v as Color).b), f, seen)
				out[k] = Color(c.x, c.y, c.z)
	return out

# ---------------------------------------------------------------------------------------------------------
# Public builders

# `at`: the wall's cell. The Caves' rock takes its shape from the place, so it runs on into the next cell's.
static func build_wall(edge: int, seed: int, tall: bool = false, variant: StringName = &"", at := Vector2i.ZERO) -> Node3D:
	var rng := seeded_rng(seed, edge, 1)
	var h := TALL_WALL_HEIGHT if tall else WALL_HEIGHT
	var t := WALL_THICKNESS
	var body_top := h - CORNICE_HEIGHT
	# the other themes' walls first: a root made before these returns was orphaned per wall (plan item 55: ~930 bare
	# Node3D leaked at exit after one Hell level, one per spine fence edge)
	if theme == THEME_CAVES:
		return _rock_wall(edge, tall, at)
	if theme == THEME_HIVE:
		return _hive_wall(edge, seed, tall)
	if theme == THEME_HELL:
		return _spine_wall(edge, seed, tall, (at.y if edge == Edge.NW else at.x) % 2 == 0)
	if theme == THEME_CRYPT:
		return _crypt_wall(edge, tall, (at.y if edge == Edge.NW else at.x) % 2 != 0)
	if variant == &"door_bay":
		return _church_bay(edge, seed, false)
	if variant in ARCADE_HALVES:
		return _arcade_wall(edge, seed, String(variant).ends_with("_b"), StringName(String(variant).trim_suffix("_a").trim_suffix("_b")))
	var root := Node3D.new()
	root.name = "CathedralWall"
	var st := new_st()
	var catacombs := theme == THEME_CATACOMBS
	if variant == &"plain":   # what stands before it needs no company (piece_structure.gd THINGS)
		variant = &""
	elif catacombs and variant == &"" and not tall:
		var roll := seeded_rng(seed, edge, 11).randf()
		if roll < CATACOMBS_NICHE_CHANCE:
			variant = &"niche"
		elif roll < CATACOMBS_NICHE_CHANCE + CATACOMBS_CRACKED_CHANCE:
			variant = &"cracked"

	# niche: a pointed recess in the room face, two courses up (Catacombs: a deeper round-headed burial niche)
	var niche := variant == &"niche"
	var na0 := rng.randf_range(0.24, 0.36)
	var na1 := na0 + (0.44 if catacombs else 0.40)
	var ny0 := COURSE_HEIGHT * 2.0
	var nys := ny0 + (0.30 if catacombs else 0.50)
	var nr := (na1 - na0) * 0.5 if catacombs else 0.34   # radius = half the span: a semicircle
	var nd := CATACOMBS_NICHE_DEPTH if catacombs else NICHE_DEPTH
	var ntop := ceilf((nys + _arch_rise(na0, na1, nr)) / COURSE_HEIGHT - 0.001) * COURSE_HEIGHT
	# cracked: one or two blocks broken out of the face
	var cracks := {}   # course index -> [a0, a1, recess]
	if variant == &"cracked":
		var n_courses := int(ceilf((body_top - PLINTH_HEIGHT) / COURSE_HEIGHT - 0.001))
		for i in 1 + rng.randi() % 2:
			var ci := 1 + rng.randi() % maxi(n_courses - 1, 1)
			var ca0 := rng.randf_range(0.08, 0.55)
			cracks[ci] = [ca0, ca0 + rng.randf_range(0.22, 0.36), rng.randf_range(0.06, 0.10)]

	_dress(DRESS_TRIM * Vector2(1.0, 0.92))
	_prism(st, edge, 0.0, 1.0, 0.0, PLINTH_HEIGHT, 0.0, t + PLINTH_PROUD, 0.03)
	_dress(DRESS_FACE)
	var y0 := PLINTH_HEIGHT
	var k := 0
	var plain_courses: Array[Vector2] = []
	if variant in FALLEN:
		_fallen_face(root, st, edge, rng, body_top, t, "0" in String(variant), "1" in String(variant), at.y if edge == Edge.NW else at.x)
		y0 = body_top
	while y0 < body_top - 0.001:
		var y1 := minf(y0 + COURSE_HEIGHT, body_top)
		if niche and y0 >= ny0 - 0.001 and y1 <= ntop + 0.001:
			_prism(st, edge, 0.0, na0, y0, y1, 0.0, t, COURSE_BEVEL)
			_prism(st, edge, na0, na1, y0, y1, 0.0, t - nd, COURSE_BEVEL)
			_prism(st, edge, na1, 1.0, y0, y1, 0.0, t, COURSE_BEVEL)
		elif cracks.has(k):
			var c: Array = cracks[k]
			var ca0: float = c[0]
			var ca1: float = c[1]
			var rec: float = c[2]
			_prism(st, edge, 0.0, ca0, y0, y1, 0.0, t, COURSE_BEVEL)
			# the broken block: two ragged pieces at different depths
			var split := lerpf(ca0, ca1, rng.randf_range(0.35, 0.65))
			_prism(st, edge, ca0, split, y0, y1 - rng.randf_range(0.0, 0.08), 0.0, t - rec, 0.01)
			_prism(st, edge, split, ca1, y0, y1, 0.0, t - rec * rng.randf_range(0.4, 0.7), 0.01)
			_prism(st, edge, ca1, 1.0, y0, y1, 0.0, t, COURSE_BEVEL)
		else:
			_prism(st, edge, 0.0, 1.0, y0, y1, 0.0, t, COURSE_BEVEL if theme != THEME_CATHEDRAL else 0.006)
			plain_courses.append(Vector2(y0, y1))
		y0 = y1
		k += 1
	if niche:
		_pointed_head(st, edge, na0, na1, nys, nr, ntop, t - nd, t, 6)
		_prism(st, edge, na0 - 0.03, na1 + 0.03, ny0 - 0.05, ny0, t - nd, t + 0.04, 0.012)   # sill
	_dress(DRESS_TRIM)
	_prism(st, edge, 0.0, 1.0, body_top, h, 0.0, t + CORNICE_PROUD, 0.03)
	_dress(DRESS_FACE)

	# worn ashlar: a few blocks stand proud of the face (the seed's signature)
	for i in 2 + rng.randi() % 3:
		if plain_courses.is_empty():
			break
		var c: Vector2 = plain_courses[rng.randi() % plain_courses.size()]
		var ba0 := rng.randf_range(0.04, 0.62)
		var ba1 := minf(ba0 + rng.randf_range(0.24, 0.42), 0.96)
		_box(st, edge, ba0, ba1, c.x + 0.012, c.y - 0.012, t - 0.04, t + rng.randf_range(0.012, 0.026), 0.02)

	if variant == &"cracked":
		for i in 2 + rng.randi() % 3:   # fallen chips on the plinth
			var p := _p(edge, rng.randf_range(0.1, 0.9), PLINTH_HEIGHT + 0.02, t + 0.035)
			RemakeMeshKit.add_blob(st, p, Vector3(0.05, 0.03, 0.04) * rng.randf_range(0.6, 1.0), rng, 1, 0.3)
	_dress()

	add_part(root, "Stone", st, stone_material(BLOOD_WALL if variant == &"blood" else BASE_BLOOD))
	if theme == THEME_HELL:
		_hell_spikes(root, edge, rng, h, t)
	if niche and catacombs:
		_niche_remains(root, edge, rng, (na0 + na1) * 0.5, ny0, t - nd * 0.5)

	if variant == &"chains":
		_add_chains(root, edge, rng, h, t)
	elif variant == &"sconce":
		_add_sconce(root, edge, rng, t)
	return root

# Plan items 114, 118: the wall's face fell out, from the cap down to a slope of the earth behind it. The hole's sides are steps, a row of
# stones each, and some of them stick out. The cap holds. Where the next cell's wall fell too (`on0`, `on1`: the one before this along the
# edge, the one after it) it is one hole. `from`: the cell's place along the edge, so that the earth runs on.
const FALLEN: Array[StringName] = [&"collapsed", &"collapsed_0", &"collapsed_1", &"collapsed_01"]
const FALLEN_ROW := COURSE_HEIGHT / 3.0
const FALLEN_BACK := 0.03
static func _fallen_face(root: Node3D, st: SurfaceTool, edge: int, rng: RandomNumberGenerator, body_top: float, t: float, on0: bool, on1: bool, from: int) -> void:
	var rows := int(ceilf((body_top - PLINTH_HEIGHT) / FALLEN_ROW - 0.001))
	for side: Array in [[on0, 0.0, 1.0], [on1, 1.0, -1.0]]:
		if side[0]:
			continue
		var at := rng.randf_range(0.10, 0.20)
		for i in rows:                               # from the top down: the hole gets narrower
			var y1 := body_top - FALLEN_ROW * i
			var y0 := maxf(y1 - FALLEN_ROW, PLINTH_HEIGHT)
			at = clampf(at + rng.randf_range(-0.06, 0.09), 0.05, 0.18 + 0.24 * float(i) / float(rows))
			var a: float = side[1] + at * side[2]
			_prism(st, edge, minf(side[1], a), maxf(side[1], a), y0, y1, 0.0, t, COURSE_BEVEL)
			if rng.randf() < 0.6:                    # a stone of the wall's inside, a little out of its row
				var b: float = a + rng.randf_range(0.05, 0.13) * side[2]
				_box(st, edge, minf(a, b), maxf(a, b), y0 + 0.01, y1 - rng.randf_range(0.01, 0.04), FALLEN_BACK, t - rng.randf_range(0.03, 0.14), 0.02)
	_prism(st, edge, 0.0, 1.0, PLINTH_HEIGHT, body_top, 0.0, FALLEN_BACK, 0.0)
	var earth := new_st()
	var lie := func(i: int, k: int) -> Vector3:      # the slope: 8 steps along, 4 from the back to the wall's foot
		var u := float(i) / 8.0
		var far := 1.0 - float(k) / 4.0
		var w := (from + u) * 5.0
		var rough := 0.13 * sin(w * 1.7 + k * 2.1) + 0.09 * sin(w * 3.9 + k * 4.7)
		return _p(edge, u, maxf(PLINTH_HEIGHT + 0.72 * pow(far, 1.2) + rough * (0.4 + far), PLINTH_HEIGHT * 0.5), lerpf(t + 0.03, FALLEN_BACK, far))
	for i in 8:
		for k in 4:
			for tri: Array in [[lie.call(i, k), lie.call(i + 1, k), lie.call(i + 1, k + 1)], [lie.call(i, k), lie.call(i + 1, k + 1), lie.call(i, k + 1)]]:
				var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				RemakeMeshKit.add_polygon(earth, PackedVector3Array(tri), n if n.y > 0.0 else -n)
	add_part(root, "Earth", earth, _earth_material())
	var loose := new_st()                            # stones that stayed on it
	for i in 7:
		var on: Vector3 = lie.call(rng.randi_range(1, 7), rng.randi_range(1, 3))
		var r := rng.randf_range(0.05, 0.10)
		_stone(loose, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))), on), Vector3(r, r * 0.7, r * 0.8))
	add_part(root, "Loose", loose, _debris_material())

# Item 92, after the original: the Cathedral's walls carry a row of blind round arches, one to a megatile (two cells),
# between piers with a capital. This is one half; `mirrored` turns it into the other. Its archways are the same arch cut
# through the wall (`kind` &"arch"), its grates the same with iron bars in it (&"fence", the engine's name for them). &"apse" is the
# deep niche a cross or a knight stands in (plan item 111): half round behind the arch, vaulted, with a floor of its own.
const ARCADE_HALVES: Array[StringName] = [&"arcade_a", &"arcade_b", &"arch_a", &"arch_b", &"fence_a", &"fence_b", &"apse_a", &"apse_b", &"breach_a", &"breach_b"]
const ARCADE_PIER := 0.16          # half a pier; the next arch's half stands beside it
const ARCADE_SPRING := 1.12
const ARCADE_RADIUS := 1.0 - ARCADE_PIER
const ARCADE_RECESS := 0.14
const ARCADE_RING := 0.13          # the arch stones' length
const ARCADE_STONES := 6
const APSE_DEPTH := 0.55           # from the wall's face to the niche's back, in the arch's middle: a little behind the wall, where nobody sees it
const APSE_SIDES := 7              # of one half, along the round
const APSE_ROWS := 5               # of its vault
const GRATE_BARS := 3              # upright bars in one half
const GRATE_CROSSBARS := [0.34, 0.86, 1.38]
const GRATE_THICKNESS := 0.055
static func _arcade_wall(edge: int, seed: int, mirrored: bool, kind: StringName = &"arcade") -> Node3D:
	var rng := seeded_rng(seed, edge, 1)
	var root := Node3D.new()
	root.name = "CathedralArcade"
	var st := new_st()
	var t := WALL_THICKNESS
	var breach := kind == &"breach"
	var blind := kind == &"arcade" or breach
	var deep := kind == &"apse"
	var back := t - ARCADE_RECESS if blind else 0.0
	var body_top := WALL_HEIGHT - CORNICE_HEIGHT
	# along the edge from the pier (0) to the arch's middle (1), whichever way the half faces
	var al := func(a: float) -> float: return 1.0 - a if mirrored else a
	var run := func(a0: float, a1: float) -> Vector2: return Vector2(minf(al.call(a0), al.call(a1)), maxf(al.call(a0), al.call(a1)))
	_dress(DRESS_TRIM * Vector2(1.0, 0.92))
	var foot: Vector2 = run.call(0.0, 1.0 - BREACH_FOOT if breach else 1.0 if blind else ARCADE_PIER + 0.06)
	_prism(st, edge, foot.x, foot.y, 0.0, PLINTH_HEIGHT * 0.55, 0.0, t + PLINTH_PROUD, 0.03)
	var pier: Vector2 = run.call(0.0, ARCADE_PIER)
	var bay: Vector2 = run.call(ARCADE_PIER, 1.0)
	_dress(DRESS_FACE)
	_prism(st, edge, pier.x, pier.y, PLINTH_HEIGHT * 0.55, body_top, 0.0, t, 0.0)
	if breach:
		_breach(root, st, edge, run, rng, back, body_top)
	elif blind:
		_dress(DRESS_BACK)
		_prism(st, edge, bay.x, bay.y, PLINTH_HEIGHT * 0.55, body_top, 0.0, back, 0.0)
	# the wall over the arch, its underside, and the arch stones standing a little proud of it
	var n := ARCADE_STONES * 2
	_dress(DRESS_FACE)
	for i in n:
		var a0 := PI - PI * 0.5 * float(i) / float(n)
		var a1 := PI - PI * 0.5 * float(i + 1) / float(n)
		var p := Vector2(1.0 + ARCADE_RADIUS * cos(a0), ARCADE_SPRING + ARCADE_RADIUS * sin(a0))
		var q := Vector2(1.0 + ARCADE_RADIUS * cos(a1), ARCADE_SPRING + ARCADE_RADIUS * sin(a1))
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, al.call(p.x), p.y, t), _p(edge, al.call(q.x), q.y, t),
			_p(edge, al.call(q.x), body_top, t), _p(edge, al.call(p.x), body_top, t)]), _p(edge, 0.0, 0.0, 1.0))
		if deep:
			continue               # its vault begins at the arch
		var mid := (a0 + a1) * 0.5
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, al.call(p.x), p.y, back), _p(edge, al.call(q.x), q.y, back),
			_p(edge, al.call(q.x), q.y, t), _p(edge, al.call(p.x), p.y, t)]), _p(edge, -cos(mid) * (-1.0 if mirrored else 1.0), -sin(mid), 0.0))
	for i in ARCADE_STONES - (BREACH_RING_LOST if breach and mirrored else 0):
		var gap := 0.014
		_dress(DRESS_TRIM * Vector2(1.0, rng.randf_range(0.88, 1.08)))
		var a0 := PI - PI * 0.5 * float(i) / float(ARCADE_STONES) - gap
		var a1 := PI - PI * 0.5 * float(i + 1) / float(ARCADE_STONES) + (gap if i < ARCADE_STONES - 1 else 0.0)
		var r1 := ARCADE_RADIUS + ARCADE_RING * rng.randf_range(0.88, 1.08)
		var df := t + rng.randf_range(0.035, 0.055)
		var ring := PackedVector2Array([Vector2(cos(a0), sin(a0)) * (ARCADE_RADIUS - 0.015), Vector2(cos(a1), sin(a1)) * (ARCADE_RADIUS - 0.015),
			Vector2(cos(a1), sin(a1)) * r1, Vector2(cos(a0), sin(a0)) * r1])
		var front := PackedVector3Array()
		var cen := Vector2.ZERO
		for v in ring:
			front.append(_p(edge, al.call(1.0 + v.x), ARCADE_SPRING + v.y, df))
			cen += v * 0.25
		RemakeMeshKit.add_polygon(st, front, _p(edge, 0.0, 0.0, 1.0))
		for k in 4:
			var u := ring[k]
			var w := ring[(k + 1) % 4]
			var o := (u + w) * 0.5 - cen
			var e := (w - u).normalized()
			var nn := Vector2(e.y, -e.x)
			nn = nn if nn.dot(o) > 0.0 else -nn
			var d_in := back if k == 0 and not deep else t - 0.01
			RemakeMeshKit.add_polygon(st, PackedVector3Array([front[k], front[(k + 1) % 4],
				_p(edge, al.call(1.0 + w.x), ARCADE_SPRING + w.y, d_in), _p(edge, al.call(1.0 + u.x), ARCADE_SPRING + u.y, d_in)]),
				_p(edge, nn.x * (-1.0 if mirrored else 1.0), nn.y, 0.0))
	if deep:
		_apse(st, edge, al, t)
	# the pier: a flat shaft on the wall, its capital at the springing
	_dress(DRESS_TRIM)
	var shaft: Vector2 = run.call(0.0, ARCADE_PIER * 0.72)
	_prism(st, edge, shaft.x, shaft.y, PLINTH_HEIGHT * 0.55, ARCADE_SPRING - 0.13, t - 0.02, t + 0.045, 0.02)
	var cap: Vector2 = run.call(0.0, ARCADE_PIER + 0.05)
	_prism(st, edge, cap.x, cap.y, ARCADE_SPRING - 0.14, ARCADE_SPRING - 0.01, back, t + 0.085, 0.03)
	_prism(st, edge, 0.0, 1.0, body_top, WALL_HEIGHT, 0.0, t + CORNICE_PROUD, 0.03)
	_dress(DRESS_BACK * Vector2(1.0, 1.07))
	for i in (1 + rng.randi() % 2 if blind and not breach else 0):   # worn ashlar inside the bay
		var c := 1 + rng.randi() % 2
		var ba := rng.randf_range(0.30, 0.62)
		var block: Vector2 = run.call(ba, ba + rng.randf_range(0.2, 0.34))
		_box(st, edge, block.x, block.y, c * COURSE_HEIGHT + 0.012, (c + 1) * COURSE_HEIGHT - 0.012 if c == 1 else ARCADE_SPRING + 0.3, back - 0.04, back + rng.randf_range(0.008, 0.016), 0.01)
	_dress()
	add_part(root, "Stone", st, stone_material(BASE_BLOOD))
	if kind == &"fence":
		var iron := new_st()
		var g := GRATE_THICKNESS * 0.5
		var crown := func(a: float) -> float: return ARCADE_SPRING + sqrt(maxf(ARCADE_RADIUS * ARCADE_RADIUS - (1.0 - a) * (1.0 - a), 0.0))
		for i in GRATE_BARS:
			var a := ARCADE_PIER + ARCADE_RADIUS * (float(i) + 0.5) / float(GRATE_BARS)
			var bar: Vector2 = run.call(a - g, a + g)
			_prism(iron, edge, bar.x, bar.y, 0.0, crown.call(a - g) + 0.02, t * 0.5 - g, t * 0.5 + g, 0.008)
		for y: float in GRATE_CROSSBARS:
			var from := 1.0 - sqrt(maxf(ARCADE_RADIUS * ARCADE_RADIUS - pow(maxf(y + g - ARCADE_SPRING, 0.0), 2.0), 0.0)) - 0.01
			var rail: Vector2 = run.call(from, 1.0)
			_prism(iron, edge, rail.x, rail.y, y - g, y + g, t * 0.5 - g * 1.5, t * 0.5 + g * 1.5, 0.008)
		add_part(root, "Bars", iron, metal_material(IRON))
	return root

# Plan item 158, after the original's megatile 206: a blind arch whose back is broken through to the Dark Passage. Half of the hole, from
# the arch's middle: rows of stones that end where they broke, the dark behind them, and what fell out lying at its foot.
const BREACH_FOOT := 0.60          # half the hole's width at the floor
const BREACH_TOP := 1.92           # where the two halves meet
const BREACH_RING_LOST := 3        # arch stones that fell on its right side
static func _breach(root: Node3D, st: SurfaceTool, edge: int, run: Callable, rng: RandomNumberGenerator, back: float, body_top: float) -> void:
	var rows := int(ceilf(body_top / FALLEN_ROW))
	for i in rows:
		var y0 := FALLEN_ROW * i
		var y1 := minf(y0 + FALLEN_ROW, body_top)
		var up := y0 / BREACH_TOP
		var half := 0.0 if up >= 1.0 else clampf(BREACH_FOOT - 0.36 * pow(up, 1.6) + rng.randf_range(-0.07, 0.07), 0.10, 1.0 - ARCADE_PIER - 0.10)
		var row: Vector2 = run.call(ARCADE_PIER, 1.0 - half)
		_dress(DRESS_BACK * Vector2(1.0, rng.randf_range(0.94, 1.12)))
		_prism(st, edge, row.x, row.y, y0, y1, 0.02, back, COURSE_BEVEL)
		if half > 0.0 and rng.randf() < 0.55:         # a stone of the wall's inside, a little out of its row
			var stone: Vector2 = run.call(1.0 - half - 0.02, 1.0 - half + rng.randf_range(0.04, 0.11))
			_box(st, edge, stone.x, stone.y, y0 + 0.01, y1 - rng.randf_range(0.01, 0.04), 0.03, back - rng.randf_range(0.02, 0.08), 0.02)
	var dark := new_st()
	var hole: Vector2 = run.call(1.0 - BREACH_FOOT - 0.12, 1.0)
	_prism(dark, edge, hole.x, hole.y, 0.03, BREACH_TOP + 0.06, 0.0, 0.015, 0.0)
	add_part(root, "Dark", dark, cached_material("kit_breach_dark", SH_PROP, {"base_color": Color(0.020, 0.017, 0.018), "roughness": 1.0, "mottle": 0.0}))
	var fallen := new_st()
	for i in 6:
		var big := rng.randf_range(0.08, 0.15) if i < 4 else rng.randf_range(0.05, 0.08)
		var along: Vector2 = run.call(rng.randf_range(0.22, 0.80), 1.0)
		var at := _p(edge, along.x if along.x > 0.0 else along.y, big * 0.5, WALL_THICKNESS + rng.randf_range(0.10, 0.52))
		_stone(fallen, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35))), at),
			Vector3(big, big * rng.randf_range(0.45, 0.7), big * rng.randf_range(0.55, 0.85)))
	_dress(DRESS_TRIM)
	add_part(root, "Fallen", fallen, _debris_material())

# Behind an open arch, after the original's way down to King Leoric's tomb: a passage as wide and as high as the arch leads into the
# dark. In the wall's own frame: 0..2 along the edge, away from the room; the arch before it is the wall's.
const PASSAGE_DEPTH := 1.15        # in the original you see one cell of its side, then nothing
const PASSAGE_DARK := 1.2          # its end's height: more than is seen through the arch, less than is seen over the wall
const PASSAGE_TONES := [0.96, 0.78, 0.55]
const SIGHT_FALL := 0.8165         # how much lower the camera sees with every unit behind a wall: tan(30 degrees) along the floor's diagonal
static func build_passage(edge: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Passage"
	var profile := PackedVector2Array([Vector2(-ARCADE_RADIUS, 0.0)])      # from the arch's middle
	var n := ARCADE_STONES * 2
	for i in n + 1:
		var a := PI - PI * float(i) / float(n)
		profile.append(Vector2(cos(a) * ARCADE_RADIUS, ARCADE_SPRING + sin(a) * ARCADE_RADIUS))
	profile.append(Vector2(ARCADE_RADIUS, 0.0))
	var st := new_st()
	var rings := PASSAGE_TONES.size()
	for k in rings:
		var d0 := -PASSAGE_DEPTH * float(k) / float(rings)
		var d1 := -PASSAGE_DEPTH * float(k + 1) / float(rings)
		_dress(DRESS_BACK * Vector2(1.0, float(PASSAGE_TONES[k]) / DRESS_BACK.y))
		for i in profile.size() - 1:
			var p := profile[i]
			var q := profile[i + 1]
			var inward := Vector2(q.y - p.y, p.x - q.x).normalized()
			# the vault comes down with the depth, so that nobody sees it over the wall; through the arch it does not show
			var low := func(v: Vector2, d: float) -> Vector3: return _p(edge, 1.0 + v.x, minf(v.y, WALL_HEIGHT - 0.05 + SIGHT_FALL * d), d)
			RemakeMeshKit.add_polygon(st, PackedVector3Array([low.call(p, d0), low.call(q, d0), low.call(q, d1), low.call(p, d1)]), _p(edge, inward.x, inward.y, 0.0))
	_dress()
	add_part(root, "Stone", st, stone_material(0.0))
	var ground := new_st()
	RemakeMeshKit.add_polygon(ground, PackedVector3Array([_p(edge, 0.0, 0.004, 0.0), _p(edge, 2.0, 0.004, 0.0), _p(edge, 2.0, 0.004, -PASSAGE_DEPTH), _p(edge, 0.0, 0.004, -PASSAGE_DEPTH)]), Vector3.UP)
	add_part(root, "Ground", ground, floor_material(0.0))
	var dark := new_st()
	RemakeMeshKit.add_polygon(dark, PackedVector3Array([_p(edge, 0.0, 0.0, -PASSAGE_DEPTH), _p(edge, 2.0, 0.0, -PASSAGE_DEPTH),
		_p(edge, 2.0, PASSAGE_DARK, -PASSAGE_DEPTH), _p(edge, 0.0, PASSAGE_DARK, -PASSAGE_DEPTH)]), _p(edge, 0.0, 0.0, 1.0))
	add_part(root, "Dark", dark, cached("kit_passage_dark", func() -> Material:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color.BLACK
		m.disable_fog = true
		return m))
	return root

# A cell of earth between walls, as high as they are; one ground over all its cells.
const EARTH_STEPS := 4
static func build_earth(cell: Vector2i) -> Node3D:
	var root := Node3D.new()
	root.name = "Earth"
	var st := new_st()
	var at := func(i: int, k: int) -> Vector3:
		var p := Vector2(cell) + Vector2(i, k) / float(EARTH_STEPS)
		return Vector3(float(i) / EARTH_STEPS, WALL_HEIGHT - 0.07 + 0.035 * sin(p.x * 5.3 + p.y * 2.9) + 0.03 * sin(p.y * 7.1 - p.x * 3.7), float(k) / EARTH_STEPS)
	for i in EARTH_STEPS:
		for k in EARTH_STEPS:
			for tri: Array in [[at.call(i, k), at.call(i + 1, k), at.call(i + 1, k + 1)], [at.call(i, k), at.call(i + 1, k + 1), at.call(i, k + 1)]]:
				var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				RemakeMeshKit.add_polygon(st, PackedVector3Array(tri), n if n.y > 0.0 else -n)
	add_part(root, "Ground", st, cached_material("kit_block_earth" + look_key(&"wall"), SH_PROP, with_look({"base_color": Color(0.215, 0.205, 0.19), "roughness": 1.0, "mottle": 0.6}, &"wall")))
	return root

static func _earth_material() -> ShaderMaterial:
	return cached_material("kit_earth" + look_key(&"wall"), SH_PROP, with_look({"base_color": Color(0.29, 0.225, 0.19), "roughness": 1.0, "mottle": 0.75}, &"wall"))

# Half of the niche behind an arch, from the pier to the arch's middle (`al` as in _arcade_wall): the round wall, its vault, its floor.
static func _apse(st: SurfaceTool, edge: int, al: Callable, t: float) -> void:
	var at := func(side: int, w: float, y: float) -> Vector3:      # w: the arch's half width at that height
		var a := PI * 0.5 * float(side) / float(APSE_SIDES)
		return _p(edge, al.call(1.0 - w * cos(a)), y, t - APSE_DEPTH * w / ARCADE_RADIUS * sin(a))
	var rows: Array[Vector2] = [Vector2(ARCADE_RADIUS, 0.0), Vector2(ARCADE_RADIUS, ARCADE_SPRING)]      # (half width, height)
	for i in range(1, APSE_ROWS + 1):
		var a := PI * 0.5 * float(i) / float(APSE_ROWS)
		rows.append(Vector2(ARCADE_RADIUS * cos(a), ARCADE_SPRING + ARCADE_RADIUS * sin(a)))
	var heart := _p(edge, al.call(1.0), 0.0, t)
	_dress(DRESS_BACK)
	for r in rows.size() - 1:
		for i in APSE_SIDES:
			var q := PackedVector3Array([at.call(i, rows[r].x, rows[r].y), at.call(i + 1, rows[r].x, rows[r].y)])
			q.append_array(PackedVector3Array([at.call(i + 1, rows[r + 1].x, rows[r + 1].y), at.call(i, rows[r + 1].x, rows[r + 1].y)]))
			var n := (q[1] - q[0]).cross(q[3] - q[0] if rows[r + 1].x > 0.001 else q[2] - q[0])
			var to := heart + Vector3(0.0, minf(q[0].y, ARCADE_SPRING), 0.0) - q[0]
			RemakeMeshKit.add_polygon(st, q, n if n.dot(to) > 0.0 else -n)
	_dress(DRESS_TRIM * Vector2(1.0, 0.8))
	for i in APSE_SIDES:
		var up := Vector3(0.0, 0.015, 0.0)
		RemakeMeshKit.add_polygon(st, PackedVector3Array([heart + up, at.call(i, ARCADE_RADIUS, up.y), at.call(i + 1, ARCADE_RADIUS, up.y)]), Vector3.UP)

# The pier that closes a corner of the Cathedral's walls, after the original: a round shaft on a square foot, its capital,
# and the wall's stone above (the Crypt's: _crypt_pier()). It fills the square between a wall that comes along x and one along y, both from behind.
static func build_corner(seed: int) -> Node3D:
	var rng := seeded_rng(seed, 0, 5)
	var root := Node3D.new()
	root.name = "CathedralCorner"
	var st := new_st()
	var t := WALL_THICKNESS
	var foot := PLINTH_HEIGHT * 0.55
	var block := func(y0: float, y1: float, proud: float, bevel: float) -> void: _prism(st, Edge.NE, 0.0, t + proud, y0, y1, 0.0, t + proud, bevel)
	if theme == THEME_CRYPT:   # the pillar that stands free there, its faces in line with the piers'
		_crypt_pier(st, Vector2.ONE * (t + CRYPT_PIER - CRYPT_SHAFT_WIDE.y))
		add_part(root, "Stone", st, stone_material(0.0))
		return root
	_dress(DRESS_TRIM * Vector2(1.0, 0.92))
	block.call(0.0, foot, PLINTH_PROUD, 0.03)
	_dress(DRESS_TRIM)
	RemakeMeshKit.add_cylinder(st, Vector3(t * 0.5, foot, t * 0.5), t * 0.56, t * 0.53, 0.07, 14)
	RemakeMeshKit.add_cylinder(st, Vector3(t * 0.5, foot + 0.07, t * 0.5), t * 0.52, t * 0.49, ARCADE_SPRING - 0.21 - foot, 14)
	block.call(ARCADE_SPRING - 0.14, ARCADE_SPRING - 0.01, 0.085, 0.03)
	_dress(DRESS_FACE)
	block.call(ARCADE_SPRING - 0.01, WALL_HEIGHT - CORNICE_HEIGHT, 0.0, 0.0)
	_dress(DRESS_TRIM)
	block.call(WALL_HEIGHT - CORNICE_HEIGHT, WALL_HEIGHT, CORNICE_PROUD, 0.03)
	_dress()
	add_part(root, "Stone", st, stone_material(BASE_BLOOD if rng.randf() < 0.8 else 0.4))
	return root

# Clustered Gothic column on the corner: four shafts round a core, moulded base, flared capital, abacus.
static func build_column(seed: int) -> Node3D:
	if theme == THEME_CATACOMBS:
		return _squat_pier(seed, CATACOMBS_PILLAR_R, CATACOMBS_PILLAR_AT)
	if theme == THEME_CAVES:
		return _rock_pillar(seed)
	if theme == THEME_HIVE:
		return _hive_pillar(seed)
	if theme == THEME_CRYPT:
		return _crypt_pillar(seed)
	if theme == THEME_HELL:   # item 80: no more demon totems; a Hell pier is a bone column (the builder draws tusks)
		return build_wall_cap(seed)
	var rng := seeded_rng(seed, 0, 2)
	var h := WALL_HEIGHT
	var root := Node3D.new()
	root.name = "CathedralColumn"
	var st := new_st()
	_dress(DRESS_TRIM * Vector2(1.0, 0.9))
	RemakeMeshKit.add_bevel_box(st, Vector3(0.0, 0.11, 0.0), Vector3(0.56, 0.22, 0.56), 0.035)
	RemakeMeshKit.add_cylinder(st, Vector3(0.0, 0.22, 0.0), 0.25, 0.20, 0.09, 16)
	var shaft_y0 := 0.31
	var shaft_y1 := h - 0.40
	RemakeMeshKit.add_cylinder(st, Vector3(0.0, shaft_y0, 0.0), 0.13, 0.13, shaft_y1 - shaft_y0, 14)
	for d in [Vector3(0.125, 0, 0), Vector3(-0.125, 0, 0), Vector3(0, 0, 0.125), Vector3(0, 0, -0.125)]:
		var off: Vector3 = d
		RemakeMeshKit.add_cylinder(st, off + Vector3(0.0, shaft_y0, 0.0), 0.072, 0.072, shaft_y1 - shaft_y0, 10)
		# each shaft has its own small base ring
		RemakeMeshKit.add_cylinder(st, off + Vector3(0.0, shaft_y0, 0.0), 0.088, 0.078, 0.05, 10)
	# annulet ring binding the cluster
	RemakeMeshKit.add_cylinder(st, Vector3(0.0, rng.randf_range(1.05, 1.35), 0.0), 0.215, 0.215, 0.045, 16)
	# capital: necking, flared bell, heavy abacus
	RemakeMeshKit.add_cylinder(st, Vector3(0.0, shaft_y1, 0.0), 0.22, 0.22, 0.05, 16)
	RemakeMeshKit.add_cylinder(st, Vector3(0.0, shaft_y1 + 0.05, 0.0), 0.20, 0.275, 0.19, 16)
	RemakeMeshKit.add_bevel_box(st, Vector3(0.0, h - 0.08, 0.0), Vector3(0.58, 0.16, 0.58), 0.03)
	_dress()
	add_part(root, "Stone", st, stone_material(BASE_BLOOD if rng.randf() < 0.7 else 0.45))
	return root

# Pointed arch spanning the edge: piers, a two-centred arch cut through the wall, archivolt and imposts on the
# room face, the cornice running over it.
static func build_arch(edge: int, seed: int) -> Node3D:
	var rng := seeded_rng(seed, edge, 3)
	var h := WALL_HEIGHT
	var t := WALL_THICKNESS
	var body_top := h - CORNICE_HEIGHT
	if theme == THEME_CAVES or theme == THEME_HIVE:
		return _rock_arch(edge, seed)
	if theme == THEME_HELL:   # an opening in a spine fence: two ribs arching over it
		return _spine_arch(edge, seed)
	var root := Node3D.new()
	root.name = "CathedralArch"
	var st := new_st()
	# Catacombs: a round (Romanesque) arch, radius half the span, springing lower so the crown sits where the
	# Cathedral's pointed apex does
	var is_round := theme == THEME_CATACOMBS
	var r := (ARCH_A1 - ARCH_A0) * 0.5 if is_round else ARCH_RADIUS
	var spring := ARCH_SPRING + _arch_rise(ARCH_A0, ARCH_A1, ARCH_RADIUS) - r if is_round else ARCH_SPRING
	_dress(DRESS_FACE)
	_piers(st, edge, ARCH_A0, ARCH_A1, body_top, t)
	_pointed_head(st, edge, ARCH_A0, ARCH_A1, spring, r, body_top, 0.0, t, 12 if is_round else 10)
	_dress(DRESS_TRIM)
	_archivolt(st, edge, ARCH_A0, ARCH_A1, spring, r, ARCHIVOLT_WIDTH * (1.6 if is_round else 1.0), t, ARCHIVOLT_PROUD, 12 if is_round else 10)
	for a in [[ARCH_A0 - 0.09, ARCH_A0 + 0.015], [ARCH_A1 - 0.015, ARCH_A1 + 0.09]]:   # imposts
		var ia0: float = a[0]
		var ia1: float = a[1]
		_box(st, edge, ia0, ia1, spring - 0.13, spring, -0.0, t + 0.055, 0.02)
	_prism(st, edge, 0.0, 1.0, body_top, h, 0.0, t + CORNICE_PROUD, 0.03)
	_dress(DRESS_FACE)
	# a worn block or two on the piers
	for side in [0, 1]:
		if rng.randf() < 0.6:
			var py0 := PLINTH_HEIGHT + COURSE_HEIGHT * float(rng.randi() % 2)
			var pa0 := 0.0 if side == 0 else ARCH_A1
			var pa1 := ARCH_A0 if side == 0 else 1.0
			_box(st, edge, pa0 + 0.01, pa1 - 0.01, py0 + 0.012, py0 + COURSE_HEIGHT - 0.012, t - 0.04, t + 0.02, 0.02)
	_dress()
	add_part(root, "Stone", st, stone_material(BASE_BLOOD if rng.randf() < 0.75 else 0.5))
	return root

# Plan item 118, the Catacombs: a third (`part` 0 to 2) of the arch from a column to the next column or wall, three cells on
# (piece_structure.gd ARCADES). One flat round arch over all three, its ends inside what it springs from; one walks under it.
const ARCADE_FROM := -0.30         # where the opening begins: at the column before the first cell
const ARCADE_TO := 2.94
const ARCADE_FOOT := -0.66         # the stone goes on into that column
const ARCADE_SPRINGS := 1.20
const ARCADE_RISE := 0.80
const ARCADE_SEGMENTS := 6         # in one cell
static func build_arcade(edge: int, part: int, seed: int) -> Node3D:
	var rng := seeded_rng(seed, edge, 45)
	var root := Node3D.new()
	root.name = "CatacombsArcade"
	var st := new_st()
	var t := WALL_THICKNESS
	var top := WALL_HEIGHT - CORNICE_HEIGHT
	var under := func(a: float) -> float:
		var u := clampf((a - (ARCADE_FROM + ARCADE_TO) * 0.5) / ((ARCADE_TO - ARCADE_FROM) * 0.5), -1.0, 1.0)
		return ARCADE_SPRINGS + ARCADE_RISE * sqrt(1.0 - u * u)
	# the cuts along the arch: close together at its feet, where it is steep
	var cuts := PackedFloat32Array()
	for i in ARCADE_SEGMENTS + 1:
		cuts.append(part + float(i) / float(ARCADE_SEGMENTS))
	if part == 0:
		cuts = PackedFloat32Array([ARCADE_FOOT, ARCADE_FROM, ARCADE_FROM + 0.04, ARCADE_FROM + 0.14]) + cuts
	elif part == 2:
		cuts.resize(cuts.size() - 1)
		cuts.append_array([ARCADE_TO - 0.04, ARCADE_TO, 3.0])
	for i in cuts.size() - 1:
		var a := cuts[i] - part
		var b := cuts[i + 1] - part
		var ya: float = under.call(cuts[i])
		var yb: float = under.call(cuts[i + 1])
		var n := Vector2(yb - ya, a - b).normalized()
		for face: Array in [[t, 1.0], [0.0, -1.0]]:
			RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, a, ya, face[0]), _p(edge, b, yb, face[0]), _p(edge, b, top, face[0]), _p(edge, a, top, face[0])]), _p(edge, 0.0, 0.0, face[1]))
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, a, ya, 0.0), _p(edge, b, yb, 0.0), _p(edge, b, yb, t), _p(edge, a, ya, t)]), _p(edge, n.x, n.y, 0.0))
		if cuts[i] < ARCADE_FROM or cuts[i + 1] > ARCADE_TO + 0.001:
			continue
		# the arch stones, a little proud of the face
		var w := 0.15 * rng.randf_range(0.9, 1.1)
		var d := t + rng.randf_range(0.025, 0.045)
		var ring := [Vector2(a, ya), Vector2(b, yb), Vector2(b, yb) - n * w, Vector2(a, ya) - n * w]
		RemakeMeshKit.add_polygon(st, PackedVector3Array(ring.map(func(v: Vector2) -> Vector3: return _p(edge, v.x, minf(v.y, top), d))), _p(edge, 0.0, 0.0, 1.0))
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, ring[3].x, minf(ring[3].y, top), t), _p(edge, ring[2].x, minf(ring[2].y, top), t),
			_p(edge, ring[2].x, minf(ring[2].y, top), d), _p(edge, ring[3].x, minf(ring[3].y, top), d)]), _p(edge, -n.x, -n.y, 0.0))
	_prism(st, edge, ARCADE_FOOT if part == 0 else 0.0, 1.0, top, WALL_HEIGHT, -0.02, t + CORNICE_PROUD, 0.03)
	if part == 0:
		_box(st, edge, ARCADE_FROM - 0.05, ARCADE_FROM + 0.07, ARCADE_SPRINGS - 0.13, ARCADE_SPRINGS + 0.01, -0.02, t + 0.05, 0.02)
	elif part == 2:
		_box(st, edge, 0.84, 1.0, ARCADE_SPRINGS - 0.13, ARCADE_SPRINGS + 0.01, -0.02, t + 0.05, 0.02)
	add_part(root, "Stone", st, stone_material(BASE_BLOOD))
	return root

# Square-headed doorway: piers, lintel and a proud surround of alternating quoins with a keystone.
static func build_door_frame(edge: int, seed: int) -> Node3D:
	if theme == THEME_CATHEDRAL:
		return _church_bay(edge, seed, true)
	if theme == THEME_CRYPT:
		return _crypt_door_frame(edge)
	var rng := seeded_rng(seed, edge, 4)
	var h := WALL_HEIGHT
	var t := WALL_THICKNESS
	var body_top := h - CORNICE_HEIGHT
	var root := Node3D.new()
	root.name = "CathedralDoorFrame"
	var st := new_st()
	_dress(DRESS_FACE)
	_piers(st, edge, DOOR_A0, DOOR_A1, body_top, t)
	_prism(st, edge, DOOR_A0, DOOR_A1, DOOR_HEIGHT, body_top, 0.0, t, COURSE_BEVEL)   # wall over the lintel
	_dress(DRESS_TRIM)
	_prism(st, edge, 0.0, 1.0, body_top, h, 0.0, t + CORNICE_PROUD, 0.03)
	# quoined surround on the room face
	var y := 0.0
	var long := rng.randf() < 0.5
	while y < DOOR_HEIGHT - 0.01:
		var qh := minf(0.30 if long else 0.22, DOOR_HEIGHT - y)
		var qw := 0.13 if long else 0.085
		_box(st, edge, DOOR_A0 - qw, DOOR_A0, y + 0.006, y + qh - 0.006, t - 0.03, t + 0.045, 0.018)
		_box(st, edge, DOOR_A1, DOOR_A1 + qw, y + 0.006, y + qh - 0.006, t - 0.03, t + 0.045, 0.018)
		y += qh
		long = not long
	_box(st, edge, DOOR_A0 - 0.13, DOOR_A1 + 0.13, DOOR_HEIGHT, DOOR_LINTEL_TOP, t - 0.03, t + 0.055, 0.02)    # lintel
	_box(st, edge, 0.44, 0.56, DOOR_HEIGHT - 0.015, DOOR_KEYSTONE_TOP, t - 0.03, t + 0.07, 0.018)              # keystone
	_box(st, edge, DOOR_A0, DOOR_A1, 0.0, 0.035, 0.0, t, 0.01)                                                  # threshold
	_dress()
	add_part(root, "Stone", st, stone_material(BASE_BLOOD if rng.randf() < 0.7 else 0.5))
	return root

# Heavy barred oak door for build_door_frame's opening. The returned root sits at the cell corner; its child
# "Hinge" sits on the hinge line and carries the leaf, so set_door_open() turns it about y. Open, the leaf
# swings into the cell (towards +depth).
static func build_door_leaf(edge: int, seed: int) -> Node3D:
	if theme == THEME_CATHEDRAL:
		return _church_leaf(edge, seed)
	if theme == THEME_CRYPT:
		return _crypt_leaf(edge)
	var rng := seeded_rng(seed, edge, 5)
	var t := WALL_THICKNESS
	var w := DOOR_A1 - DOOR_A0 - 0.02
	var lh := DOOR_HEIGHT - 0.02
	var ht := LEAF_THICKNESS * 0.5
	var root := Node3D.new()
	root.name = "CathedralDoorLeaf"
	var hinge := Node3D.new()
	hinge.name = "Hinge"
	hinge.position = _p(edge, DOOR_A0 + 0.01, 0.0, t * 0.5)
	# NE: the leaf runs along +x and swings to +z (yaw -90); NW: along +z, swings to +x (yaw +90)
	hinge.set_meta("open_sign", -1.0 if edge == Edge.NE else 1.0)
	root.add_child(hinge)
	var wood := new_st()
	var planks := 5
	var pw := w / float(planks)
	for i in planks:
		var a0 := float(i) * pw
		var top := lh - rng.randf_range(0.0, 0.03)
		var dj := rng.randf_range(-0.004, 0.004)
		_box(wood, edge, a0 + 0.003, a0 + pw - 0.003, 0.03, top, -ht + dj, ht + dj, 0.008)
	add_part(hinge, "Planks", wood, wood_material(OAK))
	var iron := new_st()
	for sy in [0.145, 0.49, 0.83]:   # three straps at the same fractions of the leaf as at the old 1.93
		var y0: float = sy * lh
		for face in [1.0, -1.0]:
			var f: float = face
			var d0 := ht * f
			var d1 := (ht + 0.014) * f
			_box(iron, edge, 0.015, w - 0.015, y0, y0 + 0.075, minf(d0, d1), maxf(d0, d1), 0.004)
		# studs on the room face
		var a := 0.06
		while a < w - 0.04:
			_box(iron, edge, a - 0.012, a + 0.012, y0 + 0.026, y0 + 0.05, ht + 0.012, ht + 0.026, 0.005)
			a += 0.12
	# ring pull: a square iron ring
	var ra := w - 0.13
	var ry := lh * 0.52
	_box(iron, edge, ra - 0.045, ra + 0.045, ry - 0.045, ry - 0.033, ht + 0.03, ht + 0.042, 0.003)
	_box(iron, edge, ra - 0.045, ra + 0.045, ry + 0.033, ry + 0.045, ht + 0.03, ht + 0.042, 0.003)
	_box(iron, edge, ra - 0.045, ra - 0.033, ry - 0.045, ry + 0.045, ht + 0.03, ht + 0.042, 0.003)
	_box(iron, edge, ra + 0.033, ra + 0.045, ry - 0.045, ry + 0.045, ht + 0.03, ht + 0.042, 0.003)
	_box(iron, edge, ra - 0.012, ra + 0.012, ry + 0.03, ry + 0.06, ht, ht + 0.035, 0.003)   # staple
	add_part(hinge, "Iron", iron, metal_material(IRON))
	return root

# The Cathedral's door, after the original (owner 2026-12-27): round-headed, in an arch of the arcade, of reddish planks held by three
# battens, with an iron ring. The original's is one cell wide under an arch of two; here the arch is as high as every door's opening
# (DOOR_HEIGHT, item 77), so the megatile has two narrow ones: the doorway, and beside it a blind one (`open` false, variant &"door_bay").
const CHURCH_DOOR_RADIUS := 0.39
const CHURCH_DOOR_SPRING := DOOR_HEIGHT - CHURCH_DOOR_RADIUS
const CHURCH_DOOR_RING := 0.085
const CHURCH_OAK := Color(0.235, 0.160, 0.145)
const CHURCH_BATTEN := Color(0.325, 0.228, 0.205)
static func _church_bay(edge: int, seed: int, open: bool) -> Node3D:
	var rng := seeded_rng(seed, edge, 4)
	var root := Node3D.new()
	root.name = "CathedralDoorFrame" if open else "CathedralDoorBay"
	var st := new_st()
	var t := WALL_THICKNESS
	var r := CHURCH_DOOR_RADIUS
	var ys := CHURCH_DOOR_SPRING
	var back := 0.0 if open else t - ARCADE_RECESS
	var body_top := WALL_HEIGHT - CORNICE_HEIGHT
	var foot := PLINTH_HEIGHT * 0.55
	for side in 2:
		var pier := Vector2(0.0, 0.5 - r) if side == 0 else Vector2(0.5 + r, 1.0)
		_dress(DRESS_FACE)
		_prism(st, edge, pier.x, pier.y, foot, body_top, 0.0, t, 0.0)
		_dress(DRESS_TRIM * Vector2(1.0, 0.92))
		if open:
			_prism(st, edge, pier.x, pier.y, 0.0, foot, 0.0, t + PLINTH_PROUD, 0.03)
		_dress(DRESS_TRIM)
		_prism(st, edge, pier.x + (0.02 if side == 1 else 0.0), pier.y - (0.02 if side == 0 else 0.0), foot, ys - 0.11, t - 0.02, t + 0.04, 0.015)
		_prism(st, edge, pier.x, pier.y, ys - 0.12, ys - 0.01, back, t + 0.075, 0.025)   # the capital the arch springs from
	if open:
		_dress(DRESS_TRIM * Vector2(1.0, 0.92))
		_prism(st, edge, 0.5 - r, 0.5 + r, 0.0, 0.018, 0.0, t, 0.0)
	else:
		_dress(DRESS_TRIM * Vector2(1.0, 0.92))
		_prism(st, edge, 0.0, 1.0, 0.0, foot, 0.0, t + PLINTH_PROUD, 0.03)
		_dress(DRESS_BACK)
		_prism(st, edge, 0.5 - r, 0.5 + r, foot, body_top, 0.0, back, 0.0)
	var at := func(a: float, k: float) -> Vector2: return Vector2(0.5 + k * cos(a), ys + k * sin(a))
	var n := 14
	_dress(DRESS_FACE)
	for i in n:   # the wall over the arch and its underside
		var a0 := PI * float(i) / float(n)
		var a1 := PI * float(i + 1) / float(n)
		var p: Vector2 = at.call(a0, r)
		var q: Vector2 = at.call(a1, r)
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, p.x, p.y, t), _p(edge, q.x, q.y, t), _p(edge, q.x, body_top, t), _p(edge, p.x, body_top, t)]), _p(edge, 0.0, 0.0, 1.0))
		var mid := (a0 + a1) * 0.5
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, p.x, p.y, back), _p(edge, q.x, q.y, back), _p(edge, q.x, q.y, t), _p(edge, p.x, p.y, t)]), _p(edge, -cos(mid), -sin(mid), 0.0))
	var stones := 9
	for i in stones:
		_dress(DRESS_TRIM * Vector2(1.0, rng.randf_range(0.88, 1.08)))
		var a0 := PI * float(i) / float(stones) + 0.02
		var a1 := PI * float(i + 1) / float(stones) - 0.02
		var df := t + rng.randf_range(0.035, 0.055)
		var ring := PackedVector2Array([at.call(a0, r), at.call((a0 + a1) * 0.5, r), at.call(a1, r), at.call(a1, r + CHURCH_DOOR_RING), at.call((a0 + a1) * 0.5, r + CHURCH_DOOR_RING), at.call(a0, r + CHURCH_DOOR_RING)])
		for half: Array in [[0, 1, 4, 5], [1, 2, 3, 4]]:
			var face := PackedVector3Array()
			for k: int in half:
				face.append(_p(edge, ring[k].x, ring[k].y, df))
			RemakeMeshKit.add_polygon(st, face, _p(edge, 0.0, 0.0, 1.0))
		var cen: Vector2 = at.call((a0 + a1) * 0.5, r + CHURCH_DOOR_RING * 0.5)
		for k in 6:
			var u := ring[k]
			var w := ring[(k + 1) % 6]
			var e := (w - u).normalized()
			var nn := Vector2(e.y, -e.x)
			nn = nn if nn.dot((u + w) * 0.5 - cen) > 0.0 else -nn
			RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, u.x, u.y, df), _p(edge, w.x, w.y, df), _p(edge, w.x, w.y, t - 0.01), _p(edge, u.x, u.y, t - 0.01)]), _p(edge, nn.x, nn.y, 0.0))
	_dress(DRESS_TRIM)
	_prism(st, edge, 0.0, 1.0, body_top, WALL_HEIGHT, 0.0, t + CORNICE_PROUD, 0.03)
	_dress()
	add_part(root, "Stone", st, stone_material(BASE_BLOOD))
	return root

static func _church_leaf(edge: int, seed: int) -> Node3D:
	var rng := seeded_rng(seed, edge, 5)
	var ht := LEAF_THICKNESS * 0.5
	var r := CHURCH_DOOR_RADIUS - 0.01
	var w := r * 2.0
	var root := Node3D.new()
	root.name = "CathedralDoorLeaf"
	var hinge := Node3D.new()
	hinge.name = "Hinge"
	hinge.position = _p(edge, 0.5 - r, 0.0, WALL_THICKNESS * 0.62)
	hinge.set_meta("open_sign", -1.0 if edge == Edge.NE else 1.0)   # as in build_door_leaf()
	root.add_child(hinge)
	var top := func(a: float) -> float: return CHURCH_DOOR_SPRING + sqrt(maxf(r * r - (a - r) * (a - r), 0.0))
	var wood := new_st()
	var planks := 5
	for i in planks:
		var a0 := w * float(i) / float(planks) + 0.004
		var a1 := w * float(i + 1) / float(planks) - 0.004
		var d := ht + rng.randf_range(-0.006, 0.006)
		var shape := PackedVector2Array([Vector2(a0, 0.03), Vector2(a1, 0.03)])
		for k in 5:
			var a := lerpf(a1, a0, float(k) / 4.0)
			shape.append(Vector2(a, top.call(a)))
		_board(wood, edge, shape, -d, d)
	add_part(hinge, "Planks", wood, wood_material(CHURCH_OAK))
	var bar := new_st()
	for y: float in [0.24, 0.98, 1.66]:
		_box(bar, edge, 0.012, w - 0.012, y, y + 0.115, ht - 0.005, ht + 0.032, 0.008)
	add_part(hinge, "Battens", bar, wood_material(CHURCH_BATTEN))
	var iron := new_st()
	for y: float in [0.24, 0.98, 1.66]:
		for i in planks:
			var a := w * (float(i) + 0.5) / float(planks)
			_box(iron, edge, a - 0.013, a + 0.013, y + 0.044, y + 0.070, ht + 0.028, ht + 0.042, 0.005)
	var ring := Vector2(w - 0.13, 0.84)
	for i in 10:   # the ring hangs from its staple
		var a0 := TAU * float(i) / 10.0
		var a1 := TAU * float(i + 1) / 10.0
		var q := PackedVector2Array([ring + Vector2(cos(a0), sin(a0)) * 0.052, ring + Vector2(cos(a1), sin(a1)) * 0.052, ring + Vector2(cos(a1), sin(a1)) * 0.076, ring + Vector2(cos(a0), sin(a0)) * 0.076])
		_board(iron, edge, q, ht + 0.020, ht + 0.042)
	_box(iron, edge, ring.x - 0.022, ring.x + 0.022, ring.y + 0.045, ring.y + 0.100, ht - 0.005, ht + 0.050, 0.006)
	add_part(hinge, "Iron", iron, metal_material(IRON))
	return root

# A flat convex shape (along the edge, height) with its two faces and its rim.
static func _board(st: SurfaceTool, edge: int, shape: PackedVector2Array, d0: float, d1: float) -> void:
	var cen := Vector2.ZERO
	for p in shape:
		cen += p / float(shape.size())
	for d: float in [d0, d1]:
		var face := PackedVector3Array()
		for p in shape:
			face.append(_p(edge, p.x, p.y, d))
		RemakeMeshKit.add_polygon(st, face, _p(edge, 0.0, 0.0, 1.0 if d == d1 else -1.0))
	for k in shape.size():
		var u := shape[k]
		var v := shape[(k + 1) % shape.size()]
		var e := (v - u).normalized()
		var n := Vector2(e.y, -e.x)
		n = n if n.dot((u + v) * 0.5 - cen) > 0.0 else -n
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, u.x, u.y, d0), _p(edge, v.x, v.y, d0), _p(edge, v.x, v.y, d1), _p(edge, u.x, u.y, d1)]), _p(edge, n.x, n.y, 0.0))

# Swing a door leaf: t = 0 closed .. 1 open (90 degrees into the cell).
static func set_door_open(leaf: Node3D, t: float) -> void:
	var hinge := leaf.get_node_or_null("Hinge") as Node3D
	if hinge == null:
		return
	var sign_v: float = hinge.get_meta("open_sign", 1.0)
	hinge.rotation = Vector3(0.0, deg_to_rad(90.0) * clampf(t, 0.0, 1.0) * sign_v, 0.0)

# A pool's cell: the liquid, and where solid cells adjoin the level's own ground breaking off over it (shore_kit.gd, plan item 95).
# kind: &"lava" or &"water". `shore`: the 8 neighbours that are not this liquid, as bits (SHORE_DIRS order). `cell`: its place, the
# edge's shape comes from it and runs on into the next cell's.
const Shore = preload("res://scripts/remake/dungeon/shore_kit.gd")
const LIQUID_Y := Shore.LIQUID_Y
const SHORE_DIRS: Array[Vector2i] = Shore.DIRS
static func build_liquid(kind: StringName, _seed: int, shore: int = 0, cell := Vector2i.ZERO) -> Node3D:
	var root := Node3D.new()
	root.name = "CavesLava" if kind == &"lava" else "CavesWater"
	var parts := Shore.build(cell, shore)
	_add_arrays(root, "Liquid", parts["liquid"], liquid_material(kind)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not (parts["bank"][0] as PackedVector3Array).is_empty():
		_add_arrays(root, "Bank", parts["bank"], bank_material(kind))
	return root

static func _add_arrays(parent: Node3D, part_name: String, a: Array, mat: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = a[0]
	arrays[Mesh.ARRAY_NORMAL] = a[1]
	arrays[Mesh.ARRAY_TEX_UV] = a[2]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	return mi

# The pool surface's material for this theme. As bright as the original's (plan item 96): on the screen, at the plain gamma, the
# averages are those of its palettes, lava (204, 82, 0) and in the Crypt (199, 72, 13), Hell's sea (94, 0, 0), acid (31, 65, 25).
## Liquids, flames and what one sees through: never part of a phone's still picture (still_picture.gd). Hell's embers in the
## joints stand still there.
const MOVING := ["remake_lava.gdshader", "remake_water.gdshader", "remake_fire.gdshader"]
static func moves(m: Material) -> bool:
	if m is BaseMaterial3D:
		return (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	return m is ShaderMaterial and (m as ShaderMaterial).shader.resource_path.get_file() in MOVING

static func liquid_material(kind: StringName) -> Material:
	if kind == &"lava" and theme == THEME_HELL:   # the original's blood-red sea: thin red veins on black
		return cached_material("kit_lava_hell", SH_LAVA, {"pool": 1.0, "melt_dark": Vector3(0.12, 0.0, 0.0), "melt_hot": Vector3(0.70, 0.0, 0.0),
			"melt_core": Vector3(0.95, 0.06, 0.03), "crust_color": Vector3(0.030, 0.0, 0.0), "veins": 1.0, "glow": 1.0})
	if kind == &"lava":
		return cached_material("kit_lava_%s" % theme, SH_LAVA, _lava_look().merged({"pool": 1.0}))
	if theme == THEME_HIVE:   # the Hive's green acid; the engine draws it fully bright in the dark (lighting.cpp)
		return cached_material("kit_acid" + look_key(&"pool"), SH_WATER, with_look({"deep_color": Vector3(0.080, 0.195, 0.070), "shallow_color": Vector3(0.225, 0.335, 0.170),
			"own_light": 0.65, "bubbles": 1.0, "swirl": 1.0}, &"pool", ["deep_color", "shallow_color"]))
	return cached_material("kit_water", SH_WATER, {"bubbles": 0.35, "swirl": 0.5, "clean": maxf(water_clean, 0.0)})

static func _lava_look() -> Dictionary:
	if theme == THEME_CRYPT:   # l5base palette
		return {"melt_dark": Vector3(0.58, 0.075, 0.010), "melt_hot": Vector3(0.80, 0.220, 0.025), "melt_core": Vector3(0.98, 0.420, 0.040), "glow": 1.0}
	return {"melt_dark": Vector3(0.58, 0.055, 0.0), "melt_hot": Vector3(0.84, 0.235, 0.004), "melt_core": Vector3(0.95, 0.460, 0.020), "glow": 1.05}

# Lava let into stone (the Crypt's stairs, its lamps): the same melt, without a bank.
static func channel_lava() -> Material:
	return cached_material("lava_channel_%s" % theme, SH_LAVA, _lava_look())

# The Poisoned Water clears when its quest is done, as the engine's palette does (StartPWaterPurify). 0 foul .. 1 clean; below 0:
# a level just built, which shows its state at once.
static var water_clean := -1.0
static func clear_water(step: float, done: bool) -> void:
	var goal := 1.0 if done else 0.0
	var next := goal if water_clean < 0.0 else move_toward(water_clean, goal, step)
	if next != water_clean:
		water_clean = next
		(liquid_material(&"water") as ShaderMaterial).set_shader_parameter("clean", next)

# The ground at a pool's edge: the level's floor, burnt or wet towards the liquid, lit from below by lava and acid.
static func bank_material(kind: StringName) -> ShaderMaterial:
	var params: Dictionary = with_look(THEME_FLOOR[theme], &"floor")
	params["blood_amount"] = 0.1 if theme == THEME_HELL else 0.0
	params["shore"] = 1.0 if kind == &"lava" else 2.0
	params["shore_glow"] = Vector3.ZERO
	if kind == &"lava":
		params["shore_glow"] = Vector3(0.85, 0.03, 0.01) if theme == THEME_HELL else Vector3(1.0, 0.36, 0.05)
	elif theme == THEME_HIVE:
		params["shore_glow"] = Vector3(0.10, 0.30, 0.05)
	return cached_material("bank_%s_%s%s" % [theme, kind, look_key(&"floor")], SH_FLOOR, params)

# 1 x 1 floor slab, top at y = 0 (flagstones, cracks, puddles and blood are the material's), with the odd
# loose pebble. blood: 0..1, the clotted-stain amount.
static func build_floor(seed: int, blood: float) -> Node3D:
	var rng := seeded_rng(seed, 0, 6)
	var root := Node3D.new()
	root.name = "CathedralFloor"
	var st := new_st()
	RemakeMeshKit.add_bevel_box(st, Vector3(0.5, -0.0225, 0.5), Vector3(1.0, 0.045, 1.0), 0.0)
	add_part(root, "Floor", st, floor_material(blood))
	var n := rng.randi() % 3
	if n > 0:
		var rubble := new_st()
		for i in n:
			var p := Vector3(rng.randf_range(0.12, 0.88), 0.004, rng.randf_range(0.12, 0.88))
			var r := rng.randf_range(0.025, 0.045)
			RemakeMeshKit.add_blob(rubble, p, Vector3(r, 0.014, r * rng.randf_range(0.7, 1.1)), rng, 1, 0.25)
		add_part(root, "Rubble", rubble, stone_material(BASE_BLOOD))
	return root

# Plan item 114: stones on a cell's floor, `amount` 1 to 10 (piece_dressing.gd). They lie low, people walk over them; before a wall
# (`walls`: its edges) the thick of them is heaped against its foot.
static func build_rubble(seed: int, amount: int, walls: Array) -> Node3D:
	var rng := seeded_rng(seed, 0, 41)
	var root := Node3D.new()
	root.name = "Rubble"
	var st := new_st()
	var heap := not walls.is_empty() and amount >= 5
	var k := 1.35 if theme == THEME_CATHEDRAL else 1.0   # its mist lies over the floor
	_dress(DRESS_TRIM)
	for i in 2 + amount * (3 if heap else 2):
		var big := i < amount * (1.7 if heap else 0.7)
		var r := (rng.randf_range(0.055, 0.095) if big else rng.randf_range(0.022, 0.045)) * k
		if heap and big:                          # what fell out of the wall is its stones
			r = rng.randf_range(0.075, 0.125)
		var p := Vector3(rng.randf_range(0.14, 0.86), r * 0.45, rng.randf_range(0.14, 0.86))
		if heap:
			var out := WALL_THICKNESS + 0.10 + 0.5 * rng.randf() * (rng.randf() if i % 3 > 0 else 1.0)
			var edge: int = walls[i % walls.size()]
			p = _p(edge, clampf(0.5 + rng.randfn(0.0, 0.20), 0.14, 0.86), 0.0, out)
			p.y = r * 0.45 + maxf(0.0, 0.40 - (out - WALL_THICKNESS) * 1.15) * (rng.randf_range(0.3, 1.0) if big else rng.randf_range(0.0, 0.8)) * amount * 0.1
		if big:
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.45, 0.45), rng.randf() * TAU, rng.randf_range(-0.45, 0.45)))
			_stone(st, Transform3D(b, p), Vector3(r, r * rng.randf_range(0.5, 0.75), r * rng.randf_range(0.6, 0.9)))
		else:
			RemakeMeshKit.add_blob(st, p, Vector3(r, r * 0.6, r * rng.randf_range(0.7, 1.0)), rng, 0, 0.3)
	_dress()
	# the walls' stone has its courses drawn on it: on a stone this small they are only dirt
	add_part(root, "Rubble", st, stone_material(BASE_BLOOD) if theme != THEME_CATACOMBS else _debris_material())
	return root

static func _debris_material() -> ShaderMaterial:
	return cached_material("kit_debris" + look_key(&"wall"), SH_PROP, with_look({"base_color": Color(0.405, 0.375, 0.35), "roughness": 0.95, "mottle": 0.4}, &"wall"))

# Plan item 118: a cell of the floor of bones in the Chamber of Bone, `amount` 1 to 10: long bones lying over each other, ribs, a skull.
static func build_bones(seed: int, amount: int) -> Node3D:
	var rng := seeded_rng(seed, 0, 43)
	var root := Node3D.new()
	root.name = "BoneFloor"
	var st := new_st()
	var dark := new_st()
	var places := []                              # a place each in a grid of five, or a cell's bones make a heap in its middle
	for i in 25:
		places.append(i)
	for i in amount * 2:
		var pick: int = places.pop_at(rng.randi() % places.size())
		var l := rng.randf_range(0.09, 0.18)
		var r := l * rng.randf_range(0.10, 0.15)
		var yaw := rng.randf() * TAU
		var b := Basis.from_euler(Vector3(0.0, yaw, rng.randf_range(-0.16, 0.16)))
		var p := Vector3((pick % 5 + rng.randf()) * 0.2, r + rng.randf() * 0.010 * amount, (pick / 5 + rng.randf()) * 0.2)
		_stone(st, Transform3D(b, p), Vector3(l, r, r))
		for e: float in [-1.0, 1.0]:
			_stone(st, Transform3D(b, p + b.x * l * 0.92 * e), Vector3(r * 1.5, r * 1.3, r * 2.1))
	for i in amount / 4:                          # half a rib cage's worth of ribs
		var c := Vector3(rng.randf_range(0.15, 0.85), 0.0, rng.randf_range(0.15, 0.85))
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		var r := rng.randf_range(0.09, 0.13)
		var last := Vector3(-r, 0.01, 0.0)
		for k in range(1, 5):
			var next := Vector3(-cos(PI * 0.2 * k) * r, 0.01 + sin(PI * 0.2 * k) * r, 0.0)
			var way := (next - last).normalized()
			_stone(st, Transform3D(b * Basis(way, Vector3(-way.y, way.x, 0.0), Vector3(0, 0, 1)), c + b * ((last + next) * 0.5)), Vector3((next - last).length() * 0.6, 0.012, 0.018))
			last = next
	for i in 1 + int(rng.randf() * amount * 0.12):
		var c := Vector3(rng.randf_range(0.1, 0.9), 0.075, rng.randf_range(0.1, 0.9))
		var look := Basis(Vector3.UP, rng.randf_range(-0.9, 0.9) + PI * 0.25)     # its face to the player, more or less
		RemakeMeshKit.add_blob(st, c, Vector3(0.075, 0.07, 0.08), rng, 1, 0.10)
		RemakeMeshKit.add_blob(st, c + look * Vector3(0.0, -0.045, 0.045), Vector3(0.05, 0.03, 0.045), rng, 0, 0.1)
		for e: float in [-1.0, 1.0]:
			RemakeMeshKit.add_blob(dark, c + look * Vector3(e * 0.030, 0.006, 0.066), Vector3(0.022, 0.022, 0.014), rng, 0, 0.1)
	add_part(root, "Bones", st, cached_material("kit_bone_floor", SH_PROP, {"base_color": Color(0.52, 0.50, 0.46), "roughness": 0.85, "mottle": 0.55}))
	add_part(root, "Sockets", dark, _socket_material())
	return root

static func _bone_material() -> ShaderMaterial:
	return cached_material("kit_bone", SH_PROP, {"base_color": BONE_COLOR, "roughness": 0.75, "mottle": 0.45})

static func _socket_material() -> ShaderMaterial:
	return cached_material("kit_socket", SH_PROP, {"base_color": Color(0.02, 0.015, 0.012), "roughness": 1.0})

# Plan item 118: one cell (`at`, 0 to 3 each way) of the stone frame let into the Chamber of Bone's floor: a square four cells wide with
# another in it. Its middle rows can repeat, so a frame can be longer.
const INLAY_OUT := [0.06, 3.94]
const INLAY_IN := [0.88, 3.30]
const INLAY_WIDTH := 0.10
const INLAY_HEIGHT := 0.035
static func build_inlay(at: Vector2i, seed: int) -> Node3D:
	var rng := seeded_rng(seed, 0, 44)
	var root := Node3D.new()
	root.name = "FloorInlay"
	var st := new_st()
	var stones := 0
	var half := INLAY_WIDTH * 0.5
	for sq: Array in [INLAY_OUT, INLAY_IN]:
		for along in 2:                           # 0: the lines along x, 1: along y
			var across := at.y if along == 0 else at.x
			var from := at.x if along == 0 else at.y
			for line: float in sq:
				if int(line) != across:
					continue
				var a0 := maxf(sq[0] - half, from) - from
				var a1 := minf(sq[1] + half, from + 1) - from
				if a1 - a0 < 0.02:
					continue
				var mid := lerpf(a0, a1, rng.randf_range(0.4, 0.6))
				for run: Vector2 in [Vector2(a0, mid), Vector2(mid, a1)]:      # two stones, a joint between them
					var h := INLAY_HEIGHT - rng.randf() * 0.003
					var c := Vector3((run.x + run.y) * 0.5, h * 0.5, line - across)
					var s := Vector3(run.y - run.x - 0.008, h, INLAY_WIDTH)
					if along == 1:
						c = Vector3(c.z, c.y, c.x)
						s = Vector3(s.z, s.y, s.x)
					RemakeMeshKit.add_bevel_box(st, c, s, 0.012)
					stones += 1
	if stones == 0:                               # its middle
		return root
	add_part(root, "Inlay", st, cached_material("kit_inlay" + look_key(&"floor"), SH_PROP,
		with_look({"base_color": Color(0.50, 0.49, 0.46), "roughness": 0.8, "mottle": 0.35}, &"floor")))
	return root

# A broken block: a box whose corners are all a little off, flat faces.
static func _stone(st: SurfaceTool, xf: Transform3D, h: Vector3) -> void:
	var c: Array[Vector3] = []
	for k in 8:
		var s := Vector3(-1.0 if k & 1 == 0 else 1.0, -1.0 if k & 2 == 0 else 1.0, -1.0 if k & 4 == 0 else 1.0)
		c.append(xf * (s * h * (0.80 + 0.20 * absf(sin(xf.origin.x * 91.0 + xf.origin.z * 57.0 + float(k) * 2.3)))))
	for f: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		var pts := PackedVector3Array([c[f[0]], c[f[1]], c[f[2]], c[f[3]]])
		var n := (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
		if n.dot((pts[0] + pts[2]) * 0.5 - xf.origin) < 0.0:
			n = -n
		RemakeMeshKit.add_polygon(st, pts, n)

# A flight of STAIR_STEPS steps across the cell. down: from the floor into a dark stairwell, the lowest step at
# the edge; up: rising towards the edge. Side curbs on both sides.
static func build_stairs(edge: int, down: bool, seed: int) -> Node3D:
	var rng := seeded_rng(seed, edge, 7 + (1 if down else 0))
	var root := Node3D.new()
	root.name = "CathedralStairsDown" if down else "CathedralStairsUp"
	var st := new_st()
	var curb := 0.07
	var tread := 1.0 / float(STAIR_STEPS)
	for k in STAIR_STEPS:
		var d0 := 1.0 - float(k + 1) * tread
		var d1 := 1.0 - float(k) * tread
		var wear := rng.randf_range(-0.012, 0.0)
		var top := -float(k + 1) * STAIR_RISE if down else float(k + 1) * STAIR_RISE
		var bottom := STAIRWELL_BOTTOM if down else 0.0
		_prism(st, edge, curb + rng.randf_range(0.0, 0.01), 1.0 - curb - rng.randf_range(0.0, 0.01), bottom, top + wear, d0, d1 + 0.002, 0.015)
		if not down:   # stepped parapets
			_box(st, edge, 0.0, curb, 0.0, top + 0.14, d0, d1, 0.012)
			_box(st, edge, 1.0 - curb, 1.0, 0.0, top + 0.14, d0, d1, 0.012)
	if down:
		# the well: side walls with a low lip, and the back wall under the edge
		_prism(st, edge, 0.0, curb, STAIRWELL_BOTTOM, 0.06, 0.0, 1.0, 0.015)
		_prism(st, edge, 1.0 - curb, 1.0, STAIRWELL_BOTTOM, 0.06, 0.0, 1.0, 0.015)
		_prism(st, edge, curb, 1.0 - curb, -float(STAIR_STEPS) * STAIR_RISE, 0.0, 0.0, 0.05, 0.0)
	add_part(root, "Stone", st, stone_material(BASE_BLOOD if rng.randf() < 0.7 else 0.4))
	return root

# ---------------------------------------------------------------------------------------------------------
# Geometry helpers (edge space: along the edge, height, depth into the cell)

static func _p(edge: int, along: float, y: float, depth: float) -> Vector3:
	return Vector3(depth, y, along) if edge == Edge.NW else Vector3(along, y, depth)

static func _box(st: SurfaceTool, edge: int, a0: float, a1: float, y0: float, y1: float, d0: float, d1: float, bevel: float) -> void:
	var c := _p(edge, (a0 + a1) * 0.5, (y0 + y1) * 0.5, (d0 + d1) * 0.5)
	var s := _p(edge, a1 - a0, y1 - y0, d1 - d0)
	RemakeMeshKit.add_bevel_box(st, c, s, bevel)

# A block running along the edge whose profile (depth x height) has chamfered corners but whose ends are square,
# so blocks of neighbouring pieces meet without a groove: one course of ashlar.
static func _prism(st: SurfaceTool, edge: int, a0: float, a1: float, y0: float, y1: float, d0: float, d1: float, bevel: float, caps: bool = true) -> void:
	var b := minf(bevel, minf(y1 - y0, d1 - d0) * 0.45)
	var prof := PackedVector2Array([Vector2(d0, y0 + b), Vector2(d0 + b, y0), Vector2(d1 - b, y0), Vector2(d1, y0 + b),
		Vector2(d1, y1 - b), Vector2(d1 - b, y1), Vector2(d0 + b, y1), Vector2(d0, y1 - b)])
	var cen := Vector2((d0 + d1) * 0.5, (y0 + y1) * 0.5)
	for i in prof.size():
		var p := prof[i]
		var q := prof[(i + 1) % prof.size()]
		var e := q - p
		if e.length() < 0.00001:
			continue
		var n2 := Vector2(e.y, -e.x).normalized()
		if n2.dot((p + q) * 0.5 - cen) < 0.0:
			n2 = -n2
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, a0, p.y, p.x), _p(edge, a1, p.y, p.x),
			_p(edge, a1, q.y, q.x), _p(edge, a0, q.y, q.x)]), _p(edge, 0.0, n2.y, n2.x))
	if caps:
		var c0 := PackedVector3Array()
		var c1 := PackedVector3Array()
		for p in prof:
			c0.append(_p(edge, a0, p.y, p.x))
			c1.append(_p(edge, a1, p.y, p.x))
		RemakeMeshKit.add_polygon(st, c0, _p(edge, -1.0, 0.0, 0.0))
		RemakeMeshKit.add_polygon(st, c1, _p(edge, 1.0, 0.0, 0.0))

# Piers either side of an opening a0..a1: plinth and courses up to body_top.
static func _piers(st: SurfaceTool, edge: int, a0: float, a1: float, body_top: float, t: float) -> void:
	_prism(st, edge, 0.0, a0, 0.0, PLINTH_HEIGHT, 0.0, t + PLINTH_PROUD, 0.03)
	_prism(st, edge, a1, 1.0, 0.0, PLINTH_HEIGHT, 0.0, t + PLINTH_PROUD, 0.03)
	var y0 := PLINTH_HEIGHT
	while y0 < body_top - 0.001:
		var y1 := minf(y0 + COURSE_HEIGHT, body_top)
		_prism(st, edge, 0.0, a0, y0, y1, 0.0, t, COURSE_BEVEL)
		_prism(st, edge, a1, 1.0, y0, y1, 0.0, t, COURSE_BEVEL)
		y0 = y1

# Height of a two-centred arch of radius r over the span a0..a1, apex above the springing line.
static func _arch_rise(a0: float, a1: float, r: float) -> float:
	var half := (a1 - a0) * 0.5
	return sqrt(maxf(r * r - (r - half) * (r - half), 0.0))

# Points (along, y) of a two-centred pointed arch from (a0, ys) over the apex to (a1, ys); n segments a side.
# The left arc is centred at (a0 + r, ys), the right at (a1 - r, ys).
static func _arch_points(a0: float, a1: float, ys: float, r: float, n: int) -> PackedVector2Array:
	var mid := (a0 + a1) * 0.5
	var cl := a0 + r
	var th_apex := acos(clampf((mid - cl) / r, -1.0, 1.0))
	var pts := PackedVector2Array()
	for i in n + 1:
		var th := lerpf(PI, th_apex, float(i) / float(n))
		pts.append(Vector2(cl + r * cos(th), ys + r * sin(th)))
	for i in range(n - 1, -1, -1):
		var p := pts[i]
		pts.append(Vector2(a0 + a1 - p.x, p.y))
	return pts

# The stone over a pointed opening: faces at depth d0 and d1 from the arch curve up to y_top, and the soffit
# (intrados) between them. Below the curve stays open.
static func _pointed_head(st: SurfaceTool, edge: int, a0: float, a1: float, ys: float, r: float, y_top: float, d0: float, d1: float, n: int) -> void:
	var pts := _arch_points(a0, a1, ys, r, n)
	var mid := (a0 + a1) * 0.5
	for i in pts.size() - 1:
		var p := pts[i]
		var q := pts[i + 1]
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, p.x, p.y, d1), _p(edge, q.x, q.y, d1),
			_p(edge, q.x, y_top, d1), _p(edge, p.x, y_top, d1)]), _p(edge, 0.0, 0.0, 1.0))
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, p.x, p.y, d0), _p(edge, q.x, q.y, d0),
			_p(edge, q.x, y_top, d0), _p(edge, p.x, y_top, d0)]), _p(edge, 0.0, 0.0, -1.0))
		var m := (p + q) * 0.5
		var c := Vector2(a0 + r, ys) if m.x < mid else Vector2(a1 - r, ys)
		var n2 := (c - m).normalized()
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, p.x, p.y, d0), _p(edge, q.x, q.y, d0),
			_p(edge, q.x, q.y, d1), _p(edge, p.x, p.y, d1)]), _p(edge, n2.x, n2.y, 0.0))

# A moulded ring of width w round the arch on the face at depth d_face, standing proud by `proud`.
static func _archivolt(st: SurfaceTool, edge: int, a0: float, a1: float, ys: float, r: float, w: float, d_face: float, proud: float, n: int) -> void:
	var inner := _arch_points(a0, a1, ys, r, n)
	var outer := _arch_points(a0 - w, a1 + w, ys, r + w, n)
	var mid := (a0 + a1) * 0.5
	var df := d_face + proud
	for i in inner.size() - 1:
		var pi_ := inner[i]
		var qi := inner[i + 1]
		var po := outer[i]
		var qo := outer[i + 1]
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, pi_.x, pi_.y, df), _p(edge, qi.x, qi.y, df),
			_p(edge, qo.x, qo.y, df), _p(edge, po.x, po.y, df)]), _p(edge, 0.0, 0.0, 1.0))
		var m := (po + qo) * 0.5
		var c := Vector2(a0 + r, ys) if m.x < mid else Vector2(a1 - r, ys)
		var n2 := (m - c).normalized()
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, po.x, po.y, d_face), _p(edge, qo.x, qo.y, d_face),
			_p(edge, qo.x, qo.y, df), _p(edge, po.x, po.y, df)]), _p(edge, n2.x, n2.y, 0.0))
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, pi_.x, pi_.y, d_face), _p(edge, qi.x, qi.y, d_face),
			_p(edge, qi.x, qi.y, df), _p(edge, pi_.x, pi_.y, df)]), _p(edge, -n2.x, -n2.y, 0.0))

# Two iron chains hanging from eyebolts, the odd one ending in a manacle.
static func _add_chains(root: Node3D, edge: int, rng: RandomNumberGenerator, h: float, t: float) -> void:
	var st := new_st()
	var first := rng.randf_range(0.18, 0.42)
	for along in [first, first + rng.randf_range(0.3, 0.42)]:
		var a: float = along
		var top := h - rng.randf_range(0.45, 0.7)
		var d := t + 0.045
		_box(st, edge, a - 0.035, a + 0.035, top - 0.03, top + 0.04, t - 0.01, t + 0.06, 0.008)   # eyebolt
		var links := 6 + rng.randi() % 4
		var y := top - 0.02
		for i in links:
			if i % 2 == 0:
				_box(st, edge, a - 0.028, a + 0.028, y - 0.11, y, d - 0.009, d + 0.009, 0.005)
			else:
				_box(st, edge, a - 0.009, a + 0.009, y - 0.11, y, d - 0.026, d + 0.026, 0.005)
			y -= 0.082
		if rng.randf() < 0.6:   # manacle
			_box(st, edge, a - 0.06, a + 0.06, y - 0.08, y - 0.03, d - 0.026, d + 0.026, 0.012)
	add_part(root, "Chains", st, metal_material(IRON))

# An iron wall sconce with a burnt-out torch (the flame and its light are the engine's, placed by props).
static func _add_sconce(root: Node3D, edge: int, rng: RandomNumberGenerator, t: float) -> void:
	var a := rng.randf_range(0.35, 0.65)
	var y := rng.randf_range(1.45, 1.6)
	var iron := new_st()
	_box(iron, edge, a - 0.07, a + 0.07, y - 0.24, y + 0.05, t - 0.005, t + 0.015, 0.005)   # back plate
	_box(iron, edge, a - 0.016, a + 0.016, y - 0.14, y - 0.10, t, t + 0.06, 0.004)           # arm
	RemakeMeshKit.add_cylinder(iron, _p(edge, a, y - 0.10, t + 0.055), 0.026, 0.04, 0.09, 8)  # cup
	add_part(root, "Sconce", iron, metal_material(IRON))
	var wood := new_st()
	RemakeMeshKit.add_cylinder(wood, _p(edge, a, y - 0.08, t + 0.055), 0.02, 0.024, 0.26, 6)
	add_part(root, "Torch", wood, wood_material(OAK))
	var charred := new_st()
	RemakeMeshKit.add_cylinder(charred, _p(edge, a, y + 0.18, t + 0.055), 0.032, 0.024, 0.08, 6)
	add_part(root, "TorchHead", charred, wood_material(CHAR))

# Caves (item 92, after the original): one rough rock face that leans back from a broad foot, in facets. Its shape comes
# from the place in the world, so it runs on over the cells without a seam. It fills most of its (solid) cell.
const ROCK_FOOT := 0.88          # how far the foot stands into the cell
const ROCK_CREST := 0.30
const ROCK_COLS := 6
const ROCK_ROWS := 7
static var _rock_noise: FastNoiseLite = null
static var _rock_facets: FastNoiseLite = null

static func _rock_shape(p: Vector3) -> float:   # about -1..1, the same for everyone who asks about this point
	if _rock_noise == null:
		_rock_noise = FastNoiseLite.new()
		_rock_noise.seed = 92
		_rock_noise.frequency = 0.85
		_rock_noise.fractal_octaves = 3
		_rock_facets = FastNoiseLite.new()
		_rock_facets.seed = 29
		_rock_facets.noise_type = FastNoiseLite.TYPE_CELLULAR
		_rock_facets.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		_rock_facets.frequency = 0.95
		_rock_facets.fractal_type = FastNoiseLite.FRACTAL_NONE
	return clampf(_rock_noise.get_noise_3dv(p) * 1.5 + (_rock_facets.get_noise_3dv(p) + 0.55) * 1.3 - 0.1, -1.0, 1.0)

static func _rock_wall(edge: int, tall: bool, at: Vector2i) -> Node3D:
	var root := Node3D.new()
	root.name = "CavesRock"
	var st := new_st()
	var h := TALL_WALL_HEIGHT if tall else WALL_HEIGHT
	var origin := Vector3(at.x, 0.0, at.y)
	var grid: Array[PackedVector3Array] = []
	for c in ROCK_COLS + 1:
		var col := PackedVector3Array()
		var a := float(c) / float(ROCK_COLS)
		var w := origin + _p(edge, a, 0.0, 0.0)
		var top := h * (0.95 + 0.10 * _rock_shape(w * 1.7 + Vector3(0.0, 40.0, 0.0)))
		for r in ROCK_ROWS + 1:
			var f := float(r) / float(ROCK_ROWS)
			var q := w + Vector3(0.0, f * h * 1.15, 0.0)
			var inner := 1.0 if c > 0 and c < ROCK_COLS else 0.0   # the seam's points stay on the seam
			var shift := _rock_shape(q * 2.3 + Vector3(17.0, 0.0, 5.0)) * 0.07 * inner
			var rise := clampf(f + _rock_shape(q * 1.9 + Vector3(0.0, 9.0, 31.0)) * 0.06 * (1.0 if r > 0 and r < ROCK_ROWS else 0.0), 0.0, 1.0)
			var depth := lerpf(ROCK_FOOT, ROCK_CREST, pow(rise, 0.85)) + _rock_shape(q * Vector3(1.0, 1.35, 1.0)) * lerpf(0.20, 0.15, rise)
			col.append(_p(edge, a + shift, rise * top, clampf(depth, 0.08, 0.95)))
		grid.append(col)
	for c in ROCK_COLS:
		for r in ROCK_ROWS:
			var p00 := grid[c][r]
			var p10 := grid[c + 1][r]
			var p01 := grid[c][r + 1]
			var p11 := grid[c + 1][r + 1]
			if (c + r) % 2 == 0:
				_facet(st, edge, p00, p10, p11)
				_facet(st, edge, p00, p11, p01)
			else:
				_facet(st, edge, p00, p10, p01)
				_facet(st, edge, p10, p11, p01)
		# the crest's top back to the edge, and the back
		var b0 := _p(edge, float(c) / float(ROCK_COLS), grid[c][ROCK_ROWS].y - 0.06, 0.0)
		var b1 := _p(edge, float(c + 1) / float(ROCK_COLS), grid[c + 1][ROCK_ROWS].y - 0.06, 0.0)
		RemakeMeshKit.add_polygon(st, PackedVector3Array([grid[c][ROCK_ROWS], grid[c + 1][ROCK_ROWS], b1, b0]), Vector3.UP)
		RemakeMeshKit.add_polygon(st, PackedVector3Array([b0, b1, Vector3(b1.x, 0.0, b1.z), Vector3(b0.x, 0.0, b0.z)]), _p(edge, 0.0, 0.0, -1.0))
	for side in 2:   # the ends, seen where a run stops
		var c := side * ROCK_COLS
		var foot := _p(edge, float(side), 0.0, 0.0)
		for r in ROCK_ROWS:
			RemakeMeshKit.add_polygon(st, PackedVector3Array([Vector3(foot.x, grid[c][r].y, foot.z), grid[c][r], grid[c][r + 1], Vector3(foot.x, grid[c][r + 1].y, foot.z)]),
				_p(edge, -1.0 if side == 0 else 1.0, 0.0, 0.0))
	add_part(root, "Stone", st, stone_material(0.0))
	return root

# One flat triangle of rock, facing out of the wall.
static func _facet(st: SurfaceTool, edge: int, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.0000001:
		return
	n = n.normalized()
	if n.dot(_p(edge, 0.0, 0.35, 1.0)) < 0.0:
		n = -n
	# shaded a third as the whole wall: with a single hard light, bare facets turned into a black and white checker
	RemakeMeshKit.add_polygon(st, PackedVector3Array([a, b, c]), n + _p(edge, 0.0, 0.25, 1.0) * 0.5)

# A rough faceted rock from `a` to `b`, thick `r0` at one end and `r1` at the other.
static func _rock_limb(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, place: Vector3, rows: int, n: int, rough := 0.3) -> void:
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.BACK).normalized()
	var up := side.cross(dir)
	var rings: Array[PackedVector3Array] = []
	for r in rows + 1:
		var f := float(r) / float(rows)
		var ring := PackedVector3Array()
		for k in n:
			var th := TAU * (float(k) + 0.5 * float(r % 2)) / float(n)
			var o := side * cos(th) + up * sin(th)
			var p := a.lerp(b, f) + o * lerpf(r0, r1, f)
			ring.append(p + o * _rock_shape(place + p * 1.6) * lerpf(r0, r1, f) * rough)
		rings.append(ring)
	for r in rows:
		var mid := a.lerp(b, (float(r) + 0.5) / float(rows))
		for k in n:
			var k1 := (k + 1) % n
			# every second ring is turned half a step, so the diagonals change sides
			var tris := [[rings[r][k], rings[r][k1], rings[r + 1][k]], [rings[r][k1], rings[r + 1][k1], rings[r + 1][k]]] if r % 2 == 0 \
				else [[rings[r][k], rings[r + 1][k1], rings[r + 1][k]], [rings[r][k], rings[r][k1], rings[r + 1][k1]]]
			for tri in tris:
				var nn: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				var out: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0 - mid
				RemakeMeshKit.add_polygon(st, PackedVector3Array(tri), (nn if nn.dot(out) > 0.0 else -nn) + out.normalized() * 0.5)
	RemakeMeshKit.add_polygon(st, rings[rows], dir)
	RemakeMeshKit.add_polygon(st, rings[0], -dir)

# A rock standing on a corner: it fills the notch between two faces that turn away from each other.
static func _rock_pillar(seed: int) -> Node3D:
	var rng := seeded_rng(seed, 0, 16)
	var root := Node3D.new()
	root.name = "CavesPillar"
	var st := new_st()
	_rock_limb(st, Vector3.ZERO, Vector3(0.0, WALL_HEIGHT * rng.randf_range(0.93, 1.03), 0.0), 0.42, 0.24, Vector3(rng.randf(), 0.0, rng.randf()) * 90.0, 6, 9)
	add_part(root, "Stone", st, stone_material(0.0))
	return root

static func _rock_arch(edge: int, seed: int) -> Node3D:
	var rng := seeded_rng(seed, edge, 17)
	var root := Node3D.new()
	root.name = "CavesArch"
	var st := new_st()
	var place := Vector3(rng.randf(), 0.0, rng.randf()) * 90.0
	for side: float in [0.05, 0.95]:   # two rock jambs and a rough lintel over a walkable opening
		_rock_limb(st, _p(edge, side, 0.0, 0.22), _p(edge, side, WALL_HEIGHT * 0.95, 0.18), 0.21, 0.15, place + Vector3(side * 7.0, 0, 0), 6, 7)
	_rock_limb(st, _p(edge, -0.08, WALL_HEIGHT * 0.90, 0.18), _p(edge, 1.08, WALL_HEIGHT * 0.90, 0.18), 0.20, 0.20, place + Vector3(0, 30, 0), 5, 7)
	add_part(root, "Stone", st, stone_material(0.0))
	return root

# ---------------------------------------------------------------------------------------------------------
# Hellfire, after the originals (owner 2026-12-13: "both must look much more like the original")

# Hive: organic honeycomb masses: clusters of open tubes of chitin, wide and narrow, leaning, their mouths dark.
static func _hive_wall(edge: int, seed: int, tall: bool) -> Node3D:
	var rng := seeded_rng(seed, edge, 31)
	var root := Node3D.new()
	root.name = "HiveWall"
	var h := (TALL_WALL_HEIGHT if tall else WALL_HEIGHT) * rng.randf_range(0.85, 1.05)
	var st := new_st()
	var holes := new_st()
	RemakeMeshKit.add_blob(st, _p(edge, 0.5, h * 0.3, 0.14), _p(edge, 0.55, h * 0.32, 0.18), rng, 1, 0.3)   # the mass
	for i in 4 + rng.randi() % 3:   # fewer, fatter worms: 7-10 per wall made a 30 s level build (2026-12-13 capture)
		var a := rng.randf_range(0.05, 0.95)
		var d := rng.randf_range(0.04, 0.34)
		_worm(st, holes, _p(edge, a, 0.0, d), rng.randf_range(0.10, 0.19), h * rng.randf_range(0.45, 1.05), rng)
	add_part(root, "Chitin", st, stone_material(0.0))
	add_part(root, "Mouths", holes, cached_material("kit_socket", SH_PROP, {"base_color": Color(0.02, 0.015, 0.012), "roughness": 1.0}))
	return root

# One worm-like hive tube (owner 2026-12-13: "too straight, more like worms"): a body of ringed segments rising from
# `base`, bending as it goes, swelling and pinching, ending in a dark open mouth.
static func _worm(st: SurfaceTool, holes: SurfaceTool, base: Vector3, r: float, length: float, rng: RandomNumberGenerator) -> void:
	var segs := 5
	var p := base
	var dir := Vector3(rng.randf_range(-0.25, 0.25), 1.0, rng.randf_range(-0.25, 0.25)).normalized()
	var bend := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(0.15, 0.4)
	var step := length / float(segs)
	for j in segs:
		var f := float(j) / float(segs)
		var rr := r * (1.15 - f * 0.35) * (0.85 + 0.3 * absf(sin(float(j) * 1.7 + r * 40.0)))   # swelling rings
		var nd := (dir + bend * step * 2.0).normalized()
		_tube(st, p, nd, step * 1.3, rr, rr * 0.92)
		_tube(st, p - nd * 0.02, nd, 0.06, rr * 1.12, rr * 1.12)   # a ring ridge at each joint (a short wide band, no blob)
		p += nd * step
		dir = nd
		bend = bend.rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
	RemakeMeshKit.add_blob(st, p, Vector3.ONE * r * 0.95, rng, 1, 0.1)                      # the lip
	RemakeMeshKit.add_blob(holes, p + dir * r * 0.35, Vector3.ONE * r * 0.62, rng, 1, 0.05)  # the dark mouth

static func _hive_pillar(seed: int) -> Node3D:
	var rng := seeded_rng(seed, 0, 32)
	var root := Node3D.new()
	root.name = "HivePillar"
	var st := new_st()
	var holes := new_st()
	for i in 4 + rng.randi() % 3:
		var off := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
		_worm(st, holes, off, rng.randf_range(0.09, 0.15), WALL_HEIGHT * rng.randf_range(0.6, 1.05), rng)
	add_part(root, "Chitin", st, stone_material(0.0))
	add_part(root, "Mouths", holes, cached_material("kit_socket", SH_PROP, {"base_color": Color(0.02, 0.015, 0.012), "roughness": 1.0}))
	return root

# The Crypt (item 151), after the original: a wall of great smooth blocks between a foot with small arches and a frieze of leaves under a
# broad cap; where two of the engine's tiles meet, every second cell, a carved pier that widens towards its top. The heights are remake_crypt_stone.gdshader's too.
const CRYPT_FOOT := 0.36
const CRYPT_SHAFT := Vector2(0.42, 1.70)          # from where to where a pier's shaft goes
const CRYPT_SHAFT_WIDE := Vector2(0.240, 0.330)   # half its width, at the bottom and at the top
const CRYPT_NOTCHES := Vector2(1.76, 1.96)
const CRYPT_FRIEZE := Vector2(2.02, 2.25)
const CRYPT_PIER := 0.20                          # how far a pier stands out of the wall
const CRYPT_CAP_BACK := -0.34                     # the cap lies on the rock behind the wall
const CARVED_SHAFT := 1
const CARVED_LEAVES := 2
const CARVED_NOTCHES := 3
const CARVED_ARCHES := 4
const CARVED_BLOCKS := 5
static var backed := false      # there is rock behind the wall that is built (the level builder says so)
enum Seam { BARE, HALF, WHOLE }
static var cut_end := false     # the wall's cell has a neighbour along it that is no wall: its ends are closed
static var seam: int = Seam.HALF   # the pier at that end of the wall's cell: none in a corner, its half (the next wall brings the other), or all of it

static func _carve(what: int, middle := 0.0, tone := 1.0) -> void:
	RemakeMeshKit.flat_uv = Vector2(200.0 + 10.0 * float(what) + middle, tone)

static func _crypt_wall(edge: int, tall: bool, ends: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "CryptWall"
	var st := new_st()
	var t := WALL_THICKNESS
	var up := TALL_WALL_HEIGHT - WALL_HEIGHT if tall else 0.0
	_carve(CARVED_ARCHES, 0.0, 0.95)
	_prism(st, edge, 0.0, 1.0, 0.0, CRYPT_FOOT, 0.0, t + 0.10, 0.0, cut_end)
	_dress(DRESS_TRIM * Vector2(1.0, 0.86))
	_prism(st, edge, 0.0, 1.0, CRYPT_FOOT, CRYPT_SHAFT.x, 0.0, t + 0.08, 0.025, cut_end)
	_carve(CARVED_BLOCKS)
	_prism(st, edge, 0.0, 1.0, CRYPT_SHAFT.x, CRYPT_FRIEZE.x + up, 0.0, t, 0.0, cut_end)
	_crypt_top(st, edge, 0.0, 1.0, up, cut_end)
	if seam != Seam.BARE:
		_seam_pier(st, edge, 1.0 if ends else 0.0, seam == Seam.WHOLE or not ends, seam == Seam.WHOLE or ends, up)
	RemakeMeshKit.flat_uv = Vector2.INF
	add_part(root, "Stone", st, stone_material(0.0))
	return root

# The frieze of leaves and the broad cap over it.
static func _crypt_top(st: SurfaceTool, edge: int, a0: float, a1: float, up := 0.0, caps := false, ledge := true) -> void:
	var t := WALL_THICKNESS
	var h := WALL_HEIGHT + up
	_dress(DRESS_TRIM * Vector2(1.0, 0.86))
	if ledge:
		_prism(st, edge, a0, a1, CRYPT_FRIEZE.x - 0.05 + up, CRYPT_FRIEZE.x + up, 0.0, t + 0.08, 0.02, caps)
	if up == 0.0:            # the carvings are worked out for a wall of the usual height
		_carve(CARVED_LEAVES)
	_prism(st, edge, a0, a1, CRYPT_FRIEZE.x + up, CRYPT_FRIEZE.y + up, 0.0, t + 0.05, 0.0, caps)
	_dress(DRESS_TRIM * Vector2(1.0, 0.86))
	_prism(st, edge, a0, a1, CRYPT_FRIEZE.y + up, h - 0.10, 0.0, t + 0.10, 0.02, caps)
	_dress(DRESS_TRIM * Vector2(1.0, 0.80))
	_prism(st, edge, a0, a1, h - 0.10, h, CRYPT_CAP_BACK if backed else 0.0, t + 0.15, 0.025, caps)

# A pier before the wall round `at` along it; `after` and `before`: the half on that side of it is built.
static func _seam_pier(st: SurfaceTool, edge: int, at: float, after: bool, before: bool, up := 0.0) -> void:
	var t := WALL_THICKNESS
	var far := t + CRYPT_PIER
	var back := CRYPT_CAP_BACK - 0.04 if backed else 0.0
	var middle := fposmod(at, 1.0)
	var block := func(half: float, y0: float, y1: float, d0: float, d1: float, bevel: float) -> void:
		_prism(st, edge, at - (half if before else 0.0), at + (half if after else 0.0), y0, y1, d0, d1, bevel)
	_carve(CARVED_ARCHES, 0.0, 0.95)
	block.call(0.33, 0.0, CRYPT_FOOT, t, far + 0.06, 0.0)
	_dress(DRESS_TRIM * Vector2(1.0, 0.86))
	block.call(0.36, CRYPT_FOOT, CRYPT_SHAFT.x, t, far + 0.08, 0.02)
	block.call(0.40, CRYPT_SHAFT.y + up, CRYPT_NOTCHES.x + up, t, far + 0.07, 0.02)
	block.call(0.40, CRYPT_NOTCHES.y + up, CRYPT_FRIEZE.x + up, t, far + 0.07, 0.02)
	if up == 0.0:
		_carve(CARVED_NOTCHES, middle)
	block.call(0.36, CRYPT_NOTCHES.x + up, CRYPT_NOTCHES.y + up, t, far + 0.03, 0.0)
	if up == 0.0:
		_carve(CARVED_LEAVES)
	block.call(0.36, CRYPT_FRIEZE.x + up, CRYPT_FRIEZE.y + up, t, far + 0.02, 0.0)
	_dress(DRESS_TRIM * Vector2(1.0, 0.80))
	block.call(0.44, CRYPT_FRIEZE.y + up, WALL_HEIGHT + up + 0.015, back, far + 0.10, 0.03)
	# the shaft leans out to the front and to its sides
	var y0 := CRYPT_SHAFT.x
	var y1 := CRYPT_SHAFT.y + up
	var a := CRYPT_SHAFT_WIDE
	var d0 := t - 0.02
	var d1 := far - a.y + a.x
	for side: float in [-1.0, 1.0]:
		if not (after if side > 0.0 else before):
			continue
		_carve(CARVED_SHAFT, middle, 1.10)
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, at, y0, d1), _p(edge, at + side * a.x, y0, d1), _p(edge, at + side * a.y, y1, far), _p(edge, at, y1, far)]),
			_p(edge, 0.0, -(far - d1) / (y1 - y0), 1.0))
		_dress(DRESS_TRIM * Vector2(1.0, 0.86))
		RemakeMeshKit.add_polygon(st, PackedVector3Array([_p(edge, at + side * a.x, y0, d0), _p(edge, at + side * a.x, y0, d1), _p(edge, at + side * a.y, y1, far), _p(edge, at + side * a.y, y1, d0)]),
			_p(edge, side, -(a.y - a.x) / (y1 - y0), 0.0))

# A doorway in that wall: a smooth surround that breaks the frieze, since the tallest hero walks under it (DOOR_HEIGHT, item 77).
static func _crypt_door_frame(edge: int) -> Node3D:
	var root := Node3D.new()
	root.name = "CathedralDoorFrame"
	var st := new_st()
	var t := WALL_THICKNESS
	var jamb := Vector2(DOOR_A0 - 0.10, DOOR_A1 + 0.10)
	_carve(CARVED_BLOCKS, 0.0, 0.9)
	_box(st, edge, 0.0, DOOR_A0, 0.0, CRYPT_FRIEZE.x, 0.0, t, 0.0)
	_box(st, edge, DOOR_A1, 1.0, 0.0, CRYPT_FRIEZE.x, 0.0, t, 0.0)
	_crypt_top(st, edge, 0.0, jamb.x, 0.0, true)
	_crypt_top(st, edge, jamb.y, 1.0, 0.0, true)
	_dress(DRESS_TRIM * Vector2(1.0, 0.86))
	_box(st, edge, jamb.x, DOOR_A0, 0.0, CRYPT_FRIEZE.y, 0.0, t + 0.09, 0.02)
	_box(st, edge, DOOR_A1, jamb.y, 0.0, CRYPT_FRIEZE.y, 0.0, t + 0.09, 0.02)
	_box(st, edge, DOOR_A0, DOOR_A1, DOOR_HEIGHT, CRYPT_FRIEZE.y, 0.0, t + 0.09, 0.0)
	_box(st, edge, jamb.x, jamb.y, CRYPT_FRIEZE.y, WALL_HEIGHT - 0.10, 0.0, t + 0.12, 0.02)
	_box(st, edge, jamb.x, jamb.y, WALL_HEIGHT - 0.10, WALL_HEIGHT, CRYPT_CAP_BACK if backed else 0.0, t + 0.17, 0.025)
	_box(st, edge, DOOR_A0, DOOR_A1, 0.0, 0.035, 0.0, t, 0.01)
	RemakeMeshKit.flat_uv = Vector2.INF
	add_part(root, "Stone", st, stone_material(0.0))
	return root

# Its door, after the original: one slab of dark stone in a raised rim, on it a horned demon's head with a ring in its jaws.
static func _crypt_leaf(edge: int) -> Node3D:
	var w := DOOR_A1 - DOOR_A0 - 0.02
	var h := DOOR_HEIGHT - 0.02
	var ht := LEAF_THICKNESS * 0.5
	var root := Node3D.new()
	root.name = "CathedralDoorLeaf"
	var hinge := Node3D.new()
	hinge.name = "Hinge"
	hinge.position = _p(edge, DOOR_A0 + 0.01, 0.0, WALL_THICKNESS * 0.5)
	hinge.set_meta("open_sign", -1.0 if edge == Edge.NE else 1.0)
	root.add_child(hinge)
	var st := new_st()
	_dress(Vector2(DRESS_TRIM.x, 0.20))          # smooth, nearly black
	_box(st, edge, 0.0, w, 0.03, h, -ht * 0.7, ht * 0.7, 0.0)
	_dress(DRESS_TRIM * Vector2(1.0, 0.40))
	for rim: Array in [[0.0, 0.075, 0.03, h], [w - 0.075, w, 0.03, h], [0.075, w - 0.075, 0.03, 0.15], [0.075, w - 0.075, h - 0.09, h]]:
		_box(st, edge, rim[0], rim[1], rim[2], rim[3], -ht * 1.25, ht * 1.25, 0.012)
	_dress()
	add_part(hinge, "Slab", st, stone_material(0.0))
	var head := RemakeCathedralProps.build(&"crypt_door_head", 0)
	if head != null:
		head.position = _p(edge, w * 0.5, 1.22, ht * 0.7)
		head.rotation.y = 0.0 if edge == Edge.NE else PI * 0.5
		hinge.add_child(head)
	return root

# One cell of the Crypt's colonnade, as the original has it: whole pillars where its tiles meet, the frieze and the cap over them, and nothing
# between. `first`, `last`: a pillar at the cell's start, at its end. The demon's mask in the middle is an object (crypt_mask).
static func build_crypt_bay(edge: int, first: bool, last: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "CryptBay"
	var st := new_st()
	var deep := WALL_THICKNESS + CRYPT_PIER - CRYPT_SHAFT_WIDE.y
	_crypt_top(st, edge, 0.0, 1.0, 0.0, true, false)          # no ledge: the tallest hero walks under it
	for at: float in [0.0, 1.0]:
		if first if at == 0.0 else last:
			_crypt_pier(st, Vector2(at, deep) if edge == Edge.NE else Vector2(deep, at))
	RemakeMeshKit.flat_uv = Vector2.INF
	add_part(root, "Stone", st, stone_material(0.0))
	return root

# The Crypt's gate, along x: two whole piers round `x0` and `x1` and the wall's top from one to the other.
static func build_crypt_gate(x0: float, x1: float) -> Node3D:
	var root := Node3D.new()
	root.name = "CryptGate"
	var st := new_st()
	backed = true
	for x: float in [x0, x1]:
		_seam_pier(st, Edge.NE, x, true, true)
	_crypt_top(st, Edge.NE, x0, x1, 0.0, true)
	backed = false
	RemakeMeshKit.flat_uv = Vector2.INF
	add_part(root, "Stone", st, stone_material(0.0))
	return root

# The same pier standing by itself round `at` (x, z), carved on its four sides.
static func _crypt_pier(st: SurfaceTool, at: Vector2) -> void:
	var middle := fposmod(at.x, 1.0)
	var block := func(half: float, y0: float, y1: float, bevel: float) -> void:
		RemakeMeshKit.add_bevel_box(st, Vector3(at.x, (y0 + y1) * 0.5, at.y), Vector3(half * 2.0, y1 - y0, half * 2.0), bevel)
	_carve(CARVED_ARCHES, 0.0, 0.95)
	block.call(0.33, 0.0, CRYPT_FOOT, 0.0)
	_dress(DRESS_TRIM * Vector2(1.0, 0.86))
	block.call(0.36, CRYPT_FOOT, CRYPT_SHAFT.x, 0.02)
	_carve(CARVED_SHAFT, middle, 1.10)
	var a := CRYPT_SHAFT_WIDE
	for k in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * float(k))
		var q := PackedVector3Array()
		for c: Vector3 in [Vector3(-a.x, CRYPT_SHAFT.x, a.x), Vector3(a.x, CRYPT_SHAFT.x, a.x), Vector3(a.y, CRYPT_SHAFT.y, a.y), Vector3(-a.y, CRYPT_SHAFT.y, a.y)]:
			q.append(turn * c + Vector3(at.x, 0.0, at.y))
		RemakeMeshKit.add_polygon(st, q, turn * Vector3(0.0, -(a.y - a.x) / (CRYPT_SHAFT.y - CRYPT_SHAFT.x), 1.0))
	_dress(DRESS_TRIM * Vector2(1.0, 0.86))
	block.call(0.40, CRYPT_SHAFT.y, CRYPT_NOTCHES.x, 0.02)
	_carve(CARVED_NOTCHES, middle)
	block.call(0.36, CRYPT_NOTCHES.x, CRYPT_NOTCHES.y, 0.0)
	_dress(DRESS_TRIM * Vector2(1.0, 0.86))
	block.call(0.40, CRYPT_NOTCHES.y, CRYPT_FRIEZE.x, 0.02)
	_carve(CARVED_LEAVES)
	block.call(0.35, CRYPT_FRIEZE.x, CRYPT_FRIEZE.y, 0.0)
	_dress(DRESS_TRIM * Vector2(1.0, 0.80))
	block.call(0.44, CRYPT_FRIEZE.y, WALL_HEIGHT + 0.03, 0.03)
	RemakeMeshKit.flat_uv = Vector2.INF

static func _crypt_pillar(_seed: int) -> Node3D:
	var root := Node3D.new()
	root.name = "CryptPillar"
	var st := new_st()
	_crypt_pier(st, Vector2.ZERO)
	add_part(root, "Stone", st, stone_material(0.0))
	return root

# Hell, as the original draws it (owner 2026-12-13): a low fence of dark red flesh membrane under a bone spine, with
# pale curved rib-horns rising from the spine and arching out over both sides.
# Item 73 (owner 2026-12-15): at 1.35 the heroes (1.70..1.98) and monsters stood taller than the walls.
# 2.25 clears the tallest hero (the Barbarian, 1.98) with a hand of headroom; the rib openings spring higher still.
const SPINE_HEIGHT := 2.25
const SPINE_RIB_LENGTH := Vector2(1.0, 1.25)   # the crown ribs: shorter than at 1.35, the wall itself is taller now
const SPINE_ARCH_APEX := SPINE_HEIGHT + 0.45  # the rib opening's crown, over the fence it pierces
const HELL_FLESH := Color(0.42, 0.175, 0.155)
# `post`: every second cell of a run carries the forked post and the great horn, as the original's megatiles do.
static func _spine_wall(edge: int, seed: int, tall: bool, post := true) -> Node3D:
	var rng := seeded_rng(seed, edge, 22)
	var root := Node3D.new()
	root.name = "HellSpineWall"
	var h := SPINE_HEIGHT * (1.25 if tall else 1.0)
	var flesh := new_st()
	_box(flesh, edge, 0.0, 1.0, 0.0, h - 0.12, 0.05, 0.17, 0.0)          # the membrane
	add_part(root, "Flesh", flesh, cached_material("kit_hell_flesh", SH_PROP, {"base_color": HELL_FLESH, "roughness": 0.45, "specular": 0.4, "mottle": 0.35}))
	# item 92, after the original: the flesh hangs in a frame of old bone. A beam on the floor and one along the top meet
	# the next cell's at the same height; between them a post that forks, and two chains of thin bone.
	var bone := new_st()
	var d := 0.17
	var j := rng.randf_range(-0.03, 0.03)
	var swell := 0.055 if post else 0.0
	_limb(bone, [_p(edge, 0.0, 0.14, d), _p(edge, 0.25, 0.13 + j, d + 0.02), _p(edge, 0.5, 0.14 + swell * 0.4, d + 0.03), _p(edge, 0.75, 0.13 - j, d + 0.02), _p(edge, 1.0, 0.14, d)],
		[0.145, 0.14, 0.145 + swell, 0.14, 0.145], 8)
	# the top beam sags between two posts
	var sag := 0.10 if post else -0.05
	_limb(bone, [_p(edge, 0.0, h - 0.20, d), _p(edge, 0.24, h - 0.20 + sag * 0.5 + j, d + 0.01), _p(edge, 0.5, h - 0.20 + sag, d), _p(edge, 0.76, h - 0.20 + sag * 0.5 - j, d + 0.01), _p(edge, 1.0, h - 0.20, d)],
		[0.145, 0.155, 0.155 + swell, 0.155, 0.145], 8)
	for row: float in [0.29, 0.54]:   # two chains; each link is as long as a cell
		for side: float in [-1.0, 1.0]:
			var pts: Array[Vector3] = []
			var radii: Array[float] = []
			for k in 7:
				var a := float(k) / 6.0
				pts.append(_p(edge, a, h * row + side * 0.15 * cos(a * PI), d + 0.02))
				radii.append(0.034)
			_limb(bone, pts, radii, 5)
	if post:
		_limb(bone, [_p(edge, 0.5, 0.1, d + 0.05), _p(edge, 0.5 + j, h * 0.27, d + 0.06), _p(edge, 0.5 - j, h * 0.60, d + 0.06), _p(edge, 0.5, h - 0.12, d + 0.02)],
			[0.21, 0.115, 0.125, 0.20], 8)
		for side: float in [-1.0, 1.0]:
			_limb(bone, [_p(edge, 0.5, h * 0.58, d + 0.04), _p(edge, 0.5 + side * 0.17, h * 0.74, d + 0.06), _p(edge, 0.5 + side * 0.42, h - 0.20, d + 0.02)], [0.07, 0.075, 0.10], 6)
		# the horns: the great one stands up from the post and bends over the far side, a spur sweeps out over the room
		var lean := rng.randf_range(-0.16, 0.16)
		var length := rng.randf_range(SPINE_RIB_LENGTH.x, SPINE_RIB_LENGTH.y)
		for side: float in [-1.0, 1.0]:
			var great := side < 0.0
			var pts: Array[Vector3] = [_p(edge, 0.5, h - 0.08, d)]
			var radii: Array[float] = [0.165 if great else 0.125]
			var span := length * (1.0 if great else 0.72)
			for k in range(1, 9):
				var f := float(k) / 8.0
				var bend := f * PI * (0.42 if great else 0.78) + (0.12 if great else 0.55)
				var dir := _p(edge, lean * f, cos(bend), side * sin(bend)).normalized()
				pts.append(pts[k - 1] + dir * span / 8.0)
				radii.append(radii[0] * (1.0 - f * 0.93))
			_limb(bone, pts, radii, 7)
	add_part(root, "Bones", bone, _hell_bone_material())
	return root

# A round limb through the given points, one ring at each, smooth along and around. flat: its thickness, of its width.
static func _limb(st: SurfaceTool, pts: Array, radii: Array, n: int, flat := 1.0) -> void:
	var rings: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var ref := Vector3.UP
	for i in pts.size():
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		var dir := (b - a).normalized()
		var side := dir.cross(ref)
		if side.length() < 0.2:
			side = dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.BACK)
		side = side.normalized()
		var up := side.cross(dir)
		ref = up   # carried along, so the rings do not twist against each other
		var ring := PackedVector3Array()
		var norm := PackedVector3Array()
		for k in n:
			var th := TAU * float(k) / float(n)
			var o := side * cos(th) + up * sin(th)
			norm.append(o)
			ring.append((pts[i] as Vector3) + (side * cos(th) + up * sin(th) * flat) * float(radii[i]))
		rings.append(ring)
		normals.append(norm)
	for i in pts.size() - 1:
		for k in n:
			var k1 := (k + 1) % n
			var fn := (normals[i][k] + normals[i][k1] + normals[i + 1][k] + normals[i + 1][k1]).normalized()
			RemakeMeshKit._tri(st, rings[i][k], rings[i][k1], rings[i + 1][k1], normals[i][k], normals[i][k1], normals[i + 1][k1], fn, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			RemakeMeshKit._tri(st, rings[i][k], rings[i + 1][k1], rings[i + 1][k], normals[i][k], normals[i + 1][k1], normals[i + 1][k], fn, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)

# A tapered tube from p along dir (any direction, unlike add_cylinder which stands upright).
static func _tube(st: SurfaceTool, p: Vector3, dir: Vector3, length: float, r0: float, r1: float) -> void:
	var d := dir.normalized()
	var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(d).normalized()
	var n := 7
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var o0 := side * cos(a0) + up * sin(a0)
		var o1 := side * cos(a1) + up * sin(a1)
		var q := p + d * length
		RemakeMeshKit.add_polygon(st, PackedVector3Array([p + o0 * r0, p + o1 * r0, q + o1 * r1, q + o0 * r1]), (o0 + o1).normalized())

static func _spine_arch(edge: int, seed: int) -> Node3D:
	var rng := seeded_rng(seed, edge, 23)
	var root := Node3D.new()
	root.name = "HellSpineArch"
	var bone := new_st()
	for side in [0.08, 0.92]:   # two great ribs from the jambs meeting over the opening
		var a0: float = side
		var p := _p(edge, a0, 0.0, 0.13)
		var segs := 10
		for j in segs:
			var f := float(j) / float(segs)
			var f1 := float(j + 1) / float(segs)
			# the ribs rise near the jambs and only close in high up (1 - cos), so a hero fits under the opening
			# (item 73); each segment is a tube along the curve (add_cylinder stands upright, which stepped the rib)
			var tgt := _p(edge, a0 + (0.5 - a0) * (1.0 - cos(f1 * PI * 0.5)), SPINE_ARCH_APEX * minf(sin(f1 * PI * 0.5 + 0.2), 1.0), 0.13)
			var r := 0.07 * (1.0 - f * 0.5)
			_tube(bone, p, tgt - p, maxf((tgt - p).length(), 0.01) * 1.1, r, 0.07 * (1.0 - f1 * 0.5))
			p = tgt
	RemakeMeshKit.add_blob(bone, _p(edge, 0.5, SPINE_ARCH_APEX, 0.13), _p(edge, 0.12, 0.1, 0.12), rng, 1, 0.2)
	add_part(root, "Bones", bone, _hell_bone_material())
	return root

# Plan item 80 (owner 2026-12-16, after the original in HD 2x): Hell's lone solid pieces are not walls or totems but
# bone tusks breaking out of the floor (the original's pieces 304 / 308 / 314): one tall bent horn with two or three
# small hooks round its foot, on a heap of cracked rock. `big` is the tall cluster
# (the old pier/totem cells), small the knee-high spike (the old one-cell stray fences). Built round the cell's centre.
const TUSK_SMALL_HEIGHT := Vector2(0.55, 0.8)    # piece 314: a knee-high spike
const TUSK_BIG_HEIGHT := Vector2(1.9, 2.4)       # pieces 304 / 308: the main horn stands about a hero tall
const TUSK_TIP := Color(0.42, 0.38, 0.27)        # darker toward the tip; the rest is the walls' bone
const TUSK_ROCK := Color(0.30, 0.27, 0.31)       # the ash-grey (mauve) rubble at their roots, like the floor
static func build_tusks(seed: int, big: bool) -> Node3D:
	var rng := seeded_rng(seed, 0, 40)
	var root := Node3D.new()
	root.name = "HellTusksBig" if big else "HellTusks"
	var bone := new_st()
	var tip := new_st()
	var rock := new_st()
	var n := (3 + rng.randi() % 2) if big else (2 + rng.randi() % 2)
	var hr := TUSK_BIG_HEIGHT if big else TUSK_SMALL_HEIGHT
	var c := Vector3(0.5, 0.0, 0.5)
	var spin := rng.randf() * TAU
	var main_h := rng.randf_range(hr.x, hr.y)
	for i in n:
		# tusk 0 is the main horn, near upright with a gentle bow; the others splay out from the heap and curve up
		var ang := spin + TAU * float(i) / float(n) + rng.randf_range(-0.35, 0.35)
		var out := Vector3(cos(ang), 0.0, sin(ang))
		var h := main_h if i == 0 else main_h * rng.randf_range(0.4, 0.6)
		var r0 := (0.15 if big else 0.085) * (1.0 if i == 0 else 0.6)
		var foot := c + out * (rng.randf_range(0.0, 0.05) if i == 0 else rng.randf_range(0.08, 0.14))
		var splay := rng.randf_range(0.22, 0.36) if i == 0 else rng.randf_range(0.8, 1.1)
		var segs := 10
		var pts: Array = []
		var radii: Array = []
		var p := foot - Vector3(0, 0.05, 0)
		for j in segs + 1:   # out, up, and back again: a horn
			var f := float(j) / float(segs)
			pts.append(p)
			radii.append(r0 * maxf(1.0 - pow(f, 1.6), 0.06))
			p += (Vector3.UP + out * splay * (1.0 - f * 2.1)) * h / float(segs)
		_limb(bone, pts.slice(0, 9), radii.slice(0, 9), 8)
		_limb(tip, pts.slice(8), radii.slice(8), 8)
	# the cracked ground the tusks broke through: a heap round their roots and a few loose shards
	RemakeMeshKit.add_blob(rock, c + Vector3(0, 0.02, 0), Vector3(0.26, 0.1, 0.26) * (1.0 if big else 0.7), rng, 1, 0.4)
	for k in (4 if big else 2):
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.2, 0.36)
		RemakeMeshKit.add_blob(rock, c + Vector3(cos(a) * d, 0.02, sin(a) * d), Vector3(0.06, 0.035, 0.05) * rng.randf_range(0.7, 1.3), rng, 1, 0.4)
	add_part(root, "Bones", bone, _hell_bone_material())
	add_part(root, "Tips", tip, cached_material("kit_hell_tusk_tip", SH_PROP, {"base_color": TUSK_TIP, "roughness": 0.5, "mottle": 0.7}))
	add_part(root, "Rock", rock, cached_material("kit_hell_rubble", SH_PROP, {"base_color": TUSK_ROCK, "roughness": 0.95, "mottle": 0.7}))
	return root

# Plan item 80: a wall end in Hell is capped by a bone column on the run's end corner (the cell's north corner, the
# builder's "cap"): a stack of vertebrae from a splayed foot up past the spine, a little taller than the wall so
# the wall reads as hung between columns and nothing of it overhangs.
const BONE_COLUMN_R := 0.17
static func build_wall_cap(seed: int) -> Node3D:
	if theme == THEME_CATACOMBS:
		return _squat_pier(seed)
	if theme != THEME_HELL:
		return build_column(seed)
	return _bone_column(seed)

static func _bone_column(seed: int) -> Node3D:
	var rng := seeded_rng(seed, 0, 41)
	var root := Node3D.new()
	root.name = "HellBoneColumn"
	var bone := new_st()
	var top := SPINE_HEIGHT + 0.25
	RemakeMeshKit.add_cylinder(bone, Vector3(0, 0, 0), BONE_COLUMN_R * 0.95, BONE_COLUMN_R * 0.8, top, 9)   # the core
	var y := 0.22
	while y < top - 0.1:   # vertebra rings, bulging past the core
		var w := BONE_COLUMN_R * rng.randf_range(1.15, 1.35)
		RemakeMeshKit.add_blob(bone, Vector3(rng.randf_range(-0.015, 0.015), y, rng.randf_range(-0.015, 0.015)), Vector3(w, 0.075, w), rng, 1, 0.12)
		y += rng.randf_range(0.24, 0.3)
	RemakeMeshKit.add_blob(bone, Vector3(0, top, 0), Vector3(BONE_COLUMN_R * 1.25, 0.12, BONE_COLUMN_R * 1.25), rng, 1, 0.18)   # the knob
	for side in [-1.0, 1.0]:   # two short tusks off the crown, like the original's spines
		var sd: float = side
		var a := rng.randf() * TAU
		var o := Vector3(cos(a), 0.0, sin(a)) * sd
		var p := Vector3(0, top, 0)
		for j in 4:
			var f := float(j) / 4.0
			var dir := (Vector3.UP * (1.0 - f * 0.6) + o * (0.9 - f * 0.3)).normalized()
			_tube(bone, p, dir, 0.13, 0.06 * (1.0 - f * 0.85), 0.06 * (1.0 - (f + 0.25) * 0.85))
			p += dir * 0.1
	RemakeMeshKit.add_blob(bone, Vector3(0, 0.05, 0), Vector3(0.27, 0.12, 0.27), rng, 1, 0.35)   # the splayed foot
	# one material only (the spine's bone): a cap is on nearly every wall run, and a new surface per chunk is a draw call
	add_part(root, "Bones", bone, _hell_bone_material())
	return root

# Hell: the Caves' rough mass, blood-dark, with skulls and long bones set into its room face (an ossuary wall) and
# horn spikes on the crown.
static func _bone_wall(edge: int, seed: int, tall: bool) -> Node3D:
	var root := _rock_wall(edge, tall, Vector2i(seed & 63, (seed >> 6) & 63))
	root.name = "HellBoneWall"
	var rng := seeded_rng(seed, edge, 19)
	var h := TALL_WALL_HEIGHT if tall else WALL_HEIGHT
	_embed_bones(root, edge, rng, h, 0.30, 7 + rng.randi() % 4)
	_hell_spikes(root, edge, rng, h * 0.93, 0.18)
	return root

const HELL_BONE := Color(0.60, 0.59, 0.48)   # the original's old, slightly greenish bone
static func _hell_bone_material() -> ShaderMaterial:
	return cached_material("kit_hell_bone" + look_key(&"bone"), SH_PROP, with_look({"base_color": HELL_BONE, "roughness": 0.6, "mottle": 0.7}, &"bone"))

# Skulls (facing the room) and long bones (lying at random angles) half sunk into a wall's room face at depth ~d.
static func _embed_bones(root: Node3D, edge: int, rng: RandomNumberGenerator, h: float, d: float, n: int) -> void:
	var bone := new_st()
	var dark := new_st()
	for i in n:
		var a := rng.randf_range(0.08, 0.92)
		var y := rng.randf_range(0.2, h * 0.88)
		if rng.randf() < 0.45:
			var sc := _p(edge, a, y, d + rng.randf_range(0.02, 0.08))
			var s := rng.randf_range(0.9, 1.25)
			RemakeMeshKit.add_blob(bone, sc, Vector3(0.085, 0.08, 0.08) * s, rng, 1, 0.12)
			RemakeMeshKit.add_blob(bone, sc + _p(edge, 0.0, -0.06 * s, 0.04), Vector3(0.055, 0.03, 0.05) * s, rng, 1, 0.1)
			for e in [-1.0, 1.0]:
				var ex: float = e
				RemakeMeshKit.add_blob(dark, sc + _p(edge, ex * 0.03 * s, 0.006, 0.07 * s), Vector3(0.024, 0.024, 0.014) * s, rng, 1, 0.1)
		else:
			var ang := rng.randf_range(-0.9, 0.9)
			var length := rng.randf_range(0.35, 0.6)
			var dir := _p(edge, cos(ang), sin(ang), 0.0)
			var c := _p(edge, a, y, d + 0.02)
			var a0 := c - dir * length * 0.5
			for k in 4:   # a shaft of short segments, knobbed ends
				var f0 := float(k) / 4.0
				RemakeMeshKit.add_blob(bone, a0 + dir * length * (f0 + 0.125), Vector3(0.03, 0.03, 0.03) + dir.abs() * length * 0.11, rng, 1, 0.05)
			RemakeMeshKit.add_blob(bone, a0, Vector3(0.05, 0.05, 0.05), rng, 1, 0.2)
			RemakeMeshKit.add_blob(bone, a0 + dir * length, Vector3(0.05, 0.05, 0.05), rng, 1, 0.2)
	add_part(root, "Bones", bone, _hell_bone_material())
	add_part(root, "Sockets", dark, cached_material("kit_socket", SH_PROP, {"base_color": Color(0.02, 0.015, 0.012), "roughness": 1.0}))

# Hell pillar: skulls and vertebrae stacked on a dark core, a skull ring at the top.
static func _skull_pillar(seed: int) -> Node3D:
	var root := _rock_pillar(seed)
	root.name = "HellSkullPillar"
	var rng := seeded_rng(seed, 0, 20)
	var bone := new_st()
	var dark := new_st()
	var y := 0.25
	while y < WALL_HEIGHT * 0.95:
		var ring := 5
		for k in ring:
			var a := TAU * float(k) / float(ring) + y * 2.0
			var dir := Vector3(cos(a), 0.0, sin(a))
			var sc := dir * 0.3 + Vector3(0.0, y, 0.0)
			RemakeMeshKit.add_blob(bone, sc, Vector3(0.075, 0.07, 0.075), rng, 1, 0.12)
			RemakeMeshKit.add_blob(dark, sc + dir * 0.06 + Vector3(0.0, 0.005, 0.0), Vector3(0.03, 0.022, 0.03), rng, 1, 0.1)
		y += 0.42
	add_part(root, "Skulls", bone, _hell_bone_material())
	add_part(root, "Sockets", dark, cached_material("kit_socket", SH_PROP, {"base_color": Color(0.02, 0.015, 0.012), "roughness": 1.0}))
	return root

# Hell: a row of curved black horn spikes along a wall's crown, leaning out over the room.
static func _hell_spikes(root: Node3D, edge: int, rng: RandomNumberGenerator, h: float, t: float) -> void:
	var st := new_st()
	var n := 2 + rng.randi() % 2
	for i in n:
		var a := (float(i) + rng.randf_range(0.3, 0.7)) / float(n)
		var base := _p(edge, a, h - 0.02, t * 0.5)
		var len := rng.randf_range(0.45, 0.75)
		var segs := 5
		var r := 0.10
		var p := base
		for k in segs:
			var f := float(k) / float(segs)
			var dir := _p(edge, 0.0, 1.0 - f * 0.6, 0.35 + f * 0.8).normalized()   # up, curling out over the room
			var nxt := p + dir * (len / float(segs))
			RemakeMeshKit.add_cylinder(st, p, r * (1.0 - f), r * (1.0 - f - 1.0 / float(segs)) + 0.004, (nxt - p).length(), 6)
			p = nxt
	add_part(root, "Spikes", st, cached_material("kit_horn", SH_PROP, {"base_color": Color(0.30, 0.24, 0.18), "roughness": 0.45, "mottle": 0.5}))

# Catacombs: a round drum column on the corner (owner 2026-12-13: the Catacombs' walls end in round columns, as in
# the original), stacked drums on a round plinth with a drum capital a little proud of the wall top.
const CATACOMBS_COLUMN_R := 0.30
# One that stands alone is thick, as in the original, and in its cell more than on the corner (plan item 118): arcades spring from it.
const CATACOMBS_PILLAR_R := 0.46
const CATACOMBS_PILLAR_AT := 0.32
static func _squat_pier(seed: int, r := CATACOMBS_COLUMN_R, at := 0.0) -> Node3D:
	var rng := seeded_rng(seed, 0, 12)
	var h := WALL_HEIGHT
	var root := Node3D.new()
	root.name = "CatacombsColumn"
	var st := new_st()
	RemakeMeshKit.add_cylinder(st, Vector3(at, 0.0, at), r + 0.06, r + 0.07, 0.24, 18)              # plinth
	var y := 0.24
	while y < h - 0.30:
		var dh := minf(COURSE_HEIGHT * 0.5, h - 0.30 - y)
		var dr := r - rng.randf_range(0.0, 0.025)                                                  # worn drums
		RemakeMeshKit.add_cylinder(st, Vector3(at, y + 0.006, at), dr, dr, dh - 0.012, 18)
		y += dh
	RemakeMeshKit.add_cylinder(st, Vector3(at, h - 0.30, at), r + 0.02, r + 0.07, 0.14, 18)        # capital
	RemakeMeshKit.add_cylinder(st, Vector3(at, h - 0.16, at), r + 0.08, r + 0.08, 0.20, 18)        # abacus drum
	add_part(root, "Stone", st, stone_material(BASE_BLOOD if rng.randf() < 0.8 else 0.4))
	return root

# Catacombs stairs: a spiral of wedge steps round a round core column, centred on the cell's middle. up: the steps
# rise from the floor; down: they sink into a round well. `start` is the angle (radians, atan2(z, x) in the cell)
# where the flight begins at the floor, the side the engine's trigger is on; the flight turns from there through
# SPIRAL_SWEEP.
const SPIRAL_STEPS := 12
const SPIRAL_SWEEP := PI * 1.5
const SPIRAL_INNER := 0.30
const SPIRAL_OUTER := 1.10
static func build_spiral_stairs(up: bool, start: float, seed: int) -> Node3D:
	var rng := seeded_rng(seed, 0, 13)
	var h := WALL_HEIGHT
	var root := Node3D.new()
	root.name = "CatacombsSpiralUp" if up else "CatacombsSpiralDown"
	var st := new_st()
	var c := Vector3(0.5, 0.0, 0.5)
	var bottom := 0.0 if up else STAIRWELL_BOTTOM
	RemakeMeshKit.add_cylinder(st, c + Vector3(0.0, bottom, 0.0), SPIRAL_INNER, SPIRAL_INNER, h - bottom, 18)   # core
	RemakeMeshKit.add_cylinder(st, c + Vector3(0.0, h - 0.18, 0.0), SPIRAL_INNER + 0.08, SPIRAL_INNER + 0.08, 0.18, 18)
	var rise := (h - 0.35) / float(SPIRAL_STEPS) if up else (-bottom - 0.05) / float(SPIRAL_STEPS)
	var da := SPIRAL_SWEEP / float(SPIRAL_STEPS)
	for i in SPIRAL_STEPS:
		var a0 := start + float(i) * da
		var a1 := a0 + da * 1.04
		var top := float(i + 1) * rise if up else -float(i + 1) * rise
		var base := 0.0 if up else bottom
		if up:
			base = maxf(top - 0.45, 0.0)   # open soffit under the higher steps, solid near the floor
		_wedge(st, c, a0, a1, SPIRAL_INNER, SPIRAL_OUTER - rng.randf_range(0.0, 0.03), base, top + rng.randf_range(-0.01, 0.0))
	if not up:
		# the well: a low curb round the hole
		RemakeMeshKit.add_cylinder(st, c + Vector3(0.0, -0.02, 0.0), SPIRAL_OUTER + 0.10, SPIRAL_OUTER + 0.10, 0.08, 24)
	add_part(root, "Stone", st, stone_material(BASE_BLOOD))
	if not up:
		var dark := new_st()
		RemakeMeshKit.add_cylinder(dark, c + Vector3(0.0, bottom - 0.02, 0.0), SPIRAL_OUTER, SPIRAL_OUTER, 0.02, 24)
		add_part(root, "Well", dark, cached_material("kit_socket", SH_PROP, {"base_color": Color(0.02, 0.015, 0.012), "roughness": 1.0}))
	return root

# A wedge step between angles a0..a1 and radii r0..r1 from y0 to y1, around centre c (y up).
static func _wedge(st: SurfaceTool, c: Vector3, a0: float, a1: float, r0: float, r1: float, y0: float, y1: float) -> void:
	var d0 := Vector3(cos(a0), 0.0, sin(a0))
	var d1 := Vector3(cos(a1), 0.0, sin(a1))
	var i0 := c + d0 * r0
	var o0 := c + d0 * r1
	var i1 := c + d1 * r0
	var o1 := c + d1 * r1
	var up := Vector3.UP
	RemakeMeshKit.add_polygon(st, PackedVector3Array([i0 + up * y1, o0 + up * y1, o1 + up * y1, i1 + up * y1]), Vector3.UP)
	RemakeMeshKit.add_polygon(st, PackedVector3Array([i0 + up * y0, i1 + up * y0, o1 + up * y0, o0 + up * y0]), Vector3.DOWN)
	var mid := (a0 + a1) * 0.5
	RemakeMeshKit.add_polygon(st, PackedVector3Array([o0 + up * y0, o1 + up * y0, o1 + up * y1, o0 + up * y1]), Vector3(cos(mid), 0.0, sin(mid)))
	RemakeMeshKit.add_polygon(st, PackedVector3Array([i0 + up * y0, o0 + up * y0, o0 + up * y1, i0 + up * y1]), Vector3(sin(a0), 0.0, -cos(a0)))
	RemakeMeshKit.add_polygon(st, PackedVector3Array([o1 + up * y0, i1 + up * y0, i1 + up * y1, o1 + up * y1]), Vector3(-sin(a1), 0.0, cos(a1)))

# What lies in a Catacombs burial niche: a skull on the sill, often with a long bone or two beside it.
static func _niche_remains(root: Node3D, edge: int, rng: RandomNumberGenerator, along: float, y: float, depth: float) -> void:
	var bone := new_st()
	var dark := new_st()
	var a := along + rng.randf_range(-0.06, 0.06)
	var sc := _p(edge, a, y + 0.075, depth)
	RemakeMeshKit.add_blob(bone, sc, Vector3(0.075, 0.07, 0.07), rng, 1, 0.12)                     # cranium
	RemakeMeshKit.add_blob(bone, sc + _p(edge, 0.0, -0.05, 0.035), Vector3(0.05, 0.03, 0.045), rng, 1, 0.1)   # jaw
	for s in [-1.0, 1.0]:
		var e: float = s
		RemakeMeshKit.add_blob(dark, sc + _p(edge, e * 0.028, 0.005, 0.06), Vector3(0.022, 0.022, 0.012), rng, 1, 0.1)   # sockets
	if rng.randf() < 0.7:
		var bx := clampf(a + (0.17 if rng.randf() < 0.5 else -0.17), 0.2, 0.8)
		_box(bone, edge, bx - 0.11, bx + 0.11, y + 0.005, y + 0.04, depth - 0.03, depth + 0.01, 0.012)
	add_part(root, "NicheBones", bone, _bone_material())
	add_part(root, "NicheSockets", dark, _socket_material())

# ---------------------------------------------------------------------------------------------------------
# Plumbing, shared with RemakeCathedralProps (cathedral_props.gd)

static func seeded_rng(seed: int, edge: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(seed, edge, salt))
	return rng

static func new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

## Item 82: while the level builder makes pieces it merges and frees, add_part keeps each part's arrays (meta
## "arrays") instead of committing a mesh that the merge would read back. Never on for anything that stays a node.
static var capture := false

static func add_part(parent: Node3D, part_name: String, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	# Tangents only where the material reads NORMAL_MAP (the wood); stone, floor and metal set NORMAL directly,
	# and generating them for every part was the bulk of a level's build time.
	var sm := mat as ShaderMaterial
	var wood := sm != null and sm.shader == SH_WOOD
	if capture:
		if wood:
			st.generate_tangents()
		mi.set_meta(&"arrays", st.commit_to_arrays())
	elif wood:
		mi.mesh = RemakeMeshKit.commit(st)
	else:
		mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi

# One material per key for the whole run, so every piece and prop using it batches. make() builds it once.
static func cached(key: String, make: Callable) -> Material:
	if _materials.has(key):
		var hit: Material = _materials[key]
		return hit
	var m: Material = make.call()
	_materials[key] = m
	return m

static func cached_material(key: String, shader: Shader, params: Dictionary) -> ShaderMaterial:
	var make := func() -> Material:
		var m := ShaderMaterial.new()
		m.shader = shader
		for k in params:
			m.set_shader_parameter(k, params[k])
		return m
	var mat: ShaderMaterial = cached(key, make)
	return mat

static func stone_material(blood: float) -> ShaderMaterial:
	var b := snappedf(clampf(blood, 0.0, 1.0), 0.05)
	var params: Dictionary = with_look(THEME_STONE[theme], &"wall")
	params["blood_amount"] = b
	if theme == THEME_CRYPT:
		params["inlay_map"] = Blood.map()
	var key := "stone_%.2f" % b if theme == THEME_CATHEDRAL else "stone_%s_%.2f" % [theme, b]
	return cached_material(key + _gore(params) + look_key(&"wall"), SH_STONE, params)

static func _gore(params: Dictionary) -> String:
	if not gory:
		return ""
	params["gory"] = 1.0
	params["blood_map"] = Blood.map()
	return "_gory"

static func floor_material(blood: float) -> ShaderMaterial:
	var b := snappedf(clampf(blood, 0.0, 1.0), 0.05)
	if theme == THEME_CAVES or theme == THEME_HIVE:
		b = 0.0   # per-cell blood made square patches on the continuous rock floor; gore comes from props there
	elif theme == THEME_HELL:
		b = 0.1   # a little old blood everywhere (per-cell values would make square patches)
	var params: Dictionary = with_look(THEME_FLOOR[theme], &"floor")
	params["blood_amount"] = b
	if theme == THEME_CRYPT:
		params["inlay_map"] = Blood.map()
		return cached_material("floor_crypt" + look_key(&"floor"), SH_RING_FLOOR, params)
	var key := "floor_%.2f" % b if theme == THEME_CATHEDRAL else "floor_%s_%.2f" % [theme, b]
	return cached_material(key + _gore(params) + look_key(&"floor"), SH_FLOOR, params)

static func mass_material() -> ShaderMaterial:
	return cached_material("mass_%s%s" % [theme, look_key(&"mass")], SH_FLOOR, with_look(THEME_MASS.get(theme, THEME_MASS[THEME_CATHEDRAL]), &"mass"))

static func wood_material(c: Color) -> ShaderMaterial:
	return cached_material("wood_%s" % c.to_html(false), SH_WOOD, {"base_color": c, "grain_vertical": true})

# rust: 0 bright worked iron .. 1 flaking, matt rust (remake_metal.gdshader's `rust`).
static func metal_material(c: Color, rust: float = 0.0) -> ShaderMaterial:
	var r := snappedf(clampf(rust, 0.0, 1.0), 0.05)
	return cached_material("metal_%s_%.2f" % [c.to_html(false), r], SH_METAL, {"base_color": c, "rust": r})
