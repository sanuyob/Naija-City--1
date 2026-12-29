extends RefCounted
class_name IKRig
## Contact-aware inverse kinematics on top of the animation, with Godot 4.8's
## TwoBoneIK3D. Feet meet the ground or a wall, hands meet the carbine, a ledge
## or an opponent, and the head turns to what it is watching. Every contact
## point comes from a ray against the real geometry or from the other body.
##
## Modifiers run in child order: Before reads the animated pose and places the
## targets, the TwoBoneIK3D solve, After turns feet and hands back.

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
const RIGHT_ARM := ["RightArm", "RightForeArm", "RightHand"]
## The clips in which the hands belong on a ledge or the top of an obstacle.
const HANGING := ["Hang", "Shimmy_L", "Shimmy_R", "Ledge_Grab", "Lower", "Pull_Up",
		"ClimbUp_1m", "ClimbUp_2m",
		"PK_Muscle_Up", "PK_Wall_Climb_Run", "PK_Wall_Pop_Up"]
## Those in which the body hangs from the hands, so it moves to keep them there.
const DANGLING := ["Hang", "Shimmy_L", "Shimmy_R", "Ledge_Grab", "Lower"]
const WALL_RUNS := ["WallRun_L_Loop", "WallRun_R_Loop"]
const BLOCK := "Punch_Enter"
## A hand left this far behind along a ledge is lifted and placed again.
const STRIDE := 0.16
const STEP_TIME := 0.2
## How far the head turns from the chest, and how much of it the neck takes.
const HEAD_YAW := 1.22
const HEAD_PITCH := 0.6
const NECK_SHARE := 0.4
## Something farther round than this is behind: look ahead instead.
const BEHIND := 2.1

class Stage extends SkeletonModifier3D:
	var work: Callable

	func _process_modification_with_delta(delta: float) -> void:
		work.call(delta)

## What one limb is asked to do this frame.
class Goal:
	var weight := 0.0
	var at := Vector3.ZERO
	## Which way the elbow or knee is biased.
	var bend := Vector3.DOWN
	## World turn the hand or foot should end with.
	var turn := Basis()

var visual: CharacterVisual
var skeleton: Skeleton3D
var body: CharacterBody3D
## Off shows the bare animation.
var enabled := true
## What the head watches, in the world. INF for nothing.
var look_point := Vector3.INF
## How much each thing is in force, 0 to 1.
var feet := 0.0
var hand := 0.0
var climb := 0.0
var wall := 0.0
var strike_weight := 0.0
var look := 0.0
## Per limb: left leg, right leg, left arm, right arm.
var goals: Array[Goal] = [Goal.new(), Goal.new(), Goal.new(), Goal.new()]

var _ledge_point := Vector3.ZERO
var _ledge_into := Vector3.FORWARD
var _ledge_want := 0.0
## Hands set down on a spot, one by one: where, which way the fingers go, how
## firmly, and how long since it was last asked for.
var _set_at := [Vector3.ZERO, Vector3.ZERO]
var _set_way := [Vector3.FORWARD, Vector3.FORWARD]
var _set_want := [0.0, 0.0]
var _set_time := [0.0, 0.0]
## Each of these counts down unless it is reported again.
var _ledge_time := 0.0
var _wall_time := 0.0
var _strike_time := 0.0
var _wall_into := Vector3.FORWARD
var _strike_point := Vector3.ZERO
var _strike_want := 0.0
var _angle := Vector2.ZERO
## Facing still to be turned through, after the body snapped round.
var _turn := 0.0
## Where each hand is planted on a ledge, and the hand-over-hand in progress.
var _plant := [Vector3.INF, Vector3.INF]
var _from := [Vector3.ZERO, Vector3.ZERO]
var _step := [1.0, 1.0]
var _was_at := Vector3.ZERO

var _solvers: Array[TwoBoneIK3D] = []
var _targets: Array[Node3D] = []
var _poles: Array[Node3D] = []
var _weights := [0.0, 0.0, 0.0, 0.0]
## Targets as last asked, in the body's space, so that a fading limb goes along.
var _last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
## Smoothed height of the ground under each foot, above the body's own ground.
var _lift := [0.0, 0.0]
var _normal := [Vector3.UP, Vector3.UP]
## Where each foot stands while the body does.
var _stand := [Vector3.INF, Vector3.INF]

