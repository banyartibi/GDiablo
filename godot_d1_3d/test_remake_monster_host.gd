extends SceneTree

# Remake Cathedral monsters, Task 4 (docs/superpowers/plans/2026-12-13-remake-cathedral-monsters-spells.md): the
# monster host makes, drives and frees figures by engine id, rebuilds on a type change, leaves unknown and not yet
# enabled families to the 2D sprite, and keeps a fading Hidden drawn.

const Host = preload("res://scripts/remake/monster/monster_host.gd")
const Families = preload("res://scripts/remake/monster/monster_families.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")
const Silhouette = preload("res://scripts/remake/silhouette.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _m(id: int, t: int, extra := {}) -> Dictionary:
	var d := {"id": id, "type": t, "world": Vector3(10, 0, 10), "dir": 0, "action": "STAND", "anim_frame": 1, "is_visible": true}
	d.merge(extra, true)
	return d

func _initialize() -> void:
	var h := Host.new()
	root.add_child(h)
	# a figure still loading leaves its monster to the 2D sprite; it comes when it is there
	h.focus = Vector3(10, 0, 10)
	h.update(0.016, [_m(1, 0)])
	if not Store._data.has("zombie") and h.drawn_ids().size() != 0:
		_fail("a Zombie whose figure is not loaded yet stays 2D")
	for i in 600:
		h.update(0.016, [_m(1, 0)])
		if h.figures.has(1):
			break
		await process_frame
	if not h.figures.has(1):
		_fail("the Zombie's figure never came")
	for t in 138:                     # the rest of this test looks at the host, not at the loading
		var fam: Dictionary = Families.family_of(t)
		if not fam.is_empty():
			Store.data(fam["family"])
	await process_frame   # the root's children enter the tree on the first frame
	h.focus = Vector3(10, 0, 10)
	h.update(0.016, [_m(1, 0), _m(2, 4), _m(3, 28), _m(4, 8)])
	var ids := h.drawn_ids()
	if ids.size() != 3 or not ids.has(1) or not ids.has(2) or not ids.has(4):
		_fail("zombie, Fallen and skeleton drawn, the unknown type left to 2D: %s" % str(ids))
	h.focus = load("res://scripts/remake/remake_projection.gd").hero_world(20.0, 30.0)
	# plan item 88: one that stands in the engine's full dark is posed in every eighth frame only, but keeps its place
	h.focus = Vector3(10, 0, 10)
	var posed := 0
	for i in 16:
		var at := Vector3(10.0 + i * 0.01, 0, 10)
		h.update(0.016, [_m(1, 0, {"dark": true, "anim_frame": 100 + i, "world": at}), _m(2, 4), _m(4, 8)])
		posed += 1 if h.figures[1]._frame == 100 + i else 0
		if h.figures[1].position != at:
			_fail("a monster in the dark must keep its place")
	if posed != 2:
		_fail("a monster in the dark was posed in %d of 16 frames, not in 2" % posed)
	h.update(0.016, [_m(1, 0, {"anim_frame": 7}), _m(2, 4), _m(4, 8)])
	if h.figures[1]._frame != 7:
		_fail("in the light it is posed at once")
	# owner, 2026-12-27: the walls stay solid, and who stands behind one shows through it: an enemy red, the hero's own demons blue
	var shape := func(id: int) -> Variant:
		var o := h.figures[id].body.mesh.material_overlay as ShaderMaterial
		return o.get_shader_parameter("xray_color") if o != null and o.shader == Silhouette.SHADER else null
	h.update(0.016, [_m(1, 0, {"covered": true}), _m(2, 4, {"covered": true, "own": true}), _m(4, 8)])
	if shape.call(1) != Silhouette.ENEMY or shape.call(2) != Silhouette.OWN or shape.call(4) != null:
		_fail("behind a wall an enemy is red, his own blue, in the open nobody: %s" % str([shape.call(1), shape.call(2), shape.call(4)]))
	if Silhouette.OWN.b <= Silhouette.OWN.r or Silhouette.ENEMY.r <= Silhouette.ENEMY.b:
		_fail("the colours are blue and red")
	h.update(0.016, [_m(1, 0, {"covered": true, "dark": true}), _m(2, 4, {"covered": true}), _m(4, 8, {"covered": true, "is_visible": false})])
	if shape.call(1) != null or shape.call(4) != null or shape.call(2) != Silhouette.ENEMY:
		_fail("what the hero cannot see is not given away, and one that is set free is an enemy")
	var glow := ShaderMaterial.new()                # Demonic Fury's glow lies on the same body
	h.figures[2].set_glow(glow)
	var both := h.figures[2].body.mesh.material_overlay as ShaderMaterial
	if both == null or both.shader != glow.shader or both.next_pass == null or (both.next_pass as ShaderMaterial).shader != Silhouette.SHADER:
		_fail("in his fury he shows through a wall too")
	h.update(0.016, [_m(1, 0), _m(2, 4), _m(4, 8)])
	if h.figures[2].body.mesh.material_overlay != glow:
		_fail("in the open only the glow is left")
	h.figures[2].set_glow(null)
	if h.figures[2].body.mesh.material_overlay != null:
		_fail("and then nothing")
	# owner, 2026-12-24 (41 frames a second in a crowd): a crowd poses 30 times a second, still more than the engine's 20,
	# and moves in every frame; a few monsters pose in every frame
	for few: bool in [true, false]:
		var n := Host.CROWD if few else Host.CROWD + 6
		var times := {}
		for i in 8:
			var crowd := []
			for id in range(100, 100 + n):
				crowd.append(_m(id, 0, {"anim_frame": 200 + i, "world": Vector3(10.0 + i * 0.01, 0, 10)}))
			h.update(1.0 / 60.0, crowd)
			for id in range(100, 100 + n):
				if h.figures[id].position != Vector3(10.0 + i * 0.01, 0, 10):
					_fail("a monster of a crowd moves in every frame")
				if i >= 2 and h.figures[id]._frame == 200 + i:
					times[id] = int(times.get(id, 0)) + 1
		for id in range(100, 100 + n):
			if int(times.get(id, 0)) != (6 if few else 3):
				_fail("one of %d monsters was posed in %d of 6 frames" % [n, int(times.get(id, 0))])
				break
	h.update(0.016, [_m(1, 0, {"anim_frame": 7}), _m(2, 4), _m(4, 8)])
	h.focus = load("res://scripts/remake/remake_projection.gd").hero_world(20.0, 30.0)
	# corpses: one still figure per cell for a known name, none for an unknown one; gone when the engine drops it
	h.update_corpses([{"tile_x": 20, "tile_y": 30, "dir": 3, "monster_name": "Ghoul"}, {"tile_x": 21, "tile_y": 30, "dir": 0, "monster_name": "Bonehead Keenaxe"}])
	var cells := h.drawn_corpse_cells()
	if cells != [Vector2i(20, 30)] or int(h.corpses[Vector2i(20, 30)].family["variant"]) != 1:
		_fail("without a type: a Ghoul's corpse by its name, an unknown unique left to 2D: %s" % str(cells))
	# plan item 50: with the engine's type a unique lies as its base type (Bonehead Keenaxe: a Corpse Axe, type 9)
	h.update_corpses([{"tile_x": 21, "tile_y": 30, "dir": 0, "monster_name": "Bonehead Keenaxe", "monster_type": 9}])
	if h.drawn_corpse_cells() != [Vector2i(21, 30)] or h.corpses[Vector2i(21, 30)].family["family"] != &"skeleton_axe":
		_fail("a unique's corpse lies as its base type")
	# plan item 51: flesh corpses lie on a blood pool, skeletons on none
	h.update_corpses([{"tile_x": 21, "tile_y": 30, "dir": 0, "monster_name": "Ghoul", "monster_type": 1},
		{"tile_x": 22, "tile_y": 30, "dir": 0, "monster_name": "Skeleton", "monster_type": 8}])
	if h.corpses[Vector2i(21, 30)].find_child("BloodPool", true, false) == null or h.corpses[Vector2i(22, 30)].find_child("BloodPool", true, false) != null:
		_fail("a Ghoul lies in blood, a skeleton does not")
	h.update_corpses([])
	if not h.corpses.is_empty():
		_fail("a corpse the engine drops is gone")
	h.focus = Vector3(10, 0, 10)
	# the same id comes back as another family: a new figure of that family
	var before: Node = h.figures[1]
	h.update(0.016, [_m(1, 12), _m(2, 4)])
	if h.figures[1] == before or h.figures[1].family["family"] != &"fallen_sword":
		_fail("id 1 must be rebuilt as a Fallen with a sword")
	# an id the engine no longer lists is gone
	h.update(0.016, [_m(2, 4)])
	if h.figures.has(1):
		_fail("id 1 is no longer listed: its figure must go")
	# a monster beyond the view radius gets no figure (and loses the one it had)
	h.focus = Vector3(10, 0, 10)
	h.update(0.016, [_m(2, 4), _m(5, 0, {"world": Vector3(40, 0, 10)})])
	if h.figures.has(5) or not h.figures.has(2):
		_fail("only monsters within the view radius are drawn")
	# Hidden fades while invisible and stays drawn until it is gone
	h.update(0.016, [_m(9, 29)])
	for i in 20:
		h.update(1.0 / 60.0, [_m(9, 29, {"is_visible": false})])
	var hid = h.figures.get(9, null)
	if hid == null or not h.drawn_ids().has(9) or hid.fade >= 1.0:
		_fail("a fading Hidden stays drawn while it fades")
	# Hell: Diablo drawn; a quest unique by its engine name in its own colours, as a live figure and as a corpse
	h.update(0.016, [_m(50, 112), _m(51, 115), _m(52, 114), _m(53, 124), _m(54, 117), _m(55, 123)])
	for id in [50, 51, 52, 53, 54, 55]:
		if not h.drawn_ids().has(id):
			_fail("Hive monster %d is drawn in 3D" % id)
	h.update(0.016, [_m(60, 137), _m(61, 129), _m(62, 127), _m(63, 33), _m(64, 134)])
	for id in [60, 61, 62, 63, 64]:
		if not h.drawn_ids().has(id):
			_fail("Crypt monster %d is drawn in 3D" % id)
	h.update(0.016, [_m(43, 109)])
	if not h.drawn_ids().has(43):
		_fail("the Golem (plan item 58) is drawn in 3D")
	h.update(0.016, [_m(40, 110), _m(41, 95, {"name": "Warlord of Blood"}), _m(42, 95, {"name": "Steel Lord"})])
	if not h.drawn_ids().has(40) or h.figures[41].body.mesh.material_override == h.figures[42].body.mesh.material_override:
		_fail("Diablo is drawn; the Warlord of Blood in his own colours, a plain Steel Lord not")
	h.update(0.016, [_m(20, 46), _m(21, 52), _m(22, 60), _m(23, 64), _m(24, 81), _m(25, 105), _m(26, 56)])
	var cat := h.drawn_ids()
	for id in [20, 21, 22, 23, 24, 25]:
		if not cat.has(id):
			_fail("Catacombs monster %d is drawn in 3D" % id)
	h.update(0.016, [_m(30, 76), _m(31, 85), _m(32, 89), _m(33, 93), _m(34, 101), _m(35, 73)])
	var cav := h.drawn_ids()
	for id in [30, 31, 32, 33, 34]:
		if not cav.has(id):
			_fail("Caves monster %d is drawn in 3D" % id)
	if cav.has(35):
		_fail("a Flame Lord (never spawned, no family) stays 2D")
	h.update(0.016, [_m(20, 46), _m(21, 52), _m(22, 60), _m(23, 64), _m(24, 81), _m(25, 105), _m(26, 56)])
	if cat.has(26):
		_fail("a Wyrm (never spawned, no family) stays 2D")
	h.focus = load("res://scripts/remake/remake_projection.gd").hero_world(20.0, 30.0)
	h.update_corpses([{"tile_x": 20, "tile_y": 30, "dir": 2, "monster_name": "Toad Demon", "monster_type": 54}])
	if h.drawn_corpse_cells() != [Vector2i(20, 30)] or h.corpses[Vector2i(20, 30)].family["family"] != &"overlord":
		_fail("a Toad Demon's corpse lies as the Overlord family")
	h.update_corpses([])
	h.focus = Vector3(10, 0, 10)
	# plan item 67: with the layer's camera the screen (plus SCREEN_MARGIN) decides, not the 16-unit radius
	var Proj = load("res://scripts/remake/remake_projection.gd")
	var svp := SubViewport.new()
	svp.size = Vector2i(1920, 1080)
	root.add_child(svp)
	var cam := Camera3D.new()
	svp.add_child(cam)
	await process_frame
	Proj.configure_camera(cam, Vector2i(1920, 1080), 1.0, Vector3(10, 0, 10))
	h.camera = cam
	var far_on_screen := Vector3(10, 0, 10)
	var step := Vector3(1, 0, -1).normalized()   # walk sideways on the screen until past the old radius
	var probe := Vector3(10, 0, 10)
	for i in 200:
		probe += step * 0.25
		if Vector2(probe.x - 10.0, probe.z - 10.0).length() > Host.VIEW_RADIUS + 1.0 and Proj.on_screen(cam, probe, 0.0):
			far_on_screen = probe
			break
	if far_on_screen == Vector3(10, 0, 10):
		_fail("test setup: no on-screen point beyond the old radius at 1920x1080")
	# asked once a frame instead of once a figure, the camera gives the same answers
	for look: Array in [[1.0, 0.1, 3.0], [0.6, 0.0, 1.0], [2.0, 0.1, 1.0]]:
		Proj.configure_camera(cam, Vector2i(1920, 1080), look[0], Vector3(61.3, 0, 44.8))
		var screen = Proj.Screen.new(cam, look[1], look[2])
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var inside := 0
		for i in 400:
			var w := Vector3(61.3 + rng.randf_range(-40, 40), rng.randf_range(0, 2), 44.8 + rng.randf_range(-40, 40))
			var want: bool = Proj.on_screen(cam, w, look[1], look[2])
			inside += 1 if want else 0
			if screen.has(w) != want:
				_fail("%s at zoom %.1f: on the screen %s, the quick way says otherwise" % [str(w), look[0], str(want)])
				break
		if inside < 10 or inside > 390:
			_fail("test setup: %d of 400 points on the screen" % inside)
	Proj.configure_camera(cam, Vector2i(1920, 1080), 1.0, Vector3(10, 0, 10))
	h.update(0.016, [_m(11, 0, {"world": far_on_screen}), _m(12, 0, {"world": Vector3(400, 0, 400)})])
	if not h.figures.has(11) or h.figures.has(12):
		_fail("on screen beyond the old radius is drawn, far off screen is not: %s" % str(h.figures.keys()))
	h.camera = null
	svp.queue_free()
	h.clear()
	if not h.figures.is_empty():
		_fail("clear() frees every figure")
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_remake_monster_host")
	quit(0)
