extends RefCounted
## Moves that neither Ara nor the Quaternius library has a clip for. Hands and
## feet are solved onto the positions parkour.gd puts ledges, floors and cables.
## All positions are in body space: metres, x to the right, y up from the feet,
## z forwards.

const Martial := preload("res://tools/authored_martial.gd")
const HEIGHT := {"Mija": 1.81, "Bala": 1.80, "Tunde": 1.77, "Kola": 1.76}
const FPS := 30.0
## Must agree with parkour.gd.
const HANG_DROP := 1.65
const HANG_REACH := 0.43
const HANG_U := 0.3
const STRAFE_SPEED := 3.0
const WALL_SPEED := 6.0
## parkour.gd keeps the body this far from the wall face.
const WALL_AT := 0.42

var scene: Node3D
var skeleton: Skeleton3D
var own: AnimationPlayer
var library: AnimationLibrary
var scale := 1.0
var path := ""

func _init(model: Node3D, rig: Skeleton3D, player: AnimationPlayer, out: AnimationLibrary, who: String) -> void:
	scene = model
	skeleton = rig
	own = player
	library = out
	path = String(model.get_path_to(rig))
	scale = float(HEIGHT[who]) / rig.get_bone_global_rest(rig.find_bone("HeadTop_End")).origin.y

func _bone(bone_name: String) -> int:
	return skeleton.find_bone(bone_name)

## Body space to the skeleton's own space (the models face +Z).
func _to_model(at: Vector3) -> Vector3:
	return Vector3(-at.x, at.y, at.z) / scale

func _to_body(at: Vector3) -> Vector3:
	return Vector3(-at.x, at.y, at.z) * scale

## Local bone transforms of a clip at one moment.
func _sample(animation: Animation, at: float) -> Array[Transform3D]:
	var pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		var local := skeleton.get_bone_rest(i)
		var track_path := NodePath(path + ":" + skeleton.get_bone_name(i))
		var turn := animation.find_track(track_path, Animation.TYPE_ROTATION_3D)
		if turn >= 0:
			local.basis = Basis(animation.rotation_track_interpolate(turn, at))
		var move := animation.find_track(track_path, Animation.TYPE_POSITION_3D)
		if move >= 0:
			local.origin = animation.position_track_interpolate(move, at)
		pose.append(local)
	return pose

func _global(pose: Array[Transform3D], bone: int) -> Transform3D:
	var out := pose[bone]
	var parent := skeleton.get_bone_parent(bone)
	while parent >= 0:
		out = pose[parent] * out
		parent = skeleton.get_bone_parent(parent)
	return out

## Turns a bone so that its child lies in the given model-space direction.
func _point(pose: Array[Transform3D], bone: int, child: int, direction: Vector3) -> void:
	var here := _global(pose, bone)
	var have := (_global(pose, child).origin - here.origin).normalized()
	var turned := Basis(Quaternion(have, direction.normalized())) * here.basis.orthonormalized()
	var parent := skeleton.get_bone_parent(bone)
	var above := Basis() if parent < 0 else _global(pose, parent).basis.orthonormalized()
	pose[bone].basis = (above.inverse() * turned).orthonormalized()

## Two-bone inverse kinematics: the end of upper-lower reaches for target,
## with the elbow or knee bending towards pole. weight blends from the clip.
func _reach(pose: Array[Transform3D], names: Array, target: Vector3, pole: Vector3, weight := 1.0) -> void:
	if weight <= 0.0:
		return
	var upper := _bone(names[0])
	var lower := _bone(names[1])
	var end := _bone(names[2])
	var root := _global(pose, upper).origin
	var mid := _global(pose, lower).origin
	var tip := _global(pose, end).origin
	var a := root.distance_to(mid)
	var b := mid.distance_to(tip)
	var goal := tip.lerp(_to_model(target), weight)
	var to := goal - root
	var d := clampf(to.length(), absf(a - b) + 0.001, a + b - 0.001)
	var along := to.normalized()
	var side := _to_model(pole).slide(along).normalized()
	var angle := acos(clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0))
	var joint := root + (along * cos(angle) + side * sin(angle)) * a
	var foot_basis := _global(pose, end).basis.orthonormalized()
	_point(pose, upper, lower, joint - root)
	_point(pose, lower, end, root + along * d - _global(pose, lower).origin)
	if String(names[2]).ends_with("Foot"):
		pose[end].basis = (_global(pose, lower).basis.orthonormalized().inverse() * foot_basis).orthonormalized()

