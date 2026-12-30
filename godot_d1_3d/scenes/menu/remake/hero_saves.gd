extends RefCounted

## The saved heroes, for the PC's and the phone's hero choice.


## Waits for the engine to have read the saves. [] when there are none, or when `host` has left the tree meanwhile.
static func fetch(bridge: Object, host: Node) -> Array:
	if bridge == null or not bridge.has_method("get_hero_list"):
		return []
	# Item 84: the scan only runs while the engine waits in the character-select dialog (menu mode 2,
	# plan item 57) and the bridge's fallback list is empty on the first call. Poll for the dialog
	# instead of one 300 ms window: a cold start (shader compiles, a busy GPU) can take longer after
	# SINGLE PLAYER, and missing it left the owner an empty hero list with no retry. Warm measurement:
	# 67 ms (scripts/probe_item84_clones.sh); the cap is 3 s, then the fetch falls back to the cache.
	for attempt in range(20):
		if bridge.has_method("get_menu_mode") and bridge.get_menu_mode() == 2:
			break
		OS.delay_msec(150)
	var heroes: Array = bridge.get_hero_list()
	# Owner 2026-12-17: on a cold interactive launch the save scan can finish after the mode poll above, so
	# the single fetch returned an empty list and the menu showed no heroes at all ("not able to see any of
	# them"; the files are in ~/.local/share/diasurgical/devilution). Poll for a non-empty list for up to
	# 10 s, without blocking the menu thread; a non-empty first fetch still populates synchronously.
	for attempt in range(20):
		if not heroes.is_empty():
			break
		await host.get_tree().create_timer(0.5).timeout
		if not host.is_inside_tree():
			return []
		heroes = bridge.get_hero_list()
	return heroes


## Without those whose class is switched off or needs Hellfire. An autosave (plan item 160) comes right after the hero it was made from.
static func allowed(bridge: Object, heroes: Array) -> Array:
	if bridge == null or not bridge.has_method("is_class_allowed"):
		return in_order(heroes)
	return in_order(heroes.filter(func(h): return bridge.is_class_allowed(int(h.get("class_id", 0)))))


static func in_order(heroes: Array) -> Array:
	var numbers := heroes.map(func(h): return int(h.get("save_num", -1)))
	var out := []
	var add := func(h: Dictionary, again: Callable) -> void:
		if h in out:
			return
		out.append(h)
		for other: Dictionary in heroes:
			if int(other.get("autosave_of", -1)) == int(h.get("save_num", -2)):
				again.call(other, again)
	for h: Dictionary in heroes:
		if not int(h.get("autosave_of", -1)) in numbers:
			add.call(h, add)
	for h: Dictionary in heroes:       # nobody is lost, whatever the files say
		add.call(h, add)
	return out
