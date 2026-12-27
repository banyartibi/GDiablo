class_name RemakeHouseGenerator
extends RefCounted

# A Tristram house, built in code: stone plinth, timber-framed plaster walls, gable roof with shingles,
# chimney, door and windows. The root sits at the footprint's corner (0, 0, 0) and everything stays inside
# [0, footprint.x] x [0, footprint.y]: walls are inset 0.15 cell and the roof's overhang stops just short
# of the footprint edge, so a house never covers a cell the engine lets you walk on.
#
# The body is built with its long side along local X and the door on local +Z, then turned so the door
# faces +X or +Z: the sides the Diablo camera sees.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const SH_PLASTER := preload("res://shaders/remake/remake_timber_plaster.gdshader")
const SH_SHINGLES := preload("res://shaders/remake/remake_shingles.gdshader")
const SH_STONE := preload("res://shaders/remake/remake_stone.gdshader")
const SH_WOOD := preload("res://shaders/remake/remake_wood.gdshader")

const INSET := 0.15
const OVERHANG := 0.14
const STOREY_HEIGHT := 2.4   # the Warrior is 1.8: door 1.92, eaves well above his head
const PLINTH_HEIGHT := 0.25
const AWNING_DEPTH := 0.5
const ROOF_TINTS := [Color(0.20, 0.21, 0.24), Color(0.28, 0.19, 0.14), Color(0.25, 0.24, 0.18), Color(0.18, 0.17, 0.16)]   # dark slate, old tile, mossy, soot

