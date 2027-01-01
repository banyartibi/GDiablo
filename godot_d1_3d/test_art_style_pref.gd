extends SceneTree

# The stored look (plan item 90, Task 1): Legacy or Definitive under its own key, the one-time move of the settings an
# older version stored, and the main menu's Visuals row (Settings > Definitive Edition), which lists the two looks.
# Works on files in the cache folder only; the player's own diablo.ini and d1de_view.cfg are never opened.

const Pref = preload("res://scripts/art_style_pref.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _stored(path: String, key: String) -> Variant:
	var cfg := ConfigFile.new()
	cfg.load(path)
	return cfg.get_value("view", key, null)

func _test_names() -> void:
	if Pref.LEGACY != 0 or Pref.DEFINITIVE != 1 or Pref.CHOICES != [0, 1] or Pref.CHOICE_NAMES != ["Legacy", "Definitive Edition"]:
		_fail("the two looks are 0 Legacy and 1 Definitive")
	if Pref.DEFAULT_STYLE != Pref.DEFINITIVE:
		_fail("Definitive is the default")

func _test_table() -> void:
	# migrated_look(old art style or -1, Display Mode or -1) -> look
	for row in [[2, 0, 0], [4, 0, 0], [1, 0, 0], [-1, 0, 0],   # old Legacy wins whatever the art style
			[2, 1, 0], [2, -1, 0],                             # Enhanced 1x
			[4, 1, 1], [1, 1, 1], [0, 1, 1], [3, 1, 1], [99, 1, 1], [-1, 1, 1], [-1, -1, 1], [4, 2, 1]]:
		if Pref.migrated_look(row[0], row[1]) != row[2]:
			_fail("migrated_look(%d, %d) must be %d" % row)

func _test_ini() -> void:
	var ini := "[Resurrected]\r\nDisplay Mode=0\r\n[Definitive Edition]\r\nDisplay Mode = 1\r\n[Game]\r\nSpeed=20\r\n"
	if Pref.stored_display_mode(ini) != 1:
		_fail("definitive_section_wins")
	if Pref.stored_display_mode("[Definitive Edition]\nDisplay Mode=0\n[Resurrected]\nDisplay Mode=1\n") != 0:
		_fail("definitive_section_wins, in either order")
	if Pref.stored_display_mode("[Resurrected]\nDisplay Mode=0\n") != 0:
		_fail("the older section counts when it is the only one")
	if Pref.stored_display_mode("[Graphics]\nDisplay Mode=0\n") != -1:
		_fail("other sections do not count")
	if Pref.stored_display_mode("") != -1 or Pref.stored_display_mode("[Definitive Edition]\nDisplay Mode=\n") != -1:
		_fail("nothing stored is -1")

func _test_files(dir: String) -> void:
	var cfg := dir.path_join("view.cfg")
	var ini := dir.path_join("diablo.ini")
	_write(cfg, "[view]\n\nart_style=2\n")
	_write(ini, "[Definitive Edition]\nDisplay Mode=1\n")
	if Pref.load_style(cfg, ini) != 0:
		_fail("a stored Enhanced 1x becomes Legacy")
	if _stored(cfg, "look") != 0 or _stored(cfg, "art_style") != 2:
		_fail("the move writes the new key and leaves the old one")
	_write(cfg, "[view]\n\nart_style=4\n")
	if Pref.load_style(cfg, ini) != 1:
		_fail("a stored Remake becomes Definitive")
	_write(ini, "[Definitive Edition]\nDisplay Mode=0\n")
	if Pref.load_style(cfg, ini) != 1:
		_fail("the settings move only once: a later change in diablo.ini changes nothing")
	Pref.save_style(0, cfg)
	if Pref.load_style(cfg, ini) != 0:
		_fail("a saved look is read back")
	_write(cfg, "[view]\n\nlook=7\n")
	if Pref.load_style(cfg, ini) != Pref.DEFAULT_STYLE:
		_fail("an unknown look is the default")
	DirAccess.remove_absolute(cfg)
	if Pref.load_style(cfg, ini) != 0 or Pref.load_style(cfg, ini) != 0:
		_fail("no config at all: old Legacy in diablo.ini still counts")
	DirAccess.remove_absolute(cfg)
	if Pref.load_style(cfg, dir.path_join("missing.ini")) != 1:
		_fail("a new player starts in Definitive")
	if FileAccess.get_file_as_string(ini) != "[Definitive Edition]\nDisplay Mode=0\n":
		_fail("diablo.ini is only read")

func _test_row() -> void:
	var dlg = load("res://scenes/menu/settings_dialog.tscn").instantiate()
	root.add_child(dlg)
	await process_frame
	dlg._add_visuals_row()
	var opt: OptionButton = dlg.find_child("VisualsOption", true, false)
	if opt == null or opt.item_count != 2 or opt.get_item_text(0) != "Legacy" or opt.get_item_text(1) != "Definitive Edition":
		_fail("the Visuals row lists Legacy and Definitive Edition")
	dlg.queue_free()

# A --script run (this one) must leave the player's own file alone, also through the menu row above.
func _test_player_file(before: String) -> void:
	Pref.load_style()
	Pref.save_style(Pref.LEGACY)
	if _player_file() != before:
		_fail("a --script run touched the player's " + Pref.PATH)

func _test_picture(dir: String) -> void:
	var path := dir.path_join("picture.cfg")
	if Pref.load_picture(100, 50, path) != [100, 50]:
		_fail("brightness and gamma never set: as given")
	Pref.save_style(Pref.LEGACY, path)
	Pref.save_picture(120, 70, path)
	if Pref.load_picture(100, 50, path) != [120, 70] or Pref.load_style(path) != Pref.LEGACY:
		_fail("brightness and gamma come back, the look stays: %s" % [Pref.load_picture(100, 50, path)])

func _player_file() -> String:
	return FileAccess.get_file_as_string(Pref.PATH) if FileAccess.file_exists(Pref.PATH) else "(none)"

func _initialize() -> void:
	var before := _player_file()
	var dir := OS.get_cache_dir().path_join("d1de_look_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	_test_names()
	_test_table()
	_test_ini()
	_test_files(dir)
	_test_picture(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
	await _test_row()
	_test_player_file(before)
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_art_style_pref")
	quit(0)
