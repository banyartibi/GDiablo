extends RefCounted

## Which part of the Definitive Town's picture a phone cannot draw (plan item 104). A graphics driver that fails takes the whole
## app with it, so the course is kept in a file: a part that was begun and never ended is the one that stopped the app, and
## the next start goes on with the one after it. The page is touch_picture_test.gd. The PC only tests it.

const FILE := "picture_test.cfg"      # beside the mark of last_run.gd
const Town = preload("res://scripts/remake/town/remake_town_layer.gd")
const Level = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const Ground = preload("res://scripts/remake/remake_ground.gd")
const Hero = preload("res://scripts/remake/character/remake_character.gd")
const Cottage = preload("res://scripts/remake/procgen/cottage_generator.gd")
const Church = preload("res://scripts/remake/procgen/church_generator.gd")
const House = preload("res://scripts/remake/procgen/house_generator.gd")
const Fountain = preload("res://scripts/remake/procgen/fountain_generator.gd")
const Fence = preload("res://scripts/remake/procgen/fence_generator.gd")
const Tree_ = preload("res://scripts/remake/procgen/tree_generator.gd")
const Prop = preload("res://scripts/remake/procgen/prop_generator.gd")
const Cover = preload("res://scripts/remake/town/ground_cover.gd")
const Glow = preload("res://scripts/remake/remake_glow.gd")
const Camera = preload("res://scripts/remake/remake_projection.gd")
const XRAY := preload("res://shaders/remake/remake_xray.gdshader")
const CELLS := Vector2i(16, 16)

## One material of the houses each: whose piece it is. A Mali-G57 ended the app at the first two (2026-12-24, repaired since).
const HOUSE := {"thatch": "Thatch", "shingles": "Roof", "plaster": "Walls", "house stone": "Plinth", "house window": "WindowGlow", "forge fire": "ForgeGlow"}
## The programs of the levels, objects and spells (shaders/remake/remake_*.gdshader), each on a box.
const PROGRAMS := {"crypt floor": "crypt_floor", "ring floor": "ring_floor", "crypt stone": "crypt_stone", "crypt things": "crypt_prop", "mist": "crypt_mist", "cave rock": "solid_rock",
	"lava": "lava", "water": "water", "metal": "metal", "objects": "object", "fire": "fire", "smoke": "smoke", "puddle": "puddle", "wound": "wound", "gold": "monster_metal",
	"spell glow": "fx_glow", "spell parts": "fx_parts", "spell bodies": "fx_solid", "portal": "portal", "demon glow": "fury", "depth picture": "depth_pack",
	"still piece": "still_piece", "still shape": "still_shape", "checkpoint": "checkpoint"}
const THEMES := ["cathedral", "catacombs", "caves", "hell", "hive", "crypt"]
## The same program without the lines that bend the surface. Tried only when the whole one stops.
const FLAT := ": flat"
## Made of the materials above: they stop for sure when one of those does.
const WHOLES := ["cottage", "tavern", "town without outline", "town", "the game's town", "the game's cathedral", "the game's catacombs", "the game's caves",
	"the game's hell", "the game's hive", "the game's crypt"]

## [name, what it adds to a plain box in an empty room]. From the renderer's own means to the game's things, the whole last.
static var PARTS: Array = _of_the_renderer() + PROGRAMS.keys().map(func(p): return [p, func(_v, w): _program(w, p)]) + THEMES.map(func(t): return ["the game's " + t, func(v, w): _games_level(v, w, t)])


