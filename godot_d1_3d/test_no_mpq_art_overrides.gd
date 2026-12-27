extends SceneTree

# Engine-free. The engine loads "<name>.clx" from assets/ before the "<name>.cel" of the player's MPQ. The only
# engine sprites that belong there are the ones DevilutionX ships itself. Anything else hides the game's own art and is
# probably made from it (Rule #12): until 2026-12-22 a one-colour, upside-down l5s.clx replaced the Crypt's arches, as
# l1s.clx, l2s.clx and towns.clx had replaced those of the Cathedral, the Catacombs and the Town.

const ENGINE_SPRITES := ["clx", "cel", "cl2"]


func _sprites(root_dir: String, sub := "") -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(root_dir.path_join(sub)):
		if f.get_extension().to_lower() in ENGINE_SPRITES:
			out.append(sub.path_join(f))
	for d in DirAccess.get_directories_at(root_dir.path_join(sub)):
		if not d.begins_with("hd_sprites") and not d.begins_with("dungeon_pbr"): # large local art folders, PNG only
			out.append_array(_sprites(root_dir, sub.path_join(d)))
	return out


func _initialize() -> void:
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var shipped := _sprites(repo.path_join("DevilutionX/Packaging/resources/assets"))
	var ours := _sprites(repo.path_join("assets"))
	var ok := shipped.size() > 0 and ours.size() > 0
	print("%s: found engine sprites (%d in assets/, %d shipped by DevilutionX)" % ["PASS" if ok else "FAIL", ours.size(), shipped.size()])
	for path in ours:
		if not shipped.has(path):
			ok = false
			print("FAIL: assets/%s is not DevilutionX's and would replace the MPQ's art" % path)
	print("no MPQ art overrides: %s" % ("OK" if ok else "failed"))
	quit(0 if ok else 1)
