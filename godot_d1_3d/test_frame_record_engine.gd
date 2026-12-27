extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 90, stage 5: what a frame of the engine decides and exports - the item,
# monster or object under the mouse, the item labels and their mouse test, the info text, missiles that move between
# two game ticks, messages - although nobody sees the engine's own picture any more.
#
# As a suite: six items lie on the floor beside the hero; a label under the mouse is the item under the mouse, and a
# click on it picks that item up.
#
# As a tool (scripts/frame_record.sh):
# - FRAME_RECORD_FIXTURE=<folder>: makes the two saves of the recording (slots 90 Cathedral 1, 91 Town).
# - FRAME_RECORD_OUT=<file>: plays them and writes one line per mouse position and scenario, for diff.
# - FRAME_RECORD_CPU=<file>: the engine thread's processor time, three times 30 s.
# Runs on a temp copy of the saves and diablo.ini. Needs a _DEBUG core.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1, a test-hero clone on the arrival point of Cathedral 1
const CATHEDRAL_SLOT := 90
const TOWN_SLOT := 91
const ITEMS_TO_DROP := 6
const WHOLE := Rect2i(10, 13, 620, 454)          # 32 x 18 positions over the 640 x 480 picture
const WHOLE_STEP := Vector2i(20, 26)
const LABEL_STEP := Vector2i(14, 5)              # close enough to hit every label
const ZOOMS: Array[float] = [1.0, 1.5, 2.0, 2.5, 3.0] # get_zoom_mode() is an index into this
const MOUSE_MOVE := 1
const MOUSE_BUTTON := 2
const ZOOM_IN := 4
const ZOOM_OUT := 5
const LEFT := 1
const RIGHT := 3
const FIREBOLT := 1
const SPELL := 1
const SHOW_MESSAGE := 6
const PLAYER_LINE := 7
const OPEN_SHOP := 8
const EMSG_SHRINE_MYSTERIOUS := 12
const TICK_MS := 50
const NOTHING := {"item": -1, "monster": -1, "object": -1, "player": -1, "x": 0, "y": 0, "label": false, "info": "", "hover": ""}

var _fails := 0
var _bridge
var _out: PackedStringArray = []
var _held_at := 0
var _broken := false


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_usec(300)
	return cond.call()


func _wait_frames(n: int) -> void:
	var from := int(_bridge.get_frame_id())
	_wait_until(func(): return int(_bridge.get_frame_id()) >= from + n, 3000)


# The world stands still, so every run sees the same monsters. The bridge ends a hold after 20 s by itself.
func _hold(on := true) -> void:
	if on and Time.get_ticks_msec() - _held_at < 5000:
		return
	_held_at = Time.get_ticks_msec() if on else -100000
	_bridge.set_game_logic_hold(on)
	_wait_until(func(): return _bridge.is_game_logic_held() == on, 2000)


# What the engine says is under the mouse, once the same answer came from two frames.
func _target_at(pos: Vector2i) -> Dictionary:
	_bridge.send_input(MOUSE_MOVE, 0, 0, pos.x, pos.y)
	_wait_frames(3)
	var last := {}
	for i in 50:
		var now: Dictionary = _bridge.get_cursor_target()
		now["hover"] = str(_bridge.get_hover_item_info()["name"])
		if now == last:
			return now
		last = now
		_wait_frames(1)
	if last.is_empty():
		_check(false, "the engine answers at %s" % pos)
		_broken = true
		return NOTHING
	return last


func _line(t: Dictionary) -> String:
	return "item=%d monster=%d object=%d player=%d tile=%d,%d label=%s info=%s hover=%s" % [t["item"], t["monster"],
		t["object"], t["player"], t["x"], t["y"], t["label"], str(t["info"]).c_escape(), str(t["hover"]).c_escape()]


