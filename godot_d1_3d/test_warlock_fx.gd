extends SceneTree

# Plan item 105, task 13: what the Warlock's spells look like in the Definitive Edition, their icons and his book. Engine-free.

const Monsters = preload("res://scripts/remake/monster/monster_host.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")
const Host = preload("res://scripts/remake/fx/fx_host.gd")
const Fx = preload("res://scripts/remake/fx/missile_fx.gd")
const Parts = preload("res://scripts/remake/fx/fx_parts.gd")
const Marks = preload("res://scripts/remake/pact_marks.gd")
const Character = preload("res://scripts/remake/character/remake_character.gd")
const Icons = preload("res://scripts/ui/icon_provider.gd")
const Models = preload("res://scripts/remake/items/item_models.gd")
const Floor = preload("res://scripts/remake/items/item_floor.gd")

const LOOKS := ["Arrow", "Struck", "Drained", "Raged", "Traded", "Ritual"]     # pact_spells.hpp PactLook, from 1 on
const BLOOD_STAR_RED := 44       # a Hell Spawn throws it, and the core has no other picture for his arrow
const BLOOD_STAR_RED_EXPLOSION := 45
const HERO := Vector3(10, 0, 10)
const BOOK := 229                # item_models.gd: the picture of his five books
const RED_BOOK := 87

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	await process_frame
	_numbers()
	_effects()
	_strand()
	_reach()
	_serpents()
	await _nothing_left()
	_rage()
	_pictures()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _missile(look: int, id := 1, at := HERO + Vector3(3, 0, 0)) -> Dictionary:
	return {"id": id, "type": BLOOD_STAR_RED if look == 1 else BLOOD_STAR_RED_EXPLOSION, "pact": look, "world": at, "anim_frame": 1}


## The core and the effects count alike.
func _numbers() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../DevilutionX/Source/pact/pact_spells.hpp")
	if not FileAccess.file_exists(path):
		return
	var source := FileAccess.get_file_as_string(path)
	var body := source.get_slice("enum class PactLook", 1).get_slice("{", 1).get_slice("}", 0)
	var names := []
	for line in body.split("\n"):
		var word := line.get_slice("//", 0).strip_edges().trim_suffix(",")
		if word != "":
			names.append(word)
	_check(names == ["None"] + LOOKS, "the core's looks: %s" % [names])


func _effects() -> void:
	var seen := {}
	for look in range(1, LOOKS.size() + 1):
		var g: int = Fx.graphic_of(_missile(look))
		seen[g] = true
		_check(g > Fx.GRAPHIC_COUNT and Fx.SUPPORTED.has(g), "%s has an effect of its own" % LOOKS[look - 1])
		var fx := Fx.new(g)
		_check(fx.is_valid() and fx.mesh != null and fx.get_child_count() == 1, "%s is one mesh and a lamp" % LOOKS[look - 1])
		_check(fx.light != null and fx.light.light_color.r > fx.light.light_color.g * 2.0, "its light is red")
		fx.free()
	_check(seen.size() == LOOKS.size(), "no two are the same")
	_check(Fx.graphic_of({"type": BLOOD_STAR_RED, "pact": 0}) == Fx.GFX_BLOOD_STAR_RED and Fx.graphic_of({"type": 3}) == 3, "a Hell Spawn's star stays a star")
	_check(Parts.count(Parts.mesh_of(Fx.GFX_PACT_RITUAL), Parts.Kind.RING) > 0, "the ritual leaves a ring on the floor")


## Blood Ritual: the ring runs as far as it hurts, 2 cells at first, 4 at spell level 15.
func _reach() -> void:
	var h := Host.new()
	root.add_child(h)
	h.focus = HERO
	for reach in [2, 3, 4]:
		var m := _missile(6, reach, HERO + Vector3(reach, 0, 0))
		m["reach"] = reach
		h.update(0.016, [m])
		var fx: Fx = h.effect_for(reach)
		_check(is_equal_approx(fx.scale.x, reach / 2.0) and is_equal_approx(fx.scale.z, reach / 2.0) and is_equal_approx(fx.scale.y, 1.0), "%d cells: %s" % [reach, fx.scale])
	h.free()


## Drain Life: from the monster to him, wherever he goes meanwhile.
func _strand() -> void:
	var h := Host.new()
	root.add_child(h)
	h.focus = HERO
	h.update(0.016, [_missile(3)])
	var fx: Fx = h.effect_for(1)
	_check(Parts.count(fx.mesh, Parts.Kind.STRAND) > 0, "Drain Life is a strand")
	var goal: Vector3 = fx.get_instance_shader_parameter(&"goal")
	_check((fx.position + goal).distance_to(HERO + Vector3(0, 1.1, 0)) < 0.3, "it ends at his chest: %s" % (fx.position + goal))
	h.focus = HERO + Vector3(0, 0, 2)
	h.update(0.016, [_missile(3)])
	_check((fx.position + (fx.get_instance_shader_parameter(&"goal") as Vector3)).distance_to(h.focus + Vector3(0, 1.1, 0)) < 0.3, "it follows him")
	h.free()


func _serpents() -> void:
	var fx := Fx.new(Fx.GFX_DOOM_SERPENTS)
	_check(fx.mesh != null and fx.get_child_count() == 1, "a serpent is one mesh and a lamp")
	_check(Parts.solids(fx.mesh, Parts.Solid.WIND) > 200, "its body winds")
	_check(fx.light != null and fx.light.light_color.r > fx.light.light_color.b * 2.0, "and is of his blood, not blue")
	var box := AABB()
	for v: Vector3 in fx.mesh.surface_get_arrays(fx.mesh.get_surface_count() - 1)[Mesh.ARRAY_VERTEX]:
		box = box.expand(v)
	_check(box.size.z > 1.0 and box.size.x < 0.4 and fx._height + box.position.y > -0.05, "a long body above the floor: %s" % box)
	fx.free()


