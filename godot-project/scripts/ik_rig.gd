extends RefCounted
class_name IKRig
## Inverse kinematics on top of the animation, with Godot 4.8's TwoBoneIK3D:
## each foot finds the ground under it, and the free hand holds the carbine.
##
## Modifiers run in child order: Before reads the animated pose and places the
## targets, the three TwoBoneIK3D solve, After turns feet and hand back.

## Characters farther than this from the camera skip it.
const RANGE := 22.0
## Nearer on low graphics, for weak phones. The player is always close enough.
const LOW_RANGE := 12.0
## How far a foot may be raised or lowered to meet the ground.
const REACH := 0.4
## Where the free hand holds, in the carbine's own space: as far along the
## handguard as the arm reaches.
const FOREGRIP := Vector3(0.0, 0.03, 0.27)
const NEAREST := 0.17
## A hand farther than this from the foregrip is doing something else.
const LET_GO := 0.3
const LEGS := [["LeftUpLeg", "LeftLeg", "LeftFoot"], ["RightUpLeg", "RightLeg", "RightFoot"]]
const ARM := ["LeftArm", "LeftForeArm", "LeftHand"]

class Stage extends SkeletonModifier3D:
	var work: Callable

	func _process_modification_with_delta(delta: float) -> void:
		work.call(delta)

var visual: CharacterVisual
var skeleton: Skeleton3D
var body: CharacterBody3D
## How much the feet and the hand are being corrected, 0 to 1.
var feet := 0.0
var hand := 0.0
## Off shows the bare animation.
var enabled := true

var _solvers: Array[TwoBoneIK3D] = []
var _targets: Array[Node3D] = []
var _poles: Array[Node3D] = []
## Smoothed height of the ground under each foot, above the body's own ground.
var _lift := [0.0, 0.0]
var _normal := [Vector3.UP, Vector3.UP]
## Turns the two feet and the hand keep, whatever the limb above does.
var _turns: Array[Basis] = [Basis(), Basis(), Basis()]

func setup(owner_visual: CharacterVisual) -> void:
	visual = owner_visual
	skeleton = visual.skeleton
	body = visual.get_parent() as CharacterBody3D
	_stage(_before)
	for chain: Array in LEGS + [ARM]:
		var target := Node3D.new()
		var pole := Node3D.new()
		var solver := TwoBoneIK3D.new()
		for node: Node3D in [target, pole]:
			node.top_level = true
			skeleton.add_child(node)
		skeleton.add_child(solver)
		solver.setting_count = 1
		solver.set_root_bone_name(0, chain[0])
		solver.set_middle_bone_name(0, chain[1])
		solver.set_end_bone_name(0, chain[2])
		solver.set_target_node(0, solver.get_path_to(target))
		solver.set_pole_node(0, solver.get_path_to(pole))
		solver.influence = 0.0
		_solvers.append(solver)
		_targets.append(target)
		_poles.append(pole)
	_stage(_after)

func _stage(work: Callable) -> void:
	var stage := Stage.new()
	stage.work = work
	skeleton.add_child(stage)

func _world(bone: int) -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone)

## Is the character in a state where the animation may be corrected at all.
func _usable() -> bool:
	if not enabled or body == null or visual.is_dead or visual.posing != "" or visual.ragdoll.active:
		return false
	var camera := skeleton.get_viewport().get_camera_3d()
	return camera == null or camera.global_position.distance_to(body.global_position) < (LOW_RANGE if Quality.low else RANGE)

## Aims one limb at a point, bending the way the animation already bends it.
func _reach(limb: int, chain: Array, to: Vector3, forward: Vector3) -> void:
	var root := _world(skeleton.find_bone(chain[0])).origin
	var middle := _world(skeleton.find_bone(chain[1])).origin
	var end := _world(skeleton.find_bone(chain[2]))
	var out := middle - (root + end.origin) / 2.0
	_targets[limb].global_position = to
	_poles[limb].global_position = middle + (out + forward * 0.15).normalized() * 0.6
	_turns[limb] = end.basis.orthonormalized()

