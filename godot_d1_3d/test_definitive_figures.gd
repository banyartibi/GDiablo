extends SceneTree

# The baked Definitive figures (plan 2026-12-23-indie-figures.md): every file loads, stays within its triangle limit, stands on
# the floor in its stand and walk, has a table for every action the engine can ask for, and its strike lands on the key.

const Store = preload("res://scripts/remake/figures/figure_store.gd")
const Body = preload("res://scripts/remake/figures/figure_body.gd")
const Animator = preload("res://scripts/remake/character/remake_animator.gd")
const Hero := preload("res://scripts/remake/character/remake_character.gd")
const Gear := preload("res://scripts/remake/character/remake_gear.gd")
const Items := preload("res://scripts/remake/figures/hero_items.gd")
const CLASSES := ["warrior", "rogue", "sorcerer", "monk", "bard", "barbarian", "warlock"]    # the engine's order
const NEED := ["STAND", "WALK", "ATTACK", "GOTHIT", "DEATH"]

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

# the mesh's lowest and highest point in a pose, skinned here (every 3rd point is enough)
static func _span(d: DefinitiveFigureData, pose: Dictionary) -> Vector2:
	var body := Body.new(d)
	body.apply_pose(pose)
	var xf := body.posed()
	for i in d.bones.size():
		xf[i] = xf[i] * Transform3D(Basis.IDENTITY, -d.rests[i])
	var a := d.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var out := Vector2(INF, -INF)
	for i in range(0, v.size(), 3):
		var y := 0.0
		for k in 4:
			if w[i * 4 + k] > 0.0:
				y += w[i * 4 + k] * (xf[b[i * 4 + k]] * v[i]).y
		out = Vector2(minf(out.x, y), maxf(out.y, y))
	body.free()
	return out

func _initialize() -> void:
	var ids: Array[String] = []
	for f in DirAccess.get_files_at("res://assets/figures"):
		if f.ends_with(".res"):
			ids.append(f.get_basename())
	if ids.is_empty():
		_fail("no baked figure in assets/figures")
	for id in ids:
		_check(id)
	_heroes()
	# a figure that does not exist: not there, never ready, no error, no crash
	if Store.has("no_such_figure") or Store.ready("no_such_figure") or Store.data("no_such_figure") != null:
		_fail("an unknown figure must be reported as missing")
	if not ids.is_empty():
		var tries := 0
		while not Store.ready(ids[0]) and tries < 600:
			tries += 1
			await process_frame
		if not Store.ready(ids[0]):
			_fail("%s never becomes ready" % ids[0])
	print("%d figures checked" % ids.size())
	print("RESULT: " + ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)

# every class has a figure of its own in three armours, with every movement for whatever it holds
func _heroes() -> void:
	for cls in CLASSES.size():
		for tier in 3:
			var id := "hero_%s_%s" % [CLASSES[cls], "lmh"[tier]]
			if Hero.figure_id(cls, tier) != id or not Store.has(id):
				_fail("class %d has %s in armour %d, not its own %s" % [cls, Hero.figure_id(cls, tier), tier, id])
				continue
			var d: DefinitiveFigureData = Store.data(id)
			var cap := 36000   # the AAA budget (item 65) of every hero class since 2027-01-01
			if d.meta["class"] != CLASSES[cls] or int(d.meta["limit"]) > cap:
				_fail("%s: class %s, limit %d" % [id, d.meta["class"], d.meta["limit"]])
			if tier > 0:
				continue
			for stance: String in ["unarmed", "unarmed_shield", "sword", "sword_shield", "bow", "axe", "staff"]:
				for action: String in ["STAND", "WALK", "ATTACK", "GOTHIT", "SPELL"]:
					if not d.anims.has(action + "|" + stance):
						_fail("%s has no %s for %s" % [id, action, stance])
	if Store.has("hero_warlock_l"):
		_warlock()
	_weapon_sizes()

