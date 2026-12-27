extends RefCounted

## One entry of the engine's settings (options.cpp), found by its category and name in the menus or, as those are in the
## language of the game, by its key in diablo.ini, which is the same in all of them.


## {"cat_id", "id", "type" (0 a switch, 1 a list), "bool_val", "list_index", "list_options"}, or null.
static func find(bridge: Object, category: String, entry_name: String) -> Variant:
	if bridge == null or not bridge.has_method("get_settings_categories") or not bridge.has_method("get_settings_entries"):
		return null
	var by_key = null
	for cat in bridge.get_settings_categories():
		var cat_id := int(cat.get("id", 0))
		var named := str(cat.get("name", "")) == category
		for entry in bridge.get_settings_entries(cat_id):
			if named and str(entry.get("name", "")) == entry_name:
				return _info(cat_id, entry)
			if by_key == null and str(entry.get("key", "")) == entry_name:
				by_key = _info(cat_id, entry)
	return by_key


static func _info(cat_id: int, entry: Dictionary) -> Dictionary:
	return {
		"cat_id": cat_id,
		"id": int(entry.get("id", 0)),
		"type": int(entry.get("type", -1)),
		"bool_val": bool(entry.get("bool_val", false)),
		"list_index": int(entry.get("list_index", 0)),
		"list_options": entry.get("list_options", []),
	}


## Switches one on or off and keeps it. False when the engine has no such switch.
static func set_bool(bridge: Object, category: String, entry_name: String, on: bool) -> bool:
	var info = find(bridge, category, entry_name)
	if info == null or not bridge.has_method("set_setting_bool"):
		return false
	bridge.set_setting_bool(int(info["cat_id"]), int(info["id"]), on)
	if bridge.has_method("save_settings"):
		bridge.save_settings()
	return true
