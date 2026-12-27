extends "res://scripts/ui/touch/touch_pane.gd"

## The phone asks for the player's own game files (plan item 88, stage 4): at the first start, before the engine runs, and
## later from the options. Diablo's file is enough to play; Hellfire is all of its four or none. A package for the PC asks
## with the same page at its first start (item 22), after it has looked for them itself.

signal done                        # first start: play
signal close_requested             # from the options
signal exit_requested              # the same: the new files are used from the next start

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const GamePaths = preload("res://scripts/platform/game_paths.gd")
const Import = preload("res://scripts/platform/game_file_import.gd")

const WIDEST := 125.0              # mm
const HEADER := 7.0
const LINE_MM := 3.4
const TEXT_MM := 2.2
const ROW := 4.2                   # the files are shown, not pressed
const BUTTON := 9.0
const GAP := 0.8
const MOST_LINES := 3
const DIM := Color("9a8f78")
const WARN := Color("e07a4a")
const GROUND := Color(0.02, 0.018, 0.024)

var in_options := false
var on_pc := false
var hungarian := false
var data_dir := "":
	set(v):
		data_dir = v
		import.target = v
var import := Import.new()
var choose := Button_.new()
var play := Button_.new()
var close := Button_.new()
var message := ""                  # what became of the chosen files
var changed := false
var open_chooser := func() -> void:
	var err := DisplayServer.file_dialog_show(word("Your Diablo files", "A Diablo-fájljaid"), "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, PackedStringArray(),
		func(ok: bool, uris: PackedStringArray, filter: int): picked.call_deferred(ok, uris, filter))
	if err != OK:
		message = word("The file chooser does not open. Copy the files into the folder yourself.", "A fájlválasztó nem nyílik meg. Másold a fájlokat a mappába.") if on_pc \
			else word("The file chooser does not open. Copy the files by cable.", "A fájlválasztó nem nyílik meg. Másold át a fájlokat kábellel.")
		refresh()

var leave_game := func() -> void: get_tree().quit()

var _found_in := ""                # the folder where the PC's search found the files
var _part := 0.0                   # how much of import.current is copied
var _states := {}
var _plain := SystemFont.new()     # the game's font has only capitals, and these are names to find and to type
var _box := Rect2()                # px, inside the safe part
var _screen := Vector2.ZERO
var _placed_by_hand := false


func _init() -> void:
	super()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hungarian = GameLanguage.hungarian()
	_plain.font_names = PackedStringArray(["sans-serif"])
	add_child(import)
	import.progress.connect(_on_progress)
	import.finished.connect(_on_finished)
	choose.text_mm = 2.8
	choose.pressed.connect(func(): open_chooser.call())
	add_child(choose)
	play.text_mm = 2.8
	play.pressed.connect(func(): (exit_requested if in_options else done).emit())
	add_child(play)
	close.glyph = "cross"
	close.round_one = true
	close.pressed.connect(back)
	add_child(close)


func word(english: String, in_hungarian: String) -> String:
	return in_hungarian if hungarian else english


## Android's Back, the cross, and Escape. In the middle of the copying it does nothing.
func back() -> void:
	if import.busy():
		return
	if in_options:
		close_requested.emit()
	else:
		leave_game.call()


## The files that the PC's search found (game_file_search.gd): they are copied without a question.
func take_found(files: PackedStringArray) -> void:
	if not files.is_empty():
		_found_in = files[0].get_base_dir()
		picked(true, files, 0)


func _unhandled_key_input(event: InputEvent) -> void:
	if not on_pc or not event.is_pressed() or event.is_echo():
		return
	if event.is_action("ui_cancel"):
		back()
	elif event.is_action("ui_accept"):
		for button in [play, choose]:
			if button.visible and button.enabled:
				button.pressed.emit()
				break
	else:
		return
	get_viewport().set_input_as_handled()


## The chooser's answer. Several files can be chosen at once.
func picked(ok: bool, uris: PackedStringArray, _filter: int) -> void:
	if ok and not uris.is_empty():
		message = ""
		_part = 0.0
		import.take(uris)
	refresh()


func _on_progress(copied: int, all: int) -> void:
	_part = float(copied) / maxi(all, 1)
	queue_redraw()


