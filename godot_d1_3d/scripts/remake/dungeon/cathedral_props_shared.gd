extends RefCounted

# What the level objects (cathedral_props.gd, objects/object_store.gd) and the set pieces share: the meta keys, the flame's
# light, blood on the floor and a few box helpers.

const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const RemakeCathedralKit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const SH_PROP := preload("res://shaders/remake/remake_crypt_prop.gdshader")

const META_KIND := &"prop_kind"
const META_STATE := &"prop_state"
const META_STATES := &"prop_states"
const META_POSES := &"prop_poses"

const FLAME_COLOR := Color("#ff8a3a")
const FLAME_RANGE := 4.5
const FLAME_ENERGY := 2.4

# Clotted blood: dried brown-black, wet glossy red (the crypt stone's BLOOD_DRY / BLOOD_WET).
const BLOOD_DRY := Color("#3a0a08")
const BLOOD_WET := Color("#6e0f0c")
const RUSTED_IRON := Color(0.21, 0.18, 0.16)
const IRON_RUST := 0.75
const BARREL_OAK := Color(0.21, 0.14, 0.085)

# ---------------------------------------------------------------------------------------------------------
# Geometry helpers

# A box of the given size centred on c with its axes along basis (flat faces).
static func _obox(st: SurfaceTool, c: Vector3, size: Vector3, basis: Basis) -> void:
	var h := size * 0.5
	var axes: Array[Vector3] = [basis.x.normalized() * h.x, basis.y.normalized() * h.y, basis.z.normalized() * h.z]
	for i in 3:
		var a := axes[i]
		var u := axes[(i + 1) % 3]
		var v := axes[(i + 2) % 3]
		for sgn in [1.0, -1.0]:
			var f: float = sgn
			var fc := c + a * f
			RemakeMeshKit.add_polygon(st, PackedVector3Array([fc - u - v, fc + u - v, fc + u + v, fc - u + v]), a.normalized() * f)

# Radius multipliers round a splat (n points): a few lobes and a ragged edge.
static func _outline(rng: RandomNumberGenerator, lobes: int) -> PackedFloat32Array:
	var n := 22
	var ph := rng.randf() * TAU
	var amp := rng.randf_range(0.12, 0.26)
	var out := PackedFloat32Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		out.append(1.0 + amp * sin(a * float(lobes) + ph) + rng.randf_range(-0.08, 0.08))
	return out

# A flat splat on the floor at height y: a fan round c, radius r times the outline, clipped to the cell.
static func _splat(st: SurfaceTool, c: Vector3, r: float, outline: PackedFloat32Array, y: float) -> void:
	var n := outline.size()
	var centre := Vector3(c.x, y, c.z)
	var pts := PackedVector3Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		var p := centre + Vector3(cos(a), 0.0, sin(a)) * (r * outline[i])
		pts.append(Vector3(clampf(p.x, -0.49, 0.49), y, clampf(p.z, -0.49, 0.49)))
	for i in n:
		RemakeMeshKit.add_polygon(st, PackedVector3Array([centre, pts[i], pts[(i + 1) % n]]), Vector3.UP)

# ---------------------------------------------------------------------------------------------------------
# Materials (in RemakeCathedralKit's shared cache; all follow the engine light map)

static func _flat_material(key: String, c: Color, roughness: float) -> ShaderMaterial:
	return RemakeCathedralKit.cached_material(key, SH_PROP, {"base_color": c, "roughness": roughness})

# Dried: matt brown-black crust, mottled with darker clots. Wet: glossy dark red under a clear coat, so the torches
# glint in it, crusting over in patches (the prop shader's mottle).
static func _blood_material(wet: bool) -> ShaderMaterial:
	if wet:
		# BLOOD_WET as authored rendered brighter than the stone round it (a saturated red stain): darkened so it
		# reaches #6e0f0c only under a torch, and reads as a dark wet clot in the cold light
		return RemakeCathedralKit.cached_material("prop_blood_wet", SH_PROP, {"base_color": BLOOD_WET.darkened(0.4),
			"roughness": 0.07, "specular": 0.7, "clearcoat": 1.0, "clearcoat_roughness": 0.04, "mottle": 0.75})
	return RemakeCathedralKit.cached_material("prop_blood_dry", SH_PROP, {"base_color": BLOOD_DRY,
		"roughness": 0.6, "specular": 0.4, "mottle": 0.8})

# A pool of clotted blood: a wide dried rim and a glossy wet heart, a smear dragged off to one side, droplets.
static func _blood_pool(root: Node3D, rng: RandomNumberGenerator) -> void:
	var c := Vector3(rng.randf_range(-0.06, 0.06), 0.0, rng.randf_range(-0.06, 0.06))
	var r := rng.randf_range(0.20, 0.27)
	var shape := _outline(rng, 3 + rng.randi() % 4)
	var dry := RemakeCathedralKit.new_st()
	_splat(dry, c, r, shape, 0.003)
	# drag smear: a chain of shrinking splats away from the pool
	var da := rng.randf() * TAU
	var dd := Vector3(cos(da), 0.0, sin(da))
	for i in 3:
		var sr := r * (0.42 - 0.1 * float(i))
		var p := c + dd * (r * 0.9 + float(i) * sr * 1.3)
		if absf(p.x) + sr * 1.3 < 0.48 and absf(p.z) + sr * 1.3 < 0.48:
			_splat(dry, p, sr, _outline(rng, 2), 0.0028)
	for i in 4 + rng.randi() % 5:
		var a := rng.randf() * TAU
		var dist := rng.randf_range(r * 1.2, 0.42)
		var p := c + Vector3(cos(a), 0.0, sin(a)) * dist
		if absf(p.x) < 0.46 and absf(p.z) < 0.46:
			_splat(dry, p, rng.randf_range(0.012, 0.028), _outline(rng, 2), 0.003)
	RemakeCathedralKit.add_part(root, "Dried", dry, _blood_material(false))
	var wet := RemakeCathedralKit.new_st()
	_splat(wet, c + Vector3(rng.randf_range(-0.03, 0.03), 0, rng.randf_range(-0.03, 0.03)), r * 0.42, shape, 0.006)
	RemakeCathedralKit.add_part(root, "Wet", wet, _blood_material(true))
