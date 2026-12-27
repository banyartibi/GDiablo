class_name RemakeCharacterAtlas
extends Node

# The shared character atlas (docs/superpowers/specs/2026-12-06-remake-heroes-design.md §5, plan Task 7):
# the render host for Remake characters on levels without a live Remake 3D world. One SubViewport (transparent),
# one orthographic Camera3D at Diablo's projection (RemakeProjection), and a hidden 3D stage where each
# character stands in a slot. A slot is a square pixel region of texture(); a 2D Sprite2D shows it
# (apply_to_sprite(): an AtlasTexture of the region, anchored at the feet), so y-sorting, picking and the floor
# lighting (entity_lit.gdshader on the sprite) stay what they are for every other character. Built to take
# 30+ characters (monsters later): one viewport and one draw pass for all of them.
#
# Layout. Cells of slot_px x slot_px on a grid GRID_COLS wide, GUTTER_PX apart (no filter bleed between
# neighbours). A LOD 0 slot fills a cell; LOD 1 (far from the hero) takes a quarter of a cell: half the pixels
# each way, its character scaled by 0.5 on the stage, and driven at half rate. A slot keeps its cell for its
# life, so adding or removing one never moves another (only set_slot_px() does). The viewport is sized from the
# used cells, never from the window.
#
# Stage. Slot pivots sit in the camera plane at their region's feet point, so the image of a pivot's character
# is exactly what a character on the floor would look like, shifted on screen. Each pivot is also SLOT_SPACING
# world units deeper than the previous slot id, so no two characters are ever closer than that in 3D. Lighting
# is a neutral form light only (one white DirectionalLight3D key, no shadow, plus white ambient and a grey sky
# for metal reflections): the floor's light, its direction and Town's sun come from entity_lit.gdshader on the
# sprite, like every other character (GEMINI.md Rule #4: no tint, no lift).
#
# Slot size (measured, Task 7): SLOT_WORLD_SIZE is the square of camera-plane world units a region shows, the
# feet FEET_ABOVE_BOTTOM above its bottom edge. Every action of the heroes' figures at 21 times x 8 facings with a
# sword in hand spans x -1.50 .. 1.50 (DEATH mid-fall; ATTACK -1.42 .. 1.42) and y -0.43 .. 2.44 (ATTACK's
# raised sword) around the feet, so the brief's 2.4 x 2.4 (DEATH's lying pose only) cannot hold it. The
# two-handed weapons (Task 11: sword_2h, axe_2h, staff, bow) swing wider still (ATTACK about -0.36 .. 3.56 in x,
# DEATH down to 0.78 below the feet), so the slot is 4.2 x 4.2 with the feet 0.95 up, at the same 160 px per
# world unit (MAX_SLOT_PX 672, was 3.2 / 0.6 / 512). test_remake_character_atlas.gd
# checks it.
#
# Per frame: drive() and apply_to_sprite() allocate nothing; add/remove/set_slot_px may resize the viewport.

const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")

const SLOT_WORLD_SIZE := Vector2(4.2, 4.2)
const FEET_ABOVE_BOTTOM := 0.95    # world units from a region's bottom edge up to the feet
const MAX_SLOT_PX := 672
const MIN_SLOT_PX := 32
const SLOT_SPACING := 4.0          # world units between slot pivots on the stage (in depth)
const GRID_COLS := 8
const GUTTER_PX := 2
const LOD_COUNT := 2               # 0 full, 1 half size and half rate

# Neutral form light. Starting values: a lit side of ~1.15 x albedo, the shadow side 0.45 x albedo. Step 5 of
# the plan (in-game capture next to a Legacy-look monster on the same floor) calibrates them; record the
# result here.
const KEY_ENERGY := 0.7
const KEY_FROM := Vector3(-0.45, 0.6, 0.65)   # toward the light in camera space (x right, y up, z to camera)
const AMBIENT_ENERGY := 0.45
const SKY_GREY := Color(0.55, 0.55, 0.55)