# He stands in his own way with what he can hold. The Blender Warlock (2027-01-02) glows by emissive map, not vertex glow:
# the exported glow is zero so the maps cannot double it, and the open horned helm (pattern 12) takes the hood's place.
func _warlock() -> void:
	var his: DefinitiveFigureData = Store.data("hero_warlock_l")
	var mage: DefinitiveFigureData = Store.data("hero_sorcerer_l")
	for stance: String in ["unarmed", "sword", "axe", "staff", "bow", "sword_shield"]:
		var own := not stance in ["bow", "sword_shield"]
		for action: String in ["STAND|", "ATTACK|"]:
			var same := str(his.anims[action + stance]["keys"]) == str(mage.anims[action + stance]["keys"])
			if own and same:
				_fail("%s%s is the Sorcerer's" % [action, stance])
			if his.anims[action + stance]["action_key"] != mage.anims[action + stance]["action_key"]:
				_fail("%s%s strikes at another time than the Sorcerer's" % [action, stance])
	for tier: String in ["l", "m", "h"]:
		var d: DefinitiveFigureData = Store.data("hero_warlock_" + tier)
		var a := d.mesh.surface_get_arrays(0)
		var mat: PackedByteArray = a[Mesh.ARRAY_CUSTOM2]
		var bone: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var helm := 0
		var beard := 0
		var glow_points := 0
		for i in mat.size() / 4:
			var pattern := roundi(mat[i * 4 + 3] * 16.0 / 255.0)
			helm += int(pattern == 12)   # the open horned helm (pid 12), crystal included
			beard += int(pattern == 11 and d.bones[bone[i * 4]] == "head")   # beard/brows are plain: the hair hide cannot take them
			glow_points += int(mat[i * 4 + 2] > 100)
		if helm < 100:
			_fail("hero_warlock_%s has no horned helm (%d points)" % [tier, helm])
		if beard < 12:
			_fail("hero_warlock_%s: only %d beard points on the head" % [tier, beard])
		if glow_points != 0:
			_fail("hero_warlock_%s: %d points carry vertex glow (the emissive maps own the glow now)" % [tier, glow_points])
		if d.meta.get("helmet") != true or d.meta.get("hair") != false or not d.meta.has("albedo"):
			_fail("hero_warlock_%s: helmet/hair/albedo meta is not the Blender contract" % tier)
		for key: String in ["albedo", "pbr_albedo", "pbr_normal", "pbr_roughness", "pbr_emissive", "skin_emissive"]:
			if not d.meta.has(key) or load(str(d.meta[key])) == null:
				_fail("hero_warlock_%s: map %s missing or unloadable" % [tier, key])
		_hood_down("lmh".find(tier))

# The bag pictures are stout, so that they read when small. In the hands (owner, 2026-12-26: "why is that axe so brutally
# big?", then of the two-handed sword too) a weapon has a man's measure; the heroes are 1.55 high. Bows and shields have
# theirs in test_remake_character.gd.
const LONGEST := {"sword": 0.92, "sword of two hands": 1.02, "club": 0.92, "axe or maul": 1.28, "staff": 1.65}

