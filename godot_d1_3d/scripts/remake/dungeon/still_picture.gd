extends Node3D

## The still picture of a phone's Low level (plan item 88, stage 5, Task 4). The camera is orthographic and never turns, so what
## never moves in a level looks the same wherever the hero is. It is drawn once, a piece of the screen's plane at a time, in a
## world of its own, the studio: at the engine's full light, in the light from above. A piece is kept as three textures: its
## colour, its shape (how deep each pixel lies and which way it faces), and its glow, the same stone in the light of the lamps that
## stand there. The game's world holds a quad per piece that puts them back: the engine's light map and the hero's lantern fall on it as
## on the stone itself, and figures go behind its walls. Only the tiles of it that a figure's shadow or a spell's light can reach
## (update's `touched`) are drawn with Godot's lights: a phone's chip works out each of them for each pixel.
##
## The level's own nodes stay in the game's world, in a layer the camera does not see (LIVE). It sees them for the frames in which a piece on the
## screen is still missing (a new level, a teleport), so there is never a hole. What moves is no part of the picture:
## doors, liquids, flames, and a wall while it fades (set_out).
##
## Walls that stay see-through (fade) are a second picture over the first, the veils, in the same pieces and by the same studio. Drawn live
## they were half of all draw calls at Low, with all their stone. A veil is solid with one pixel in four left out: laid over the picture half
## transparent, with their own depth, a Mali-G57 did not show them at all (a Doogee V20, 2026-12-26). Walls that become see-through are drawn
## live until every piece on the screen has them, then all change over in one frame. The veils there were before stay as they are until then.

const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const SH_SHAPE := preload("res://shaders/remake/remake_still_shape.gdshader")
const SH_PIECE := preload("res://shaders/remake/remake_still_piece.gdshader")

const SIDE := 8.0               # of a piece, in units
const PX := 384                 # and in pixels: a quarter more than the 3D picture of a phone at Low has
const MARGIN := 2               # pixels round it, so neighbours meet without a seam
const TALL := 8.0               # nothing that stands is higher
const DEEP := 1.5               # nor lies deeper
const RING := 0.5               # of a piece: how far outside the screen one is made
const LIVE := 1 << 14           # the render layer of the level's own nodes while they are in the picture
const VEIL := 1 << 13           # the see-through walls, while they stay so: of the nodes in the game's world and of their copies in the studio
const STILL := 1 << 12          # of the quads that show the first picture: the lamps in it do not light them once more
const VEILS := 1 << 11          # and of those of the second: the sprites' depth cut does not see it
const SUN := 1 << 10            # in the studio a camera is lit by the lights it sees: the light from above
const LAMPS := 1 << 9           # and the lamps, for the glow
const TILES := 8                # a piece has 8 x 8 of them, a bit each
const EVERY := -1               # tile
const TEXTURES := ["picture", "shape", "glow"]   # of a piece, as _eyes
const VEIL_BACK := Color(0.16, 0.17, 0.18)   # behind them in the studio: at an edge a pixel is half of it, black would draw a line there
const STUDIO := 1 << 15         # a camera that does not see it draws for the studio (remake_lightmap.gdshaderinc)
const SHAPE_QUAD := 1 << 19     # RemakeDungeonLayer.DEPTH_QUAD_LAYER
const ALL := 0xFFFFF

var made := 0                   # pieces drawn so far
var whole := false              # every piece on the screen is there
var veils_whole := true         # and every see-through wall on it is in the second picture
var no_veils := false:          # the speed test leaves them out
	set(on):
		no_veils = on
		_veils.visible = _veils_on and not no_veils
var busy := true                # a piece is in the making: such a frame costs more than those to come

var flames := 1.0               # how bright the lamps burn now: they flicker together

