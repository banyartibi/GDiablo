extends SceneTree

# Engine-driven (run_tests.sh --all). A shop list shows four items at a time. Until 2026-12-22 the engine filled the next
# page only while it drew its own picture, so Godot's list never got past the fourth item (final review of plan item 90).
# Runs on a temp copy of one save that stands in Town, and diablo.ini. Needs a _DEBUG core (dev_debug_command 8).
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 1
const GRISWOLDS_MENU := 8
const PAGE := 4
const KEY_ESC := 4194305

var _fails := 0
var _bridge


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(10)
	return cond.call()


# The rows of the shop as [index, text] pairs, only those that can be chosen.
func _rows() -> Array:
	var out := []
	var items: Array = _bridge.get_current_menu_items()
	for i in items.size():
		if bool(items[i].get("selectable", false)):
			out.append([i, str(items[i]["text"])])
	return out


# What the list offers on this page: name and price, without the Back row.
func _page() -> Array:
	var out := []
	for d in _bridge.get_current_menu_items():
		if bool(d.get("selectable", false)) and int(d.get("price", 0)) > 0:
			out.append("%s %d" % [d["text"], d["price"]])
	return out


func _choose(text: String) -> bool:
	for r in _rows():
		if str(r[1]).to_lower().contains(text):
			_bridge.activate_modal_item(int(r[0]))
			return true
	return false


func _first() -> int:
	return int(_bridge.get_store_page().get("first", -1))


func _open_basic_items() -> void:
	_check(_bridge.dev_debug_command(GRISWOLDS_MENU, 0), "Griswold is asked")
	_check(_wait_until(func(): return _choose("basic items"), 5000), "his menu has the basic items")
	_check(_wait_until(func(): return _page().size() == PAGE, 5000), "the list shows four items (%s)" % [_page()])


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_store_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	for f in ["single_%d.hsv" % SAVE, "diablo.ini"]:
		DirAccess.copy_absolute(MPQ_DIR.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	_bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(_bridge)
	if not _bridge.has_method("get_store_page"):
		_check(false, "the bridge has get_store_page() and scroll_store()")
		quit(1)
		return
	_bridge.init_engine(MPQ_DIR)
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 1, 20000)
	_bridge.menu_select_single_player()
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 2, 5000)
	_bridge.launch_hero_game(SAVE, 0, true)
	_check(_wait_until(func(): return _bridge.is_game_running() and not _bridge.is_level_loading(), 15000), "the game runs")
	OS.delay_msec(500)

	_check(_bridge.get_store_page().is_empty(), "no page without a shop")
	_open_basic_items()
	var page: Dictionary = _bridge.get_store_page()
	var last := int(page.get("max", 0))
	_check(int(page.get("first", -1)) == 0 and last >= 6, "ten items or more, from the first (%s)" % page)

	var all := _page()
	for i in range(1, last + 1):
		_bridge.scroll_store(1)
		if not _wait_until(func(): return _first() == i, 1000):
			_check(false, "the list moves on to item %d" % i)
			break
		var now := _page()
		if now.size() != PAGE or now.slice(0, PAGE - 1) != all.slice(i, i + PAGE - 1):
			_check(false, "page %d follows on (%s after %s)" % [i, now, all])
			break
		all.append(now[-1])
	_check(all.size() == last + PAGE, "every item was on a page (%d of %d)" % [all.size(), last + PAGE])

	_bridge.scroll_store(50)
	_bridge.scroll_store(-2)
	_check(_wait_until(func(): return _first() == last - 2, 1000), "the end holds, and two back from there (%d)" % _first())
	var shown := _page()
	_check(shown == all.slice(last - 2, last - 2 + PAGE), "shows those items (%s)" % [shown])

	# What is chosen is what is shown: the engine works the item out from the page.
	var row: Array = _rows()[2]
	_bridge.activate_modal_item(int(row[0]))
	_check(_wait_until(func(): return _bridge.get_store_page().is_empty(), 2000), "choosing the third asks or refuses")
	var texts: Array = _bridge.get_current_menu_items().map(func(d): return str(d["text"]))
	_check(texts.any(func(t): return t == str(row[1]) or "enough" in t), "about that item (%s: %s)" % [row[1], texts])
	if not _choose("no"):
		_bridge.send_key_event(KEY_ESC, true)
		_bridge.send_key_event(KEY_ESC, false)
	_check(_wait_until(func(): return _first() == last - 2, 2000), "saying no goes back to the same page")
	_check(_page() == shown, "with the same items (%s)" % [_page()])
	_bridge.scroll_store(-50)
	_check(_wait_until(func(): return _first() == 0, 1000) and _page() == all.slice(0, PAGE), "and all the way up again")

	_bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("store scroll: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