static func _mat(shader: Shader, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

static func _part(parent: Node3D, part_name: String, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = RemakeMeshKit.commit(st)
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

# door_side: the world cell direction the door faces ((1,0) +X, (-1,0), (0,1) +Z, (0,-1)); ZERO keeps the
# default (local +Z, the camera side). door_t: where along that wall, 0..1 from the footprint's low corner
# (-1: middle). style: the owner's building ("forge", "tavern", "healer", "witch" or "").
# setback (with a door_side): the body stands that many cells back from the door-side edge of the footprint,
# leaving a strip in front of the door open (owner, 2026-12-15: Griswold stands right at his forge's front).
# awning: a small plain lean-to roof over the door, kept inside the footprint (it never reaches the strip's edge).
static func build(footprint_cells: Vector2i, seed: int, storeys: int = 1, door_side: Vector2i = Vector2i.ZERO, door_t: float = -1.0, style: String = "", setback: float = 0.0, awning: bool = false) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(seed, footprint_cells.x, footprint_cells.y))
	var w := float(footprint_cells.x)
	var d := float(footprint_cells.y)
	var ox := 0.0   # the body's footprint corner after the setback
	var oz := 0.0
	if door_side == Vector2i.ZERO:
		setback = 0.0
	if door_side.x != 0:
		setback = clampf(setback, 0.0, w - 1.0)
		w -= setback
		ox = setback if door_side.x < 0 else 0.0
	elif door_side.y != 0:
		setback = clampf(setback, 0.0, d - 1.0)
		d -= setback
		oz = setback if door_side.y < 0 else 0.0
	var along_x := w >= d
	var big := maxf(w, d)
	var small := minf(w, d)
	var a := big * 0.5 - INSET     # half wall length (local X)
	var b := small * 0.5 - INSET   # half wall depth (local Z)
	var ht := STOREY_HEIGHT * float(maxi(storeys, 1))
	var ridge_h := 2.0 * b * rng.randf_range(0.50, 0.62)
	var roof_t := clampf(ridge_h * 0.06, 0.04, 0.12)

	var root := Node3D.new()
	root.name = "RemakeHouse"
	var body := Node3D.new()
	body.name = "Body"
	body.transform = Transform3D(Basis.IDENTITY if along_x else Basis(Vector3.UP, PI * 0.5), Vector3(ox + w * 0.5, 0.0, oz + d * 0.5))
	root.add_child(body)

	var plaster := Color.from_hsv(rng.randf_range(0.08, 0.12), rng.randf_range(0.10, 0.20), rng.randf_range(0.52, 0.64))
	var roof_tint: Color = ROOF_TINTS[rng.randi() % ROOF_TINTS.size()]
	if style == "witch":
		# Adria's hut: soot-dark walls and roof
		plaster = Color.from_hsv(plaster.h, plaster.s * 0.8, plaster.v * 0.62)
		roof_tint = Color(0.14, 0.13, 0.13)

	# plinth
	var st := _new_st()
	RemakeMeshKit.add_bevel_box(st, Vector3(0, PLINTH_HEIGHT * 0.5, 0), Vector3(2.0 * a + 0.06, PLINTH_HEIGHT, 2.0 * b + 0.06), 0.04)
	_part(body, "Plinth", st, _mat(SH_STONE, {"base_color": Color(0.36, 0.34, 0.31)}))

	# walls and gables
	st = _new_st()
	RemakeMeshKit.add_bevel_box(st, Vector3(0, ht * 0.5, 0), Vector3(2.0 * a, ht, 2.0 * b), 0.03)
	var apex := ht + ridge_h - roof_t
	for sx in [-1.0, 1.0]:
		RemakeMeshKit.add_polygon(st, PackedVector3Array([
			Vector3(sx * a, ht, -b), Vector3(sx * a, ht, b), Vector3(sx * a, apex, 0)]), Vector3(sx, 0, 0))
	_part(body, "Walls", st, _mat(SH_PLASTER, {"base_color": plaster}))

	# door: by default on the local +Z face at a seeded spot; with door_side, on the wall facing that way,
	# at door_t along it (converted into the body's local space, which may be turned 90 degrees)
	var door_x := rng.randf_range(-a * 0.35, a * 0.35)
	var door_w := 0.82
	var door_h := 1.92
	var door_face := Vector3(0, 0, 1)   # local outward normal of the door's wall
	var door_u := door_x                # along that wall: local x on a Z face, local z on an X face
	if door_side != Vector2i.ZERO:
		var tt := clampf(door_t if door_t >= 0.0 else 0.5, 0.0, 1.0)
		var p := Vector3(ox + tt * w, 0.0, oz + tt * d)
		if door_side.x > 0: p.x = ox + w
		elif door_side.x < 0: p.x = ox
		elif door_side.y > 0: p.z = oz + d
		else: p.z = oz
		var lp: Vector3 = body.transform.affine_inverse() * p
		door_face = (body.transform.basis.inverse() * Vector3(door_side.x, 0, door_side.y)).round()
		if absf(door_face.z) > 0.5:
			door_u = clampf(lp.x, -a + 0.6, a - 0.6)
		else:
			door_u = clampf(lp.z, -b + 0.55, b - 0.55)
	var door_on_z := absf(door_face.z) > 0.5
	var door_sign := door_face.z if door_on_z else door_face.x

	# timber frame: vertical members (posts) and horizontal members (plates, sills, lintels)
	var vert := _new_st()
	var horiz := _new_st()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			RemakeMeshKit.add_bevel_box(vert, Vector3(sx * a, ht * 0.5, sz * b), Vector3(0.16, ht, 0.16), 0.025)
	for s in [-1.0, 1.0]:
		for y in [ht - 0.07, PLINTH_HEIGHT + 0.07]:
			RemakeMeshKit.add_bevel_box(horiz, Vector3(0, y, s * b), Vector3(2.0 * a + 0.16, 0.14, 0.14), 0.02)
			RemakeMeshKit.add_bevel_box(horiz, Vector3(s * a, y, 0), Vector3(0.14, 0.14, 2.0 * b + 0.16), 0.02)
		for k in range(1, maxi(storeys, 1)):
			var y := STOREY_HEIGHT * float(k)
			RemakeMeshKit.add_bevel_box(horiz, Vector3(0, y, s * b), Vector3(2.0 * a + 0.16, 0.14, 0.14), 0.02)
			RemakeMeshKit.add_bevel_box(horiz, Vector3(s * a, y, 0), Vector3(0.14, 0.14, 2.0 * b + 0.16), 0.02)
	# intermediate posts on the long faces, about every 1.1 units, skipping the door opening
	var bays := maxi(int(round(2.0 * a / 1.1)), 2)
	var post_xs: Array[float] = []
	for k in range(1, bays):
		var x := -a + 2.0 * a * float(k) / float(bays)
		post_xs.append(x)
		for sz in [-1.0, 1.0]:
			if door_on_z and sz == door_sign and absf(x - door_u) < door_w * 0.5 + 0.12:
				continue
			RemakeMeshKit.add_bevel_box(vert, Vector3(x, ht * 0.5, sz * b), Vector3(0.12, ht, 0.12), 0.02)
	# door frame
	var jamb_off := door_w * 0.5 + 0.06
	if door_on_z:
		for s in [-1.0, 1.0]:
			RemakeMeshKit.add_bevel_box(vert, Vector3(door_u + s * jamb_off, PLINTH_HEIGHT + door_h * 0.5, door_sign * b), Vector3(0.12, door_h, 0.13), 0.02)
		RemakeMeshKit.add_bevel_box(horiz, Vector3(door_u, PLINTH_HEIGHT + door_h + 0.06, door_sign * b), Vector3(door_w + 0.24, 0.12, 0.13), 0.02)
	else:
		for s in [-1.0, 1.0]:
			RemakeMeshKit.add_bevel_box(vert, Vector3(door_sign * a, PLINTH_HEIGHT + door_h * 0.5, door_u + s * jamb_off), Vector3(0.13, door_h, 0.12), 0.02)
		RemakeMeshKit.add_bevel_box(horiz, Vector3(door_sign * a, PLINTH_HEIGHT + door_h + 0.06, door_u), Vector3(0.13, 0.12, door_w + 0.24), 0.02)

	# windows: one or two per long face, one in each gable; panes go into the single WindowGlow mesh
	var panes := _new_st()
	var win_w := 0.5
	var win_h := 0.62
	var win_y := PLINTH_HEIGHT + 1.15
	var window_bays := {}   # Vector2i(face sign, bay index) -> true; braces stay out of these bays
	for sz in [-1.0, 1.0]:
		var count := 1 + rng.randi() % 2
		var placed := 0
		var candidates := post_xs.duplicate()
		candidates.append(-a)
		candidates.append(a)
		candidates.sort()
		for k in range(candidates.size() - 1):
			if placed >= count:
				break
			var cx: float = (candidates[k] + candidates[k + 1]) * 0.5
			if door_on_z and sz == door_sign and absf(cx - door_u) < door_w * 0.5 + win_w * 0.5 + 0.2:
				continue
			if rng.randf() < 0.35 and k < candidates.size() - 2:
				continue
			_add_window(panes, horiz, vert, Vector3(cx, win_y, sz * b), Vector3(0, 0, sz), win_w, win_h)
			window_bays[Vector2i(int(sz), k)] = true
			placed += 1
	for sx in [-1.0, 1.0]:
		_add_window(panes, horiz, vert, Vector3(sx * a, ht + ridge_h * 0.28, 0), Vector3(sx, 0, 0), win_w * 0.9, win_h * 0.8)
	_part(body, "BeamsV", vert, _mat(SH_WOOD, {"grain_vertical": true}))
	_part(body, "BeamsH", horiz, _mat(SH_WOOD, {"grain_vertical": false}))
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.10, 0.12, 0.15)
	glow_mat.roughness = 0.15
	glow_mat.metallic_specular = 0.8
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.62, 0.28)
	glow_mat.emission_energy_multiplier = 0.0   # night lighting (milestone 4) raises it
	_part(body, "WindowGlow", panes, glow_mat)

	# diagonal braces in the end bays of the long faces
	var bay := 2.0 * a / float(bays)
	var brace_h := ht - PLINTH_HEIGHT - 0.3
	var brace_len := sqrt(bay * bay + brace_h * brace_h) * 0.92
	var brace_ang := atan2(bay, brace_h)
	var brace_mat := _mat(SH_WOOD, {"grain_vertical": true})
	for sz in [-1.0, 1.0]:
		for side in [-1.0, 1.0]:
			if door_on_z and sz == door_sign and absf(side * (a - bay * 0.5) - door_u) < bay * 0.5 + door_w * 0.5:
				continue
			if window_bays.has(Vector2i(int(sz), 0 if side < 0.0 else bays - 1)):
				continue
			var bst := _new_st()
			RemakeMeshKit.add_bevel_box(bst, Vector3.ZERO, Vector3(0.1, brace_len, 0.1), 0.015)
			var brace := _part(body, "Brace", bst, brace_mat)
			brace.transform = Transform3D(Basis(Vector3(0, 0, 1), side * brace_ang), Vector3(side * (a - bay * 0.5), PLINTH_HEIGHT + 0.15 + brace_h * 0.5, sz * (b + 0.01)))

	# door leaf and step
	var door := _new_st()
	var step := _new_st()
	if door_on_z:
		RemakeMeshKit.add_bevel_box(door, Vector3(door_u, PLINTH_HEIGHT + door_h * 0.5, door_sign * (b + 0.025)), Vector3(door_w, door_h, 0.07), 0.015)
		RemakeMeshKit.add_bevel_box(step, Vector3(door_u, 0.04, door_sign * (b + 0.075)), Vector3(door_w + 0.2, 0.08, 0.12), 0.02)
	else:
		RemakeMeshKit.add_bevel_box(door, Vector3(door_sign * (a + 0.025), PLINTH_HEIGHT + door_h * 0.5, door_u), Vector3(0.07, door_h, door_w), 0.015)
		RemakeMeshKit.add_bevel_box(step, Vector3(door_sign * (a + 0.075), 0.04, door_u), Vector3(0.12, 0.08, door_w + 0.2), 0.02)
	_part(body, "Door", door, _mat(SH_WOOD, {"grain_vertical": true, "base_color": Color(0.18, 0.12, 0.08)}))
	_part(body, "Step", step, _mat(SH_STONE, {"base_color": Color(0.40, 0.38, 0.35)}))
	if style == "tavern" or style == "healer":
		_add_sign(body, style, door_face, door_on_z, door_sign, door_u + door_w * 0.5 + 0.55, a, b)
	if awning:
		# out from the wall by at most the open strip (setback + inset) less a margin, so it stays in the footprint
		var reach := minf(AWNING_DEPTH, setback + INSET - 0.1)
		if reach > 0.15:
			_add_awning(body, door_on_z, door_sign, door_u, door_w, a, b, reach)

	# roof, ridge cap, chimney
	var roof := _new_st()
	RemakeMeshKit.add_gable_roof(roof, Vector3(0, ht, 0), Vector3(2.0 * a, 0, 2.0 * b), ridge_h, OVERHANG)
	_part(body, "Roof", roof, _mat(SH_SHINGLES, {"base_color": roof_tint}))
	var cap := _new_st()
	RemakeMeshKit.add_bevel_box(cap, Vector3(0, ht + ridge_h, 0), Vector3(2.0 * a + 2.0 * OVERHANG, 0.12, 0.16), 0.03)
	_part(body, "RidgeCap", cap, _mat(SH_WOOD, {"grain_vertical": false, "base_color": Color(0.17, 0.12, 0.09)}))
	var chim := _new_st()
	var chim_x := a * 0.55 * (1.0 if rng.randf() < 0.5 else -1.0)
	var chim_bottom := ht - 0.2
	var chim_top := ht + ridge_h + 0.45
	RemakeMeshKit.add_bevel_box(chim, Vector3(chim_x, (chim_bottom + chim_top) * 0.5, -b * 0.35), Vector3(0.42, chim_top - chim_bottom, 0.42), 0.04)
	RemakeMeshKit.add_bevel_box(chim, Vector3(chim_x, chim_top + 0.05, -b * 0.35), Vector3(0.5, 0.1, 0.5), 0.03)
	_part(body, "Chimney", chim, _mat(SH_STONE, {"base_color": Color(0.32, 0.30, 0.28)}))
	if style == "forge":
		# Griswold's forge: the chimney's mouth glows with the fire below
		var glow := _new_st()
		RemakeMeshKit.add_bevel_box(glow, Vector3(chim_x, chim_top + 0.11, -b * 0.35), Vector3(0.3, 0.03, 0.3), 0.0)
		var fire := StandardMaterial3D.new()
		fire.albedo_color = Color(0.2, 0.06, 0.02)
		fire.emission_enabled = true
		fire.emission = Color(1.0, 0.42, 0.12)
		fire.emission_energy_multiplier = 4.0
		_part(body, "ForgeGlow", glow, fire)
	return root

