extends SceneTree

# RemakeCharacter on the baked figures (plan 2026-12-23-indie-figures.md): the engine's gear decides the armour tier, the
# weapon, the shield and the helm shown; every class has every movement; the worn items sit where a hand, an arm or a
# head holds them, in the dungeon and in Tristram; an unchanged state touches no node.

const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const RemakeGearState = preload("res://scripts/remake/character/remake_gear.gd")
const RemakeEngineTables = preload("res://scripts/remake/character/remake_engine_tables.gd")
const RemakeAnimator = preload("res://scripts/remake/character/remake_animator.gd")
const Items = preload("res://scripts/remake/figures/hero_items.gd")
const ItemModels = preload("res://scripts/remake/items/item_models.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _pass(msg: String) -> void:
	if not _failed:
		print("  PASS: " + msg)

func _descendants(top: Node) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [top]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out

func _find(top: Node, wanted: String) -> Node:
	for n in _descendants(top):
		if n.name == wanted:
			return n
	return null

func _ids(top: Node) -> Array[int]:
	var out: Array[int] = []
	for n in _descendants(top):
		out.append(n.get_instance_id())
	out.sort()
	return out

func _bone_of(n: Node) -> String:
	var a := n.get_parent() as BoneAttachment3D if n != null else null
	return a.bone_name if a != null else ""

func _bridge_state() -> Dictionary:
	return {
		"player_class": 0, "gfx_num": 3, "action": "STAND", "anim_frame": 0, "num_frames": 10,
		"ticks_per_frame": 1, "tick_in_frame": 0, "action_frame": 0, "dir": 0, "is_walking": false,
		"hand_l_type": RemakeEngineTables.ITEM_TYPE_SWORD, "hand_l_idx": 1, "hand_l_2h": false,
		"hand_r_type": RemakeEngineTables.ITEM_TYPE_SHIELD, "hand_r_idx": 2, "hand_r_2h": false,
		"world": Vector3(2, 0, 3), "town": false,
	}

func _gear(tier: int, stance: String, right := -1, left := -1, helm := -1) -> RemakeGearState:
	var g := RemakeGearState.new()
	g.tier = tier
	g.stance = stance
	g.right_item = right
	g.left_item = left
	g.right = "sword" if right >= 0 else ""
	g.left = "" if left < 0 else ("shield_small" if Items.is_shield(left) else "bow")
	g.helm = helm
	return g

func _initialize() -> void:
	await _test_default_warrior()
	_test_warrior_skins()
	_test_warlock_emissive()
	_test_warrior_walk()
	_test_gear_state()
	await _test_set_gear()
	await _test_change_mid_action()
	await _test_classes_and_tables()
	_test_item_places()
	await _test_town_and_death()
	await _test_floor()
	await _test_bow_beside_body()
	await _test_flail()
	await _test_host_seam()
	await _test_light_map_sync()
	print("ALL PASS: test_remake_character" if not _failed else "RESULT: FAIL")
	quit(1 if _failed else 0)

# Plan item 152: a flail is a shaft in the hand and a ball that hangs off its end; the Warlock holds it with both hands, in a stance of
# his own. The bag's model, a chain in a loop, is not what he holds.
func _test_flail() -> void:
	const Flail := preload("res://scripts/remake/figures/flail.gd")
	for cls: int in [0, 6]:
		var c := RemakeCharacter.new(cls)
		root.add_child(c)
		await process_frame
		var s := _bridge_state()
		s.merge({"hand_l_type": RemakeEngineTables.ITEM_TYPE_MACE, "hand_l_idx": 141, "hand_l_curs": 131, "hand_r_type": -1, "hand_r_idx": -1, "hand_r_curs": -1,
				"gfx_num": 6, "action": "STAND", "anim_frame": 0, "num_frames": 8, "town": false}, true)
		for i in 240:
			c.drive(1.0 / 60.0, s)
		var head: Flail = c.get_node_or_null("FlailHead")
		if head == null or _bone_of(c.hand_item("grip.R")) != "grip.R":
			_fail("class %d: no flail in the hand" % cls)
			continue
		if head.global_basis.y.y < 0.97:
			_fail("class %d: at rest the chain hangs down, not to %s" % [cls, -head.global_basis.y])
		var hands := [c.skeleton.get_bone_global_pose(c.skeleton.find_bone("grip.R")), c.skeleton.get_bone_global_pose(c.skeleton.find_bone("grip.L"))]
		var along: Vector3 = (hands[0] as Transform3D).affine_inverse() * (hands[1] as Transform3D).origin
		var both := along.z > 0.2 and Vector2(along.x, along.y).length() < 0.06 and along.z < -Flail.BOTH_HANDS.x
		if both != (cls == 6):
			_fail("class %d: the left hand is at %s from the right one along the shaft, both hands on it: %s" % [cls, along, both])
		var far := 0.0
		var low := 9.0
		s.merge({"action": "ATTACK", "num_frames": 16, "action_frame": 12 if cls == 6 else 9}, true)
		for f in 48:
			s["anim_frame"] = f / 3
			c.drive(1.0 / 60.0, s)
			var ball := head.global_transform * Vector3(0, -head.chain, 0)
			far = maxf(far, 1.0 - head.global_basis.y.y)
			low = minf(low, ball.y - c.global_position.y)
		if far < 0.5 or low < 0.05:
			_fail("class %d: in a blow the ball swings (%.2f) and stays over the floor (%.2f)" % [cls, far, low])
		s.merge({"hand_l_idx": 136, "hand_l_curs": 59}, true)
		RemakeCharacter.ItemModels.mesh(59)
		c.drive(1.0 / 60.0, s)
		await process_frame
		if c.get_node_or_null("FlailHead") != null:
			_fail("class %d: the ball is still there with a mace in the hand" % cls)
		c.queue_free()
		await process_frame
	_pass("a flail: its ball hangs and swings, the Warlock has both hands on the shaft")

func _test_warrior_skins() -> void:
	var hero := RemakeCharacter.new(0)
	var gear := RemakeGearState.from_bridge({})
	var skin := hero.mesh.material_override as ShaderMaterial
	var texture := skin.get_shader_parameter("albedo_tex") as Texture2D
	if texture == null or skin.get_shader_parameter("use_albedo") != 1.0:
		_fail("missing Warrior skin texture")
	for tier in [1, 2, 0]:
		gear.tier = tier
		hero.set_gear(gear)
		var d := hero.data_of_tier()
		if hero.mesh.mesh != d.mesh or hero.data.bones != d.bones or hero.data.rests != d.rests:
			_fail("Warrior armour %d no longer fits the shared skeleton" % tier)
		if texture == null or d.meta.get("albedo") != texture.resource_path or not d.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV:
			_fail("Warrior armour %d lost the shared UV texture" % tier)
		if d.mesh.surface_get_array_index_len(0) > 36000 * 3:
			_fail("Warrior armour %d exceeds its triangle budget" % tier)
		# full PBR (contract scratch/pbr/pipeline/contract.md): the armour maps follow the worn tier, the Warrior has no emissive
		var pbr := {"use_pbr_albedo": "armour_albedo_tex", "use_pbr_normal": "armour_normal_tex", "use_pbr_rough": "armour_rough_tex"}
		var meta_keys := {"armour_albedo_tex": "pbr_albedo", "armour_normal_tex": "pbr_normal", "armour_rough_tex": "pbr_roughness"}
		for flag: String in pbr:
			var bound := skin.get_shader_parameter(pbr[flag]) as Texture2D
			if skin.get_shader_parameter(flag) != 1.0 or bound == null or bound.resource_path != str(d.meta.get(meta_keys[pbr[flag]], "")):
				_fail("Warrior armour %d does not carry its %s map" % [tier, flag])
		if skin.get_shader_parameter("use_emissive") != 0.0 or skin.get_shader_parameter("use_skin_emissive") != 0.0 or d.meta.has("pbr_emissive") or d.meta.has("skin_emissive"):
			_fail("Warrior armour %d gained an emissive slot it must not have" % tier)
	hero.free()
	_pass("all three Warrior meshes share a textured skin and skeleton")


func _test_warlock_emissive() -> void:
	# The Blender Warlock (2027-01-02): the emissive maps own the glow (eyes, crystal, runes, cracks), the armour
	# atlas follows the worn tier, and the skin albedo is bound since its bake. Warrior must stay emissive-free (checked there).
	var hero := RemakeCharacter.new(6)
	var gear := RemakeGearState.from_bridge({})
	var skin := hero.mesh.material_override as ShaderMaterial
	for tier in [1, 2, 0]:
		gear.tier = tier
		hero.set_gear(gear)
		var d := hero.data_of_tier()
		if skin.get_shader_parameter("use_albedo") != 1.0 or not d.meta.has("albedo"):
			_fail("Warlock armour %d: skin albedo is not on" % tier)
		var albedo := skin.get_shader_parameter("albedo_tex") as Texture2D
		if albedo == null or albedo.resource_path != str(d.meta.get("albedo", "")):
			_fail("Warlock armour %d: skin albedo not bound" % tier)
		for flag: String in ["use_pbr_albedo", "use_pbr_normal", "use_pbr_rough", "use_emissive"]:
			if skin.get_shader_parameter(flag) != 1.0:
				_fail("Warlock armour %d: %s is not on" % [tier, flag])
		if skin.get_shader_parameter("use_skin_emissive") != 1.0:
			_fail("Warlock armour %d: skin emissive (eyes) is not on" % tier)
		var bound := skin.get_shader_parameter("emissive_tex") as Texture2D
		var bound_skin := skin.get_shader_parameter("skin_emissive_tex") as Texture2D
		if bound == null or bound.resource_path != str(d.meta.get("pbr_emissive", "")):
			_fail("Warlock armour %d: emissive map does not follow the tier" % tier)
		if bound_skin == null or bound_skin.resource_path != str(d.meta.get("skin_emissive", "")):
			_fail("Warlock armour %d: skin emissive map is not bound" % tier)
	hero.free()
	_pass("the Warlock carries emissive eyes and armour glow in every tier, over a skin albedo")


func _test_warrior_walk() -> void:
	var hero := RemakeCharacter.new(0)
	var sk := hero.skeleton
	for stance: String in ["sword", "mace", "sword_shield", "mace_shield", "unarmed_shield"]:
		var walk := hero.library("WALK", stance, false)
		var prev := Vector3.ZERO
		for i in 33:  # include the seam between consecutive strides
			hero.apply_pose(RemakeAnimator.sample(walk, i / 32.0))
			var bones := hero.posed()
			var hips := bones[sk.find_bone("hips")].origin
			var shield := bones[sk.find_bone("shield")]
			var hand := bones[sk.find_bone("grip.R")]
			var tip := -hand.basis.z
			if stance.ends_with("_shield") and (shield.origin.x > hips.x - 0.18 or shield.origin.z > -0.22 or shield.basis.z.z < 0.75):
				_fail("%s frame %d lost the left guard" % [stance, i])
			if stance.begins_with("unarmed"):
				continue
			if hand.origin.x < hips.x + 0.18 or hand.origin.z > -0.08 or tip.z > -0.2 or tip.y < 0.65:
				_fail("%s frame %d lost the right grip" % [stance, i])
			if stance.begins_with("mace") and tip.y < 0.90:
				_fail("the mace needs its upright carry")
			if i > 0 and prev.distance_to(hand.origin) > 0.035:
				_fail("%s frame %d wrist jumped" % [stance, i])
			prev = hand.origin
	var handle := 0.0
	var club := Items.in_hand(66)
	for v: Vector3 in Items.held_mesh(66).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var p := club * v
		if absf(p.z) < 0.04:
			handle = maxf(handle, Vector2(p.x, p.y).length())
	if handle < 0.015 or handle > 0.033:
		_fail("club handle radius at the fist is %.3f" % handle)
	hero.free()
	_pass("Warrior walk keeps the shield left and carries sword and mace in the right fist")


func _test_default_warrior() -> void:
	var c := RemakeCharacter.new(0)
	root.add_child(c)
	await process_frame
	var box: AABB = c.mesh.mesh.get_aabb()
	if box.end.y < 1.35 or box.end.y > 1.60 or absf(box.position.y) > 0.03:
		_fail("the Warrior is %.2f tall from %.2f, want about 1.45 from the floor" % [box.end.y, box.position.y])
	if _bone_of(c.hand_item("grip.R")) != "grip.R" or _bone_of(c.hand_item("grip.L")) != "shield":
		_fail("the starting sword and buckler are on '%s' and '%s'" % [_bone_of(c.hand_item("grip.R")), _bone_of(c.hand_item("grip.L"))])
	_pass("the starting Warrior: his size, sword in the right hand, buckler on the left arm")
	c.queue_free()
	await process_frame

func _test_gear_state() -> void:
	var d = RemakeGearState.from_bridge({})
	if d.tier != 0 or d.stance != "sword_shield" or d.right != "sword" or d.left != "shield_small":
		_fail("from_bridge({}) = tier %d stance %s right %s left %s, want 0 sword_shield sword shield_small" % [d.tier, d.stance, d.right, d.left])
	var s := _bridge_state()
	var g = RemakeGearState.from_bridge(s)
	if not g.equals(d):
		_fail("the starting Warrior's bridge state should equal the default gear")
	# INVLOC_HAND_LEFT weapon -> grip.R, INVLOC_HAND_RIGHT weapon -> grip.L
	s["hand_r_type"] = RemakeEngineTables.ITEM_TYPE_MACE
	s["hand_r_idx"] = 136
	s["gfx_num"] = 2
	g = RemakeGearState.from_bridge(s)
	if g.right != "sword" or g.left != "mace" or g.stance != "sword":
		_fail("sword (L) + mace (R): right %s left %s stance %s, want sword mace sword" % [g.right, g.left, g.stance])
	# a shield in INVLOC_HAND_LEFT still goes to grip.L
	s = _bridge_state()
	s["hand_l_type"] = RemakeEngineTables.ITEM_TYPE_SHIELD
	s["hand_l_idx"] = 75
	s["hand_r_type"] = RemakeEngineTables.ITEM_TYPE_SWORD
	s["hand_r_idx"] = 125
	g = RemakeGearState.from_bridge(s)
	if g.right != "sword" or g.left != "shield_large":
		_fail("shield in INVLOC_HAND_LEFT: right %s left %s, want sword shield_large" % [g.right, g.left])
	# empty hands, armour tiers from the gfx bits
	s = _bridge_state()
	s["hand_l_type"] = -1
	s["hand_l_idx"] = -1
	s["hand_r_type"] = -1
	s["hand_r_idx"] = -1
	s["gfx_num"] = 0x20
	g = RemakeGearState.from_bridge(s)
	if g.right != "" or g.left != "" or g.tier != RemakeEngineTables.ARMOUR_HEAVY or g.stance != "unarmed":
		_fail("empty hands, heavy: right '%s' left '%s' tier %d stance %s" % [g.right, g.left, g.tier, g.stance])
	s["gfx_num"] = 0x10 | 8
	s["hand_l_type"] = RemakeEngineTables.ITEM_TYPE_STAFF
	s["hand_l_idx"] = 152
	s["hand_l_2h"] = true
	g = RemakeGearState.from_bridge(s)
	if g.right != "staff" or g.left != "" or g.tier != RemakeEngineTables.ARMOUR_MEDIUM or g.stance != "staff":
		_fail("staff, medium: right '%s' left '%s' tier %d stance %s" % [g.right, g.left, g.tier, g.stance])
	var e = RemakeGearState.from_bridge(s)
	if not g.equals(e):
		_fail("two reads of the same state should be equal")
	e.stance = "bow"
	if g.equals(e):
		_fail("equals() ignores the stance")
	# plan item 52: a bow goes to the left hand; a two-handed sword gets the two-handed stance
	s = _bridge_state()
	s["hand_l_type"] = RemakeEngineTables.ITEM_TYPE_BOW
	s["hand_l_idx"] = 145
	s["hand_r_type"] = -1
	s["hand_r_idx"] = -1
	s["gfx_num"] = 4
	g = RemakeGearState.from_bridge(s)
	if g.right != "" or g.left != "bow" or g.stance != "bow":
		_fail("bow: right '%s' left '%s' stance %s, want '' bow bow (plan item 52)" % [g.right, g.left, g.stance])
	s["hand_l_type"] = RemakeEngineTables.ITEM_TYPE_SWORD
	s["hand_l_idx"] = 128
	s["hand_l_2h"] = true
	s["gfx_num"] = 2
	g = RemakeGearState.from_bridge(s)
	if g.right != "sword_2h" or g.left != "" or g.stance != "axe":
		_fail("two-handed sword: right '%s' left '%s' stance %s, want sword_2h '' axe (plan item 52)" % [g.right, g.left, g.stance])
	# plan item 92, step 4: the worn items' own graphics follow the same hands
	s = _bridge_state()
	s.merge({"hand_l_curs": 64, "hand_r_curs": 83, "head_curs": 82})
	g = RemakeGearState.from_bridge(s)
	if g.right_item != 64 or g.left_item != 83 or g.helm != 82 or g.equals(d):
		_fail("graphics: right %d left %d helm %d, want 64 83 82" % [g.right_item, g.left_item, g.helm])
	s.merge({"hand_l_type": RemakeEngineTables.ITEM_TYPE_BOW, "hand_l_idx": 145, "hand_l_curs": 118, "hand_r_type": -1, "hand_r_idx": -1, "hand_r_curs": -1, "gfx_num": 4}, true)
	g = RemakeGearState.from_bridge(s)
	if g.right_item != -1 or g.left_item != 118:
		_fail("a bow's graphic goes to the left hand: right %d left %d" % [g.right_item, g.left_item])
	_pass("gear state: default, hand mapping, shield to grip.L, empty hands, tiers, bow left, 2H sword two-handed")

func _test_set_gear() -> void:
	var c := RemakeCharacter.new(0)
	root.add_child(c)
	await process_frame
	var before := _ids(c)
	c.set_gear(RemakeGearState.from_bridge({}))
	for i in 20:
		c.drive(0.016, _bridge_state())
	if _ids(c) != before:
		_fail("an unchanged state freed or created nodes")
	var sword := c.hand_item("grip.R")
	var light := c.mesh.mesh
	var g := RemakeGearState.from_bridge({})
	g.left = "shield_large"
	c.set_gear(g)
	if c.hand_item("grip.R") != sword or c.mesh.mesh != light:
		_fail("changing the shield touched the sword or the armour")
	if int(c.hand_item("grip.L").get_meta(&"icurs")) != int(Items.PLAIN["shield_large"]):
		_fail("the shield did not change")
	g = g.copy()
	g.tier = RemakeEngineTables.ARMOUR_HEAVY
	c.set_gear(g)
	if c.hand_item("grip.R") != sword or c.mesh.mesh == light:
		_fail("a tier change must change the body and nothing else")
	g = g.copy()
	g.helm = 82
	c.set_gear(g)
	if _bone_of(c.hand_item(RemakeCharacter.HELM)) != "head":
		_fail("the worn helm is not on the head")
	var hide: Vector4 = (c.mesh.material_override as ShaderMaterial).get_shader_parameter("hide")
	if hide.x != 1.0 or hide.y != 1.0:
		_fail("a worn helm must hide the hair and the armour's own helmet: %s" % hide)
	g = g.copy()
	g.helm = 95      # a crown sits on the hair
	g.tier = 0
	c.set_gear(g)
	hide = (c.mesh.material_override as ShaderMaterial).get_shader_parameter("hide")
	if hide.x != 0.0:
		_fail("a crown hides the hair")
	_pass("set_gear changes only what changed; the worn helm replaces hair and helmet")
	c.queue_free()
	await process_frame

# The engine changes the gear in the middle of an attack: the action goes on, the new weapon comes when its model is built.
func _test_change_mid_action() -> void:
	var c := RemakeCharacter.new(0)
	root.add_child(c)
	await process_frame
	var s := _bridge_state()
	s.merge({"action": "ATTACK", "num_frames": 16, "action_frame": 9}, true)
	for f in 9:
		s["anim_frame"] = f
		c.drive(0.05, s)
	var p0: float = c.animator.progress
	s["hand_l_curs"] = 162
	c.drive(0.0, s)
	var tries := 0
	while c.hand_item("grip.R") == null and tries < 300:
		tries += 1
		await process_frame
		c.drive(0.0, s)
	if c.hand_item("grip.R") == null or int(c.hand_item("grip.R").get_meta(&"icurs")) != 162:
		_fail("the new weapon never came to the hand")
	s.merge({"hand_l_type": -1, "hand_l_idx": -1, "hand_l_curs": -1, "anim_frame": 12}, true)
	c.drive(0.05, s)
	if c.hand_item("grip.R") != null:
		_fail("the hand still holds the weapon the engine took away")
	if c.animator.progress <= p0 + 0.15:
		_fail("the attack did not go on: %.2f -> %.2f" % [p0, c.animator.progress])
	if c.position.distance_to(Vector3(2, 0, 3)) > 0.0001:
		_fail("drive did not place the hero at state['world']")
	_pass("a gear change in the middle of an attack")
	c.queue_free()
	await process_frame

func _test_classes_and_tables() -> void:
	for cls in RemakeCharacter.FIGURES.size():
		var c := RemakeCharacter.new(cls)
		var light := Store.data(RemakeCharacter.figure_id(cls, 0))
		for tier in 3:
			var d := Store.data(RemakeCharacter.figure_id(cls, tier))
			if d == null or d.bones != light.bones or d.rests != light.rests:
				_fail("%s is missing or has another skeleton than the light tier" % RemakeCharacter.figure_id(cls, tier))
		for stance: String in RemakeEngineTables.WEAPON_GFX:
			for action: String in ["STAND", "WALK", "ATTACK", "RATTACK", "SPELL", "SPELL_LM", "SPELL_QM", "GOTHIT", "DEATH"]:
				if c.library(action, stance, false).is_empty():
					_fail("class %d has no %s with %s" % [cls, action, stance])
			if stance.ends_with("shield") and c.library("BLOCK", stance, false).is_empty():
				_fail("class %d cannot block with %s" % [cls, stance])
			for action: String in ["STAND", "WALK"]:
				var there := c.library(action, stance, true)
				if there.is_empty() or there == c.library(action, stance, false):
					_fail("class %d has no %s of Tristram with %s" % [cls, action, stance])
		c.free()
	_pass("six classes, three tiers on one skeleton, every movement with every weapon")

# Where the item models sit: a weapon runs out of the fist along the grip's -Z, a shield stands across the arm, a helm
# is round the head.
func _test_item_places() -> void:
	for icurs: int in Items.BLADES.keys() + Items.POLES.keys():
		var b: AABB = Items.in_hand(icurs) * ItemModels.mesh(icurs).get_aabb()
		var ahead := -b.position.z
		var behind := b.end.z
		var blade := Items.BLADES.has(icurs)
		if ahead < 0.30 or ahead > 1.15 or behind > (0.35 if blade else 1.0):
			_fail("weapon %d reaches %.2f ahead of the fist and %.2f behind it" % [icurs, ahead, behind])
	for icurs: int in Items.BOWS:
		var b: AABB = Items.in_hand(icurs) * ItemModels.mesh(icurs).get_aabb()
		if b.end.y < b.position.y * -1.0:
			_fail("bow %d: %s (limbs along z, the string behind the hand)" % [icurs, b])
		var low := INF
		var high := -INF
		for v: Vector3 in ItemModels.mesh(icurs).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var z := (Items.in_hand(icurs) * v).z
			low = minf(low, z)
			high = maxf(high, z)
		if high - low < 0.95 or high - low > 1.15:   # the original's: from the chin to the thigh, not taller than she is (owner, 2026-12-25)
			_fail("bow %d is %.2f long, the hero 1.5 high" % [icurs, high - low])
		if absf(high + low) * 0.5 > 0.04:   # owner, 2026-12-25
			_fail("bow %d: the hand holds it %.2f off its middle" % [icurs, absf(high + low) * 0.5])
		var near := INF
		for v: Vector3 in ItemModels.mesh(icurs).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			near = minf(near, (Items.in_hand(icurs) * v).length())
		if near > 0.045:
			_fail("bow %d: the fist closes %.3f beside the stave" % [icurs, near])
	for icurs: int in Items.SHIELDS:
		var b: AABB = Items.on_arm(icurs) * ItemModels.mesh(icurs).get_aabb()
		if b.size.x < 0.25 or b.size.y < 0.25 or b.size.z > 0.2 or b.end.z > 0.06:
			_fail("shield %d: %s" % [icurs, b])
	for icurs: int in Items.HELMS:
		var b: AABB = Items.on_head(icurs) * Items.helm_mesh(icurs).get_aabb()
		if b.size.x < 0.19 or b.size.x > 0.50 or not b.grow(0.02).has_point(Vector3(0, 0.19, 0)):
			_fail("helm %d is not round the head: %s" % [icurs, b])
	_pass("weapons, bows, shields and helms sit where they are held")

func _test_town_and_death() -> void:
	var c := RemakeCharacter.new(0)
	root.add_child(c)
	var s := _bridge_state()
	s["town"] = true
	c.drive(0.016, s)
	if _bone_of(c.hand_item("grip.R")) != "hips":
		_fail("in Tristram the sword hangs at the hip, not on '%s'" % _bone_of(c.hand_item("grip.R")))
	s["town"] = false
	c.drive(0.016, s)
	if _bone_of(c.hand_item("grip.R")) != "grip.R":
		_fail("in the dungeon the sword is in the hand")
	s["action"] = "DEATH"
	c.drive(0.016, s)
	if c.hand_item("grip.R").visible or c.hand_item("grip.L").visible:
		_fail("the dead still hold weapon and shield")
	c.set_gear(_gear(0, "axe", 142))
	c._dead = false
	c._town = true
	c._arrange()
	if _bone_of(c.hand_item("grip.R")) != "grip.L":
		_fail("in Tristram the Warrior carries the axe in the left hand")
	_pass("Tristram: sword at the hip, axe in the other hand; the dead hold nothing")
	c.queue_free()
	await process_frame

# No weapon digs into the floor while the hero stands or walks (an attack may touch it).
func _test_floor() -> void:
	for cls in RemakeCharacter.FIGURES.size():
		var c := RemakeCharacter.new(cls)
		root.add_child(c)
		for row: Array in [["sword", 134, -1], ["sword_shield", 64, 148], ["mace", 162, -1], ["axe", 143, -1], ["staff", 123, -1], ["bow", -1, 120]]:
			c.set_gear(_gear(0, row[0], row[1], row[2]))
			for town: bool in [false, true]:
				c._town = town
				c._arrange()
				for action: String in ["STAND", "WALK"]:
					for t in [0.0, 0.25, 0.5, 0.75]:
						c.apply_pose(RemakeAnimator.sample(c.library(action, row[0], town), t))
						var bones := c.posed()
						for slot: String in ["grip.R", "grip.L"]:
							var n: MeshInstance3D = c.hand_item(slot)
							if n == null:
								continue
							var xf: Transform3D = bones[c.skeleton.find_bone(_bone_of(n))] * n.transform
							var v: PackedVector3Array = n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
							var low := INF
							for i in range(0, v.size(), 5):
								low = minf(low, (xf * v[i]).y)
							if low < -0.06:
								_fail("class %d, %s, %s%s at %.2f: the weapon is %.2f under the floor" % [cls, row[0], action, " in Tristram" if town else "", t, -low])
		c.queue_free()
		await process_frame
	_pass("no weapon digs into the floor")

# A bow in the left hand stays on that side: neither its string nor its limbs go through the body or across to the right leg
# (owner, 2026-12-25). The body as capsules round its bones.
const BODY := [["thigh.L", "shin.L", 0.07], ["shin.L", "foot.L", 0.05], ["thigh.R", "shin.R", 0.07], ["shin.R", "foot.R", 0.05],
	["hips", "chest", 0.11], ["chest", "neck", 0.11], ["head", "head", 0.10]]

func _test_bow_beside_body() -> void:
	for cls in RemakeCharacter.FIGURES.size():
		var c := RemakeCharacter.new(cls)
		root.add_child(c)
		c.set_gear(_gear(0, "bow", -1, 118))
		var worst := INF
		var which := ""
		for row: Array in [["STAND", 0.0], ["WALK", 0.0], ["WALK", 0.25], ["WALK", 0.5], ["WALK", 0.75]]:
			c.apply_pose(RemakeAnimator.sample(c.library(row[0], "bow", false), row[1]))
			var bones := c.posed()
			var hand: Transform3D = bones[c.skeleton.find_bone("grip.L")]
			for icurs: int in Items.BOWS:
				var v: PackedVector3Array = ItemModels.mesh(icurs).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var xf := hand * Items.in_hand(icurs)
				for i in range(0, v.size(), 23):
					var p := xf * v[i]
					for part: Array in BODY:
						var a := bones[c.skeleton.find_bone(part[0])].origin
						var b := bones[c.skeleton.find_bone(part[1])].origin
						var off := (p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)) if part[0] != part[1] else p.distance_to(a + Vector3(0, 0.12, 0))) - float(part[2])
						if off < worst:
							worst = off
							which = "bow %d, %s at %.2f, %s" % [icurs, row[0], row[1], part[0]]
		if worst < 0.0:
			_fail("%s: a bow is %.3f inside the body (%s)" % [RemakeCharacter.FIGURES[cls], -worst, which])
		c.queue_free()
		await process_frame
	_pass("a bow stays beside the body, standing and walking, in every hero's hand")