static func _of_the_renderer() -> Array:
	return [
		["box", func(_v, _w): pass],
		["msaa", func(v, _w): v.msaa_3d = Viewport.MSAA_2X],
		["fxaa", func(v, _w): v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA],
		["scale", func(v, _w): v.scaling_3d_scale = 0.7],
		["msaa fxaa scale", func(v, _w): _smooth(v)],
		["sky", func(_v, w): _environment(w).background_mode = Environment.BG_SKY],
		["reflections", func(_v, w): _environment(w).reflected_light_source = Environment.REFLECTION_SOURCE_SKY],
		["tonemap colours", func(_v, w): _colours(_environment(w))],
		["glow", func(_v, w): Glow.apply(_environment(w), 1, Town.GLOW_INTENSITY, Town.GLOW_BLOOM)],
		["ssao", func(_v, w): _environment(w).ssao_enabled = true],
		["fog", func(_v, w): _fog(_environment(w))],
		["lamp", func(_v, w): _lamp(w)],
		["sun shadow", func(_v, w): _sun(w)],
		["sun shadow msaa scale", func(v, w): _smooth(v); _sun(w)],
		["depth read", func(_v, w): _outline(w)],
		["depth read msaa", func(v, w): v.msaa_3d = Viewport.MSAA_2X; _outline(w)],
		["depth read scale", func(v, w): v.scaling_3d_scale = 0.7; _outline(w)],
		["ground", func(_v, w): w.add_child(Ground.make_ground(_meadow(), CELLS))],
		["hero", func(_v, w): w.add_child(Hero.new(0))],
		["thatch", func(_v, w): _piece(w, "thatch")],
		["shingles", func(_v, w): _piece(w, "shingles")],
		["plaster", func(_v, w): _piece(w, "plaster")],
		["house stone", func(_v, w): _piece(w, "house stone")],
		["house window", func(_v, w): _piece(w, "house window")],
		["forge fire", func(_v, w): _piece(w, "forge fire")],
		["cottage", func(_v, w): w.add_child(Cottage.build("northwest"))],
		["tavern", func(_v, w): w.add_child(Cottage.build("tavern"))],
		["well", func(_v, w): w.add_child(Fountain.build(Vector2i(2, 2), 1))],
		["graves fences", func(_v, w): w.add_child(Church.build_headstone(1)); w.add_child(Fence.build(4, true, 1)); w.add_child(Fence.build_stone(4, false, 1))],
		["trees", func(_v, w): w.add_child(Tree_.build(1)); w.add_child(Tree_.build(5))],
		["rocks", func(_v, w): w.add_child(Prop.build(1, Prop.Kind.ROCKS))],
		["grass", func(_v, w): w.add_child(Cover.build({"ground": _meadow()}, 1, CELLS))],
		["town without outline", func(v, w): _town(v, w, false)],
		["town", func(v, w): _town(v, w, true)],
		["the game's town", func(v, w): _games_town(v, w)],
	]

var _path := ""
var _course := ConfigFile.new()


func _init(path: String) -> void:
	_path = path
	_course.load(_path)


static func names() -> Array:
	var out := []
	for p in PARTS:
		out.append(p[0])
		if _file_of(p[0]) != "" and _bends().search((load(_file_of(p[0])) as Shader).code) != null:
			out.append(p[0] + FLAT)
	return out


static func _file_of(part: String) -> String:
	var its: String = PROGRAMS.get(part, {"thatch": "thatch", "shingles": "shingles", "plaster": "timber_plaster", "house stone": "stone"}.get(part, ""))
	return "res://shaders/remake/remake_%s.gdshader" % its if its != "" else ""


static func _bends() -> RegEx:
	return RegEx.create_from_string("(?m)^(\\s*)NORMAL(_MAP)? *=.*$")


# --- the course ---

func start(parts: Array = names()) -> void:
	_course.clear()
	_course.set_value("course", "open", true)
	_course.set_value("course", "parts", parts)
	_keep()


func parts() -> Array:
	return _course.get_value("course", "parts", [])


func result(part: String) -> String:
	var r: String = _course.get_value("result", part, "")
	return "" if r == "begun" else r


## The result was read.
func close() -> void:
	_course.clear()
	_keep()


## The test this start of the app goes on with, or shows the end of; null when there is none. `report`: last_run.gd's.
static func at_start(report: Dictionary, path: String) -> RefCounted:
	var t = new(path)
	if not t._course.get_value("course", "open", false):
		return null
	if report.is_empty():
		t.put_away()
	else:
		t.after_a_crash(report.get("crash", PackedStringArray()))
	return t


## The first part without a result that can tell something; "" when there is none.
func next() -> String:
	for part: String in parts():
		if result(part) == "" and not spared(part):
			return part
	return ""


## Every stop costs the player a new start, so a part whose end is known already is left out.
func spared(part: String) -> bool:
	if result(part) != "":
		return false
	if part.ends_with(FLAT):
		return result(part.trim_suffix(FLAT)) == "fine"
	return part in WHOLES and (HOUSE.keys() + PROGRAMS.keys()).any(func(m): return result(m) == "stopped")


func unfinished() -> bool:
	return next() != ""