# A plain lean-to over the door: one shallow plank slab from the wall above the door frame, sloping down
# and out by `reach`, on two iron brackets. Low (2.3..2.4) and short, so a person standing in front of the
# door is not under it.
static func _add_awning(body: Node3D, on_z: bool, face: float, u: float, door_w: float, a: float, b: float, reach: float) -> void:
	var span := door_w + 0.6
	var y_wall := PLINTH_HEIGHT + 1.92 + 0.26
	var drop := 0.1
	var root := Node3D.new()
	root.name = "Awning"
	body.add_child(root)
	var slab := _new_st()
	var t := 0.06
	var slope := atan2(drop, reach)
	var c_out := reach * 0.5
	var c_y := y_wall - drop * 0.5
	var mid: Vector3 = (Vector3(u, c_y, face * (b + c_out)) if on_z else Vector3(face * (a + c_out), c_y, u))
	var size: Vector3 = (Vector3(span, t, reach) if on_z else Vector3(reach, t, span))
	RemakeMeshKit.add_bevel_box(slab, Vector3.ZERO, size, 0.015)
	var mi := _part(root, "AwningRoof", slab, _mat(SH_SHINGLES, {"base_color": Color(0.24, 0.19, 0.15)}))
	# tilt down and away from the wall about the axis along the wall
	var tilt: Basis = Basis(Vector3(1, 0, 0), slope * face) if on_z else Basis(Vector3(0, 0, 1), -slope * face)
	mi.transform = Transform3D(tilt, mid)
	var br := _new_st()
	for s in [-1.0, 1.0]:
		var uu: float = u + float(s) * (span * 0.5 - 0.12)
		var p: Vector3 = (Vector3(uu, y_wall - 0.32, face * (b + reach * 0.35)) if on_z else Vector3(face * (a + reach * 0.35), y_wall - 0.32, uu))
		var sz: Vector3 = (Vector3(0.05, 0.05, reach * 0.7) if on_z else Vector3(reach * 0.7, 0.05, 0.05))
		RemakeMeshKit.add_bevel_box(br, p, sz, 0.0)
		var pv: Vector3 = (Vector3(uu, y_wall - 0.2, face * (b + 0.03)) if on_z else Vector3(face * (a + 0.03), y_wall - 0.2, uu))
		RemakeMeshKit.add_bevel_box(br, pv, Vector3(0.05, 0.3, 0.05), 0.0)
	_part(root, "AwningBrackets", br, _mat(SH_STONE, {"base_color": Color(0.16, 0.15, 0.15)}))

