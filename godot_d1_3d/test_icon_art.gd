extends SceneTree

# R-5c: every known spell id and item graphic id has a project-made icon (assets/icons; spells drawn by
# tools/generate_hud_icons.py, items rendered from their models by scripts/render_item_icons.sh, Rule #12). No bridge fallback may be needed for a known id. Engine-free.

const IconProvider = preload("res://scripts/ui/icon_provider.gd")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

class CountingBridge extends RefCounted:
	var calls := 0
	func get_item_texture(_c: int) -> Texture2D:
		calls += 1
		return null
	func get_spell_icon_texture(_i: int, _t: int) -> Texture2D:
		calls += 1
		return null

func _init() -> void:
	var f := FileAccess.open("res://assets/icons/known_ids.json", FileAccess.READ)
	check("known_ids.json exists", f != null)
	if f == null:
		quit(1)
		return
	var ids: Dictionary = JSON.parse_string(f.get_as_text())
	var spells: Array = ids.get("spells", [])
	var items: Array = ids.get("items", [])
	check("57 spell ids (Diablo + Hellfire + the Warlock's, 0..56)", spells.size() == 57 and int(spells.min()) == 0 and int(spells.max()) == 56)
	check("item graphics listed", items.size() >= 150)

	var bridge := CountingBridge.new()
	IconProvider.clear_cache()
	var missing_s := 0
	for sid in spells:
		var t := IconProvider.spell_icon(bridge, int(sid), 1)
		if t == null or t.get_width() < 64 or not IconProvider.has_spell_icon(int(sid)):
			missing_s += 1
			print("  spell without project icon: ", sid)
	check("every spell id has a project icon", missing_s == 0)

	var missing_i := 0
	var bad_size := 0
	for cid in items:
		var t := IconProvider.item_icon(bridge, {"curs_id": int(cid)})
		if t == null or not IconProvider.has_item_icon(int(cid)):
			missing_i += 1
			print("  item without project icon: ", cid)
		elif t.get_width() % 112 != 0 or t.get_height() % 112 != 0:
			bad_size += 1
	check("every item graphic id has a project icon", missing_i == 0)
	check("item icons are whole inventory cells (112 px each)", bad_size == 0)
	check("no bridge fallback was needed for any known id", bridge.calls == 0)

	for kind in 8:
		check("belt icon kind %d" % kind, IconProvider.potion_icon(kind) != null)
	check("portal icon", IconProvider.portal_icon() != null)
	# plan item 93: the belt shows the bag picture of what is in it, as the original does
	for b: Array in [["Rune of Fire", 10, 205], ["Greater Rune of Fire", 10, 206], ["Rune of Lightning", 10, 207], ["Greater Rune of Lightning", 10, 208],
			["Rune of Stone", 10, 209], ["Potion of Full Healing", 2, 47], ["Potion of Healing", 1, 44], ["Potion of Full Mana", 4, 12],
			["Potion of Full Rejuvenation", 6, 45], ["Potion of Rejuvenation", 5, 49], ["Elixir of Magic", 7, 46]]:
		var tex := IconProvider.belt_icon(null, {"name": b[0], "type": b[1]}, 0)
		check("belt " + str(b[0]), tex != null and tex == IconProvider.item_icon(null, {"curs_id": b[2]}))
	# owner 2026-12-16: a Scroll of Mana Shield / Healing is a scroll in the belt, not a potion
	check("Scroll of Mana Shield gets the scroll icon", IconProvider.belt_icon(null, {"name": "Scroll of Mana Shield", "type": 3}, 0) == IconProvider.potion_icon(3))
	check("Scroll of Healing gets the scroll icon", IconProvider.belt_icon(null, {"name": "Scroll of Healing", "type": 1}, 0) == IconProvider.potion_icon(3))
	check("Potion of Mana keeps the mana icon", IconProvider.belt_icon(null, {"name": "Potion of Mana", "type": 3}, 0) == IconProvider.potion_icon(1))
	# a scroll's graphic is not a potion's: scroll, gold and a sword must differ
	check("a belt item with its picture's number shows that picture, in any language", IconProvider.belt_icon(null, {"type": 8, "name": "Varázskapu tekercs", "curs_id": 242}, 0) == IconProvider.item_icon(null, {"curs_id": 242})
		and IconProvider.item_icon(null, {"curs_id": 242}) != null and IconProvider.item_icon(null, {"curs_id": 242}) != IconProvider.item_icon(null, {"curs_id": 13}))
	var sc := IconProvider.item_icon(null, {"curs_id": 13})
	var gd := IconProvider.item_icon(null, {"curs_id": 16})
	check("scroll is one cell", sc != null and sc.get_width() == 112 and sc.get_height() == 112)
	check("gold is one cell", gd != null and gd.get_width() == 112 and gd.get_height() == 112)

	# plan item 68: every unique (Diablo + Hellfire) has its own icon and the provider resolves it
	var uniques: Array = ids.get("uniques", [])
	check("110 unique ids (Diablo + Hellfire, 0..109)", uniques.size() == 110 and int(uniques.min()) == 0 and int(uniques.max()) == 109)
	var uf := FileAccess.open("res://assets/icons/items/unique/uniques.json", FileAccess.READ)
	check("uniques.json exists", uf != null)
	var rows: Array = JSON.parse_string(uf.get_as_text()) if uf != null else []
	check("uniques.json lists every unique", rows.size() == uniques.size())
	IconProvider.clear_cache()
	bridge.calls = 0
	var bad_u := 0
	for row in rows:
		var uid := int(row["uid"])
		var cid := int(row["curs_id"])
		var base := IconProvider.item_icon(null, {"curs_id": cid})
		var by_id := IconProvider.item_icon(bridge, {"curs_id": cid, "unique_id": uid})
		var by_name := IconProvider.item_icon(bridge, {"curs_id": cid, "quality": 2, "name": str(row["name"])})
		var ok := IconProvider.has_unique_icon(uid) and by_id != null and by_name == by_id and by_id != base \
			and by_id.get_width() == base.get_width() and by_id.get_height() == base.get_height()
		if not ok:
			bad_u += 1
			print("  unique without its own icon: ", uid, " ", row["name"])
	check("every unique id has its own icon, same cells as its graphic, found by id and by name", bad_u == 0)
	check("no bridge fallback was needed for a unique", bridge.calls == 0)
	# an unidentified unique on a graphic only it uses (Optic Amulet, curs 56) still gets its icon
	var optic := IconProvider.item_icon(null, {"curs_id": 56, "quality": 2, "name": "Amulet"})
	check("unidentified unique on its own graphic resolves", optic != null and optic == IconProvider.item_icon(null, {"curs_id": 56, "unique_id": 3}))
	# a shared base graphic (Long Bow, curs 114) cannot tell which unique: base icon
	var lb := IconProvider.item_icon(null, {"curs_id": 114, "quality": 2, "name": "Long Bow"})
	check("ambiguous unidentified unique falls back to the base icon", lb != null and lb == IconProvider.item_icon(null, {"curs_id": 114}))
	check("a magic item of a unique's name is not a unique", IconProvider.unique_id_of({"curs_id": 30, "quality": 1, "name": "Empyrean Band"}) == -1)

	print("test_icon_art: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