var viewport: SubViewport
var camera: Camera3D
var stage: Node3D
var key_light: DirectionalLight3D
var env: Environment

var _slot_px := 128
var _cam_basis := Basis.IDENTITY
var _chars := {}          # slot -> RemakeCharacter
var _pivots := {}         # slot -> Node3D
var _lod := {}            # slot -> int
var _cell_of := {}        # slot -> int
var _sub_of := {}         # slot -> int (0..3 for LOD 1)
var _acc := {}            # slot -> float, LOD 1 delta carried over a skipped frame
var _skip := {}           # slot -> bool, LOD 1: skip the next drive
var _cell_kind := PackedInt32Array()   # per cell: -1 free, 0 one LOD 0 slot, 1 up to four LOD 1 slots
var _cell_subs := PackedInt32Array()   # per cell, 4 entries: slot id in the cell / sub-slot, -1 free


func _init() -> void:
	name = "RemakeCharacterAtlas"
	var pitch := deg_to_rad(RemakeProjection.PITCH_DEG)
	var yaw := deg_to_rad(RemakeProjection.YAW_DEG)
	var back := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
	_cam_basis = Basis.looking_at(-back, Vector3.UP)
	viewport = SubViewport.new()
	viewport.name = "RemakeAtlasViewport"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.size = Vector2i(_slot_px, _slot_px)
	add_child(viewport)
	stage = Node3D.new()
	stage.name = "RemakeAtlasStage"
	viewport.add_child(stage)
	camera = Camera3D.new()
	camera.name = "RemakeAtlasCamera"
	camera.current = true
	stage.add_child(camera)
	_build_light()
	_relayout()


# --- slots ---

## Puts character c (not in a tree yet) in a new slot and returns the slot id. The atlas owns c from now on:
## remove() and dispose() free it.
func add(c: RemakeCharacter, lod: int = 0) -> int:
	lod = clampi(lod, 0, LOD_COUNT - 1)
	var slot := 0
	while _chars.has(slot):
		slot += 1
	var cell := -1
	var sub := 0
	if lod == 1:
		for i in _cell_kind.size():
			if _cell_kind[i] == 1:
				for k in 4:
					if _cell_subs[i * 4 + k] < 0:
						cell = i
						sub = k
						break
			if cell >= 0:
				break
	if cell < 0:
		cell = _cell_kind.find(-1)
		if cell < 0:
			cell = _cell_kind.size()
			_cell_kind.append(-1)
			for k in 4:
				_cell_subs.append(-1)
		_cell_kind[cell] = lod
		sub = 0
	_cell_subs[cell * 4 + sub] = slot
	var pivot := Node3D.new()
	pivot.name = "Slot%d" % slot
	var s := 1.0 / float(1 << lod)
	pivot.scale = Vector3(s, s, s)
	stage.add_child(pivot)
	pivot.add_child(c)
	c.position = Vector3.ZERO
	_chars[slot] = c
	_pivots[slot] = pivot
	_lod[slot] = lod
	_cell_of[slot] = cell
	_sub_of[slot] = sub
	_acc[slot] = 0.0
	_skip[slot] = false
	_relayout()
	return slot


## Frees the slot and its character; the slot's cell (or sub-cell) is reused by the next add.
func remove(slot: int) -> void:
	if not _chars.has(slot):
		return
	var cell: int = _cell_of[slot]
	var sub: int = _sub_of[slot]
	_cell_subs[cell * 4 + sub] = -1
	var empty := true
	for k in 4:
		if _cell_subs[cell * 4 + k] >= 0:
			empty = false
	if empty:
		_cell_kind[cell] = -1
	var pivot: Node3D = _pivots[slot]
	if is_instance_valid(pivot):
		pivot.free()   # frees the character too
	for d: Dictionary in [_chars, _pivots, _lod, _cell_of, _sub_of, _acc, _skip]:
		d.erase(slot)
	_relayout()