var _cameras: Array[Camera3D] = []
var _quads: Node3D
var _veils: Node3D
var _veils_on := true           # false: a piece on the screen has none yet, all are drawn live
var _air: Environment           # the studio's
var _studio: SubViewport
var _shaper: SubViewport
var _glower: SubViewport
var _eyes: Array[Camera3D] = [] # the studio's, the shaper's and the glower's
var _shape_mat: ShaderMaterial
var _scenario: RID
var _right: Vector3
var _up: Vector3
var _ahead: Vector3
var _slope := 0.0               # how much farther the ground is, a unit up the screen
var _around := 0.0
var _key := 0.0
var _key_from := Vector3.UP
var _in := {}                   # node -> {copy, layers, box: the pieces it is in, out, veil}
var _veiled := {}               # Vector2i -> {wall: the part of the plane it covers}: the see-through walls the piece is to have
var _held := {}                 # Vector2i -> how many of them are no longer drawn live
var _joining := {}              # walls that still are, until the pieces have them
var _changed := {}              # Vector2i -> true: its veil is to be drawn anew
var _coming_back := {}          # node -> {piece: true}: in the picture again, live until these are drawn
var _pieces := {}               # Vector3i -> {node, mat, rids, tex, ready, stale}; z 1: a veil, z 2: the one that will take its place
var _free: Array[Dictionary] = []
var _lamps := {}                # the game's lamps that stand still -> {copy, reach}
var _lantern: OmniLight3D = null
var _touched := {}              # Vector2i -> the tiles of the piece there that are drawn with Godot's lights
static var _shaders := {}       # [veil, plain] -> Shader
static var _tiles: ArrayMesh = null
var _drawing: Variant = null    # the piece the studio drew in the last frame


## `cameras`: those that see the level's own nodes when they have to.
func build(cameras: Array[Camera3D], env: Environment, key: DirectionalLight3D) -> void:
	name = "StillPicture"
	_cameras = cameras
	if cameras.size() > 1:
		cameras[1].cull_mask &= ~VEILS
	var view := cameras[0].transform.basis
	_right = view.x
	_up = view.y
	_ahead = -view.z
	_slope = 1.0 / tan(asin(-_ahead.y))
	_around = env.ambient_light_color.srgb_to_linear().get_luminance() * env.ambient_light_energy
	_key = key.light_energy
	_key_from = key.basis.z
	_quads = Node3D.new()
	add_child(_quads)
	_veils = Node3D.new()
	_veils.name = "Veils"
	add_child(_veils)
	var e := Environment.new()
	_air = e
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color.BLACK
	e.ambient_light_source = env.ambient_light_source
	e.ambient_light_color = env.ambient_light_color
	e.ambient_light_energy = env.ambient_light_energy
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_studio = _viewport("Studio", e, view, 0)
	_studio.msaa_3d = Viewport.MSAA_4X
	_scenario = _studio.find_world_3d().scenario
	var sun := DirectionalLight3D.new()
	sun.light_color = key.light_color
	sun.light_energy = key.light_energy
	sun.basis = key.basis
	sun.layers = SUN
	_studio.add_child(sun)
	_shaper = _viewport("Shaper", e, view, 0)   # the stone works out no pattern for it (remake_view.gdshaderinc)
	var dark: Environment = e.duplicate()
	dark.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	dark.tonemap_exposure = 0.5         # what is over 1 beside a flame has room; the pieces double it again
	_glower = _viewport("Glower", dark, view, 0)
	_shape_mat = ShaderMaterial.new()
	_shape_mat.shader = SH_SHAPE
	_shape_mat.render_priority = Material.RENDER_PRIORITY_MAX
	_shape_mat.set_shader_parameter("d_range", _range())
	var quad := MeshInstance3D.new()
	quad.mesh = QuadMesh.new()
	(quad.mesh as QuadMesh).size = Vector2(2.0, 2.0)
	quad.material_override = _shape_mat
	quad.layers = SHAPE_QUAD
	quad.extra_cull_margin = 16384.0
	quad.position = Vector3(0.0, 0.0, -1.0)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eyes[1].add_child(quad)
	_show(false)
	_show_veils(true)


func _viewport(called: String, e: Environment, view: Basis, sees: int) -> SubViewport:
	var v := SubViewport.new()
	v.name = called
	v.size = Vector2i.ONE * (PX + MARGIN * 2)
	v.use_debanding = false
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	v.positional_shadow_atlas_size = 0
	v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _studio == null:
		v.own_world_3d = true
	else:
		v.world_3d = _studio.find_world_3d()
	add_child(v)
	var c := Camera3D.new()
	c.projection = Camera3D.PROJECTION_ORTHOGONAL
	c.size = SIDE * (PX + MARGIN * 2) / PX
	c.near = 0.05
	c.far = _range() + 1.0
	c.basis = view
	c.environment = e
	c.cull_mask = sees
	v.add_child(c)
	c.current = true
	_eyes.append(c)
	return v


# From the nearest a point of a piece can be to the farthest.
func _range() -> float:
	return _slope * SIDE + 2.0 * (TALL + DEEP)