# A hanging shop sign on the door's wall, beside the door: an iron bracket out of the wall above head
# height and a board perpendicular to the wall (readable from the street), with an emblem on both faces.
static func _add_sign(body: Node3D, style: String, out: Vector3, on_z: bool, face: float, u: float, a: float, b: float) -> void:
	var along := Vector3(1, 0, 0) if on_z else Vector3(0, 0, 1)
	var limit := (a if on_z else b) - 0.3
	var su := clampf(u, -limit, limit)
	var p0 := Vector3(su, 0.0, face * b) if on_z else Vector3(face * a, 0.0, su)
	var sign := Node3D.new()
	sign.name = "Sign"
	body.add_child(sign)
	var o := out.abs()
	var bracket := _new_st()
	RemakeMeshKit.add_bevel_box(bracket, p0 + out * 0.32 + Vector3(0, 2.38, 0), o * 0.64 + along * 0.05 + Vector3(0, 0.05, 0), 0.01)
	_part(sign, "Bracket", bracket, _mat(SH_STONE, {"base_color": Color(0.16, 0.15, 0.15)}))
	var board := _new_st()
	RemakeMeshKit.add_bevel_box(board, p0 + out * 0.42 + Vector3(0, 2.15, 0), o * 0.44 + along * 0.04 + Vector3(0, 0.34, 0), 0.015)
	_part(sign, "Board", board, _mat(SH_WOOD, {"grain_vertical": false, "base_color": Color(0.22, 0.15, 0.10)}))
	var emblem := _new_st()
	var c := p0 + out * 0.42 + Vector3(0, 2.15, 0)
	for s in [-1.0, 1.0]:
		var f: Vector3 = c + along * s * 0.025
		if style == "tavern":
			# a tankard
			RemakeMeshKit.add_bevel_box(emblem, f + Vector3(0, -0.01, 0), o * 0.12 + along * 0.012 + Vector3(0, 0.16, 0), 0.0)
			RemakeMeshKit.add_bevel_box(emblem, f + out * 0.09 + Vector3(0, 0.0, 0), o * 0.04 + along * 0.012 + Vector3(0, 0.09, 0), 0.0)
		else:
			# a healer's cross
			RemakeMeshKit.add_bevel_box(emblem, f, o * 0.06 + along * 0.012 + Vector3(0, 0.22, 0), 0.0)
			RemakeMeshKit.add_bevel_box(emblem, f + Vector3(0, 0.03, 0), o * 0.2 + along * 0.012 + Vector3(0, 0.06, 0), 0.0)
	var tint := Color(0.55, 0.45, 0.25) if style == "tavern" else Color(0.45, 0.06, 0.05)
	_part(sign, "Emblem", emblem, _mat(SH_STONE, {"base_color": tint}))