func _arm(pose: Array[Transform3D], side: String, at: Vector3, weight := 1.0, fingers := Vector3(0, 0.5, 1)) -> void:
	var out := -1.0 if side == "Left" else 1.0
	_reach(pose, [side + "Arm", side + "ForeArm", side + "Hand"], at, Vector3(out, -0.6, -0.4), weight)
	if weight > 0.5:
		_point(pose, _bone(side + "Hand"), _bone(side + "HandMiddle1"), _to_model(fingers))

func _leg(pose: Array[Transform3D], side: String, at: Vector3, weight := 1.0) -> void:
	var out := -1.0 if side == "Left" else 1.0
	_reach(pose, [side + "UpLeg", side + "Leg", side + "Foot"], at, Vector3(out * 0.5, 0.0, 1.0), weight)

func _shift_hips(pose: Array[Transform3D], by: Vector3) -> void:
	var hips := _bone("Hips")
	var parent := skeleton.get_bone_parent(hips)
	var above := Basis() if parent < 0 else _global(pose, parent).basis
	pose[hips].origin += above.inverse() * _to_model(by)

func _where(pose: Array[Transform3D], bone_name: String) -> Vector3:
	return _to_body(_global(pose, _bone(bone_name)).origin)

## Bakes frame(u) for u in 0..1 into a clip.
func _bake(clip_name: String, seconds: float, loop: bool, frame: Callable) -> void:
	var out := Animation.new()
	out.length = seconds
	if loop:
		out.loop_mode = Animation.LOOP_LINEAR
	var turns: Array[int] = []
	for i in skeleton.get_bone_count():
		var track := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(track, NodePath(path + ":" + skeleton.get_bone_name(i)))
		turns.append(track)
	var hips := _bone("Hips")
	var moved := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(moved, NodePath(path + ":Hips"))
	var steps := int(ceil(seconds * FPS))
	for step in steps + 1:
		var u := float(step) / steps
		var pose: Array[Transform3D] = frame.call(u)
		for i in skeleton.get_bone_count():
			out.rotation_track_insert_key(turns[i], u * seconds, pose[i].basis.orthonormalized().get_rotation_quaternion())
		out.position_track_insert_key(moved, u * seconds, pose[hips].origin)
	library.add_animation(clip_name, out)

# ------------------------------------------------------------------ poses

func _base(clip_name: String, at := 0.0) -> Array[Transform3D]:
	return _sample(own.get_animation(clip_name), at)

## Hanging from a ledge: hands over the lip, toes braced on the wall.
## hands / feet: sideways and vertical offsets for left then right.
func _hang(hands := [Vector2.ZERO, Vector2.ZERO], feet := [Vector2.ZERO, Vector2.ZERO], sway := 0.0) -> Array[Transform3D]:
	var pose := _base("Idle")
	_shift_hips(pose, Vector3(0, -0.24 + sway, 0.10))
	for i in 2:
		var side: String = ["Left", "Right"][i]
		var out := -1.0 if i == 0 else 1.0
		_arm(pose, side, Vector3(out * 0.21 + hands[i].x, HANG_DROP - 0.03 + hands[i].y, HANG_REACH - 0.05), 1.0, Vector3(0, 0.35, 1))
		_leg(pose, side, Vector3(out * 0.13 + feet[i].x, 0.06 + 0.14 * i + feet[i].y, HANG_REACH - 0.17))
	return pose

## A hand or foot in a sideways cycle: planted while the body passes over it,
## then lifted and carried ahead. Returns (offset along travel, lift).
func _step_cycle(phase: float, duty: float, travel: float, lift: float) -> Vector2:
	var p := fposmod(phase, 1.0)
	if p < duty:
		return Vector2(travel * (0.5 - p / duty), 0.0)
	var q := (p - duty) / (1.0 - duty)
	return Vector2(travel * (smoothstep(0.0, 1.0, q) - 0.5), sin(PI * q) * lift)

