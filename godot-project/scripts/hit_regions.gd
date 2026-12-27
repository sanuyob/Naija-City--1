extends RefCounted
class_name HitRegions
## Where on a body a bullet goes. The collision capsule is only a first filter:
## it is far wider than the head, so the shot is then tested against shapes
## that follow the character's bones.

## [region, from bone, to bone, start, end (fractions along it), radius m]
const PARTS := [
	["head", "Head", "HeadTop_End", 0.30, 0.68, 0.125],
	["body", "Hips", "Neck", 0.0, 0.92, 0.19],
	["body", "LeftArm", "LeftForeArm", 0.0, 1.0, 0.075],
	["body", "LeftForeArm", "LeftHand", 0.0, 1.0, 0.065],
	["body", "RightArm", "RightForeArm", 0.0, 1.0, 0.075],
	["body", "RightForeArm", "RightHand", 0.0, 1.0, 0.065],
	["body", "LeftUpLeg", "LeftLeg", 0.0, 1.0, 0.115],
	["body", "LeftLeg", "LeftFoot", 0.0, 1.05, 0.09],
	["body", "RightUpLeg", "RightLeg", 0.0, 1.0, 0.115],
	["body", "RightLeg", "RightFoot", 0.0, 1.05, 0.09],
]

static func _joint(skeleton: Skeleton3D, bone_name: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone_name)).origin

## The first part the segment from..to passes through: {region, point}, or {}.
static func test(visual: CharacterVisual, from: Vector3, to: Vector3) -> Dictionary:
	var along := to - from
	var length := along.length()
	if length < 0.001:
		return {}
	along /= length
	var size := visual.global_basis.get_scale().y
	var best := {}
	var nearest := INF
	for part: Array in PARTS:
		var a := _joint(visual.skeleton, part[1])
		var b := _joint(visual.skeleton, part[2])
		var radius: float = part[5] * size
		var close := Geometry3D.get_closest_points_between_segments(from, to, a.lerp(b, part[3]), a.lerp(b, part[4]))
		var miss := close[0].distance_to(close[1])
		if miss > radius:
			continue
		var at := maxf(0.0, (close[0] - from).dot(along) - sqrt(radius * radius - miss * miss))
		if at < nearest:
			nearest = at
			best = {"region": part[0], "point": from + along * at}
	return best
