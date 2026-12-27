extends Node
class_name Ragdoll
## Skeletal physics for one Ara character: PhysicalBone3D bodies jointed with
## anatomical limits (Jolt). Built the first time it is needed, so characters
## that are never knocked down cost nothing.
##
## The models are scaled to their height, which physics bodies cannot be, so the
## skeleton is posed from the bodies here (PoseDriver) instead of by Godot's
## simulator.

const LAYER := 32  # physics layer 6
## Only the world and vehicles: bones never push fighters or block bullets.
const MASK := Projectile.WORLD | Projectile.CAR

## bone: [far end, radius m, mass kg, joint, a, b]
## cone: a = swing degrees, b = twist degrees. hinge: a..b = flexion degrees
## measured from a straight limb.
const PARTS := {
	"Hips": ["Spine1", 0.13, 12.0, "", 0, 0],
	"Spine": ["Spine2", 0.12, 9.0, "cone", 20, 15],
	"Spine2": ["Neck", 0.14, 14.0, "cone", 20, 15],
	"Head": ["HeadTop_End", 0.10, 5.0, "cone", 40, 35],
	"LeftArm": ["LeftForeArm", 0.05, 2.4, "cone", 75, 45],
	"LeftForeArm": ["LeftHandMiddle1", 0.04, 1.8, "hinge", 0, 135],
	"RightArm": ["RightForeArm", 0.05, 2.4, "cone", 75, 45],
	"RightForeArm": ["RightHandMiddle1", 0.04, 1.8, "hinge", 0, 135],
	"LeftUpLeg": ["LeftLeg", 0.08, 8.0, "cone", 55, 20],
	"LeftLeg": ["LeftFoot", 0.06, 4.0, "hinge", 0, 140],
	"LeftFoot": ["LeftToeBase", 0.045, 1.2, "cone", 20, 10],
	"RightUpLeg": ["RightLeg", 0.08, 8.0, "cone", 55, 20],
	"RightLeg": ["RightFoot", 0.06, 4.0, "hinge", 0, 140],
	"RightFoot": ["RightToeBase", 0.045, 1.2, "cone", 20, 10],
}
## What goes loose for a heavy blow that does not floor. Not the arms: they are
## usually holding a weapon, outside the joint limits, and would be flung.
const UPPER := ["Spine", "Spine2", "Head"]

## Writes the body transforms, or a frozen snapshot of them, onto the skeleton.
class PoseDriver extends SkeletonModifier3D:
	var ragdoll: Ragdoll
	## Local poses held after the simulation stops, blended out by weight.
	var held := {}
	var weight := 0.0

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		if ragdoll.active:
			var poses := ragdoll.live_poses()
			for bone: int in poses:
				skeleton.set_bone_pose(bone, poses[bone])
		elif weight > 0.0:
			for bone: int in held:
				var pose: Transform3D = held[bone]
				if weight < 1.0:
					pose = skeleton.get_bone_pose(bone).interpolate_with(pose, weight)
				skeleton.set_bone_pose(bone, pose)

var skeleton: Skeleton3D
var owner_body: CollisionObject3D
var bones := {}  # name -> PhysicalBone3D
var active := false
## True while only the upper body is loose, for a heavy but not flooring blow.
var partial := false
## Seconds since the simulation started.
var age := 0.0

var _simulator: PhysicalBoneSimulator3D
var _driver: PoseDriver
var _impulses: Array = []
var _velocity := Vector3.ZERO
var _calm := 0.0
var _blend_rate := 0.0

func setup(rig: Skeleton3D, body: CollisionObject3D) -> void:
	skeleton = rig
	owner_body = body
	_driver = PoseDriver.new()
	_driver.ragdoll = self

func _scale() -> float:
	return skeleton.global_basis.get_scale().y