func setup(owner_visual: CharacterVisual) -> void:
	visual = owner_visual
	skeleton = visual.skeleton
	body = visual.get_parent() as CharacterBody3D
	_stage(_before)
	for chain: Array in LEGS + [ARM, RIGHT_ARM]:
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

# ------------------------------------------------------------------ reporting

## Told each frame by whoever is climbing: a point on the lip of the ledge, the
## way into the wall, and how firmly the hands are on it.
func hold_ledge(point: Vector3, into: Vector3, weight: float) -> void:
	_ledge_point = point
	_ledge_into = Vector3(into.x, 0.0, into.z).normalized()
	_ledge_want = weight
	_ledge_time = 0.1

## Told each frame by whoever is crossing something: put this hand (0 left,
## 1 right) flat on this spot on top of it.
func plant_hand(side: int, point: Vector3, way: Vector3, weight: float) -> void:
	_set_at[side] = point
	_set_way[side] = Vector3(way.x, 0.0, way.z).normalized()
	_set_want[side] = weight
	_set_time[side] = 0.1

## Told each frame of a wall run: the way into the wall.
func run_wall(into: Vector3) -> void:
	_wall_into = Vector3(into.x, 0.0, into.z).normalized()
	_wall_time = 0.1

## Told while a blow is on its way: what it is aimed at.
func strike(point: Vector3, weight: float) -> void:
	_strike_point = point
	_strike_want = weight
	_strike_time = 0.1

## The body has just snapped round by this much; the figure follows smoothly.
func turned(angle: float) -> void:
	_turn = clampf(wrapf(_turn + angle, -PI, PI), -2.6, 2.6)

## Where a bone is in the animation, in the world.
func bone_point(bone: String) -> Vector3:
	return _world(skeleton.find_bone(bone)).origin

# ------------------------------------------------------------------- reading

func _world(bone: int) -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone)

func _at(bone: String) -> Vector3:
	return _world(skeleton.find_bone(bone)).origin

func _basis(bone: String) -> Basis:
	return _world(skeleton.find_bone(bone)).basis.orthonormalized()

func _set_turn(bone: int, world: Basis) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var above := (skeleton.global_basis if parent < 0 else _world(parent).basis).orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (above.inverse() * world).get_rotation_quaternion())

func _move_hips(by: Vector3) -> void:
	var hips := skeleton.find_bone("Hips")
	var parent := skeleton.get_bone_parent(hips)
	var frame := skeleton.global_transform
	if parent >= 0:
		frame *= skeleton.get_bone_global_pose(parent)
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + frame.basis.inverse() * by)

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, Projectile.WORLD)
	return body.get_world_3d().direct_space_state.intersect_ray(query)

func _length(chain: Array) -> float:
	var middle := _at(chain[1])
	return _at(chain[0]).distance_to(middle) + middle.distance_to(_at(chain[2]))

## Is the character in a state where the animation may be corrected at all.
func _alive() -> bool:
	if not enabled or body == null or visual.is_dead or visual.ragdoll.active:
		return false
	var camera := skeleton.get_viewport().get_camera_3d()
	return camera == null or camera.global_position.distance_to(body.global_position) < (LOW_RANGE if Quality.low else RANGE)

# -------------------------------------------------------------------- solving

func _before(delta: float) -> void:
	# A figure on show, with no body to move it, keeps its bare animation.
	if body == null:
		return
	_ledge_time -= delta
	_wall_time -= delta
	_strike_time -= delta
	var alive := _alive()
	var free := alive and visual.posing == ""
	for goal in goals:
		goal.weight = 0.0
	if alive:
		_orient(delta)
	else:
		_turn = 0.0
	_ground(delta, free)
	_weapon(delta, free)
	_guard(alive)
	_strikes(delta, alive)
	_wall(delta, alive)
	_ledge(delta, alive)
	_planted(delta, alive)
	for i in 4:
		_solve(i, delta)
	_turn_head(delta)

## Eases round after a snap turn, and leans off a wall being run along.
func _orient(delta: float) -> void:
	_turn = lerpf(_turn, 0.0, minf(1.0, delta * 12.0))
	wall = move_toward(wall, 1.0 if _wall_time > 0.0 and WALL_RUNS.has(visual.posing) else 0.0, delta * 6.0)
	if absf(_turn) < 0.01 and wall <= 0.0:
		return
	var hips := skeleton.find_bone("Hips")
	var lean := Basis(Quaternion(Vector3.UP, (Vector3.UP - _wall_into * 0.24 * wall).normalized()))
	_set_turn(hips, lean * Basis(Vector3.UP, _turn) * _world(hips).basis.orthonormalized())

