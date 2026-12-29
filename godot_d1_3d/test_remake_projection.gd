extends SceneTree

# Remake M0 Task 1 (docs/superpowers/plans/2026-12-03-remake-m0-style-frame.md):
# the Diablo projection for 3D cameras. 1 world unit = 1 cell; cell (x, y) is world (x, 0, y) and lands
# on screen at ((x - y) * 32, (x + y) * 16) world pixels, exactly like native_25d_view.gd's tile_pos.
# A sign or axis slip here would mirror or rotate the redrawn Tristram against the engine's map.

const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

# how far the camera is from the world's middle
# 0.3.4: Godot spreads a light's shadow map over all between the near and the far plane. The PC's camera stays at its 100 cells, its planes lie
# close to what the screen shows: with 200 cells between them the shadow of a leg was thinner than a dot of the map.
func _check_reach(cam: Camera3D, px: Vector2i, scale: float) -> void:
	RemakeProjection.close_camera = false
	RemakeProjection.configure_camera(cam, px, scale, Vector3(40.0, 0.0, 40.0))
	var half := cam.size * 0.5
	for up: float in [-half - 12.0 * cos(deg_to_rad(30.0)), half]:
		var foot: Vector3 = Vector3(40.0, 0.0, 40.0) - Vector3(1.0, 0.0, 1.0).normalized() * (up / sin(deg_to_rad(30.0)))
		for h: float in [0.0, 12.0]:
			var depth: float = -(cam.transform.affine_inverse() * (foot + Vector3(0.0, h, 0.0))).z
			if depth < cam.near or (h == 0.0 and depth > cam.far):
				_fail("PC %s x%.1f: a thing at %.1f, %.0f high, is at depth %.1f of %.1f to %.1f" % [px, scale, up, h, depth, cam.near, cam.far])
	var most := 2.0 * half / tan(deg_to_rad(30.0)) + 45.0
	if cam.far - cam.near > most:
		_fail("PC %s x%.1f: shadows for %.0f cells, %.0f are enough" % [px, scale, cam.far - cam.near, most])


func to_far(cam: Camera3D) -> float:
	return cam.transform.origin.length()

func _near2(a: Vector2, b: Vector2, eps: float) -> bool:
	return absf(a.x - b.x) <= eps and absf(a.y - b.y) <= eps