func _nearest(at: Vector2i) -> float:
	return _slope * at.y * SIDE - 2.0 * TALL


# ---------------------------------------------------------------------------------------------------------
# What is in the picture

## Everything under `top` that never moves, but for what lies under one of `leave`.
func take(top: Node3D, leave: Dictionary) -> void:
	if leave.has(top):
		return
	var g := top as GeometryInstance3D
	if g != null and not moves(g):
		_take(g)
	for c in top.get_children():
		if c is Node3D:
			take(c, leave)


static func moves(g: GeometryInstance3D) -> bool:
	var mi := g as MeshInstance3D
	if mi == null or mi.mesh == null:
		return true          # particles, labels
	for s in mi.mesh.get_surface_count():
		if Kit.moves(mi.get_active_material(s)):
			return true
	return false


func _take(g: MeshInstance3D) -> void:
	var copy := RenderingServer.instance_create2(g.get_base(), _scenario)
	RenderingServer.instance_set_transform(copy, g.global_transform)
	RenderingServer.instance_set_visible(copy, g.is_visible_in_tree())
	if g.material_override != null:
		RenderingServer.instance_geometry_set_material_override(copy, g.material_override.get_rid())
	for s in g.get_surface_override_material_count():
		var m := g.get_surface_override_material(s)
		if m != null:
			RenderingServer.instance_set_surface_override_material(copy, s, m.get_rid())
	var part := _part(g.global_transform * g.get_aabb())
	_in[g] = {"copy": copy, "layers": g.layers, "box": _box(part), "part": part, "out": false, "veil": false, "held": false}
	g.layers = LIVE


# The part of the screen's plane a box in the world covers, in units.
func _part(b: AABB) -> Rect2:
	var from := Vector2.INF
	var to := -Vector2.INF
	for i in 8:
		var p := b.get_endpoint(i)
		var s := Vector2(p.dot(_right), p.dot(_up))
		from = from.min(s)
		to = to.max(s)
	return Rect2(from, to - from).grow(SIDE * MARGIN / PX)


# The pieces that lies on.
static func _box(part: Rect2) -> Rect2i:
	var a := Vector2i((part.position / SIDE).floor())
	return Rect2i(a, Vector2i((part.end / SIDE).floor()) - a + Vector2i.ONE)


func holds(g: Node) -> bool:
	return _in.has(g) and not _in[g]["out"]


## How far a wall has faded: 0 it is in the picture, 1 in the second one, between them it is drawn live.
func fade(g: Node3D, f: float) -> void:
	if not _in.has(g):
		return
	if f < 1.0:
		_set_veil(g, false)
	set_out(g, f > 0.0)
	if f >= 1.0:
		_set_veil(g, true)


func _set_veil(g: Node3D, on: bool) -> void:
	var its: Dictionary = _in[g]
	if its["veil"] == on:
		return
	its["veil"] = on
	RenderingServer.instance_set_layer_mask(its["copy"], VEIL if on else 1)
	RenderingServer.instance_set_visible(its["copy"], on)
	g.set("layers", its["layers"])          # live, now
	if on:
		_joining[g] = true
	else:
		_joining.erase(g)
		_hold(its, false)
	var box: Rect2i = its["box"]
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var at := Vector2i(x, y)
			if on:
				_veiled.get_or_add(at, {})[g] = its["part"]
			elif _veiled.has(at):
				_veiled[at].erase(g)
				if _veiled[at].is_empty():
					_veiled.erase(at)
	_spoil_veils(box)


# The veils there are to be drawn anew.
func _spoil_veils(box: Rect2i) -> void:
	for at: Vector3i in _pieces:
		if at.z > 0 and box.has_point(Vector2i(at.x, at.y)):
			if at.z == 1:
				_changed[Vector2i(at.x, at.y)] = true
			else:
				_pieces[at]["stale"] = true


# The second picture has this wall: it is no longer drawn live.
func _hold(its: Dictionary, on: bool) -> void:
	if its["held"] == on:
		return
	its["held"] = on
	var box: Rect2i = its["box"]
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var at := Vector2i(x, y)
			_held[at] = int(_held.get(at, 0)) + (1 if on else -1)
			if _held[at] <= 0:
				_held.erase(at)


