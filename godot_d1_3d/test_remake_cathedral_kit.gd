extends SceneTree

# Remake Cathedral (docs/superpowers/plans/2026-12-06-remake-cathedral.md): the crypt materials and the
# light-map include (Task 1), and the kit archetypes (Task 2). Later tasks add more sections.

const CRYPT_SHADERS := [
	"res://shaders/remake/remake_crypt_stone.gdshader",
	"res://shaders/remake/remake_crypt_floor.gdshader",
]
const MIST_SHADER := "res://shaders/remake/remake_crypt_mist.gdshader"
const LIGHTMAP_INC := "res://shaders/remake/remake_lightmap.gdshaderinc"
const KIT_PATH := "res://scripts/remake/dungeon/cathedral_kit.gd"

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _uniform_names(shader: Shader) -> PackedStringArray:
	var names := PackedStringArray()
	for u in shader.get_shader_uniform_list():
		var d: Dictionary = u
		names.append(str(d.get("name", "")))
	return names

func _test_materials() -> void:
	var was_failed := _failed
	_failed = false
	# both globals are registered in project.godot [shader_globals]
	for g in ["remake_light_map", "remake_light_map_enabled"]:
		if not ProjectSettings.has_setting("shader_globals/" + g):
			_fail("project.godot does not register the shader global %s" % g)
	var enabled_setting: Variant = ProjectSettings.get_setting("shader_globals/remake_light_map_enabled", null)
	if enabled_setting is Dictionary:
		var d: Dictionary = enabled_setting
		if str(d.get("type", "")) != "float":
			_fail("remake_light_map_enabled must be a float global, got %s" % str(d.get("type", "")))
	var map_setting: Variant = ProjectSettings.get_setting("shader_globals/remake_light_map", null)
	if map_setting is Dictionary:
		var d: Dictionary = map_setting
		if str(d.get("type", "")) != "sampler2D":
			_fail("remake_light_map must be a sampler2D global, got %s" % str(d.get("type", "")))
	# the running RenderingServer loaded them. The headless dummy server returns null from
	# global_shader_parameter_get(), so check its list of names instead (works headless and on a GPU).
	var live := RenderingServer.global_shader_parameter_get_list()
	for g in ["remake_light_map", "remake_light_map_enabled"]:
		if not live.has(StringName(g)):
			_fail("%s is not a live global shader parameter (RenderingServer has %s)" % [g, str(live)])

	if not FileAccess.file_exists(LIGHTMAP_INC):
		_fail("missing %s" % LIGHTMAP_INC)
	else:
		var inc := FileAccess.get_file_as_string(LIGHTMAP_INC)
		for needle in ["global uniform sampler2D remake_light_map", "global uniform float remake_light_map_enabled",
				"float remake_light_at(vec3 world_pos)",
				# what the materials call: the map itself on the PC, full light for the studio of a phone's still picture
				"#define remake_light_sample(p) remake_light_at(p)", "#define remake_light_sample(p) (REMAKE_STUDIO ? 1.0 : remake_light_at(p))"]:
			if inc.find(needle) < 0:
				_fail("%s lacks `%s`" % [LIGHTMAP_INC, needle])

	for path in CRYPT_SHADERS:
		if not ResourceLoader.exists(path):
			_fail("missing %s" % path)
			continue
		var shader: Shader = load(path)
		if shader == null:
			_fail("%s does not load" % path)
			continue
		var names := _uniform_names(shader)
		for u in ["blood_amount", "moss_amount", "wetness", "palette_gamma", "seed"]:
			if not names.has(u):
				_fail("%s does not expose uniform %s (has %s)" % [path, u, ", ".join(names)])
		var code := shader.code
		if code.find("remake_lightmap.gdshaderinc") < 0 or code.find("remake_light_sample") < 0:
			_fail("%s is not lit by the engine light map" % path)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("palette_gamma", 0.3)
		if absf(float(mat.get_shader_parameter("palette_gamma")) - 0.3) > 0.0001:
			_fail("%s: palette_gamma does not round-trip on a ShaderMaterial" % path)

	if not ResourceLoader.exists(MIST_SHADER):
		_fail("missing %s" % MIST_SHADER)
	else:
		var mist: Shader = load(MIST_SHADER)
		if mist == null:
			_fail("%s does not load" % MIST_SHADER)
		else:
			var code := mist.code
			if code.find("EMISSION = ALBEDO * in_shadow") < 0 or code.find("LIGHT_IS_DIRECTIONAL") < 0 or code.find("LIGHT_COLOR") >= 0:
				_fail("the mist takes no light but the figures' one, and that only for their shadows")
			if code.find("remake_light_sample") < 0:
				_fail("the mist must follow the engine light map")
	if not _failed:
		print("  PASS: crypt materials and light-map include")
	_failed = _failed or was_failed

