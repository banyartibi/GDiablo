extends SceneTree

# Remake Town debug: run classify() + place_landmarks() on scratch/remake_town/town_inputs.json (written by the
# Town capture) with the Town NPC cells of a standard save, and print every house with its owner, door and the
# "low" flag. Usage: godot4 --headless --path godot_d1_3d -s ../tools/remake_town_houses.gd -- <json> [x0 y0 x1 y1]

const RemakeTownLayout = preload("res://scripts/remake/town/town_layout.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var area := Rect2i(0, 0, 112, 112)
	if args.size() >= 5:
		area = Rect2i(int(args[1]), int(args[2]), int(args[3]) - int(args[1]) + 1, int(args[4]) - int(args[2]) + 1)
	var grid := PackedInt32Array(d.grid)
	var solid := PackedByteArray(d.solid)
	var stats := {}
	for k in d.stats:
		var s: Dictionary = d.stats[k]
		stats[int(k)] = {"tall": s.tall, "floor_color": Color(s.floor[0], s.floor[1], s.floor[2]),
			"top_color": Color(s.top[0], s.top[1], s.top[2]), "green": s.green}
	var towners := [
		{"name": "Griswold the Blacksmith", "cell": Vector2i(62, 63)}, {"name": "Pepin the Healer", "cell": Vector2i(55, 79)},
		{"name": "Ogden the Tavern owner", "cell": Vector2i(55, 62)}, {"name": "Cain the Elder", "cell": Vector2i(62, 71)},
		{"name": "Farnham the Drunk", "cell": Vector2i(71, 84)}, {"name": "Adria the Witch", "cell": Vector2i(80, 20)},
		{"name": "Gillian the Barmaid", "cell": Vector2i(43, 66)}, {"name": "Wirt the Peg-legged boy", "cell": Vector2i(11, 53)}]
	var lay := RemakeTownLayout.place_landmarks(RemakeTownLayout.classify(grid, solid, stats), solid, towners)
	for i in lay.houses.size():
		var r: Rect2i = lay.houses[i]
		if r.intersects(area):
			print("house %s  %s" % [str(r), str(lay.house_info[i])])
	print("forecourts %s" % str(lay.get("forecourts", [])))
	quit(0)