func _test_host_seam() -> void:
	var c = RemakeCharacter.new(0)
	root.add_child(c)
	var st := _bridge_state()
	st["dir"] = 3          # forward = cell delta (-1, 0)
	st["world"] = Vector3(10.5, 0, 12.5)
	c.drive(0.016, st)
	var fwd: Vector3 = -c.transform.basis.z
	if absf(fwd.x + 1.0) > 0.01 or absf(fwd.z) > 0.01:
		_fail("dir 3 faces %s, want (-1, 0, 0)" % str(fwd))
	if not c.position.is_equal_approx(Vector3(10.5, 0, 12.5)):
		_fail("drive placed the hero at %s" % str(c.position))
	# the x-ray pass reaches existing and later-built materials
	var xr := ShaderMaterial.new()
	c.set_xray_pass(xr)
	var g := RemakeGearState.from_bridge({})
	g.tier = 2
	g.right = "sword"
	c.set_gear(g)
	await process_frame
	for n in _descendants(c):
		if n is MeshInstance3D and (n as MeshInstance3D).is_inside_tree():
			var m := (n as MeshInstance3D).material_override
			if m != null and m.next_pass != xr:
				_fail("%s lacks the x-ray pass after a gear change" % n.name)
				break
	# light map: a parameter on every material, neutral until set
	var mi0: MeshInstance3D = null
	for n in _descendants(c):
		if n is MeshInstance3D and (n as MeshInstance3D).material_override is ShaderMaterial:
			mi0 = n
			break
	var m0 := mi0.material_override as ShaderMaterial
	if m0.get_shader_parameter("light_map_mix") != null and float(m0.get_shader_parameter("light_map_mix")) != 0.0:
		_fail("light_map_mix should be 0 until a light map is set")
	var tex := ImageTexture.create_from_image(Image.create(112, 112, false, Image.FORMAT_L8))
	c.set_light_map(tex)
	if m0.get_shader_parameter("light_map") != tex or float(m0.get_shader_parameter("light_map_mix")) != 1.0:
		_fail("set_light_map should set light_map and turn light_map_mix on")
	c.set_light_map(null)
	if float(m0.get_shader_parameter("light_map_mix")) != 0.0:
		_fail("set_light_map(null) should turn it off")
	_pass("facing, placement, x-ray pass survives gear changes, light map parameter")
	c.queue_free()
	await process_frame

