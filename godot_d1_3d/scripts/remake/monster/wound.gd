class_name RemakeWound
extends MeshInstance3D

## The wound Diablo dies of (plan item 153): as in the original the blood shoots out of his chest for as long as he
## stands. One small mesh, moved by its shader.

const SHADER := preload("res://shaders/remake/remake_wound.gdshader")
const Store = preload("res://scripts/remake/figures/figure_store.gd")

const DROPS := 320
const TOWARDS := Vector3(0.0, 0.32, -1.0)      # before him (he looks to -Z)
const WIDE := 0.50
const SPEED := Vector2(1.6, 5.2)

static var _mesh: ArrayMesh = null


func _init(light_map: Texture2D = null) -> void:
	name = "Wound"
	if _mesh == null:
		_mesh = _make()
	mesh = _mesh
	var m := ShaderMaterial.new()
	m.shader = SHADER
	Store.apply_light_map(m, light_map)
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-3.5, -3.0, -3.5), Vector3(7.0, 6.5, 7.0))


## How hard it bleeds, 0 to 1.
func bleed(flow: float) -> void:
	visible = flow > 0.0
	set_instance_shader_parameter("flow", flow)


static func _make() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1996
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in DROPS:
		var v := (TOWARDS.normalized() + Vector3(rng.randfn(), rng.randfn() * 0.6, rng.randfn()) * WIDE * 0.5).normalized() * rng.randf_range(SPEED.x, SPEED.y)
		_drop(st, Color(v.x, v.y, v.z, rng.randf()), rng.randf_range(0.016, 0.032), rng.randf_range(0.07, 0.17))
	return st.commit()


## A spindle of four sides, `r` wide and `half` long each way.
static func _drop(st: SurfaceTool, how: Color, r: float, half: float) -> void:
	for end: float in [-1.0, 1.0]:
		for i in 4:
			var a := Vector3(cos(TAU * i / 4.0), 0.0, sin(TAU * i / 4.0))
			var b := Vector3(cos(TAU * (i + 1) / 4.0), 0.0, sin(TAU * (i + 1) / 4.0))
			var tip := Vector3(0.0, end, 0.0)
			for n: Vector3 in ([b, tip, a] if end > 0.0 else [a, tip, b]):
				st.set_custom(0, how)
				st.set_normal(n)
				st.add_vertex(Vector3(n.x * r, n.y * half, n.z * r))