func _ground(delta: float, free: bool) -> void:
	var speed := Vector2(body.velocity.x, body.velocity.z).length() if body != null else 0.0
	var planted := free and speed < 5.0 and (body.is_on_floor() or not body.is_physics_processing())
	feet = move_toward(feet, 1.0 if planted else 0.0, delta * 5.0)
	if feet <= 0.0:
		_stand = [Vector3.INF, Vector3.INF]
		return
	var ground := body.global_position.y
	var targets: Array[Vector3] = []
	for i in 2:
		var ankle := _at(LEGS[i][2])
		# Stand still and the feet stay where they are, whatever the clip sways.
		var where := ankle
		if speed > 0.1:
			_stand[i] = Vector3.INF
		else:
			if _stand[i] == Vector3.INF or Vector2(_stand[i].x - ankle.x, _stand[i].z - ankle.z).length() > 0.1:
				_stand[i] = ankle
			where = Vector3(_stand[i].x, ankle.y, _stand[i].z)
		var lift := -INF
		var normal := Vector3.UP
		# Heel and toe: whichever is over the higher ground carries the foot.
		var toe := _at(str(LEGS[i][2]).replace("Foot", "ToeBase"))
		for point: Vector3 in [where, toe + (where - ankle)]:
			var hit := _ray(Vector3(point.x, ground + REACH + 0.1, point.z), Vector3(point.x, ground - REACH - 0.1, point.z))
			# Nothing within reach is a drop: leave the foot where the clip has it.
			if not hit.is_empty() and hit.normal.y > 0.7 and hit.position.y - ground > lift:
				lift = hit.position.y - ground
				normal = hit.normal
		lift = 0.0 if lift == -INF else clampf(lift, -REACH, REACH)
		_lift[i] = move_toward(_lift[i], lift, delta * 2.5)
		_normal[i] = _normal[i].lerp(normal, minf(1.0, delta * 12.0)).normalized()
		targets.append(where + Vector3.UP * _lift[i])
	# The hips come down so that the lower foot can reach.
	var drop := minf(0.0, minf(_lift[0], _lift[1])) * feet
	if drop < 0.0:
		_move_hips(Vector3(0.0, drop, 0.0))
	for i in 2:
		var goal := goals[i]
		goal.weight = 1.0 if planted else 0.0
		goal.at = targets[i]
		goal.bend = -body.global_basis.z
		goal.turn = Basis(Quaternion(Vector3.UP, _normal[i])) * _basis(LEGS[i][2])

## The trigger hand goes with the gun as it levels and kicks; the other holds
## the handguard.
func _weapon(delta: float, free: bool) -> void:
	var armed := free and visual.gun.visible
	var holding := false
	if armed:
		var kick := visual.recoil()
		if kick > 0.01:
			var chest := skeleton.find_bone("Spine2")
			_set_turn(chest, Basis(body.global_basis.x.normalized(), 0.07 * kick) * _world(chest).basis.orthonormalized())
		var carbine := visual.gun_pose()
		var wrist := _at(RIGHT_ARM[2])
		var turn := carbine.basis.orthonormalized() * visual.carried_basis().inverse()
		var back := -carbine.basis.z.normalized() * kick * 0.045
		var trigger := goals[3]
		trigger.weight = 1.0 if kick > 0.01 or not turn.is_equal_approx(Basis()) else 0.0
		trigger.at = wrist + back
		trigger.turn = turn * _basis(RIGHT_ARM[2])
		# Where the gun will be once that hand has turned.
		carbine.origin = wrist + turn * (carbine.origin - wrist) + back
		var grip := carbine * FOREGRIP
		var palm := _at("LeftHandMiddle1")
		holding = palm.distance_to(grip) < LET_GO
		if holding:
			var fingers := palm - _at(ARM[2])
			var shoulder := _at(ARM[0])
			var reach := 0.98 * _length(ARM)
			var z := FOREGRIP.z
			while z > NEAREST and shoulder.distance_to(grip - fingers) > reach:
				z -= 0.02
				grip = carbine * Vector3(FOREGRIP.x, FOREGRIP.y, z)
			var support := goals[2]
			support.weight = 1.0
			support.at = grip - fingers
			support.turn = _basis(ARM[2])
	hand = move_toward(hand, 1.0 if holding else 0.0, delta * 6.0)