# --- Task 2: kit archetypes ---

# Every MeshInstance3D under root with its transform relative to root (the builders return detached trees).
func _collect_meshes(node: Node, xf: Transform3D, out: Array) -> void:
	for c in node.get_children():
		var cxf := xf
		if c is Node3D:
			var n3: Node3D = c
			cxf = xf * n3.transform
		if c is MeshInstance3D:
			var mi: MeshInstance3D = c
			if mi.mesh != null:
				out.append([mi, cxf])
		_collect_meshes(c, cxf, out)

func _kit_aabb(root: Node3D) -> AABB:
	var parts: Array = []
	_collect_meshes(root, Transform3D.IDENTITY, parts)
	var box := AABB()
	var first := true
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var xf: Transform3D = p[1]
		var b: AABB = xf * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func _vertices(root: Node3D) -> PackedVector3Array:
	var parts: Array = []
	_collect_meshes(root, Transform3D.IDENTITY, parts)
	var out := PackedVector3Array()
	for p in parts:
		var mi: MeshInstance3D = p[0]
		for s in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			out.append_array(v)
	return out

func _part_vertices(root: Node3D, part: String) -> PackedVector3Array:
	var mi: MeshInstance3D = root.get_node(part)
	return mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]

func _check_bounds(label: String, root: Node3D, y_min: float, y_max: float, xz_min: float = -0.05, xz_max: float = 1.05) -> AABB:
	var b := _kit_aabb(root)
	var e := b.end
	if b.size == Vector3.ZERO:
		_fail("%s has no geometry" % label)
	elif b.position.x < xz_min - 0.0001 or e.x > xz_max + 0.0001 or b.position.z < xz_min - 0.0001 or e.z > xz_max + 0.0001 \
			or b.position.y < y_min - 0.0001 or e.y > y_max + 0.0001:
		_fail("%s AABB %s leaves x,z in [%.2f, %.2f], y in [%.2f, %.2f]" % [label, str(b), xz_min, xz_max, y_min, y_max])
	root.free()
	return b