## Every spell of his once, as the core shows it (16 pictures, 20 a second), then two seconds without a missile.
func _nothing_left() -> void:
	var h := Host.new()
	root.add_child(h)
	h.focus = HERO
	var all := []
	for look in range(1, LOOKS.size() + 1):
		all.append(_missile(look, look, HERO + Vector3(look, 0, 0)))
	all.append({"id": 9, "type": Fx.GFX_DOOM_SERPENTS, "world": HERO, "anim_frame": 1})
	for n in 48:
		h.update(1.0 / 60.0, all)
	_check(h.effects.size() == 7 and h.lit_count() <= Host.MAX_FX_LIGHTS, "seven at once: %d drawn, %d lit" % [h.effects.size(), h.lit_count()])
	for look in range(2, LOOKS.size() + 1):
		var fx: Fx = h.effect_for(look)
		_check(fx.light.light_energy < 0.05 or not fx.light.visible, "%s is out when the core's picture ends" % LOOKS[look - 1])
		_check(Fx.BURST[fx.graphic][0] <= 0.8, "and all of it gone")
	for n in 120:
		h.update(1.0 / 60.0, [])
	await process_frame
	_check(h.get_child_count() == 0 and h.effects.is_empty(), "two seconds later no node is left")
	h.free()


## Demonic Fury: his demons glow as long as it lasts, and only his.
func _rage() -> void:
	Store.data("zombie")                     # no waiting for the figure
	var living := Monsters.new()
	root.add_child(living)
	living.focus = HERO
	living.update(0.016, [0, 7, 9].map(func(id): return {"id": id, "type": 0, "world": HERO, "dir": 0, "action": "STAND", "anim_frame": 1, "is_visible": true}))
	var hosts: Dictionary = living.figures
	_check(hosts.size() == 3, "three figures stand there")
	var marks := Marks.new()
	marks.host_of = func(id: int) -> Node: return hosts.get(id)
	var monsters := [0, 7, 9].map(func(id): return {"id": id, "type": 3, "is_alive": true})
	var glows := func() -> Array: return [0, 7, 9].filter(func(id): return hosts[id].body.mesh.material_overlay != null)
	var state := {"bindable": [7], "bound": [9], "demon_id": 0, "fury": 0}
	marks.update(state, monsters)
	_check(glows.call() == [], "calm: nothing glows")
	var calm: Color = hosts[0].get_node("PactRing").material_override.albedo_color
	state["fury"] = 100
	marks.update(state, monsters)
	_check(glows.call() == [0, 9], "in fury his two glow, the weak one does not: %s" % [glows.call()])
	_check(hosts[0].get_node("PactRing").material_override.albedo_color.a > calm.a, "and their rings are brighter")
	marks.update({"bindable": [7], "bound": [], "demon_id": 0, "fury": 100}, monsters)
	_check(glows.call() == [0], "one let go: it glows no more")
	state["fury"] = 0
	marks.update(state, monsters)
	_check(glows.call() == [], "over: nothing glows")
	state["fury"] = 5
	marks.update(state, monsters)
	marks.update({}, monsters)
	_check(glows.call() == [], "nor when the hero is gone")
	# item 152: with a flail in his hands the fury is on himself too
	var him := Character.new(6)
	root.add_child(him)
	marks.himself = func() -> Node: return him
	var own_glow := func() -> bool: return him.mesh.material_overlay != null
	state.merge({"fury": 100, "fury_on_him": false}, true)
	marks.update(state, monsters)
	_check(not own_glow.call(), "in fury with a staff he himself does not glow")
	state["fury_on_him"] = true
	marks.update(state, monsters)
	_check(own_glow.call() and float(him.mesh.material_overlay.get_shader_parameter("strength")) < 0.6, "with a flail he does, less than his demons: his clothes must stay seen")
	state.merge({"fury": 0, "fury_on_him": false}, true)
	marks.update(state, monsters)
	_check(not own_glow.call(), "over: he does not")
	him.free()
	living.free()


func _pictures() -> void:
	var seen := {}
	for spell in [16, 17, 52, 53, 54, 55, 56]:
		_check(Icons.has_spell_icon(spell), "spell %d has an icon" % spell)
		var t := Icons.spell_icon(null, spell, 1)
		if t != null:
			_check(t.get_size() == Vector2(256, 256), "of the size of the others")
			var im := t.get_image()
			var c := im.get_pixel(30, 50)
			_check(c.r > c.g * 2.0 and c.r > c.b * 2.0, "on his dark red (%s)" % c)
			seen[hash(im.get_data())] = true
	_check(seen.size() == 7, "all seven differ")
	_check(Models.has(BOOK) and Models.cells(BOOK) == Vector2i(2, 2), "his book has a model, as big as every book")
	_check(Floor.kind(BOOK) == Floor.kind(RED_BOOK), "it lies on the floor as a book does")
	if Models.has(BOOK):
		_check(Models.mesh(BOOK).get_faces().size() > Models.mesh(RED_BOOK).get_faces().size(), "with a chain round it")
	_check(Icons.has_item_icon(BOOK + 12), "and a picture in the bag")