## Blocking: forearms up in front of the face.
func _guard(alive: bool) -> void:
	if not alive or visual.posing != BLOCK:
		return
	var forward := -body.global_basis.z.normalized()
	var side := body.global_basis.x.normalized()
	for i in 2:
		var chain: Array = [ARM, RIGHT_ARM][i]
		var out := side * (-1.0 if i == 0 else 1.0)
		var goal := goals[2 + i]
		goal.weight = 0.85
		goal.at = _at("Head") + forward * 0.24 + out * 0.09 + Vector3.DOWN * 0.13
		goal.bend = Vector3.DOWN + out * 0.4
		goal.turn = _basis(chain[2])

## The leading fist goes to the opponent and stops there.
func _strikes(delta: float, alive: bool) -> void:
	var on := alive and _strike_time > 0.0
	strike_weight = move_toward(strike_weight, _strike_want if on else 0.0, delta * 14.0)
	if not on or strike_weight <= 0.0:
		return
	var forward := -body.global_basis.z.normalized()
	var chain: Array = ARM if (_at("LeftHand") - _at("RightHand")).dot(forward) > 0.0 else RIGHT_ARM
	var length := _length(chain)
	var fingers := _at(str(chain[2]) + "Middle1") - _at(chain[2])
	var full := length + fingers.length() - 0.02
	var short := _strike_point.distance_to(_at(chain[0])) - 0.13 - full
	# Too far off to touch: let it miss rather than stretch.
	if short > 0.6:
		return
	if short > 0.0:
		# The body goes into the blow: lean, and bring that shoulder through.
		var spine := skeleton.find_bone("Spine")
		var lean := Basis(body.global_basis.x.normalized(), -minf(short / 0.45, 0.55) * strike_weight)
		var twist := Basis(Vector3.UP, (0.4 if chain == ARM else -0.4) * strike_weight)
		_set_turn(spine, lean * twist * _world(spine).basis.orthonormalized())
	var shoulder := _at(chain[0])
	var to := _strike_point - shoulder
	var direction := to.normalized()
	# The knuckles stop at the surface, a head's radius short of the centre.
	var contact := shoulder + direction * minf(to.length() - 0.13, full)
	var goal := goals[2 if chain == ARM else 3]
	goal.weight = strike_weight
	goal.at = contact - direction * fingers.length()
	goal.bend = Vector3.DOWN + body.global_basis.x.normalized() * (-0.5 if chain == ARM else 0.5)
	goal.turn = Basis(Quaternion(fingers.normalized(), direction)) * _basis(chain[2])

## Wall running: feet on the wall, the inner hand brushing it.
func _wall(_delta: float, alive: bool) -> void:
	if not alive or wall <= 0.0:
		return
	var low := 0 if _at("LeftFoot").y < _at("RightFoot").y else 1
	for i in 2:
		var ankle := _at(LEGS[i][2])
		var hit := _ray(ankle - _wall_into * 0.3, ankle + _wall_into * 0.9)
		if hit.is_empty():
			continue
		var goal := goals[i]
		goal.weight = wall * (1.0 if i == low else 0.4)
		goal.at = hit.position - _wall_into * 0.09
		goal.bend = Vector3.UP - _wall_into * 0.3
		goal.turn = _basis(LEGS[i][2])
	for i in 2:
		var chain: Array = [ARM, RIGHT_ARM][i]
		var palm := _at(str(chain[2]) + "Middle1")
		var hit := _ray(palm - _wall_into * 0.4, palm + _wall_into * 0.45)
		if hit.is_empty():
			continue
		var goal := goals[2 + i]
		goal.weight = wall * 0.75
		goal.at = hit.position - _wall_into * 0.03 - (palm - _at(chain[2]))
		goal.turn = _basis(chain[2])

## The point on the lip beside a hand, found from the wall and its top.
func _lip(beside: Vector3) -> Vector3:
	var along := _ledge_into.cross(Vector3.UP).normalized()
	var on_line := _ledge_point + along * (beside - _ledge_point).dot(along)
	var low := Vector3(on_line.x, _ledge_point.y - 0.09, on_line.z)
	var face := _ray(low - _ledge_into * 0.6, low + _ledge_into * 0.35)
	if face.is_empty():
		return Vector3.INF
	var above: Vector3 = face.position + _ledge_into * 0.04 + Vector3.UP * 0.45
	var top := _ray(above, above + Vector3.DOWN * 0.8)
	if top.is_empty() or top.normal.y < 0.7:
		return Vector3.INF
	return Vector3(face.position.x, top.position.y, face.position.z) + _ledge_into * 0.025