func _shimmy(u: float, way: float) -> Array[Transform3D]:
	var hands := []
	var feet := []
	for i in 2:
		var hand := _step_cycle(u + 0.5 * i, 0.55, 0.30, 0.07)
		var foot := _step_cycle(u + 0.5 * i + 0.25, 0.55, 0.24, 0.05)
		hands.append(Vector2(hand.x * way, hand.y))
		feet.append(Vector2(foot.x * way, foot.y))
	return _hang(hands, feet, sin(u * TAU * 2.0) * 0.012)

## A quick side shuffle under an aimed rifle, stepped to match STRAFE_SPEED.
func _strafe(u: float, way: float) -> Array[Transform3D]:
	var seconds := 0.42
	var duty := 0.4
	var pose := _base("Rifle aim idle")
	_shift_hips(pose, Vector3(0, -0.10 + absf(sin(u * TAU)) * 0.025, 0.0))
	for i in 2:
		var side: String = ["Left", "Right"][i]
		var out := -1.0 if i == 0 else 1.0
		var step := _step_cycle(u + 0.5 * i, duty, STRAFE_SPEED * duty * seconds, 0.12)
		_leg(pose, side, Vector3(out * 0.27 + step.x * way, 0.09 + step.y, 0.02 - 0.05 * i))
	return pose

## Running along a wall: feet striking it, body leaning away, the near hand
## brushing it. way: -1 wall on the left, 1 wall on the right.
func _wall_run(u: float, way: float) -> Array[Transform3D]:
	var seconds := 0.46
	var duty := 0.34
	var pose := _base("Run", u * own.get_animation("Run").length)
	_shift_hips(pose, Vector3(-way * 0.04, 0.02 + sin(u * TAU * 2.0) * 0.025, 0.0))
	var spine := _bone("Spine")
	var above := _global(pose, skeleton.get_bone_parent(spine)).basis.orthonormalized()
	var lean := Basis(_to_model(Vector3(0, 0, 1)).normalized(), -way * 0.22)
	pose[spine].basis = (above.inverse() * lean * _global(pose, spine).basis.orthonormalized()).orthonormalized()
	for i in 2:
		var side: String = ["Left", "Right"][i]
		var out := -1.0 if i == 0 else 1.0
		var step := _step_cycle(u + 0.5 * i, duty, WALL_SPEED * duty * seconds, 0.30)
		# The leg nearest the wall plants a little higher than the far one.
		var near := out == way
		var height := 0.30 if near else 0.14
		_leg(pose, side, Vector3(way * (WALL_AT - 0.09) - way * step.y * 0.35, height + step.y, step.x))
		if near:
			_arm(pose, side, Vector3(way * (WALL_AT - 0.05), 1.12 + sin(u * TAU) * 0.05, 0.10 + sin(u * TAU) * 0.12), 1.0, Vector3(0, 0.3, 1))
	return pose

## Standing or falling into the hang. w: 0 = the start pose, 1 = hanging.
func _into_hang(start: Array[Transform3D], reach_up: float, w: float) -> Array[Transform3D]:
	var goal := _hang()
	var pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		var mixed := start[i]
		mixed.basis = Basis(start[i].basis.get_rotation_quaternion().slerp(goal[i].basis.get_rotation_quaternion(), w))
		mixed.origin = start[i].origin.lerp(goal[i].origin, w)
		pose.append(mixed)
	if reach_up > 0.0:
		for side: String in ["Left", "Right"]:
			var out := -1.0 if side == "Left" else 1.0
			_arm(pose, side, Vector3(out * 0.21, HANG_DROP - 0.03, HANG_REACH - 0.05), reach_up)
	return pose