func _positions(area: Rect2i, step: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(area.position.y, area.end.y + 1, step.y):
		for x in range(area.position.x, area.end.x + 1, step.x):
			out.append(Vector2i(x, y))
	return out


# Where the engine has the labels of the items beside the hero. It puts them above the top of the item's 160 px high
# picture, so from zoom 1.5 on they are above the edge of the picture; Godot draws its own labels closer to the item.
func _label_area() -> Rect2i:
	var z := ZOOMS[int(_bridge.get_zoom_mode())]
	return Rect2i(10, int(240 - 200 * z), 620, int(100 * z))


func _record_grid(scenario: String, area := WHOLE, step := WHOLE_STEP) -> void:
	for pos in _positions(area, step):
		if _broken:
			return # the engine stopped: every position would only wait for its time-out
		_hold()
		_out.append("%s %d,%d %s" % [scenario, pos.x, pos.y, _line(_target_at(pos))])


func _items() -> Dictionary:
	var found := {}
	for it in _bridge.get_active_items():
		found[int(it["id"])] = "%s at %d,%d" % [it["name"], it["tile_x"], it["tile_y"]]
	return found


# A position on the label of this item, or (-1, -1).
# Godot lays the names out and tells the engine which one the mouse is on (item 116): here that is any place on the picture.
func _find_label(id: int) -> Vector2i:
	var pos := _label_area().get_center()
	_hold()
	_target_at(pos)
	_bridge.set_item_label_under_mouse(id)
	var t := _target_at(pos)
	return pos if bool(t["label"]) and int(t["item"]) == id else Vector2i(-1, -1)


func _click(pos: Vector2i, button := LEFT) -> void:
	_bridge.send_input(MOUSE_MOVE, 0, 0, pos.x, pos.y)
	_wait_frames(3)
	_bridge.send_input(MOUSE_BUTTON, button, 1, pos.x, pos.y)
	_wait_frames(3)
	_bridge.send_input(MOUSE_BUTTON, button, 0, pos.x, pos.y)


# Clicks the item's label; true when that item, and no other, left the floor.
func _pick_up_by_label(id: int) -> bool:
	var before := _items()
	var pos := _find_label(id)
	if pos.x < 0:
		return false
	_hold(false)
	_click(pos)
	_wait_until(func(): return not _items().has(id), 5000)
	OS.delay_msec(200)
	before.erase(id)
	return _items() == before


func _drop_items() -> int:
	var before := _items().size()
	_bridge.send_input(MOUSE_MOVE, 0, 0, 420, 240) # the items fall on this side first
	for i in ITEMS_TO_DROP:
		var pack: Array = _bridge.get_player_backpack()
		if pack.is_empty():
			break
		var it: Dictionary = pack[0]
		_bridge.click_inventory_slot(1, int(it["slot_id"]), false, false)
		_wait_until(func(): return _bridge.has_held_item(), 2000)
		_bridge.drop_held_item()
		_wait_until(func(): return not _bridge.has_held_item(), 2000)
		OS.delay_msec(100)
	OS.delay_msec(1500) # the fall ends; a falling item has no label
	return _items().size() - before


func _wait_for_game() -> bool:
	var ok := _wait_until(func(): return _bridge.is_game_running() and not _bridge.is_level_loading(), 15000)
	OS.delay_msec(500)
	return ok


func _start_game(slot: int, held := false) -> void:
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 1, 20000)
	_bridge.menu_select_single_player()
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 2, 5000)
	if held:
		_hold()
	_bridge.launch_hero_game(slot, 0, true)
	_check(_wait_for_game(), "the game of slot %d runs" % slot)


func _load_slot(slot: int) -> void:
	_held_at = -100000
	_hold()
	_bridge.dev_load_save_slot(slot)
	OS.delay_msec(300)
	_check(_wait_for_game(), "the game of slot %d runs" % slot)


func _labels(on: bool) -> void:
	if _bridge.is_item_label_highlight_enabled() != on:
		_bridge.send_key_event(KEY_ALT, on == _alt_shows())
		_wait_until(func(): return _bridge.is_item_label_highlight_enabled() == on, 2000)
	_check(_bridge.is_item_label_highlight_enabled() == on, "item labels %s" % ("on" if on else "off"))