func _build() -> void:
	# Joints remember the pose they were made in, so make them in the rest pose:
	# the limits are then anatomical, whatever the fighter was doing.
	var saved: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		saved.append(skeleton.get_bone_pose(i))
		skeleton.reset_bone_pose(i)
	_simulator = PhysicalBoneSimulator3D.new()
	skeleton.add_child(_simulator)
	_simulator.influence = 0.0
	var s := _scale()
	for bone_name: String in PARTS:
		var part: Array = PARTS[bone_name]
		var index := skeleton.find_bone(bone_name)
		var rest := skeleton.get_bone_global_rest(index)
		var far := skeleton.get_bone_global_rest(skeleton.find_bone(part[0])).origin
		var along := (far - rest.origin)
		var length := along.length() * s
		var up := along.normalized()
		var side := Vector3.RIGHT.slide(up).normalized()
		var shape_basis := Basis(side, up, side.cross(up))
		var local := rest.basis.orthonormalized().inverse()
		var bone := PhysicalBone3D.new()
		bone.name = bone_name
		bone.bone_name = bone_name
		bone.body_offset = Transform3D(local * shape_basis, local * (along * 0.5))
		bone.mass = part[2]
		bone.friction = 0.9
		bone.bounce = 0.0
		bone.linear_damp_mode = PhysicalBone3D.DAMP_MODE_REPLACE
		bone.linear_damp = 0.15
		bone.angular_damp_mode = PhysicalBone3D.DAMP_MODE_REPLACE
		bone.angular_damp = 4.0
		bone.collision_layer = LAYER
		bone.collision_mask = MASK
		var collider := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = part[1]
		capsule.height = maxf(length, float(part[1]) * 2.0)
		collider.shape = capsule
		bone.add_child(collider)
		_simulator.add_child(bone)
		bones[bone_name] = bone
		# The joint sits at the near end of the bone.
		var at := Vector3(0, -length * 0.5, 0)
		match part[3]:
			"cone":
				# A cone twist joint twists about its X axis: along the limb.
				bone.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
				bone.joint_offset = Transform3D(Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT), at)
				bone.set("joint_constraints/swing_span", float(part[4]))
				bone.set("joint_constraints/twist_span", float(part[5]))
			"hinge":
				# A hinge turns about its Z axis: across the body.
				bone.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
				bone.joint_offset = Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), at)
				# Elbows fold forwards, knees backwards; the rest pose is
				# already a little bent, which the limits allow for.
				var parent := skeleton.get_bone_parent(index)
				var above := rest.origin - skeleton.get_bone_global_rest(parent).origin
				var bent := rad_to_deg(above.angle_to(along))
				var low: float = float(part[4]) - bent
				var high: float = float(part[5]) - bent
				if not bone_name.ends_with("ForeArm"):
					var swap := low
					low = -high
					high = -swap
				bone.set("joint_constraints/angular_limit_enabled", true)
				bone.set("joint_constraints/angular_limit_lower", low)
				bone.set("joint_constraints/angular_limit_upper", high)
	_simulator.physical_bones_add_collision_exception(owner_body.get_rid())
	for i in skeleton.get_bone_count():
		skeleton.set_bone_pose(i, saved[i])
	# The driver must run after the simulator.
	skeleton.add_child(_driver)

## Lets the body go. impulses: [[bone name, world impulse in N s], ...]
func start(impulses: Array, velocity := Vector3.ZERO, upper_only := false) -> void:
	if _simulator == null:
		_build()
	if active:
		_impulses = impulses
		return
	partial = upper_only
	_impulses = impulses
	_velocity = velocity
	_driver.weight = 0.0
	_blend_rate = 0.0
	age = 0.0
	_calm = 0.0
	active = true
	# For a jolt the whole body is simulated too, weightless and with the hips
	# held, and only the torso is shown. (Loosening just the torso from a fixed
	# hips body makes the solver fling it.)
	for bone: PhysicalBone3D in bones.values():
		bone.gravity_scale = 0.0 if upper_only else 1.0
		bone.collision_mask = 0 if upper_only else MASK
	_simulator.physical_bones_start_simulation()

func _physics_process(delta: float) -> void:
	if _blend_rate > 0.0:
		_driver.weight = maxf(0.0, _driver.weight - delta * _blend_rate)
		if _driver.weight == 0.0:
			_blend_rate = 0.0
	if not active:
		return
	age += delta
	if _velocity != Vector3.ZERO:
		for bone: PhysicalBone3D in bones.values():
			bone.linear_velocity = _velocity
		_velocity = Vector3.ZERO
	for impulse: Array in _impulses:
		bones[impulse[0]].apply_central_impulse(impulse[1])
	_impulses = []
	if partial:
		bones.Hips.linear_velocity = Vector3.ZERO
		bones.Hips.angular_velocity = Vector3.ZERO
	var moving := 0.0
	for bone_name: String in ["Hips", "Spine2", "Head"]:
		moving = maxf(moving, bones[bone_name].linear_velocity.length())
	_calm = _calm + delta if moving < 0.35 else 0.0