## Over the lip: the climb clip, with the hands pinned to the ledge while the
## body path of parkour.gd carries it up and past them.
func _pull_up(u: float) -> Array[Transform3D]:
	var climb := library.get_animation("ClimbUp_2m")
	var progress := lerpf(HANG_U, 1.0, u)
	var pose := _sample(climb, progress * climb.length)
	var start := _hang()
	var join := smoothstep(0.0, 0.3, u)
	for i in skeleton.get_bone_count():
		pose[i].basis = Basis(start[i].basis.get_rotation_quaternion().slerp(pose[i].basis.get_rotation_quaternion(), join))
		pose[i].origin = start[i].origin.lerp(pose[i].origin, join)
	var path_now: Vector2 = _climb_path(progress)
	var path_base: Vector2 = _climb_path(HANG_U)
	var rise := HANG_DROP * (path_now.x - path_base.x) / (2.0 - path_base.x)
	var advance := path_now.y - path_base.y
	var grip := 1.0 - smoothstep(0.55, 0.85, u)
	for side: String in ["Left", "Right"]:
		var out := -1.0 if side == "Left" else 1.0
		_arm(pose, side, Vector3(out * 0.23, HANG_DROP - 0.02 - rise, HANG_REACH - advance), grip, Vector3(0, -0.1, 1))
	return pose

func _climb_path(u: float) -> Vector2:
	var points: Array = Parkour.CURVES["ClimbUp_2m"]
	var x := clampf(u, 0.0, 1.0) * 8.0
	var i := mini(int(x), 7)
	return points[i].lerp(points[i + 1], x - i)

## Both hands on the zip trolley overhead, knees tucked a little.
func _zip(u: float) -> Array[Transform3D]:
	var pose := _base("Idle")
	var swing := sin(u * TAU) * 0.02
	for i in 2:
		var side: String = ["Left", "Right"][i]
		var out := -1.0 if i == 0 else 1.0
		_arm(pose, side, Vector3(out * 0.10, 1.94, 0.02), 1.0, Vector3(-out * 0.4, 1, 0))
		_leg(pose, side, Vector3(out * 0.11, 0.22 + 0.10 * i, 0.16 - 0.10 * i + swing))
	return pose

## The hook out of Ara's own punch combo, timed so the fist lands at the same
## moment as combat.gd's damage (58% of the way through).
func _hook(u: float) -> Array[Transform3D]:
	var at := lerpf(0.70, 1.03, u / 0.58) if u < 0.58 else lerpf(1.03, 1.35, (u - 0.58) / 0.42)
	return _base("Punch combo (jab_ cross_ hook)", at)

## The blocking forearm sweeps the blow aside.
func _parry(u: float) -> Array[Transform3D]:
	var pose := _base("Block (unarmed)", own.get_animation("Block (unarmed)").length * 0.5)
	var sweep := sin(PI * clampf(u * 1.3, 0.0, 1.0))
	var hand := _where(pose, "RightHand")
	_reach(pose, ["RightArm", "RightForeArm", "RightHand"], hand + Vector3(0.34, 0.08, 0.22) * sweep, Vector3(1, -0.6, -0.2))
	return pose

func build() -> void:
	_bake("Hang", 2.0, true, func(u): return _hang([Vector2.ZERO, Vector2.ZERO], [Vector2.ZERO, Vector2.ZERO], sin(u * TAU) * 0.012))
	_bake("Shimmy_L", 0.8, true, _shimmy.bind(-1.0))
	_bake("Shimmy_R", 0.8, true, _shimmy.bind(1.0))
	_bake("Strafe_L", 0.42, true, _strafe.bind(-1.0))
	_bake("Strafe_R", 0.42, true, _strafe.bind(1.0))
	_bake("Ledge_Grab", 0.45, false, func(u): return _into_hang(_base("Jump (in air)"), smoothstep(0.0, 0.35, u), smoothstep(0.35, 1.0, u)))
	_bake("Lower", 0.8, false, func(u): return _into_hang(_base("Crouch aim idle"), smoothstep(0.55, 0.85, u), smoothstep(0.25, 0.9, u)))
	_bake("Pull_Up", 0.85, false, _pull_up)
	_bake("WallRun_L_Loop", 0.46, true, _wall_run.bind(-1.0))
	_bake("WallRun_R_Loop", 0.46, true, _wall_run.bind(1.0))
	_bake("Zip_Hang", 1.2, true, _zip)
	_bake("Melee_Hook", 0.47, false, _hook)
	_bake("Parry", 0.34, false, _parry)
	Martial.new(self).build()