func _on_finished(file: String, problem: String) -> void:
	_part = 0.0
	if problem == "":
		changed = true
	else:
		var called := file if file != "" else word("The chosen file", "A kiválasztott fájl")
		var texts := {
			"wrong": word("%s is none of the game's files.", "%s nem a játék fájlja."),
			"trial": word("%s is the free trial. The game needs the full version's DIABDAT.MPQ.", "%s az ingyenes próbaverzió. A teljes változat DIABDAT.MPQ fájlja kell."),
			"short": word("%s is cut short. Copy it to the phone once more.", "%s csonka. Másold újra a telefonra.") if not on_pc else word("%s is cut short. Copy it once more.", "%s csonka. Másold át újra."),
			"unreadable": word("%s cannot be read.", "%s nem olvasható."),
			"room": word("No room for %s:", "Nincs hely ehhez: %s,") + " " + word("%d MB more are needed.", "még %d MB kell.") % import.lacking_mb,
			"write": word("%s could not be written. Is the phone full?", "%s írása nem sikerült. Megtelt a telefon?") if not on_pc else word("%s could not be written. Is the disk full?", "%s írása nem sikerült. Megtelt a lemez?"),
		}
		message = (message + "\n" if message != "" else "") + str(texts[problem]) % called
	refresh()


## "missing", "copying" or "there".
func state_of(file: String) -> String:
	return "copying" if import.current == file else _states.get(file, "missing")


## Looks into the folder and puts the words and the buttons right.
func refresh() -> void:
	for file in GamePaths.GAME_FILES:
		_states[file] = "there" if GamePaths.is_whole(data_dir.path_join(file)) else "missing"
	var diablo: bool = _states["DIABDAT.MPQ"] == "there"
	var hellfire: bool = GamePaths.HELLFIRE.all(func(f): return _states[f] == "there")
	close.visible = in_options or on_pc
	choose.visible = in_options or not (diablo and hellfire)
	choose.text = word("Choose Files", "Fájlok kiválasztása")
	play.visible = changed or not in_options
	play.text = word("Exit the Game", "Kilépés a játékból") if in_options else word("Play", "Játék")
	_show_busy()
	_arrange()
	queue_redraw()


func _show_busy() -> void:
	var free := not import.busy()
	choose.enabled = free
	close.enabled = free
	play.enabled = free and (in_options or _states.get("DIABDAT.MPQ", "") == "there")
	choose.lit = free and not play.enabled
	play.lit = play.enabled


func _process(_delta: float) -> void:
	if not in_options and not _placed_by_hand and get_viewport_rect().size != _screen:      # no touch_hud.gd yet that does it
		_screen = get_viewport_rect().size
		var glass := Layout.glass(_screen)
		_put(_screen, glass[0], glass[1])
	if choose.enabled == import.busy():
		_show_busy()
		queue_redraw()


# A cable may have brought a file while the app was not in front.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not in_options:
		back()                         # nothing runs yet
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_inside_tree() and is_visible_in_tree() and not import.busy():
		refresh()


## What stands under the heading, each with its colour.
func lines() -> Array:
	return _lines().map(func(l): return l[0])


func _lines() -> Array:
	var diablo: bool = _states.get("DIABDAT.MPQ", "") == "there"
	var hellfire: bool = GamePaths.HELLFIRE.all(func(f): return _states.get(f, "") == "there")
	var out := []
	if in_options and changed:
		out.append([word("The new files are used from the next start of the game.", "Az új fájlokat a játék a következő indítástól használja."), UiTheme.GOLD_ACTIVE])
	elif not diablo:
		out.append([word("The game needs the files of your own copy of Diablo.", "A játékhoz a saját Diablo-példányod fájljai kellenek."), UiTheme.TEXT])
		out.append([word("DIABDAT.MPQ is on the CD and in the folder of the installed game. Hellfire's four files are not a must.",
			"A DIABDAT.MPQ a CD-n és a telepített játék mappájában van. A Hellfire négy fájlja nem kötelező."), DIM])
	elif not hellfire:
		out.append([word("Diablo is ready. Hellfire's four files add two dungeons and three classes.",
			"A Diablo kész. A Hellfire négy fájljával két új helyszín és három kaszt jön hozzá."), UiTheme.TEXT])
	else:
		out.append([word("Everything is in its place.", "Minden a helyén van."), UiTheme.TEXT])
	if not hellfire and _diablo_heroes():
		out.append([word("Heroes made without Hellfire are not in Hellfire's list.", "A Hellfire nélkül készült hősök a Hellfire listájában nem látszanak."), DIM])
	if _found_in != "":
		out.append([word("Found in %s", "Itt találtam: %s") % _shown_folder(_found_in), DIM])
	elif on_pc and not hellfire:
		out.append([word("They go into %s", "Ide kerülnek: %s") % _shown_folder(data_dir), DIM])
	elif not hellfire or in_options:
		var at := data_dir.find("Android/data")
		out.append([word("By cable they go into %s", "Kábellel ide másold őket: %s") % (data_dir.substr(at) if at >= 0 else data_dir), DIM])
	return out.slice(0, MOST_LINES)


