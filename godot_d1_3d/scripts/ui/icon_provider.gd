extends RefCounted
# R-5 new HUD: the ONLY place HUD icons come from. Project-made art first
# (assets/icons/items, spells, hud: drawn by tools/generate_hud_icons.py, Rule #12),
# the engine bridge only for an id the project has no icon for. Results are
# cached in a static Dictionary; clear_cache() is for tests and art reloads.

static var _cache: Dictionary = {}

const RawImage = preload("res://scripts/platform/raw_image.gd")

static func _load_png(path: String) -> Texture2D:
	var img := RawImage.load_image(path)
	if img == null or img.is_empty():
		return null
	return _texture(img)

## With its picture beside it, so that fitted() need not ask the graphics card for it.
static func _texture(img: Image) -> Texture2D:
	var tex := ImageTexture.create_from_image(img)
	tex.set_meta(&"picture", img)
	return tex

static func _image_of(tex: Texture2D) -> Image:
	var img: Image = tex.get_meta(&"picture") if tex.has_meta(&"picture") else tex.get_image()
	if img == null:
		return Image.new()
	if img.is_compressed():
		img = img.duplicate()
		img.decompress()
	return img

## The same picture as large as it fits into `box`, made once for a size. `trim`: without the empty room round the thing.
static func fitted(tex: Texture2D, box: Vector2, trim := false) -> Texture2D:
	if tex == null or box.x < 4.0 or box.y < 4.0:
		return tex
	var full := tex.get_size()
	if trim:
		if not tex.has_meta(&"used"):
			tex.set_meta(&"used", _image_of(tex).get_used_rect())
		full = Vector2(tex.get_meta(&"used").size)
		if full.x < 1.0 or full.y < 1.0:
			return tex
	var now := Vector2i((full * minf(box.x / full.x, box.y / full.y)).round()).max(Vector2i.ONE)
	if Vector2(now) == tex.get_size():
		return tex
	var made: Dictionary = tex.get_meta(&"sizes", {})
	if not made.has(now):
		var img := _image_of(tex)
		if img.is_empty():
			return tex
		img = img.get_region(tex.get_meta(&"used")) if trim else img.duplicate()
		img.fix_alpha_edges()
		img.resize(now.x, now.y, Image.INTERPOLATE_LANCZOS)
		if made.size() >= 6:             # somebody drags the edge of the window
			made.clear()
		made[now] = ImageTexture.create_from_image(img)
		tex.set_meta(&"sizes", made)
	return made[now]

const HUD_DIR := "res://assets/icons/hud/"
const SKILL_DIR := "res://assets/icons/spells/"
const ITEM_DIR := "res://assets/icons/items/"
const UNIQUE_DIR := "res://assets/icons/items/unique/"
## Engine item quality (_iMagical) of a unique item.
const QUALITY_UNIQUE := 2

## uniques.json (written by tools/generate_hud_icons.py): name -> uid and
## curs_id -> [uid, ...], loaded once.
static var _unique_by_name: Dictionary = {}
static var _uniques_by_curs: Dictionary = {}
static var _uniques_loaded := false

static func _load_uniques() -> void:
	if _uniques_loaded:
		return
	_uniques_loaded = true
	var f := FileAccess.open(UNIQUE_DIR + "uniques.json", FileAccess.READ)
	if f == null:
		return
	var rows = JSON.parse_string(f.get_as_text())
	if not (rows is Array):
		return
	for row in rows:
		var uid := int(row.get("uid", -1))
		var curs := int(row.get("curs_id", 0))
		_unique_by_name[str(row.get("name", "")).strip_edges().to_lower()] = uid
		if not _uniques_by_curs.has(curs):
			_uniques_by_curs[curs] = []
		_uniques_by_curs[curs].append(uid)

## True when the project ships a per-unique icon for this unique id (_iUid).
static func has_unique_icon(uid: int) -> bool:
	return uid >= 0 and RawImage.has_image("%s%d.png" % [UNIQUE_DIR, uid])

## Which unique an item dictionary is, or -1. An explicit "unique_id" wins; a
## unique-quality item is then matched by its (identified) name, and an
## unidentified one by a graphic only one unique uses (IPL_INVCURS graphics).
static func unique_id_of(item: Dictionary) -> int:
	if item.has("unique_id") and int(item["unique_id"]) >= 0:
		return int(item["unique_id"])
	if int(item.get("quality", 0)) != QUALITY_UNIQUE:
		return -1
	_load_uniques()
	var name_l := str(item.get("name", "")).strip_edges().to_lower()
	if _unique_by_name.has(name_l):
		return int(_unique_by_name[name_l])
	var curs := int(item.get("curs_id", item.get("curs", 0)))
	var cands: Array = _uniques_by_curs.get(curs, [])
	if cands.size() == 1:
		return int(cands[0])
	return -1

## True when the project ships an icon for this item graphic / spell id.
static func has_item_icon(curs_id: int) -> bool:
	return RawImage.has_image("%s%d.png" % [ITEM_DIR, curs_id])

static func has_spell_icon(spell_id: int) -> bool:
	return RawImage.has_image("%s%d.png" % [SKILL_DIR, spell_id])

