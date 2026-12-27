extends SceneTree

# Remake heroes, Task 7 (.superpowers/sdd/2026-12-06-remake-heroes/task-7-brief.md): the shared character
# atlas. One SubViewport and one orthographic camera at Diablo's projection; characters in slots, each slot a
# pixel region of the atlas texture that a 2D sprite shows. The slot must hold every pose (the widest attack
# and the death fall included, a two-handed sword in hand, all 8 facings), slots never overlap, LOD 1 slots
# are half size, and dispose() frees everything.

const RemakeCharacterAtlas = preload("res://scripts/remake/character/remake_character_atlas.gd")
const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const RemakeGearState = preload("res://scripts/remake/character/remake_gear.gd")
const RemakeAnimator = preload("res://scripts/remake/character/remake_animator.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const RemakeAtlasCrowd = preload("res://scripts/remake/character/remake_atlas_crowd.gd")

const ACTIONS := ["STAND", "WALK", "ATTACK", "RATTACK", "BLOCK", "GOTHIT", "DEATH", "SPELL", "SPELL_LM", "SPELL_QM"]
const SAMPLES := 20

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true


func _initialize() -> void:
	await _test_slot_fits_widest_pose()
	_test_regions_distinct()
	_test_lod_half_size()
	await _test_camera_maps_feet()
	await _test_drive_and_update_mode()
	await _test_atlas_dispose_and_rebuild()
	await _test_crowd()
	if _failed:
		quit(1)
	else:
		print("ALL PASS: test_remake_character_atlas")
		quit(0)


# 1. At MAX_SLOT_PX every vertex of a Warrior holding a two-handed sword, in every action at SAMPLES + 1 times
# and in all 8 facings (DEATH at 1.0 and ATTACK's widest key included), projects inside its region.
func _test_slot_fits_widest_pose() -> void:
	var before := _failed
	var atlas = RemakeCharacterAtlas.new()
	atlas.set_slot_px(RemakeCharacterAtlas.MAX_SLOT_PX)
	var c = RemakeCharacter.new(0)
	var slot: int = atlas.add(c)
	var r: Rect2 = atlas.region(slot)
	if r.size != Vector2(RemakeCharacterAtlas.MAX_SLOT_PX, RemakeCharacterAtlas.MAX_SLOT_PX):
		_fail("LOD 0 region at MAX_SLOT_PX is %s" % str(r.size))
	var feet: Vector2 = r.position + atlas.feet_offset_px(slot)
	var ppu: float = r.size.x / RemakeCharacterAtlas.SLOT_WORLD_SIZE.x
	var cb := _camera_basis()
	var worst := {}
	for row: Array in [["sword_2h", "axe", ""], ["axe_2h", "axe", ""], ["staff", "staff", ""], ["", "bow", "bow"], ["sword", "sword_shield", "shield_large"]]:
		var g := RemakeGearState.new()
		g.right = row[0]
		g.stance = row[1]
		g.left = row[2]
		var model := "%s %s" % [row[1], row[0]]
		c.set_gear(g)
		for action: String in ACTIONS:
			var table: Dictionary = c.library(action, g.stance, false)
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for i in SAMPLES + 1:
				c.apply_pose(RemakeAnimator.sample(table, float(i) / float(SAMPLES)))
				var points := _points(c)
				for dir in 8:
					var turn := Basis(Vector3.UP, RemakeAnimator.dir_to_angle(dir)).transposed()   # the camera's axes seen from the hero
					var right := turn * cb.x
					var up := turn * cb.y
					for p in points:
						var px := feet + Vector2(p.dot(right), -p.dot(up)) * ppu
						lo = lo.min(px)
						hi = hi.max(px)
			var prev: Array = worst.get(action, [Vector2(INF, INF), Vector2(-INF, -INF)])
			worst[action] = [(prev[0] as Vector2).min(lo), (prev[1] as Vector2).max(hi)]
			if lo.x < r.position.x or lo.y < r.position.y or hi.x > r.end.x or hi.y > r.end.y:
				_fail("%s %s: pixels %s .. %s leave the region %s" % [model, action, str(lo), str(hi), str(r)])
	print("    region %s, feet at %s; ATTACK %s, DEATH %s" % [str(r), str(feet), str(worst["ATTACK"]), str(worst["DEATH"])])
	c.free()
	atlas.free()
	if _failed == before:
		print("  PASS: every pose (2h sword, axe, staff, bow, all facings, DEATH and ATTACK included) fits its region")


# 2. 31 slots give 31 distinct regions inside the texture size, none overlapping.
func _test_regions_distinct() -> void:
	var before := _failed
	var atlas = RemakeCharacterAtlas.new()
	atlas.set_slot_px(RemakeCharacterAtlas.MAX_SLOT_PX)
	var slots: Array[int] = []
	for i in 31:
		slots.append(atlas.add(RemakeCharacter.new(i % 6)))
	_check_layout(atlas, slots, "31 LOD 0 slots")
	var ids := {}
	for s in slots:
		ids[s] = true
	if ids.size() != 31:
		_fail("31 adds gave %d distinct slot ids" % ids.size())
	atlas.dispose()
	atlas.free()
	if _failed == before:
		print("  PASS: 31 slots, 31 distinct non-overlapping regions inside the texture")


# 3. LOD 1 slots are half size (feet offset too) and pack with LOD 0 slots without overlap.
func _test_lod_half_size() -> void:
	var before := _failed
	var atlas = RemakeCharacterAtlas.new()
	atlas.set_slot_px(256)
	var slots: Array[int] = []
	var hero: int = atlas.add(RemakeCharacter.new(0), 0)
	slots.append(hero)
	for i in 9:
		slots.append(atlas.add(RemakeCharacter.new(i % 6), 1))
	slots.append(atlas.add(RemakeCharacter.new(2), 0))
	var full: Rect2 = atlas.region(hero)
	var half: Rect2 = atlas.region(slots[1])
	if half.size != full.size * 0.5:
		_fail("LOD 1 region %s is not half of LOD 0 %s" % [str(half.size), str(full.size)])
	if not atlas.feet_offset_px(slots[1]).is_equal_approx(atlas.feet_offset_px(hero) * 0.5):
		_fail("LOD 1 feet offset %s is not half of %s" % [str(atlas.feet_offset_px(slots[1])), str(atlas.feet_offset_px(hero))])
	_check_layout(atlas, slots, "mixed LOD 0 / LOD 1 slots")
	# removing frees the slot and its character; the next add reuses the space
	var gone: int = slots[3]
	var gone_char: Node = atlas.character(gone)
	var gone_region: Rect2 = atlas.region(gone)
	atlas.remove(gone)
	if is_instance_valid(gone_char):
		_fail("remove() should free the slot's character")
	if atlas.region(gone) != Rect2():
		_fail("a removed slot still has a region")
	var again: int = atlas.add(RemakeCharacter.new(0), 1)
	if atlas.region(again) != gone_region:
		_fail("the next LOD 1 add should reuse the freed sub-slot %s, got %s" % [str(gone_region), str(atlas.region(again))])
	# set_slot_px clamps and halves for LOD 1
	atlas.set_slot_px(4096)
	if atlas.region(hero).size.x != RemakeCharacterAtlas.MAX_SLOT_PX:
		_fail("set_slot_px should clamp to MAX_SLOT_PX, region %s" % str(atlas.region(hero)))
	if atlas.region(again).size.x != RemakeCharacterAtlas.MAX_SLOT_PX / 2:
		_fail("LOD 1 at MAX_SLOT_PX should be %d px" % (RemakeCharacterAtlas.MAX_SLOT_PX / 2))
	atlas.dispose()
	atlas.free()
	if _failed == before:
		print("  PASS: LOD 1 regions are half size, pack with LOD 0, and freed sub-slots are reused")


# 4. The real stage: the camera projects each slot's feet (the character's origin) onto its region's feet
# point, and a point 1 unit above the feet lands HEIGHT_PX_PER_UNIT world px higher, scaled to the slot.
func _test_camera_maps_feet() -> void:
	var before := _failed
	var atlas = RemakeCharacterAtlas.new()
	root.add_child(atlas)
	atlas.set_slot_px(192)
	var slots: Array[int] = []
	for i in 6:
		slots.append(atlas.add(RemakeCharacter.new(0), i % 2))
	await process_frame
	var cam: Camera3D = atlas.camera
	for s in slots:
		var c: Node3D = atlas.character(s)
		var want: Vector2 = atlas.region(s).position + atlas.feet_offset_px(s)
		var got: Vector2 = cam.unproject_position(c.global_transform.origin)
		if got.distance_to(want) > 0.5:
			_fail("slot %d: feet project to %s, region feet at %s" % [s, str(got), str(want)])
		var up: Vector2 = cam.unproject_position(c.global_transform.origin + c.global_transform.basis.y.normalized() * c.global_transform.basis.get_scale().y)
		var r: Rect2 = atlas.region(s)
		var want_up: float = RemakeProjection.HEIGHT_PX_PER_UNIT * r.size.y / (RemakeCharacterAtlas.SLOT_WORLD_SIZE.y * RemakeProjection.PX_PER_UNIT)
		if absf((got.y - up.y) - want_up) > 0.5:
			_fail("slot %d: 1 unit of height is %.2f px, want %.2f" % [s, got.y - up.y, want_up])
	if atlas.camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		_fail("the atlas camera should be orthographic")
	var tex: Texture2D = atlas.texture()
	if tex == null:
		_fail("texture() is null")
	atlas.dispose()
	await process_frame
	if _failed == before:
		print("  PASS: the camera puts every slot's feet on its region's feet point")


# 5. drive(): the animator sees the engine's world position, the character stays on its slot pivot; the
# viewport renders only while a slot is live.
func _test_drive_and_update_mode() -> void:
	var before := _failed
	var atlas = RemakeCharacterAtlas.new()
	root.add_child(atlas)
	if atlas.viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		_fail("an empty atlas should not render")
	var s: int = atlas.add(RemakeCharacter.new(0))
	if atlas.viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		_fail("an atlas with a live slot should render every frame")
	var c: Node3D = atlas.character(s)
	for f in 10:
		atlas.drive(s, 0.05, {"action": "WALK", "dir": 0, "is_walking": true, "world": Vector3(10.0 + 0.1 * f, 0.0, 20.0), "town": false})
	if c.position != Vector3.ZERO:
		_fail("drive() should keep the character on its pivot, position %s" % str(c.position))
	var walk_phase: float = (c.get("animator") as RefCounted).get("walk_phase")
	if walk_phase <= 0.0:
		_fail("the animator should advance the walk from the engine's world position (walk_phase %.3f)" % walk_phase)
	if atlas.live_slots() != 1:
		_fail("live_slots() is %d, want 1" % atlas.live_slots())
	atlas.remove(s)
	if atlas.viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		_fail("an atlas emptied by remove() should stop rendering")
	atlas.dispose()
	await process_frame
	if _failed == before:
		print("  PASS: drive() keeps the character on its slot; the viewport renders only with live slots")


# 6. dispose() frees the viewport and every character; a new atlas works afterwards.
func _test_atlas_dispose_and_rebuild() -> void:
	var before := _failed
	var atlas = RemakeCharacterAtlas.new()
	root.add_child(atlas)
	var a: Node = RemakeCharacter.new(0)
	var b: Node = RemakeCharacter.new(3)
	atlas.add(a)
	atlas.add(b, 1)
	var vp: Node = atlas.viewport
	atlas.dispose()
	if is_instance_valid(vp):
		_fail("dispose() should free the viewport")
	if is_instance_valid(a) or is_instance_valid(b):
		_fail("dispose() should free the characters")
	await process_frame
	if is_instance_valid(atlas):
		_fail("a disposed atlas in the tree should free itself")
	var fresh = RemakeCharacterAtlas.new()
	root.add_child(fresh)
	var s: int = fresh.add(RemakeCharacter.new(0))
	if fresh.region(s).size.x <= 0.0 or fresh.texture() == null:
		_fail("a new atlas after dispose() should work (region %s)" % str(fresh.region(s)))
	fresh.dispose()
	await process_frame
	if _failed == before:
		print("  PASS: dispose() frees the viewport and characters; a new atlas works")


# 7. The dev-only REMAKE_CROWD stand-ins: LOD 1 slots of mixed classes, sprites on their slots around the hero,
# walking then attacking; dispose() gives the slots back.
func _test_crowd() -> void:
	var before := _failed
	if RemakeAtlasCrowd.count_from_env() != 0 and OS.get_environment("REMAKE_CROWD") == "":
		_fail("no REMAKE_CROWD should mean no crowd")
	var atlas = RemakeCharacterAtlas.new()
	root.add_child(atlas)
	var parent := Node2D.new()
	root.add_child(parent)
	var crowd = RemakeAtlasCrowd.new()
	var mat := ShaderMaterial.new()
	crowd.build(atlas, parent, 7, mat, func(n: String) -> Sprite2D:
		var s := Sprite2D.new()
		s.name = n
		return s)
	if atlas.live_slots() != 7 or parent.get_child_count() != 7:
		_fail("crowd of 7: %d slots, %d nodes" % [atlas.live_slots(), parent.get_child_count()])
	var hero := Vector3(30.5, 0.0, 40.5)
	var actions := {}
	for f in 150:
		crowd.update(1.0 / 30.0, hero, 16.0, "feet_pad")
		for e in crowd.entries:
			actions[str(e.state["action"])] = true
	for e in crowd.entries:
		if atlas.get_lod(e.slot) != 1:
			_fail("crowd slot %d is not LOD 1" % e.slot)
		var tex := e.sprite.texture as AtlasTexture
		if tex == null or tex.region != atlas.region(e.slot):
			_fail("crowd sprite %d does not show its slot" % e.slot)
		var feet: Vector3 = RemakeProjection.view2d_to_ground(e.node.position - Vector2(0.0, 16.0))
		if Vector2(feet.x - hero.x, feet.z - hero.z).length() > 8.0:
			_fail("crowd member %d stands %s, far from the hero %s" % [e.slot, str(feet), str(hero)])
	if not (actions.has("WALK") and actions.has("ATTACK")):
		_fail("the crowd should walk and attack, saw %s" % str(actions.keys()))
	crowd.dispose()
	if atlas.live_slots() != 0:
		_fail("crowd.dispose() left %d slots" % atlas.live_slots())
	atlas.dispose()
	parent.queue_free()
	await process_frame
	if _failed == before:
		print("  PASS: REMAKE_CROWD stand-ins: LOD 1 slots around the hero, walking and attacking; dispose frees them")


# --- helpers ---

func _check_layout(atlas: Node, slots: Array[int], what: String) -> void:
	var tex_size: Vector2 = Vector2(atlas.viewport.size)
	var bounds := Rect2(Vector2.ZERO, tex_size)
	for i in slots.size():
		var ri: Rect2 = atlas.region(slots[i])
		if ri.size.x <= 0.0 or ri.size.y <= 0.0:
			_fail("%s: slot %d has an empty region" % [what, slots[i]])
		if not bounds.encloses(ri):
			_fail("%s: region %s is outside the texture %s" % [what, str(ri), str(tex_size)])
		for j in range(i + 1, slots.size()):
			var rj: Rect2 = atlas.region(slots[j])
			if ri.intersects(rj):
				_fail("%s: regions %s and %s overlap" % [what, str(ri), str(rj)])


func _camera_basis() -> Basis:
	var pitch := deg_to_rad(RemakeProjection.PITCH_DEG)
	var yaw := deg_to_rad(RemakeProjection.YAW_DEG)
	var back := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
	return Basis.looking_at(-back, Vector3.UP)


# Every 4th point of the posed hero and of what it holds, in the character's space (no frame runs, so the skin is worked out here).
func _points(c: RemakeCharacter) -> PackedVector3Array:
	var out := PackedVector3Array()
	var sk := c.skeleton
	var xf := c.posed()
	var a := c.mesh.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	for i in range(0, v.size(), 4):
		var p := Vector3.ZERO
		for k in 4:
			if w[i * 4 + k] > 0.0:
				p += (xf[b[i * 4 + k]] * (v[i] - c.data.rests[b[i * 4 + k]])) * w[i * 4 + k]
		out.append(p)
	for slot: String in ["grip.R", "grip.L"]:
		var n: MeshInstance3D = c.hand_item(slot)
		if n != null and n.visible:
			var at: Transform3D = xf[sk.find_bone((n.get_parent() as BoneAttachment3D).bone_name)] * n.transform
			var q: PackedVector3Array = n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for i in range(0, q.size(), 4):
				out.append(at * q[i])
	return out