func _shown_folder(folder: String) -> String:
	return folder.replace("/", "\\") if OS.has_feature("windows") else folder


func _diablo_heroes() -> bool:
	var saves := data_dir.path_join("saves")
	return DirAccess.dir_exists_absolute(saves) and Array(DirAccess.get_files_at(saves)).any(func(f): return f.begins_with("single_") and f.ends_with(".sv"))


# --- places ---

func place(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	_placed_by_hand = true
	_put(screen, px_mm, safe)


func _put(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	mm = Layout.menu(screen, px_mm, safe)["mm"]
	var room := (safe if safe.has_area() else Rect2(Vector2.ZERO, screen)).grow(-2.0 * mm)
	var high := (HEADER + MOST_LINES * LINE_MM + (GamePaths.HELLFIRE.size() + 1) * ROW + GAP * 5.0 + 2.0 * LINE_MM + BUTTON) * mm
	var box := Vector2(minf(room.size.x, WIDEST * mm), minf(room.size.y, high))
	_box = Rect2(room.get_center() - box / 2.0, box)
	_arrange()
	queue_redraw()


func _arrange() -> void:
	var buttons := [choose, play].filter(func(b): return b.visible)
	var wide: float = (_box.size.x - GAP * mm * (buttons.size() - 1)) / maxi(buttons.size(), 1)
	for i in buttons.size():
		buttons[i].put(Rect2(_box.position.x + i * (wide + GAP * mm), _box.end.y - BUTTON * mm, wide, BUTTON * mm), mm)
	var r := Layout.CLOSE_R * mm
	close.put(Rect2(_box.end.x - 2.0 * r, _box.position.y, 2.0 * r, 2.0 * r), mm)


## Where the last line of the message ends.
func text_end() -> float:
	return _files_top() + (GamePaths.HELLFIRE.size() + 1) * ROW * mm + (GAP * 2.0 + 2.0 * LINE_MM) * mm


func _files_top() -> float:
	return _box.position.y + (HEADER + GAP + MOST_LINES * LINE_MM) * mm


func _draw() -> void:
	letters = UiTheme.font()
	draw_rect(Rect2(Vector2.ZERO, size), GROUND)
	var x := _box.position.x
	var wide := _box.size.x
	write(word("Game Files", "Játékfájlok") if in_options else "DIABLO", Vector2(x, _box.position.y + HEADER / 2.0 * mm), 3.4 if in_options else 5.0, UiTheme.GOLD_ACTIVE)
	letters = _plain
	var y := _box.position.y + (HEADER + GAP + LINE_MM / 2.0) * mm
	for line in _lines():
		write(line[0], Vector2(x, y), TEXT_MM, line[1], wide)
		y += LINE_MM * mm
	var half := (wide - 2.0 * mm) / 2.0
	_draw_files("Diablo", GamePaths.NEEDED, Rect2(x, _files_top(), half, 0))
	_draw_files("Hellfire", GamePaths.HELLFIRE, Rect2(x + half + 2.0 * mm, _files_top(), half, 0))
	y = _files_top() + ((GamePaths.HELLFIRE.size() + 1) * ROW + GAP * 2.0 + LINE_MM / 2.0) * mm
	for line in message.split("\n", false).slice(-2):
		write(line, Vector2(x, y), TEXT_MM, WARN, wide)
		y += LINE_MM * mm


func _draw_files(heading: String, files: Array, at: Rect2) -> void:
	var row := ROW * mm
	var y := at.position.y + row / 2.0
	letters = UiTheme.font()
	write(heading, Vector2(at.position.x + mm, y), 2.4, UiTheme.GOLD)
	letters = _plain
	for file in files:
		y += row
		var state := state_of(file)
		var bar := Rect2(at.position.x, y - row * 0.45, at.size.x, row * 0.9)
		draw_rect(bar, FILL)
		var right := word("missing", "hiányzik")
		if state == "copying":
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * _part, bar.size.y)), Color(UiTheme.GOLD, 0.35))
			right = "%d%%" % roundi(_part * 100.0)
		elif state == "there":
			right = word("in place", "megvan")
		write(file, Vector2(bar.position.x + mm, y), 2.0, UiTheme.TEXT if state != "missing" else DIM, bar.size.x * 0.6)
		write(right, Vector2(bar.end.x - mm, y), 2.0, UiTheme.GOLD_ACTIVE if state != "missing" else DIM, bar.size.x * 0.35, HORIZONTAL_ALIGNMENT_RIGHT)