func _before(delta: float) -> void:
	var usable := _usable()
	var speed := Vector2(body.velocity.x, body.velocity.z).length() if body != null else 0.0
	var planted := usable and speed < 5.0 and (body.is_on_floor() or not body.is_physics_processing())
	feet = move_toward(feet, 1.0 if planted else 0.0, delta * 5.0)
	if feet > 0.0:
		_place_feet(delta)
	var held := usable and visual.gun.visible
	if held:
		var carbine := visual.gun_pose()
		var grip := carbine * FOREGRIP
		var palm := _world(skeleton.find_bone("LeftHandMiddle1")).origin
		held = palm.distance_to(grip) < LET_GO
		if held:
			var wrist := _world(skeleton.find_bone("LeftHand")).origin
			var shoulder := _world(skeleton.find_bone(ARM[0])).origin
			var elbow := _world(skeleton.find_bone(ARM[1])).origin
			var length := 0.98 * (shoulder.distance_to(elbow) + elbow.distance_to(wrist))
			var z := FOREGRIP.z
			while z > NEAREST and shoulder.distance_to(grip - (palm - wrist)) > length:
				z -= 0.02
				grip = carbine * Vector3(FOREGRIP.x, FOREGRIP.y, z)
			# The elbow hangs: bias its pole downwards.
			_reach(2, ARM, grip - (palm - wrist), Vector3.DOWN)
	hand = move_toward(hand, 1.0 if held else 0.0, delta * 6.0)
	_solvers[0].influence = feet
	_solvers[1].influence = feet
	_solvers[2].influence = hand

func _place_feet(delta: float) -> void:
	var ground := body.global_position.y
	var space := body.get_world_3d().direct_space_state
	var bones: Array[int] = []
	var at: Array[Vector3] = []
	for i in 2:
		bones.append(skeleton.find_bone(LEGS[i][2]))
		at.append(_world(bones[i]).origin)
		var query := PhysicsRayQueryParameters3D.create(
				Vector3(at[i].x, ground + REACH + 0.1, at[i].z),
				Vector3(at[i].x, ground - REACH - 0.1, at[i].z), Projectile.WORLD)
		var hit := space.intersect_ray(query)
		var lift := 0.0
		var normal := Vector3.UP
		# Nothing within reach is a drop: leave the foot where the clip has it.
		if not hit.is_empty() and hit.normal.y > 0.7:
			lift = clampf(hit.position.y - ground, -REACH, REACH)
			normal = hit.normal
		_lift[i] = move_toward(_lift[i], lift, delta * 2.5)
		_normal[i] = _normal[i].lerp(normal, minf(1.0, delta * 12.0)).normalized()
	var targets := [at[0] + Vector3.UP * _lift[0], at[1] + Vector3.UP * _lift[1]]
	# The hips come down so that the lower foot can reach.
	var drop := minf(0.0, minf(_lift[0], _lift[1])) * feet
	var forward := -body.global_basis.z
	if drop < 0.0:
		var hips := skeleton.find_bone("Hips")
		var parent := skeleton.get_bone_parent(hips)
		var frame := skeleton.global_transform
		if parent >= 0:
			frame *= skeleton.get_bone_global_pose(parent)
		skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips)
				+ frame.basis.inverse() * Vector3(0.0, drop, 0.0))
	for i in 2:
		_reach(i, LEGS[i], targets[i], forward)

func _set_turn(bone: int, world: Basis) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var above := _world(parent).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (above.inverse() * world).get_rotation_quaternion())

func _after(_delta: float) -> void:
	if feet > 0.0:
		for i in 2:
			var tilt := Quaternion(Vector3.UP, _normal[i])
			var turn := Basis(Quaternion.IDENTITY.slerp(tilt, feet)) * _turns[i]
			_set_turn(skeleton.find_bone(LEGS[i][2]), turn)
	if hand > 0.0:
		var bone := skeleton.find_bone(ARM[2])
		var now := _world(bone).basis.orthonormalized()
		_set_turn(bone, Basis(now.get_rotation_quaternion().slerp(_turns[2].get_rotation_quaternion(), hand)))
