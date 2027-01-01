class_name RemakeProjection
extends RefCounted

# The Diablo projection for the Definitive look's 3D cameras.
#
# 1 world unit = 1 cell. Cell (x, y) is world (x, 0, y); the engine draws it at screen
# ((x - y) * 32, (x + y) * 16) world pixels (native_25d_view.gd tile_pos). That is a 2:1 dimetric view:
# yaw 45 deg, pitch 30 deg (sin 30 = 0.5 halves the depth axis), 32 * sqrt(2) world pixels per unit
# across the camera plane, and cos 30 of that per unit of height.

const PX_PER_UNIT := 45.254834          # 32 * sqrt(2)
const PITCH_DEG := 30.0
const YAW_DEG := 45.0
const HEIGHT_PX_PER_UNIT := 39.191836   # PX_PER_UNIT * cos(30 deg)
const CAMERA_DISTANCE := 100.0          # orthographic: decides near/far clipping (the whole 112-cell Town at the widest zoom) and shadow split spread

# A phone's camera hangs only as high as it must, and sees no farther than it must (plan item 88, stage 5). For an
# orthographic camera Godot works out the shadows of the sun and of the dungeons' key light for all it could see from its near
# to its far plane, and takes no notice of directional_shadow_max_distance: with 200 cells of that, two thirds of a level's
# draws were shadows of walls far outside the screen.
# The PC's camera stays where it is (Town's haze is tuned for that), but since 0.3.4 its near and far plane lie as close to what the screen
# shows: the same shadow map for a third of the cells, so a figure's legs have a shadow too.
const TALLEST := 12.0                   # a church tower whose foot is under the screen's lower edge
const CLOSE_STEP := 8.0                 # so the shadows keep still while the zoom moves a little
static var close_camera := false        # RenderQuality.is_mobile(), set by the two layers

static func camera_distance(cam_size: float) -> float:
	if not close_camera:
		return CAMERA_DISTANCE
	return minf(ceilf((cam_size * 0.5 / tan(deg_to_rad(PITCH_DEG)) + TALLEST * 2.0) / CLOSE_STEP) * CLOSE_STEP, CAMERA_DISTANCE)

## How far from the camera the last ground on the screen is, and a little more.
static func camera_far(cam_size: float) -> float:
	return camera_distance(cam_size) + ceilf((cam_size * 0.5 / tan(deg_to_rad(PITCH_DEG)) + 2.0) / CLOSE_STEP) * CLOSE_STEP

## And where the nearest thing on it begins: the phone's camera hangs there already.
static func camera_near(cam_size: float) -> float:
	if close_camera:
		return 0.05
	return maxf(CAMERA_DISTANCE - ceilf((cam_size * 0.5 / tan(deg_to_rad(PITCH_DEG)) + TALLEST * 2.0) / CLOSE_STEP) * CLOSE_STEP, 0.05)

