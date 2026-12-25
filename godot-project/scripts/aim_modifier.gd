extends SkeletonModifier3D
class_name AimModifier
## Twists the spine after animation, so the torso and weapon can aim while the
## legs keep running in the direction of travel.

const SPINE := ["DEF-spine.001", "DEF-spine.002", "DEF-spine.003"]
const ARA_SPINE := ["Spine", "Spine1", "Spine2"]

var yaw: float = 0.0
var pitch: float = 0.0

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var bone_names := SPINE if skeleton.find_bone(SPINE[0]) >= 0 else ARA_SPINE
	var step := Basis(Vector3.UP, yaw / bone_names.size()) * Basis(Vector3.RIGHT, -pitch / bone_names.size())
	for bone_name in bone_names:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var parent_index := skeleton.get_bone_parent(bone)
		if parent_index < 0:
			continue
		var target := step * skeleton.get_bone_global_pose(bone).basis
		var parent := skeleton.get_bone_global_pose(parent_index).basis
		skeleton.set_bone_pose_rotation(bone, (parent.inverse() * target).orthonormalized().get_rotation_quaternion())