func _ledge(delta: float, alive: bool) -> void:
	var clip := visual.posing
	var on := alive and _ledge_time > 0.0 and HANGING.has(clip)
	climb = move_toward(climb, _ledge_want if on else 0.0, delta * 8.0)
	var moved := body.global_position - _was_at if body != null else Vector3.ZERO
	_was_at = body.global_position
	if climb <= 0.0 or not alive:
		_plant = [Vector3.INF, Vector3.INF]
		_step = [1.0, 1.0]
		return
	var along := _ledge_into.cross(Vector3.UP).normalized()
	var travel := signf(moved.dot(along)) if absf(moved.dot(along)) > 0.002 else 0.0
	var dangling := DANGLING.has(clip)
	var short := Vector3.ZERO
	for i in 2:
		var chain: Array = [ARM, RIGHT_ARM][i]
		var out := -1.0 if i == 0 else 1.0
		var palm := _at(str(chain[2]) + "Middle1")
		var shoulder := _at(chain[0])
		# Hands a shoulder's width apart, whatever the clip does with them.
		var wanted := _lip(shoulder + body.global_basis.x.normalized() * out * 0.07 if dangling else palm)
		if _plant[i] == Vector3.INF:
			if wanted == Vector3.INF or not (dangling or palm.distance_to(wanted) < 0.55):
				continue
			_plant[i] = wanted
		elif wanted != Vector3.INF and _step[i] >= 1.0 and _step[1 - i] >= 1.0 \
				and absf((wanted - _plant[i]).dot(along)) > STRIDE:
			# Hand over hand: lift it and set it down a little ahead.
			var ahead := _lip(wanted + along * travel * 0.1)
			_from[i] = _plant[i]
			_plant[i] = ahead if ahead != Vector3.INF else wanted
			_step[i] = 0.0
		_step[i] = minf(1.0, _step[i] + delta / STEP_TIME)
		var contact: Vector3 = _plant[i]
		if _step[i] < 1.0:
			contact = _from[i].lerp(_plant[i], smoothstep(0.0, 1.0, _step[i])) \
					+ (Vector3.UP * 0.09 - _ledge_into * 0.05) * sin(PI * _step[i])
		var fingers := palm - _at(chain[2])
		# Fingers over the lip, into the wall.
		var over := (_ledge_into + Vector3.DOWN * 0.15).normalized()
		var goal := goals[2 + i]
		goal.weight = climb
		goal.at = contact - over * fingers.length()
		goal.bend = Vector3.DOWN - _ledge_into + body.global_basis.x.normalized() * out * 0.6
		goal.turn = Basis(Quaternion(fingers.normalized(), over)) * _basis(chain[2])
		var reach := goal.at - shoulder
		var excess := reach.length() - _length(chain) * 0.98
		if excess > 0.0:
			short += reach.normalized() * excess * 0.5
	if not dangling:
		return
	# The body hangs from the hands, so it goes where they can hold it.
	if short.length() > 0.001:
		_move_hips(short.limit_length(0.3) * climb)
	for i in 2:
		var ankle := _at(LEGS[i][2])
		var hit := _ray(ankle - _ledge_into * 0.5, ankle + _ledge_into * 0.6)
		if hit.is_empty() or absf(hit.normal.y) > 0.4:
			continue
		var goal := goals[i]
		goal.weight = climb
		goal.at = hit.position - _ledge_into * 0.1
		goal.bend = Vector3.UP * 0.4 - _ledge_into
		goal.turn = _basis(LEGS[i][2])