## The character in a slot (null when the slot is not live).
func character(slot: int) -> RemakeCharacter:
	var c: RemakeCharacter = _chars.get(slot, null)
	return c


## The slot's LOD (0 full, 1 half; -1 when the slot is not live).
func get_lod(slot: int) -> int:
	return int(_lod.get(slot, -1))


func live_slots() -> int:
	return _chars.size()


## The LOD 0 slot size in pixels (clamped to MIN_SLOT_PX .. MAX_SLOT_PX, even). The view sets it from the
## on-screen size of a slot (camera zoom); a change moves every region.
func set_slot_px(px: int) -> void:
	px = clampi(px, MIN_SLOT_PX, MAX_SLOT_PX) & ~1
	if px == _slot_px:
		return
	_slot_px = px
	_relayout()


func slot_px() -> int:
	return _slot_px


## The slot's pixel rectangle in texture() (Rect2() for a slot that is not live).
func region(slot: int) -> Rect2:
	if not _chars.has(slot):
		return Rect2()
	var cell: int = _cell_of[slot]
	var pitch := float(_slot_px + GUTTER_PX)
	var origin := Vector2(float(cell % GRID_COLS), float(cell / GRID_COLS)) * pitch
	var size := float(_slot_px)
	if int(_lod[slot]) == 1:
		size = float(_slot_px / 2)
		var sub: int = _sub_of[slot]
		origin += Vector2(float(sub % 2), float(sub / 2)) * size
	return Rect2(origin, Vector2(size, size))


## Where the feet are inside the slot's region, in pixels from its top-left corner.
func feet_offset_px(slot: int) -> Vector2:
	var size := region(slot).size
	return Vector2(size.x * 0.5, size.y * (1.0 - FEET_ABOVE_BOTTOM / SLOT_WORLD_SIZE.y))


## World px of the 2D view per texel of the slot (the Sprite2D scale that shows it at the engine's size).
func world_px_per_texel(slot: int) -> float:
	var r := region(slot)
	if r.size.x <= 0.0:
		return 1.0
	return SLOT_WORLD_SIZE.x * RemakeProjection.PX_PER_UNIT / r.size.x


func texture() -> Texture2D:
	if viewport == null or not is_instance_valid(viewport):
		return null
	return viewport.get_texture()


# --- per frame ---

## One frame of the engine state for a slot's character (RemakeCharacter.drive(): the state's `world` feeds
## its walk and facing), which then goes back onto its slot pivot. LOD 1 slots update every other call with
## the summed delta.
func drive(slot: int, delta: float, state: Dictionary) -> void:
	var c: RemakeCharacter = _chars.get(slot, null)
	if c == null:
		return
	var d: float = float(_acc[slot]) + delta
	if int(_lod[slot]) > 0:
		var skip: bool = _skip[slot]
		_skip[slot] = not skip
		if skip:
			_acc[slot] = d
			return
	_acc[slot] = 0.0
	c.drive(d, state)
	c.position = Vector3.ZERO


## Shows a slot on a 2D sprite: tex (an AtlasTexture the caller keeps) gets this atlas and the slot's region,
## the sprite its scale (engine world px) and an offset that puts the feet feet_lift_px above the sprite's
## position. pad_meta (optional) is set on tex to feet_lift_px in texels, the feet's height above the sprite's
## position as the ground shadow reads it (native_25d_view.gd GROUND_SHADOW_PAD_META). Touches nothing that is
## already right (no per-frame change when nothing moved).
func apply_to_sprite(slot: int, sprite: Sprite2D, tex: AtlasTexture, feet_lift_px: float = 0.0, pad_meta: String = "") -> void:
	var r := region(slot)
	if r.size.x <= 0.0 or sprite == null or tex == null:
		return
	var atlas_tex := texture()
	if tex.atlas != atlas_tex:
		tex.atlas = atlas_tex
	if tex.region != r:
		tex.region = r
	if sprite.texture != tex:
		sprite.texture = tex
	if not sprite.centered:
		sprite.centered = true
	var s := world_px_per_texel(slot)
	var want_scale := Vector2(s, s)
	if sprite.scale != want_scale:
		sprite.scale = want_scale
	var want_offset := r.size * 0.5 - feet_offset_px(slot) - Vector2(0.0, feet_lift_px / s)
	if sprite.offset != want_offset:
		sprite.offset = want_offset
	if pad_meta != "":
		var pad := feet_lift_px / s
		if not is_equal_approx(float(tex.get_meta(pad_meta, -1.0)), pad):
			tex.set_meta(pad_meta, pad)


