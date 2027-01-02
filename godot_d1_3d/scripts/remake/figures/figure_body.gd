class_name DefinitiveFigureBody
extends Node3D

# A baked figure in the scene: its skeleton and one skinned mesh. It has the calls of the old rigs (apply_pose,
# set_facing, attachment, skeleton), so RemakeAnimator's poses and the hosts drive it alike. Facing -Z at rest, right +X.

const ROOT_KEY := "_root"   # pose key: the first body bone's offset from its rest
const MOVER := 1            # that bone

const QualityLevel = preload("res://scripts/platform/quality_level.gd")
const FigureStore = preload("res://scripts/remake/figures/figure_store.gd")  # not "Store": RemakeCharacter already names its own

var data: DefinitiveFigureData
var skeleton: Skeleton3D
var mesh: MeshInstance3D
var _names := PackedStringArray()
var _kept := RID()          # a shared skeleton the mesh stands on instead of its own (figure_poses.gd)


func _init(d: DefinitiveFigureData, material: Material = null) -> void:
	name = "DefinitiveFigure"
	data = d
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton"
	add_child(skeleton)
	for i in d.bones.size():
		skeleton.add_bone(d.bones[i])
		var p := d.parents[i]
		if p >= 0:
			skeleton.set_bone_parent(i, p)
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, d.rests[i] - (d.rests[p] if p >= 0 else Vector3.ZERO)))
	skeleton.reset_bone_poses()
	_names = d.bones
	mesh = MeshInstance3D.new()
	mesh.name = "Body"
	mesh.layers |= QualityLevel.FIGURES
	skeleton.add_child(mesh)
	show_mesh(d, material)


## Another body on the same skeleton (a hero's armour tiers share one).
func show_mesh(d: DefinitiveFigureData, material: Material) -> void:
	if material is ShaderMaterial:   # the armour maps are per tier; rebind them with the mesh (figure_store.apply_pbr)
		FigureStore.apply_pbr(material as ShaderMaterial, d)
	mesh.mesh = d.mesh
	mesh.skin = d.skin
	mesh.skeleton = NodePath("..")
	mesh.material_override = material


func rest_position(bone: String) -> Vector3:
	var i := data.bones.find(bone)
	return data.rests[i] if i >= 0 else Vector3.ZERO


func has_bone(bone: String) -> bool:
	return data.bones.has(bone)


func attachment(bone: String) -> BoneAttachment3D:
	var node_name := "Att_" + bone.replace(".", "_")
	var existing := skeleton.get_node_or_null(node_name) as BoneAttachment3D
	if existing != null:
		return existing
	var att := BoneAttachment3D.new()
	att.name = node_name
	att.bone_name = bone
	att.transform = Transform3D(Basis.IDENTITY, rest_position(bone))
	skeleton.add_child(att)
	return att


## On its own skeleton.
func apply_pose(pose: Dictionary) -> void:
	if _kept.is_valid():
		_kept = RID()
		RenderingServer.instance_attach_skeleton(mesh.get_instance(), mesh.get_skin_reference().get_skeleton())
	for i in _names.size():
		skeleton.set_bone_pose_rotation(i, pose.get(_names[i], Quaternion.IDENTITY))
	skeleton.set_bone_pose_position(MOVER, skeleton.get_bone_rest(MOVER).origin + (pose.get(ROOT_KEY, Vector3.ZERO) as Vector3))


## On a skeleton that stands ready; its own keeps the pose it had, so posed() and attachment() do not follow.
func stand_on(kept: RID) -> void:
	if kept != _kept:
		_kept = kept
		RenderingServer.instance_attach_skeleton(mesh.get_instance(), kept)


func set_facing(angle_rad: float) -> void:
	if angle_rad != rotation.y:
		rotation = Vector3(0.0, angle_rad, 0.0)


## Every bone's transform in the figure's space for the pose set now; the skeleton itself works it out only once per frame.
func posed() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in _names.size():
		var local := Transform3D(Basis(skeleton.get_bone_pose_rotation(i)), skeleton.get_bone_pose_position(i))
		var p := data.parents[i]
		out.append(out[p] * local if p >= 0 else local)
	return out