func begin(part: String) -> void:
	_course.set_value("result", part, "begun")
	_keep()


func passed(part: String) -> void:
	_course.set_value("result", part, "fine")
	_keep()


## The last run ended badly: the part that was begun has done it, and `crash` is what Android's log says.
func after_a_crash(crash: PackedStringArray) -> void:
	for part: String in parts():
		if _course.get_value("result", part, "") == "begun":
			_course.set_value("result", part, "stopped")
			_course.set_value("crash", part, crash)
	_keep()


## The last run ended well, in the middle of a part: that one is tried once more.
func put_away() -> void:
	for part: String in parts():
		if _course.get_value("result", part, "") == "begun":
			_course.erase_section_key("result", part)
	_keep()


func _keep() -> void:
	_course.save(_path)


func text() -> String:
	var fine := parts().filter(func(p): return result(p) == "fine")
	var stopped := parts().filter(func(p): return result(p) == "stopped")
	var out := PackedStringArray(["Picture test: %d fine, %d stopped" % [fine.size(), stopped.size()]])
	var told := {}
	for part: String in stopped:
		var crash: PackedStringArray = _course.get_value("crash", part, PackedStringArray())
		var way := "\n".join(Array(crash).filter(func(l): return l.begins_with("#")))
		if way != "" and way in told:
			out.append("STOPPED: %s, as %s" % [part, told[way]])
			continue
		told[way] = part
		out.append("STOPPED: %s" % part)
		for line in crash:
			out.append("   " + line)
	out.append("fine: " + ", ".join(PackedStringArray(fine)))
	var left_out := parts().filter(spared)
	if not left_out.is_empty():
		out.append("not needed: " + ", ".join(PackedStringArray(left_out)))
	return "\n".join(out)


# --- the parts ---

## `part` in a room of its own, as RemakeTownLayer makes one. Its picture is the viewport's texture.
static func room(part: String, size_px: Vector2i) -> SubViewport:
	var v := SubViewport.new()
	v.own_world_3d = true
	v.size = size_px
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var w := Node3D.new()
	v.add_child(w)
	var camera := Camera3D.new()
	camera.transform = Transform3D(Basis.looking_at(Vector3(-1, -0.9, -1), Vector3.UP), Vector3(14, 12.6, 14))
	camera.fov = 25.0
	w.add_child(camera)
	camera.current = true
	var box := MeshInstance3D.new()
	box.name = "Box"
	box.mesh = BoxMesh.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.4, 0.2)
	box.material_override = m
	box.position = Vector3(3, 0.5, 3)
	w.add_child(box)
	var light := DirectionalLight3D.new()
	light.transform = Transform3D(Basis.looking_at(Vector3(-1, -2, -0.5), Vector3.UP), Vector3.ZERO)
	w.add_child(light)
	for p in PARTS:
		if p[0] == part.trim_suffix(FLAT):
			p[1].call(v, w)
	if part.ends_with(FLAT):
		for piece: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
			var its := piece.material_override as ShaderMaterial
			if its != null and its.shader != null and its.shader.resource_path == _file_of(part.trim_suffix(FLAT)):
				its = its.duplicate()
				its.shader = flat(part)
				piece.material_override = its
	return v


static func flat(part: String) -> Shader:
	var out := Shader.new()
	out.code = _bends().sub((load(_file_of(part.trim_suffix(FLAT))) as Shader).code, "$1//", true)
	return out


static func _program(w: Node3D, part: String) -> void:
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.position = Vector3(5, 0.5, 4)
	var its := ShaderMaterial.new()
	its.shader = load(_file_of(part))
	m.material_override = its
	w.add_child(m)


# One piece of a house, the rest of it taken away.
static func _piece(w: Node3D, material: String) -> void:
	var house: Node3D = Cottage.build("northwest") if material == "thatch" else House.build(Vector2i(4, 3), 1, 1, Vector2i(0, 1), 0.5, "forge")
	for m in house.find_children("*", "MeshInstance3D", true, false):
		if m.name != HOUSE[material]:
			m.free()
	w.add_child(house)


static func _smooth(v: SubViewport) -> void:
	v.msaa_3d = Viewport.MSAA_2X
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	v.scaling_3d_scale = 0.7


static func _environment(w: Node3D) -> Environment:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.sky = Sky.new()
	we.environment.sky.sky_material = ProceduralSkyMaterial.new()
	w.add_child(we)
	return we.environment


