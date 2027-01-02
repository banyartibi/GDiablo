extends Node2D

# Native Godot 2.5D View
# Directly renders authentic Diablo 1 level pieces, characters, and monsters
# with 144Hz smooth camera, Godot 2D Y-sorting, and dynamic PointLight2D lighting.

const FloorItemPlacement = preload("res://scripts/floor_item_placement.gd")
const CombatLogic = preload("res://scripts/logic/d1_combat_logic.gd")
const PathLogic = preload("res://scripts/logic/d1_path_logic.gd")

var diablo_bridge = null
var is_active: bool = false
var main_receiver = null

# Nodes
var camera: Camera2D = null
var world_root: Node2D = null
var floor_root: Node2D = null
var player_node: Node2D = null
var player_sprite: Sprite2D = null
var player_light: PointLight2D = null
var player_shadow: Sprite2D = null
var shadow_texture: ImageTexture = null
var canvas_modulate: CanvasModulate = null
var shared_radial_light_texture: GradientTexture2D = null

# State tracking
# The two looks (plan item 90, docs/superpowers/specs/2026-12-22-two-looks-design.md). Set only through
# set_art_style(); G switches them. LEGACY: the 1996 pixels, drawn and lit by Godot. DEFINITIVE: the project's own art
# (the remake_* scripts, 3D layers and figures); whatever it has not redrawn yet is drawn the LEGACY way.
# Until 2026-12-22 there were more (HD 4x, HD 2x, Enhanced 1x, Authentic 1996, Remake); the values are not the same.
enum ArtStyle { LEGACY, DEFINITIVE }
const ART_STYLE_NAMES := ["Legacy", "Definitive Edition"]
const RemakeLightMapSync = preload("res://scripts/remake/character/remake_light_map_sync.gd")
const RemakeTownLayer = preload("res://scripts/remake/town/remake_town_layer.gd")
const RemakeTownLayout = preload("res://scripts/remake/town/town_layout.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const RemakeItemHost = preload("res://scripts/remake/items/item_host.gd")
const RenderQuality = preload("res://scripts/platform/render_quality.gd")
const RemakeDungeonLayer = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const RemakeGlow = preload("res://scripts/remake/remake_glow.gd")
const RemakeGoldPile = preload("res://scripts/remake/items/gold_pile.gd")
const RemakeCathedralReader = preload("res://scripts/remake/dungeon/cathedral_reader.gd")
const RemakeStairsKit = preload("res://scripts/remake/dungeon/stairs_kit.gd")   # plan item 83
const RemakeCathedralLevelBuilder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const RemakeCathedralTiles = preload("res://scripts/remake/dungeon/cathedral_tiles.gd")
const RemakeCathedralSetPieces = preload("res://scripts/remake/dungeon/cathedral_set_pieces.gd")
const RemakePieceStructure = preload("res://scripts/remake/dungeon/piece_structure.gd")
const RemakeCathedralKit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const RemakeCathedralObjects = preload("res://scripts/remake/dungeon/cathedral_objects.gd")
const RemakeSpriteDepthCutShader = preload("res://shaders/remake/remake_sprite_depth_cut.gdshader")
const REMAKE_DUNGEON_LIGHTS_INTERVAL := 1.0
const REMAKE_DUNGEON_MIN_DECODED := 0.5       # fewer decoded non-empty blocks than this share: the til does not fit the level
const REMAKE_DUNGEON_MAX_MISMATCH := 0.1      # more walkability mismatches than this share of the walkable cells: no crypt
var remake_layer: Node = null
var remake_dungeon_layer: Node = null
var remake_til := PackedInt32Array()          # l1.til, parsed once per session
var camera_look_offset := Vector2.ZERO   # free look away from the hero; only the capture scripts set it
var remake_megatiles := PackedInt32Array()    # 40 x 40 megatile ids behind the live Cathedral layer
var _remake_dungeon_level := -1               # the level the live layer was built for
var _remake_dungeon_grid_hash := 0
var _remake_dungeon_failed_level := -1        # a failed build is not retried until the level changes
var _remake_dungeon_missing_logged := -1
var _remake_dungeon_lights_clock := 0.0
# Plan item 47: the piece bands take their door edges from the engine's door objects at build time. At level entry
# that list can still be empty or short (the read gate closes during the fade-in), so the doors missing then never
# appeared until a G cycle rebuilt the layer. The build remembers its door cells; a later frame that sees more rebuilds once.
var _remake_door_cells := {}                  # Vector2i -> edge, the door edges the live piece layer was built with
var _remake_door_rebuilt_level := -1          # the level a door-driven rebuild already ran for
var _remake_door_check_ms := 0                 # plan item 47, Cathedral: next time a leafless door may re-read the grid
var _remake_piece_grid := PackedInt32Array()  # the grid and solidity the live piece layer was built from
var _remake_piece_solidity := PackedByteArray()
const RemakeCharacterAtlas = preload("res://scripts/remake/character/remake_character_atlas.gd")
const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const RemakeAtlasCrowd = preload("res://scripts/remake/character/remake_atlas_crowd.gd")
var _remake_host_hero: RemakeCharacter = null   # the hero node handed to a 3D host (_remake_set_host_hero)
var _remake_host_hero_host: Node = null
const REMAKE_LIGHT_MAP_UNIFORM := "remake_light_map"   # the Cathedral layer's global shader parameter (cathedral-render-path.md)
var _remake_light_sync := RemakeLightMapSync.new(REMAKE_LIGHT_MAP_UNIFORM)
# Remake heroes off-Town (plan 2026-12-06-remake-heroes, Task 7): the hero is a RemakeCharacter in the shared
# character atlas, and player_sprite shows its slot (see _update_remake_atlas_hero).
const REMAKE_FEET_LIFT_PX := 16.0   # the 3D feet stand on the cell centre, 16 px above player_node.position (as in the Town layer)
const REMAKE_SLOT_PX_STEP := 32     # the atlas slot follows the on-screen size in steps (a resize is a reallocation)
var remake_atlas: Node = null
var remake_hero_slot := -1
var remake_hero_class := -1
var remake_hero_tex := AtlasTexture.new()
var remake_crowd: RefCounted = null
var char_lit_remake_material: ShaderMaterial = null   # atlas slots: passthrough colour step, palette gamma, atlas texel ratio
var _remake_texel_ratio := 0.0
var _remake_crowd_n := -1   # REMAKE_CROWD, read once
var remake_layer_grid_hash := 0
var remake_piece_stats: Dictionary = {}
var _remake_retry_cooldown := 0.0
var _remake_built_with_towners := false
const DEFAULT_ART_STYLE := ArtStyle.DEFINITIVE
var art_style: int = DEFAULT_ART_STYLE
var last_level_idx: int = -999
var pending_dungeon_rebuild: bool = false
var level_stabilize_frames: int = 0
var pending_secondary_rebuild: bool = false
var secondary_rebuild_countdown: int = 0
var special_sync_countdown: int = 0
var last_gamma_value: int = -1  # bridge gamma; on change -> invalidate all palette-baked textures

# Bridge capability flags (resolved once to avoid per-frame has_method() reflection)
var _has_light_grid: bool = false
var _has_solidity_grid: bool = false
var _has_flags_grid: bool = false
var _has_trans_grid: bool = false
var _has_trans_mask: bool = false
var _has_trans_list: bool = false
var _has_special_grid: bool = false
var _has_player_pos: bool = false
var _has_current_level: bool = false
var _has_gamma: bool = false
var _has_level_loading: bool = false
# Level-transition handover: once the soak proved the native gate against the engine, the decision
# of "may I read bridge state this frame" is made by D1LevelTransitionLogic instead of polling the
# single is_level_loading() bool. See _bridge_read_gate_open().
var _gate_native: bool = false
var _gate_canary: int = 0
var logic_authority = null  # injected in tests; otherwise the /root/logic_authority autoload
var transition_logic = preload("res://scripts/logic/d1_level_transition_logic.gd").new()
# Shadow combat mirror state (P3-2 slice 1): raw (64ths) HP tracked from the monster data this
# view already fetches, chained by D1CombatLogic between fetches. AUTH_SHADOW only: it records
# divergences, it never changes what the engine does.
var _combat_state: Dictionary = CombatLogic.new_state()
# C-RNG-1 measurement support (test-side only, read by combat_soak_probe): proven-minimum
# attributable LCG rolls per engine tick, counted from the drained events themselves.
# Rules proven at the push sites: CombatMiss = the melee hit roll (player.cpp GenerateRnd(100)
# before the event); DamageToMonster of Physical type = hit roll + damage roll, +1 more when
# the event's own is_crit flag proves the crit roll also ran (failed crit rolls and the
# conditional item/Hellfire extra rolls stay unattributed - this is a lower bound). All other
# event types: 0 proven here (their rolls happen on paths not tied to the push site).
var _combat_attr_rolls := {}
# Shadow pathfinding mirror state (P3-4 slice 1): each monster's last tile (from the monster data
# this view already fetches) and one cached cost-distance field to the hero's tile. AUTH_SHADOW
# only, computed solely while parity validation is on; the engine still chooses every step.
var _path_last_tile := {}
var _path_pending: Array = []
var _path_last_plan := {}
var _path_seen_plan := {}
var _path_last_fetch_tick := {}
var _path_plan_occ := {}
var _path_last_future := {}
var _path_unknown_future := {}
var _path_prev_flush_tiles := {}
var _has_game_running: bool = false
var _has_dungeon_grid: bool = false
var _has_player_sprite: bool = false
var _has_game_tick: bool = false
var _has_monster_data: bool = false
var _has_monster_sprite: bool = false
var _has_active_lights: bool = false
var _has_active_objects: bool = false
var _has_active_items: bool = false
var _has_active_corpses: bool = false
var _has_active_missiles: bool = false
var _has_lit_bytes := false
var _has_visual_events: bool = false
var _has_combat_events: bool = false
var _has_stage_plan: bool = false
var _pf_submitted := {}
var _has_player_hp: bool = false
var _has_player_hp_raw: bool = false
var _has_object_sprite: bool = false
var _has_ground_item_sprite: bool = false
var _has_corpse_sprite: bool = false
var _has_missile_sprite: bool = false
var _has_piece_texture: bool = false
var _has_special_cel: bool = false
var _has_item_label_highlight: bool = false
var _has_label_under_mouse: bool = false
var _has_clear_cache: bool = false
var _has_zoom_vision: bool = false
var _has_map_world: bool = false
var _has_modal_active: bool = false
var _has_text_input: bool = false

func _bridge_read_gate_open() -> bool:
	## False = the engine is tearing down or rebuilding level memory; do not read bridge state.
	if not _gate_native:
		return not (_has_level_loading and diablo_bridge.is_level_loading())
	var g = diablo_bridge.get_read_gate_state()
	var native_ok: bool = transition_logic.update_from_gate(g, int(diablo_bridge.get_current_level()))
	# Canary, not a veto: the mirror is the decision maker, but a disagreement with the engine's own
	# report means one of the two is wrong, and a wrong gate here is a use-after-free crash. Loud
	# enough to notice, rate limited so a persistent disagreement cannot flood the log.
	if native_ok != bool(g.get("safe", false)):
		_gate_canary += 1
		if _gate_canary <= 5 or _gate_canary % 300 == 0:
			push_warning("gate disagreement #%d native=%s engine=%s mirror_state=%d" % [
				_gate_canary, native_ok, g.get("safe", false), transition_logic.state])
	return native_ok


func _init_bridge_caps():
	if not diablo_bridge:
		return
	_has_light_grid = diablo_bridge.has_method("get_dungeon_light_grid")
	_has_set_level_num = diablo_bridge.has_method("get_set_level_num")
	_has_dungeon_type = diablo_bridge.has_method("get_dungeon_type")
	_has_solidity_grid = diablo_bridge.has_method("get_dungeon_solidity_grid")
	_has_flags_grid = diablo_bridge.has_method("get_dungeon_flags_grid")
	_has_trans_grid = diablo_bridge.has_method("get_dungeon_trans_grid")
	_has_trans_mask = diablo_bridge.has_method("get_dungeon_trans_mask")
	_has_trans_list = diablo_bridge.has_method("get_trans_list")
	_has_special_grid = diablo_bridge.has_method("get_dungeon_special_grid")
	_has_player_pos = diablo_bridge.has_method("get_player_continuous_pos")
	_has_current_level = diablo_bridge.has_method("get_current_level")
	_has_gamma = diablo_bridge.has_method("get_gamma")
	_has_level_loading = diablo_bridge.has_method("is_level_loading")
	var auth = logic_authority
	if auth == null and is_inside_tree():
		auth = get_node_or_null("/root/logic_authority")
	_gate_native = auth != null \
		and diablo_bridge.has_method("get_read_gate_state") \
		and auth.get_authority("level_transition") == auth.AUTH_NATIVE
	if _gate_native:
		print("[25D] level_transition gate: AUTH_NATIVE (native decision)")
	_has_game_running = diablo_bridge.has_method("is_game_running")
	_has_dungeon_grid = diablo_bridge.has_method("get_dungeon_grid")
	_has_player_sprite = diablo_bridge.has_method("get_player_sprite_data")
	_has_monster_data = diablo_bridge.has_method("get_active_monsters_data")
	_has_monster_sprite = diablo_bridge.has_method("get_monster_sprite_data")
	_has_active_lights = diablo_bridge.has_method("get_active_lights")
	_has_active_objects = diablo_bridge.has_method("get_active_objects")
	_has_game_tick = diablo_bridge.has_method("get_game_tick")
	_has_active_items = diablo_bridge.has_method("get_active_items")
	_has_active_corpses = diablo_bridge.has_method("get_active_corpses")
	_has_active_missiles = diablo_bridge.has_method("get_active_missiles")
	_has_lit_bytes = diablo_bridge.has_method("lit_bytes")
	_has_visual_events = diablo_bridge.has_method("poll_visual_events")
	_has_combat_events = diablo_bridge.has_method("poll_combat_events")
	_has_stage_plan = diablo_bridge.has_method("stage_plan_step")
	_has_player_hp = diablo_bridge.has_method("get_player_hp")
	_has_player_hp_raw = diablo_bridge.has_method("get_player_hp_raw")
	_has_object_sprite = diablo_bridge.has_method("get_object_sprite_data")
	_has_checkpoint = diablo_bridge.has_method("get_checkpoint")
	_has_ground_item_sprite = diablo_bridge.has_method("get_ground_item_sprite_data")
	_has_corpse_sprite = diablo_bridge.has_method("get_corpse_sprite_data")
	_has_missile_sprite = diablo_bridge.has_method("get_missile_sprite_data")
	_has_piece_texture = diablo_bridge.has_method("get_dungeon_piece_lit_texture")
	_has_special_cel = diablo_bridge.has_method("get_special_cel_lit_texture")
	_has_item_label_highlight = diablo_bridge.has_method("is_item_label_highlight_enabled")
	_has_label_under_mouse = diablo_bridge.has_method("set_item_label_under_mouse")
	_has_clear_cache = diablo_bridge.has_method("clear_dungeon_piece_cache")
	_has_zoom_vision = diablo_bridge.has_method("set_zoom_vision_radius")
	_has_map_world = diablo_bridge.has_method("map_world_to_screen")
	_has_modal_active = diablo_bridge.has_method("is_modal_active")
	_has_text_input = diablo_bridge.has_method("is_text_input_active")
	_has_dungeon_tile = diablo_bridge.has_method("get_dungeon_tile")
	_has_pact_state = diablo_bridge.has_method("get_pact_state")

var _has_dungeon_tile: bool = false
var _has_pact_state: bool = false
var last_dungeon_hash: int = 0
var last_special_hash: int = 0
var tile_sprites: Dictionary = {} # Vector2i -> Sprite2D (Floor diamonds, z_index = -2)
var wall_sprites: Dictionary = {} # Vector2i -> Sprite2D (Upper Wall & Scenery, z_index = 0)
var special_sprites: Dictionary = {} # Vector2i -> Sprite2D (Arches, Doorways, Column Tops)
var tile_piece_ids: Dictionary = {} # Vector2i -> int (Track piece IDs for runtime door syncing)
var tile_special_ids: Dictionary = {} # Vector2i -> int (Track special CEL IDs for runtime door syncing)
var last_visible_tiles: Dictionary = {} # Vector2i -> bool (track visible tiles for efficient culling)
# T-6: the inputs of the last full tile pass in update_lighting_and_transparency(); any tile rebuild or swap
# clears _tile_pass_valid.
var _tile_pass_valid := false
var _tile_pass_tx := -1
var _tile_pass_ty := -1
var _tile_pass_rx := -1
var _tile_pass_ry := -1
var _tile_pass_mask := PackedByteArray()
var _tile_pass_grid := PackedByteArray()
var _tile_pass_list := PackedByteArray()
var last_player_frame: int = -999
var last_player_dir: int = -999
var player_texture: ImageTexture = null

# Monster tracking
var monster_nodes: Dictionary = {} # int -> Node2D
var monster_textures: Dictionary = {} # int -> ImageTexture
var monster_anim_cache: Dictionary = {} # anim_cache_key -> Texture2D (reusable monster animation frames)
var monster_last_frame: Dictionary = {}
var monster_last_dir: Dictionary = {}
# Per-frame cost of this view in microseconds (0 on frames that returned early). With D1DE_PERF=1 the view
# also prints a [PERF] line every ~10 s: frame times and how much of them the entity pass took.
const FrameStats = preload("res://scripts/perf/frame_stats.gd")
const StepShare = preload("res://scripts/perf/step_share.gd")
var perf_process_usec := 0
var perf_entities_usec := 0
# The entity pass split by function, in this order.
const PERF_SECTIONS := ["player", "remake_town", "remake_dungeon", "monsters", "torches", "objects", "corpses", "items",
	"missiles", "effects", "lighting"]
var perf_section_usec := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
var _perf_sections: Array = []   # D1DE_PERF=1: one FrameStats per PERF_SECTIONS entry
var _perf_log := OS.get_environment("D1DE_PERF") == "1"
var _perf_frames = FrameStats.new()
var _perf_entities = FrameStats.new()
var _perf_elapsed := 0.0

# Milestone 4: Dungeon Objects (Torches, Barrels, Chests, Shrines)
var object_sprites: Dictionary = {} # int (id) -> Sprite2D
var object_textures: Dictionary = {} # String ("graphic_type_frame") -> Texture2D

# Milestone 4: Dropped Items (Loot with name labels)
var item_nodes: Dictionary = {} # int (id) -> Node2D
var item_textures: Dictionary = {}
var _loot_stylebox_normal: StyleBoxFlat = null
var _loot_stylebox_magic: StyleBoxFlat = null
var _loot_stylebox_unique: StyleBoxFlat = null

# Ground loot typography & Diablo IV loot beams
const FONT_UI = preload("res://assets/fonts/Cinzel.ttf")
const TEX_LOOT_BEAM = preload("res://assets/hud/loot_beam_gradient.png")
const TEX_LOOT_FLARE = preload("res://assets/hud/loot_flare_disc.png")

const COLOR_NORMAL = Color(0.85, 0.82, 0.75, 1.0)
const COLOR_MAGIC = Color(0.45, 0.70, 1.0, 1.0)
const COLOR_UNIQUE = Color(1.0, 0.85, 0.35, 1.0)

var loot_beam_material: CanvasItemMaterial = null

# Milestone 4: Corpses (Fallen monsters & skeletons)
const DIABLO_TYPE := 110           # _monster_id in the engine's monstdat.h
var corpse_sprites: Dictionary = {} # Vector2i -> Sprite2D
var corpse_textures: Dictionary = {} # String ("corpseIdx_dir") -> ImageTexture

# Missiles & Spell Projectiles
var missile_nodes: Dictionary = {} # int (id) -> Node2D
var missile_textures: Dictionary = {} # String ("type_frame") -> ImageTexture

# D1DE Combat VFX - Native Godot 2.5D GPUParticles2D one-shot bursts
var blood_splatter_2d_scene = preload("res://scenes/effects/blood_splatter_2d.tscn")
var bone_shards_2d_scene = preload("res://scenes/effects/bone_shards_2d.tscn")
var fireball_explosion_2d_scene = preload("res://scenes/effects/fireball_explosion_2d.tscn")
var last_player_mode: int = -999
var last_player_action: String = ""
var _cached_spell_missiles: Array = []

# Torch light pool
var torch_lights: Array = []

# Sprite materials. The engine applies the player's gamma to its palette, so its pictures arrive gamma-corrected and
# get no gamma here (Rule #4). No lift either: the old 1.22 gamma / 1.10 brightness only made up for the squared
# albedo fixed in entity_hd_upscaler.gdshader on 2026-12-03.
var entity_hd_shader = preload("res://shaders/entity_hd_upscaler.gdshader")
var entity_hd_material: ShaderMaterial = null    # items, corpses: the smoothing of the Upscaler option
const ENTITY_GAMMA_LIFT := 1.0
const ENTITY_BRIGHTNESS := 1.0
# Ground shadow under the characters (_update_ground_shadow). World px for a sprite
# frame GROUND_SHADOW_REF_H tall; centre measured from the soles, to the lower left like the baked blob.
# The engine's 1x frames have empty rows below the soles (10..14 px), so the soles are found per raster
# texture (_char_raster_texture, meta GROUND_SHADOW_PAD_META), not taken from the frame bottom.
const GROUND_SHADOW_REF_H := 96.0
const GROUND_SHADOW_PAD_META := "feet_pad"   # empty rows under the soles of a raster frame (texels)
const GROUND_SHADOW_SIZE := Vector2(48.0, 22.0)
const GROUND_SHADOW_CENTER := Vector2(-12.0, -5.0)   # from the soles (the lowest opaque row), not the frame bottom
const GROUND_SHADOW_SCALE_MIN := 0.75
const GROUND_SHADOW_SCALE_MAX := 2.0
# An atlas slot (Remake hero, crowd) is ~190 world px tall with mostly empty margin, so its height says nothing
# about the body. Its disc is sized from a raster hero's body height instead (raster frames 96..128 px).
const GROUND_SHADOW_ATLAS_BODY_H := 112.0
const GROUND_SHADOW_ALPHA_DARK := 0.45     # strength where the floor is dimly lit (monsters), 1.0 where fully lit
# The lit character materials' colour step (entity_lit.gdshader). No lift: they get the art's own colour
# and the floor's light, so a flat-normal character pixel matches the floor under it (calibrated
# 2026-12-02 with the grey probes in the old art style captures).
const CHAR_LIT_GAMMA := 1.0
const CHAR_LIT_BRIGHTNESS := 1.0
# The floor's light curve (shaders/floor_light_curve.gdshaderinc; test_character_lighting.gd checks the
# two stay equal). Items, corpses and objects are unlit sprites, so floor_light_color() gives them the
# floor's colour for their cell as self_modulate.
const FLOOR_MIN_AMB := 0.18
const FLOOR_LIGHT_TINT := Color(1.0, 0.95, 0.88)
# Lit character materials (hero, monsters, Town NPCs; docs/superpowers/specs/2026-12-02-character-lighting-design.md):
# entity_lit.gdshader lights the sprite like the floor at its feet (light_map), with a lit side from the
# unmasked light map's gradient, and takes the Godot lights in light(). Items, corpses, objects keep theirs.
var entity_lit_shader = preload("res://shaders/entity_lit.gdshader")
var char_lit_material: ShaderMaterial = null            # the engine's pictures: no palette gamma (Rule #4)
var remake_sprite_cut_material: ShaderMaterial = null   # Remake Cathedral: 1x objects and missiles (no material otherwise)
const SPRITE_REACH_PX := 256.0   # the engine's largest sprite reaches no further from its feet
var _sprites_shown := false                            # the last answer of needs_depth()
var _remake_cut_sprites := {}                          # Sprite2D -> true: the sprites given a foot point since the engine's last step (needs_depth)
var _cut_sprites_before := {}                          # and in the step before, whose turn in this one may still come
var _remake_depth_cut_on := false                       # the sprite materials cut by the Cathedral layer's depth
var palette_gamma: float = 1.0   # the engine's gamma exponent, for Definitive's own art (_apply_palette_gamma)
var pbr_texture_cache: Dictionary = {} # piece_id -> CanvasTexture
var pbr_special_cache: Dictionary = {} # special_id -> CanvasTexture

# Pre-computed lighting lookup tables (eliminates 12,544 pow() calls per frame)
var DUNGEON_LIGHT_LUT: PackedByteArray = PackedByteArray([
	255, 243, 230, 217, 203, 189, 174, 158, 142, 124, 105, 84, 62, 38, 14, 0
])
var TOWN_LIGHT_LUT: PackedByteArray = PackedByteArray([
	255, 238, 221, 204, 187, 170, 153, 136, 119, 102, 85, 68, 51, 34, 17, 0
])
var cached_light_grid: PackedByteArray = PackedByteArray()
var cached_light_level_idx: int = -1

# Freestanding pillars/columns classification (must never become translucent or clip heroes).
# Only standalone narrow columns belong here; solid wall coping/roof/stair pieces fade with walls.
const KNOWN_PILLAR_PIECES: Array[int] = [
	7, 9, 15, 16, 20, 21, 24, 25, 26, 27, 28, 113, 117, 152, 208, 251, 253, 265, 267, 269, 323
]

func is_piece_pillar(piece_id: int) -> bool:
	if last_level_idx == 0:
		return false
	return piece_id in KNOWN_PILLAR_PIECES

# Definitive Edition (D1DE) visual settings (pause-menu driven)
var hero_torchlight_enabled: bool = true
var current_fog_mode: int = 0
var fog_layer: CanvasLayer = null
var fog_rect: ColorRect = null
var fog_material: ShaderMaterial = null
var current_upscaler_mode: int = 0
var current_relief_mode: int = 0
var wet_floor: bool = true
var current_hdr_level: int = 1

# Continuous 2.5D GPU Isometric Lightmap & Shared Tile PBR Material
var d1de_pbr_shader = preload("res://shaders/d1de_25d_pbr.gdshader")
var dungeon_tile_material: ShaderMaterial = null
var light_image: Image = null
var light_map_texture: ImageTexture = null
# The same light map without the Cathedral solidity mask (characters take their light direction from it).
var light_map_raw_image: Image = null
var light_map_raw_texture: ImageTexture = null

# Smooth Camera & Movement
var player_target_pos: Vector2 = Vector2.ZERO
var time_accum: float = 0.0

# Zoom Steps
var zoom_levels = [0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0]
var current_zoom_idx: int = 3 # Default: 1.5x
# The names of the things on the floor and of the townsmen keep the screen size they have at this zoom (the
# default 1.5x) at every camera zoom, the wheel's steps and a phone's pinch alike: font, padding, border, shadow.
const LABEL_REF_ZOOM := 1.5
var item_label_scale := 1.0 # larger on a phone, whose pixels are small
var label_room = null # touch_label_room.gd on a phone: keeps those names out from under the controls
var names_on: CanvasLayer = null # screen_names.gd on a phone: the names lie on the screen itself; null: each on its thing, in this view

# D1 Resolution (for input mapping)
var d1_width: int = 2560
var d1_height: int = 1440

func _ready():
	visible = false
	set_process(false)
	setup_scene_hierarchy()

func setup_scene_hierarchy():
	# 2D World Root with Y-sorting
	floor_root = Node2D.new()
	floor_root.name = "FloorRoot"
	floor_root.y_sort_enabled = false
	add_child(floor_root)

	world_root = Node2D.new()
	world_root.name = "WorldRoot"
	world_root.y_sort_enabled = true
	_apply_texture_filtering()
	add_child(world_root)

	# Atmospheric Gothic Crypt Canvas Modulate (Pure 1.0 ambient so dLight controls contrast cleanly)
	canvas_modulate = CanvasModulate.new()
	canvas_modulate.name = "CryptModulate"
	canvas_modulate.color = Color(1.0, 1.0, 1.0)
	add_child(canvas_modulate)

	# Continuous GPU Isometric Lightmap & Shared Tile PBR Material
	light_image = Image.create(112, 112, false, Image.FORMAT_R8)
	light_image.fill(Color(0, 0, 0, 1))
	light_map_texture = ImageTexture.create_from_image(light_image)
	light_map_raw_image = Image.create(112, 112, false, Image.FORMAT_R8)
	light_map_raw_image.fill(Color(0, 0, 0, 1))
	light_map_raw_texture = ImageTexture.create_from_image(light_map_raw_image)
	dungeon_tile_material = ShaderMaterial.new()
	dungeon_tile_material.shader = d1de_pbr_shader
	dungeon_tile_material.set_shader_parameter("light_map", light_map_texture)
	dungeon_tile_material.set_shader_parameter("is_town", false)
	dungeon_tile_material.set_shader_parameter("relief_mode", current_relief_mode)
	dungeon_tile_material.set_shader_parameter("wet_floor", wet_floor)
	dungeon_tile_material.set_shader_parameter("pixel_art_aa", true)   # both looks draw the engine's 64 px pieces

	# Smooth 144Hz Camera2D
	camera = Camera2D.new()
	camera.name = "Camera2D"
	camera.position_smoothing_enabled = false
	var z = zoom_levels[current_zoom_idx]
	camera.zoom = Vector2(z, z)
	add_child(camera)
	_apply_zoom_vision(z)

	# Sprite materials
	entity_hd_material = ShaderMaterial.new()
	entity_hd_material.shader = entity_hd_shader
	entity_hd_material.set_shader_parameter("upscaler_mode", current_upscaler_mode)
	entity_hd_material.set_shader_parameter("gamma", ENTITY_GAMMA_LIFT)
	entity_hd_material.set_shader_parameter("brightness", ENTITY_BRIGHTNESS)
	char_lit_material = ShaderMaterial.new()
	char_lit_material.shader = entity_lit_shader
	char_lit_material.set_shader_parameter("upscaler_mode", current_upscaler_mode)
	char_lit_material.set_shader_parameter("gamma", CHAR_LIT_GAMMA)
	char_lit_material.set_shader_parameter("brightness", CHAR_LIT_BRIGHTNESS)
	char_lit_material.set_shader_parameter("light_map", light_map_texture)
	char_lit_material.set_shader_parameter("light_map_raw", light_map_raw_texture)
	char_lit_material.set_shader_parameter("texels_per_world_px", 1.0)
	remake_sprite_cut_material = ShaderMaterial.new()
	remake_sprite_cut_material.shader = RemakeSpriteDepthCutShader
	# Remake atlas slots: rendered 3D, not palette art. The colour step passes the pixels through (no xBRZ on a
	# smooth render), and it gets the palette gamma, which the engine's pictures already carry (the Town layer applies
	# it to its 3D image too, Rule #4);
	# texels_per_world_px follows the slot size (_update_remake_atlas_hero).
	char_lit_remake_material = char_lit_material.duplicate()
	char_lit_remake_material.set_shader_parameter("upscaler_mode", 4)
	_apply_palette_gamma(30)   # exponent 1.0 until the gamma poll reads the engine's value
	set_town_sun(SUN_DIR, SUN_COLOR, sun_strength)

	# 2D Atmospheric Fog Layer (Crypt Mist & Dense Drift)
	fog_layer = CanvasLayer.new()
	fog_layer.name = "AtmosphericFogLayer"
	fog_layer.layer = 5
	add_child(fog_layer)
	fog_rect = ColorRect.new()
	fog_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog_material = ShaderMaterial.new()
	fog_material.shader = preload("res://shaders/atmospheric_fog_2d.gdshader")
	fog_material.set_shader_parameter("fog_mode", current_fog_mode)
	fog_rect.material = fog_material
	fog_layer.add_child(fog_rect)
	_update_fog()

	# Player Entity (participates in Y-sorting under world_root)
	setup_player_node()

# The G toggle: the other look.
func next_art_style() -> int:
	return ArtStyle.LEGACY if art_style == ArtStyle.DEFINITIVE else ArtStyle.DEFINITIVE

# The Definitive dungeons' floor mist (Options -> Floor Mist): the layer now on screen and every later one.
func set_floor_mist(on: bool) -> void:
	RemakeDungeonLayer.mist_on = on
	if remake_dungeon_layer != null:
		remake_dungeon_layer.set_mist(on)

func get_floor_mist() -> bool:
	return RemakeDungeonLayer.mist_on

func get_art_style() -> int:
	return art_style

func _remake_town_active() -> bool:
	return art_style == ArtStyle.DEFINITIVE and is_active and is_town_level()

func _remake_dungeon_active() -> bool:
	return art_style == ArtStyle.DEFINITIVE and is_active and _remake_dungeon_theme() != &""

# The Remake dungeon band of the current level, or &"" where Definitive has none yet (the Legacy way draws it):
# Cathedral levels 1-4 with dungeon type 1, Catacombs levels 5-8 with dungeon type 2 (spec 2026-12-13). The type
# check keeps quest set levels of another type out (a bridge without get_dungeon_type keeps the level range).
func _remake_dungeon_theme() -> StringName:
	var t := -1
	if diablo_bridge != null and diablo_bridge.has_method("get_dungeon_type"):
		t = int(diablo_bridge.get_dungeon_type())
	if is_cathedral_level() and (t == -1 or t == 1):
		return RemakeCathedralKit.THEME_CATHEDRAL
	# a quest set level keeps the currlevel of the level it was entered from, so its own dungeon type decides
	# (Lazarus' lair: Cathedral; the Chamber of Bone: Catacombs; Poisoned Water: Caves), under its own set-level key (RC-3)
	if t >= 1 and t <= 3 and _remake_set_level() > 0:
		return [&"", RemakeCathedralKit.THEME_CATHEDRAL, RemakeCathedralKit.THEME_CATACOMBS, RemakeCathedralKit.THEME_CAVES][t]
	if last_level_idx >= 5 and last_level_idx <= 8 and (t == -1 or t == 2):
		return RemakeCathedralKit.THEME_CATACOMBS
	if last_level_idx >= 9 and last_level_idx <= 12 and (t == -1 or t == 3):
		return RemakeCathedralKit.THEME_CAVES
	if last_level_idx >= 13 and last_level_idx <= 16 and (t == -1 or t == 4):
		return RemakeCathedralKit.THEME_HELL
	# Hellfire (owner-approved frames 2026-12-13): the Hive (Nest, DTYPE_NEST 5) on 17-20, the Crypt (DTYPE_CRYPT 6) on 21-24
	if last_level_idx >= 17 and last_level_idx <= 20 and t == 5:
		return RemakeCathedralKit.THEME_HIVE
	if last_level_idx >= 21 and last_level_idx <= 24 and t == 6:
		return RemakeCathedralKit.THEME_CRYPT
	return &""

# Quest set levels reuse currlevel (the Skeleton King's lair reads as level 1, the Bone Chamber as 2, Poisoned Water
# as 4); the bridge exposes no set-level flag, so the dungeon type is the check: only type 1 (Cathedral) passes. A
# bridge without the getter keeps the level-range behaviour.
func _remake_dungeon_type_is_cathedral() -> bool:
	if diablo_bridge == null or not diablo_bridge.has_method("get_dungeon_type"):
		return true
	return int(diablo_bridge.get_dungeon_type()) == 1

# RC-3: the identity of the level the Remake dungeon layer is built for. A quest set level (the bridge's
# get_set_level_num: 0 regular, >0 the engine's _setlevels value, -1 not readable right now) reuses currlevel, so it
# gets its own key, SET_LEVEL_KEY_BASE + setlvlnum: it never shares a build, a failed-build mark or a seed with the
# regular level of the same number, and the regular levels' set pieces (Butcher's room, Skeleton King's tomb) are
# never searched for in it. A bridge without the getter keeps the plain level number.
const SET_LEVEL_KEY_BASE := 100
var _has_set_level_num := false
var _has_dungeon_type := false
# The engine's set-level number (0 regular level, -1 unreadable or no getter).
const SL_POISONWATER := 4
const Q_PWATER := 13            # its quest (objdat.h, quest_id)
const WATER_CLEARS_S := 1.6     # the engine's 32 palette steps
func _remake_set_level() -> int:
	if _has_set_level_num and diablo_bridge != null:
		return int(diablo_bridge.get_set_level_num())
	return -1

# --- Plan item 60: the Remake build happens under the Loading screen ---
# bridge_receiver keeps its Loading screen up after a level load while this says the level's Remake layer is still
# to be built or building, and tells the view so (set_remake_loading_hold); the layers then build in long slices,
# since the screen hides the hitch.
const REMAKE_HOLD_BUDGET_US := 100000
var remake_loading_hold := false

## True while Remake draws this level and its layer is not built yet (still to start, or building). A level whose
## build failed, or one Remake has no band for, is never pending.
func remake_build_pending() -> bool:
	if not is_active or art_style != ArtStyle.DEFINITIVE or diablo_bridge == null:
		return false
	if _remake_town_active():
		return pending_dungeon_rebuild or not _remake_layer_live() or remake_layer.building
	if _remake_dungeon_active():
		if _remake_level_key() == _remake_dungeon_failed_level:
			return false
		return pending_dungeon_rebuild or level_stabilize_frames > 0 or not _remake_dungeon_layer_live() \
			or remake_dungeon_layer.building or _remake_dungeon_level != _remake_level_key() \
			or (remake_loading_hold and not remake_dungeon_layer.rehearsed)
	return false

func set_remake_loading_hold(on: bool) -> void:
	remake_loading_hold = on
	if not on:
		_clear_rehearsal_sprays()
		if _remake_dungeon_layer_live():
			remake_dungeon_layer.end_rehearsal()
	var budget: int = REMAKE_HOLD_BUDGET_US if on else RemakeDungeonLayer.BUILD_BUDGET_US
	if _remake_layer_live():
		remake_layer.budget_us = budget
	if _remake_dungeon_layer_live():
		remake_dungeon_layer.budget_us = budget

# Under the Loading screen a new dungeon level draws once what its fights will bring on (fx_rehearsal.gd), the sprays of
# blood, bone and fire of the 2D view with it; the screen stays until that is through.
var _rehearsal_sprays: Array[Node2D] = []

func _rehearse() -> void:
	if not remake_dungeon_layer.rehearse():
		_clear_rehearsal_sprays()
	elif not remake_dungeon_layer.building and _rehearsal_sprays.is_empty():
		for scene: PackedScene in [blood_splatter_2d_scene, bone_shards_2d_scene, fireball_explosion_2d_scene]:
			var spray: Node2D = scene.instantiate()
			spray.position = player_node.position if player_node else Vector2.ZERO
			world_root.add_child(spray)
			_rehearsal_sprays.append(spray)

func _clear_rehearsal_sprays() -> void:
	for spray in _rehearsal_sprays:
		if is_instance_valid(spray):
			spray.free()
	_rehearsal_sprays.clear()

func _remake_level_key() -> int:
	if _has_set_level_num and diablo_bridge != null:
		var sl := int(diablo_bridge.get_set_level_num())
		if sl > 0:
			return SET_LEVEL_KEY_BASE + sl
	return last_level_idx

func set_art_style(style: int) -> void:
	if style != ArtStyle.LEGACY and style != ArtStyle.DEFINITIVE:
		style = DEFAULT_ART_STYLE
	if style == art_style:
		return
	art_style = style
	_remake_dungeon_failed_level = -1   # G retries a failed Cathedral build
	pbr_texture_cache.clear()
	pbr_special_cache.clear()
	_forget_sprite_pictures()
	if dungeon_tile_material:
		dungeon_tile_material.set_shader_parameter("relief_mode", current_relief_mode)
	_apply_texture_filtering()
	rebuild_dungeon_tiles()
	var inline_light = diablo_bridge.get_dungeon_light_grid() if _has_light_grid else PackedByteArray()
	var inline_solid = diablo_bridge.get_dungeon_solidity_grid() if _has_solidity_grid else PackedByteArray()
	var inline_pos = diablo_bridge.get_player_continuous_pos() if _has_player_pos else {}
	update_lighting_and_transparency(inline_light, inline_solid, inline_pos)
	print("[Native 2.5D View] Look: %s" % ART_STYLE_NAMES[style])

# Drop every sprite picture taken from the engine, so the next frame asks for them again (another look, another gamma,
# another level).
func _forget_sprite_pictures() -> void:
	_last_game_tick = -1
	_all_monsters_clock = ALL_MONSTERS_S
	player_texture = null
	last_player_frame = -999
	last_player_dir = -999
	last_player_mode = -999
	last_player_action = ""
	monster_textures.clear()
	monster_anim_cache.clear()
	monster_last_frame.clear()
	monster_last_dir.clear()
	object_textures.clear()
	item_textures.clear()
	corpse_textures.clear()
	missile_textures.clear()

# The engine's picture of one sprite frame ({width, height, rgba}), or null when it has none.
static func _engine_image(frame: Dictionary) -> Image:
	var w := int(frame.get("width", 0))
	var h := int(frame.get("height", 0))
	var rgba: PackedByteArray = frame.get("rgba", PackedByteArray())
	if w <= 0 or h <= 0 or rgba.size() != w * h * 4:
		return null
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)

