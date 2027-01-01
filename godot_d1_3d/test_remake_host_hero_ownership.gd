extends SceneTree

# Plan item 15 (exit-time leaks): the hero node native_25d_view hands to a Remake 3D host is the view's own.
# RemakeDungeonLayer.dispose() and set_hero_node() detach a caller's hero without freeing it, so the view must
# free the one it replaces and the one it still holds when it goes away. Before the fix every dungeon level
# change and every class change left a whole RemakeCharacter (meshes, materials) orphaned until exit.

const View = preload("res://scripts/native_25d_view.gd")

# Stands in for RemakeDungeonLayer: takes a caller's hero into its world and detaches it again on dispose().
class DungeonLikeHost extends Node3D:
	var hero: Node3D = null
	func set_hero_node(node: Node3D) -> void:
		if hero != null and is_instance_valid(hero) and hero.get_parent() != null:
			hero.get_parent().remove_child(hero)
		hero = node
		if node != null:
			add_child(node)
	func dispose() -> void:
		if hero != null and is_instance_valid(hero) and hero.get_parent() != null:
			hero.get_parent().remove_child(hero)
		queue_free()

class LightSyncSpy extends RemakeLightMapSync:
	var updated_with: Object = null
	func update(_delta: float, hero: Object, _force := false) -> void:
		updated_with = hero

var failed := false

func _check(label: String, cond: bool) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		failed = true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var view = View.new()
	var a := DungeonLikeHost.new()
	root.add_child(a)
	view._remake_set_host_hero(a, 0)
	var hero_a: Node = view._remake_host_hero
	_check("host A got the hero", hero_a != null and hero_a.get_parent() == a)

	# a level change: the old layer is disposed (hero detached), a new layer gets a new hero
	a.dispose()
	var b := DungeonLikeHost.new()
	root.add_child(b)
	view._remake_set_host_hero(b, 0)
	await process_frame
	await process_frame
	_check("the hero of a disposed host is freed when the next host gets one", not is_instance_valid(hero_a))

	# a class change on the same host
	var hero_b: Node = view._remake_host_hero
	view._remake_set_host_hero(b, 1)
	await process_frame
	await process_frame
	_check("the replaced hero is freed on a class change", not is_instance_valid(hero_b))

	# Town in Definitive, G to Legacy, another level, G back to Definitive: the Town layer freed the hero with itself, and the
	# call must still run to its end (the light sync is the last thing it sets)
	view._remake_host_hero.free()
	view._remake_light_sync = LightSyncSpy.new()
	view._remake_set_host_hero(b, 0)
	_check("a hero freed by its host is replaced without an error", view._remake_light_sync.updated_with == view._remake_host_hero)

	# the view goes away while its hero is detached (layer disposed, e.g. a switch to Legacy, then quit)
	var hero_c: Node = view._remake_host_hero
	b.dispose()
	view.free()
	await process_frame
	_check("the view frees a detached hero when it is freed", not is_instance_valid(hero_c))

	print("test_remake_host_hero_ownership: %s" % ("FAIL" if failed else "OK"))
	quit(1 if failed else 0)