static func _colours(env: Environment) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.95
	env.adjustment_contrast = 1.12


static func _fog(env: Environment) -> void:
	env.fog_enabled = true
	env.fog_density = 0.0005
	env.fog_height = 0.35
	env.fog_height_density = 0.15


static func _lamp(w: Node3D) -> void:
	var l := OmniLight3D.new()
	l.position = Vector3(3, 2, 4)
	w.add_child(l)


static func _sun(w: Node3D) -> void:
	var sun := DirectionalLight3D.new()
	sun.transform = Transform3D(Basis.looking_at(Vector3(1, -2, -0.5), Vector3.UP), Vector3.ZERO)
	sun.shadow_enabled = true
	sun.light_angular_distance = 4.0
	sun.directional_shadow_max_distance = 140.0
	w.add_child(sun)


# The hero's outline behind a wall reads the picture's depth.
static func _outline(w: Node3D) -> void:
	var m := ShaderMaterial.new()
	m.shader = XRAY
	(w.get_node("Box") as MeshInstance3D).material_override.next_pass = m


static func _meadow() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(CELLS.x * CELLS.y)
	for i in out.size():
		out[i] = i % 4
	return out


static func _town(v: SubViewport, w: Node3D, outline: bool) -> void:
	_smooth(v)
	var env := _environment(w)
	env.background_mode = Environment.BG_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ssao_enabled = true
	_colours(env)
	_fog(env)
	Glow.apply(env, 1, Town.GLOW_INTENSITY, Town.GLOW_BLOOM)
	_sun(w)
	_lamp(w)
	w.add_child(Ground.make_ground(_meadow(), CELLS))
	w.add_child(Hero.new(0))
	w.add_child(Cottage.build("northwest"))
	if outline:
		_outline(w)


# The layer as the game builds it, with one of each thing.
static func _games_town(v: SubViewport, w: Node3D) -> void:
	w.get_node("Box").visible = false
	var ground := PackedByteArray()
	ground.resize(Town.MAP.x * Town.MAP.y)
	ground.fill(Ground.Ground.GRASS)
	var layer = Town.new()
	v.add_child(layer)
	layer.build({"ground": ground, "houses": [Rect2i(52, 52, 4, 3)], "fences": [Rect2i(56, 58, 4, 1)], "trees": [Vector2i(60, 54)],
		"props": [Vector2i(58, 60)], "house_info": [{"door_side": Vector2i(0, 1), "door_t": 0.5, "style": "forge", "owner": "griswold"}],
		"fountain": Rect2i(60, 60, 2, 2), "rocks": [Vector2i(54, 60)], "boulders": [Rect2i(62, 57, 3, 2)]}, v.size)
	Camera.configure_camera(layer.camera, v.size, 1.0, Vector3(57, 0, 57))


# A room of ten cells with two torches, as the game builds a level of that kind.
static func _games_level(v: SubViewport, w: Node3D, theme: String) -> void:
	w.get_node("Box").visible = false
	var grid := 112
	var cells := []
	cells.resize(grid * grid)
	var solid := PackedByteArray()
	solid.resize(grid * grid)
	solid.fill(1)
	for i in cells.size():
		var x := i % grid - 10
		var y := i / grid - 10
		var c := {"floor": &"void", "nw": &"", "ne": &"", "column": false}
		if x >= 0 and x < 10 and y >= 0 and y < 10:
			c["floor"] = &"stone"
			c["ne"] = &"wall" if y == 0 and x > 0 else &""
			c["nw"] = &"wall" if x == 0 and y > 0 else &""
			c["column"] = x == 0 and y == 0
			solid[i] = 1 if x == 0 or y == 0 else 0
		cells[i] = c
	var layer = Level.new()
	v.add_child(layer)
	layer.build({"theme": StringName(theme), "cells": cells, "solidity": solid, "seed": 1234, "objects": [],
		"lights": [{"type": 0, "tile_x": 15, "tile_y": 15, "radius": 10.0}, {"type": 1, "tile_x": 11, "tile_y": 14, "radius": 8.0}, {"type": 1, "tile_x": 16, "tile_y": 11, "radius": 8.0}]}, v.size)
	Camera.configure_camera(layer.camera, v.size, 1.0, Vector3(15, 0, 15))