func _apply_texture_filtering() -> void:
	if world_root:
		world_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if floor_root:
		floor_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var ent_filter = CanvasItem.TEXTURE_FILTER_LINEAR if current_upscaler_mode != 4 else CanvasItem.TEXTURE_FILTER_NEAREST
	if player_sprite:
		player_sprite.texture_filter = ent_filter
	for m_root in monster_nodes.values():
		if is_instance_valid(m_root):
			var s = m_root.get_node_or_null("Sprite") as Sprite2D
			if s:
				s.texture_filter = ent_filter

func get_or_create_shadow_texture() -> ImageTexture:
	if shadow_texture != null:
		return shadow_texture
	var sw = 36
	var sh = 18
	var img = Image.create(sw, sh, false, Image.FORMAT_RGBA8)
	var cx = float(sw) * 0.5
	var cy = float(sh) * 0.5
	var rx = cx - 1.0
	var ry = cy - 1.0
	for y in range(sh):
		for x in range(sw):
			var nx = (float(x) + 0.5 - cx) / rx
			var ny = (float(y) + 0.5 - cy) / ry
			var dist_sq = nx * nx + ny * ny
			if dist_sq < 1.0:
				var alpha = clampf((1.0 - sqrt(dist_sq)) * 2.0, 0.0, 1.0)
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, alpha * 0.88))
			else:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
	shadow_texture = ImageTexture.create_from_image(img)
	return shadow_texture

# A character's ground shadow node (child of the hero / monster root, below the sprite, above the floor).
func _new_ground_shadow(shadow_name: String) -> Sprite2D:
	var sh := Sprite2D.new()
	sh.name = shadow_name
	sh.texture = get_or_create_shadow_texture()
	sh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # the 36x18 disc is scaled down; nearest would stair-step it
	sh.centered = true
	sh.z_index = -1
	sh.visible = false
	return sh

# A character frame from the engine's 1x raster as a texture, with the empty rows under the lowest opaque
# pixel remembered for the ground shadow.
func _char_raster_texture(img: Image) -> ImageTexture:
	var tex := ImageTexture.create_from_image(img)
	var used := img.get_used_rect()
	tex.set_meta(GROUND_SHADOW_PAD_META, float(img.get_height() - used.end.y) if used.size.y > 0 else 0.0)
	return tex

# Diablo's shadow is not a separate effect: it is part of the sprite art, opaque palette-index-0 pixels to the lower
# left of the feet, and the engine's raster drops index 0 as transparent (render_bridge.cpp RasterizeClxSpriteRgba).
# So every character gets this soft ellipse where that shadow would be. No tint (Rule #4): black, alpha only, scaled
# by `strength` (the floor light at a monster's feet; the hero and Town are fully lit).
# The disc scale for a sprite `world_h` world px tall; an atlas slot uses the raster hero's body height.
static func ground_shadow_scale(world_h: float, is_atlas_slot: bool) -> float:
	var h := GROUND_SHADOW_ATLAS_BODY_H if is_atlas_slot else world_h
	return clampf(h / GROUND_SHADOW_REF_H, GROUND_SHADOW_SCALE_MIN, GROUND_SHADOW_SCALE_MAX)

func _update_ground_shadow(shadow: Sprite2D, sprite: Sprite2D, strength: float = 1.0) -> void:
	if shadow == null:
		return
	if sprite == null or sprite.texture == null:
		if shadow.visible:
			shadow.visible = false
		return
	var k := ground_shadow_scale(float(sprite.texture.get_height()) * sprite.scale.y, sprite.texture is AtlasTexture)
	var tex_size: Vector2 = shadow.texture.get_size()
	var want_scale := Vector2(GROUND_SHADOW_SIZE.x / tex_size.x, GROUND_SHADOW_SIZE.y / tex_size.y) * k
	var feet_pad: float = float(sprite.texture.get_meta(GROUND_SHADOW_PAD_META, 0.0)) * sprite.scale.y
	var want_pos := GROUND_SHADOW_CENTER * k + Vector2(0.0, -feet_pad)
	if shadow.scale != want_scale:
		shadow.scale = want_scale
	if shadow.position != want_pos:
		shadow.position = want_pos
	var a := clampf(strength, 0.0, 1.0)
	if not is_equal_approx(shadow.modulate.a, a):
		shadow.modulate.a = a
	if not shadow.visible:
		shadow.visible = true

func setup_player_node():
	player_node = Node2D.new()
	player_node.name = "PlayerEntity"
	player_node.z_index = 0
	world_root.add_child(player_node)

	# Ground shadow (see _update_ground_shadow)
	player_shadow = _new_ground_shadow("PlayerShadow")
	player_node.add_child(player_shadow)

	# Hero Sprite2D (authentic animated Diablo 1 & Hellfire character)
	player_sprite = Sprite2D.new()
	player_sprite.name = "PlayerSprite"
	player_sprite.centered = true
	player_sprite.material = char_lit_material
	player_node.add_child(player_sprite)

	# Hero Torch Light (no shadows: nothing in the level occludes 2D lights)
	shared_radial_light_texture = create_radial_light_texture(512)
	player_light = PointLight2D.new()
	player_light.name = "HeroTorchLight"
	player_light.texture = shared_radial_light_texture
	player_light.texture_scale = 2.4
	player_light.color = Color(1.0, 0.90, 0.78)
	player_light.energy = 0.35
	player_light.enabled = true
	player_light.position = Vector2(0, -16)
	player_light.shadow_enabled = false
	player_node.add_child(player_light)

func create_radial_light_texture(size: int) -> GradientTexture2D:
	var grad = Gradient.new()
	grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex = GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.96, 0.5)
	tex.width = size
	tex.height = size
	return tex

# --- Definitive Edition (D1DE) Settings (Pause-menu driven) ---

func set_soft_torchlight(enabled: bool) -> void:
	hero_torchlight_enabled = enabled
	if player_light:
		var is_town = (last_level_idx == 0)
		player_light.enabled = (not is_town) and hero_torchlight_enabled

func set_atmospheric_fog(mode: int) -> void:
	current_fog_mode = mode
	_update_fog()

func _update_fog() -> void:
	if not fog_layer or not fog_material:
		return
	var is_town = (last_level_idx == 0)
	if not is_active or is_town or current_fog_mode == 0:
		fog_layer.visible = false
	else:
		fog_layer.visible = true
		fog_material.set_shader_parameter("fog_mode", current_fog_mode)

func set_upscaler_mode(mode: int) -> void:
	current_upscaler_mode = mode
	if entity_hd_material:
		entity_hd_material.set_shader_parameter("upscaler_mode", mode)
	for m in _character_materials():
		m.set_shader_parameter("upscaler_mode", mode)
	if char_lit_remake_material:
		char_lit_remake_material.set_shader_parameter("upscaler_mode", 4)   # always passthrough (a 3D render)
	_apply_texture_filtering()

## The 3D picture as the player chose it (upscaler_3d.gd), at once.
func show_upscaler_3d() -> void:
	for layer in [remake_layer, remake_dungeon_layer]:
		if layer != null and is_instance_valid(layer) and layer.viewport != null:
			RenderQuality.fit(layer.viewport)

func set_relief_mode(mode: int) -> void:
	current_relief_mode = mode
	if dungeon_tile_material:
		dungeon_tile_material.set_shader_parameter("relief_mode", mode)

func set_wet_floor(enabled: bool) -> void:
	wet_floor = enabled
	if dungeon_tile_material:
		dungeon_tile_material.set_shader_parameter("wet_floor", enabled)

func set_hdr_level(level: int) -> void:
	current_hdr_level = clamp(level, 0, 3)
	RemakeGlow.level = current_hdr_level   # Definitive's 3D layers have their own environments
	if remake_layer != null and is_instance_valid(remake_layer):
		remake_layer.set_glow_level(current_hdr_level)
	if _remake_dungeon_layer_live():
		remake_dungeon_layer.set_glow_level(current_hdr_level)

func apply_all_d1de_settings(torch: bool, fog: int, upscaler: int, relief: int, wet: bool, hdr: int = 1) -> void:
	set_soft_torchlight(torch)
	set_atmospheric_fog(fog)
	set_upscaler_mode(upscaler)
	set_relief_mode(relief)
	set_wet_floor(wet)
	set_hdr_level(hdr)

func activate():
	if floor_root == null:
		setup_scene_hierarchy()
	is_active = true
	if names_on != null:
		names_on.visible = true
	_init_bridge_caps()
	var cur_lvl = diablo_bridge.get_current_level() if (_has_current_level and diablo_bridge) else 0
	var cur_grid = diablo_bridge.get_dungeon_grid() if (_has_dungeon_grid and diablo_bridge) else PackedInt32Array()
	var cur_hash = hash(cur_grid) if cur_grid.size() >= 112 * 112 else 0
	var cur_spec = diablo_bridge.get_dungeon_special_grid() if (_has_special_grid and diablo_bridge) else PackedInt32Array()
	var cur_spec_hash = hash(cur_spec) if cur_spec.size() >= 112 * 112 else 0

	var p_pos = diablo_bridge.get_player_continuous_pos() if (_has_player_pos and diablo_bridge) else {}
	var px = float(p_pos.get("pos_x", 25.0))
	var py = float(p_pos.get("pos_y", 25.0))
	var p_target = Vector2((px - py) * 32.0, (px + py) * 16.0 + 16.0)
	if player_node:
		player_node.position = p_target
	if camera:
		camera.position = Vector2((px - py) * 32.0, (px + py) * 16.0)

	# Rebuild only if level changed, grid/special geometry changed, or tile sprites are not yet created.
	# Preserves cached tile sprites on fast-path mode switches (e.g. 3D -> Blit -> 2.5D) for 0ms instant switching!
	var needs_rebuild = (cur_lvl != last_level_idx) or (cur_hash != last_dungeon_hash) or (has_special_pieces() and cur_spec_hash != last_special_hash) or tile_sprites.is_empty()
	if needs_rebuild:
		var level_changed = (cur_lvl != last_level_idx)
		last_level_idx = cur_lvl
		last_dungeon_hash = cur_hash
		if level_changed and _has_clear_cache and diablo_bridge:
			diablo_bridge.clear_dungeon_piece_cache()
		if cur_grid.size() >= 112 * 112:
			rebuild_dungeon_tiles()
			var inline_light = diablo_bridge.get_dungeon_light_grid() if _has_light_grid else PackedByteArray()
			var inline_solid = diablo_bridge.get_dungeon_solidity_grid() if _has_solidity_grid else PackedByteArray()
			update_lighting_and_transparency(inline_light, inline_solid, p_pos)
			pending_dungeon_rebuild = false
			pending_secondary_rebuild = true
			secondary_rebuild_countdown = 8
		else:
			pending_dungeon_rebuild = true
	else:
		# Fast-path reactivation: refresh lighting and visible tiles around player
		last_visible_tiles.clear()
		_tile_pass_valid = false
		var inline_light = diablo_bridge.get_dungeon_light_grid() if _has_light_grid else PackedByteArray()
		var inline_solid = diablo_bridge.get_dungeon_solidity_grid() if _has_solidity_grid else PackedByteArray()
		update_lighting_and_transparency(inline_light, inline_solid, p_pos)

	visible = true
	set_process(true)
	if camera and camera.is_inside_tree():
		camera.enabled = true
		camera.make_current()
	_update_fog()
	print("[Native 2.5D View] Activated (144Hz Smooth Camera, Y-Sorted Sprites, PointLight2D)")

func deactivate():
	is_active = false
	if names_on != null:
		names_on.visible = false
	_dispose_remake_layer()
	_dispose_remake_dungeon_layer()
	_remake_dungeon_failed_level = -1
	_dispose_remake_atlas()
	visible = false
	set_process(false)
	if camera:
		camera.enabled = false
	if fog_layer:
		fog_layer.visible = false
	print("[Native 2.5D View] Deactivated")

func _process(delta: float):
	if _perf_log and is_active:
		_perf_report(delta)   # before the reset below: it records the previous frame's numbers
	perf_process_usec = 0
	perf_entities_usec = 0
	if not is_active or diablo_bridge == null:
		return
	var perf_t0 := Time.get_ticks_usec()

	# Check level change
	if _has_current_level:
		var cur_lvl = diablo_bridge.get_current_level()
		if cur_lvl != last_level_idx:
			last_level_idx = cur_lvl
			pending_dungeon_rebuild = true
			level_stabilize_frames = 6
			pending_secondary_rebuild = false
			_update_fog()

	# Gamma changed (options slider) -> palette-baked textures are stale. Invalidate all of them so the
	# whole scene re-renders with the new palette, matching legacy behaviour where gamma affects the entire
	# image. We poll the gamma VALUE (not the raw palette version), because that counter also ticks every frame
	# for animated lava/glow in cave/crypt levels and would force a full rebuild per frame there.
	if _has_gamma:
		var cur_gamma = diablo_bridge.get_gamma()
		if cur_gamma != last_gamma_value:
			last_gamma_value = cur_gamma
			_apply_palette_gamma(int(cur_gamma))
			pending_dungeon_rebuild = true
			_forget_sprite_pictures()

	if tile_sprites.is_empty():
		pending_dungeon_rebuild = true

	# During level transitions, DevilutionX is tearing down and rebuilding memory.
	# Freeze rendering updates until the new level is 100% ready to eliminate race conditions.
	if not _bridge_read_gate_open():
		return

	if _has_game_running and not diablo_bridge.is_game_running():
		return

	if level_stabilize_frames > 0:
		level_stabilize_frames -= 1
		return

	if pending_dungeon_rebuild:
		var grid = diablo_bridge.get_dungeon_grid() if _has_dungeon_grid else PackedInt32Array()
		if grid.size() >= 112 * 112:
			var can_fetch = false
			for piece_id in grid:
				if piece_id >= 0:
					var test_tex = diablo_bridge.get_dungeon_piece_texture(piece_id)
					if test_tex != null:
						can_fetch = true
						break
			if can_fetch:
				var p_pos = diablo_bridge.get_player_continuous_pos() if _has_player_pos else {}
				var px = float(p_pos.get("pos_x", 0.0))
				var py = float(p_pos.get("pos_y", 0.0))
				if last_level_idx > 0 and (px <= 0.0 or py <= 0.0):
					# Player position not yet initialized in engine, wait another frame
					return

				if _has_clear_cache:
					diablo_bridge.clear_dungeon_piece_cache()
				rebuild_dungeon_tiles()
				var inline_light = diablo_bridge.get_dungeon_light_grid() if _has_light_grid else PackedByteArray()
				var inline_solid = diablo_bridge.get_dungeon_solidity_grid() if _has_solidity_grid else PackedByteArray()
				var inline_pos = diablo_bridge.get_player_continuous_pos() if _has_player_pos else {}
				update_lighting_and_transparency(inline_light, inline_solid, inline_pos)
				pending_dungeon_rebuild = false
				pending_secondary_rebuild = true
				secondary_rebuild_countdown = 8

	if pending_secondary_rebuild:
		if secondary_rebuild_countdown > 0:
			secondary_rebuild_countdown -= 1
		else:
			pending_secondary_rebuild = false
			rebuild_dungeon_tiles()
			var inline_light = diablo_bridge.get_dungeon_light_grid() if _has_light_grid else PackedByteArray()
			var inline_solid = diablo_bridge.get_dungeon_solidity_grid() if _has_solidity_grid else PackedByteArray()
			var inline_pos = diablo_bridge.get_player_continuous_pos() if _has_player_pos else {}
			update_lighting_and_transparency(inline_light, inline_solid, inline_pos)
			print("[Native 2.5D View] Post-load stabilization rebuild completed (100% assets verified)")
	elif has_special_pieces() and _has_special_grid and not pending_dungeon_rebuild:
		if special_sync_countdown > 0:
			special_sync_countdown -= 1
		else:
			special_sync_countdown = 20
			_watch_specials()

	_watch_map(delta)

	time_accum += delta

	if fog_layer and fog_layer.visible and fog_material and camera:
		fog_material.set_shader_parameter("camera_offset", camera.position)

	# --- Per-frame shared data (fetch once, pass everywhere) ---
	var frame_light_grid: PackedByteArray = diablo_bridge.get_dungeon_light_grid() if _has_light_grid else PackedByteArray()
	# Objects, corpses and walls change only when the engine makes a step (20 a second): between two steps the last
	# answer holds (plan item 88: asked every frame they were a third of a frame's script time).
	var stepped := _engine_stepped(delta)
	if stepped:
		_pact_state = diablo_bridge.get_pact_state() if _has_pact_state else {}
	if stepped or _step_solidity_grid.is_empty():
		_step_solidity_grid = diablo_bridge.get_dungeon_solidity_grid() if _has_solidity_grid else PackedByteArray()
	var frame_solidity_grid := _step_solidity_grid
	var frame_player_pos: Dictionary = diablo_bridge.get_player_continuous_pos() if _has_player_pos else {}

	var perf_t_ent := Time.get_ticks_usec()
	var pt := perf_t_ent
	update_player(delta, frame_light_grid, frame_player_pos)
	pt = _perf_section(0, pt)
	_update_remake_layer(delta, frame_player_pos)
	pt = _perf_section(1, pt)
	_update_remake_dungeon_layer(delta, frame_player_pos, frame_light_grid)
	pt = _perf_section(2, pt)
	# Combat mirror drain (P3-2 slice 1): before update_monsters, so the tracked HP it compares
	# against is last frame's pre-hit reading; update_monsters refreshes the track right after.
	_drain_combat_events()
	update_monsters(delta, frame_light_grid)
	pt = _perf_section(3, pt)
	update_torches(frame_light_grid, frame_player_pos)
	pt = _perf_section(4, pt)
	if _due(&"objects"):
		update_objects(frame_light_grid, frame_player_pos)
	pt = _perf_section(5, pt)
	if _due(&"lying"):
		update_corpses(frame_light_grid)
	pt = _perf_section(6, pt)
	update_checkpoint(delta, frame_light_grid)
	if &"lying" in _step_jobs:
		update_ground_items(frame_light_grid)
	_snap_item_labels()
	tell_label_under_mouse()
	pt = _perf_section(7, pt)
	update_missiles(frame_light_grid)
	pt = _perf_section(8, pt)
	update_visual_effects()
	pt = _perf_section(9, pt)
	update_lighting_and_transparency(frame_light_grid, frame_solidity_grid, frame_player_pos)
	pt = _perf_section(10, pt)
	if _remake_depth_cut_live():
		_sprites_shown = needs_depth(_cut_sprites(), _screen_rect())
		remake_dungeon_layer.set_depth_wanted(_sprites_shown)
	perf_entities_usec = pt - perf_t_ent
	perf_process_usec = pt - perf_t0

