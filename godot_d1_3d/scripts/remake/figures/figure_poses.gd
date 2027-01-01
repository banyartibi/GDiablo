class_name DefinitiveFigurePoses
extends RefCounted

# The poses of a crowd, each worked out once and shared (plan item 99). A monster in the middle of a movement stands as
# every other of its kind at that moment of it, so its mesh is given a skeleton that already stands so. Until 2026-12-24
# every monster turned each of its bones itself in every frame: 30 us each on the PC, a third of a phone's frame for a
# crowd. Between two movements a figure still blends on its own skeleton (DefinitiveFigureBody.apply_pose()).

const Animator = preload("res://scripts/remake/character/remake_animator.gd")

const RATE := 60.0              # poses per second of a movement
const REST_RATE := 30.0         # standing is slow
const FEWEST := 12
const MOST := 160

var made := 0                   # how many were worked out
var _kept := {}                 # DefinitiveFigureData -> {action: [RID or null, ...]}


## The skeleton of `data` at time t (0..1, looped or held as the table says) of the movement `action`.
func at(data: DefinitiveFigureData, action: String, table: Dictionary, t: float) -> RID:
	var moves: Dictionary = _kept.get_or_add(data, {})
	if not moves.has(action):
		var row := []
		row.resize(steps_of(action, table) + 1)
		moves[action] = row
	var kept: Array = moves[action]
	var last := kept.size() - 1
	var i := roundi(fposmod(t, 1.0) * last) % last if table.get("loop", false) else roundi(clampf(t, 0.0, 1.0) * last)
	if kept[i] == null:
		made += 1
		kept[i] = _make(data, Animator.sample(table, float(i) / last))
	return kept[i]


static func steps_of(action: String, table: Dictionary) -> int:
	var length: float = table.get("length_key", Animator.DEFAULT_LENGTH)
	return clampi(roundi(length * (REST_RATE if action == "STAND" else RATE)), FEWEST, MOST)


## Every bone's transform as the video card wants it, one for each bind of the skin.
static func bones_of(data: DefinitiveFigureData, pose: Dictionary) -> Array[Transform3D]:
	var stands: Array[Transform3D] = []
	for i in data.bones.size():
		var p := data.parents[i]
		var local := Transform3D(Basis(pose.get(data.bones[i], Quaternion.IDENTITY) as Quaternion), data.rests[i] - (data.rests[p] if p >= 0 else Vector3.ZERO))
		if i == DefinitiveFigureBody.MOVER:
			local.origin += pose.get(Animator.ROOT_KEY, Vector3.ZERO) as Vector3
		stands.append(stands[p] * local if p >= 0 else local)
	var out: Array[Transform3D] = []
	for b in data.skin.get_bind_count():
		out.append(stands[data.skin.get_bind_bone(b)] * data.skin.get_bind_pose(b))
	return out


static func _make(data: DefinitiveFigureData, pose: Dictionary) -> RID:
	var bones := bones_of(data, pose)
	var s := RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(s, bones.size())
	for i in bones.size():
		RenderingServer.skeleton_bone_set_transform(s, i, bones[i])
	return s


## A figure still on one of them loses its skeleton: only for figures that go as well.
func clear() -> void:
	_free_all(_kept)
	_kept.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_all(_kept)           # static: a RefCounted on its way out can no longer be called


static func _free_all(all: Dictionary) -> void:
	for moves: Dictionary in all.values():
		for kept: Array in moves.values():
			for s: Variant in kept:
				if s != null:
					RenderingServer.free_rid(s)