## Lying still long enough to get up from.
func settled() -> bool:
	return active and age > 0.7 and _calm > 0.25

func grounded() -> bool:
	var hips: PhysicalBone3D = bones.Hips
	var query := PhysicsRayQueryParameters3D.create(hips.global_position, hips.global_position + Vector3.DOWN * 0.7, MASK)
	return not skeleton.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

## World transform of a simulated bone (rotation and position, no scale).
func bone_world(bone_name: String) -> Transform3D:
	var bone: PhysicalBone3D = bones[bone_name]
	var offset := bone.body_offset
	var turn := bone.global_basis.orthonormalized() * offset.basis.inverse()
	return Transform3D(turn, bone.global_position - turn * (offset.origin * _scale()))

func hips_position() -> Vector3:
	return bones.Hips.global_position if active else skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin

## True when the chest looks at the sky.
func face_up() -> bool:
	var index := skeleton.find_bone("Spine2")
	var turn := bone_world("Spine2").basis * skeleton.get_bone_global_rest(index).basis.orthonormalized().inverse()
	return (turn * Vector3.BACK).y > 0.0

## Flat direction from the hips towards the head.
func head_direction() -> Vector3:
	var to := bone_world("Head").origin - bone_world("Hips").origin
	return Vector3(to.x, 0.0, to.z).normalized()

## Local bone poses that reproduce the bodies on the skeleton.
func live_poses() -> Dictionary:
	var out := {}
	var globals := {}
	var into := skeleton.global_transform.affine_inverse()
	var unturn := skeleton.global_basis.orthonormalized().inverse()
	# Bones come in parent-first order.
	for i in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(i)
		var above: Transform3D = globals.get(parent, Transform3D())
		var bone_name := skeleton.get_bone_name(i)
		if bones.has(bone_name) and (not partial or UPPER.has(bone_name)):
			var world := bone_world(bone_name)
			if partial:
				# Bent relative to the hips body, laid on the animated hips.
				var hips := skeleton.find_bone("Hips")
				var animated := skeleton.global_basis.orthonormalized() * skeleton.get_bone_global_pose(hips).basis.orthonormalized()
				var rest := skeleton.get_bone_global_rest(hips).basis.orthonormalized()
				var own := skeleton.get_bone_global_rest(i).basis.orthonormalized()
				var bend := (bone_world("Hips").basis * rest.inverse()).inverse() * world.basis * own.inverse()
				world.basis = animated * rest.inverse() * bend * own
			var here := Transform3D(unturn * world.basis, into * world.origin)
			# Keep the joint where the skeleton has it unless this is the root
			# of the loose part, so limbs never stretch.
			if bone_name != "Hips" and parent >= 0:
				here.origin = above * skeleton.get_bone_rest(i).origin
			globals[i] = here
			out[i] = above.affine_inverse() * here
		else:
			var local := skeleton.get_bone_pose(i)
			globals[i] = above * local
	return out

## Stops simulating and holds the pose the body is in now.
func freeze() -> void:
	if not active:
		return
	_driver.held = live_poses()
	_driver.weight = 1.0
	active = false
	_simulator.physical_bones_stop_simulation()

## Holds the current pose relative to a character node that is about to move,
## then keeps it in the same place in the world. Call with the move to make.
func freeze_and_move(move: Callable) -> void:
	var hips := skeleton.find_bone("Hips")
	var poses := live_poses()
	var parent := skeleton.get_bone_parent(hips)
	var chain := skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D()
	var world: Transform3D = skeleton.global_transform * chain * poses[hips]
	active = false
	_simulator.physical_bones_stop_simulation()
	move.call()
	poses[hips] = chain.affine_inverse() * skeleton.global_transform.affine_inverse() * world
	_driver.held = poses
	_driver.weight = 1.0

## Eases from the held pose back into whatever is animating.
func blend_out(seconds: float) -> void:
	_blend_rate = 1.0 / maxf(seconds, 0.01)

func clear() -> void:
	if active:
		active = false
		_simulator.physical_bones_stop_simulation()
	_driver.weight = 0.0
	_blend_rate = 0.0
