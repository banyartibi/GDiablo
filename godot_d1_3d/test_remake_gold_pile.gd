extends SceneTree

# Remake gold on the floor (plan item 74): the pile builder (sizes follow the engine's three gold graphics, coins lie
# on the floor inside the footprint, the build is deterministic, the material reads the light map) and the item host
# (only gold is drawn, a reused id is rebuilt, a picked-up pile is freed). Engine-free.

const GoldPile = preload("res://scripts/remake/items/gold_pile.gd")
const ItemHost = preload("res://scripts/remake/items/item_host.gd")

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _initialize() -> void:
	# tiers from the engine's _iCurs (ICURS_GOLD_SMALL/MEDIUM/LARGE = 4/5/6)
	if GoldPile.tier_for_curs(4) != 0 or GoldPile.tier_for_curs(5) != 1 or GoldPile.tier_for_curs(6) != 2:
		_fail("curs 4/5/6 are tiers 0/1/2")
	for c in [0, 3, 7, 168, -1]:
		if GoldPile.tier_for_curs(c) != -1:
			_fail("curs %d is not gold" % c)

	var prev_count := 0
	var prev_h := 0.0
	for tier in 3:
		var xfs: Array[Transform3D] = GoldPile.coin_transforms(tier, 0)
		if xfs.size() != GoldPile.coin_count(tier):
			_fail("tier %d: %d coins, expected %d" % [tier, xfs.size(), GoldPile.coin_count(tier)])
		if xfs.size() <= prev_count:
			_fail("tier %d has no more coins than the smaller pile" % tier)
		prev_count = xfs.size()
		var r_max := GoldPile.footprint_radius(tier)
		var top := 0.0
		for xf in xfs:
			var p := xf.origin
			if p.y < -0.0001:
				_fail("tier %d: a coin under the floor (y %.3f)" % [tier, p.y])
			if Vector2(p.x, p.z).length() > r_max:
				_fail("tier %d: a coin outside the footprint (%.3f > %.3f)" % [tier, Vector2(p.x, p.z).length(), r_max])
			top = maxf(top, p.y)
		if r_max >= 0.5:
			_fail("tier %d spills out of its cell (radius %.2f)" % [tier, r_max])
		if top <= prev_h:
			_fail("tier %d is no taller than the smaller pile" % tier)
		prev_h = top
		# deterministic, and the variants differ
		var again: Array[Transform3D] = GoldPile.coin_transforms(tier, 0)
		if again != xfs:
			_fail("tier %d: the same variant built twice differs" % tier)
		if GoldPile.coin_transforms(tier, 1) == xfs:
			_fail("tier %d: variants 0 and 1 are identical" % tier)
		var mesh := GoldPile.pile_mesh(tier, 0)
		if mesh == null or mesh.get_surface_count() != 1:
			_fail("tier %d: the pile is one merged surface" % tier)
		elif GoldPile.pile_mesh(tier, 0) != mesh:
			_fail("tier %d: the mesh is cached" % tier)

	var mat := GoldPile.material()
	var img := Image.create(4, 4, false, Image.FORMAT_R8)
	GoldPile.set_light_map(ImageTexture.create_from_image(img))
	if float(mat.get_shader_parameter("light_map_mix")) != 1.0:
		_fail("the light map is on in a dungeon")
	GoldPile.set_light_map(null)
	if float(mat.get_shader_parameter("light_map_mix")) != 0.0:
		_fail("no light map (Town) turns it off")

	var h := ItemHost.new()
	root.add_child(h)
	await process_frame
	h.update([
		{"id": 1, "curs_id": 4, "tile_x": 10, "tile_y": 20},
		{"id": 2, "curs_id": 228, "tile_x": 11, "tile_y": 20},   # nobody has a model for this one: stays 2D
		{"id": 3, "curs_id": 6, "tile_x": 12, "tile_y": 20},
	])
	var ids := h.drawn_ids()
	ids.sort()
	if ids != PackedInt32Array([1, 3]):
		_fail("both piles are drawn, the unknown graphic is not: %s" % str(ids))
	var p1: Node3D = h.nodes[1]
	if p1.position != Vector3(10.5, 0.0, 20.5):
		_fail("a pile stands on its cell centre: %s" % str(p1.position))
	h.update([{"id": 1, "curs_id": 4, "tile_x": 10, "tile_y": 20}, {"id": 3, "curs_id": 6, "tile_x": 12, "tile_y": 20}])
	if h.nodes[1] != p1:
		_fail("an unchanged pile keeps its node")
	h.update([{"id": 1, "curs_id": 6, "tile_x": 10, "tile_y": 20}])
	if h.nodes[1] == p1 or int(h.nodes[1].get_node("Body").get_meta(&"gold_tier")) != 2:
		_fail("a reused id as a larger pile is rebuilt")
	if h.nodes.has(3):
		_fail("a picked-up pile is freed")
	h.update([])
	if h.drawn_ids().size() != 0:
		_fail("an empty list draws nothing")
	h.clear()

	print("test_remake_gold_pile: " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