# With "Show Item Labels" on, holding Alt hides them.
var _alt_down_shows := true
func _alt_shows() -> bool:
	return _alt_down_shows


func _suite() -> void:
	_start_game(SAVE)
	_check(_drop_items() == ITEMS_TO_DROP, "%d items lie on the floor" % ITEMS_TO_DROP)
	for i in 4:
		_bridge.send_input(ZOOM_OUT, 0, 0, 0, 0)
	_check(_wait_until(func(): return int(_bridge.get_zoom_mode()) == 0, 2000), "zoomed out, so the labels are on the picture")
	_alt_down_shows = not _bridge.is_item_label_highlight_enabled()
	_labels(true)
	_hold()
	var keys: Array = _bridge.get_cursor_target().keys()
	_check(keys == ["item", "monster", "object", "player", "x", "y", "label", "info"], "get_cursor_target() (%s)" % [keys])
	var ids := _items().keys()
	ids.sort()
	var near: Array = ids.slice(ids.size() - ITEMS_TO_DROP)
	var pos := _find_label(near[0])
	_check(pos.x >= 0, "the label of \"%s\" is on the picture (%s)" % [_items()[near[0]], pos])
	var t := _target_at(pos)
	var item_name := str(_items()[near[0]]).get_slice(" at ", 0)
	_check(int(t["item"]) == near[0] and bool(t["label"]) and str(t["info"]).contains(item_name.get_slice(" ", 0)),
		"the mouse on it is the mouse on the item (%s)" % _line(t))
	_labels(false)
	t = _target_at(pos)
	_check(not bool(t["label"]), "no label, no mouse on it (%s)" % _line(t))
	_labels(true)
	_check(_pick_up_by_label(near[0]), "a click on the label picks up this item only")


func _make_fixture() -> void:
	_start_game(SAVE)
	_check(_drop_items() == ITEMS_TO_DROP, "six items in Cathedral 1 (%s)" % [_items()])
	_save_copy(CATHEDRAL_SLOT)
	_held_at = -100000
	_bridge.dev_load_save_slot(SAVE)
	OS.delay_msec(300)
	_wait_for_game()
	_bridge.dev_warp_to_level(0)
	_check(_wait_until(func(): return int(_bridge.get_current_level()) == 0, 15000) and _wait_for_game(), "in Town")
	_check(_drop_items() == ITEMS_TO_DROP, "six items in Town (%s)" % [_items()])
	_save_copy(TOWN_SLOT)


func _save_copy(slot: int) -> void:
	_bridge.dev_save_hero_copy(slot, slot)
	_wait_until(func(): return int(_bridge.get_dev_save_hero_status()) != 0, 10000)
	_check(int(_bridge.get_dev_save_hero_status()) == 1, "saved in slot %d (%d)" % [slot, _bridge.get_dev_save_hero_status()])


