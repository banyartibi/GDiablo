class_name RemakeObjectData
extends Resource

# One baked Definitive level object (assets/objects/<id>.res; tools/figures/thing.py bakes it, pack_figures.gd packs it).

@export var parts: Array[Dictionary] = []    # {"name", "mesh": ArrayMesh, "only": PackedInt32Array of states (empty = all), "poses": Array[Transform3D] per state (empty = still)}
@export var flames: Array[Dictionary] = []   # {"at": Vector3, "size": Vector2, "light": float, "only": PackedInt32Array, "wind", "heat": float}
@export var states: int = 1
@export var meta: Dictionary = {}            # "spin": free to stand at any angle; "triangles", "limit"
