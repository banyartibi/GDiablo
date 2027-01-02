class_name DefinitiveFigureStore
extends RefCounted

# The baked figures: loaded once, on ResourceLoader's threads, and the materials they share. A figure asked for before
# its file is loaded is not ready(); the caller leaves it to the engine's sprite until then.

const DIR := "res://assets/figures/"
const MAX_KEYS := 12      # as in the shader
const SHADER := preload("res://shaders/remake/remake_figure.gdshader")

static var _data: Dictionary = {}        # id -> DefinitiveFigureData
static var _state: Dictionary = {}       # id -> 0 no such file, 1 loading
static var _materials: Dictionary = {}   # "id|variant" -> ShaderMaterial
static var _light_map: Texture2D = null


static func path_of(id: String) -> String:
	return DIR + id + ".res"


## Is there such a figure at all?
static func has(id: String) -> bool:
	if _data.has(id):
		return true
	if not _state.has(id):
		if not ResourceLoader.exists(path_of(id)):
			_state[id] = 0
			return false
		return true
	return int(_state[id]) != 0


## Starts loading without waiting.
static func request(id: String) -> void:
	if _data.has(id) or _state.has(id) or not has(id):
		return
	_state[id] = 1
	ResourceLoader.load_threaded_request(path_of(id), "", false)


## True once the figure can be shown; asks for it the first time.
static func ready(id: String) -> bool:
	if _data.has(id):
		return true
	request(id)
	if int(_state.get(id, 0)) == 0:
		return false
	match ResourceLoader.load_threaded_get_status(path_of(id)):
		ResourceLoader.THREAD_LOAD_LOADED:
			_data[id] = ResourceLoader.load_threaded_get(path_of(id))
			return true
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("Definitive figure %s does not load" % id)
			_state[id] = 0
	return false


## The figure now, waiting for the file if need be (heroes, menus, tests); null when there is none.
static func data(id: String) -> DefinitiveFigureData:
	if not _data.has(id) and has(id):
		if int(_state.get(id, 0)) == 1:
			_data[id] = ResourceLoader.load_threaded_get(path_of(id))
		else:
			_data[id] = load(path_of(id))
	return _data.get(id, null)


## The shared material of a figure in one colour variant. keys: how it is recoloured, as in the figure's meta
## ("variants", "uniques"): [channel, [r, g, b] painted, [r, g, b] wanted]; more: other shader parameters.
static func material(id: String, variant: String = "", keys: Array = [], more: Dictionary = {}) -> ShaderMaterial:
	var key := id + "|" + variant
	if _materials.has(key):
		return _materials[key]
	var m := new_material(keys, more)
	apply_light_map(m, _light_map)
	_materials[key] = m
	return m


## Albedo texture params for a figure whose meta names one, else {} (vertex paint only). The full-PBR armour and
## emissive slots ride along (pbr_more): a figure without those meta keys gets no new params and renders as before.
static func albedo_more(d: DefinitiveFigureData) -> Dictionary:
	var more := {}
	var tex := _meta_tex(d, "albedo")
	if tex != null:
		more = {"use_albedo": 1.0, "albedo_tex": tex}
	more.merge(pbr_more(d))
	return more


static func _meta_tex(d: DefinitiveFigureData, key: String) -> Texture2D:
	if d != null and d.meta.has(key):
		return load(str(d.meta[key])) as Texture2D
	return null


## Armour-atlas and emissive params from the figure's pbr_* meta (contract scratch/pbr/pipeline/contract.md §1, §4):
## each slot is bound only when its file loads, so a missing map disables only its own slot.
static func pbr_more(d: DefinitiveFigureData) -> Dictionary:
	var more := {}
	var alb := _meta_tex(d, "pbr_albedo")
	if alb != null:
		more["use_pbr_albedo"] = 1.0
		more["armour_albedo_tex"] = alb
	var nor := _meta_tex(d, "pbr_normal")
	if nor != null:
		more["use_pbr_normal"] = 1.0
		more["armour_normal_tex"] = nor
	var rgh := _meta_tex(d, "pbr_roughness")
	if rgh != null:
		more["use_pbr_rough"] = 1.0
		more["armour_rough_tex"] = rgh
	var emi := _meta_tex(d, "pbr_emissive")
	if emi != null:
		more["use_emissive"] = 1.0
		more["emissive_tex"] = emi
	var skin_emi := _meta_tex(d, "skin_emissive")
	if skin_emi != null:
		more["use_skin_emissive"] = 1.0
		more["skin_emissive_tex"] = skin_emi
	return more


## Rebinds the pbr/emissive slots of a shared hero material to figure d (the worn armour tier changed; the skin maps
## are shared across tiers and stay bound from albedo_more). Slots d does not name are turned off again.
static func apply_pbr(m: ShaderMaterial, d: DefinitiveFigureData) -> void:
	if m == null:
		return
	var more := pbr_more(d)
	for flag: String in ["use_pbr_albedo", "use_pbr_normal", "use_pbr_rough", "use_emissive", "use_skin_emissive"]:
		m.set_shader_parameter(flag, float(more.get(flag, 0.0)))
	for k: String in more:
		m.set_shader_parameter(k, more[k])


static func new_material(keys: Array = [], more: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	if not keys.is_empty():
		var from := PackedVector4Array()
		var to := PackedVector4Array()
		from.resize(MAX_KEYS)
		to.resize(MAX_KEYS)
		for i in mini(keys.size(), MAX_KEYS):
			var a: Array = keys[i][1]
			var b: Array = keys[i][2]
			from[i] = Vector4(a[0], a[1], a[2], keys[i][0])
			to[i] = Vector4(b[0], b[1], b[2], 0.0)
		m.set_shader_parameter("keys", mini(keys.size(), MAX_KEYS))
		m.set_shader_parameter("key_from", from)
		m.set_shader_parameter("key_to", to)
	for k: String in more:
		m.set_shader_parameter(k, more[k])
	return m


## The engine light map on every shared material; null turns it off (Town, menus).
static func set_light_map(tex: Texture2D) -> void:
	_light_map = tex
	for m: ShaderMaterial in _materials.values():
		apply_light_map(m, tex)


static func apply_light_map(m: ShaderMaterial, tex: Texture2D) -> void:
	m.set_shader_parameter("light_map", tex)
	m.set_shader_parameter("light_map_mix", 1.0 if tex != null else 0.0)