func _record() -> void:
	_start_game(CATHEDRAL_SLOT, true)
	_alt_down_shows = not _bridge.is_item_label_highlight_enabled()
	_out.append("cathedral items %s" % [_items().values()])
	_labels(false)
	_record_grid("cathedral labels_off")
	_labels(true)
	_record_grid("cathedral labels_on")
	_record_grid("cathedral labels_overlap", _label_area(), LABEL_STEP)
	for panels: Array in [["left_panel_open", 1, 0], ["right_panel_open", 0, 1]]:
		_bridge.set_ui_panels(panels[1], panels[2])
		_wait_until(func(): return _bridge.get_ui_panels() == Vector2i(panels[1], panels[2]), 2000)
		_out.append("cathedral %s panels=%s" % [panels[0], _bridge.get_ui_panels()])
		_record_grid("cathedral " + str(panels[0]))
		_record_grid("cathedral %s_labels" % panels[0], _label_area(), LABEL_STEP * 2)
	_bridge.set_ui_panels(0, 0)
	for i in 4:
		_bridge.send_input(ZOOM_OUT, 0, 0, 0, 0)
	for i in 5:
		_wait_frames(3)
		var zoom := int(_bridge.get_zoom_mode())
		_record_grid("cathedral zoom_%d" % zoom)
		_record_grid("cathedral zoom_%d_labels" % zoom, _label_area(), LABEL_STEP * 2)
		_bridge.send_input(ZOOM_IN, 0, 0, 0, 0)
	for i in 4:
		_bridge.send_input(ZOOM_OUT, 0, 0, 0, 0)
	_bridge.send_input(ZOOM_IN, 0, 0, 0, 0)
	_bridge.send_input(ZOOM_IN, 0, 0, 0, 0)
	_wait_frames(3)
	_out.append("cathedral zoom at the end %d" % _bridge.get_zoom_mode())
	_target_at(Vector2i(320, 60))
	_bridge.send_key_event(KEY_P, true)
	_bridge.send_key_event(KEY_P, false)
	OS.delay_msec(300)
	_record_grid("cathedral paused", WHOLE, WHOLE_STEP * 2)
	_bridge.send_key_event(KEY_P, true)
	_bridge.send_key_event(KEY_P, false)
	OS.delay_msec(300)
	_record_clicks("cathedral")
	_record_missiles()
	_record_messages()

	_load_slot(TOWN_SLOT)
	_out.append("town items %s" % [_items().values()])
	_labels(false)
	_record_grid("town labels_off")
	_labels(true)
	_record_grid("town labels_on")
	_record_grid("town labels_overlap", _label_area(), LABEL_STEP)
	_record_clicks("town")
	_record_store()


func _record_clicks(where: String) -> void:
	_bridge.dev_debug_command(4, 0) # god: a monster must not end the run
	var ids := _items().keys()
	ids.sort()
	var near: Array = ids.slice(ids.size() - ITEMS_TO_DROP)
	for i in [0, 2, 4]:
		var what := str(_items()[near[i]])
		_out.append("%s click on the label of %s: picked up only this one=%s" % [where, what, _pick_up_by_label(near[i])])
	_bridge.dev_debug_command(4, 0)


# A missile has places between two ticks: many more places than ticks it lived.
func _record_missiles() -> void:
	_hold(false)
	_bridge.select_spell(FIREBOLT, SPELL)
	OS.delay_msec(200)
	var places := {} # id -> {pos: true}
	var seen_ms := {} # id -> [first, last]
	_click(Vector2i(500, 120), RIGHT)
	var end := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < end:
		_wait_frames(1)
		for m in _bridge.get_active_missiles():
			if str(m["cel"]) != "firebolt" and not str(m["cel"]).begins_with("fireba"):
				continue
			var id := int(m["id"])
			places.get_or_add(id, {})[Vector2(m["pos_x"], m["pos_y"])] = true
			var ms := Time.get_ticks_msec()
			seen_ms.get_or_add(id, [ms, ms])[1] = ms
	var moves := false
	for id in places:
		var ticks := maxi(1, (int(seen_ms[id][1]) - int(seen_ms[id][0])) / TICK_MS)
		print("missile %d: %d places in %d ticks" % [id, places[id].size(), ticks])
		moves = moves or places[id].size() > ticks * 2
	_out.append("cathedral missile seen=%s moves_between_ticks=%s" % [not places.is_empty(), moves])


