extends RefCounted

# Remake gold on the floor (plan item 74, owner 2026-12-15): a code-drawn heap of coins in the Remake look, in place of
# the engine's blurry gold sprite. Rule #12: built from code only, nothing from the MPQ.
#
# Size follows the engine's own pile graphic (Item._iCurs, which the engine sets from the amount:
# ICURS_GOLD_SMALL 4, ICURS_GOLD_MEDIUM 5, ICURS_GOLD_LARGE 6), like the original's three piles. Each pile is a
# low mound of stacked, tilted coins plus a few loose coins around it, merged into one mesh. The metal is
# remake_monster_metal.gdshader (gold base, low tarnish), which reads the engine light map like the monsters (Rule #4).
#
# World units: one cell is one unit (RemakeProjection), the pile stands on the cell's floor at y = 0.

const MeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const METAL_SHADER := preload("res://shaders/remake/remake_monster_metal.gdshader")

const CURS_SMALL := 4
const CURS_MEDIUM := 5
const CURS_LARGE := 6

const COIN_RADIUS := 0.065
const COIN_THICK := 0.017
const COIN_SEGMENTS := 12
const GOLD_COLOR := Color(1.0, 0.78, 0.30)

# tier -> [heap coins, heap radius, loose coins, loose ring radius]
const TIERS := [
	[12, 0.15, 3, 0.26],
	[26, 0.22, 4, 0.33],
	[48, 0.30, 6, 0.40],
]

static var _material: ShaderMaterial = null
static var _meshes := {}      # "tier|variant" -> ArrayMesh
static var _coin: ArrayMesh = null
static var _light_map: Texture2D = null

## 0 small, 1 medium, 2 large for the engine's gold pile graphics; -1 for anything else (not gold).
static func tier_for_curs(curs_id: int) -> int:
	match curs_id:
		CURS_SMALL:
			return 0
		CURS_MEDIUM:
			return 1
		CURS_LARGE:
			return 2
	return -1

static func coin_count(tier: int) -> int:
	var t: Array = TIERS[clampi(tier, 0, 2)]
	return int(t[0]) + int(t[2])

static func footprint_radius(tier: int) -> float:
	var t: Array = TIERS[clampi(tier, 0, 2)]
	return float(t[3]) + COIN_RADIUS

static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = METAL_SHADER
		_material.set_shader_parameter("base_color", GOLD_COLOR)
		# less metallic than real gold: a dungeon has no sky to mirror, so a high metallic reads brown-black
		_material.set_shader_parameter("metallic", 0.6)
		_material.set_shader_parameter("roughness_base", 0.32)
		_material.set_shader_parameter("rim", 0.5)
		_material.set_shader_parameter("tarnish", 0.15)
		_apply_light_map()
	return _material

## The engine light map the Remake dungeon layer uploads; null (Town) turns it off.
static func set_light_map(tex: Texture2D) -> void:
	_light_map = tex
	if _material != null:
		_apply_light_map()

static func _apply_light_map() -> void:
	_material.set_shader_parameter("light_map", _light_map)
	_material.set_shader_parameter("light_map_mix", 1.0 if _light_map != null else 0.0)

static func _coin_mesh() -> ArrayMesh:
	if _coin == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		MeshKit.add_cylinder(st, Vector3.ZERO, COIN_RADIUS, COIN_RADIUS, COIN_THICK, COIN_SEGMENTS)
		# a raised rim ring on the face, so a coin reads as a coin and catches a highlight
		MeshKit.add_cylinder(st, Vector3(0, COIN_THICK, 0), COIN_RADIUS * 0.62, COIN_RADIUS * 0.55, COIN_THICK * 0.35, COIN_SEGMENTS)
		_coin = MeshKit.commit(st)
	return _coin

## The coin transforms of a pile: a mound (coins lie flatter and lower towards the edge) plus loose coins.
## Deterministic for (tier, variant).
static func coin_transforms(tier: int, variant: int = 0) -> Array[Transform3D]:
	var t: Array = TIERS[clampi(tier, 0, 2)]
	var heap := int(t[0])
	var heap_r := float(t[1])
	var loose := int(t[2])
	var ring_r := float(t[3])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(tier, variant))
	var out: Array[Transform3D] = []
	var peak := heap_r * 0.7   # the mound's height at its centre
	for i in heap:
		# sunflower spread, so the heap fills its disc evenly
		var f := (float(i) + 0.5) / float(heap)
		var r := heap_r * sqrt(f) * rng.randf_range(0.85, 1.05)
		var a := float(i) * 2.39996 + rng.randf_range(-0.2, 0.2)
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		var mound := peak * (1.0 - (r / heap_r) * (r / heap_r))
		p.y = maxf(mound, 0.0) + rng.randf_range(0.0, COIN_THICK)
		# tilt follows the mound's slope, plus a little jitter
		var slope := clampf(2.0 * peak * r / (heap_r * heap_r), 0.0, 1.2)
		var tilt_dir := Vector3(-sin(a), 0, cos(a))   # axis perpendicular to the radius
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		b = Basis(tilt_dir, slope * 0.8 + rng.randf_range(-0.25, 0.25)) * b
		out.append(Transform3D(b, p))
	for i in loose:
		var a := TAU * float(i) / float(loose) + rng.randf_range(-0.5, 0.5)
		var r := ring_r * rng.randf_range(0.8, 1.0)
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		b = Basis(Vector3(cos(a), 0, sin(a)), rng.randf_range(-0.12, 0.12)) * b
		out.append(Transform3D(b, Vector3(cos(a) * r, 0.0, sin(a) * r)))
	return out

## One merged mesh for the pile (cached per tier and variant).
static func pile_mesh(tier: int, variant: int = 0) -> ArrayMesh:
	var key := "%d|%d" % [tier, variant]
	if _meshes.has(key):
		return _meshes[key]
	var coin := _coin_mesh()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for xf in coin_transforms(tier, variant):
		st.append_from(coin, 0, xf)
	var mesh := st.commit()
	_meshes[key] = mesh
	return mesh

## A MeshInstance3D of the pile, origin on the floor at the cell centre.
static func build(tier: int, variant: int = 0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "GoldPile"
	mi.mesh = pile_mesh(tier, variant)
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta(&"gold_tier", tier)
	return mi