func _test_kit_bounds(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var nw: int = kit.Edge.NW
	var ne: int = kit.Edge.NE
	var wall_h: float = kit.WALL_HEIGHT
	var tall_h: float = kit.TALL_WALL_HEIGHT
	var thick: float = kit.WALL_THICKNESS
	for edge in [nw, ne]:
		var en := "NW" if edge == nw else "NE"
		for variant in [&"", &"niche", &"cracked", &"chains", &"sconce", &"blood"]:
			for tall in [false, true]:
				var h := tall_h if tall else wall_h
				var label := "wall %s %s%s" % [en, str(variant), " tall" if tall else ""]
				var b := _check_bounds(label, kit.build_wall(edge, 7, tall, variant), -0.05, h + 0.6)
				if edge == nw and (b.size.x > thick + 0.1 or b.size.z < 0.95):
					_fail("%s: a NW wall must be thin along x and span z, AABB size %s" % [label, str(b.size)])
				if edge == ne and (b.size.z > thick + 0.1 or b.size.x < 0.95):
					_fail("%s: a NE wall must be thin along z and span x, AABB size %s" % [label, str(b.size)])
				if tall and b.end.y < 3.2:
					_fail("%s: top %.2f, want >= 3.2" % [label, b.end.y])
				if not tall and absf(b.end.y - wall_h) > 0.1:
					_fail("%s: top %.2f, want WALL_HEIGHT %.2f" % [label, b.end.y, wall_h])
		_check_bounds("arch " + en, kit.build_arch(edge, 7), -0.05, wall_h + 0.6)
		_check_bounds("door frame " + en, kit.build_door_frame(edge, 7), -0.05, wall_h + 0.6)
		_check_bounds("door leaf " + en, kit.build_door_leaf(edge, 7), -0.05, wall_h + 0.6)
		_check_bounds("stairs up " + en, kit.build_stairs(edge, false, 7), -0.05, wall_h + 0.6)
		# stairs down go into a stairwell below the floor: only that piece may reach under y = -0.05
		_check_bounds("stairs down " + en, kit.build_stairs(edge, true, 7), -1.6, wall_h + 0.6)
	_check_bounds("column", kit.build_column(7), -0.05, wall_h + 0.6, -0.35, 0.35)
	var col_b := _kit_aabb_free(kit.build_column(7))
	if col_b.size.x > 0.6 + 0.0001 or col_b.size.z > 0.6 + 0.0001:
		_fail("column footprint %s exceeds 0.6 x 0.6" % str(col_b.size))
	for blood in [0.0, 1.0]:
		var fb := _check_bounds("floor blood %.1f" % blood, kit.build_floor(7, blood), -0.05, 0.04)
		if absf(fb.size.x - 1.0) > 0.001 or absf(fb.size.z - 1.0) > 0.001:
			_fail("floor must be a 1x1 slab, AABB size %s" % str(fb.size))
	# the arch opening: clear 0.7 wide up to the springing, and still clear at 1.8 in the middle
	var spring: float = kit.ARCH_SPRING
	for edge in [nw, ne]:
		var arch: Node3D = kit.build_arch(edge, 7)
		if _blocks_passage(arch, edge == nw, 0.7, spring) or _blocks_passage(arch, edge == nw, 0.4, 1.8):
			_fail("arch %s: geometry inside the opening (0.7 wide to the springing %.2f, 0.4 wide to 1.8)" % ["NW" if edge == nw else "NE", spring])
		arch.free()
	if not _failed:
		print("  PASS: kit bounds (walls x variants, columns, arches, doors, floors, stairs)")
	_failed = _failed or was_failed

func _kit_aabb_free(root: Node3D) -> AABB:
	var b := _kit_aabb(root)
	root.free()
	return b

# True if any triangle vertex lies inside the box of the passage centred on the edge (along 0.5 +- w/2,
# y in (0.02, h), any depth). Vertices are the corners of every face, so a face spanning the hole shows up.
func _blocks_passage(root: Node3D, nw: bool, w: float, h: float) -> bool:
	var a0 := 0.5 - w * 0.5 + 0.001
	var a1 := 0.5 + w * 0.5 - 0.001
	for v in _vertices(root):
		var along := v.z if nw else v.x
		if along > a0 and along < a1 and v.y > 0.02 and v.y < h:
			return true
	return false

# True when something stands in the middle of the edge at this height: a ray through the wall meets a triangle.
func _stops_ray(root: Node3D, nw: bool, height: float) -> bool:
	var from := Vector3(-2.0, height, 0.503) if nw else Vector3(0.503, height, -2.0)
	var dir := Vector3.RIGHT if nw else Vector3.BACK
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var f := mi.mesh.get_faces()
		for i in range(0, f.size(), 3):
			if Geometry3D.ray_intersects_triangle(from, dir, f[i], f[i + 1], f[i + 2]) != null:
				return true
	return false

func _test_kit_determinism(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var nw: int = kit.Edge.NW
	var a: Node3D = kit.build_wall(nw, 7)
	var b: Node3D = kit.build_wall(nw, 7)
	var c: Node3D = kit.build_wall(nw, 8)
	var va := _vertices(a)
	var vb := _vertices(b)
	var vc := _vertices(c)
	if va.is_empty():
		_fail("build_wall(NW, 7) has no vertices")
	if va != vb:
		_fail("build_wall(NW, 7) twice gives different vertices (%d vs %d)" % [va.size(), vb.size()])
	if va == vc:
		_fail("build_wall(NW, 7) and build_wall(NW, 8) are identical")
	for n in [a, b, c]:
		n.free()
	if not _failed:
		print("  PASS: kit determinism (same seed same mesh, seeds 7 and 8 differ)")
	_failed = _failed or was_failed

# The leaf's hinge node turns about y by 90 degrees when fully open, and 0 when closed.
func _hinge_yaw_deg(leaf: Node3D) -> float:
	var parts: Array = []
	_collect_meshes(leaf, Transform3D.IDENTITY, parts)
	if parts.is_empty():
		return NAN
	var xf: Transform3D = parts[0][1]
	var x_axis := xf.basis.x
	return rad_to_deg(atan2(-x_axis.z, x_axis.x))

func _test_door(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	for edge in [kit.Edge.NW, kit.Edge.NE]:
		var leaf: Node3D = kit.build_door_leaf(edge, 7)
		var closed := _hinge_yaw_deg(leaf)
		if is_nan(closed) or absf(closed) > 1.0:
			_fail("closed door leaf (edge %d) is turned %.1f deg" % [edge, closed])
		kit.set_door_open(leaf, 1.0)
		var open := _hinge_yaw_deg(leaf)
		if absf(absf(open) - 90.0) > 1.0:
			_fail("set_door_open(leaf, 1.0) turned the leaf (edge %d) %.1f deg, want 90 +- 1" % [edge, open])
		# open, the leaf swings into the cell: it stays inside it
		var b := _kit_aabb(leaf)
		if b.position.x < -0.05 or b.position.z < -0.05 or b.end.x > 1.05 or b.end.z > 1.05:
			_fail("open door leaf (edge %d) leaves its cell: %s" % [edge, str(b)])
		kit.set_door_open(leaf, 0.0)
		if absf(_hinge_yaw_deg(leaf)) > 1.0:
			_fail("set_door_open(leaf, 0.0) does not close the leaf (edge %d)" % edge)
		leaf.free()
	if not _failed:
		print("  PASS: door leaf swings 0..90 deg about its hinge")
	_failed = _failed or was_failed

# Item 77 (owner 2026-12-15): the tallest hero walks under every door lintel with HEADROOM to spare, in every theme
# (the door frame and leaf are shared by all of them), the leaf fits its opening and the frame stays under the wall top.
func _test_door_clearance(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var clear := TALLEST_HERO + HEADROOM
	if float(kit.DOOR_HEIGHT) < clear:
		_fail("DOOR_HEIGHT %.2f < tallest hero %.2f + %.2f" % [kit.DOOR_HEIGHT, TALLEST_HERO, HEADROOM])
	for theme in [kit.THEME_CATHEDRAL, kit.THEME_CATACOMBS, kit.THEME_CAVES, kit.THEME_HELL, kit.THEME_HIVE, kit.THEME_CRYPT]:
		kit.set_theme(theme)
		for edge in [kit.Edge.NW, kit.Edge.NE]:
			var nw: bool = edge == kit.Edge.NW
			var frame: Node3D = kit.build_door_frame(edge, 7)
			# the opening between the jambs is clear up to `clear`
			# the Cathedral's opening is round at the top (owner 2026-12-27): room for the head in its middle, for the shoulders all over
			var round_top: bool = theme == kit.THEME_CATHEDRAL
			if _blocks_passage(frame, nw, 0.36 if round_top else float(kit.DOOR_A1 - kit.DOOR_A0) - 0.04, clear - (0.03 if round_top else 0.0)) \
					or (round_top and _blocks_passage(frame, nw, float(kit.DOOR_A1 - kit.DOOR_A0) - 0.04, 1.75)):
				_fail("%s door frame (edge %d) blocks the opening below %.2f" % [theme, edge, clear])
			var fb := _kit_aabb_free(frame)
			if fb.end.y > float(kit.WALL_HEIGHT) + 0.001:
				_fail("%s door frame (edge %d) rises to %.3f, over the wall top %.2f" % [theme, edge, fb.end.y, kit.WALL_HEIGHT])
			var lb := _kit_aabb_free(kit.build_door_leaf(edge, 7))
			if lb.end.y > float(kit.DOOR_HEIGHT) or lb.end.y < float(kit.DOOR_HEIGHT) - 0.08:
				_fail("%s door leaf (edge %d) top %.3f does not fill the %.2f opening" % [theme, edge, lb.end.y, kit.DOOR_HEIGHT])
	kit.set_theme(kit.THEME_CATHEDRAL)
	if not _failed:
		print("  PASS: door openings clear the tallest hero + %.2f in every theme; leaves fit, frames under the wall top" % HEADROOM)
	_failed = _failed or was_failed

# Owner 2026-12-27 ("don't the Cathedral's doors stray too far from Legacy?"): there a door is a round-headed plank door of reddish wood in an
# arch of the arcade. Every other theme keeps the square one.
func _test_church_door(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var rise := func(leaf: Node3D) -> float:   # how much higher the leaf is in its middle than at its sides
		var side := 0.0
		var mid := 0.0
		var b := _kit_aabb(leaf)
		for mi: MeshInstance3D in leaf.find_children("*", "MeshInstance3D", true, false):
			var xf := (mi.get_parent() as Node3D).transform * mi.transform
			for s in mi.mesh.get_surface_count():
				for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var w := xf * v
					var a := (w.x - b.position.x) / b.size.x
					if a < 0.04 or a > 0.96:
						side = maxf(side, w.y)
					elif absf(a - 0.5) < 0.12:
						mid = maxf(mid, w.y)
		return mid - side
	for theme in [kit.THEME_CATHEDRAL, kit.THEME_CATACOMBS, kit.THEME_CRYPT]:
		kit.set_theme(theme)
		var leaf: Node3D = kit.build_door_leaf(kit.Edge.NE, 7)
		var up: float = rise.call(leaf)
		if (theme == kit.THEME_CATHEDRAL) != (up > 0.25):
			_fail("%s: a door leaf rises %.2f to its middle" % [theme, up])
		leaf.free()
	kit.set_theme(kit.THEME_CATHEDRAL)
	for edge in [kit.Edge.NW, kit.Edge.NE]:
		var bay: Node3D = kit.build_wall(edge, 7, false, &"door_bay")
		var frame: Node3D = kit.build_door_frame(edge, 7)
		var b := _kit_aabb(bay)
		var f := _kit_aabb(frame)
		if absf(b.end.y - f.end.y) > 0.01 or absf(b.size.x - f.size.x) > 0.03 or absf(b.size.z - f.size.z) > 0.03:
			_fail("the wall beside a door (edge %d) is no twin of its frame: %s, %s" % [edge, b, f])
		if not _stops_ray(bay, edge == kit.Edge.NW, 1.2) or _stops_ray(frame, edge == kit.Edge.NW, 1.2):
			_fail("edge %d: the arch beside a door is open, or the doorway is walled up" % edge)
		bay.free()
		frame.free()
	if not _failed:
		print("  PASS: the Cathedral's doors are round-headed, with a blind arch beside them")
	_failed = _failed or was_failed

func _test_kit() -> void:
	if not ResourceLoader.exists(KIT_PATH):
		_fail("missing %s" % KIT_PATH)
		return
	var kit: GDScript = load(KIT_PATH)
	if kit == null or not kit.can_instantiate():
		_fail("%s does not load" % KIT_PATH)
		return
	_test_kit_bounds(kit)
	_test_kit_determinism(kit)
	_test_door(kit)
	_test_door_clearance(kit)
	_test_church_door(kit)
	_test_hell_scale(kit)
	_test_hell_tusks(kit)
	_test_arcade(kit)
	_test_open_arches(kit)
	_test_apse(kit)
	_test_corner_post(kit)
	_test_hell_bone_frame(kit)
	_test_caves_slope(kit)

# Items 72/73 (owner 2026-12-15): Hell's spine walls stand taller than the tallest hero (the Barbarian's rig, 1.98)
# with headroom, a hero fits under a rib opening, and the bone column (item 80, was the demon totem) stays a thin post (its cell keeps a floor,
# test_remake_cathedral_builder).
const TALLEST_HERO := 1.98
const HEADROOM := 0.2
func _test_hell_scale(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	kit.set_theme(kit.THEME_HELL)
	var nw: int = kit.Edge.NW
	for edge in [nw, kit.Edge.NE]:
		var spine := _kit_aabb_free(kit.build_wall(edge, 7))
		# the membrane panel alone (the ribs rise above it): the wall's own height
		if float(kit.SPINE_HEIGHT) < TALLEST_HERO + HEADROOM:
			_fail("Hell SPINE_HEIGHT %.2f < tallest hero %.2f + %.2f" % [kit.SPINE_HEIGHT, TALLEST_HERO, HEADROOM])
		if spine.end.y < TALLEST_HERO + HEADROOM:
			_fail("Hell spine wall top %.2f < %.2f" % [spine.end.y, TALLEST_HERO + HEADROOM])
		var arch: Node3D = kit.build_arch(edge, 7)
		if _kit_aabb(arch).end.y < TALLEST_HERO + HEADROOM:
			_fail("Hell rib opening top %.2f < %.2f" % [_kit_aabb(arch).end.y, TALLEST_HERO + HEADROOM])
		if _blocks_passage(arch, edge == nw, 0.3, TALLEST_HERO + 0.05):
			_fail("Hell rib opening: a %.2f hero does not fit 0.3 wide through the middle" % TALLEST_HERO)
		arch.free()
	# item 80: the wall-end bone column (also a Hell pier's) stands over the spine so the wall reads hung between columns
	for col in [_kit_aabb_free(kit.build_column(7)), _kit_aabb_free(kit.build_wall_cap(7))]:
		if col.end.y < float(kit.SPINE_HEIGHT) + 0.1:
			_fail("Hell bone column top %.2f < spine %.2f + 0.1" % [col.end.y, kit.SPINE_HEIGHT])
		if col.size.x > 0.8 or col.size.z > 0.8:   # a thin post on the corner
			_fail("Hell bone column footprint %s exceeds 0.8 x 0.8" % str(col.size))
	var cap: Node3D = kit.build_wall_cap(7)
	if cap.name != "HellBoneColumn" or cap.get_child_count() != 1:
		_fail("Hell wall cap: %s with %d parts, want HellBoneColumn with one (bone) material" % [cap.name, cap.get_child_count()])
	cap.free()
	kit.set_theme(kit.THEME_CATHEDRAL)
	if not _failed:
		print("  PASS: Hell scale (spine walls, rib openings, bone columns clear the tallest hero)")
	_failed = _failed or was_failed

# Item 80 (owner 2026-12-16): Hell's lone pieces are bone tusks like the original's (pieces 304 / 308 tall, 314 small):
# a cluster round the cell's centre that stays inside the cell, sized like the original, curved (not a straight post),
# deterministic per seed.
func _test_hell_tusks(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	kit.set_theme(kit.THEME_HELL)
	for big in [true, false]:
		for seed in [1, 7, 42, 1999]:
			var t: Node3D = kit.build_tusks(seed, big)
			var b := _kit_aabb(t)
			var parts := []
			for ch in t.get_children():
				parts.append(String(ch.name))
			t.free()
			var lo: float = kit.TUSK_BIG_HEIGHT.x if big else kit.TUSK_SMALL_HEIGHT.x
			var hi: float = kit.TUSK_BIG_HEIGHT.y if big else kit.TUSK_SMALL_HEIGHT.y
			if b.end.y < lo * 0.9 or b.end.y > hi * 1.1:
				_fail("Hell tusks big=%s seed %d top %.2f outside %.2f..%.2f" % [big, seed, b.end.y, lo, hi])
			if b.position.x < -0.05 or b.position.z < -0.05 or b.end.x > 1.05 or b.end.z > 1.05:
				_fail("Hell tusks big=%s seed %d reach out of their cell: %s" % [big, seed, str(b)])
			if b.size.x < 0.25 or b.size.z < 0.25:
				_fail("Hell tusks big=%s seed %d are a thin post (%s), not a splayed cluster" % [big, seed, str(b.size)])
			if parts != ["Bones", "Tips", "Rock"]:
				_fail("Hell tusks parts %s, want Bones, Tips, Rock" % str(parts))
	var a := _kit_aabb_free(kit.build_tusks(7, true))
	var a2 := _kit_aabb_free(kit.build_tusks(7, true))
	if not a.is_equal_approx(a2):
		_fail("Hell tusks are not deterministic per seed")
	if a.end.y < TALLEST_HERO * 0.95:
		_fail("Hell tall tusks %.2f: the original's stand about a hero tall" % a.end.y)
	kit.set_theme(kit.THEME_CATHEDRAL)
	if not _failed:
		print("  PASS: Hell tusks (tall and small clusters, inside their cell, deterministic)")
	_failed = _failed or was_failed

func _initialize() -> void:
	_test_materials()
	_test_kit()
	if _failed:
		print("FAIL: test_remake_cathedral_kit")
		quit(1)
	else:
		print("PASS: test_remake_cathedral_kit")
		quit(0)

# --- item 92: wall shapes after the original ---

# How far the piece reaches into its cell at (along the edge, height): the outermost triangle there, -1 where none is.
func _face_depth(verts: PackedVector3Array, nw: bool, along: float, y: float) -> float:
	var best := -1.0
	var p := Vector2(along, y)
	for i in range(0, verts.size() - 2, 3):
		var q: Array[Vector2] = []
		var d: Array[float] = []
		for k in 3:
			var v := verts[i + k]
			q.append(Vector2(v.z if nw else v.x, v.y))
			d.append(v.x if nw else v.z)
		var area := (q[1] - q[0]).cross(q[2] - q[0])
		if absf(area) < 0.0000001:
			continue
		var w1 := (p - q[0]).cross(q[2] - q[0]) / area
		var w2 := (q[1] - q[0]).cross(p - q[0]) / area
		if w1 < -0.0001 or w2 < -0.0001 or w1 + w2 > 1.0001:
			continue
		best = maxf(best, d[0] + (d[1] - d[0]) * w1 + (d[2] - d[0]) * w2)
	return best

# Cathedral: a blind round arch over two cells, one half in each, between piers.
func _test_arcade(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var t: float = kit.WALL_THICKNESS
	for edge in [kit.Edge.NW, kit.Edge.NE]:
		var nw: bool = edge == kit.Edge.NW
		for half in [&"arcade_a", &"arcade_b"]:
			var w: Node3D = kit.build_wall(edge, 7, false, half)
			var v := _vertices(w)
			_check_bounds("%s %s" % [half, "NW" if nw else "NE"], w, -0.05, float(kit.WALL_HEIGHT) + 0.05)
			var to_mid := func(a: float) -> float: return a if half == &"arcade_a" else 1.0 - a   # 1 = the arch's middle
			for at in [[0.55, 0.9], [0.95, 0.9], [0.95, 1.75]]:
				var d := _face_depth(v, nw, to_mid.call(at[0]), at[1])
				if d < 0.05 or d > t - 0.08:
					_fail("%s: the blind arch at %s is %.3f deep into the cell, want a recess behind %.2f" % [half, at, d, t - 0.08])
			for at in [[0.07, 0.8], [0.2, 2.1], [0.95, 2.2]]:
				var d := _face_depth(v, nw, to_mid.call(at[0]), at[1])
				if d < t - 0.001:
					_fail("%s: the pier or the wall over the arch at %s stands at %.3f, want the face %.2f" % [half, at, d, t])
	# every builder switches the dressed-stone UV off again: left on, all later meshes of every kit would take it
	for piece: Node3D in [kit.build_wall(0, 7), kit.build_wall(0, 7, true, &"niche"), kit.build_wall(1, 3, false, &"chains"), kit.build_arch(0, 7), kit.build_door_frame(1, 7), kit.build_column(7),
			load("res://scripts/remake/dungeon/stairs_kit.gd")._cathedral_up(7, false), load("res://scripts/remake/dungeon/stairs_kit.gd")._cathedral_down(7)]:
		piece.free()
		if load("res://scripts/remake/procgen/mesh_kit.gd").flat_uv != Vector2.INF:
			_fail("a Cathedral piece left the dressed-stone UV on")
	if not _failed:
		print("  PASS: Cathedral arcade (recess between piers, both halves, both edges)")
	_failed = _failed or was_failed

# Plan item 111: the deep niche of the original, a vaulted hollow behind the arch with a floor of its own: a cross or a knight stands in it.
func _test_apse(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var t: float = kit.WALL_THICKNESS
	for edge in [kit.Edge.NW, kit.Edge.NE]:
		var nw: bool = edge == kit.Edge.NW
		for half in [&"apse_a", &"apse_b"]:
			var w: Node3D = kit.build_wall(edge, 7, false, half)
			var v := _vertices(w)
			for p in v:                            # behind the wall's edge the niche only, and nothing over the wall or beside the cell
				var along := p.z if nw else p.x
				var out := p.x if nw else p.z
				if out < -0.3 or out > 0.5 or along < -0.05 or along > 1.05 or p.y < -0.05 or p.y > float(kit.WALL_HEIGHT) + 0.05 or (out < -0.05 and p.y > 1.97):
					_fail("%s: a corner of it at %s" % [half, p])
					break
			var to_mid := func(a: float) -> float: return a if half == &"apse_a" else 1.0 - a
			var last := t
			for a: float in [0.3, 0.6, 0.98]:      # deeper towards the middle
				var d := _face_depth(v, nw, to_mid.call(a), 0.8)
				if d > last - 0.05:
					_fail("%s: at %.2f the niche is at %.3f, want it deeper than %.3f" % [half, a, d, last])
				last = d
			if last > -0.2 or last < -0.3:
				_fail("%s: the niche's back is at %.3f, want about -0.23" % [half, last])
			var high := _face_depth(v, nw, to_mid.call(0.98), 1.8)
			if high < last + 0.1 or high > t:
				_fail("%s: the vault comes forward to %.3f under its crown, the back is at %.3f" % [half, high, last])
			for at in [[0.07, 0.8], [0.2, 2.1], [0.95, 2.2]]:
				var d := _face_depth(v, nw, to_mid.call(at[0]), at[1])
				if d < t - 0.001:
					_fail("%s: the pier or the wall over the arch at %s stands at %.3f, want the face %.2f" % [half, at, d, t])
			var ground := INF
			for p in v:                            # the niche's floor, as far back as it goes
				ground = minf(ground, p.x if nw else p.z) if p.y < 0.03 else ground
			if ground > -0.2:
				_fail("%s: its floor ends at %.3f, the niche goes back to %.3f" % [half, ground, last])
			w.free()
	if not _failed:
		print("  PASS: Cathedral niche (deep, vaulted, with a floor, both halves, both edges)")
	_failed = _failed or was_failed

# 2026-12-23, after the original (owner: "a rácsos boltívek helyett alacsonyabb fal van"): the Cathedral's archways and its
# barred arches are the blind arch's shape, cut through the wall and as high as it; bars fill the barred one.
func _test_open_arches(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	var h: float = kit.WALL_HEIGHT
	for edge in [kit.Edge.NW, kit.Edge.NE]:
		var nw: bool = edge == kit.Edge.NW
		for half in [&"arch_a", &"arch_b", &"fence_a", &"fence_b"]:
			var w: Node3D = kit.build_wall(edge, 7, false, half)
			var tag := "%s %s" % [half, "NW" if nw else "NE"]
			var stone := _part_vertices(w, "Stone")
			var to_mid := func(a: float) -> float: return a if String(half).ends_with("_a") else 1.0 - a   # 1 = the arch's middle
			for at in [[0.3, 0.05], [0.55, 0.9], [0.95, 0.4], [0.95, 1.75]]:
				if _face_depth(stone, nw, to_mid.call(at[0]), at[1]) > 0.0:
					_fail("%s: stone in the opening at %s" % [tag, at])
			for at in [[0.07, 0.8], [0.2, 2.1], [0.95, 2.2], [0.95, h - 0.05]]:
				if _face_depth(stone, nw, to_mid.call(at[0]), at[1]) < float(kit.WALL_THICKNESS) - 0.001:
					_fail("%s: no pier or no wall over the arch at %s" % [tag, at])
			var iron: Node = w.get_node_or_null("Bars")
			if (iron != null) != String(half).begins_with("fence"):
				_fail("%s: bars belong into the barred arch only" % tag)
			elif iron != null:
				var bars := _part_vertices(w, "Bars")
				var hit := 0
				for i in 60:   # a line across the opening, between two crossbars: it meets bars and gaps
					hit += int(_face_depth(bars, nw, to_mid.call(0.17 + 0.0135 * i), 0.62) > 0.0)
				if hit < 6 or hit > 24:
					_fail("%s: %d of 60 points across the opening are iron" % [tag, hit])
				for v in bars:
					var a: float = to_mid.call(v.z if nw else v.x)
					if v.y > 1.12 + sqrt(maxf(0.84 * 0.84 - (1.0 - a) * (1.0 - a), 0.0)) + 0.06:
						_fail("%s: a bar sticks out of the arch at %s" % [tag, v])
						break
			_check_bounds(tag, w, -0.05, h + 0.05)   # frees it
	if not _failed:
		print("  PASS: Cathedral archways and barred arches are open, as high as the wall, bars inside the arch")
	_failed = _failed or was_failed

# The pier where two walls that come from behind meet: it closes the corner, square, and stands out as they do.
func _test_corner_post(kit: GDScript) -> void:
	var post: Node3D = kit.build_corner(7)
	var v := _vertices(post)
	var box := AABB(v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(p)
	post.free()
	var t: float = kit.WALL_THICKNESS
	if absf(box.end.y - float(kit.WALL_HEIGHT)) > 0.005 or box.position.y < -0.01 or absf(box.end.x - box.end.z) > 0.001 or box.end.x < t + 0.03 or box.end.x > t + 0.1 or box.position.x < -0.02 or box.position.z < -0.02:
		_fail("corner pier: %s" % box)
	else:
		print("  PASS: the corner pier closes the walls' square")

# Hell: flesh held in a frame of bone: a beam along the floor, one along the top, a post between them.
func _test_hell_bone_frame(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	kit.set_theme(kit.THEME_HELL)
	for edge in [kit.Edge.NW, kit.Edge.NE]:
		var nw: bool = edge == kit.Edge.NW
		var w: Node3D = kit.build_wall(edge, 7)
		var bones := w.find_child("Bones", true, false) as MeshInstance3D
		if bones == null or w.find_child("Flesh", true, false) == null:
			_fail("a Hell wall has Flesh and Bones")
			w.free()
			continue
		var v: PackedVector3Array = bones.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var top: float = kit.SPINE_HEIGHT
		for a in [0.02, 0.25, 0.5, 0.75, 0.98]:
			if _face_depth(v, nw, a, 0.14) < 0.24:
				_fail("no bone beam along the floor at %.2f (%.3f)" % [a, _face_depth(v, nw, a, 0.14)])
		for y in [0.6, 1.1, 1.6]:
			if _face_depth(v, nw, 0.5, y) < 0.2:
				_fail("no bone post at height %.1f" % y)
		if _face_depth(v, nw, 0.02, top - 0.18) < 0.2 or _face_depth(v, nw, 0.5, top - 0.05) < 0.2:
			_fail("no bone beam along the top")
		w.free()
	kit.set_theme(kit.THEME_CATHEDRAL)
	if not _failed:
		print("  PASS: Hell walls are flesh in a frame of bone")
	_failed = _failed or was_failed

# Caves: one rock face that leans back from a broad foot and runs on without a step into the next cell's.
func _test_caves_slope(kit: GDScript) -> void:
	var was_failed := _failed
	_failed = false
	kit.set_theme(kit.THEME_CAVES)
	for edge in [kit.Edge.NW, kit.Edge.NE]:
		var nw: bool = edge == kit.Edge.NW
		var here := Vector2i(20, 30)
		var next := here + (Vector2i(0, 1) if nw else Vector2i(1, 0))
		var a: Node3D = kit.build_wall(edge, 7, false, &"", here)
		var b: Node3D = kit.build_wall(edge, 8, false, &"", next)
		var va := _vertices(a)
		var vb := _vertices(b)
		var box := _check_bounds("caves wall", a, -0.05, float(kit.WALL_HEIGHT) + 0.4, -0.05, 1.0)
		b.free()
		if box.end.y < float(kit.WALL_HEIGHT) * 0.85:
			_fail("a cave wall is only %.2f high" % box.end.y)
		for y in [0.2, 0.8, 1.4, 1.9]:
			var da := _face_depth(va, nw, 0.9999, y)
			var db := _face_depth(vb, nw, 0.0001, y)
			if absf(da - db) > 0.01:
				_fail("the rock steps by %.3f between two cells at height %.1f" % [absf(da - db), y])
		var foot := 0.0
		var crest := 0.0
		for along in [0.1, 0.3, 0.5, 0.7, 0.9]:
			foot += _face_depth(va, nw, along, 0.1) / 5.0
			crest += _face_depth(va, nw, along, 1.9) / 5.0
		if foot - crest < 0.25:
			_fail("the rock does not lean: foot %.2f, crest %.2f" % [foot, crest])
	kit.set_theme(kit.THEME_CATHEDRAL)
	if not _failed:
		print("  PASS: Caves walls are one leaning rock face, continuous over the cells")
	_failed = _failed or was_failed