func _weapon_sizes() -> void:
	for icurs: int in Items.BLADES.keys() + Items.POLES.keys():
		var kind := "sword"
		if icurs in [110, 134, 160, 161, 206]:
			kind = "sword of two hands"
		elif icurs in [59, 63, 66, 70, 106, 131, 162]:
			kind = "club"
		elif icurs in [109, 123, 124, 155, 166]:
			kind = "staff"
		elif Items.POLES.has(icurs):
			kind = "axe or maul"
		var xf := Items.in_hand(icurs)
		var pts: PackedVector3Array = Items.Models.mesh(icurs).get_faces()
		var low := Vector3.ONE * 9.0
		var high := -low
		for q in pts:
			low = low.min(xf * q)
			high = high.max(xf * q)
		var size := high - low
		if size.z > LONGEST[kind]:
			_fail("%s %d is %.2f long, not over %.2f" % [kind, icurs, size.z, LONGEST[kind]])
		if not Items.POLES.has(icurs):
			continue
		if size.z < 0.95:
			_fail("%s %d is only %.2f long" % [kind, icurs, size.z])
		if maxf(size.x, size.y) > size.z * 0.45:
			_fail("the head of %s %d is %.2f broad, all of it %.2f long" % [kind, icurs, maxf(size.x, size.y), size.z])
		if high.z < 0.49:      # the left hand is up to 0.48 below the right one
			_fail("%s %d ends %.2f below the right hand" % [kind, icurs, high.z])
		# the shaft: the narrowest place from the right hand down to the left
		var shaft := INF
		for step in 9:
			var z := step * 0.045
			var wide := 0.0
			for a in range(0, pts.size(), 3):
				for e in 3:
					var p := xf * pts[a + e]
					var q := xf * pts[a + (e + 1) % 3]
					if (p.z - z) * (q.z - z) < 0.0:
						var c := p.lerp(q, (z - p.z) / (q.z - p.z))
						wide = maxf(wide, Vector2(c.x, c.y).length())
			shaft = minf(shaft, wide)
		if shaft > 0.045:
			_fail("%s %d is too thick for a fist (%.3f)" % [kind, icurs, shaft])

# The hood is down under everything worn on the head, crowns too (they would stand off over the cloth), and up without.
func _hood_down(tier: int) -> void:
	for helm: int in [0, 75, 77, 78, 79, 80, 81, 82, 85, 90, 91, 93, 95, 98, 99]:
		var g := Gear.new()
		g.tier = tier
		g.helm = helm
		var c := Hero.new(6)
		c.set_gear(g)
		var down: Variant = (c.mesh.material_override as ShaderMaterial).get_shader_parameter("hood_down")
		if down != (1.0 if helm > 0 else 0.0):
			_fail("helm %d, armour %d: hood_down is %s" % [helm, tier, down])
		c.free()

func _check(id: String) -> void:
	var d: DefinitiveFigureData = Store.data(id)
	if d == null or d.mesh == null:
		_fail(id + " does not load")
		return
	var a := d.mesh.surface_get_arrays(0)
	var tris: int = (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var limit := int(d.meta.get("limit", 9000))
	if tris > limit or tris < 1000:
		_fail("%s has %d triangles, limit %d" % [id, tris, limit])
	if d.bones.size() > 34:
		_fail("%s has %d bones" % [id, d.bones.size()])
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	for i in range(0, w.size(), 4 * 97):
		if absf(w[i] + w[i + 1] + w[i + 2] + w[i + 3] - 1.0) > 0.02:
			_fail("%s: weights of point %d do not add up to 1" % [id, i / 4])
			break
	var need: Array = d.meta.get("need", NEED)
	var stance := "sword" if d.meta.has("class") else ""      # a hero's tables are per weapon
	for action: String in need:
		if d.table(action, stance).is_empty() and not (action == "BLOCK" and not d.table(action, "sword_shield").is_empty()):
			_fail("%s has no %s" % [id, action])
	var hover := float(d.meta.get("hover", 0.0))
	var hop := float(d.meta.get("hop", 0.0))      # it goes in jumps: on the floor at the step's start, this high between
	for action: String in ["STAND", "WALK"]:
		if not action in need:
			continue
		for t in [0.0, 0.3, 0.6]:
			var s := _span(d, Animator.sample(d.table(action, stance), t))
			if hover > 0.0:
				if s.x < 0.02:
					_fail("%s touches the floor in %s at %.1f: %.3f" % [id, action, t, s.x])
			elif s.x < -0.06 or s.x > 0.07 + (hop if action == "WALK" and t > 0.0 else 0.0):
				_fail("%s does not stand on the floor in %s at %.1f: %.3f" % [id, action, t, s.x])
	for t: String in d.anims:
		var e: Dictionary = d.anims[t]
		if t.begins_with("ATTACK") and (float(e["action_key"]) <= 0.0 or float(e["action_key"]) >= 1.0):
			_fail("%s: %s has no strike" % [id, t])
		if (e["keys"] as Array).is_empty():
			_fail("%s: %s is empty" % [id, t])