## Item icon: the unique's own icon for a unique item (plan item 68), else the
## project PNG for the cursor id, then bridge.get_item_texture() for an id the
## project has none for. Returns null when nothing works.
static func item_icon(bridge, item: Dictionary) -> Texture2D:
	var uid := unique_id_of(item)
	if has_unique_icon(uid):
		var ukey := "unique_%d" % uid
		if _cache.has(ukey):
			return _cache[ukey]
		var utex := _load_png("%s%d.png" % [UNIQUE_DIR, uid])
		if utex != null:
			_cache[ukey] = utex
			return utex
	var curs := int(item.get("curs_id", item.get("curs", 0)))
	if curs <= 0:
		return null
	var key := "item_%d" % curs
	if _cache.has(key):
		return _cache[key]
	var path := "%s%d.png" % [ITEM_DIR, curs]
	if RawImage.has_image(path):
		var img := RawImage.load_image(path)
		if img != null and not img.is_empty():
			var tex := _texture(img)
			_cache[key] = tex
			return tex
	if bridge != null and bridge.has_method("get_item_texture"):
		var tex2: Texture2D = bridge.get_item_texture(curs)
		if tex2 != null:
			_cache[key] = tex2
			return tex2
	return null

## The same picture in dark grey: a two-handed weapon in the place of the other hand.
static func grey(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var key := "grey_%d" % tex.get_instance_id()
	if not _cache.has(key):
		var img: Image = (tex.get_meta(&"picture") if tex.has_meta(&"picture") else tex.get_image()).duplicate()
		if img.is_compressed():
			img.decompress()
		img.adjust_bcs(0.5, 1.0, 0.0)
		_cache[key] = _texture(img)
	return _cache[key]

## Spell icon by id: project PNG, then bridge.get_spell_icon_texture() for an unknown id.
static func spell_icon(bridge, spell_id: int, spell_type: int) -> Texture2D:
	var key := "spell_%d_%d" % [spell_id, spell_type]
	if _cache.has(key):
		return _cache[key]
	var path := "%s%d.png" % [SKILL_DIR, spell_id]
	if RawImage.has_image(path):
		var img := RawImage.load_image(path)
		if img != null and not img.is_empty():
			var tex := _texture(img)
			_cache[key] = tex
			return tex
	if bridge != null and bridge.has_method("get_spell_icon_texture"):
		var tex2: Texture2D = bridge.get_spell_icon_texture(spell_id, spell_type)
		if tex2 != null:
			_cache[key] = tex2
			return tex2
	return null

## Potion-type icon for the belt: 0 heal, 1 mana, 2 rejuvenation, 3 scroll, 4 oil, 5 full heal, 6 full mana,
## 7 full rejuvenation: the bag picture of that graphic. Unknown kinds fall back to heal.
const POTION_CURS := [44, 51, 49, 13, 42, 47, 12, 45]   # graphic + 12, as in assets/icons/items

static func potion_icon(kind: int) -> Texture2D:
	return _curs_icon(POTION_CURS[kind] if kind >= 0 and kind < POTION_CURS.size() else POTION_CURS[0])

static func _curs_icon(curs_id: int) -> Texture2D:
	return item_icon(null, {"curs_id": curs_id})

static func portal_icon() -> Texture2D:
	if _cache.has("portal"):
		return _cache["portal"]
	var path := "%sportal_icon.png" % HUD_DIR
	var tex := _load_png(path)
	if tex != null:
		_cache["portal"] = tex
	return tex

## Belt slot icon: the bag's picture of the item. Without its number (tests, old bridges) by type and English name, and
## the engine's belt texture (not cached) is the last resort.
static func belt_icon(bridge, item: Dictionary, slot: int) -> Texture2D:
	var name_l := str(item.get("name", "")).to_lower()
	var type := int(item.get("type", 0))
	if type == 0 or name_l == "":
		return null
	if int(item.get("curs_id", 0)) > 0:
		var own := item_icon(bridge, item)
		if own != null:
			return own
	# Scrolls and oils first: "Scroll of Mana Shield" / "Scroll of Healing" are not potions (owner 2026-12-16).
	if "scroll" in name_l or type == 8:
		return potion_icon(3)
	if "oil" in name_l or type == 9:
		return potion_icon(4)
	if "rune" in name_l or type == 10:
		return _rune_icon(name_l)
	if "elixir" in name_l or type == 7:
		for e: Array in [["strength", 50], ["magic", 46], ["dexterity", 48], ["vitality", 43], ["spectral", 27]]:
			if e[0] in name_l:
				return _curs_icon(e[1])
	var full := 5 if "full" in name_l else 0
	if "heal" in name_l:
		return potion_icon(0 + full)
	if "mana" in name_l:
		return potion_icon(1 + full)
	if "rejuv" in name_l:
		return potion_icon(2 + full)
	if type >= 1 and type <= 7:
		return potion_icon([0, 5, 1, 6, 2, 7, 2][type - 1])
	var tex := item_icon(bridge, item)
	if tex != null:
		return tex
	if bridge != null and bridge.has_method("get_belt_item_texture"):
		return bridge.get_belt_item_texture(slot)
	return null

static func _rune_icon(name_l: String) -> Texture2D:
	var greater := 1 if "greater" in name_l else 0
	if "stone" in name_l:
		return _curs_icon(209)
	return _curs_icon((207 if "light" in name_l else 205) + greater)

static func clear_cache() -> void:
	_cache.clear()
	_unique_by_name.clear()
	_uniques_by_curs.clear()
	_uniques_loaded = false