## Frees the viewport, the stage and every character; the atlas then frees itself when it is in a tree
## (otherwise the caller frees it). Any number of new atlases may be made afterwards.
func dispose() -> void:
	if viewport != null and is_instance_valid(viewport):
		viewport.free()
	viewport = null
	camera = null
	stage = null
	key_light = null
	env = null
	for d: Dictionary in [_chars, _pivots, _lod, _cell_of, _sub_of, _acc, _skip]:
		d.clear()
	_cell_kind.clear()
	_cell_subs.clear()
	if is_inside_tree():
		queue_free()


# --- layout ---

# Viewport size from the used cells, the camera from the slot size, every pivot onto its region's feet point,
# rendering on only while a slot is live.
func _relayout() -> void:
	if viewport == null:
		return
	var used := 0
	for i in _cell_kind.size():
		if _cell_kind[i] >= 0:
			used = i + 1
	used = maxi(used, 1)
	var pitch := _slot_px + GUTTER_PX
	var cols := mini(used, GRID_COLS)
	var rows := (used + GRID_COLS - 1) / GRID_COLS
	var size := Vector2i(cols * pitch, rows * pitch)
	if viewport.size != size:
		viewport.size = size
	var ppu := float(_slot_px) / SLOT_WORLD_SIZE.x   # texels per world unit across the camera plane
	RemakeProjection.configure_camera(camera, size, ppu / RemakeProjection.PX_PER_UNIT, Vector3.ZERO)
	var deepest := 0
	for slot: int in _chars:
		deepest = maxi(deepest, slot)
	camera.far = RemakeProjection.CAMERA_DISTANCE + SLOT_SPACING * float(deepest + 2)
	var centre := Vector2(size) * 0.5
	for slot: int in _chars:
		var feet := region(slot).position + feet_offset_px(slot)
		var sx := (feet.x - centre.x) / ppu
		var sy := (centre.y - feet.y) / ppu
		var pivot: Node3D = _pivots[slot]
		pivot.position = _cam_basis.x * sx + _cam_basis.y * sy - _cam_basis.z * (SLOT_SPACING * float(slot))
	var mode := SubViewport.UPDATE_ALWAYS if not _chars.is_empty() else SubViewport.UPDATE_DISABLED
	if viewport.render_target_update_mode != mode:
		viewport.render_target_update_mode = mode


func _build_light() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = AMBIENT_ENERGY
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = SKY_GREY
	sky_mat.sky_horizon_color = SKY_GREY
	sky_mat.ground_horizon_color = SKY_GREY.darkened(0.3)
	sky_mat.ground_bottom_color = SKY_GREY.darkened(0.5)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY   # metal reads grey, not black
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.name = "RemakeAtlasEnvironment"
	we.environment = env
	stage.add_child(we)
	key_light = DirectionalLight3D.new()
	key_light.name = "RemakeAtlasKey"
	key_light.light_color = Color(1, 1, 1)
	key_light.light_energy = KEY_ENERGY
	key_light.shadow_enabled = false
	var from := (_cam_basis * KEY_FROM).normalized()
	key_light.transform = Transform3D(Basis.looking_at(-from, Vector3.UP), Vector3.ZERO)
	stage.add_child(key_light)