# Every veil on the screen is ready: the new ones take the place of the old, and the walls that waited for them are no longer drawn live.
func _change_over() -> void:
	for at: Vector2i in _changed.keys():
		var next: Dictionary = _pieces.get(Vector3i(at.x, at.y, 2), {})
		_let_go(Vector3i(at.x, at.y, 1))
		if not _veiled.has(at):
			_let_go(Vector3i(at.x, at.y, 2))
			_changed.erase(at)
		elif not next.is_empty() and not next["stale"]:
			_pieces.erase(Vector3i(at.x, at.y, 2))
			_pieces[Vector3i(at.x, at.y, 1)] = next
			next["node"].visible = true
			_changed.erase(at)
	for g: Node3D in _joining:
		g.set("layers", VEIL)
		_hold(_in[g], true)
	_joining.clear()


## A wall leaves the picture while it is see-through. It is drawn live at once, and again until the pieces have it back.
func set_out(g: Node3D, out: bool) -> void:
	var its: Dictionary = _in.get(g, {})
	if its.is_empty() or its["out"] == out:
		return
	its["out"] = out
	RenderingServer.instance_set_visible(its["copy"], not out)
	g.set("layers", its["layers"])
	var waits := {}
	for at: Vector3i in _pieces:
		if at.z == 0 and (its["box"] as Rect2i).has_point(Vector2i(at.x, at.y)):
			_pieces[at]["stale"] = true
			waits[at] = true
	_coming_back.erase(g)
	if not out:
		_coming_back[g] = waits
		_settle()


# Those whose pieces are all drawn again are seen in them alone.
func _settle() -> void:
	for g: Node3D in _coming_back.keys():
		var waits: Dictionary = _coming_back[g]
		for at: Vector3i in waits.keys():
			if not _pieces.has(at) or not _pieces[at]["stale"]:
				waits.erase(at)
		if waits.is_empty():
			g.set("layers", LIVE)
			_coming_back.erase(g)


# ---------------------------------------------------------------------------------------------------------
# Light

## The lamps that stand still, all of them: their light is in the picture. A new one, or one that is gone: the pieces it reaches are drawn again.
func lamps(all: Array[OmniLight3D]) -> void:
	for l: Variant in _lamps.keys():
		if not is_instance_valid(l) or not l in all:
			_lamps[l]["copy"].free()
			_spoil(_lamps[l]["reach"])
			if is_instance_valid(l):
				l.light_cull_mask |= STILL | VEILS
			_lamps.erase(l)
	for l in all:
		if _lamps.has(l):
			continue
		var copy := OmniLight3D.new()
		copy.light_color = l.light_color
		copy.light_energy = l.get_meta(&"base_energy", l.light_energy)
		copy.light_specular = l.light_specular
		copy.light_size = l.light_size
		copy.omni_range = l.omni_range
		copy.omni_attenuation = l.omni_attenuation
		copy.layers = LAMPS
		_studio.add_child(copy)
		copy.global_position = l.global_position
		l.light_cull_mask &= ~(STILL | VEILS)
		var reach := _box(light_of(l.global_position, l.omni_range))
		_lamps[l] = {"copy": copy, "reach": reach}
		_spoil(reach)


func _spoil(box: Rect2i) -> void:
	for at: Vector3i in _pieces:
		if at.z == 0 and box.has_point(Vector2i(at.x, at.y)):
			_pieces[at]["stale"] = true
	_spoil_veils(box)


## The hero's: the pieces work it out themselves.
func lantern(l: OmniLight3D) -> void:
	_lantern = l
	l.light_cull_mask &= ~(STILL | VEILS)


func _light_lantern() -> void:
	var light := Color.BLACK
	if _lantern != null and _lantern.is_visible_in_tree():
		var p := _lantern.global_position
		RenderingServer.global_shader_parameter_set(&"remake_still_lantern", Vector4(p.x, p.y, p.z, _lantern.omni_range))
		light = _lantern.light_color.srgb_to_linear() * _lantern.light_energy
	RenderingServer.global_shader_parameter_set(&"remake_still_lantern_light", Vector4(light.r, light.g, light.b, flames))


## The part of the screen's plane in which the shadow of a figure lies: from the light from above, on the ground or on a wall before it.
func shadow_of(foot: Vector3, wide: float, tall: float) -> Rect2:
	var out := Rect2(_on_plane(foot), Vector2.ZERO)
	for i in 8:
		var p := foot + Vector3(wide, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 8.0)
		var top := p + Vector3.UP * tall
		out = out.expand(_on_plane(p)).expand(_on_plane(top)).expand(_on_plane(top - _key_from * (tall / _key_from.y)))
	return out


