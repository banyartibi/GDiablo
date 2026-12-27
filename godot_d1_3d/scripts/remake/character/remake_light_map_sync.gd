class_name RemakeLightMapSync
extends RefCounted

# Keeps a 3D host's hero on the engine light map the Cathedral layer publishes as a global shader parameter
# (cathedral-render-path.md). The parameter may be registered at runtime (global_shader_parameter_add), so it is
# looked up through the RenderingServer, at most every INTERVAL seconds (or at once with force: level or host
# change), and set_light_map() is called only when the texture's RID changed. Nothing fails while the
# parameter does not exist.

const INTERVAL := 0.5

var uniform_name := "remake_light_map"
var _clock := 0.0
var _rid := RID()
var _tex: Texture2D = null
## Reads the parameter's value (a Texture2D, or null). Replaceable: the headless renderer used by the test suites
## keeps no values (it returns null), so the test injects its own reader; the list lookup stays the real one.
# The Cathedral layer also publishes its texture as Engine meta: RenderingServer.global_shader_parameter_get() and
# _get_list() are editor-only and print an error on every call in a game build (owner's log, 2026-12-09).
# Godot 4.8 reads a null default as "no default" and logs an error for a missing key, so ask has_meta first.
var read_value := func(n: String) -> Variant: return Engine.get_meta(StringName(n)) if Engine.has_meta(StringName(n)) else null

func _init(uniform: String = "remake_light_map") -> void:
	uniform_name = uniform

## Forget what was applied (a new hero node must get the map again).
func reset() -> void:
	_clock = INTERVAL
	_rid = RID()
	_tex = null

func update(delta: float, hero: Object, force := false) -> void:
	_clock += delta
	if not force and _clock < INTERVAL:
		return
	_clock = 0.0
	if hero == null or not is_instance_valid(hero):
		return
	var tex: Texture2D = null
	tex = read_value.call(uniform_name) as Texture2D
	var rid := tex.get_rid() if tex != null else RID()
	if rid == _rid and tex == _tex:
		return
	_rid = rid
	_tex = tex
	hero.call("set_light_map", tex)