# The Town sun: one set of values for the tile shader (and, from Task 3, the character materials), so
# a day/night cycle only has to call set_town_sun(). Defaults reproduce the old hardcoded tile values.
const SUN_DIR := Vector3(-0.35, -0.55, 0.75)
const SUN_COLOR := Color(1.10, 1.08, 1.02)
var sun_dir := SUN_DIR
var sun_color := SUN_COLOR
var sun_strength := 1.0

func set_town_sun(dir: Vector3, color: Color, strength: float) -> void:
	sun_dir = dir
	sun_color = color
	sun_strength = strength
	var rgb := Vector3(color.r, color.g, color.b)
	var mats: Array[ShaderMaterial] = _character_materials()
	if dungeon_tile_material:
		mats.append(dungeon_tile_material)
	for m in mats:
		m.set_shader_parameter("sun_dir", dir)
		m.set_shader_parameter("sun_color", rgb)
		m.set_shader_parameter("sun_strength", strength)

# The floor's colour multiplier for an engine light value (0 = brightest .. 15 = dark), for unlit sprites
# (items, corpses, objects). Dungeon: mix(FLOOR_MIN_AMB, FLOOR_LIGHT_TINT, LUT) as d1de_25d_pbr.gdshader;
# Town: the sun (the floor's pow(albedo, 0.95) is left out, under 3% on these sprites).
func floor_light_color(light_val: int, town: bool) -> Color:
	if town:
		return Color(sun_color.r * sun_strength, sun_color.g * sun_strength, sun_color.b * sun_strength)
	var l := float(DUNGEON_LIGHT_LUT[clampi(light_val, 0, DUNGEON_LIGHT_LUT.size() - 1)]) / 255.0
	return Color(FLOOR_MIN_AMB, FLOOR_MIN_AMB, FLOOR_MIN_AMB).lerp(FLOOR_LIGHT_TINT, l)

# One path for the Town flag: the tile shader and the lit character materials must agree.
func _set_town_uniforms(is_town: bool) -> void:
	if dungeon_tile_material:
		dungeon_tile_material.set_shader_parameter("is_town", is_town)
	for m in _character_materials():
		m.set_shader_parameter("is_town", is_town)

# The lit character materials that exist (all once setup_scene_hierarchy() has run).
func _character_materials() -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	if char_lit_material:
		mats.append(char_lit_material)
	if char_lit_remake_material:
		mats.append(char_lit_remake_material)
	return mats

# Definitive's own art gets the engine's palette gamma; the engine's pictures already have it. gamma_pct is the Options
# slider value (DiabloBridge.get_gamma(), 30..100, higher = brighter); the engine stores
# gammaCorrection = 130 - slider and applies pow(c, gammaCorrection / 100) (palette.cpp UpdateGamma /
# ApplyGamma), so slider 100 is pow(c, 0.30) and slider 30 is pow(c, 1.0).
func _apply_palette_gamma(gamma_pct: int) -> void:
	palette_gamma = clampf((130.0 - float(gamma_pct)) / 100.0, 0.3, 1.0)
	if char_lit_remake_material:
		char_lit_remake_material.set_shader_parameter("gamma", CHAR_LIT_GAMMA / palette_gamma)
	if remake_layer != null and is_instance_valid(remake_layer):
		remake_layer.set_palette_gamma(palette_gamma)
	if _remake_dungeon_layer_live():
		remake_dungeon_layer.set_palette_gamma(palette_gamma)

func _use_material(spr: CanvasItem, mat: Material) -> void:
	if spr.material != mat:
		spr.material = mat

func _perf_section(i: int, since: int) -> int:
	var now := Time.get_ticks_usec()
	perf_section_usec[i] = now - since
	return now

# D1DE_PERF=1: one [PERF] line per ~10 s of play. It records the previous frame's numbers, since
# `delta` is the time that frame took.
func _perf_report(delta: float) -> void:
	_perf_frames.add(delta * 1000.0)
	_perf_entities.add(perf_entities_usec / 1000.0)
	if _perf_sections.is_empty():
		for i in PERF_SECTIONS.size():
			_perf_sections.append(FrameStats.new())
	for i in PERF_SECTIONS.size():
		_perf_sections[i].add(perf_section_usec[i] / 1000.0)
		perf_section_usec[i] = 0   # a frame that returns early records 0, not the last pass's numbers
	_perf_elapsed += delta
	if _perf_elapsed < 10.0:
		return
	print("[PERF] frames=%d frame_ms %s >16.7ms=%d >33ms=%d | entities_ms %s" % [
		_perf_frames.count(), _perf_frames.summary(), _perf_frames.over(16.7), _perf_frames.over(33.3),
		_perf_entities.summary()])
	var parts := PackedStringArray()
	for i in PERF_SECTIONS.size():
		parts.append("%s %.2f/%.2f" % [PERF_SECTIONS[i], _perf_sections[i].percentile(50.0), _perf_sections[i].percentile(95.0)])
		_perf_sections[i].clear()
	print("[PERF] sections_ms p50/p95: %s" % ", ".join(parts))
	_perf_frames.clear()
	_perf_entities.clear()
	_perf_elapsed = 0.0

# --- Level pictures ---

func is_cathedral_level() -> bool:
	return last_level_idx >= 1 and last_level_idx <= 4

# The levels whose special pieces are archways, open doors and column tops (Rule #2): Cathedral, Catacombs and Crypt. The kind of the
# level decides, as it does in the core (LoadLvlGFX()): a quest level keeps the number of the level it was entered from.
func has_special_pieces() -> bool:
	if last_level_idx <= 0:
		return false
	var kind: int = diablo_bridge.get_dungeon_type() if diablo_bridge and _has_dungeon_type else -1
	if kind < 0:
		return last_level_idx <= 8 or last_level_idx >= 21
	return kind in [1, 2, 6]

func is_town_level() -> bool:
	return last_level_idx == 0

func is_dungeon_level() -> bool:
	return last_level_idx > 0

# Filter for a tile sprite: the shader's sharp bilinear (pixel_art_aa) needs plain LINEAR.
func _tile_filter() -> int:
	return CanvasItem.TEXTURE_FILTER_LINEAR

# A dungeon or Town piece: always the engine's own picture of the level shown (Rule #1), with the light maps the core
# works out from its pixels. The tile shader scales it with "sharp bilinear" (pixel_art_aa).
func get_piece_texture(piece_id: int) -> Texture2D:
	if pbr_texture_cache.has(piece_id):
		return pbr_texture_cache[piece_id]
	var tex: Texture2D = diablo_bridge.get_dungeon_piece_lit_texture(piece_id) if diablo_bridge and _has_piece_texture else null
	if tex:
		pbr_texture_cache[piece_id] = tex
	return tex

# An archway or column top, the same way, on the levels that have them (null elsewhere): Town's dSpecial values are
# tree leaves (Rules #1 and #2).
func get_special_texture(special_id: int) -> Texture2D:
	if not has_special_pieces():
		return null
	if pbr_special_cache.has(special_id):
		return pbr_special_cache[special_id]
	var tex: Texture2D = diablo_bridge.get_special_cel_lit_texture(special_id) if diablo_bridge and _has_special_cel else null
	if tex:
		pbr_special_cache[special_id] = tex
	return tex

func rebuild_dungeon_tiles():
	if not diablo_bridge or not _has_dungeon_grid:
		return

	var grid = diablo_bridge.get_dungeon_grid()
	if grid.size() < 112 * 112:
		return

	# Sync active level index BEFORE loading PBR folders or building Cathedral specials
	if _has_current_level:
		last_level_idx = diablo_bridge.get_current_level()

	# Clear previous tile sprites
	for pos_key in tile_sprites:
		var spr = tile_sprites[pos_key]
		if is_instance_valid(spr):
			spr.queue_free()
	tile_sprites.clear()
	tile_piece_ids.clear()
	tile_special_ids.clear()

	# Clear previous upper wall and scenery sprites
	for pos_key in wall_sprites:
		var spr = wall_sprites[pos_key]
		if is_instance_valid(spr):
			spr.queue_free()
	wall_sprites.clear()
	last_visible_tiles.clear()
	_tile_pass_valid = false
	pbr_texture_cache.clear()
	pbr_special_cache.clear()

	# Clear previous special cel sprites (arches / column tops)
	for pos_key in special_sprites:
		var spr = special_sprites[pos_key]
		if is_instance_valid(spr):
			spr.queue_free()
	special_sprites.clear()

	# Clear previous objects
	for o_id in object_sprites:
		var spr = object_sprites[o_id]
		if is_instance_valid(spr):
			spr.queue_free()
	object_sprites.clear()

	# Clear previous ground items
	for i_id in item_nodes:
		var node = item_nodes[i_id]
		if is_instance_valid(node):
			if node.has_meta(&"label"):
				node.get_meta(&"label").queue_free()
			node.queue_free()
	item_nodes.clear()

	# Clear previous corpses
	for pos_key in corpse_sprites:
		var spr = corpse_sprites[pos_key]
		if is_instance_valid(spr):
			spr.queue_free()
	corpse_sprites.clear()

	# Clear previous missiles
	for m_id in missile_nodes:
		var node = missile_nodes[m_id]
		if is_instance_valid(node):
			node.queue_free()
	missile_nodes.clear()

	# Clear previous monsters / NPCs
	for m_id in monster_nodes:
		var node = monster_nodes[m_id]
		if is_instance_valid(node):
			node.queue_free()
	monster_nodes.clear()
	_forget_sprite_pictures()

	var special_grid = PackedInt32Array()
	if _has_special_grid:
		special_grid = diablo_bridge.get_dungeon_special_grid()

	var solidity_grid = PackedByteArray()
	if _has_solidity_grid:
		solidity_grid = diablo_bridge.get_dungeon_solidity_grid()

	_set_town_uniforms(last_level_idx == 0)
	if dungeon_tile_material:
		dungeon_tile_material.set_shader_parameter("is_lava_level", last_level_idx >= 9)

	var count = 0
	var special_count = 0
	for y in range(112):
		for x in range(112):
			var idx = y * 112 + x
			var piece_id = grid[idx]
			var special_id = special_grid[idx] if idx < special_grid.size() else 0
			# Y-sort depth key = bottom vertex of the tile diamond (position.y), matching vanilla D1's
			# depth ordering: sprites are sorted by their feet position, tiles by their south point.
			var tile_pos = Vector2(float(x - y) * 32.0, float(x + y) * 16.0 + 16.0)

			# 1. Base Dungeon Piece (Floor & Walls) - PBR Normal Mapped & Delighted
			var is_valid_piece = (piece_id >= 0)

			if is_valid_piece:
				var tex: Texture2D = get_piece_texture(piece_id)
				if tex != null:
					var tw = tex.get_width()
					var th = tex.get_height()
					var scale_factor = 64.0 / float(tw)
					var floor_h = int(round(float(tw) * 0.5)) # 32 for 64w, 128 for 256w
					var is_wall = (th > floor_h)

					var spr = Sprite2D.new()
					spr.texture = tex
					spr.material = dungeon_tile_material
					spr.texture_filter = _tile_filter()
					spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
					spr.centered = false
					spr.scale = Vector2(scale_factor, scale_factor)
					spr.position = tile_pos
					spr.offset = Vector2(-float(tw) * 0.5, -float(th))
					spr.self_modulate = Color(1.0, 1.0, 1.0)
					spr.visible = false
					spr.z_index = 0 if is_wall else -2
					if is_wall:
						world_root.add_child(spr)
					else:
						floor_root.add_child(spr)
					if is_wall:
						wall_sprites[Vector2i(x, y)] = spr
					else:
						tile_sprites[Vector2i(x, y)] = spr
					tile_piece_ids[Vector2i(x, y)] = piece_id
					count += 1

			# 2. Milestone 1: Special CELs (Archways, Column Tops, Doorways) of Cathedral, Catacombs and Crypt
			if special_id > 0 and has_special_pieces() and (solidity_grid.size() < 112 * 112 or solidity_grid[idx] != 0):
				tile_special_ids[Vector2i(x, y)] = special_id
				var arch_tex: Texture2D = get_special_texture(special_id)
				if arch_tex != null:
					var arch_spr = Sprite2D.new()
					arch_spr.texture = arch_tex
					arch_spr.material = dungeon_tile_material
					arch_spr.texture_filter = _tile_filter()
					arch_spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
					arch_spr.centered = false
					var atw = arch_tex.get_width()
					var ath = arch_tex.get_height()
					var a_scale = 64.0 / float(atw)
					arch_spr.scale = Vector2(a_scale, a_scale)
					arch_spr.position = tile_pos
					arch_spr.offset = Vector2(-float(atw) * 0.5, -float(ath))
					# Initialize hidden in deep gothic darkness / fog of war
					arch_spr.self_modulate = Color(1.0, 1.0, 1.0)
					arch_spr.visible = false
					arch_spr.z_index = 0 # Y-sorted with walls!
					world_root.add_child(arch_spr)
					special_sprites[Vector2i(x, y)] = arch_spr
					special_count += 1

	_sync_remake_layer(grid, solidity_grid)
	_sync_remake_dungeon_layer(grid, solidity_grid)

	last_dungeon_hash = hash(grid)
	last_special_hash = hash(special_grid) if special_grid.size() >= 112 * 112 else 0
	_special_seen = special_grid
	_map_seen = grid
	_cover_map = PackedByteArray()
	if _has_current_level and diablo_bridge:
		last_level_idx = diablo_bridge.get_current_level()
	print("[Native 2.5D View] Rebuilt %d dungeon tiles and %d special archways/column tops" % [count, special_count])

# Any zoom between the wheel's steps (the touch HUD's two fingers).
func set_zoom(z: float) -> void:
	for i in zoom_levels.size():
		if absf(zoom_levels[i] - z) < absf(zoom_levels[current_zoom_idx] - z):
			current_zoom_idx = i
	camera.zoom = Vector2(z, z)
	_apply_zoom_vision(z)

func camera_zoom() -> float:
	return camera.zoom.x

func _apply_zoom_vision(z: float) -> void:
	var zoom_boost = clampf(1.5 / z, 1.0, 2.2)
	var d1_rad = int(clampf(10.0 * zoom_boost, 10.0, 15.0))
	if diablo_bridge and _has_zoom_vision:
		diablo_bridge.set_zoom_vision_radius(d1_rad)
	if player_light:
		player_light.texture_scale = 2.4 * zoom_boost
		player_light.energy = 1.05 * clampf(zoom_boost, 1.0, 1.35)

# --- Remake Town layer (scripts/remake/town/remake_town_layer.gd) ---

# Build (or keep) the 3D Town when Remake is on in Town; drop it anywhere else. The layout comes from the
# engine's own piece images and solidity grid at runtime (Rule #12: nothing from the MPQ is stored).
func _sync_remake_layer(grid: PackedInt32Array, solidity: PackedByteArray) -> void:
	if not _remake_town_active() or grid.size() < 112 * 112 or solidity.size() < 112 * 112:
		_dispose_remake_layer()
		return
	var h := hash(grid) ^ hash(solidity)
	if remake_layer != null and is_instance_valid(remake_layer) and h == remake_layer_grid_hash:
		return
	_dispose_remake_layer()
	for piece_id in grid:
		if piece_id < 0 or remake_piece_stats.has(piece_id):
			continue
		var tex: Texture2D = diablo_bridge.get_dungeon_piece_texture(piece_id) if _has_piece_texture else null
		var img: Image = tex.get_image() if tex != null else null
		if img != null and not img.is_empty():
			remake_piece_stats[piece_id] = RemakeTownLayout.piece_stats(img, palette_gamma)   # gamma undone: cache valid at any slider
	var layout: Dictionary = RemakeTownLayout.classify(grid, solidity, remake_piece_stats)
	layout = RemakeTownLayout.place_town_pieces(layout, grid, solidity)   # the church, churchyard and entrances (R-10, R-7)
	var towners := _remake_towners()
	layout = RemakeTownLayout.place_landmarks(layout, solidity, towners)   # doors face their NPC, the well by Cain
	_remake_built_with_towners = not towners.is_empty()
	remake_layer = RemakeTownLayer.new()
	remake_layer.external_hero = true   # _update_remake_layer hands it the save's class: no throwaway Warrior
	if remake_loading_hold:
		remake_layer.budget_us = REMAKE_HOLD_BUDGET_US   # plan item 60: the Loading screen covers the build
	# Plan item 2: the build is sliced across frames, so the counts line (what the captures and the logs
	# read) goes out when the last generator call lands, not when the build starts.
	remake_layer.build_finished.connect(_on_remake_town_layer_built.bind({
		"houses": layout.get("houses", []).size(), "fences": layout.get("fences", []).size(),
		"trees": layout.get("trees", []).size(), "rocks": layout.get("rocks", []).size(),
		"boulders": layout.get("boulders", []).size(), "stone_walls": layout.get("stone_walls", []).size(),
		"props": layout.get("props", []).size()}))
	add_child(remake_layer)
	remake_layer.build(layout, Vector2i(get_viewport().get_visible_rect().size))
	remake_layer.set_palette_gamma(palette_gamma)
	remake_layer_grid_hash = h

func _on_remake_town_layer_built(counts: Dictionary) -> void:
	if remake_layer == null or not is_instance_valid(remake_layer):
		return
	print("[Remake] Town layer built in %d ms: %d houses, %d fences, %d trees, %d rocks, %d boulders, %d stone walls, %d props" % [
		int(remake_layer.build_ms), counts.get("houses", 0), counts.get("fences", 0), counts.get("trees", 0),
		counts.get("rocks", 0), counts.get("boulders", 0), counts.get("stone_walls", 0), counts.get("props", 0)])

func _dispose_remake_layer() -> void:
	if remake_layer != null and is_instance_valid(remake_layer):
		remake_layer.dispose()
	remake_layer = null
	remake_layer_grid_hash = 0

# Per frame: the layer follows the 2D camera, and the Warrior follows the 2D view's (smoothed) hero.
func _remake_layer_live() -> bool:
	return remake_layer != null and is_instance_valid(remake_layer)

## The 3D picture on the screen, null in Legacy and while a level is built.
func definitive_layer() -> Node:
	for l in [remake_layer, remake_dungeon_layer]:
		if l != null and is_instance_valid(l) and not l.building:
			return l
	return null

# The bridge exports Towners through the monster list with type = 1000 + _talker_id
# (render_bridge.cpp GetActiveMonstersData); the _talker_id is the language-proof identity
# (R-6, plan item 5). Monsters carry small type ids; anything below 1000 is not a towner.
func _towner_ttype(m: Dictionary) -> int:
	var t := int(m.get("type", 0))
	return t - 1000 if t >= 1000 else -1

# The Town NPC key ("griswold", "cain", "cow"...) when that NPC is drawn by the live Remake layer, else "".
func _remake_npc_key(m_name: String, m_ttype: int = -1) -> String:
	if not (_remake_layer_live() and is_town_level()):
		return ""
	var key := RemakeTownLayout.npc_key(m_name, m_ttype)
	return RemakeTownLayout.quest_key(key, _finished_quests()) if RemakeTownLayout.QUEST_KEYS.has(key) else key

# The engine's finished quests (their Q_* numbers), read once a second while somebody they change is about.
var _quests_done: Array = []
var _quests_read_ms := -100000
func _finished_quests() -> Array:
	var now := Time.get_ticks_msec()
	if now - _quests_read_ms > 1000 and diablo_bridge != null and diablo_bridge.has_method("get_quests_info"):
		_quests_read_ms = now
		_quests_done = []
		for q: Dictionary in diablo_bridge.get_quests_info():
			if q.get("is_finished", false):
				_quests_done.append(int(q.get("idx", -1)))
	return _quests_done

# Town NPCs as the landmark step wants them: keyed names, their cells and their _talker_id.
func _remake_towners() -> Array:
	var out: Array = []
	if not _has_monster_data:
		return out
	for m in diablo_bridge.get_active_monsters_data():
		var nm := str(m.get("name", ""))
		var tt := _towner_ttype(m)
		if RemakeTownLayout.npc_key(nm, tt) != "":
			out.append({"name": nm, "cell": Vector2i(int(round(float(m.get("pos_x", 0.0)))), int(round(float(m.get("pos_y", 0.0))))), "ttype": tt})
	return out

# The one place that decides who draws the Remake hero: a live Remake 3D world (today the Town layer; the
# Cathedral's RemakeDungeonLayer joins here) takes the hero as a node through set_hero_node(); with none, the
# character atlas draws it (_update_remake_atlas_hero). Returns that host, or null.
func _remake_hero_host() -> Node:
	if _remake_layer_live() and _remake_town_active() and remake_layer.has_method("set_hero_node"):
		return remake_layer
	if _remake_dungeon_layer_live() and _remake_dungeon_active():
		return remake_dungeon_layer
	return null

# The 3D hero replaces the 2D hero node only while a Remake 3D host actually draws it.
func _hero_in_layer(_player_pos: Dictionary) -> bool:
	return _remake_hero_host() != null

func _update_remake_layer(delta: float, player_pos: Dictionary) -> void:
	if not _remake_layer_live():
		# deactivate() frees the layer, and activate() skips the tile rebuild when the grid did not change
		# (menu round trip, Legacy/Definitive switch): ask for a rebuild, at most once a second.
		_remake_retry_cooldown = maxf(_remake_retry_cooldown - delta, 0.0)
		if _remake_town_active() and not pending_dungeon_rebuild and _remake_retry_cooldown <= 0.0:
			pending_dungeon_rebuild = true
			_remake_retry_cooldown = 1.0
		return
	if not _remake_town_active():
		_dispose_remake_layer()
		return
	_remake_set_host_hero(remake_layer, maxi(_remake_hero_class(player_pos), 0))
	_remake_light_sync.update(delta, _remake_host_hero)   # a dungeon world's light map, every 0.5 s
	var hero: Dictionary = player_pos.duplicate()
	_add_worn_items(delta, hero)
	hero["visible"] = true
	hero["world"] = RemakeProjection.view2d_to_ground(player_node.position - Vector2(0.0, 16.0)) if player_node else Vector3.ZERO
	var z: float = camera.zoom.x if camera else 1.0
	var cam_pos: Vector2 = camera.position if camera else Vector2.ZERO
	remake_layer.names_on = names_on
	remake_layer.name_px = phone_name_px()   # as _style_item_label(); 0 on a PC: the Town layer sizes them from the screen height
	remake_layer.update(delta, cam_pos, z, Vector2i(get_viewport().get_visible_rect().size), hero)
	_remake_trace(_remake_host_hero, hero)

# The graphics (_iCurs) of what the hero wears on the head and in the hands, for RemakeCharacter's item models. Read when the
# engine's inventory changed, and once a second in case a change came without a new version (another save loaded).
const WORN_SLOTS := {0: "head_curs", 4: "hand_l_curs", 5: "hand_r_curs"}   # the engine's INVLOC_* -> state key
var _worn := {}
var _worn_version := -1
var _worn_age := 0.0
func _add_worn_items(delta: float, state: Dictionary) -> void:
	if diablo_bridge == null or not diablo_bridge.has_method("get_player_equipment") or not diablo_bridge.has_method("get_inventory_version"):
		return
	_worn_age += delta
	var version: int = diablo_bridge.get_inventory_version()
	if version != _worn_version or _worn_age > 1.0 or _worn.is_empty():
		_worn_version = version
		_worn_age = 0.0
		_worn = {"head_curs": -1, "hand_l_curs": -1, "hand_r_curs": -1}
		for it: Dictionary in diablo_bridge.get_player_equipment():
			var slot := int(it.get("slot_id", -1))
			if WORN_SLOTS.has(slot):
				_worn[WORN_SLOTS[slot]] = int(it.get("curs", -1))
	state.merge(_worn, true)

# Dev-only REMAKE_HERO_TRACE=1 (an environment variable, never a key: Rule #7): logs the frame at which the
# animator passes the action key (capture_remake_heroes.gd). No behaviour change.
var _remake_trace_on: bool = OS.get_environment("REMAKE_HERO_TRACE") == "1"
func _remake_trace(ch: RemakeCharacter, state: Dictionary) -> void:
	if not _remake_trace_on or ch == null or not is_instance_valid(ch):
		return
	if bool(ch.last_out.get("action_key_passed", false)):
		print("[TRACE] action=%s anim_frame=%d action_frame=%d num_frames=%d" % [str(state.get("action", "")), int(state.get("anim_frame", -1)), int(state.get("action_frame", 0)), int(state.get("num_frames", 0))])

# Gives a 3D host a RemakeCharacter of class `cls` (set_hero_node frees the one it had). Keeps its own node, so
# a host that does not expose its hero is not handed a new character every frame.
func _remake_set_host_hero(host: Node, cls: int) -> void:
	if is_instance_valid(_remake_host_hero) and _remake_host_hero_host == host and _remake_host_hero.hero_class == cls:
		return
	var old := _remake_host_hero
	_remake_host_hero = RemakeCharacter.new(cls)
	_remake_host_hero_host = host
	host.call("set_hero_node", _remake_host_hero)
	# The hero is this view's node: RemakeDungeonLayer's set_hero_node()/dispose() only detach a caller's hero, so
	# the one replaced here is freed here (plan item 15: one orphaned RemakeCharacter per level or class change).
	_free_detached_host_hero(old)
	_remake_light_sync.reset()
	_remake_light_sync.update(0.0, _remake_host_hero, true)   # a new hero or host: look at once

# Frees a host hero this view no longer uses (or still holds when it goes away). One still inside a live host is
# freed with the node (a host that frees it itself, like RemakeTownLayer, leaves it invalid here; a parameter typed
# Node would refuse such an object, so `h` has no type).
func _free_detached_host_hero(h) -> void:
	if not is_instance_valid(h) or h == _remake_host_hero:
		return
	if h.get_parent() != null:
		h.get_parent().remove_child(h)
	h.queue_free()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# a hero detached by a disposed layer is in no tree, so freeing the scene would not reach it
		var h := _remake_host_hero
		_remake_host_hero = null
		if h != null and is_instance_valid(h) and not h.is_inside_tree():
			h.free()

# The hero's class (0 Warrior .. 5 Barbarian); every class has a Remake body.
# Dev-only env, read once: REMAKE_HERO_CLASS 0..5 forces that class (Warrior..Barbarian).
var _remake_forced_class: int = _read_forced_class()
var _remake_any_class: bool = OS.get_environment("REMAKE_HERO_ANY_CLASS") == "1"
static func _read_forced_class() -> int:
	var f := OS.get_environment("REMAKE_HERO_CLASS")
	return int(f) if f.is_valid_int() and int(f) >= 0 and int(f) <= 5 else -1

# --- Remake Cathedral layer (scripts/remake/dungeon/remake_dungeon_layer.gd) ---

static var _no_cover := RemakeSilhouette.cover_of(PackedByteArray(), {})
var _cover_map := PackedByteArray()          # the cells where a wall stands (silhouette.gd); empty: to be asked again
func _cover() -> PackedByteArray:
	if _cover_map.is_empty() and _step_solidity_grid.size() >= 112 * 112:
		_cover_map = RemakeSilhouette.cover_of(_step_solidity_grid, remake_dungeon_layer.walls, remake_dungeon_layer.see_through())
		RemakeSilhouette.walls_are(_cover_map)
	return _cover_map if not _cover_map.is_empty() else _no_cover

func _remake_dungeon_layer_live() -> bool:
	return remake_dungeon_layer != null and is_instance_valid(remake_dungeon_layer)

# How far this level's palette is from the one its theme was painted after (level_palette.gd): the engine's own pieces
# are measured, so Hive 2 is brown and Hive 3 olive as in the original.
func _remake_level_look(theme: StringName, cells: Array, grid: PackedInt32Array) -> Dictionary:
	if diablo_bridge == null or not diablo_bridge.has_method("get_dungeon_piece_data"):
		return {}
	var seen := RemakeLevelPalette.measure(cells, grid, diablo_bridge.get_dungeon_piece_data, palette_gamma, theme == RemakeCathedralKit.THEME_HELL)
	var look := RemakeLevelPalette.look(theme, seen)
	print("[Remake] %s level %d colours %s -> %s" % [theme, last_level_idx, str(seen), str(RemakeLevelPalette.factors(theme, seen))])
	return look