## And a lamp's light.
func light_of(at: Vector3, reach: float) -> Rect2:
	return Rect2(_on_plane(at), Vector2.ZERO).grow(reach)


func _on_plane(p: Vector3) -> Vector2:
	return Vector2(p.dot(_right), p.dot(_up))


# Those tiles are drawn with Godot's lights, the others without.
func _touch(touched: Array[Rect2], near: Rect2i) -> void:
	_touched.clear()
	var all := Rect2(Vector2(near.position) * SIDE, Vector2(near.size) * SIDE)
	for t in touched:
		var on := t.intersection(all)
		if not on.has_area():
			continue
		var a := Vector2i((on.position * TILES / SIDE).floor())
		var b := Vector2i((on.end * TILES / SIDE).floor())
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				var piece := Vector2i(floori(float(x) / TILES), floori(float(y) / TILES))
				var tile := Vector2i(x, y) - piece * TILES
				_touched[piece] = int(_touched.get(piece, 0)) | 1 << ((TILES - 1 - tile.y) * TILES + tile.x)   # their rows go down, the plane's up
	for at: Vector3i in _pieces:
		_share(_pieces[at], int(_touched.get(Vector2i(at.x, at.y), 0)))


func _share(p: Dictionary, lit: int) -> void:
	if p["tiles"] == lit:
		return
	p["tiles"] = lit
	p["mat"].set_shader_parameter("tiles", _halves(~lit))
	p["lit_mat"].set_shader_parameter("tiles", _halves(lit))
	p["lit"].visible = lit != 0


static func _halves(tiles: int) -> Vector2i:
	return Vector2i(tiles & 0xFFFFFFFF, (tiles >> 32) & 0xFFFFFFFF)


# ---------------------------------------------------------------------------------------------------------
# The pieces

func count() -> int:
	return _pieces.size() + _free.size()


func _let_go(at: Vector3i) -> void:
	if _pieces.has(at):
		_pieces[at]["node"].visible = false
		_free.append(_pieces[at])
		_pieces.erase(at)


## The quads of the second picture.
func veils() -> Array:
	return _pieces.keys().filter(func(at: Vector3i) -> bool: return at.z == 1).map(func(at: Vector3i) -> Node3D: return _pieces[at]["node"])


## Once a frame, after the camera has moved: at most one piece is drawn. `touched`: where figures' shadows and spells' lights fall.
func update(screen: Vector2, touched: Array[Rect2] = []) -> void:
	if _drawing != null:
		_keep(_drawing)
		_drawing = null
	var cam := _cameras[0]
	var mid := Vector2(cam.position.dot(_right), cam.position.dot(_up)) / SIDE
	var half := Vector2(cam.size * screen.x / screen.y, cam.size) * 0.5 / SIDE
	var from := Vector2i((mid - half - Vector2.ONE * RING).floor())
	var to := Vector2i((mid + half + Vector2.ONE * RING).floor())
	var near := Rect2i(from, to - from + Vector2i.ONE).grow(1)
	for at: Vector3i in _pieces.keys():
		if not near.has_point(Vector2i(at.x, at.y)):
			_let_go(at)
	for at: Vector2i in _changed.keys():
		if not near.has_point(at):
			_changed.erase(at)
	var all := true
	var ready := true
	var on_screen: Array[Vector2i] = []
	var best := Vector3i.ZERO
	var least := INF
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var at := Vector2i(x, y)
			var middle := Vector2(at) + Vector2.ONE * 0.5 - mid
			var off := middle.abs() - half - Vector2.ONE * 0.5   # below 0: a part of it is on the screen
			var outside := maxf(maxf(off.x, off.y), 0.0)
			# first what is missing on the screen, then what has changed on it, then its see-through walls, then the rest, the nearest first
			var turn := middle.length() + (300.0 + outside if outside > 0.0 else 0.0)
			var p: Dictionary = _pieces.get(Vector3i(x, y, 0), {})
			if p.is_empty() or p["stale"]:
				turn += 0.0 if p.is_empty() else 100.0
				if turn < least:
					least = turn
					best = Vector3i(x, y, 0)
			if outside <= 0.0:
				on_screen.append(at)
				all = all and not p.is_empty() and p["ready"]
			if _veiled.has(at) and not _pieces.has(Vector3i(x, y, 1)):
				_changed[at] = true
			if not _changed.has(at) or not _veiled.has(at):
				continue
			var next: Dictionary = _pieces.get(Vector3i(x, y, 2), {})
			if next.is_empty() or next["stale"]:
				ready = ready and outside > 0.0
				turn = middle.length() + 200.0 + (300.0 + outside if outside > 0.0 else 0.0)
				if turn < least:
					least = turn
					best = Vector3i(x, y, 2)
	if all != whole:
		_show(all)
	if ready and not (_changed.is_empty() and _joining.is_empty()):
		_change_over()
	var hole := on_screen.any(func(at: Vector2i) -> bool: return _held.has(at) and not _pieces.has(Vector3i(at.x, at.y, 1)))
	if hole == _veils_on:
		_show_veils(not hole)
	veils_whole = ready and not hole
	if not _coming_back.is_empty():
		_settle()
	busy = least < INF
	if busy:
		_draw(best)
	_touch(touched, near)
	_light_lantern()