func _record_messages() -> void:
	_bridge.dev_debug_command(SHOW_MESSAGE, EMSG_SHRINE_MYSTERIOUS)
	_wait_until(func(): return int(_bridge.get_messages(0).get("screen_id", 0)) > 0, 2000)
	var m: Dictionary = _bridge.get_messages(0)
	var from := Time.get_ticks_msec()
	_out.append("message \"%s\" stays %d s" % [m["screen_text"], roundi(int(m["screen_left_ms"]) / 1000.0)])
	_wait_until(func(): return int(_bridge.get_messages(0).get("screen_id", 1)) == 0, 10000)
	_out.append("message gone after %d s" % roundi((Time.get_ticks_msec() - from) / 1000.0))
	_bridge.dev_debug_command(PLAYER_LINE, 0)
	OS.delay_msec(300)
	_out.append("message log %s" % [_bridge.get_messages(0).get("entries", []).map(func(e): return e["text"])])


# Griswold's menu: no label and nothing else of the world is under the mouse.
func _record_store() -> void:
	_hold(false)
	_bridge.dev_debug_command(OPEN_SHOP, 0)
	_wait_until(func(): return _bridge.is_modal_active(), 3000)
	_out.append("town store open=%s type=%d" % [_bridge.is_modal_active(), _bridge.get_modal_type()])
	_record_grid("town store_open", WHOLE, WHOLE_STEP * 2)


func _thread_ticks() -> Dictionary:
	var ticks := {}
	for tid in DirAccess.get_directories_at("/proc/self/task"):
		var file := FileAccess.open("/proc/self/task/%s/stat" % tid, FileAccess.READ)
		if file == null:
			continue # the thread has just ended
		var stat := file.get_line() # get_file_as_string() goes by the file's size, and that is 0 in /proc
		var fields := stat.substr(stat.rfind(")") + 2).split(" ")
		ticks[tid] = int(fields[11]) + int(fields[12]) # utime + stime, in 1/100 s
	return ticks


func _measure_cpu(path: String) -> void:
	_start_game(CATHEDRAL_SLOT)
	var out := FileAccess.open(path, FileAccess.WRITE)
	var seconds: Array[float] = []
	for i in 3:
		var before := _thread_ticks()
		var frame := int(_bridge.get_frame_id())
		OS.delay_msec(30000)
		var after := _thread_ticks()
		var most := 0
		for tid in after:
			most = maxi(most, int(after[tid]) - int(before.get(tid, 0)))
		seconds.append(most / 100.0)
		out.store_line("engine thread: %.2f s of processor time in 30 s, %d frames" % [most / 100.0, int(_bridge.get_frame_id()) - frame])
	seconds.sort()
	out.store_line("median: %.2f s" % seconds[1])


func _init() -> void:
	var fixture_dir := OS.get_environment("FRAME_RECORD_FIXTURE")
	var record_file := OS.get_environment("FRAME_RECORD_OUT")
	var cpu_file := OS.get_environment("FRAME_RECORD_CPU")
	var tmp := OS.get_cache_dir().path_join("d1de_frame_record_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join("single_%d.hsv" % SAVE), tmp.path_join("single_%d.hsv" % SAVE))
	DirAccess.copy_absolute(MPQ_DIR.path_join("diablo.ini"), tmp.path_join("diablo.ini"))
	if record_file != "" or cpu_file != "":
		var from := OS.get_environment("FRAME_RECORD_FROM")
		for f in DirAccess.get_files_at(from):
			DirAccess.copy_absolute(from.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	_bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(_bridge)
	if not _bridge.has_method("get_cursor_target") and fixture_dir == "":
		_check(false, "the bridge has get_cursor_target()")
		quit(1)
		return
	_bridge.init_engine(MPQ_DIR)

	if fixture_dir != "":
		_make_fixture()
		for f in ["single_%d.hsv" % CATHEDRAL_SLOT, "single_%d.hsv" % TOWN_SLOT, "diablo.ini"]:
			DirAccess.copy_absolute(tmp.path_join(f), fixture_dir.path_join(f))
	elif cpu_file != "":
		_measure_cpu(cpu_file)
	elif record_file != "":
		_record()
		FileAccess.open(record_file, FileAccess.WRITE).store_string("\n".join(_out) + "\n")
	else:
		_suite()

	_bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(0 if _fails == 0 else 1)
