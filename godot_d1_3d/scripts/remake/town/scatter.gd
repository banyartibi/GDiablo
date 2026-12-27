extends RefCounted

# Many copies of one mesh over the Town (tufts, pebbles, boulders) as MultiMeshes of one square of the map each. A
# MultiMesh is drawn whole or not at all: one for the whole Town drew 1.9 million triangles in every frame, nearly all of
# them off the screen (item 88, stage 5: 47 of a Mali-G57's 78 ms).

const PIECE := 14   # cells

# places: Transform3D, or [Transform3D, tint 0..1] for a shader that reads INSTANCE_CUSTOM.x
static func build(root: Node3D, nm: String, mesh: Mesh, mat: Material, places: Array, shadows: bool) -> void:
	var by := pieces(places)
	for piece: Vector2i in by:
		var list: Array = by[piece]
		var tinted: bool = list[0] is Array
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = tinted
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0] if tinted else list[i])
			if tinted:
				mm.set_instance_custom_data(i, Color(list[i][1], 0, 0, 0))
		var mi := MultiMeshInstance3D.new()
		mi.name = "%s_at_%d_%d" % [nm, piece.x, piece.y]
		mi.multimesh = mm
		mi.material_override = mat
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

# Vector2i(square of the map) -> the places in it, in their order
static func pieces(places: Array, size := PIECE) -> Dictionary:
	var out := {}
	for e in places:
		var o: Vector3 = (e[0] if e is Array else e).origin
		var at := Vector2i(floori(o.x / size), floori(o.z / size))
		if not out.has(at):
			out[at] = []
		out[at].append(e)
	return out