# The see-through walls the second picture has: as that, or live.
func _show_veils(on: bool) -> void:
	_veils_on = on
	_veils.visible = on and not no_veils
	for c in _cameras:
		c.cull_mask = c.cull_mask & ~VEIL if on else c.cull_mask | VEIL


func _show(all: bool) -> void:
	whole = all
	_quads.visible = all
	for c in _cameras:
		c.cull_mask = c.cull_mask & ~LIVE if all else c.cull_mask | LIVE


func _draw(at: Vector3i) -> void:
	var veil := at.z > 0
	if not _pieces.has(at):
		_pieces[at] = _free.pop_back() if not _free.is_empty() else _new_piece()
		_pieces[at]["ready"] = false
		_pieces[at]["mat"].shader = _shader(veil, true)
		_pieces[at]["lit_mat"].shader = _shader(veil, false)
		_pieces[at]["node"].layers = VEILS if veil else STILL
		_pieces[at]["lit"].layers = VEILS if veil else STILL
		_pieces[at]["node"].reparent(_veils if veil else _quads, false)
	var p: Dictionary = _pieces[at]
	p["stale"] = true
	var c := (Vector2(at.x, at.y) + Vector2.ONE * 0.5) * SIDE
	var first := _nearest(Vector2i(at.x, at.y))
	var stones := VEIL if veil else ALL & ~(STUDIO | SHAPE_QUAD | VEIL | SUN | LAMPS)
	_eyes[0].cull_mask = stones | SUN
	_eyes[1].cull_mask = stones | SHAPE_QUAD
	_eyes[2].cull_mask = stones | LAMPS
	_air.background_color = VEIL_BACK if veil else Color.BLACK
	for eye in _eyes:
		eye.position = _right * c.x + _up * c.y + _ahead * (first - 0.5)
	_shape_mat.set_shader_parameter("d_first", first)
	var whole_piece := Rect2(Vector2(at.x, at.y) * SIDE, Vector2.ONE * SIDE)
	var part := whole_piece
	if veil:                        # no more of it than its walls need: each of its pixels is lit
		var walls: Array = _veiled[Vector2i(at.x, at.y)].values()
		part = walls.reduce(func(a: Rect2, b: Rect2) -> Rect2: return a.merge(b), walls[0]).intersection(whole_piece)
	var corner := Vector2(part.position.x - whole_piece.position.x, whole_piece.end.y - part.end.y) / SIDE
	_tell(p, "part", Vector4(corner.x, corner.y, part.size.x / SIDE, part.size.y / SIDE))
	for v: SubViewport in [_studio, _shaper, _glower]:
		v.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not p["ready"]:
		p["node"].position = _right * c.x + _up * c.y + _ahead * (first + _range() * 0.5)
		_tell(p, "d_first", first)
	_drawing = at
	made += 1


func _tell(p: Dictionary, what: String, value: Variant) -> void:
	for m: ShaderMaterial in [p["mat"], p["lit_mat"]]:
		m.set_shader_parameter(what, value)


# The four kinds of a piece, from the same source: with holes or without, with Godot's lights or without.
static func _shader(veil: bool, plain: bool) -> Shader:
	var kind := [veil, plain]
	if not _shaders.has(kind):
		var sh := Shader.new()
		sh.code = SH_PIECE.code.replace("render_mode ", ("#define STILL_VEIL\n" if veil else "") + ("#define STILL_PLAIN\nrender_mode unshaded, " if plain else "render_mode "))
		_shaders[kind] = sh
	return _shaders[kind]