func _test_light_map_sync() -> void:
	const Sync = preload("res://scripts/remake/character/remake_light_map_sync.gd")
	var name := "remake_test_light_map"
	var c = RemakeCharacter.new(0)
	root.add_child(c)
	var sync = Sync.new(name)
	var values := {}   # the headless renderer stores no values: read them from here, the parameter list is real
	sync.read_value = func(n: String) -> Variant: return values.get(n, null)
	sync.update(1.0, c)   # no such parameter yet: nothing happens
	var m0: ShaderMaterial = null
	for n in _descendants(c):
		if n is MeshInstance3D and (n as MeshInstance3D).material_override is ShaderMaterial:
			m0 = (n as MeshInstance3D).material_override
			break
	if m0.get_shader_parameter("light_map_mix") != null and float(m0.get_shader_parameter("light_map_mix")) != 0.0:
		_fail("no published parameter: the light map must stay off")
	var t1 := ImageTexture.create_from_image(Image.create(112, 112, false, Image.FORMAT_L8))
	values[name] = t1
	RenderingServer.global_shader_parameter_add(name, RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, t1)
	sync.update(0.1, c)   # inside the cadence: not looked at yet
	if m0.get_shader_parameter("light_map_mix") != null and float(m0.get_shader_parameter("light_map_mix")) != 0.0:
		_fail("the sync should wait for its 0.5 s cadence")
	sync.update(0.5, c)
	if m0.get_shader_parameter("light_map") != t1 or float(m0.get_shader_parameter("light_map_mix")) != 1.0:
		_fail("a parameter added at runtime should be applied within the cadence")
	var t2 := ImageTexture.create_from_image(Image.create(112, 112, false, Image.FORMAT_L8))
	values[name] = t2
	RenderingServer.global_shader_parameter_set(name, t2)
	sync.update(0.6, c)
	if m0.get_shader_parameter("light_map") != t2:
		_fail("a changed texture should be re-applied")
	RenderingServer.global_shader_parameter_remove(name)
	values.erase(name)   # the layer's dispose removes its published texture (Engine meta) with the parameter
	sync.update(0.6, c)
	if m0.get_shader_parameter("light_map_mix") != null and float(m0.get_shader_parameter("light_map_mix")) != 0.0:
		_fail("a removed parameter should turn the light map off")
	_pass("light map sync: runtime add, change, removal")
	c.queue_free()
	await process_frame