static func cell_to_world(cell: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(cell.x, height, cell.y)

# Screen offset in world pixels (y down), relative to the world origin.
static func world_to_screen_px(p: Vector3) -> Vector2:
	return Vector2((p.x - p.z) * 32.0, (p.x + p.z) * 16.0 - p.y * HEIGHT_PX_PER_UNIT)

# --- The 2D game view (native_25d_view.gd) ---
# The 2D view puts a cell's south vertex at ((x - y) * 32, (x + y) * 16 + 16), so its centre is at
# ((x - y) * 32, (x + y) * 16). Here cell (x, y) covers [x, x+1] x [y, y+1], centre (x + 0.5, y + 0.5):
# 2D view = world_to_screen_px(world) - (0, 16).

static func world_to_view2d(w: Vector3) -> Vector2:
	return world_to_screen_px(w) - Vector2(0.0, 16.0)

# The ground point (y = 0) under a 2D view position.
static func view2d_to_ground(s: Vector2) -> Vector3:
	var a := s.x / 32.0             # x - z
	var b := (s.y + 16.0) / 16.0    # x + z
	return Vector3((a + b) * 0.5, 0.0, (b - a) * 0.5)

const NO_MOUND := Vector2(-1000.0, -1000.0)
# Where the floor rises: the checkpoint's stone (checkpoint_stone.gd). Its middle, and where one begins to step up, where one stands
# on top, how high that is.
static var mound := NO_MOUND
static var mound_rises := Vector3.ONE

static func no_mound() -> void:
	mound = NO_MOUND

# The engine's continuous position of whoever stands or lies on the floor (cell units) as a world point at the cell centre.
static func hero_world(pos_x: float, pos_y: float) -> Vector3:
	var far := Vector2(pos_x + 0.5, pos_y + 0.5).distance_to(mound)
	return Vector3(pos_x + 0.5, mound_rises.z * smoothstep(mound_rises.x, mound_rises.y, far) if far < mound_rises.x else 0.0, pos_y + 0.5)

# Match a 3D camera to the 2D view's Camera2D (position in 2D view px, uniform zoom).
static func sync_camera_to_2d(cam: Camera3D, viewport_px: Vector2i, zoom: float, cam2d_pos: Vector2) -> void:
	configure_camera(cam, viewport_px, zoom, view2d_to_ground(cam2d_pos))

# Orthographic camera looking at `focus` from the +X +Z side, 30 deg down, texel_scale texels per world pixel.
static func configure_camera(cam: Camera3D, viewport_px: Vector2i, texel_scale: float, focus: Vector3) -> void:
	var pitch := deg_to_rad(PITCH_DEG)
	var yaw := deg_to_rad(YAW_DEG)
	var back := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))   # from focus to camera
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = float(viewport_px.y) / (PX_PER_UNIT * texel_scale)
	cam.near = camera_near(cam.size)
	cam.far = camera_far(cam.size)
	var xf := Transform3D(Basis.looking_at(-back, Vector3.UP), focus + back * camera_distance(cam.size))
	if cam.is_inside_tree():
		cam.global_transform = xf
	else:
		cam.transform = xf

## Plan item 67: is a figure standing at world point `w` on the visible screen, grown by `margin` (fraction of the
## screen on every side; the owner asked for 5-10 % so a figure is built before it walks or scrolls in)? Tests the
## feet and a point `height` units above them, so a tall monster whose feet are just below the screen still counts.
## The screen is the camera's own viewport (unproject_position works in its pixels).
static func on_screen(cam: Camera3D, w: Vector3, margin: float = 0.1, height: float = 3.0) -> bool:
	var view_px := cam.get_viewport().get_visible_rect().size
	var grow := view_px * margin
	var rect := Rect2(-grow, view_px + grow * 2.0)
	return rect.has_point(cam.unproject_position(w)) or rect.has_point(cam.unproject_position(w + Vector3(0.0, height, 0.0)))


## on_screen() for many points in one frame (a crowd, a hundred missiles): the camera is asked once. An orthographic picture is
## a flat map of the world, so every point is a sum of three steps from one.
class Screen extends RefCounted:
	var _rect: Rect2
	var _from: Vector3
	var _at: Vector2
	var _x: Vector2
	var _y: Vector2
	var _z: Vector2
	var _top: Vector2

	func _init(cam: Camera3D, margin := 0.1, height := 3.0) -> void:
		var view_px := cam.get_viewport().get_visible_rect().size
		_rect = Rect2(-view_px * margin, view_px * (1.0 + margin * 2.0))
		_from = cam.global_position - cam.global_basis.z * (cam.near + cam.far) * 0.5
		_at = cam.unproject_position(_from)
		_x = cam.unproject_position(_from + Vector3.RIGHT) - _at
		_y = cam.unproject_position(_from + Vector3.UP) - _at
		_z = cam.unproject_position(_from + Vector3.BACK) - _at
		_top = _y * height

	func has(w: Vector3) -> bool:
		var d := w - _from
		var p := _at + _x * d.x + _y * d.y + _z * d.z
		return _rect.has_point(p) or _rect.has_point(p + _top)