# A quad a tile; the shader puts them where they belong, and those that are not shown into one point.
static func _tile_mesh() -> ArrayMesh:
	if _tiles == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in TILES * TILES:
			var at := Vector2(i % TILES, i / TILES)
			for c: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				var uv := (at + c) / TILES
				st.set_uv(uv)
				st.set_uv2(Vector2(i, 0.0))
				st.set_normal(Vector3.BACK)
				st.add_vertex(Vector3((uv.x - 0.5) * SIDE, (0.5 - uv.y) * SIDE, 0.0))
		st.index()
		_tiles = st.commit()
	return _tiles


func _new_piece() -> Dictionary:
	var size := PX + MARGIN * 2
	var p := {"mat": ShaderMaterial.new(), "lit_mat": ShaderMaterial.new(), "rids": [RID(), RID(), RID()], "tex": [Texture2DRD.new(), Texture2DRD.new(), Texture2DRD.new()],
		"tiles": 0, "ready": false, "stale": true}
	for v: Array in [["d_range", _range()], ["side", SIDE], ["inside", Vector2(PX, MARGIN) / size], ["around", _around], ["key_from", _key_from], ["key_energy", _key]]:
		_tell(p, v[0], v[1])
	p["mat"].set_shader_parameter("tiles", _halves(EVERY))
	p["lit_mat"].set_shader_parameter("tiles", _halves(0))
	for kind: Array in [["node", "mat"], ["lit", "lit_mat"]]:
		var q := MeshInstance3D.new()
		q.mesh = _tile_mesh()
		q.custom_aabb = AABB(Vector3(-SIDE, -SIDE, -_range()) * 0.5, Vector3(SIDE, SIDE, _range()))   # Godot finds its lights by it
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.material_override = p[kind[1]]
		q.visible = false
		p[kind[0]] = q
	var node: MeshInstance3D = p["node"]
	node.basis = Basis(_right, _up, -_ahead)
	node.add_child(p["lit"])
	_quads.add_child(node)
	RenderingServer.call_on_render_thread(func() -> void:
		var rd := RenderingServer.get_rendering_device()
		if rd == null:
			return      # headless: a test
		var f := RDTextureFormat.new()
		f.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
		f.width = size
		f.height = size
		f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
		for i in 3:
			p["rids"][i] = rd.texture_create(f, RDTextureView.new())
			p["tex"][i].texture_rd_rid = p["rids"][i])
	for i in 3:
		_tell(p, TEXTURES[i], p["tex"][i])
	return p


# What the studio drew in the last frame, from its three targets into the piece's own textures: on the graphics chip, no wait.
func _keep(at: Vector3i) -> void:
	var p: Dictionary = _pieces[at]
	var from := [_studio, _shaper, _glower].map(func(v: SubViewport) -> RID: return v.get_texture().get_rid())
	RenderingServer.call_on_render_thread(func() -> void:
		var rd := RenderingServer.get_rendering_device()
		if rd == null:
			return
		for i in 3:
			rd.texture_copy(RenderingServer.texture_get_rd_texture(from[i]), p["rids"][i], Vector3.ZERO, Vector3.ZERO,
					Vector3(PX + MARGIN * 2, PX + MARGIN * 2, 1), 0, 0, 0, 0))
	p["ready"] = true
	p["stale"] = false
	p["node"].visible = at.z == 0           # a veil waits for the others


# The level is drawn live again.
func _exit_tree() -> void:
	for g: Node3D in _in:
		if is_instance_valid(g):
			g.set("layers", _in[g]["layers"])
		RenderingServer.free_rid(_in[g]["copy"])
	_in.clear()
	for c in _cameras:
		if is_instance_valid(c):
			c.cull_mask |= LIVE | VEIL | VEILS
	for l: Variant in _lamps.keys() + [_lantern]:
		if is_instance_valid(l):
			l.light_cull_mask |= STILL | VEILS
	var all: Array = _pieces.values() + _free
	for p: Dictionary in all:
		for what: String in TEXTURES:
			_tell(p, what, null)
		for t: Texture2DRD in p["tex"]:
			t.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(func() -> void:
		for p: Dictionary in all:
			for r: RID in p["rids"]:
				if r.is_valid():
					RenderingServer.get_rendering_device().free_rid(r))
	_pieces.clear()
	_free.clear()