## Hands flat on the top of an obstacle while the body goes over them.
func _planted(delta: float, alive: bool) -> void:
	var short := Vector3.ZERO
	var firmest := 0.0
	var wanting := 0
	for i in 2:
		_set_time[i] -= delta
		if not alive or _set_time[i] <= 0.0 or _set_want[i] <= 0.0:
			continue
		var chain: Array = [ARM, RIGHT_ARM][i]
		var out := -1.0 if i == 0 else 1.0
		var fingers := _at(str(chain[2]) + "Middle1") - _at(chain[2])
		var over: Vector3 = (_set_way[i] + Vector3.DOWN * 0.2).normalized()
		var goal := goals[2 + i]
		goal.weight = _set_want[i]
		# The middle knuckle rests just above the surface, the wrist behind it.
		goal.at = _set_at[i] + Vector3.UP * 0.035 - over * fingers.length()
		goal.bend = -_set_way[i] + Vector3.DOWN * 0.3 + body.global_basis.x.normalized() * out * 0.7
		goal.turn = Basis(Quaternion(fingers.normalized(), over)) * _basis(chain[2])
		var reach := goal.at - _at(chain[0])
		var excess := reach.length() - _length(chain) * 0.97
		if excess > 0.0:
			short += reach.normalized() * excess * goal.weight
			wanting += 1
		firmest = maxf(firmest, goal.weight)
	# The body gives to the hands: hips dip or shift until the arms reach.
	if wanting > 0 and firmest > 0.0:
		_move_hips((short / wanting).limit_length(0.5))

## Hands one goal to its solver, fading in and out.
func _solve(i: int, delta: float) -> void:
	var goal := goals[i]
	# Ground and gun keep their own slower fades.
	var rate := 6.0 if i < 2 else 14.0
	_weights[i] = move_toward(_weights[i], goal.weight, delta * rate)
	_solvers[i].influence = _weights[i] * (feet if i < 2 and wall <= 0.0 and climb <= 0.0 else 1.0)
	if _weights[i] <= 0.0:
		return
	var chain: Array = (LEGS + [ARM, RIGHT_ARM])[i]
	var root := _at(chain[0])
	var middle := _at(chain[1])
	var end := _at(chain[2])
	if goal.weight > 0.0:
		_last[i] = body.to_local(goal.at)
	var to := body.to_global(_last[i])
	var out := (middle - (root + end) / 2.0).normalized()
	_targets[i].global_position = to
	_poles[i].global_position = middle + (out + goal.bend.normalized() * 0.5).normalized() * 0.6

## Neck and head turn towards look_point, within what a neck can do.
func _turn_head(delta: float) -> void:
	var want := Vector2.ZERO
	var watching := false
	var head := skeleton.find_bone("Head")
	if look_point != Vector3.INF and _alive() and (visual.posing == "" or DANGLING.has(visual.posing)):
		var chest := skeleton.find_bone("Spine2")
		var ahead := _world(chest).basis.orthonormalized() \
				* (skeleton.global_basis.orthonormalized() * skeleton.get_bone_global_rest(chest).basis).orthonormalized().inverse() \
				* (skeleton.global_basis.orthonormalized() * Vector3.BACK)
		var to := look_point - _world(head).origin
		var yaw := wrapf(atan2(to.x, to.z) - atan2(ahead.x, ahead.z), -PI, PI)
		if absf(yaw) < BEHIND and to.length() > 0.3:
			watching = true
			want.x = clampf(yaw, -HEAD_YAW, HEAD_YAW)
			want.y = clampf(atan2(to.y, Vector2(to.x, to.z).length()) - atan2(ahead.y, Vector2(ahead.x, ahead.z).length()), -HEAD_PITCH, HEAD_PITCH)
	look = move_toward(look, 1.0 if watching else 0.0, delta * 4.0)
	_angle = _angle.lerp(want, minf(1.0, delta * 8.0))
	if look <= 0.0:
		return
	for part: Array in [["Neck", NECK_SHARE], ["Head", 1.0 - NECK_SHARE]]:
		var bone := skeleton.find_bone(part[0])
		var now := _world(bone).basis.orthonormalized()
		var facing := _world(head).basis.orthonormalized() * (skeleton.get_bone_global_rest(head).basis.orthonormalized().inverse() * Vector3.BACK)
		var side := Vector3(facing.x, 0.0, facing.z).normalized().cross(Vector3.UP)
		var share: float = part[1] * look
		var turn := Basis(Vector3.UP, _angle.x * share)
		if side.length_squared() > 0.5:
			turn = turn * Basis(side.normalized(), _angle.y * share)
		_set_turn(bone, turn * now)

func _after(_delta: float) -> void:
	for i in 4:
		var weight: float = _solvers[i].influence
		if weight <= 0.0 or goals[i].weight <= 0.0:
			continue
		var bone := skeleton.find_bone((LEGS + [ARM, RIGHT_ARM])[i][2])
		var now := _world(bone).basis.orthonormalized().get_rotation_quaternion()
		_set_turn(bone, Basis(now.slerp(goals[i].turn.get_rotation_quaternion(), weight)))