# Build (or keep) the 3D Cathedral while Remake is on in levels 1-4; drop it anywhere else. The structure comes
# from the engine's own piece grid and l1.til at runtime (Rule #12: nothing from the MPQ is stored). A grid
# change on the same level (a door opened) re-decodes with the previous megatiles instead of rebuilding.
func _sync_remake_dungeon_layer(grid: PackedInt32Array, solidity: PackedByteArray) -> void:
	if not _remake_dungeon_active() or grid.size() < 112 * 112 or solidity.size() < 112 * 112:
		_dispose_remake_dungeon_layer()
		return
	if not remake_solidity_ready(solidity):
		return   # plan item 53: not readable yet (a game loaded into a dungeon); the per-frame retry builds it
	var piece_theme := _remake_dungeon_theme()
	if REMAKE_PIECE_DATA.has(piece_theme):
		_sync_remake_piece_layer(grid, solidity, piece_theme)
		return
	var level := _remake_level_key()
	if level != _remake_dungeon_failed_level:
		_remake_dungeon_failed_level = -1
	else:
		return   # this level already failed: Legacy tiles until the level changes
	var h := hash(grid)
	# The bridge grid is 0 void (outside the generated 80x80 block or an empty piece), 1 floor, 2 solid,
	# 3 doorway/archway; the builder wants solid / not solid, and void is solid (nothing to walk on).
	var blocked := PackedByteArray()
	blocked.resize(solidity.size())
	var walkable := 0
	for k in solidity.size():
		if solidity[k] == 2 or solidity[k] == 0:
			blocked[k] = 1
		else:
			walkable += 1
	var again := _remake_dungeon_layer_live() and level == _remake_dungeon_level and remake_same_dungeon(_remake_built_grid, grid)
	if again:
		if h == _remake_dungeon_grid_hash:
			return
		var decoded := RemakeCathedralReader.decode_megatiles(grid, remake_til, remake_megatiles)
		var doors := remake_door_cells(diablo_bridge.get_active_objects() if diablo_bridge.has_method("get_active_objects") else [])
		if not remake_map_changed(_remake_built_grid, grid, doors):
			var fresh_cells := RemakeCathedralReader.cell_structure(decoded)
			var new_mismatches := RemakeCathedralLevelBuilder.verify_walkability(fresh_cells, blocked).size()
			# Plan item 47: a door opening keeps its door edge (the opened rows are doors too), so a door edge the
			# layer lacks means it was built from a grid read before the level was final: rebuild, as G does.
			var added := remake_added_door_edges(remake_dungeon_layer.built_cells(), fresh_cells)
			if not added.is_empty():
				print("[Remake] Cathedral layer was built without %d door(s) now in the grid (first %s): rebuilding" % [added.size(), str(added[0])])
			elif float(new_mismatches) <= REMAKE_DUNGEON_MAX_MISMATCH * float(walkable):
				remake_megatiles = decoded
				_remake_dungeon_grid_hash = h
				return
			again = false
	if not again:
		_dispose_remake_dungeon_layer()
	if remake_til.is_empty() and diablo_bridge != null and diablo_bridge.has_method("get_asset_bytes"):
		remake_til = RemakeCathedralReader.parse_til(diablo_bridge.get_asset_bytes("levels\\l1data\\l1.til"))
	if remake_til.is_empty():
		_remake_dungeon_failed_level = level
		print("[Remake] Cathedral layer failed: l1.til is not readable")
		return
	remake_megatiles = RemakeCathedralReader.decode_megatiles(grid, remake_til)
	var used := 0
	var decoded_blocks := 0
	for j in 40:
		for i in 40:
			var base := (16 + 2 * j) * 112 + 16 + 2 * i
			if grid[base] != 0 or grid[base + 1] != 0 or grid[base + 112] != 0 or grid[base + 113] != 0:
				used += 1
				if remake_megatiles[j * 40 + i] != 0:
					decoded_blocks += 1
	if used == 0 or float(decoded_blocks) < REMAKE_DUNGEON_MIN_DECODED * float(used):
		_dispose_remake_dungeon_layer()
		_remake_dungeon_failed_level = level
		remake_megatiles = PackedInt32Array()
		print("[Remake] Cathedral layer failed: only %d of %d blocks decode to a megatile" % [decoded_blocks, used])
		return
	var missing := {}
	for id in remake_megatiles:
		if id != 0 and not RemakeCathedralTiles.has_row(id):
			missing[id] = true
	if not missing.is_empty() and _remake_dungeon_missing_logged != level:
		var ids: Array = missing.keys()
		ids.sort()
		print("[Remake] Cathedral megatiles without a table row: %s" % str(ids))
	_remake_dungeon_missing_logged = level
	var rng_seed := int(diablo_bridge.get_rng_seed()) if diablo_bridge != null and diablo_bridge.has_method("get_rng_seed") else 0
	var lights: Array = diablo_bridge.get_active_lights() if _has_active_lights else []
	# Plan item 2: the gate runs before the (sliced) build — verify_walkability is a pure pass over the
	# decoded cells, so a level that fails it never spends a build, and the failure line keeps its shape.
	var cells := RemakeCathedralReader.cell_structure(remake_megatiles)
	RemakePieceDressing.dress(cells, grid, RemakeCathedralKit.THEME_CATHEDRAL)
	# plan item 83: the stairs as one set piece over the engine's footprint
	RemakeStairsKit.mark(cells, RemakeStairsKit.find_sets(remake_megatiles, diablo_bridge.get_level_triggers() if diablo_bridge.has_method("get_level_triggers") else [],
		RemakeCathedralKit.THEME_CATHEDRAL, last_level_idx))
	var pre_mismatches := RemakeCathedralLevelBuilder.verify_walkability(cells, blocked).size()
	if float(pre_mismatches) > REMAKE_DUNGEON_MAX_MISMATCH * float(walkable):
		print("[Remake] Cathedral layer failed: %d walkability mismatches over %d walkable cells" % [pre_mismatches, walkable])
		_dispose_remake_dungeon_layer()
		_remake_dungeon_failed_level = level
		remake_megatiles = PackedInt32Array()
		return
	_show_remake_level(again, level, grid, {
		"look": _remake_built_look if again else _remake_level_look(RemakeCathedralKit.THEME_CATHEDRAL, cells, grid),
		"cells": cells,
		"solidity": blocked,
		"seed": _remake_built_seed if again else level * 7919 + rng_seed,
		"objects": [],
		"lights": lights,
		# match_all (plan item 44): the quest list omits quests the player has not met yet, so the tile match decides
		"set_pieces": _remake_locate_set_pieces(level, null, PackedInt32Array(), true),
		"blocked": blocked,
		"tall_cells": RemakeCathedralSetPieces.tall_cells(grid),
		"pieces": grid,
	})

# --- Remake bands built from the player's own piece data (spec 2026-12-13-remake-catacombs-design.md) ---

# theme -> [.min path, .sol path, micro-tiles per piece]
const REMAKE_PIECE_DATA := {
	&"catacombs": ["levels\\l2data\\l2.min", "levels\\l2data\\l2.sol", 10, "levels\\l2data\\l2.til"],
	&"caves": ["levels\\l3data\\l3.min", "levels\\l3data\\l3.sol", 10, "levels\\l3data\\l3.til"],
	&"hell": ["levels\\l4data\\l4.min", "levels\\l4data\\l4.sol", 16, "levels\\l4data\\l4.til"],   # 16 micro-tiles a piece
	&"hive": ["nlevels\\l6data\\l6.min", "nlevels\\l6data\\l6.sol", 10, "nlevels\\l6data\\l6.til"],
	&"crypt": ["nlevels\\l5data\\l5.min", "nlevels\\l5data\\l5.sol", 10, "nlevels\\l5data\\l5.til"],
}
var _remake_piece_til := {}       # theme -> PackedInt32Array (the megatile table, only to find quest rooms)
var _remake_piece_heights := {}   # theme -> PackedByteArray (RemakePieceStructure.parse_min), read once per session
var _remake_piece_sol := {}       # theme -> PackedByteArray

# Door objects whose leaf hangs on the nw (x-min) edge of their cell, so along z; the rest of the door types run along x (ne). The Caves'
# are the other way round than their names say: the left one stands in a fence along x (drlg_l3.cpp AddFenceDoors()).
const REMAKE_NW_DOOR_TYPES := [42, 75, 105]   # OBJ_L2LDOOR, OBJ_L3RDOOR, OBJ_L5LDOOR

# The quest rooms of a piece-data level: decode the grid's megatiles with the theme's .til (read once, never stored)
# and look for the level's set pieces as the Cathedral does.
func _remake_piece_set_pieces(theme: StringName, level: int, grid: PackedInt32Array) -> Array:
	var spec: Array = REMAKE_PIECE_DATA[theme]
	if spec.size() < 4 or diablo_bridge == null or not diablo_bridge.has_method("get_asset_bytes"):
		return []
	if not _remake_piece_til.has(theme):
		_remake_piece_til[theme] = RemakeCathedralReader.parse_til(diablo_bridge.get_asset_bytes(spec[3]))
	var til: PackedInt32Array = _remake_piece_til[theme]
	if til.is_empty():
		return []
	return _remake_locate_set_pieces(level, null, RemakeCathedralReader.decode_megatiles(grid, til), true)

func _sync_remake_piece_layer(grid: PackedInt32Array, solidity: PackedByteArray, theme: StringName) -> void:
	var level := _remake_level_key()
	if level != _remake_dungeon_failed_level:
		_remake_dungeon_failed_level = -1
	else:
		return
	var objects: Array = diablo_bridge.get_active_objects() if diablo_bridge != null and diablo_bridge.has_method("get_active_objects") else []
	var door_cells := remake_door_cells(objects)
	# Same level: the engine objects drive the door leaves, so the layer stays when only a door's pieces changed.
	var again := _remake_dungeon_layer_live() and level == _remake_dungeon_level and remake_same_dungeon(_remake_built_grid, grid)
	if again and not remake_map_changed(_remake_built_grid, grid, door_cells):
		_remake_dungeon_grid_hash = hash(grid)
		return
	if not again:
		_dispose_remake_dungeon_layer()
	if not _remake_piece_heights.has(theme) and diablo_bridge != null and diablo_bridge.has_method("get_asset_bytes"):
		var spec: Array = REMAKE_PIECE_DATA[theme]
		_remake_piece_heights[theme] = RemakePieceStructure.parse_min(diablo_bridge.get_asset_bytes(spec[0]), int(spec[2]))
		_remake_piece_sol[theme] = RemakePieceStructure.engine_sol(theme, diablo_bridge.get_asset_bytes(spec[1]))   # item 82
	var heights: PackedByteArray = _remake_piece_heights.get(theme, PackedByteArray())
	var sol: PackedByteArray = _remake_piece_sol.get(theme, PackedByteArray())
	if heights.is_empty() or sol.is_empty():
		_remake_dungeon_failed_level = level
		print("[Remake] %s layer failed: the level's .min/.sol are not readable" % theme)
		return
	var blocked := PackedByteArray()
	blocked.resize(solidity.size())
	var walkable := 0
	for k in solidity.size():
		if solidity[k] == 2 or solidity[k] == 0:
			blocked[k] = 1
		else:
			walkable += 1
	# stairs from the engine's own triggers: a trigger to a deeper level is a way down, anything else up
	var stairs := {}
	if diablo_bridge.has_method("get_level_triggers"):
		for t: Dictionary in diablo_bridge.get_level_triggers():
			var c := Vector2i(int(t.get("x", -1)), int(t.get("y", -1)))
			# plan item 83: the bridge's target_level is 0 for stairs; the trigger's msg says the direction
			stairs[c] = &"stairs_down" if RemakeStairsKit.trigger_kind(t, last_level_idx) == "down" else &"stairs_up"
	# Catacombs stairs are spirals round a column: the trigger piece (266 up, 270 down, drlg_l2.cpp USTAIRS /
	# DSTAIRS, trigs.cpp InitL2Triggers) sits right below (y + 1) the stairs' column piece (265 / 268). The spiral is
	# built on the column cell, starting on the trigger's side; a trigger without a solid cell above it keeps the
	# straight flight on its own cell.
	# Plan item 83: themes with a stairs design (RemakeStairsKit) get one set piece over the engine's whole stairs
	# footprint; the trigger cells it covers leave the per-cell table.
	var stair_sets: Array = []
	if RemakeStairsKit.has_design(theme):
		var spec83: Array = REMAKE_PIECE_DATA[theme]
		if not _remake_piece_til.has(theme) and spec83.size() >= 4 and diablo_bridge.has_method("get_asset_bytes"):
			_remake_piece_til[theme] = RemakeCathedralReader.parse_til(diablo_bridge.get_asset_bytes(spec83[3]))
		var til83: PackedInt32Array = _remake_piece_til.get(theme, PackedInt32Array())
		if not til83.is_empty():
			stair_sets = RemakeStairsKit.find_sets(RemakeCathedralReader.decode_megatiles(grid, til83),
				diablo_bridge.get_level_triggers() if diablo_bridge.has_method("get_level_triggers") else [], theme, last_level_idx)
		for st83: Dictionary in stair_sets:
			stairs.erase(st83["trigger"])
		if theme == RemakeCathedralKit.THEME_HELL:
			stairs.merge(RemakeStairsKit.floor_kinds(stair_sets), true)
	var spirals := {}
	for c: Vector2i in (stairs.keys() if theme == RemakeCathedralKit.THEME_CATACOMBS else []):
		var col := c + Vector2i(0, -1)
		if col.y >= 0 and grid[col.y * 112 + col.x] >= 0 and RemakePieceStructure.is_solid(sol, grid[col.y * 112 + col.x]):
			spirals[col] = &"up" if stairs[c] == &"stairs_up" else &"down"
			stairs.erase(c)
	var cells := RemakePieceStructure.cell_structure(grid, heights, sol, stairs, true, theme == RemakeCathedralKit.THEME_CATACOMBS,
		(&"water" if theme == RemakeCathedralKit.THEME_CAVES and _remake_set_level() == SL_POISONWATER   # Poisoned Water's pool
			else &"lava" if theme in [RemakeCathedralKit.THEME_CAVES, RemakeCathedralKit.THEME_HELL, RemakeCathedralKit.THEME_CRYPT]
			else &"water" if theme == RemakeCathedralKit.THEME_HIVE else &""),
		theme == RemakeCathedralKit.THEME_HELL, theme == RemakeCathedralKit.THEME_CRYPT, RemakePieceStructure.THINGS.get(theme, {}), door_cells)
	for col: Vector2i in spirals:
		var d: Dictionary = cells[col.y * 112 + col.x]
		d["nw"] = &""
		d["ne"] = &""
		d["column"] = true
		d["cap"] = false
		d["floor"] = &"stone"
		d["spiral"] = spirals[col]
		d["spiral_start"] = PI * 0.5   # the trigger is at +y (world +z) of the column
	RemakePieceDressing.dress(cells, grid, theme)
	RemakeStairsKit.mark(cells, stair_sets)
	# item 92: the solid rock of the Caves and the Hive is one surface, not walls
	if RemakeCavesTerrain.has_terrain(theme):
		RemakeCavesTerrain.mark(cells, blocked, RemakeCathedralReader.decode_megatiles(grid, _remake_piece_til.get(theme, PackedInt32Array())), theme)
	var mism := RemakeCathedralLevelBuilder.verify_walkability(cells, blocked).size()
	if float(mism) > REMAKE_DUNGEON_MAX_MISMATCH * float(walkable):
		print("[Remake] %s layer failed: %d walkability mismatches over %d walkable cells" % [theme, mism, walkable])
		_dispose_remake_dungeon_layer()
		_remake_dungeon_failed_level = level
		return
	var rng_seed := int(diablo_bridge.get_rng_seed()) if diablo_bridge.has_method("get_rng_seed") else 0
	# dev (item 82): D1DE_REMAKE_DUMP_DIR=<dir> saves the builder's input, so tools can rebuild this level headless
	var dump_dir := OS.get_environment("D1DE_REMAKE_DUMP_DIR")
	if dump_dir != "":
		DirAccess.make_dir_recursive_absolute(dump_dir)
		var df := FileAccess.open(dump_dir.path_join("remake_build_%s_%d.var" % [theme, level]), FileAccess.WRITE)
		if df != null:
			df.store_var({"theme": theme, "level": level, "cells": cells, "solidity": blocked, "seed": level * 7919 + rng_seed})
			df.close()
	if not again:
		RemakeCathedralKit.water_clean = -1.0
	_show_remake_level(again, level, grid, {
		"theme": theme,
		"look": _remake_built_look if again else _remake_level_look(theme, cells, grid),
		"cells": cells,
		"solidity": blocked,
		"seed": _remake_built_seed if again else level * 7919 + rng_seed,
		"objects": [],
		"lights": diablo_bridge.get_active_lights() if _has_active_lights else [],
		"set_pieces": _remake_piece_set_pieces(theme, level, grid),
		"blocked": blocked,
		"tall_cells": {},
		"pieces": grid,
	})
	_remake_door_cells = door_cells
	_remake_piece_grid = grid
	_remake_piece_solidity = solidity

# Plan item 118: a level that changes under the hero's feet (`again`) is built once more in the layer that is there, with the colours and the
# seed it had: only what changed looks different.
var _remake_built_grid := PackedInt32Array()
var _remake_built_look := {}
var _remake_built_seed := 0
func _show_remake_level(again: bool, level: int, grid: PackedInt32Array, what: Dictionary) -> void:
	if again:
		print("[Remake] the map of level %d changed: rebuilding" % level)
		remake_dungeon_layer.rebuild(what)
	else:
		var layer := RemakeDungeonLayer.new()
		layer.build_finished.connect(_on_remake_dungeon_layer_built)
		for built: Signal in [layer.build_finished, layer.rebuilt]:
			built.connect(func(): _cover_map = PackedByteArray())        # its walls stand only now
		if remake_loading_hold:
			layer.budget_us = REMAKE_HOLD_BUDGET_US   # plan item 60: the Loading screen covers the build
		add_child(layer)
		layer.build(what, Vector2i(get_viewport().get_visible_rect().size))
		layer.set_palette_gamma(palette_gamma)
		remake_dungeon_layer = layer
		_remake_dungeon_level = level
		_remake_dungeon_lights_clock = 0.0
	_remake_dungeon_grid_hash = hash(grid)
	_remake_built_grid = grid
	_remake_built_look = what["look"]
	_remake_built_seed = what["seed"]

# Whether it is still the dungeon the layer was built from, changed or not: another hero's level of the same number is laid out anew.
const REMAKE_DUNGEON_SAME := 0.7
static func remake_same_dungeon(before: PackedInt32Array, after: PackedInt32Array) -> bool:
	if before.size() != after.size() or before.is_empty():
		return false
	var margin := before[0]            # round the level itself; the same everywhere
	var used := 0
	var same := 0
	for i in after.size():
		if before[i] != after[i]:
			used += 1
		elif after[i] != margin:
			used += 1
			same += 1
	return same >= REMAKE_DUNGEON_SAME * used

# Whether the level's pieces are others than those the layer was built from, away from the doors: a door that opens changes its own cell
# and, in the Cathedral and the Crypt, the one beside it. A lever, a book or a quest changes whole rooms.
static func remake_map_changed(before: PackedInt32Array, after: PackedInt32Array, doors: Dictionary) -> bool:
	if before.size() != after.size() or before == after:
		return false
	for i in after.size():
		if before[i] == after[i]:
			continue
		var c := Vector2i(i % 112, i / 112)
		var by_door := false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				by_door = by_door or doors.has(c + Vector2i(dx, dy))
		if not by_door:
			return true
	return false

# The door edges of the engine's door objects (cell -> &"nw" / &"ne"), as the piece bands build them.
static func remake_door_cells(objects: Array) -> Dictionary:
	var out := {}
	for o: Dictionary in objects:
		var ty := int(o.get("type", -1))
		var kind: StringName = (RemakeCathedralObjects.BY_TYPE.get(ty, {}) as Dictionary).get("kind", &"")
		if kind != &"door":
			continue
		var c := Vector2i(int(o.get("tile_x", -1)), int(o.get("tile_y", -1)))
		if c.x < 0 or c.y < 0 or c.x >= 112 or c.y >= 112:
			continue
		out[c] = &"nw" if REMAKE_NW_DOOR_TYPES.has(ty) else &"ne"
	return out