func _initialize() -> void:
	# 1. world axes land on the engine's screen axes
	var cases := {
		Vector3(1, 0, 0): Vector2(32, 16),
		Vector3(0, 0, 1): Vector2(-32, 16),
		Vector3(0, 1, 0): Vector2(0, -39.191836),
	}
	for p in cases:
		var got: Vector2 = RemakeProjection.world_to_screen_px(p)
		if not _near2(got, cases[p], 0.001):
			_fail("world_to_screen_px(%s) = %s, want %s" % [str(p), str(got), str(cases[p])])
	if not _failed:
		print("  PASS: world axes map to (32,16), (-32,16), (0,-39.19)")

	if RemakeProjection.cell_to_world(Vector2(3, 5), 1.5) != Vector3(3, 1.5, 5):
		_fail("cell_to_world(3,5,1.5) should be (3,1.5,5)")

	# 2. the configured camera projects exactly like world_to_screen_px
	var cam := Camera3D.new()
	# not added to the tree: _initialize runs before root is live, and with no parent transform == global
	RemakeProjection.configure_camera(cam, Vector2i(1280, 720), 2.0, Vector3.ZERO)
	if cam.projection != Camera3D.PROJECTION_ORTHOGONAL:
		_fail("camera should be orthogonal")
	if cam.keep_aspect != Camera3D.KEEP_HEIGHT:
		_fail("camera should keep height")
	var want_size := 720.0 / (45.254834 * 2.0)
	if absf(cam.size - want_size) > 0.0001:
		_fail("camera size %f, want %f" % [cam.size, want_size])
	var b: Basis = cam.transform.basis
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for i in 20:
		var p := Vector3(rng.randf_range(-50, 50), rng.randf_range(0, 10), rng.randf_range(-50, 50))
		var cam_px: Vector2 = Vector2(p.dot(b.x), -p.dot(b.y)) * RemakeProjection.PX_PER_UNIT
		var want: Vector2 = RemakeProjection.world_to_screen_px(p)
		if not _near2(cam_px, want, 0.01):
			_fail("camera projects %s to %s, world_to_screen_px gives %s" % [str(p), str(cam_px), str(want)])
			break
	if b.z.x <= 0.0 or b.z.z <= 0.0 or absf(b.z.y - 0.5) > 0.001:
		_fail("camera should look from the +X +Z side, pitched 30 deg down; basis.z = %s" % str(b.z))
	# Plan item 88, stage 5: a phone's camera hangs lower, and still sees all of the screen's ground and what stands on it
	var far_away := to_far(cam)
	for px in [Vector2i(2400, 1080), Vector2i(1280, 720), Vector2i(2048, 1536)]:
		for scale: float in [0.6, 1.0, 1.7, 3.0]:
			_check_reach(cam, px, scale)
			RemakeProjection.close_camera = true
			RemakeProjection.configure_camera(cam, px, scale, Vector3(40.0, 0.0, 40.0))
			var d := RemakeProjection.camera_distance(cam.size)
			var half := cam.size * 0.5
			for up: float in [-half - 12.0 * cos(deg_to_rad(30.0)), half]:      # the foot of a tower under the lower edge, and the upper edge
				var foot: Vector3 = Vector3(40.0, 0.0, 40.0) - Vector3(1.0, 0.0, 1.0).normalized() * (up / sin(deg_to_rad(30.0)))
				for h: float in [0.0, 12.0]:
					var depth: float = -(cam.transform.affine_inverse() * (foot + Vector3(0.0, h, 0.0))).z
					if depth < cam.near or (h == 0.0 and depth > cam.far):
						_fail("%s x%.1f: a thing at %.1f, %.0f high, is at depth %.1f of %.2f to %.0f" % [px, scale, up, h, depth, cam.near, cam.far])
			if scale >= 1.0 and px.y <= 1080 and (d > 56.0 or cam.far > 90.0):
				_fail("%s x%.1f: the phone's camera hangs at %.0f and sees %.0f" % [px, scale, d, cam.far])
			RemakeProjection.close_camera = false
	RemakeProjection.configure_camera(cam, Vector2i(1280, 720), 2.0, Vector3.ZERO)
	if not is_equal_approx(to_far(cam), far_away):
		_fail("the PC's camera is where it was")
	# a 20-unit-tall object at the focus must sit between the near and far planes
	var to_focus: float = cam.transform.origin.dot(b.z)   # camera distance from the focus (at the origin) along the view axis
	if to_focus - 20.0 < cam.near or to_focus + 10.0 > cam.far:   # it rises towards the camera; what lies deeper than the ground is a pit or a stair
		_fail("focus at depth %f does not fit a 20-unit object within near %f / far %f" % [to_focus, cam.near, cam.far])
	if not _failed:
		print("  PASS: configured camera matches the Diablo projection")

	cam.free()

	# 3. the 2D view's coordinates (native_25d_view.gd): cell centre (x, y) at ((x - y) * 32, (x + y) * 16)
	for c in [Vector2i(0, 0), Vector2i(10, 3), Vector2i(57, 80), Vector2i(111, 0)]:
		var w: Vector3 = RemakeProjection.hero_world(float(c.x), float(c.y))
		var want2 := Vector2(float(c.x - c.y) * 32.0, float(c.x + c.y) * 16.0)
		var got2: Vector2 = RemakeProjection.world_to_view2d(w)
		if not _near2(got2, want2, 0.001):
			_fail("cell %s centre maps to %s in the 2D view, want %s" % [str(c), str(got2), str(want2)])
	for i in 20:
		var p := Vector3(rng.randf_range(0, 112), 0.0, rng.randf_range(0, 112))
		var back: Vector3 = RemakeProjection.view2d_to_ground(RemakeProjection.world_to_view2d(p))
		if back.distance_to(p) > 0.001:
			_fail("view2d_to_ground does not invert world_to_view2d: %s -> %s" % [str(p), str(back)])
			break
	# a camera synced to the 2D camera puts the 2D camera's centre in the middle of the 3D view
	var cam2 := Camera3D.new()
	var s2 := Vector2(-480.0, 1712.0)
	RemakeProjection.sync_camera_to_2d(cam2, Vector2i(2560, 1440), 1.5, s2)
	if absf(cam2.size - 1440.0 / (RemakeProjection.PX_PER_UNIT * 1.5)) > 0.0001:
		_fail("synced camera size %f, want %f" % [cam2.size, 1440.0 / (RemakeProjection.PX_PER_UNIT * 1.5)])
	var g: Vector3 = RemakeProjection.view2d_to_ground(s2)
	var rel: Vector3 = g - cam2.transform.origin
	var cb: Basis = cam2.transform.basis
	if absf(rel.dot(cb.x)) > 0.001 or absf(rel.dot(cb.y)) > 0.001:
		_fail("the 2D camera's centre %s lands off the 3D view centre (%f, %f)" % [str(s2), rel.dot(cb.x), rel.dot(cb.y)])
	cam2.free()
	if not _failed:
		print("  PASS: 2D view mapping and camera sync")

	if _failed:
		quit(1)
	else:
		print("ALL PASS: test_remake_projection")
		quit(0)
