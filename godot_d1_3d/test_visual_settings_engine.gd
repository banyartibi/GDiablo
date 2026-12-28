extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 144: AMD FSR 1.0 is no longer among the smoothings of the Legacy look; whoever had
# chosen it gets the first one. And the game view can ask whether the Definitive Effects are on.
# needs-local: godot_d1_3d/bin


func _init() -> void:
	var at := new_folder()
	var path := at.path_join("diablo.ini")
	var kept := []
	var ours := false
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with("["):
			ours = line.strip_edges() in ["[Definitive Edition]", "[Resurrected]"]
		if not ours:
			kept.append(line)
	kept.append("[Definitive Edition]\nUpscaler Mode=3\nDefinitive Effects=0\n")
	FileAccess.open(path, FileAccess.WRITE).store_string("\n".join(kept))
	_check(open_menu(at), "the engine starts")
	var entry := _entry("Upscaler Mode")
	_check(entry.get("list_options", []).size() == 4 and not str(entry.get("list_options")).contains("FSR"), "four smoothings, none of them FSR: %s" % [entry.get("list_options")])
	_check(entry.get("list_index") == 0 and bridge.get_d1de_upscaler_mode() == 0, "the former FSR is xBRZ now: %s, %d" % [entry.get("list_index"), bridge.get_d1de_upscaler_mode()])
	_check(bridge.has_method("get_d1de_effects") and bridge.get_d1de_effects() == false, "the Definitive Effects are off")
	var effects := _entry("Definitive Effects")
	bridge.set_setting_bool(effects["cat"], int(effects["id"]), true)
	_check(_until(func(): return bridge.has_method("get_d1de_effects") and bridge.get_d1de_effects(), 1000), "and on after the switch")
	bridge.set_setting_list(entry["cat"], int(entry["id"]), 3)
	_check(_until(func(): return bridge.get_d1de_upscaler_mode() == 4, 1000), "the last one is the pixels as they are: %d" % bridge.get_d1de_upscaler_mode())
	remove_folder(folder)
	finish()


func _entry(key: String) -> Dictionary:
	for cat in bridge.get_settings_categories():
		for entry in bridge.get_settings_entries(int(cat["id"])):
			if entry["key"] == key:
				entry["cat"] = int(cat["id"])
				return entry
	return {}