# Plan item 47 (Cathedral): cells where `fresh` has a door on an edge that `built` (the cells the live layer was built
# from) does not. Opening a door swaps in an opened-door megatile that is still a door edge, so only a grid read
# before the level was final can make this non-empty.
static func remake_added_door_edges(built: Array, fresh: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if fresh.size() < 112 * 112:
		return out
	for k in fresh.size():
		var f: Dictionary = fresh[k]
		for edge in [&"nw", &"ne"]:
			if f.get(edge, &"") == &"door" and (k >= built.size() or (built[k] as Dictionary).get(edge, &"") != &"door"):
				out.append(Vector2i(k % 112, k / 112))
				break
	return out

# Plan item 47 (Cathedral): true when an engine door object stands on a cell the live layer made no leaf for.
static func remake_doors_without_leaf(door_cells: Dictionary, leaves: Dictionary) -> bool:
	for c: Vector2i in door_cells:
		if not leaves.has(c):
			return true
	return false

# Plan item 53: the bridge's solidity grid holds the level once it has a walkable cell (1 floor, 3 doorway). A game
# loaded straight into a dungeon activates the view while the grid is still all 0; building then failed with
# "N mismatches over 0 walkable cells" and marked the level failed, so it never retried until the level changed.
static func remake_solidity_ready(solidity: PackedByteArray) -> bool:
	for v in solidity:
		if v == 1 or v == 3:
			return true
	return false

# Plan item 47: true when the engine now lists a door the live piece layer was built without (once per level).
static func remake_doors_missing(built: Dictionary, now: Dictionary) -> bool:
	for c: Vector2i in now:
		if not built.has(c):
			return true
	return false

# Plan item 2: the depth cut and the counts line go out when the sliced build lands. Until then the
# 2D sprites draw without the crypt's depth cut (as before the layer existed) and the 2D tiles stay
# hidden, so the frame shows the crypt growing in over the frames instead of one long hitch.
func _on_remake_dungeon_layer_built() -> void:
	if remake_dungeon_layer == null or not is_instance_valid(remake_dungeon_layer):
		return
	_set_remake_depth_cut(remake_dungeon_layer)
	print("[Remake] %s layer built in %.2f s (%d walls, %d mismatches)" % [str(RemakeCathedralKit.theme).capitalize(),
		float(remake_dungeon_layer.build_ms) / 1000.0, remake_dungeon_layer.walls.size(), remake_dungeon_layer.mismatches])

# The quest set pieces of this level (Butcher's room on 2, Skeleton King's tomb on 3), found once per level build, and only
# when their quest is generated in this game: [{"kind", "origin" (megatile), "size" (megatiles)}]. The .dun is read
# through the bridge, never stored (Rule #12). An exact match is wanted; when the engine has rewritten a few tiles, one of
# REMAKE_SET_PIECE_FUZZY or better with no close runner-up is used and logged. `quests` is get_quests_info() (null: ask the
# bridge; no list at all: the level's pieces are looked for).
const REMAKE_SET_PIECE_FUZZY := 0.9
# match_all: look for every set piece of the level whatever the quest list says. get_quests_info lists only quests in the
# log (active) or finished, so a quest the player has not met yet (QUEST_INIT) is missing from it although its room
# is generated; the tile match decides instead (2026-12-13, Catacombs quest rooms).
func _remake_locate_set_pieces(level: int, quests: Variant = null, megatiles: PackedInt32Array = PackedInt32Array(), match_all: bool = false) -> Array:
	if megatiles.is_empty():
		megatiles = remake_megatiles
	var out: Array = []
	if diablo_bridge == null or not diablo_bridge.has_method("get_asset_bytes"):
		return out
	if quests == null and not match_all and diablo_bridge.has_method("get_quests_info"):
		quests = diablo_bridge.get_quests_info()
	for sp: Dictionary in RemakeCathedralSetPieces.pieces_for(level, quests):
		var dun := RemakeCathedralReader.parse_dun(diablo_bridge.get_asset_bytes(sp["path"]))
		if sp.has("shut"):
			dun = RemakeCathedralSetPieces.two_states(dun, RemakeCathedralReader.parse_dun(diablo_bridge.get_asset_bytes(sp["shut"])))
		var best := RemakeCathedralSetPieces.best_match(megatiles, dun)
		var at := RemakeCathedralSetPieces.resolve(best, REMAKE_SET_PIECE_FUZZY)
		print("[Remake] set piece %s on level %d: %s (best match %.2f at %s, runner-up %.2f)" % [sp["kind"], level, "found at megatile %s" % str(at) if at.x >= 0 else "not found", float(best["share"]), str(best["origin"]), float(best["second"])])
		if at.x >= 0:
			var part: Rect2i = dun.get("part", Rect2i(Vector2i.ZERO, dun["size"]))
			out.append({"kind": sp["kind"], "origin": at + part.position, "size": part.size})
	return out

func _dispose_remake_dungeon_layer() -> void:
	_last_game_tick = -1
	_all_monsters_clock = ALL_MONSTERS_S
	if _remake_dungeon_layer_live():
		remake_dungeon_layer.dispose()
	remake_dungeon_layer = null
	_set_remake_depth_cut(null)
	_remake_dungeon_level = -1
	_remake_dungeon_grid_hash = 0
	_remake_door_cells = {}
	_remake_door_rebuilt_level = -1   # any other teardown (level change, G, re-entry): late doors may rebuild once again
	_remake_piece_grid = PackedInt32Array()
	_remake_piece_solidity = PackedByteArray()
	_remake_built_grid = PackedInt32Array()

func _update_remake_dungeon_layer(delta: float, player_pos: Dictionary, light_grid: PackedByteArray = PackedByteArray()) -> void:
	if not _remake_dungeon_layer_live():
		_remake_retry_cooldown = maxf(_remake_retry_cooldown - delta, 0.0)
		if _remake_dungeon_active() and _remake_level_key() != _remake_dungeon_failed_level and not pending_dungeon_rebuild and _remake_retry_cooldown <= 0.0:
			pending_dungeon_rebuild = true
			_remake_retry_cooldown = 1.0
		return
	if not _remake_dungeon_active():
		_dispose_remake_dungeon_layer()
		return
	# Every class is a RemakeCharacter (plan 2026-12-06-remake-heroes); it reads the engine state like in Town.
	_remake_set_host_hero(remake_dungeon_layer, maxi(_remake_hero_class(player_pos), 0))
	_remake_light_sync.update(delta, _remake_host_hero)
	var hero: Dictionary = player_pos.duplicate()
	_add_worn_items(delta, hero)
	hero["visible"] = true
	hero["world"] = RemakeProjection.view2d_to_ground(player_node.position - Vector2(0.0, 16.0)) if player_node else Vector3.ZERO
	var z: float = camera.zoom.x if camera else 1.0
	var cam_pos: Vector2 = camera.position if camera else Vector2.ZERO
	var lg := light_grid
	if lg.is_empty() and _has_light_grid:
		lg = diablo_bridge.get_dungeon_light_grid()
	remake_dungeon_layer.update(delta, cam_pos, z, Vector2i(get_viewport().get_visible_rect().size), hero, lg, PackedByteArray())
	remake_dungeon_layer.set_hero_covered(RemakeSilhouette.may_hide(Vector2i(floori(hero["world"].x), floori(hero["world"].z)), _cover()))
	if remake_loading_hold and not remake_dungeon_layer.rehearsed:
		_rehearse()
	if RemakeCathedralKit.theme == RemakeCathedralKit.THEME_CAVES and _remake_set_level() == SL_POISONWATER:
		RemakeCathedralKit.clear_water(delta / WATER_CLEARS_S, _finished_quests().has(Q_PWATER))
	# the engine lists only the lights near the screen: pick up new torches as the hero walks
	_remake_dungeon_lights_clock += delta
	if _remake_dungeon_lights_clock >= REMAKE_DUNGEON_LIGHTS_INTERVAL and _has_active_lights:
		_remake_dungeon_lights_clock = 0.0
		remake_dungeon_layer.add_engine_lights(diablo_bridge.get_active_lights())

# Remake Cathedral sprite depth (plan Task 9, remake_depth_cut.gdshaderinc): while the layer lives, the 2D
# sprite materials discard the pixels the crypt hides. layer == null switches the cut off again.
func _remake_depth_cut_materials() -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	for m: ShaderMaterial in [char_lit_material, entity_hd_material, remake_sprite_cut_material]:
		if m != null:
			mats.append(m)
	return mats

func _set_remake_depth_cut(layer: Node) -> void:
	_remake_depth_cut_on = layer != null
	for m in _remake_depth_cut_materials():
		m.set_shader_parameter("remake_depth_cut", _remake_depth_cut_on)
		m.set_shader_parameter("depth_tex", layer.depth_texture() if layer != null else null)
		if layer != null:
			m.set_shader_parameter("cam_basis_z", layer.camera_basis_z())

func _remake_depth_cut_live() -> bool:
	return _remake_depth_cut_on and _remake_dungeon_layer_live()

# The material for a sprite that otherwise has none (1x objects and missiles).
func _remake_plain_sprite_material() -> Material:
	return remake_sprite_cut_material if _remake_depth_cut_live() else null

# A sprite's foot point (world units, RemakeProjection) for the depth cut; only while the cut is on.
func _remake_foot(item: Sprite2D, foot: Vector3) -> void:
	if _remake_depth_cut_live():
		item.set_instance_shader_parameter("foot_world", foot)
		_remake_cut_sprites[item] = true

# Whether one of these sprites is on the screen and so reads the depth picture. Most figures and objects of the Definitive
# look are 3D and hide theirs.
func needs_depth(sprites: Array, screen: Rect2) -> bool:
	for s in sprites:
		if is_instance_valid(s) and s.texture != null and s.is_visible_in_tree() and screen.intersects(s.get_global_transform() * s.get_rect()):
			return true
	return false

# Whether the engine has made a step since the last frame. Also true when this view forgot what it had (another level,
# look or gamma), while the layer still builds its objects, every REFRESH_S at the latest, and with an engine that does
# not count its steps.
const REFRESH_S := 0.25
var _last_game_tick := -1
var _step_clock := 0.0
var _step_solidity_grid := PackedByteArray()
var _step_share := StepShare.new([&"objects", &"lying"])   # lying: the bodies and the items on the floor
var _step_jobs: Array[StringName] = []                     # this frame's
var _monster_left := false                                 # one that was drawn in the last frame is not in this one

# Whether this frame sees to these. The body of a monster that has just left the engine's list does not wait for its turn.
func _due(job: StringName) -> bool:
	return job in _step_jobs or (job == &"lying" and _monster_left)

func _cut_sprites() -> Array:
	return _remake_cut_sprites.keys() + _cut_sprites_before.keys()

func _engine_stepped(delta: float) -> bool:
	_step_clock += delta
	var tick := int(diablo_bridge.get_game_tick()) if _has_game_tick else -1
	var waiting: bool = _remake_dungeon_layer_live() and (remake_dungeon_layer.building or remake_dungeon_layer.objects_waiting)
	var now := waiting or not _has_game_tick or _last_game_tick < 0
	var stepped := now or tick != _last_game_tick or _step_clock >= REFRESH_S
	_step_jobs = _step_share.frame(stepped, now)
	if stepped:
		_last_game_tick = tick
		_step_clock = 0.0
		_cut_sprites_before = _remake_cut_sprites
		_remake_cut_sprites = {}
	return stepped

static func _id_set(ids: PackedInt32Array) -> Dictionary:
	var out := {}
	for id in ids:
		out[id] = true
	return out

# Further out than anything a layer or a sprite shows: the 3D figures' own margin is a tenth of the screen
# (monster_host.gd SCREEN_MARGIN).
func _near_rect() -> Rect2:
	var r := _screen_rect()
	return r.grow_individual(r.size.x * 0.1 + SPRITE_REACH_PX, r.size.y * 0.1 + SPRITE_REACH_PX, r.size.x * 0.1 + SPRITE_REACH_PX, r.size.y * 0.1 + SPRITE_REACH_PX)

# The part of the 2D world on the screen, with room for a sprite that moves before the frame is drawn.
func _screen_rect() -> Rect2:
	if camera == null:
		return Rect2(-1e6, -1e6, 2e6, 2e6)
	var size := get_viewport().get_visible_rect().size / camera.zoom
	return Rect2(camera.position - size * 0.5, size).grow(64.0)

func _remake_hero_class(player_pos: Dictionary) -> int:
	if _remake_forced_class >= 0:
		return _remake_forced_class
	if _remake_any_class:
		return 0   # dev captures only (an environment variable, not a key: Rule #7): the Remake Warrior for any save
	if player_pos.has("player_class"):
		return int(player_pos["player_class"])
	return int(diablo_bridge.get_player_class()) if diablo_bridge and diablo_bridge.has_method("get_player_class") else -1

# --- Remake heroes off-Town: the shared character atlas (scripts/remake/character/remake_character_atlas.gd) ---

# Remake with no live Remake 3D world drawing the hero (_remake_hero_host() == null): every level but Town
# today, and Town while its layer is not built. Every class: RemakeCharacter takes any HeroClass.
func _remake_atlas_hero_wanted() -> bool:
	return art_style == ArtStyle.DEFINITIVE and is_active and _remake_hero_host() == null

# Per frame, from update_player(). True when the hero was drawn from the atlas: player_sprite shows the hero's
# slot (an AtlasTexture of its region, char_lit_remake_material: entity_lit, no tint, Rule #4), the feet on the
# cell centre, the ground disc as for an engine sprite. Otherwise releases the slot
# and returns false, and update_player() takes the engine sprite again.
func _update_remake_atlas_hero(delta: float, p_data: Dictionary) -> bool:
	if not _remake_atlas_hero_wanted() or player_node == null:
		_release_remake_atlas_hero()
		return false
	var cls := _remake_hero_class(p_data)
	cls = maxi(cls, 0)
	if remake_atlas == null or not is_instance_valid(remake_atlas):
		remake_atlas = RemakeCharacterAtlas.new()
		add_child(remake_atlas)
		remake_hero_slot = -1
	if remake_hero_slot >= 0 and cls != remake_hero_class:
		remake_atlas.remove(remake_hero_slot)   # another save loaded: another class
		remake_hero_slot = -1
	if remake_hero_slot < 0:
		remake_hero_slot = remake_atlas.add(RemakeCharacter.new(cls), 0)
		remake_hero_class = cls
	remake_atlas.set_slot_px(_remake_slot_px())
	var feet_world := RemakeProjection.view2d_to_ground(player_node.position - Vector2(0.0, REMAKE_FEET_LIFT_PX))
	p_data["world"] = feet_world
	p_data["town"] = is_town_level()
	_add_worn_items(delta, p_data)
	remake_atlas.drive(remake_hero_slot, delta, p_data)
	_remake_trace(remake_atlas.character(remake_hero_slot), p_data)
	remake_atlas.apply_to_sprite(remake_hero_slot, player_sprite, remake_hero_tex, REMAKE_FEET_LIFT_PX, GROUND_SHADOW_PAD_META)
	_use_material(player_sprite, char_lit_remake_material)
	var ratio: float = 1.0 / float(remake_atlas.world_px_per_texel(remake_hero_slot))
	if not is_equal_approx(ratio, _remake_texel_ratio):
		_remake_texel_ratio = ratio
		char_lit_remake_material.set_shader_parameter("texels_per_world_px", ratio)
	if player_sprite.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR:
		player_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	player_texture = null         # the engine path reloads its frame as soon as Remake ends
	_update_remake_crowd(delta, feet_world)
	return true

# The slot's on-screen size (the 2D camera's zoom), in REMAKE_SLOT_PX_STEP steps; the atlas caps it.
func _remake_slot_px() -> int:
	var z: float = camera.zoom.x if camera else 1.0
	var on_screen: float = RemakeCharacterAtlas.SLOT_WORLD_SIZE.x * RemakeProjection.PX_PER_UNIT * z
	return int(ceil(on_screen / float(REMAKE_SLOT_PX_STEP))) * REMAKE_SLOT_PX_STEP

# Dev-only REMAKE_CROWD=<n> (an environment variable, never a key: Rule #7): n stand-in characters around the
# hero in the atlas, for the crowd perf run (remake_atlas_crowd.gd).
func _update_remake_crowd(delta: float, hero_world: Vector3) -> void:
	if remake_crowd == null:
		if _remake_crowd_n < 0:
			_remake_crowd_n = RemakeAtlasCrowd.count_from_env()
		if _remake_crowd_n == 0:
			return
		remake_crowd = RemakeAtlasCrowd.new()
		remake_crowd.build(remake_atlas, world_root, _remake_crowd_n, char_lit_remake_material, _new_ground_shadow)
	remake_crowd.update(delta, hero_world, REMAKE_FEET_LIFT_PX, GROUND_SHADOW_PAD_META)
	for e in remake_crowd.entries:
		_update_ground_shadow(e.shadow, e.sprite)

func _release_remake_atlas_hero() -> void:
	if remake_crowd != null:
		remake_crowd.dispose()
		remake_crowd = null
	if remake_hero_slot < 0:
		return
	if remake_atlas != null and is_instance_valid(remake_atlas):
		remake_atlas.remove(remake_hero_slot)   # the last slot: the atlas stops rendering
	remake_hero_slot = -1
	remake_hero_class = -1
	player_texture = null
	_apply_texture_filtering()

func _dispose_remake_atlas() -> void:
	_release_remake_atlas_hero()
	if remake_atlas != null and is_instance_valid(remake_atlas):
		remake_atlas.dispose()
	remake_atlas = null
	remake_hero_tex.atlas = null   # the freed viewport's texture
	if player_sprite != null and player_sprite.texture == remake_hero_tex:
		player_sprite.texture = null

# A live Remake layer draws this level: the engine's 2D tile, wall and arch sprites stay hidden.
func _remake_draws_tiles() -> bool:
	return (_remake_town_active() and _remake_layer_live()) or (_remake_dungeon_active() and _remake_dungeon_layer_live())

func _hide_tile_keys(keys: Dictionary) -> void:
	for k in keys:
		for d in [tile_sprites, wall_sprites, special_sprites]:
			var n = d.get(k, null)
			if n != null and is_instance_valid(n):
				n.visible = false

## The light map of the floor: lut[level] of each cell, 0 beyond the table and where `shown` (may be empty) has a 0. The bridge
## has the same (DiabloBridge.lit_bytes()) and takes no time over it; this is for a bridge without.
static func lit_bytes(levels: PackedByteArray, lut: PackedByteArray, shown: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(levels.size())
	for i in levels.size():
		out[i] = 0 if levels[i] >= lut.size() or (i < shown.size() and shown[i] == 0) else lut[levels[i]]
	return out


func update_lighting_and_transparency(light_grid: PackedByteArray, solidity_grid: PackedByteArray, player_pos: Dictionary):
	if not diablo_bridge:
		return

	# T-6: the flags and special grids were fetched here every frame and never read (two bridge copies per frame).
	var trans_grid: PackedByteArray = PackedByteArray()
	if _has_trans_grid:
		trans_grid = diablo_bridge.get_dungeon_trans_grid()

	var trans_mask: PackedByteArray = PackedByteArray()
	if _has_trans_mask:
		trans_mask = diablo_bridge.get_dungeon_trans_mask()

	var trans_list: PackedByteArray = PackedByteArray()
	if _has_trans_list:
		trans_list = diablo_bridge.get_trans_list()

	var has_light = (light_grid.size() >= 112 * 112)
	var has_solidity = (solidity_grid.size() >= 112 * 112)
	var has_trans = (trans_grid.size() >= 112 * 112 and trans_list.size() >= 256)
	var has_trans_mask = (trans_mask.size() >= 112 * 112)

	var p_pos = player_pos
	var p_tx = int(p_pos.get("pos_x", 25.0))
	var p_ty = int(p_pos.get("pos_y", 25.0))

	var z = camera.zoom.x if camera else 1.0
	var zoom_boost = clampf(1.5 / z, 1.0, 2.2)
	var rad_x = int(clamp(32.0 / z, 22.0, 44.0))
	var rad_y = int(clamp(26.0 / z, 18.0, 36.0))
	var min_x = max(0, p_tx - rad_x)
	var max_x = min(111, p_tx + rad_x)
	var min_y = max(0, p_ty - rad_y)
	var max_y = min(111, p_ty + rad_y)

	var new_active_keys: Dictionary = {}

	var is_town = (last_level_idx == 0)
	_set_town_uniforms(is_town)
	if dungeon_tile_material:
		dungeon_tile_material.set_shader_parameter("is_lava_level", last_level_idx >= 9)

	# Milestone 2: Continuous GPU Bilinear Lightmap Update with precomputed LUT (0.00ms cached, 0.1ms on update)
	if has_light and light_image and light_map_texture:
		if light_grid != cached_light_grid or last_level_idx != cached_light_level_idx:
			cached_light_grid = light_grid.duplicate()
			cached_light_level_idx = last_level_idx
			var lut := TOWN_LIGHT_LUT if is_town else DUNGEON_LIGHT_LUT
			var levels := light_grid.slice(0, 112 * 112)
			var raw_bytes: PackedByteArray = diablo_bridge.lit_bytes(levels, lut, PackedByteArray()) if _has_lit_bytes else lit_bytes(levels, lut, PackedByteArray())
			var light_bytes := raw_bytes
			if is_cathedral_level() and has_solidity:
				light_bytes = diablo_bridge.lit_bytes(levels, lut, solidity_grid) if _has_lit_bytes else lit_bytes(levels, lut, solidity_grid)
			light_image.set_data(112, 112, false, Image.FORMAT_R8, light_bytes)
			light_map_texture.update(light_image)
			if light_map_raw_image and light_map_raw_texture:
				light_map_raw_image.set_data(112, 112, false, Image.FORMAT_R8, raw_bytes)
				light_map_raw_texture.update(light_map_raw_image)

	# Remake Town: the 3D layer draws the ground and every building; the tile sprites stay hidden (the light
	# map above is still updated, the 2D NPCs are lit from it).
	if _remake_draws_tiles():
		_hide_tile_keys(last_visible_tiles)
		last_visible_tiles = {}
		_tile_pass_valid = false
		return

	# T-6: the tile pass below only depends on the hero's cell, the window size and the three transparency
	# arrays; with none of them changed (and no tile rebuilt or swapped since) every sprite already holds what
	# it would set, so the ~3,400-cell loop is skipped. Comparing the packed arrays is a C++ memcmp.
	if _tile_pass_valid and p_tx == _tile_pass_tx and p_ty == _tile_pass_ty and rad_x == _tile_pass_rx \
			and rad_y == _tile_pass_ry and trans_mask == _tile_pass_mask and trans_grid == _tile_pass_grid \
			and trans_list == _tile_pass_list:
		return
	_tile_pass_valid = true
	_tile_pass_tx = p_tx
	_tile_pass_ty = p_ty
	_tile_pass_rx = rad_x
	_tile_pass_ry = rad_y
	_tile_pass_mask = trans_mask
	_tile_pass_grid = trans_grid
	_tile_pass_list = trans_list

	for ty in range(min_y, max_y + 1):
		for tx in range(min_x, max_x + 1):
			var pos_key = Vector2i(tx, ty)
			var spr = tile_sprites.get(pos_key, null)
			var wall_spr = wall_sprites.get(pos_key, null)
			var arch_spr = special_sprites.get(pos_key, null)
			if spr == null and wall_spr == null and arch_spr == null:
				continue

			var idx = ty * 112 + tx
			new_active_keys[pos_key] = true

			if spr:
				spr.visible = true
				spr.self_modulate = Color(1.0, 1.0, 1.0)
				spr.modulate.a = 1.0 # Floor diamond is ALWAYS 100% solid opaque!

			var wall_alpha = 1.0
			var pid = tile_piece_ids.get(pos_key, -1)
			if has_trans and has_trans_mask and trans_mask[idx] != 0 and not is_piece_pillar(pid):
				var trans_val = trans_grid[idx]
				if trans_val > 0 and trans_val < trans_list.size() and trans_list[trans_val] != 0:
					wall_alpha = 0.62 # Readable translucent fade over foreground walls

			if wall_spr:
				wall_spr.visible = true
				wall_spr.self_modulate = Color(1.0, 1.0, 1.0)
				wall_spr.modulate.a = wall_alpha

			if arch_spr:
				arch_spr.visible = true
				arch_spr.self_modulate = Color(1.0, 1.0, 1.0)
				# Only fade doorway/arch overlays that belong to an actively faded wall piece;
				# freestanding column caps & floor arch tiles stay 100% opaque.
				arch_spr.modulate.a = wall_alpha if (wall_spr != null and not is_piece_pillar(pid)) else 1.0

	# Hide tiles that moved outside viewport or active range
	for prev_key in last_visible_tiles:
		if not new_active_keys.has(prev_key):
			var old_spr = tile_sprites.get(prev_key, null)
			if old_spr:
				old_spr.visible = false
				old_spr.modulate.a = 1.0
			var old_wall = wall_sprites.get(prev_key, null)
			if old_wall:
				old_wall.visible = false
				old_wall.modulate.a = 1.0
			var old_arch = special_sprites.get(prev_key, null)
			if old_arch:
				old_arch.visible = false
				old_arch.modulate.a = 1.0
	last_visible_tiles = new_active_keys

func update_player(delta: float, light_grid: PackedByteArray, player_pos: Dictionary):
	if not diablo_bridge or not _has_player_pos:
		return

	var p_data = diablo_bridge.get_player_continuous_pos()
	var px = p_data.get("pos_x", 25.0)
	var py = p_data.get("pos_y", 25.0)
	var dir = p_data.get("dir", 0)
	var anim_frame = p_data.get("anim_frame", -1)
	var mode = p_data.get("mode", 0)

	# Target position in isometric coordinates
	# Y-sort depth key = hero's feet (position.y), matching vanilla D1's depth ordering:
	# the sprite is sorted by its feet position, not its origin.
	player_target_pos = Vector2(float(px - py) * 32.0, float(px + py) * 16.0 + 16.0)
	if player_node.position == Vector2.ZERO or player_node.position.distance_to(player_target_pos) > 200.0:
		player_node.position = player_target_pos
	else:
		player_node.position = player_node.position.lerp(player_target_pos, 1.0 - exp(-24.0 * minf(delta, 0.1)))
	_remake_foot(player_sprite, RemakeProjection.view2d_to_ground(player_node.position - Vector2(0.0, 16.0)))

	# Smooth camera follow with integer rounding to eliminate sub-pixel tile seams
	if camera:
		camera.position = camera.position.lerp(player_node.position + camera_look_offset, 1.0 - exp(-20.0 * minf(delta, 0.1))).round()

	# Update animated player sprite (supports all Diablo 1 & Hellfire classes: Monk, Bard, Barbarian, Sorcerer, Rogue, Warrior)
	# Remake off-Town: the hero's RemakeCharacter in the shared atlas (returns false when not in that style/level).
	if _has_player_sprite and not _update_remake_atlas_hero(delta, p_data):
		var p_action = str(p_data.get("action", "STAND"))
		if anim_frame != last_player_frame or dir != last_player_dir or mode != last_player_mode or p_action != last_player_action or player_texture == null:
			last_player_frame = anim_frame
			last_player_dir = dir
			last_player_mode = mode
			last_player_action = p_action

			_use_material(player_sprite, char_lit_material)
			var img := _engine_image(diablo_bridge.get_player_sprite_data())
			if img != null:
				player_texture = _char_raster_texture(img)
				player_sprite.texture = player_texture
				player_sprite.scale = Vector2(1.0, 1.0)
				# Sprite center sits at position.y (feet); exact foot baseline prevents floating
				player_sprite.offset = Vector2(0, -float(img.get_height()) * 0.5)

	# A plain disc, not the old projected silhouette (black sky blobs, 144 Hz cost).
	_update_ground_shadow(player_shadow, player_sprite)
	# Remake Town draws the hero live in 3D with his own cast shadow (the layer); the 2D hero node (sprite and
	# ground-shadow disc) is hidden as a whole, its position still drives the camera.
	# (Rule #4: the disc's own visibility rule is untouched.)
	player_node.visible = not _hero_in_layer(p_data)

	var is_town = (last_level_idx == 0)

	if player_light:
		if is_town or not hero_torchlight_enabled:
			player_light.enabled = false
		else:
			player_light.enabled = true
			var p_flicker = 1.0 + 0.04 * sin(time_accum * 11.7) * cos(time_accum * 6.3)
			var z = camera.zoom.x if camera else 1.0
			var zoom_boost = clampf(1.5 / z, 1.0, 2.2)
			player_light.energy = 0.45 * p_flicker
			player_light.texture_scale = 2.6 * zoom_boost
			player_light.color = Color(1.0, 0.94, 0.85)

	# No tint: the lit material (entity_lit.gdshader) lights the hero from the floor's light map.
	player_sprite.self_modulate = Color(1, 1, 1)

# The monsters a Definitive level has to look at: those on and around the screen. Once a second all of them, so the 3D
# figures of the others are loaded before they are met.
const ALL_MONSTERS_S := 1.0
var _all_monsters_clock := ALL_MONSTERS_S

func _monsters_near(delta: float) -> Array:
	_all_monsters_clock += delta
	if not _has_game_tick or _all_monsters_clock >= ALL_MONSTERS_S:
		_all_monsters_clock = 0.0
		return diablo_bridge.get_active_monsters_data()
	return diablo_bridge.get_active_monsters_data(_near_rect())

const MT_GOLEM := 109            # the engine's _monster_id
var _monsters_in_3d := {}        # id -> true: those the layer drew in the last frame

# The rings under a Warlock's demons (plan item 105).
const PactMarks = preload("res://scripts/remake/pact_marks.gd")
var pact_marks := PactMarks.new()
var _pact_state := {}            # get_pact_state(), empty for any other hero

## The hero's 3D figure while a layer draws it, or null.
func _hero_figure() -> Node:
	return _remake_host_hero if _remake_hero_host() != null and is_instance_valid(_remake_host_hero) else null

func _shown_monster(id: int) -> Variant:
	return remake_dungeon_layer.monster_host.figures.get(id) if _monsters_in_3d.has(id) and _remake_dungeon_layer_live() else monster_nodes.get(id)

func _combat_auth() -> Node:
	if logic_authority == null and is_inside_tree():
		logic_authority = get_node_or_null("/root/logic_authority")
	if logic_authority == null:
		logic_authority = preload("res://scripts/logic/d1_logic_authority.gd").new()
	return logic_authority


## P3-2 slice 1: drain the engine's combat events once a frame and let the shadow mirror check
## each one (post-roll HP arithmetic, classification/consistency, exp/level delta) through
## D1LogicAuthority.record. The mirror never decides anything: the engine already applied every
## event it reports. The queue is drained even at AUTH_CPP / with validation off so it cannot
## fill and silently drop, at the cost of one locked swap per frame.
func _drain_combat_events() -> void:
	if not _has_combat_events or diablo_bridge == null:
		return
	var auth = _combat_auth()
	var events: Array = diablo_bridge.poll_combat_events()
	if auth != null and auth.get_authority("combat") == auth.AUTH_CPP:
		return
	for ev in events:
		if ev is not Dictionary:
			continue
		var ev_tick := int(ev.get("tick", -1))
		if ev_tick >= 0:
			var attr_rolls := 0
			match int(ev.get("type", 0)):
				6:  # CombatMiss: melee hit roll (player.cpp)
					attr_rolls = 1
				1:  # DamageToMonster: melee (Physical) hit + damage rolls, crit roll when flagged
					if int(ev.get("damage_type", -1)) == 0:
						attr_rolls = 2 + (1 if bool(ev.get("is_crit", false)) else 0)
			if attr_rolls > 0:
				_combat_attr_rolls[ev_tick] = int(_combat_attr_rolls.get(ev_tick, 0)) + attr_rolls
		var native_result: Dictionary = CombatLogic.mirror_event(ev, _combat_state)
		if native_result.is_empty():
			continue  # first sight: the mirror only seeded its tracked state from this event
		var cpp_result := _combat_cpp_result(ev)
		var ok: bool = auth.record("combat", native_result, cpp_result, CombatLogic.signature(ev), {
			"source_id": int(ev.get("source_id", -1)),
			"target_id": int(ev.get("target_id", -1)),
			"type": int(ev.get("type", 0)),
			"tile": str(ev.get("tile", "")),
			"event_tick": int(ev.get("tick", -1)),
		})
		if not ok and auth.is_validation_enabled():
			print("[PARITY] combat MISMATCH native=%s cpp=%s ev=%s" % [native_result, cpp_result, ev])
	# Resync the hero's tracked HP after the drain (heals and level-ups land here), so the next
	# frame's DamageToPlayer pre-hit value is a fresh bridge read, not a stale chain.
	if _has_player_hp_raw:
		_combat_state["player_hp_raw"] = int(diablo_bridge.get_player_hp_raw())
	elif _has_player_hp:
		_combat_state["player_hp_raw"] = int(diablo_bridge.get_player_hp()) << 6


## The engine side of the comparison, read straight off the raw event fields. The consistency
## flag is recomputed here from those fields (not via D1CombatLogic), so the mirror's
## classification is checked against an independent reading of the same push-site guarantees.
func _combat_cpp_result(ev: Dictionary) -> Dictionary:
	return {
		"target_hp": int(ev.get("target_hp", 0)),
		"damage": int(ev.get("damage", 0)),
		"damage_raw": int(ev.get("damage_raw", 0)),
		"target_hp_raw": int(ev.get("target_hp_raw", -1)),
		"is_crit": bool(ev.get("is_crit", false)),
		"damage_type": int(ev.get("damage_type", 0)),
		"exp_gained": int(ev.get("exp_gained", 0)),
		"new_level": int(ev.get("new_level", 0)),
		"consistent": _combat_cpp_consistent(ev),
	}


func _combat_cpp_consistent(ev: Dictionary) -> bool:
	var damage := int(ev.get("damage", 0))
	var target_hp := int(ev.get("target_hp", 0))
	var target_max := int(ev.get("target_max_hp", 0))
	var crit := bool(ev.get("is_crit", false))
	match int(ev.get("type", 0)):
		1, 2:
			var ok := damage >= 1 and target_max >= 1 and target_hp >= 0 and target_hp <= target_max
			return ok and (int(ev.get("type", 0)) == 1 or not crit)
		3:
			return target_hp == 0 and damage == 0 and int(ev.get("exp_gained", 0)) >= 0 and not crit
		4:
			return target_hp == 0
		5, 6:
			return damage == 0 and not crit
		7:
			return int(ev.get("new_level", 0)) >= 1 and not crit
	return false


## P3-4: remember each monster's discrete engine tile from the row this view already fetched
## (slice 2: tile_x/tile_y instead of the interpolated pos_x/pos_y, so a changed tile is exactly
## one engine step, never a mid-animation rounding flip). The hero's own minions chase other
## targets, so their steps are tracked but never recorded.


func _track_monster_tile(m_id: int, m: Dictionary) -> void:
	# Discrete engine tile (slice-2 exposure), not the rounded interpolated position: a step
	# registers exactly when the engine tile flips, never halfway through the walk animation.
	var tile := PathLogic.row_tile(m)
	var prev_fetch_tick := int(_path_last_fetch_tick.get(m_id, -1))
	_path_last_fetch_tick[m_id] = PathLogic.row_tick_now(m)
	var prev: Variant = _path_last_tile.get(m_id)
	_path_last_tile[m_id] = tile
	# Walking monsters also occupy their future tile in the engine (dMonster[future] != 0);
	# the row exposes no future tile, but pos_x/pos_y interpolate tile->future, so the sign
	# of (pos - tile) per axis is the future delta whenever progress is non-zero.
	if bool(m.get("is_walking", false)):
		var fdx := int(signf(float(m.get("pos_x", tile.x)) - float(tile.x)))
		var fdy := int(signf(float(m.get("pos_y", tile.y)) - float(tile.y)))
		if fdx != 0 or fdy != 0:
			_path_last_future[m_id] = tile + Vector2i(fdx, fdy)
			_path_unknown_future.erase(m_id)
		else:
			_path_last_future.erase(m_id)
			_path_unknown_future[m_id] = true
	else:
		_path_last_future.erase(m_id)
		_path_unknown_future.erase(m_id)
	# Remember the plan in effect BEFORE this row: a fast walk animation can complete tile
	# flip + next AiPlanWalk within one engine tick, so the flip row may already carry the
	# NEXT plan. The seen plan (fetched during the walk) is what executed this step.
	var seen_prev: Dictionary = (_path_seen_plan.get(m_id, {}) as Dictionary).duplicate()
	if PathLogic.row_plan_valid(m):
		_path_seen_plan[m_id] = {"tick": PathLogic.row_plan_tick(m), "from": PathLogic.row_plan_from(m), "dir": PathLogic.row_plan_dir(m), "jitter": PathLogic.row_plan_jitter(m)}
		# P-0 planner occupancy snapshot at first sighting of this plan: the engine planned
		# against the occupancy of the plan tick, so the replica must not use flip-time
		# occupancy (other monsters walk on meanwhile). Captured at the sighting fetch,
		# which for near-rect monsters is within a tick of the plan tick.
		var occ_stored: Dictionary = _path_plan_occ.get(m_id, {})
		if int(occ_stored.get("tick", -1)) != PathLogic.row_plan_tick(m):
			# Occupancy itself is captured at flush (below), when every row of this fetch
			# has landed: a mid-loop copy would mix two ticks' monster tiles.
			_path_plan_occ[m_id] = {"tick": PathLogic.row_plan_tick(m), "pending": true, "fetch_tick": int(m.get("tick_now", -1)), "dest": PathLogic.row_target(m) if PathLogic.row_has_target(m) else Vector2i(-1, -1)}
	if _path_seen_plan.has(m_id):
		var sp: Dictionary = _path_seen_plan[m_id]
		if PathLogic.walk_mode_mismatch(sp["dir"] as Vector2i, tile, sp["from"] as Vector2i, int(m.get("mode", 0))):
			_path_seen_plan.erase(m_id)
	# The row's current plan dies the same way: a fetch on planFrom in any mode other than
	# the plan walk's own variant means the plan walk ended without an observed flip
	# (aborted by damage/petrify, or its flip landed intra-tick composed with the next
	# walk's start), so consume the plan identity - a later steering flip from planFrom
	# must not be judged against the stale row plan (seen-plan erasure above does not cover
	# the row path). Southward plans are exempt by construction: their tile already flipped
	# at walk start, so tile != planFrom here.
	if PathLogic.row_plan_valid(m) and PathLogic.walk_mode_mismatch(PathLogic.row_plan_dir(m), tile, PathLogic.row_plan_from(m), int(m.get("mode", 0))):
		_path_last_plan[m_id] = PathLogic.row_plan_tick(m)
	if prev == null or prev == tile or bool(m.get("is_own", false)):
		return
	# Judged after the fetch loop (the row is this fetch's, so its plan fields describe the
	# engine state right after the step). The row carries the monster's own target, goal and
	# last AiPlanWalk execution (slice 2c).
	_path_pending.append([m_id, prev, tile, m, seen_prev, prev_fetch_tick])


func _flush_path_pending() -> void:
	var flush_changed: Array = []
	for ch_id in _path_last_tile.keys():
		if not _path_prev_flush_tiles.has(ch_id) or _path_prev_flush_tiles[ch_id] != _path_last_tile[ch_id]:
			flush_changed.append(int(ch_id))
	_path_prev_flush_tiles = _path_last_tile.duplicate()
	for occ_id in _path_plan_occ.keys():
		var occ_entry: Dictionary = _path_plan_occ[occ_id]
		if bool(occ_entry.get("pending", false)):
			occ_entry["occ"] = _path_last_tile.duplicate()
			occ_entry["fut"] = _path_last_future.duplicate()
			occ_entry["hero"] = diablo_bridge.get_player_tile_pos()
			occ_entry["changed"] = flush_changed.duplicate()
			occ_entry["fresh"] = _path_last_fetch_tick.duplicate()
			occ_entry["unkfut"] = _path_unknown_future.keys()
			occ_entry["pending"] = false
	if _path_pending.is_empty():
		return
	var pending := _path_pending
	_path_pending = []
	for step in pending:
		_observe_monster_step(int(step[0]), step[1], step[2], step[3], step[4], int(step[5]))


## Shadow pathfinding check for one observed step (slice 2c, plan-execution semantics): judge
## ONLY steps that execute a fresh AiPlanWalk plan - the row carries the plan the engine last
## executed (start tile, walked direction with RandomWalk jitter already applied, jitter flag,
## plan tick and age). The step is recorded iff PathLogic.plan_judgeable (valid plan, fresh,
## started exactly on the observed from-tile, not judged before by planTick identity); the
## expectation is entered direction == walked plan direction. Steps without a fresh plan are
## steering/avoidance between plan ticks (AiPlanPath gate + type-AI walks) and are never
## judged - that exclusion is the proven scope, not a tolerance. Validation-on only, outside
## Town, never decides anything.
func _observe_monster_step(m_id: int, from_tile: Vector2i, to_tile: Vector2i, row: Dictionary, seen_prev: Dictionary, prev_fetch_tick: int) -> void:
	if is_town_level():
		return
	var auth = _combat_auth()
	if auth == null or not auth.is_validation_enabled() or auth.get_authority("pathfinding") == auth.AUTH_CPP:
		return
	var last_tick := int(_path_last_plan.get(m_id, -1))
	# Judge against the row's current plan, else the plan seen during the walk (a fast walk
	# animation can flip the tile and store the NEXT plan within one engine tick, so the flip
	# row already carries the successor plan - the seen plan is the one that executed).
	var src: Dictionary = {}
	if PathLogic.plan_judgeable(row, from_tile, last_tick):
		src = row
	elif not seen_prev.is_empty():
		var now := PathLogic.row_tick_now(row)
		var pseudo := {
			"plan_valid": true,
			"plan_from_x": (seen_prev["from"] as Vector2i).x,
			"plan_from_y": (seen_prev["from"] as Vector2i).y,
			"plan_dir_x": (seen_prev["dir"] as Vector2i).x,
			"plan_dir_y": (seen_prev["dir"] as Vector2i).y,
			"plan_jitter": bool(seen_prev["jitter"]),
			"plan_age": now - int(seen_prev["tick"]) if now >= 0 else -1,
			"plan_tick": int(seen_prev["tick"]),
		}
		if PathLogic.plan_judgeable(pseudo, from_tile, last_tick):
			src = pseudo
	if src.is_empty():
		return
	var plan_dir := PathLogic.row_plan_dir(src)
	var jitter := PathLogic.row_plan_jitter(src)
	# Sampling guards (see D1PathLogic.fetch_gap_ok / south_start_ambiguous): between two
	# fetches at most one tile flip may hide, and a same-tick southward start-flip after an
	# end-flip step makes the observed flip a composed two-step jump. Neither is judged.
	if not PathLogic.fetch_gap_ok(prev_fetch_tick, PathLogic.row_tick_now(row)):
		return
	if PathLogic.south_start_ambiguous(int(row.get("mode", -1)), plan_dir):
		return
	var native_result: Dictionary = PathLogic.plan_step(from_tile, to_tile, plan_dir, jitter)
	if native_result.is_empty():
		return  # sampled two steps at once (1 Hz off-rect fetch): not a single step, not judged
	# P-0 planner parity (shadow only): the Godot FindPath replica's first step from planFrom
	# to the row target vs the engine's planned direction, recorded under its own signature
	# family. Scoped to non-jittered executions - there the stored walked direction IS the
	# planned first step; jittered executions keep only the executed-step record (the
	# RandomWalk coin flips are unobservable in principle). Snapshot limits are documented
	# on D1PathLogic.find_path_first_step.
	if not jitter and PathLogic.row_has_target(row) and _step_solidity_grid.size() >= PathLogic.GRID_W * PathLogic.GRID_H:
		# Destination at plan time (sighting snapshot hero tile), not the flip-fetch target:
		# the hero walks on during the walk animation, and the engine planned toward the
		# enemyPosition of the plan tick.
		var pf_snap_pre: Dictionary = _path_plan_occ.get(m_id, {})
		var pf_dest := PathLogic.row_target(row)
		if int(pf_snap_pre.get("tick", -999)) == PathLogic.row_plan_tick(src) and (pf_snap_pre.get("dest", Vector2i(-1, -1)) as Vector2i).x >= 0:
			pf_dest = pf_snap_pre["dest"]
		var pf_occupied := PackedByteArray()
		pf_occupied.resize(PathLogic.GRID_W * PathLogic.GRID_H)
		pf_occupied.fill(0)
		var occ_snap: Dictionary = _path_plan_occ.get(m_id, {})
		var occ_tiles: Dictionary = occ_snap.get("occ", _path_last_tile) if int(occ_snap.get("tick", -999)) == PathLogic.row_plan_tick(src) else _path_last_tile
		var occ_futs: Dictionary = occ_snap.get("fut", {}) if int(occ_snap.get("tick", -999)) == PathLogic.row_plan_tick(src) else _path_last_future
		for mid_v in occ_tiles.keys():
			if int(mid_v) == m_id:
				continue
			var ot: Vector2i = occ_tiles[mid_v]
			if ot.x >= 0 and ot.y >= 0 and ot.x < PathLogic.GRID_W and ot.y < PathLogic.GRID_H:
				pf_occupied[ot.y * PathLogic.GRID_W + ot.x] = 1
		for mid_v2 in occ_futs.keys():
			if int(mid_v2) == m_id:
				continue
			var ft: Vector2i = occ_futs[mid_v2]
			if ft.x >= 0 and ft.y >= 0 and ft.x < PathLogic.GRID_W and ft.y < PathLogic.GRID_H:
				pf_occupied[ft.y * PathLogic.GRID_W + ft.x] = 1
		pf_occupied[from_tile.y * PathLogic.GRID_W + from_tile.x] = 1
		var hero_tile: Vector2i = occ_snap.get("hero", diablo_bridge.get_player_tile_pos()) if int(occ_snap.get("tick", -999)) == PathLogic.row_plan_tick(src) else diablo_bridge.get_player_tile_pos()
		if hero_tile.x >= 0 and hero_tile.y >= 0 and hero_tile.x < PathLogic.GRID_W and hero_tile.y < PathLogic.GRID_H:
			pf_occupied[hero_tile.y * PathLogic.GRID_W + hero_tile.x] = 1
		var pf_solid := PackedByteArray()
		pf_solid.resize(PathLogic.GRID_W * PathLogic.GRID_H)
		pf_solid.fill(0)
		var pf_can_open := PathLogic.can_open_door_type(int(row.get("type", -1)))
		if _has_active_objects:
			for o in diablo_bridge.get_active_objects():
				if not bool(o.get("solid", false)):
					continue
				if pf_can_open and str(o.get("category", "")) == "DOOR":
					continue
				var ot2 := Vector2i(int(o.get("tile_x", -1)), int(o.get("tile_y", -1)))
				if ot2.x >= 0 and ot2.y >= 0 and ot2.x < PathLogic.GRID_W and ot2.y < PathLogic.GRID_H:
					pf_solid[ot2.y * PathLogic.GRID_W + ot2.x] = 1
		# Plan-time-exact scope: judge the planner only when the sighting snapshot provably
		# equals the engine occupancy at the plan tick (tile-level replay proved that
		# otherwise a single flipped/missing monster tile changes the outcome):
		# - the sighting fetch is the first fetch after the plan tick (the engine tick
		#   counter increments at tick end, so its tick_now reads plan_tick + 1 - the
		#   end-of-plan-tick state, exactly what the changed-set condition below guards);
		# - no higher-id monster changed tile since the previous fetch (the engine
		#   processes monsters in id order within a tick, so later flips are not - and
		#   must not be - in the planner's snapshot);
		# - every monster tile near the route was fetched in the sighting fetch;
		# - no walking monster near the route has an unknown (zero anim progress) future.
		var pf_exact: bool = int(occ_snap.get("tick", -999)) == PathLogic.row_plan_tick(src) and int(occ_snap.get("fetch_tick", -998)) == PathLogic.row_plan_tick(src) + 1
		if pf_exact:
			for ch_v in occ_snap.get("changed", []):
				if int(ch_v) > m_id:
					pf_exact = false
					break
		if pf_exact:
			var ex0 := mini(from_tile.x, pf_dest.x) - 1
			var ex1 := maxi(from_tile.x, pf_dest.x) + 1
			var ey0 := mini(from_tile.y, pf_dest.y) - 1
			var ey1 := maxi(from_tile.y, pf_dest.y) + 1
			var fresh_snap: Dictionary = occ_snap.get("fresh", {})
			for mid_v3 in occ_tiles.keys():
				if int(mid_v3) == m_id:
					continue
				var mt: Vector2i = occ_tiles[mid_v3]
				if mt.x >= ex0 and mt.x <= ex1 and mt.y >= ey0 and mt.y <= ey1 and int(fresh_snap.get(mid_v3, -1)) != int(occ_snap.get("fetch_tick", -2)):
					pf_exact = false
					break
			if pf_exact:
				for uf_v in occ_snap.get("unkfut", []):
					var uf_tile: Variant = occ_tiles.get(int(uf_v))
					if uf_tile != null:
						var uft: Vector2i = uf_tile
						if uft.x >= ex0 and uft.x <= ex1 and uft.y >= ey0 and uft.y <= ey1:
							pf_exact = false
							break
		var replica: Dictionary = PathLogic.find_path_first_step(_step_solidity_grid, pf_solid, pf_occupied, from_tile, pf_dest)
		if pf_exact:
			var pf_found: bool = bool(replica["found"])
			var pf_first: Vector2i = replica["first"]
			var pf_match: bool = pf_found and pf_first == plan_dir
			var pf_sig_delta: Vector2i = pf_first if pf_found else plan_dir
			var pf_ok: bool = auth.record("pathfinding", {"plan_match": pf_match}, {"plan_match": true},
				PathLogic.signature_planmatch(pf_sig_delta, int(replica["length"])), {
					"monster_id": m_id,
					"from": str(from_tile),
					"goal": str(pf_dest),
					"plan_tick": PathLogic.row_plan_tick(src),
					"plan_dir": str(plan_dir),
					"replica_first": str(pf_first),
					"replica_found": pf_found,
					"replica_length": int(replica["length"]),
					"level": last_level_idx,
				})
			if not pf_ok:
				print("[PARITY] pathfinding planmatch MISMATCH replica=%s monster=%d from=%s goal=%s" % [replica, m_id, from_tile, pf_dest])
	_path_last_plan[m_id] = PathLogic.row_plan_tick(src)
	var ok: bool = auth.record("pathfinding", native_result, {"plan_match": true, "jitter": jitter},
		PathLogic.signature_plan(to_tile - from_tile, jitter), {
			"monster_id": m_id,
			"from": str(from_tile),
			"to": str(to_tile),
			"goal": str(PathLogic.row_target(row)),
			"goal_mode": PathLogic.row_goal(row),
			"plan_tick": PathLogic.row_plan_tick(src),
			"plan_age": PathLogic.row_plan_age(src),
			"plan_jitter": jitter,
			"level": last_level_idx,
		})
	if not ok:
		print("[PARITY] pathfinding MISMATCH native=%s monster=%d from=%s to=%s plan_dir=%s jitter=%s" % [native_result, m_id, from_tile, to_tile, plan_dir, jitter])


func update_monsters(delta: float, light_grid: PackedByteArray):
	if not diablo_bridge or not _has_monster_data:
		return

	var remake_dungeon := _remake_dungeon_layer_live() and not is_town_level()
	var monsters: Array = _monsters_near(delta) if remake_dungeon else diablo_bridge.get_active_monsters_data()
	var seen_ids: Dictionary = {}
	var remake_npcs: Array = []   # Town NPCs the Remake layer draws in 3D this frame
	# Remake dungeons (plan item 10): every monster goes to the layer's host, which draws the families it knows and
	# names them back (drawn_monster_ids); their 2D nodes are hidden below. The Hidden are passed while invisible too,
	# so their figures fade instead of popping.
	var remake_monsters: Array = []
	if remake_dungeon:
		var own: Array = _pact_state.get("bound", []) + [_pact_state.get("demon_id", -1)]
		for m in monsters:
			if int(m.get("id", -1)) < 0 or not bool(m.get("is_alive", true)):
				continue
			var mn: Node2D = monster_nodes.get(int(m["id"]), null)
			var w := RemakeProjection.hero_world(float(m.get("pos_x", 0.0)), float(m.get("pos_y", 0.0)))
			if mn != null and is_instance_valid(mn) and mn.position != Vector2.ZERO:
				var feet := mn.position - Vector2(0.0, 20.0)
				if feet.distance_to(RemakeProjection.world_to_view2d(w)) <= 200.0:   # else it jumped, or was off the screen
					w = RemakeProjection.view2d_to_ground(feet)   # the same smoothed feet as the 2D node
			var cell := clampi(int(m.get("pos_y", 0.0)), 0, 111) * 112 + clampi(int(m.get("pos_x", 0.0)), 0, 111)
			m["world"] = w     # the rest the host reads is the bridge's: type, dir, action, anim_frame, is_visible, mode, name
			m["dark"] = light_grid.size() >= 112 * 112 and light_grid[cell] >= 15
			m["covered"] = RemakeSilhouette.may_hide(Vector2i(cell % 112, cell / 112), _cover())
			m["own"] = int(m.get("type", -1)) == MT_GOLEM or own.has(int(m["id"]))
			remake_monsters.append(m)
		remake_dungeon_layer.update_monsters(delta, remake_monsters)
	# Plan item 88: a monster drawn in 3D, or one off the screen, only keeps its place here; its picture, light and
	# shadow would be worked out for a node nobody sees.
	var in_3d := _id_set(remake_dungeon_layer.drawn_monster_ids()) if remake_dungeon else {}
	_monster_left = _monsters_in_3d.keys().any(func(id): return not in_3d.has(id))
	_monsters_in_3d = in_3d
	var near := _near_rect()

	for m in monsters:
		var m_id = m.get("id", -1)
		var is_alive = m.get("is_alive", true)
		var is_visible = m.get("is_visible", true)
		# Combat mirror track (P3-2 slice 1): the HP in this already-fetched row is the pre-hit
		# value for the next drained event; a dead monster's id leaves the track (ids are reused).
		if m_id >= 0:
			if is_alive:
				if m.has("hp_raw"):
					_combat_state["hp_raw"][m_id] = int(m["hp_raw"])
				_track_monster_tile(m_id, m)
			else:
				(_combat_state["hp_raw"] as Dictionary).erase(m_id)
				_path_last_tile.erase(m_id)
				_path_last_plan.erase(m_id)
				_path_seen_plan.erase(m_id)
				_path_last_fetch_tick.erase(m_id)
				_path_plan_occ.erase(m_id)
				_pf_submitted.erase(m_id)
				_path_last_future.erase(m_id)
				_path_unknown_future.erase(m_id)
		if m_id < 0 or not is_alive or not is_visible:
			if monster_nodes.has(m_id) and is_instance_valid(monster_nodes[m_id]):
				monster_nodes[m_id].visible = false
			continue

		seen_ids[m_id] = true
		var is_new = not monster_nodes.has(m_id)
		var node = get_or_create_monster_node(m_id)

		var mx = m.get("pos_x", 0.0)
		var my = m.get("pos_y", 0.0)
		var dir = m.get("dir", 0)
		var anim_frame = m.get("anim_frame", -1)

		# Y-sort depth key = monster's feet (position.y), matching vanilla D1's depth ordering
		var target_pos = Vector2(float(mx - my) * 32.0, float(mx + my) * 16.0 + 20.0)
		if is_new or node.position == Vector2.ZERO or node.position.distance_to(target_pos) > 200.0:
			node.position = target_pos
		else:
			node.position = node.position.lerp(target_pos, 1.0 - exp(-18.0 * minf(delta, 0.1)))
		if remake_dungeon and (in_3d.has(m_id) or not near.has_point(node.position)):
			node.visible = false
			continue

		# Update monster sprite
		var m_sprite = node.get_node_or_null("Sprite") as Sprite2D
		if m_sprite:
			_remake_foot(m_sprite, RemakeProjection.view2d_to_ground(node.position - Vector2(0.0, 20.0)))
		var last_f = monster_last_frame.get(m_id, -999)
		var last_d = monster_last_dir.get(m_id, -999)
		var cur_tex: Texture2D = monster_textures.get(m_id, null)

		var m_name = str(m.get("name", ""))
		var m_mode = int(m.get("mode", 0))

		if _has_monster_sprite:
			if anim_frame != last_f or dir != last_d or cur_tex == null:
				monster_last_frame[m_id] = anim_frame
				monster_last_dir[m_id] = dir

				var anim_cache_key = "%s_%d_%d_%d_%d" % [m_name, m_mode, dir, anim_frame, int(m.get("type", -1))]
				if monster_anim_cache.has(anim_cache_key):
					cur_tex = monster_anim_cache[anim_cache_key]
				else:
					var m_img := _engine_image(diablo_bridge.get_monster_sprite_data(m_id))
					var m_tex: Texture2D = _char_raster_texture(m_img) if m_img != null else null
					monster_anim_cache[anim_cache_key] = m_tex
					if m_tex != null:
						cur_tex = m_tex

				monster_textures[m_id] = cur_tex
				if m_sprite and cur_tex:
					m_sprite.texture = cur_tex
					_use_material(m_sprite, char_lit_material)
					m_sprite.scale = Vector2(1.0, 1.0)
					m_sprite.offset = Vector2(0, -float(cur_tex.get_height()) * 0.5)

		# Milestone 2: Per-Tile Authentic Lighting on Monsters, Ground Shadows & Fog of War
		
		var m_tx = clamp(int(mx), 0, 111)
		var m_ty = clamp(int(my), 0, 111)
		var m_idx = m_ty * 112 + m_tx
		var is_town = (last_level_idx == 0)
		var m_shadow = node.get_node_or_null("Shadow") as Sprite2D
		var shadow_strength := 1.0   # Town: daylight, fully lit

		if is_town:
			# Town NPCs (Griswold, Pepin, Cain, Ogden, Gillian, Wirt, Farnham, Adria): full clean daylight
			if m_sprite:
				m_sprite.self_modulate = Color(1, 1, 1)
			node.visible = true
		elif light_grid.size() >= 112 * 112:
			var m_light = light_grid[m_idx]
			if m_light >= 15:
				node.visible = false
				continue
			if m_sprite:
				m_sprite.self_modulate = Color(1, 1, 1)
			# the shadow follows the light at the feet, like the sprite
			shadow_strength = lerpf(GROUND_SHADOW_ALPHA_DARK, 1.0, clampf(1.0 - float(m_light) / 14.5, 0.0, 1.0))
			node.visible = true
		else:
			node.visible = true
		_update_ground_shadow(m_shadow, m_sprite, shadow_strength)
		# Remake Town: this NPC lives in the 3D layer; hide its whole 2D node (sprite and ground disc together,
		# Rule #4 untouched) and hand the engine's position and facing to the layer.
		var npc_key := _remake_npc_key(m_name, _towner_ttype(m))
		if npc_key != "":
			node.visible = false
			remake_npcs.append({"id": m_id, "key": npc_key, "name": m_name, "world": RemakeProjection.hero_world(float(mx), float(my)), "dir": int(dir)})

	if _remake_layer_live() and is_town_level():
		remake_layer.update_npcs(delta, remake_npcs)
		if not remake_npcs.is_empty() and not _remake_built_with_towners and not remake_layer.building:
			# the NPCs arrived after the layer was built: rebuild once so doors and the well can find them.
			# A sliced build (plan item 2) is left to finish first: disposing mid-build would throw the
			# frames it already spent away and start over.
			_remake_built_with_towners = true
			remake_layer_grid_hash = 0
			pending_dungeon_rebuild = true

	# Hide monsters that are no longer active
	for m_id in monster_nodes:
		if not seen_ids.has(m_id):
			_monster_left = _monster_left or monster_nodes[m_id].visible
			monster_nodes[m_id].visible = false
	pact_marks.host_of = _shown_monster
	pact_marks.himself = _hero_figure
	pact_marks.update(_pact_state, monsters, delta)
	_flush_path_pending()
	_stage_fresh_submissions(monsters)


## P-1 staging shadow, fresher submission (measurement only, nothing consumed): on every
## fetch, for each pursuing monster in Stand mode (goal Normal/Move/Attack with a valid
## target), recompute the replica's next-plan first step from the freshest snapshot
## (current tiles + future tiles + hero, solid objects, firewall/lightning-wall missile
## tiles as the observable IsTileSafe projection) and stage it through the bridge queue
## when the (from, dir, goal) triple changed since the last submission for that monster.
## The engine validates + counts it at the next AiPlanWalk; FindPath still decides.
## The judged pf_exact planner record above is untouched by this (separate semantics).
func _stage_fresh_submissions(monsters: Array) -> void:
	if not _has_stage_plan or diablo_bridge == null:
		return
	if _step_solidity_grid.size() < PathLogic.GRID_W * PathLogic.GRID_H:
		return
	var occ := PackedByteArray()
	occ.resize(PathLogic.GRID_W * PathLogic.GRID_H)
	occ.fill(0)
	for mid_v in _path_last_tile.keys():
		var ot: Vector2i = _path_last_tile[mid_v]
		if ot.x >= 0 and ot.y >= 0 and ot.x < PathLogic.GRID_W and ot.y < PathLogic.GRID_H:
			occ[ot.y * PathLogic.GRID_W + ot.x] = 1
	for mid_v2 in _path_last_future.keys():
		var ft: Vector2i = _path_last_future[mid_v2]
		if ft.x >= 0 and ft.y >= 0 and ft.x < PathLogic.GRID_W and ft.y < PathLogic.GRID_H:
			occ[ft.y * PathLogic.GRID_W + ft.x] = 1
	var hero_tile: Vector2i = diablo_bridge.get_player_tile_pos()
	if hero_tile.x >= 0 and hero_tile.y >= 0 and hero_tile.x < PathLogic.GRID_W and hero_tile.y < PathLogic.GRID_H:
		occ[hero_tile.y * PathLogic.GRID_W + hero_tile.x] = 1
	var solid_all := PackedByteArray()
	solid_all.resize(PathLogic.GRID_W * PathLogic.GRID_H)
	solid_all.fill(0)
	var solid_no_doors := PackedByteArray()
	solid_no_doors.resize(PathLogic.GRID_W * PathLogic.GRID_H)
	solid_no_doors.fill(0)
	if _has_active_objects:
		for o in diablo_bridge.get_active_objects():
			if not bool(o.get("solid", false)):
				continue
			var ot2 := Vector2i(int(o.get("tile_x", -1)), int(o.get("tile_y", -1)))
			if ot2.x < 0 or ot2.y < 0 or ot2.x >= PathLogic.GRID_W or ot2.y >= PathLogic.GRID_H:
				continue
			solid_all[ot2.y * PathLogic.GRID_W + ot2.x] = 1
			if str(o.get("category", "")) != "DOOR":
				solid_no_doors[ot2.y * PathLogic.GRID_W + ot2.x] = 1
	if _has_active_missiles:
		# Observable IsTileSafe projection: FireWall (5) / LightningWall (58) missile tiles carry
		# the dFlags the engine's IsTileSafe rejects (per-monster fear by resistance is not
		# observable; immune monsters get a conservative dir - acceptance is unaffected).
		for ms in diablo_bridge.get_active_missiles():
			var mtype := int(ms.get("type", -1))
			if mtype != 5 and mtype != 58:
				continue
			var mt := Vector2i(int(ms.get("tile_x", -1)), int(ms.get("tile_y", -1)))
			if mt.x >= 0 and mt.y >= 0 and mt.x < PathLogic.GRID_W and mt.y < PathLogic.GRID_H:
				solid_all[mt.y * PathLogic.GRID_W + mt.x] = 1
				solid_no_doors[mt.y * PathLogic.GRID_W + mt.x] = 1
	for m in monsters:
		if not (m is Dictionary):
			continue
		var m_id := int(m.get("id", -1))
		if m_id < 0 or not bool(m.get("is_alive", true)) or bool(m.get("is_own", false)):
			continue
		var goal := int(m.get("goal", 0))
		if goal != 1 and goal != 4 and goal != 5:  # MonsterGoal Normal / Move / Attack
			continue
		if not PathLogic.row_has_target(m):
			continue
		# Next plan starts at the tile the monster will stand on: its current tile when
		# Stand, its future tile while walking (AiPlanWalk runs again after the walk ends,
		# so a walking monster's next-plan from-tile is its future tile).
		var from_tile: Vector2i
		if int(m.get("mode", -1)) == 0 and not bool(m.get("is_walking", false)):
			from_tile = PathLogic.row_tile(m)
		else:
			var fut_v: Variant = _path_last_future.get(m_id)
			if fut_v == null:
				continue
			from_tile = fut_v
		var dest := PathLogic.row_target(m)
		var solid_mask: PackedByteArray = solid_no_doors if PathLogic.can_open_door_type(int(m.get("type", -1))) else solid_all
		var rep: Dictionary = PathLogic.find_path_first_step(_step_solidity_grid, solid_mask, occ, from_tile, dest)
		if not bool(rep["found"]):
			continue
		var ndir: Vector2i = rep["first"]
		var triple := [from_tile, ndir, dest]
		if _pf_submitted.get(m_id) == triple:
			continue
		_pf_submitted[m_id] = triple
		diablo_bridge.stage_plan_step(m_id, from_tile.x, from_tile.y, ndir.x, ndir.y, int(m.get("tick_now", -1)), dest.x, dest.y)

func get_or_create_monster_node(m_id: int) -> Node2D:
	if monster_nodes.has(m_id) and is_instance_valid(monster_nodes[m_id]):
		return monster_nodes[m_id]

	var m_root = Node2D.new()
	m_root.name = "Monster_%d" % m_id
	m_root.z_index = 0
	world_root.add_child(m_root)

	m_root.add_child(_new_ground_shadow("Shadow"))

	var spr = Sprite2D.new()
	spr.name = "Sprite"
	spr.centered = true
	if char_lit_material:
		spr.material = char_lit_material
	m_root.add_child(spr)

	monster_nodes[m_id] = m_root
	return m_root

# Lights of the 2D world. In the Definitive look nearly everything is 3D and lit by its layer: they are worked out only while a
# sprite of the original stands on the screen (plan item 99).
func update_torches(light_grid: PackedByteArray, player_pos: Dictionary):
	if not diablo_bridge or not _has_active_lights:
		return
	if _remake_depth_cut_live() and not _sprites_shown:
		for pl: PointLight2D in torch_lights:
			pl.visible = false
		return

	var lights = diablo_bridge.get_active_lights()
	var needed = lights.size()

	# Expand torch light pool if needed
	while torch_lights.size() < needed:
		var pl = PointLight2D.new()
		pl.texture = shared_radial_light_texture if shared_radial_light_texture else create_radial_light_texture(512)
		pl.texture_scale = 1.4
		pl.shadow_enabled = false
		world_root.add_child(pl)
		torch_lights.append(pl)

	
	var p_pos = player_pos
	var p_tx = float(p_pos.get("pos_x", 25.0))
	var p_ty = float(p_pos.get("pos_y", 25.0))
	var is_town = (last_level_idx == 0)

	var active_spell_lights = 0
	var spell_missiles_fetched = false
	# Index 0 is the hero torch; environmental lights are 1..N
	for i in range(torch_lights.size()):
		var pl: PointLight2D = torch_lights[i]
		if i < lights.size() and i > 0: # Environmental lights (wall torches, fireballs)
			var info = lights[i]
			var l_type = info.get("type", 1)
			var tx = float(info.get("tile_x", 0))
			var ty = float(info.get("tile_y", 0))
			var t_idx = clamp(int(ty), 0, 111) * 112 + clamp(int(tx), 0, 111)

			var is_torch_lit = true
			if not is_town and light_grid.size() >= 112 * 112:
				if light_grid[t_idx] >= 15:
					is_torch_lit = false

			var p_dist = Vector2(tx, ty).distance_to(Vector2(p_tx, p_ty))
			if not is_torch_lit or p_dist > 22.0:
				pl.visible = false
				continue

			if l_type == 2:
				if active_spell_lights >= 4:
					pl.visible = false
					continue
				if not spell_missiles_fetched:
					_cached_spell_missiles = diablo_bridge.get_active_missiles() if _has_active_missiles else []
					spell_missiles_fetched = true
				active_spell_lights += 1

			var l_pos = Vector2((tx - ty) * 32.0, (tx + ty) * 16.0 - 10.0)
			pl.position = l_pos
			pl.visible = true

			var phase = float(i) * 1.83
			var t_flicker = 1.0 + 0.10 * sin(time_accum * 13.1 + phase) * cos(time_accum * 7.9 + phase * 2.0)
			var rad = float(info.get("radius", 6))

			if l_type == 1: # Wall torch / brazier
				var hdr_torch_energy = [0.80, 1.00, 1.25, 1.50][current_hdr_level]
				pl.color = Color(1.0, 0.72 + float(current_hdr_level) * 0.04, 0.35 + float(current_hdr_level) * 0.05)
				pl.energy = hdr_torch_energy * t_flicker
				pl.texture_scale = clampf(rad * (0.20 + float(current_hdr_level) * 0.03), 1.0, 1.9)
			elif l_type == 2: # Spell / missile (element-aware light color)
				var hdr_missile_energy = [1.00, 1.30, 1.65, 1.95][current_hdr_level]
				pl.color = _match_spell_light_color(tx, ty)
				pl.energy = hdr_missile_energy * t_flicker
				pl.texture_scale = clampf(rad * (0.24 + float(current_hdr_level) * 0.03), 1.2, 2.2)
			else:
				pl.color = Color(0.95, 0.70, 0.40)
				pl.energy = 0.70
				pl.texture_scale = 1.3
		else:
			pl.visible = false

# Real-time Door & Interactive Tile Synchronization (Opens/Closes doors smoothly on screen)
# spec_grid: the special grid of this frame, when the caller already fetched it (update_objects() fetches it once
# per frame for all doors; it was fetched here per call, five calls per door per frame: T-6).
# The engine's map as this view last saw it. A lever, a book or a quest changes it while the hero stands there, and nothing says so: until
# 0.2.4 the rooms that Arkaine's three stones open stayed shut in both looks until the look was changed (plan item 118). Doors near the
# hero are followed at once by update_objects(); here they only bring their cells up to date.
const MAP_WATCH_S := 0.5
var _map_seen := PackedInt32Array()
var _map_clock := 0.0

func _watch_map(delta: float) -> void:
	_map_clock += delta
	if _map_clock < MAP_WATCH_S or not _has_dungeon_grid or pending_dungeon_rebuild or pending_secondary_rebuild:
		return
	_map_clock = 0.0
	var grid: PackedInt32Array = diablo_bridge.get_dungeon_grid()
	if grid.size() < 112 * 112 or grid.size() != _map_seen.size() or grid == _map_seen:
		return
	var before := _map_seen
	_map_seen = grid
	last_dungeon_hash = hash(grid)
	_cover_map = PackedByteArray()
	var special: PackedInt32Array = diablo_bridge.get_dungeon_special_grid() if _has_special_grid else PackedInt32Array()
	for i in grid.size():
		if before[i] != grid[i]:
			_sync_door_tile_if_changed(i % 112, i / 112, special)
	var doors := remake_door_cells(diablo_bridge.get_active_objects() if _has_active_objects else [])
	if _has_solidity_grid and remake_map_changed(before, grid, doors):
		var solidity: PackedByteArray = diablo_bridge.get_dungeon_solidity_grid()
		_sync_remake_layer(grid, solidity)
		_sync_remake_dungeon_layer(grid, solidity)

# The special pieces as this view last saw them. A door that opens gets its arch, and after a load the grid can come late: only the
# cells that changed are brought up to date (until 0.2.6 the whole level was built anew for each door of the Cathedral).
var _special_seen := PackedInt32Array()

func _watch_specials() -> void:
	var special: PackedInt32Array = diablo_bridge.get_dungeon_special_grid()
	if special.size() < 112 * 112 or special == _special_seen:
		return
	var before := _special_seen
	_special_seen = special
	last_special_hash = hash(special)
	for i in special.size():
		if (before[i] if i < before.size() else 0) != special[i]:
			_sync_door_tile_if_changed(i % 112, i / 112, special)

func _sync_door_tile_if_changed(x: int, y: int, spec_grid: PackedInt32Array = PackedInt32Array()):
	if x < 0 or x >= 112 or y < 0 or y >= 112 or not diablo_bridge:
		return
	var pos_key = Vector2i(x, y)
	var idx = y * 112 + x
	var cur_pid = diablo_bridge.get_dungeon_tile(x, y) if _has_dungeon_tile else -1
	if cur_pid < 0:
		return

	var old_pid = tile_piece_ids.get(pos_key, -1)
	if spec_grid.is_empty() and _has_special_grid:
		spec_grid = diablo_bridge.get_dungeon_special_grid()
	var cur_spec = spec_grid[idx] if (idx < spec_grid.size()) else 0
	var old_spec = tile_special_ids.get(pos_key, 0)

	if cur_pid == old_pid and cur_spec == old_spec:
		return
	_tile_pass_valid = false   # a sprite was swapped or added: the next tile pass sets its visibility and fade

	tile_piece_ids[pos_key] = cur_pid
	tile_special_ids[pos_key] = cur_spec

	var tile_pos = Vector2(float(x - y) * 32.0, float(x + y) * 16.0 + 16.0)
	var tex: Texture2D = get_piece_texture(cur_pid)
	if tex != null:
		var tw = tex.get_width()
		var th = tex.get_height()
		var scale_factor = 64.0 / float(tw)
		var floor_h = int(round(float(tw) * 0.5))
		var is_wall = (th > floor_h)

		var spr: Sprite2D = null
		if is_wall:
			if tile_sprites.has(pos_key):
				var old_s = tile_sprites[pos_key]
				if is_instance_valid(old_s):
					old_s.queue_free()
				tile_sprites.erase(pos_key)
			spr = wall_sprites.get(pos_key, null)
		else:
			if wall_sprites.has(pos_key):
				var old_s = wall_sprites[pos_key]
				if is_instance_valid(old_s):
					old_s.queue_free()
				wall_sprites.erase(pos_key)
			spr = tile_sprites.get(pos_key, null)

		if spr == null or not is_instance_valid(spr):
			spr = Sprite2D.new()
			spr.material = dungeon_tile_material
			spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
			spr.centered = false
			spr.position = tile_pos
			spr.self_modulate = Color(1.0, 1.0, 1.0)
			spr.z_index = 0 if is_wall else -2
			if is_wall:
				world_root.add_child(spr)
				wall_sprites[pos_key] = spr
			else:
				floor_root.add_child(spr)
				tile_sprites[pos_key] = spr

		spr.texture = tex
		spr.texture_filter = _tile_filter()
		spr.scale = Vector2(scale_factor, scale_factor)
		spr.offset = Vector2(-float(tw) * 0.5, -float(th))
		# Plan item 59: a door opening swaps its doorway piece; under a live Remake layer the new sprite stays hidden
		# (the tile pass hides only sprites it showed itself, so this one drew the old door and doorway in white-grey
		# over the 3D door)
		spr.visible = not _remake_draws_tiles()

	# Update special cel archway if present
	if cur_spec > 0 and has_special_pieces():
		var arch_tex = get_special_texture(cur_spec)
		if arch_tex != null:
			var arch_spr = special_sprites.get(pos_key, null)
			if arch_spr == null or not is_instance_valid(arch_spr):
				arch_spr = Sprite2D.new()
				arch_spr.material = dungeon_tile_material
				arch_spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
				arch_spr.centered = false
				arch_spr.position = tile_pos
				arch_spr.self_modulate = Color(1.0, 1.0, 1.0)
				arch_spr.z_index = 0
				world_root.add_child(arch_spr)
				special_sprites[pos_key] = arch_spr
			arch_spr.texture = arch_tex
			arch_spr.texture_filter = _tile_filter()
			var atw = arch_tex.get_width()
			var ath = arch_tex.get_height()
			var a_scale = 64.0 / float(atw)
			arch_spr.scale = Vector2(a_scale, a_scale)
			arch_spr.offset = Vector2(-float(atw) * 0.5, -float(ath))
			arch_spr.visible = not _remake_draws_tiles()   # plan item 59
	else:
		if special_sprites.has(pos_key):
			var old_arch = special_sprites[pos_key]
			if is_instance_valid(old_arch):
				old_arch.queue_free()
			special_sprites.erase(pos_key)

# Milestone 4: Dungeon Objects (Animated Torches, Barrels, Chests, Shrines)
func update_objects(light_grid: PackedByteArray, player_pos: Dictionary):
	if not diablo_bridge or not _has_active_objects:
		return

	var objects: Array = diablo_bridge.get_active_objects()
	var seen_ids: Dictionary = {}
	var has_light = (light_grid.size() >= 112 * 112)
	var door_spec_grid := PackedInt32Array()   # fetched at the first door that syncs, shared by every door this frame

	# Camera-visible tile window around the hero, using the same math as update_lighting_and_transparency().
	# Without this cull every door/chest/barrel/arches anywhere in the level renders on screen.
	var p_pos = player_pos
	var ppx = float(p_pos.get("pos_x", 25.0))
	var ppy = float(p_pos.get("pos_y", 25.0))
	var cam_z = camera.zoom.x if camera else 1.0
	var rad_x = int(clamp(60.0 / cam_z, 44.0, 80.0))
	var rad_y = int(clamp(50.0 / cam_z, 36.0, 70.0))
	var min_x = int(clamp(int(ppx) - rad_x, 0, 111))
	var max_x = int(clamp(int(ppx) + rad_x, 0, 111))
	var min_y = int(clamp(int(ppy) - rad_y, 0, 111))
	var max_y = int(clamp(int(ppy) + rad_y, 0, 111))

	var in_3d := _id_set(_update_remake_objects(objects)) if _remake_dungeon_layer_live() else {}
	for o_id in object_sprites:
		if in_3d.has(o_id):
			object_sprites[o_id].visible = false

	for obj in objects:
		var o_id = obj.get("id", -1)
		if o_id < 0 or in_3d.has(o_id):   # drawn in 3D: nothing to work out for its sprite (plan item 88)
			continue
		seen_ids[o_id] = true

		var tx = obj.get("tile_x", 0)
		var ty = obj.get("tile_y", 0)

		# Cull anything outside the visible tile window (doors, chests, barrels, arches...).
		if tx < min_x or tx > max_x or ty < min_y or ty > max_y:
			var old_spr = object_sprites.get(o_id, null)
			if old_spr:
				old_spr.visible = false
			continue

		seen_ids[o_id] = true
		var o_type = obj.get("type", 0)
		var anim_frame = obj.get("anim_frame", 1)
		var pre_flag = obj.get("pre_flag", false)

		var spr: Sprite2D = object_sprites.get(o_id, null)
		if spr == null:
			spr = Sprite2D.new()
			spr.name = "Object_%d" % o_id
			spr.centered = false
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			world_root.add_child(spr)
			object_sprites[o_id] = spr

		# Y-sort depth key = object's bottom vertex (position.y), matching vanilla D1's depth ordering
		var tile_pos = Vector2(float(tx - ty) * 32.0, float(tx + ty) * 16.0 + (19.0 if not pre_flag else 16.0))
		spr.position = tile_pos
		spr.z_index = 0
		_remake_foot(spr, RemakeProjection.hero_world(float(tx), float(ty)))

		# The engine's picture, kept by (graphic, type, frame)
		var graphic = str(obj.get("graphic", ""))
		var cache_key = "%s_%d_%d" % [graphic if graphic != "" else str(o_type), o_type, anim_frame]
		var tex: Texture2D = object_textures.get(cache_key, null)
		if tex == null and _has_object_sprite:
			var img := _engine_image(diablo_bridge.get_object_sprite_data(o_id))
			if img != null:
				tex = ImageTexture.create_from_image(img)
				object_textures[cache_key] = tex

		if tex:
			spr.texture = tex
			_use_material(spr, _remake_plain_sprite_material())
			spr.offset = Vector2(-float(tex.get_width()) * 0.5, -float(tex.get_height()) - (2.0 if not pre_flag else 0.0))

		# Authentic per-tile lighting (Objects in Diablo 1 are NEVER transparent!)
		spr.modulate.a = 1.0

		var tile_idx = clamp(ty, 0, 111) * 112 + clamp(tx, 0, 111)
		var category = str(obj.get("category", ""))
		var is_door = (category == "DOOR") or (o_type in [1, 2, 42, 43, 74, 75, 83, 84])
		if is_door:
			# R-9: while the Remake crypt lives it draws and animates this door (the layer keys door_leaves on
			# the engine door object's cell); the engine sprite would cover it. No Remake door at the cell
			# (layer dead or the type unknown to it): keep the engine sprite - a door must never go invisible.
			if _remake_dungeon_layer_live() and remake_dungeon_layer.door_leaves.has(Vector2i(tx, ty)):
				spr.visible = false
				continue
			if door_spec_grid.is_empty() and _has_special_grid:
				door_spec_grid = diablo_bridge.get_dungeon_special_grid()
			_sync_door_tile_if_changed(tx, ty, door_spec_grid)
			_sync_door_tile_if_changed(tx + 1, ty, door_spec_grid)
			_sync_door_tile_if_changed(tx - 1, ty, door_spec_grid)
			_sync_door_tile_if_changed(tx, ty + 1, door_spec_grid)
			_sync_door_tile_if_changed(tx, ty - 1, door_spec_grid)
			if tex == null:
				spr.visible = false
				continue

		var is_flame = (category == "TORCH") or (o_type in [0, 3, 8, 9, 10, 44, 45, 46, 47, 49, 85, 95])
		var is_sarc = (category == "SARCOPHAGUS") or (o_type in [48, 96])
		var is_town = (last_level_idx == 0)

		var flame_mod = Color(1.0, 0.96, 0.92)
		if current_hdr_level == 1:
			flame_mod = Color(1.4, 1.1, 0.7)
		elif current_hdr_level == 2:
			flame_mod = Color(1.8, 1.45, 0.95)
		elif current_hdr_level == 3:
			flame_mod = Color(2.1, 1.65, 1.1)

		if is_town:
			if is_flame:
				spr.self_modulate = flame_mod
			else:
				spr.self_modulate = floor_light_color(0, true)
			spr.visible = true
		elif has_light:
			var light_val = light_grid[tile_idx]
			if is_door:
				# Doors sit in doorways between rooms: check adjacent floor tiles to see if doorway is illuminated
				if tx > 0 and light_grid[tile_idx - 1] < light_val:
					light_val = light_grid[tile_idx - 1]
				if tx < 111 and light_grid[tile_idx + 1] < light_val:
					light_val = light_grid[tile_idx + 1]
				if ty > 0 and light_grid[tile_idx - 112] < light_val:
					light_val = light_grid[tile_idx - 112]
				if ty < 111 and light_grid[tile_idx + 112] < light_val:
					light_val = light_grid[tile_idx + 112]
			elif is_sarc:
				# Sarcophagi are 2-tile objects occupying (tx, ty) and (tx, ty - 1)
				if ty > 0 and light_grid[tile_idx - 112] < light_val:
					light_val = light_grid[tile_idx - 112]

			if is_flame:
				spr.self_modulate = flame_mod
			else:
				# The floor's colour for this cell (doors: darkest neighbour; sarcophagi: both cells).
				spr.self_modulate = floor_light_color(light_val, false)
			spr.visible = true
		else:
			if is_flame:
				spr.self_modulate = flame_mod
			else:
				spr.self_modulate = Color(1.0, 1.0, 1.0)
			spr.visible = true

	for o_id in object_sprites:
		if not seen_ids.has(o_id):
			object_sprites[o_id].visible = false

# Remake Cathedral (Task 13): the layer draws these objects in 3D; returns their ids. The view shows every other
# object's sprite each frame, so they come back by themselves when the layer goes away.
func _update_remake_objects(objects: Array) -> PackedInt32Array:
	if _remake_dungeon_layer_live():
		# Plan item 47: a door the piece layer was built without (the object list was short at level entry) -> one rebuild
		if not _remake_piece_grid.is_empty() and not remake_dungeon_layer.building and _remake_door_rebuilt_level != _remake_dungeon_level \
				and remake_doors_missing(_remake_door_cells, remake_door_cells(objects)):
			var lvl := _remake_dungeon_level
			print("[Remake] door objects arrived after the layer build (%d -> %d): rebuilding" % [_remake_door_cells.size(), remake_door_cells(objects).size()])
			var g := _remake_piece_grid
			var so := _remake_piece_solidity
			_dispose_remake_dungeon_layer()
			_sync_remake_dungeon_layer(g, so)
			_remake_door_rebuilt_level = lvl   # after the disposes, which forget it: once per level entry
			return PackedInt32Array()
		# Plan item 47 (Cathedral, doors from the tiles): a door object with no leaf under it means the layer may have
		# been built from a grid read before the level was final. Re-read the grid at most once a second; the
		# Cathedral sync rebuilds when the fresh grid adds door edges (remake_added_door_edges) and does nothing when
		# the grid is the one the layer was built from.
		if _remake_piece_grid.is_empty() and not remake_dungeon_layer.building and _has_dungeon_grid and _has_solidity_grid \
				and Time.get_ticks_msec() >= _remake_door_check_ms \
				and remake_doors_without_leaf(remake_door_cells(objects), remake_dungeon_layer.door_leaves):
			_remake_door_check_ms = Time.get_ticks_msec() + 1000
			var fresh: PackedInt32Array = diablo_bridge.get_dungeon_grid()
			if fresh.size() >= 112 * 112 and hash(fresh) != _remake_dungeon_grid_hash:
				_sync_remake_dungeon_layer(fresh, diablo_bridge.get_dungeon_solidity_grid())
				if not _remake_dungeon_layer_live() or remake_dungeon_layer.building:
					return PackedInt32Array()
		remake_dungeon_layer.update_objects(objects, _cover())
		return remake_dungeon_layer.drawn_object_ids()
	return PackedInt32Array()

# The checkpoint of the level (plan item 155): in the Definitive Edition a stone of its own in the 3D layer; in Legacy a circle of
# Lazarus' from the player's own MPQ, the one without a star, its red turned to blue by the core when the hero has woken it.
var _has_checkpoint := false
var _checkpoint_sprite: Sprite2D = null
func update_checkpoint(delta: float, light_grid: PackedByteArray) -> void:
	if not _has_checkpoint:
		return
	var there: Dictionary = diablo_bridge.get_checkpoint()
	var layer = _remake_item_layer()
	if layer != null:
		layer.update_checkpoint(there, _cover() if layer == remake_dungeon_layer else PackedByteArray(), delta)
	if there.is_empty() or layer != null or _remake_dungeon_layer_live() or _remake_town_active():
		if _checkpoint_sprite != null:
			_checkpoint_sprite.visible = false
		return
	if _checkpoint_sprite == null:
		_checkpoint_sprite = Sprite2D.new()
		_checkpoint_sprite.name = "Checkpoint"
		_checkpoint_sprite.centered = false
		_checkpoint_sprite.z_index = -2      # on the floor, under all that stands and lies there
		world_root.add_child(_checkpoint_sprite)
	var awake: bool = there["active"]
	var key := "checkpoint_%s" % awake
	if not object_textures.has(key):
		var img := _engine_image(diablo_bridge.get_checkpoint_picture(awake))
		if img == null:
			return
		object_textures[key] = ImageTexture.create_from_image(img)
	var tex: Texture2D = object_textures[key]
	var cell: Vector2i = there["cell"]
	_checkpoint_sprite.texture = tex
	_checkpoint_sprite.position = Vector2(float(cell.x - cell.y) * 32.0, float(cell.x + cell.y) * 16.0 + 16.0)
	_checkpoint_sprite.offset = Vector2(-float(tex.get_width()) * 0.5, -float(tex.get_height()))
	var i := cell.y * 112 + cell.x
	var floor_here := floor_light_color(light_grid[i] if i < light_grid.size() else 0, is_town_level())
	_checkpoint_sprite.self_modulate = floor_here.lerp(Color.WHITE, 0.6) * 1.25 if awake and floor_here.get_luminance() > 0.06 else floor_here
	_checkpoint_sprite.visible = true

# Milestone 4: Ground Items & Loot with Authentic Labels
func update_ground_items(light_grid: PackedByteArray):
	if not diablo_bridge or not _has_active_items or world_root == null:
		return

	var items: Array = diablo_bridge.get_active_items()
	var seen_ids: Dictionary = {}
	var has_light = (light_grid.size() >= 112 * 112)
	# Plan items 74, 93: a live Definitive layer draws the floor items in 3D; their 2D sprites hide, labels and beams stay.
	var item_layer = _remake_item_layer()
	var remake_items: Array = []

	for item in items:
		var i_id = item.get("id", -1)
		if i_id < 0:
			continue
		seen_ids[i_id] = true

		var tx = item.get("tile_x", 0)
		var ty = item.get("tile_y", 0)
		var quality = item.get("quality", 0)
		var iname = item.get("name", "")

		var node: Node2D = item_nodes.get(i_id, null)
		if node == null:
			node = Node2D.new()
			node.name = "GroundItem_%d" % i_id
			node.z_index = 0 # Y-sorted dungeon entity
			world_root.add_child(node)

			var spr = Sprite2D.new()
			spr.name = "Sprite"
			spr.centered = false
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			node.add_child(spr)

			# Authentic Diablo loot name label
			var lbl = Label.new()
			lbl.name = "Label"
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.add_theme_font_override("font", FONT_UI)
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.z_as_relative = false
			lbl.z_index = 20
			if names_on != null:
				names_on.take(lbl)
				node.set_meta(&"label", lbl)
			else:
				node.add_child(lbl)

			item_nodes[i_id] = node

		var is_item_lit = true
		if has_light and last_level_idx != 0:
			var i_tile_idx = clamp(ty, 0, 111) * 112 + clamp(tx, 0, 111)
			if light_grid[i_tile_idx] >= 15:
				is_item_lit = false
		node.visible = is_item_lit
		var tile_pos = Vector2(float(tx - ty) * 32.0, float(tx + ty) * 16.0 + 16.0)
		node.position = tile_pos

		var spr = node.get_node_or_null("Sprite") as Sprite2D
		var curs_id = item.get("curs_id", 0)
		var in_3d: bool = item_layer != null and item_layer.draws_item(int(curs_id))
		var gold_3d := in_3d and RemakeGoldPile.tier_for_curs(int(curs_id)) >= 0
		if item_layer != null:   # also what is not built yet: the layer asks for it
			remake_items.append({"id": int(i_id), "curs_id": int(curs_id), "tile_x": int(tx), "tile_y": int(ty), "anim_frame": int(item.get("anim_frame", 0))})
		if spr:
			spr.visible = not in_3d
			_remake_foot(spr, RemakeProjection.hero_world(float(tx), float(ty)))
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if current_upscaler_mode != 4 else CanvasItem.TEXTURE_FILTER_NEAREST

		var anim_frame = item.get("anim_frame", 0)
		var cache_key = "%d_%d" % [curs_id, anim_frame]
		var tex: Texture2D = item_textures.get(cache_key, null)
		if tex == null and _has_ground_item_sprite:
			var img := _engine_image(diablo_bridge.get_ground_item_sprite_data(i_id))
			if img != null:
				var frame_px := img.get_size()
				var used_rect := img.get_used_rect()
				if used_rect.size.x > 0 and used_rect.size.y > 0:
					img = img.get_region(used_rect)
				else:
					used_rect = Rect2i(Vector2i.ZERO, frame_px)
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
				# Plan item 78: the crop's place in the engine frame, so the sprite stands where DrawItem draws it.
				tex.set_meta(&"d1_frame_size", Vector2(frame_px))
				tex.set_meta(&"d1_used_rect", Rect2(used_rect))
				item_textures[cache_key] = tex

		# Plan item 78: the engine frame's bottom edge on the cell's south vertex (this node), centred on the cell,
		# as DrawItem() draws it. The picture is cropped to the art and carries the crop as metas.
		var item_frame_world := Vector2.ZERO
		var item_used_world := Rect2()
		if tex and spr:
			spr.texture = tex
			spr.centered = false
			spr.position = Vector2.ZERO
			_use_material(spr, entity_hd_material)
			var tex_size := Vector2(tex.get_width(), tex.get_height())
			var frame_size: Vector2 = tex.get_meta(&"d1_frame_size", tex_size)
			var used: Rect2 = tex.get_meta(&"d1_used_rect", Rect2(Vector2.ZERO, tex_size))
			spr.offset = FloorItemPlacement.sprite_offset(frame_size, used)
			item_frame_world = frame_size
			item_used_world = used

		# Lighting & Fog of War
		var tile_idx = clamp(ty, 0, 111) * 112 + clamp(tx, 0, 111)
		var is_town = (last_level_idx == 0)
		if spr:
			if is_town:
				spr.self_modulate = floor_light_color(0, true)
				node.visible = true
			elif has_light:
				spr.self_modulate = floor_light_color(light_grid[tile_idx], false)
				node.visible = true
			else:
				node.visible = true

		# Diablo IV Style Loot Beam (Magic & Unique/Legendary)
		var beam_node = node.get_node_or_null("LootBeam")
		if quality >= 1:
			if beam_node == null:
				beam_node = Node2D.new()
				beam_node.name = "LootBeam"
				beam_node.z_as_relative = false
				beam_node.z_index = 10 # Above floor and item sprite, below label
				node.add_child(beam_node)

				if loot_beam_material == null:
					loot_beam_material = CanvasItemMaterial.new()
					loot_beam_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

				# 1. Ground flare disc on the floor
				var flare = Sprite2D.new()
				flare.name = "GroundFlare"
				flare.texture = TEX_LOOT_FLARE
				flare.centered = true
				flare.material = loot_beam_material
				beam_node.add_child(flare)

				# 2. Vertical luminous light pillar (64x256)
				var pillar = Sprite2D.new()
				pillar.name = "Pillar"
				pillar.texture = TEX_LOOT_BEAM
				pillar.centered = false
				pillar.offset = Vector2(-32, -256) # Bottom-centered on origin
				pillar.material = loot_beam_material
				beam_node.add_child(pillar)

				# 3. Rising luminous sparks / motes
				var particles = CPUParticles2D.new()
				particles.name = "Particles"
				particles.material = loot_beam_material
				particles.amount = 14
				particles.lifetime = 1.3
				particles.preprocess = 0.5
				particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
				particles.emission_rect_extents = Vector2(8, 2)
				particles.direction = Vector2(0, -1)
				particles.spread = 4.0
				particles.gravity = Vector2(0, -18)
				particles.initial_velocity_min = 40.0
				particles.initial_velocity_max = 85.0
				particles.scale_amount_min = 1.5
				particles.scale_amount_max = 3.0
				beam_node.add_child(particles)

				# Breathing pulse animations
				var tw = beam_node.create_tween().set_loops()
				tw.tween_property(pillar, "scale", Vector2(0.85, 0.95), 0.9).set_trans(Tween.TRANS_SINE)
				tw.parallel().tween_property(pillar, "modulate:a", 0.70, 0.9).set_trans(Tween.TRANS_SINE)
				tw.tween_property(pillar, "scale", Vector2(1.05, 1.0), 0.9).set_trans(Tween.TRANS_SINE)
				tw.parallel().tween_property(pillar, "modulate:a", 0.95, 0.9).set_trans(Tween.TRANS_SINE)

				var tw_f = flare.create_tween().set_loops()
				tw_f.tween_property(flare, "scale", Vector2(1.3, 1.3), 1.1).set_trans(Tween.TRANS_SINE)
				tw_f.tween_property(flare, "scale", Vector2(0.9, 0.9), 1.1).set_trans(Tween.TRANS_SINE)

			# out of the item's middle, where it is picked up; not at this node, the cell's lower corner (plan item 164)
			if in_3d:
				beam_node.position = Vector2(0.0, -16.0) + RemakeItemHost.middle(int(curs_id))
			elif item_frame_world.y > 0.0:
				beam_node.position = FloorItemPlacement.middle(item_frame_world, item_used_world)

			# Color modulate based on quality with HDR boost
			var hdr_loot_mult = [1.0, 1.6, 2.4, 3.4][current_hdr_level]
			var base_beam = COLOR_MAGIC if quality == 1 else COLOR_UNIQUE
			var beam_col = Color(base_beam.r * hdr_loot_mult, base_beam.g * hdr_loot_mult, base_beam.b * hdr_loot_mult, base_beam.a)
			var flare_sprite = beam_node.get_node_or_null("GroundFlare") as Sprite2D
			var pillar_sprite = beam_node.get_node_or_null("Pillar") as Sprite2D
			var parts = beam_node.get_node_or_null("Particles") as CPUParticles2D
			if flare_sprite:
				flare_sprite.self_modulate = beam_col
			if pillar_sprite:
				pillar_sprite.self_modulate = beam_col
			if parts:
				parts.color = beam_col
				parts.emitting = true
			beam_node.visible = true
		else:
			if beam_node != null:
				beam_node.visible = false
				var parts = beam_node.get_node_or_null("Particles") as CPUParticles2D
				if parts:
					parts.emitting = false

		# Style in screen pixels. Camera zoom only affects placement and world-to-screen conversion.
		var lbl := item_label(node)
		if lbl and iname != "":
			var z: float = camera.zoom.x if camera else 1.0
			var style_key := "%s|%d|%.3f" % [iname, quality, item_label_scale]
			if lbl.get_meta(&"style_key", "") != style_key:
				lbl.set_meta(&"style_key", style_key)
				_style_item_label(lbl, iname, quality, z)
			var sz = lbl.get_combined_minimum_size()   # screen pixels
			lbl.size = sz

			# Anchor the label directly above the floor diamond and ground item sprite (matching DevilutionX)
			# A 3D gold pile stands on the cell centre, 16 px above this node (the cell's south vertex), and is about
			# 10 px tall: the label clears it (item_h / 2 = 16 + 10).
			# Otherwise (plan item 78) plan item 79: a few px above the visible art's top, centred on the art.
			var local := Vector2(-sz.x * 0.5 / z, -26.0 - sz.y / z - FloorItemPlacement.LABEL_GAP) if gold_3d else Vector2(-sz.x * 0.5 / z, -8.0 - sz.y / z - 4.0)
			if not gold_3d and item_frame_world.y > 0.0:
				var anchor := FloorItemPlacement.label_anchor(item_frame_world, item_used_world)
				local = Vector2(anchor.x - sz.x * 0.5 / z, anchor.y - sz.y / z)
			lbl.set_meta(&"at", local)
			lbl.z_as_relative = false
			lbl.z_index = 20
			var show_labels = diablo_bridge.is_item_label_highlight_enabled() if diablo_bridge.has_method("is_item_label_highlight_enabled") else true
			lbl.visible = show_labels

	if item_layer != null:
		item_layer.update_items(remake_items, _cover() if item_layer == remake_dungeon_layer else PackedByteArray())

	for i_id in item_nodes:
		if not seen_ids.has(i_id):
			item_nodes[i_id].visible = false

## The name of a thing on the floor, wherever it is drawn (names_on).
static func item_label(node: Node2D) -> Label:
	return node.get_meta(&"label") if node.has_meta(&"label") else node.get_node_or_null(^"Label") as Label

# A label's corner on a whole pixel of the screen, wherever the camera has gone; on a phone also out from under the
# touch controls (`label_room`), the townsmen's names too, and there the names in nobody's way keep their places before the others get theirs.
func _snap_item_labels() -> void:
	var z: float = camera.zoom.x if camera else 1.0
	var half := get_viewport().get_visible_rect().size * 0.5
	var covered: Array[Node2D] = []
	var people := []         # townsmen whose names are covered; the Town layer has put them over the heads in this frame
	if label_room != null:
		label_room.start()
		if _remake_layer_live() and not remake_layer.building:
			people = remake_layer.name_places().filter(func(p: Array) -> bool: return not label_room.stays(p[1]))
	for i_id in item_nodes:
		var node: Node2D = item_nodes[i_id]
		var lbl := item_label(node)
		if names_on != null and lbl != null and not node.visible:
			lbl.visible = false
		if not node.visible or lbl == null or not lbl.visible or not lbl.has_meta(&"at"):
			continue
		# Zoom can change without a restyle. Only world-space labels need compensation.
		var want := Vector2.ONE if names_on != null else Vector2.ONE / z
		if lbl.scale != want:
			lbl.scale = want
		var at: Vector2 = lbl.get_meta(&"at")
		if camera:
			var screen := (node.global_position + at - camera.position) * z + half
			if label_room != null and not label_room.stays(Rect2(screen.round(), lbl.size)):
				covered.append(node)
				continue
			at = screen.round() if names_on != null else at + (screen.round() - screen) / z
		if at != lbl.position:
			lbl.position = at
	for p: Array in people:
		p[0].position = label_room.place(p[1], p[2]).position
	for node in covered:
		var lbl := item_label(node)
		var item := (node.global_position - camera.position) * z + half
		var to: Rect2 = label_room.place(Rect2((item + Vector2(lbl.get_meta(&"at")) * z).round(), lbl.size), item)
		lbl.position = to.position if names_on != null else (to.position - item) / z

## Where an item's name lies on the screen; without size when it is not shown.
func name_box(node: Node2D) -> Rect2:
	var lbl := item_label(node) if node != null and node.visible else null
	if lbl == null or not lbl.visible or not lbl.has_meta(&"at"):
		return Rect2()
	if names_on != null:
		return Rect2(lbl.position, lbl.size)
	var z: float = camera.zoom.x if camera else 1.0
	return Rect2((node.global_position + lbl.position - camera.position) * z + get_viewport().get_visible_rect().size * 0.5, lbl.size)

## The item whose name is at this place of the screen, -1 for none; of two names there the upper one, which is drawn last.
func item_named_at(p: Vector2) -> int:
	var found := -1
	for i_id in item_nodes:
		if name_box(item_nodes[i_id]).has_point(p):
			found = i_id
	return found

var _mouse_at := Vector2(-1, -1)      # the last mouse event that reached the game, so on no panel
var _label_told := -1

## The engine picks what is under the mouse by the floor; that a name is there only the view knows (plan item 116). Every
## frame: the names move with the camera under a still mouse.
func tell_label_under_mouse() -> void:
	if not _has_label_under_mouse:
		return
	var id := item_named_at(_mouse_at) if _mouse_at.x >= 0.0 and get_tree().root.gui_get_hovered_control() == null else -1
	if id != _label_told:
		_label_told = id
		diablo_bridge.set_item_label_under_mouse(id)

# What a mouse button message says beside its button: pressed, and what is held at the click (host/event_queue.hpp).
static func _button_state(event: InputEventMouseButton) -> int:
	return int(event.pressed) | int(event.shift_pressed) << 1 | int(event.ctrl_pressed) << 2 | int(event.alt_pressed) << 3

# The live Remake layer that draws floor items (plan item 74), or null: the Remake dungeon off Town, the Town layer in
# Town. Same choice as the missiles'.
func _remake_item_layer():
	var layer = null
	if _remake_dungeon_layer_live() and not is_town_level():
		layer = remake_dungeon_layer
	elif _remake_layer_live() and _remake_town_active():
		layer = remake_layer
	if layer == null or bool(layer.get("building")) or not layer.has_method("update_items"):
		return null
	return layer

# A floor item's label at screen resolution (plan item 75): every size is LABEL_REF_ZOOM times the 12 px design
# (times the phone's item_label_scale), whatever the camera zoom, and the label is drawn at 1/zoom, so it covers the
# same screen area at every zoom with glyphs rasterised at their screen size.
func _style_item_label(lbl: Label, iname: String, quality: int, z: float) -> void:
	lbl.text = iname
	lbl.add_theme_font_override("font", FONT_UI)
	lbl.scale = Vector2.ONE / z if names_on == null else Vector2.ONE
	var s := LABEL_REF_ZOOM * item_label_scale
	lbl.add_theme_font_size_override("font_size", maxi(int(round(12.0 * s)), 8))
	lbl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # 1:1 on screen; the glyphs' own antialiasing stays

	var quality_col: Color
	if quality == 1:
		quality_col = COLOR_MAGIC # Magic Blue
	elif quality >= 2:
		quality_col = COLOR_UNIQUE # Unique Gold
	else:
		quality_col = COLOR_NORMAL # Normal White / Slate

	lbl.add_theme_color_override("font_color", quality_col)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	lbl.add_theme_constant_override("shadow_outline_size", maxi(int(round(2.0 * s)), 1))
	lbl.add_theme_constant_override("shadow_offset_x", maxi(int(round(s)), 1))
	lbl.add_theme_constant_override("shadow_offset_y", maxi(int(round(s)), 1))

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.08, 0.88)
	var bw := maxi(int(round(s)), 1)
	style.border_width_left = bw
	style.border_width_top = bw
	style.border_width_right = bw
	style.border_width_bottom = bw
	style.border_color = quality_col.lerp(Color(0.25, 0.22, 0.20, 0.8), 0.35)
	var cr := int(round(3.0 * s))
	style.corner_radius_top_left = cr
	style.corner_radius_top_right = cr
	style.corner_radius_bottom_left = cr
	style.corner_radius_bottom_right = cr
	style.content_margin_left = round(7.0 * s)
	style.content_margin_right = round(7.0 * s)
	style.content_margin_top = round(3.0 * s)
	style.content_margin_bottom = round(3.0 * s)
	lbl.add_theme_stylebox_override("normal", style)
	lbl.reset_size()

## The townsmen's font size on a phone, that of the things on the floor; 0 on a PC, where the Town layer sizes
## them from the screen height instead (remake_town_layer.gd NAME_SIZE).
func phone_name_px() -> float:
	return 12.0 * LABEL_REF_ZOOM * item_label_scale if item_label_scale > 1.0 else 0.0

# Milestone 4: Corpses & Fallen Monsters on the Floor
func update_corpses(light_grid: PackedByteArray):
	if not diablo_bridge or not _has_active_corpses:
		return

	var corpses: Array = diablo_bridge.get_active_corpses()
	var seen_keys: Dictionary = {}


	var has_light = (light_grid.size() >= 112 * 112)
	# Remake dungeons (plan item 10): the layer draws the corpses of the families it knows; those have no 2D corpse, and
	# neither has one off the screen (plan item 88).
	var remake_dungeon := _remake_dungeon_layer_live() and not is_town_level()
	var in_3d := {}
	if remake_dungeon:
		remake_dungeon_layer.update_corpses(corpses)
		for cell: Vector2i in remake_dungeon_layer.drawn_corpse_cells():
			in_3d[cell] = true
	var near := _near_rect()

	for c in corpses:
		var tx = c.get("tile_x", 0)
		var ty = c.get("tile_y", 0)
		var corpse_idx = c.get("corpse_idx", 0)
		var dir = c.get("dir", 0)

		var pos_key = Vector2i(tx, ty)
		if remake_dungeon and (in_3d.has(pos_key) or not near.has_point(Vector2(float(tx - ty) * 32.0, float(tx + ty) * 16.0 + 16.0))):
			continue   # hidden below
		seen_keys[pos_key] = true

		var spr: Sprite2D = corpse_sprites.get(pos_key, null)
		if spr == null:
			spr = Sprite2D.new()
			spr.name = "Corpse_%d_%d" % [tx, ty]
			spr.centered = true
			spr.z_index = -1
			world_root.add_child(spr)
			corpse_sprites[pos_key] = spr

		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if current_upscaler_mode != 4 else CanvasItem.TEXTURE_FILTER_NEAREST

		# Lighting & Fog of War
		var tile_idx = clamp(ty, 0, 111) * 112 + clamp(tx, 0, 111)
		var is_town = (last_level_idx == 0)
		if is_town:
			spr.self_modulate = floor_light_color(0, true)
			spr.visible = true
		elif has_light:
			# The floor's colour for this cell; at light 15 that is the floor's ambient, so corpses stay visible.
			spr.self_modulate = floor_light_color(light_grid[tile_idx], false)
			spr.visible = true
		else:
			spr.visible = true
		var tile_pos = Vector2(float(tx - ty) * 32.0, float(tx + ty) * 16.0 + 16.0)
		spr.position = tile_pos
		_remake_foot(spr, RemakeProjection.hero_world(float(tx), float(ty)))

		var cache_key = "%d_%d_%s" % [corpse_idx, dir, c.get("monster_name", "")]
		var tex: Texture2D = corpse_textures.get(cache_key, null)
		if tex == null and _has_corpse_sprite:
			var img := _engine_image(diablo_bridge.get_corpse_sprite_data(corpse_idx, dir))
			if img != null:
				var used_rect := img.get_used_rect()
				if used_rect.size.x > 0 and used_rect.size.y > 0:
					img = img.get_region(used_rect)
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
				corpse_textures[cache_key] = tex

		if tex:
			spr.texture = tex
			_use_material(spr, entity_hd_material)
			spr.offset = Vector2(0, -float(tex.get_height()) * 0.5)
			spr.visible = true
			if int(c.get("monster_type", -1)) == DIABLO_TYPE:
				_lay_down(spr)
		else:
			spr.visible = false

	for k in corpse_sprites:
		if not seen_keys.has(k):
			corpse_sprites[k].visible = false
			corpse_sprites[k].remove_meta("fell")


# Diablo's body (plan item 153). The original has no picture of him on the floor, its game ended while he stood: his own
# picture falls over, into his blood.
func _lay_down(spr: Sprite2D) -> void:
	const TAKES := 450.0      # ms
	if not spr.has_meta("fell"):
		spr.set_meta("fell", Time.get_ticks_msec())
	var down := pow(clampf((Time.get_ticks_msec() - int(spr.get_meta("fell"))) / TAKES, 0.0, 1.0), 2.0)
	var middle := Vector2(-0.42 * spr.texture.get_height() * down, 0.0)      # he lies about the cell, not away from it
	spr.transform = Transform2D(0.0, Vector2(1.0, lerpf(1.0, 0.8, down)), 0.0, spr.position + middle) * Transform2D(deg_to_rad(68.0) * down, Vector2.ZERO)
	var pool := spr.get_node_or_null("Pool") as Polygon2D
	if pool == null:
		pool = Polygon2D.new()
		pool.name = "Pool"
		pool.show_behind_parent = true
		var edge := PackedVector2Array()
		for i in 40:
			var a := TAU * i / 40.0
			edge.append(Vector2(cos(a), sin(a) * 0.5) * (52.0 + 7.0 * sin(a * 3.0 + 1.0) + 5.0 * sin(a * 7.0)))
		pool.polygon = edge
		pool.color = Color(0.34, 0.02, 0.015)
		spr.add_child(pool)
	pool.transform = spr.transform.affine_inverse() * Transform2D(0.0, Vector2.ONE * down, 0.0, spr.position - middle)
	pool.modulate = spr.self_modulate

# D1DE Combat VFX: Native Godot 2.5D GPUParticles2D bursts (Blood / Bone Shards / Fireball Explosion)
# The C++ engine queues events per hit/kill/cast; we drain them here while the view is active.
func update_visual_effects():
	if not diablo_bridge or not diablo_bridge.has_method("poll_visual_events"):
		return

	var events = diablo_bridge.poll_visual_events()
	if events.is_empty():
		return

	# Cap active particle nodes to 12 to maintain 144 FPS on intense pack deaths
	var active_vfx = 0
	for child in world_root.get_children():
		if child is GPUParticles2D:
			active_vfx += 1
	if active_vfx >= 12:
		return

	for ev in events:
		var ev_type = int(ev.get("type", 0))
		if ev_type <= 0 or not ev.has("tile"):
			continue
		var tile := Vector2(ev["tile"])
		if tile.x < 0.0 or tile.y < 0.0:
			continue

		# Tile -> world mapping matches the dungeon tile layout: ((x - y) * 32, (x + y) * 16 + 16)
		var world_pos = Vector2(float(tile.x - tile.y) * 32.0, float(tile.x + tile.y) * 16.0 + 16.0)
		var ev_scale = clampf(float(ev.get("intensity", 1.0)), 0.8, 1.5)
		var p_instance: GPUParticles2D = null

		if ev_type == 1: # Blood Splatter (Fleshy / Demon)
			p_instance = blood_splatter_2d_scene.instantiate()
		elif ev_type == 2: # Bone Shards (Undead / Skeleton / Stone)
			p_instance = bone_shards_2d_scene.instantiate()
		elif ev_type == 3: # Fireball / Spell Explosion
			p_instance = fireball_explosion_2d_scene.instantiate()

		if p_instance:
			p_instance.z_index = 15
			p_instance.position = world_pos
			p_instance.scale = Vector2(ev_scale, ev_scale)
			world_root.add_child(p_instance)

		# On heavy hit or fatal kill gore (intensity >= 1.35), spawn a secondary burst for visceral volume
		if ev_type == 1 and ev_scale >= 1.35:
			var extra_gore = blood_splatter_2d_scene.instantiate()
			extra_gore.z_index = 15
			extra_gore.position = world_pos + Vector2(randf_range(-10, 10), randf_range(-7, 7))
			extra_gore.scale = Vector2(ev_scale * 1.1, ev_scale * 1.1)
			world_root.add_child(extra_gore)
		elif ev_type == 2 and ev_scale >= 1.35:
			var extra_bones = bone_shards_2d_scene.instantiate()
			extra_bones.z_index = 15
			extra_bones.position = world_pos + Vector2(randf_range(-8, 8), randf_range(-6, 6))
			extra_bones.scale = Vector2(ev_scale * 1.05, ev_scale * 1.05)
			world_root.add_child(extra_bones)

static func _classify_missile_element(m_type: int, cel_name: String) -> int:
	# Returns: 0=generic, 1=fire, 2=lightning, 3=holy, 4=arcane/portal, 5=acid
	if m_type == 14: # Doom Serpents: Nova's ring in red, so its picture is that of a lightning
		return 1
	var cel = cel_name.to_lower()
	if m_type in [3, 21, 26, 29] or cel.begins_with("lgh") or cel.begins_with("thin") or cel.begins_with("mini") or cel.begins_with("larrow"):
		return 2
	if m_type in [27, 28] or cel.begins_with("holy"):
		return 3
	if m_type in [6, 7, 8, 9, 36, 37, 41, 42, 47, 49, 54, 56, 58] or cel.begins_with("portal") or cel.begins_with("bluex") or cel.begins_with("mana") or cel.begins_with("ressur") or cel.begins_with("sklball") or cel.begins_with("ms_bl") or cel.begins_with("ex_blu") or cel.begins_with("scubmisb") or cel.begins_with("scbsexpb"):
		return 4
	if m_type in [31, 32, 33] or cel.begins_with("acid"):
		return 5
	if m_type in [1, 4, 5, 13, 17, 20, 24, 30, 35, 38, 39, 48, 57] or cel.begins_with("fire") or cel.begins_with("fwall") or cel.begins_with("farrow") or cel.begins_with("magm") or cel.begins_with("inferno") or cel.begins_with("rportal") or cel.begins_with("ms_ora") or cel.begins_with("ms_reb") or cel.begins_with("ex_ora") or cel.begins_with("ex_red") or cel.begins_with("bigexp") or cel.begins_with("newexp"):
		return 1
	return 0

static func _get_missile_light_color(elem: int) -> Color:
	match elem:
		2: return Color(0.45, 0.84, 1.0) # Lightning / Charged Bolt / Nova
		3: return Color(1.0, 0.95, 0.68) # Holy Bolt
		4: return Color(0.50, 0.72, 1.0) # Town Portal / Arcane Blue
		5: return Color(0.40, 0.95, 0.45) # Acid
		_: return Color(1.0, 0.76, 0.38) # Fireball / Fire spells

static func _get_missile_sprite_modulate(elem: int, hdr_level: int) -> Color:
	match elem:
		2: # Electric cyan-white boost without orange shift
			return [Color(1.0, 1.0, 1.0), Color(1.06, 1.18, 1.35), Color(1.12, 1.30, 1.55), Color(1.18, 1.42, 1.80)][hdr_level]
		3: # Pure Holy golden-white
			return [Color(1.0, 1.0, 1.0), Color(1.15, 1.15, 1.0), Color(1.30, 1.30, 1.10), Color(1.48, 1.45, 1.20)][hdr_level]
		4: # Arcane blue
			return [Color(1.0, 1.0, 1.0), Color(1.05, 1.18, 1.35), Color(1.12, 1.30, 1.55), Color(1.20, 1.42, 1.80)][hdr_level]
		5: # Acid green
			return [Color(1.0, 1.0, 1.0), Color(1.05, 1.25, 1.05), Color(1.15, 1.42, 1.15), Color(1.25, 1.60, 1.25)][hdr_level]
		_: # Fireball / fire HDR glow
			return [Color(1.0, 1.0, 1.0), Color(1.4, 1.15, 0.9), Color(1.75, 1.4, 1.05), Color(2.1, 1.6, 1.2)][hdr_level]

func _match_spell_light_color(lx: float, ly: float) -> Color:
	var best_elem := 0
	var best_d2 := 6.25
	for m in _cached_spell_missiles:
		var d2 = pow(float(m.get("tile_x", -999)) - lx, 2.0) + pow(float(m.get("tile_y", -999)) - ly, 2.0)
		if d2 <= best_d2:
			best_d2 = d2
			best_elem = _classify_missile_element(int(m.get("type", 0)), str(m.get("cel", "")))
	return _get_missile_light_color(best_elem)

# Projectiles & Spells (Arrows, Firebolts, Fireballs, Lightning, Holy Bolts)
func update_missiles(light_grid: PackedByteArray):
	if not diablo_bridge or not _has_active_missiles:
		return

	var missiles: Array = diablo_bridge.get_active_missiles()
	var seen_ids: Dictionary = {}


	var has_light = (light_grid.size() >= 112 * 112)

	# Remake dungeons (plan item 11) and Town (plan item 64: the Town Portal): the layer draws the missiles it has an
	# effect for; those have no 2D sprite (plan item 88).
	var in_3d := {}
	var fx_layer = null
	if _remake_dungeon_layer_live() and not is_town_level():
		fx_layer = remake_dungeon_layer
	elif _remake_layer_live() and _remake_town_active():
		fx_layer = remake_layer
	if fx_layer != null:
		for m: Dictionary in missiles:
			m["world"] = RemakeProjection.view2d_to_ground(Vector2(float(m.get("pos_x", 0.0)), float(m.get("pos_y", 0.0))))
		fx_layer.update_missiles(get_process_delta_time(), missiles)
		var drawn: PackedInt32Array = fx_layer.drawn_missile_ids()
		if drawn.size() == missiles.size():
			missiles = []
		else:
			in_3d = _id_set(drawn)

	for m in missiles:
		var m_id = m.get("id", -1)
		if m_id < 0 or in_3d.has(m_id):   # hidden below
			continue
		seen_ids[m_id] = true

		var m_type = m.get("type", 0)
		var m_dir = m.get("dir", 0)
		var px = m.get("pos_x", 0.0)
		var py = m.get("pos_y", 0.0)
		var m_tx = m.get("tile_x", 0)
		var m_ty = m.get("tile_y", 0)
		var anim_frame = m.get("anim_frame", 0)
		var light_flag = m.get("light_flag", false)
		var pre_flag = m.get("pre_flag", false)

		var node: Node2D = missile_nodes.get(m_id, null)
		if node == null:
			node = Node2D.new()
			node.name = "Missile_%d" % m_id
			world_root.add_child(node)

			var spr = Sprite2D.new()
			spr.name = "Sprite"
			spr.centered = false
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			node.add_child(spr)

			missile_nodes[m_id] = node

		node.z_index = 0
		# Y-sort depth key = missile's bottom vertex (position.y), matching vanilla D1's depth ordering
		node.position = Vector2(px, py + 16.0)

		var spr = node.get_node_or_null("Sprite") as Sprite2D
		if spr:
			_remake_foot(spr, RemakeProjection.view2d_to_ground(Vector2(px, py)))

		# Lighting: glowing spell missiles (fireball, firebolt, lightning) stay fully lit
		# Non-glowing missiles (arrows) sample the dungeon light grid
		if spr:
			if light_flag:
				var m_elem = _classify_missile_element(m_type, str(m.get("cel", "")))
				spr.self_modulate = _get_missile_sprite_modulate(m_elem, current_hdr_level)
			elif has_light:
				var tile_idx = clamp(m_ty, 0, 111) * 112 + clamp(m_tx, 0, 111)
				var l_val = light_grid[tile_idx]
				if l_val >= 15:
					node.visible = false
					continue
				var brightness = pow(clamp(1.0 - float(l_val) / 14.5, 0.0, 1.0), 1.8)
				spr.self_modulate = Color(0.04, 0.07, 0.11).lerp(Color(1.0, 0.96, 0.92), brightness)

		node.visible = true

		# The engine's picture, kept by (type, dir, frame); a missile without one keeps null
		var cache_key = "%d_%d_%d" % [m_type, m_dir, anim_frame]
		if not missile_textures.has(cache_key) and _has_missile_sprite:
			var img := _engine_image(diablo_bridge.get_missile_sprite_data(m_id))
			missile_textures[cache_key] = ImageTexture.create_from_image(img) if img != null else null
		var tex: Texture2D = missile_textures.get(cache_key, null)

		if spr and tex:
			spr.texture = tex
			_use_material(spr, _remake_plain_sprite_material())
			spr.offset = Vector2(-float(tex.get_width()) * 0.5, -float(tex.get_height()))

	# Hide inactive missiles
	for m_id in missile_nodes:
		if not seen_ids.has(m_id):
			missile_nodes[m_id].visible = false

func get_world_mouse_position(screen_pos: Vector2) -> Vector2:
	var vp_size = get_viewport().get_visible_rect().size
	var cam_pos = camera.position if camera else Vector2.ZERO
	var cam_z = camera.zoom.x if camera else 1.0
	return (screen_pos - vp_size * 0.5) / cam_z + cam_pos

## The middle of a floor cell on the screen; get_world_mouse_position() the other way round.
func screen_of_cell(cell: Vector2) -> Vector2:
	var world := Vector2((cell.x - cell.y) * 32.0, (cell.x + cell.y) * 16.0 + 16.0)
	return (world - camera.position) * camera.zoom.x + get_viewport().get_visible_rect().size * 0.5

func handle_input(event: InputEvent) -> bool:
	if not is_active:
		return false

	# If the game is not actively in a dungeon/game session (e.g. main menu, hero select, character create),
	# do NOT intercept input with world-space raycasting! Pass through to classic UI!
	if diablo_bridge and _has_game_running and not diablo_bridge.is_game_running():
		return false

	# When a modal menu, store, or dialog is active, pass input through to screen-space UI
	if diablo_bridge and diablo_bridge.has_method("is_modal_active") and diablo_bridge.is_modal_active():
		return false

	# When entering text (chat, naming, gold drop), pass input through to D1
	if diablo_bridge and _has_text_input and diablo_bridge.is_text_input_active():
		return false

	# Mouse Wheel Zoom
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if current_zoom_idx < zoom_levels.size() - 1:
				current_zoom_idx += 1
				var z = zoom_levels[current_zoom_idx]
				camera.zoom = Vector2(z, z)
				_apply_zoom_vision(z)
			return true
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if current_zoom_idx > 0:
				current_zoom_idx -= 1
				var z = zoom_levels[current_zoom_idx]
				camera.zoom = Vector2(z, z)
				_apply_zoom_vision(z)
			return true

	if event is InputEventMouse:
		_mouse_at = event.position
		tell_label_under_mouse()      # before the click

	# Mouse Click & Motion Conversion
	if event is InputEventMouseButton:
		var d1_pos = Vector2i.ZERO
		if diablo_bridge and diablo_bridge.has_method("map_world_to_screen"):
			var mouse_world = get_world_mouse_position(event.position)
			d1_pos = diablo_bridge.map_world_to_screen(mouse_world)
		else:
			var d1_w = diablo_bridge.get_frame_width() if (diablo_bridge and diablo_bridge.has_method("get_frame_width")) else 640
			var d1_h = diablo_bridge.get_frame_height() if (diablo_bridge and diablo_bridge.has_method("get_frame_height")) else 480
			var vp_size = get_viewport().get_visible_rect().size
			var norm_x = event.position.x / float(vp_size.x)
			var norm_y = event.position.y / float(vp_size.y)
			d1_pos = Vector2i(clampi(int(norm_x * float(d1_w)), 0, d1_w - 1), clampi(int(norm_y * float(d1_h)), 0, d1_h - 1))

		var btn = 1
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if diablo_bridge and diablo_bridge.has_method("has_held_item") and diablo_bridge.has_held_item():
				if diablo_bridge.has_method("drop_held_item"):
					diablo_bridge.drop_held_item()   # the HUD sees the drop through its inventory hash (R-5)
					return true
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			btn = 3
			if event.pressed and diablo_bridge and diablo_bridge.has_method("get_cursor_id"):
				var cid = diablo_bridge.get_cursor_id()
				if cid > 1 and cid < 12:
					if diablo_bridge.has_method("cancel_targeting_cursor"):
						diablo_bridge.cancel_targeting_cursor()
					return true
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			btn = 2
		if diablo_bridge and diablo_bridge.has_method("send_input"):
			diablo_bridge.send_input(2, btn, _button_state(event), d1_pos.x, d1_pos.y)
		return true

	elif event is InputEventMouseMotion:
		var d1_pos = Vector2i.ZERO
		if diablo_bridge and diablo_bridge.has_method("map_world_to_screen"):
			var mouse_world = get_world_mouse_position(event.position)
			d1_pos = diablo_bridge.map_world_to_screen(mouse_world)
		else:
			var d1_w = diablo_bridge.get_frame_width() if (diablo_bridge and diablo_bridge.has_method("get_frame_width")) else 640
			var d1_h = diablo_bridge.get_frame_height() if (diablo_bridge and diablo_bridge.has_method("get_frame_height")) else 480
			var vp_size = get_viewport().get_visible_rect().size
			var norm_x = event.position.x / float(vp_size.x)
			var norm_y = event.position.y / float(vp_size.y)
			d1_pos = Vector2i(clampi(int(norm_x * float(d1_w)), 0, d1_w - 1), clampi(int(norm_y * float(d1_h)), 0, d1_h - 1))

		if diablo_bridge and diablo_bridge.has_method("send_input"):
			diablo_bridge.send_input(1, 0, 0, d1_pos.x, d1_pos.y)
		return true

	return false