# A window on a wall face: a pane (into `panes`), sill and lintel (horizontal) and two jambs (vertical).
static func _add_window(panes: SurfaceTool, horiz: SurfaceTool, vert: SurfaceTool, c: Vector3, n: Vector3, ww: float, wh: float) -> void:
	var on_x := absf(n.x) > 0.5
	var out := n * 0.02
	var pane_size := Vector3(0.03, wh, ww) if on_x else Vector3(ww, wh, 0.03)
	RemakeMeshKit.add_bevel_box(panes, c + out, pane_size, 0.0)
	var across := Vector3(0, 0, 1) if on_x else Vector3(1, 0, 0)
	var frame_depth := Vector3(0.12, 0, 0) if on_x else Vector3(0, 0, 0.12)
	for sy in [-1.0, 1.0]:
		var sz_h := Vector3(0, 0.09, 0) + frame_depth + across * (ww + 0.2)
		RemakeMeshKit.add_bevel_box(horiz, c + Vector3(0, sy * (wh * 0.5 + 0.045), 0), sz_h, 0.015)
	for s in [-1.0, 1.0]:
		var sz_v := Vector3(0, wh, 0) + frame_depth + across * 0.09
		RemakeMeshKit.add_bevel_box(vert, c + across * s * (ww * 0.5 + 0.045), sz_v, 0.015)
