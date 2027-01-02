extends Node3D
class_name CharacterVisual
## Realistic Ara 3D Gen humans (Mija, Bala, Tunde, Kola) driven by one
## animation tree. The parent body faces -Z; the models face +Z and are turned.

const POSES := ["StepUp", "SafetyVault", "ClimbUp_1m", "ClimbUp_2m", "Slide_Start", "Slide_Loop", "Slide_Exit", "WallRun_L_Loop", "WallRun_R_Loop", "Roll",
	"Punch_Jab", "Punch_Cross", "Punch_Enter", "Hit_Chest", "Hit_Head", "Melee_Hook", "Melee_Uppercut", "Hit_Knockback", "KipUp",
	"Hang", "Shimmy_L", "Shimmy_R", "Ledge_Grab", "Lower", "Pull_Up", "Zip_Hang", "Dodge_L", "Dodge_R", "Roll_Back", "Stagger", "GetUp_Back", "GetUp_Front",
	"K_Front", "K_Side", "K_Round", "K_Axe", "K_Spin", "K_Fly",
	"G_Clinch", "G_Clinched", "G_Clinch_Punch", "G_Throw", "G_Mount", "G_Mount_Punch", "G_Disarm",
	"PK_Speed_Vault", "PK_Kong_Vault", "PK_Dash_Vault", "PK_Lazy_Vault", "PK_Thief_Vault", "PK_Reverse_Vault", "PK_Turn_Vault", "PK_Underbar", "PK_Wall_Spin",
	"PK_Tic_Tac", "PK_Wall_Climb_Run", "PK_Wall_Pop_Up", "PK_Muscle_Up", "PK_Wall_Jump", "PK_Front_Flip", "PK_Aerial_Cartwheel", "PK_Corkscrew", "PK_Wall_Flip",
	"PK_Backflip", "PK_Side_Flip", "PK_Cartwheel", "PK_Dive_Roll", "PK_Gap_Jump", "PK_Precision_Leap", "PK_Front_Handspring", "PK_Dismount", "PK_Shoulder_Roll"]
## Poses with a fitting clip of Ara's own. Every other pose is retargeted by
## tools/retarget_ara.gd so it keeps the timing the game code is synced to.
const OWN_CLIPS := {"Punch_Enter": "Block (unarmed)", "Hit_Knockback": "Knockdown", "Dodge_L": "Side dodge left", "Dodge_R": "Side dodge right", "Stagger": "Stumble and recover",
	"GetUp_Back": "Get up (from back)", "GetUp_Front": "Get up (from front)"}
## Pose names that play another retargeted clip (backwards, in this case).
const ALIASES := {"Roll_Back": "Roll"}
const LOOPING := ["Idle", "Walk", "Run", "Walk backwards", "Fighting stance", "Jump (in air)", "Rifle idle (low ready)",
	"Rifle aim idle", "Rifle run", "Rifle sprint", "Crouch aim idle", "Crouch walk (aiming)",
	"Rifle walk (aiming)", "Rifle walk back (aiming)", "Fall", "parkour/Strafe_L", "parkour/Strafe_R"]
## Clips played once. With LOOPING and OWN_CLIPS this is everything used.
const ONE_SHOTS := ["Jump land", "Rifle fire (single)", "Rifle reload", "Rifle hit from front", "Rifle death (fall forward)",
	"Rifle hit from back", "Rifle death (fall backward)", "Hit from front", "Hit from back", "Hit from left", "Hit from right", "parkour/Parry"]
const AIM_MODIFIER := preload("res://scripts/aim_modifier.gd")

## Ground speed (m/s) each clip was authored at, used to stop foot sliding.
## Measured from the planted foot in each clip; crouch is set by eye.
const CLIP_SPEED := {"walk": 1.5, "back": 1.5, "aim_walk": 1.5, "aim_back": 1.5, "jog": 3.66, "jog_free": 3.66, "sprint": 4.44, "crouch": 0.7,
	"strafe_l": 3.0, "strafe_r": 3.0}
## Standing height in metres. The boss is scaled up further by enemy.gd.
const HEIGHT := {"Mija": 1.81, "Bala": 1.80, "Tunde": 1.77, "Kola": 1.76, "Musa": 1.80}
## Characters that use another's baked parkour clips (same rig and build).
const PARKOUR_FROM := {"Musa": "Bala"}
const RELOAD_SECONDS := 1.45
## Physics only where it can be seen, and only a few bodies at once.
const RAGDOLL_RANGE := 35.0
const RAGDOLL_LIMIT := 4

var palette_name := "operator"
## Which of the four Ara models this is.
var character := "Mija"
var model: Node3D
var skeleton: Skeleton3D
var face: MeshInstance3D
var muzzle: Node3D
var gun: Node3D
var weapon_socket: BoneAttachment3D
var ik: IKRig
var locomotion := "idle"
var is_dead := false
var posing := ""

var _player: AnimationPlayer
var _tree: AnimationTree
var _modifier: AimModifier
var _socket_bone := -1
## Turns the socket's axes into the rifle's, so the barrel follows the hands.
var _grip_offset := Basis()
var _ready_weight := 1.0
var _ready_target := 1.0
var _aim_weight := 0.0
## How far the aim may swing to one side of a standing body before it turns.
const TURN_AT := 0.95
var _turning := false
var _aim_target := 0.0
var _aim_yaw := 0.0
var _aim_pitch := 0.0
var _recoil := 0.0
var _speed_scale := 1.0
var _blink := 1.0
var _trolley: Node3D
## Seconds until the rifle reappears, so it comes back with the arms, not before.
var _draw_delay := 0.0
var ragdoll: Ragdoll
var _jolt := 0.0
var _hit_node: AnimationNodeAnimation
var _death_node: AnimationNodeAnimation
var _last_hit_from := Vector3.INF
var _cable := Vector3.INF
var _wince := 0.0
var _gun_parts: Array = []
static var _blob_material: StandardMaterial3D

func _init(palette: String = "operator", who: String = "") -> void:
	palette_name = palette
	character = who if who != "" else String({"operator": "Mija", "warlord": "Kola"}.get(palette, "Bala"))

func _ready() -> void:
	model = (load("res://assets/characters/ara/%s.glb" % character) as PackedScene).instantiate() as Node3D
	model.name = "Ara_" + character
	model.rotation.y = PI
	add_child(model)
	_player = model.find_children("*", "AnimationPlayer", true, false)[0]
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var top := skeleton.get_bone_global_rest(skeleton.find_bone("HeadTop_End")).origin.y
	model.scale = Vector3.ONE * (float(HEIGHT[character]) / top)
	face = model.find_child("Face", true, false) as MeshInstance3D
	_player.add_animation_library("parkour", load("res://assets/parkour/ara/%s.res" % PARKOUR_FROM.get(character, character)))
	# A missing clip is reported by name rather than quietly standing still.
	var retargeted := POSES.filter(func(p): return not OWN_CLIPS.has(p)).map(func(p): return "parkour/" + ALIASES.get(p, p))
	for clip in LOOPING + ONE_SHOTS + OWN_CLIPS.values() + retargeted:
		if not _player.has_animation(clip):
			push_error("%s is missing the animation '%s'" % [character, clip])
	for clip in LOOPING:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_add_blob_shadow()
	_modifier = AIM_MODIFIER.new()
	skeleton.add_child(_modifier)
	_socket_bone = skeleton.find_bone("WeaponR")
	weapon_socket = BoneAttachment3D.new()
	weapon_socket.name = "Weapon_Attachment"
	weapon_socket.bone_name = "WeaponR"
	skeleton.add_child(weapon_socket)
	_grip_offset = _measure_grip()
	_build_tree()
	_build_gun()
	ik = IKRig.new()
	ik.setup(self)
	ragdoll = Ragdoll.new()
	add_child(ragdoll)
	var owner_body := get_parent() as CollisionObject3D
	if owner_body != null:
		ragdoll.setup(skeleton, owner_body)
	_blink = randf_range(1.0, 4.0)
	skeleton.skeleton_updated.connect(_place_gun)
	skeleton.skeleton_updated.connect(_note_joints)

## Bone positions as last drawn (skeleton space). Outside this moment the
## skeleton forgets what the ragdoll and IK did to it.
var _joints: Dictionary = {}
const JOINTS := ["Head", "HeadTop_End", "Neck", "Hips", "Spine2", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]
var _joint_ids: Array[int] = []

func _note_joints() -> void:
	if _joint_ids.is_empty():
		for bone_name: String in JOINTS:
			_joint_ids.append(skeleton.find_bone(bone_name))
	for i in JOINTS.size():
		_joints[JOINTS[i]] = skeleton.get_bone_global_pose(_joint_ids[i]).origin

## Where a joint is on screen, in the world.
func joint(bone_name: String) -> Vector3:
	var at: Vector3 = _joints[bone_name] if _joints.has(bone_name) else skeleton.get_bone_global_pose(skeleton.find_bone(bone_name)).origin
	return skeleton.global_transform * at

## Model-space pose of a bone at one moment of a clip.
func _pose_in(animation: Animation, bone: int, at: float) -> Transform3D:
	var local := skeleton.get_bone_rest(bone)
	var path := NodePath(String(model.get_path_to(skeleton)) + ":" + skeleton.get_bone_name(bone))
	var turn := animation.find_track(path, Animation.TYPE_ROTATION_3D)
	if turn >= 0:
		local.basis = Basis(animation.rotation_track_interpolate(turn, at))
	var move := animation.find_track(path, Animation.TYPE_POSITION_3D)
	if move >= 0:
		local.origin = animation.position_track_interpolate(move, at)
	var parent := skeleton.get_bone_parent(bone)
	return local if parent < 0 else _pose_in(animation, parent, at) * local

## In the two-handed aim pose the barrel runs from the grip to the left hand.
func _measure_grip() -> Basis:
	var aim := _player.get_animation("Rifle aim idle")
	var socket := _pose_in(aim, _socket_bone, 0.0)
	var left := _pose_in(aim, skeleton.find_bone("LeftHandMiddle1"), 0.0).origin
	var along := (left - socket.origin).normalized()
	return socket.basis.orthonormalized().inverse() * Basis.looking_at(along, Vector3.UP, true)

static func flat_material(colour: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metallic
	return material

func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

# ----------------------------------------------------------------- animation

func _clip(clip_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node

func _upper_body_filter(node: AnimationNode, from_bones: Array = ["Spine"]) -> void:
	node.filter_enabled = true
	var path := String(model.get_path_to(skeleton))
	for i in skeleton.get_bone_count():
		var walker := i
		while walker >= 0:
			if from_bones.has(skeleton.get_bone_name(walker)):
				node.set_filter_path(NodePath(path + ":" + skeleton.get_bone_name(i)), true)
				break
			walker = skeleton.get_bone_parent(walker)

func _build_tree() -> void:
	var tree := AnimationNodeBlendTree.new()
	var moves := {"idle": "Idle", "walk": "Walk", "jog": "Rifle run", "jog_free": "Run", "back": "Walk backwards", "sprint": "Rifle sprint", "crouch": "Crouch walk (aiming)", "crouch_idle": "Crouch aim idle", "air": "Jump (in air)", "drive": "Idle", "guard": "Fighting stance",
		"aim_walk": "Rifle walk (aiming)", "aim_back": "Rifle walk back (aiming)", "strafe_l": "parkour/Strafe_L", "strafe_r": "parkour/Strafe_R", "fall": "Fall"}
	var transition := AnimationNodeTransition.new()
	transition.xfade_time = 0.22
	transition.input_count = moves.size()
	tree.add_node("loco", transition)
	var index := 0
	for key in moves:
		transition.set_input_name(index, key)
		transition.set_input_reset(index, key == "air")
		tree.add_node("clip_" + key, _clip(moves[key]))
		tree.connect_node("loco", index, "clip_" + key)
		index += 1
	tree.add_node("speed", AnimationNodeTimeScale.new())
	tree.connect_node("speed", 0, "loco")

	var ready := AnimationNodeBlend2.new()
	# Arms only, so the back stays upright while the weapon is carried low.
	_upper_body_filter(ready, ["LeftShoulder", "RightShoulder"])
	tree.add_node("ready_pose", _clip("Rifle idle (low ready)"))
	tree.add_node("ready", ready)
	tree.connect_node("ready", 0, "speed")
	tree.connect_node("ready", 1, "ready_pose")

	var aim := AnimationNodeBlend2.new()
	_upper_body_filter(aim)
	tree.add_node("aim_pose", _clip("Rifle aim idle"))
	tree.add_node("aim", aim)
	tree.connect_node("aim", 0, "ready")
	tree.connect_node("aim", 1, "aim_pose")

	var previous := "aim"
	for entry in [["shoot", "Rifle fire (single)", 0.02, 0.08], ["reload", "Rifle reload", 0.1, 0.2], ["melee", "parkour/Punch_Cross", 0.05, 0.15], ["hit", "Rifle hit from front", 0.04, 0.12], ["land", "Jump land", 0.05, 0.2]]:
		var shot := AnimationNodeOneShot.new()
		shot.fadein_time = entry[2]
		shot.fadeout_time = entry[3]
		if entry[0] != "land":  # landing is the one that needs the legs
			_upper_body_filter(shot)
		tree.add_node(entry[0], shot)
		tree.add_node("clip_" + entry[0], _clip(entry[1]))
		tree.connect_node(entry[0], 0, previous)
		if entry[0] == "reload":
			# Fit the clip to the game's reload time.
			tree.add_node("reload_speed", AnimationNodeTimeScale.new())
			tree.connect_node("reload_speed", 0, "clip_reload")
			tree.connect_node("reload", 1, "reload_speed")
		else:
			tree.connect_node(entry[0], 1, "clip_" + entry[0])
		previous = entry[0]

	# Parkour clips are scrubbed by hand, so the body and pose stay in step.
	var poses := AnimationNodeTransition.new()
	poses.xfade_time = 0.0  # its clock is stopped, so a fade would never end
	poses.input_count = POSES.size()
	tree.add_node("poses", poses)
	for i in POSES.size():
		poses.set_input_name(i, POSES[i])
		tree.add_node("park_" + POSES[i], _clip(_full_name(POSES[i])))
		tree.connect_node("poses", i, "park_" + POSES[i])
	tree.add_node("pose_speed", AnimationNodeTimeScale.new())
	tree.connect_node("pose_speed", 0, "poses")
	tree.add_node("pose_seek", AnimationNodeTimeSeek.new())
	tree.connect_node("pose_seek", 0, "pose_speed")
	var body := AnimationNodeTransition.new()
	body.xfade_time = 0.14
	body.input_count = 2
	body.set_input_name(0, "normal")
	body.set_input_name(1, "parkour")
	tree.add_node("body", body)
	tree.connect_node("body", 0, previous)
	tree.connect_node("body", 1, "pose_seek")
	previous = "body"

	var life := AnimationNodeTransition.new()
	life.xfade_time = 0.12
	life.input_count = 2
	life.set_input_name(0, "alive")
	life.set_input_name(1, "dead")
	life.set_input_reset(1, true)
	tree.add_node("life", life)
	_death_node = _clip("Rifle death (fall forward)")
	tree.add_node("clip_death", _death_node)
	tree.connect_node("life", 1, "clip_death")
	tree.connect_node("output", 0, "life")

	# A parry has to show over the held block pose, so it sits after "body".
	var parrying := AnimationNodeOneShot.new()
	parrying.fadein_time = 0.04
	parrying.fadeout_time = 0.1
	_upper_body_filter(parrying)
	tree.add_node("parry", parrying)
	tree.add_node("clip_parry", _clip("parkour/Parry"))
	tree.connect_node("parry", 0, "body")
	tree.connect_node("parry", 1, "clip_parry")
	tree.connect_node("life", 0, "parry")
	_hit_node = (tree.get_node("clip_hit") as AnimationNodeAnimation)

	_tree = AnimationTree.new()
	_tree.tree_root = tree
	model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	_tree.active = true
	_tree.set("parameters/loco/transition_request", "idle")
	_tree.set("parameters/life/transition_request", "alive")
	_tree.set("parameters/body/transition_request", "normal")
	_tree.set("parameters/pose_speed/scale", 0.0)
	_tree.set("parameters/reload_speed/scale", _player.get_animation("Rifle reload").length / RELOAD_SECONDS)

func _full_name(clip: String) -> String:
	if OWN_CLIPS.has(clip):
		return OWN_CLIPS[clip]
	clip = ALIASES.get(clip, clip)
	return "parkour/" + clip if _player.has_animation("parkour/" + clip) else clip

## Stops the animation of characters too far away to matter.
func set_animated(on: bool) -> void:
	if _tree.active != on:
		_tree.active = on

func clip_length(clip: String) -> float:
	return _player.get_animation(_full_name(clip)).length

## Holds a parkour clip at the given time. The weapon is slung meanwhile.
func pose(clip: String, at: float) -> void:
	if is_dead:
		return
	if posing != clip:
		if posing == "":
			_tree.set("parameters/body/transition_request", "parkour")
		posing = clip
		_draw_delay = 0.0
		_tree.set("parameters/poses/transition_request", clip)
		gun.visible = false
		set_aim(0.0, 0.0, 0.0)
		_aim_weight = 0.0
		locomotion = ""
	_tree.set("parameters/pose_seek/seek_request", clampf(at, 0.0, clip_length(clip) - 0.001))

# ------------------------------------------------------------------- ragdoll

func can_ragdoll() -> bool:
	if ragdoll == null or ragdoll.skeleton == null or not is_inside_tree():
		return false
	if ragdoll.active:
		return true
	var camera := get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_to(global_position) > RAGDOLL_RANGE:
		return false
	var busy := get_tree().get_nodes_in_group("ragdolling").filter(func(n): return n.ragdoll.active and not n.ragdoll.partial)
	return busy.size() < RAGDOLL_LIMIT

## A blow of the given momentum (N s), shared between chest, hips and head.
func _impulses(push: Vector3) -> Array:
	return [["Spine2", push * 0.55], ["Hips", push * 0.33], ["Head", push * 0.12]]

## Lets the whole body go under physics.
func fall(push: Vector3, velocity := Vector3.ZERO) -> void:
	add_to_group("ragdolling")
	if ragdoll.active and ragdoll.partial:
		ragdoll.clear()
	_jolt = 0.0
	_hide_for_ragdoll()
	ragdoll.start(_impulses(push), velocity)

## A heavy blow that does not floor: the upper body whips under physics while
## the legs stay on their animation, then it is eased back.
func jolt(push: Vector3) -> void:
	if not can_ragdoll() or ragdoll.active:
		return
	add_to_group("ragdolling")
	_jolt = 0.3
	ragdoll.start([["Spine2", push * 0.7], ["Head", push * 0.3]], Vector3.ZERO, true)

func _hide_for_ragdoll() -> void:
	_aim_target = 0.0
	_aim_weight = 0.0
	_draw_delay = 0.0
	gun.visible = false

## Stands the character node where the body lies, facing the way the get-up
## clip starts, and returns that clip. The bones stay where they are.
func begin_get_up() -> String:
	var body := get_parent() as CollisionObject3D
	var up := ragdoll.face_up()
	var clip := "GetUp_Back" if up else "GetUp_Front"
	var head := ragdoll.head_direction()
	var hips := ragdoll.hips_position()
	var forward := -head if up else head
	var yaw := atan2(-forward.x, -forward.z) if forward != Vector3.ZERO else body.rotation.y
	# Where the clip's first frame puts the hips, relative to the character.
	var start := _pose_in(_player.get_animation(_full_name(clip)), skeleton.find_bone("Hips"), 0.0).origin * model.scale.y
	var offset := Basis(Vector3.UP, yaw) * Vector3(-start.x, 0.0, -start.z)
	var spot := hips - offset
	var query := PhysicsRayQueryParameters3D.create(hips + Vector3.UP * 0.4, hips + Vector3.DOWN * 3.0, Projectile.WORLD)
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	spot.y = ground.position.y + 0.02 if not ground.is_empty() else body.global_position.y
	if not _room_at(spot, body):
		spot = Vector3(hips.x, spot.y, hips.z) if _room_at(Vector3(hips.x, spot.y, hips.z), body) else body.global_position
	ragdoll.freeze_and_move(func():
		body.global_position = spot
		body.rotation.y = yaw
		body.force_update_transform())
	ragdoll.blend_out(0.4)
	return clip

## Where the last frame of the knockdown puts a bone, relative to the body.
func _lying_offset(bone_name: String) -> Vector3:
	var clip := _player.get_animation(_full_name("Hit_Knockback"))
	var at := _pose_in(clip, skeleton.find_bone(bone_name), clip.length - 0.001).origin * model.scale.y
	return Vector3(-at.x, at.y, -at.z)

func lying_hips() -> Vector3:
	var body := get_parent() as Node3D
	var at := _lying_offset("Hips")
	return body.global_position + body.global_basis * Vector3(at.x, 0.0, at.z)

## Settles a floored body flat in the knockdown pose, where it lies now.
## Returns the direction from its hips to its head.
func lie_down() -> Vector3:
	var body := get_parent() as CollisionObject3D
	var head := body.global_basis.z
	var hips := body.global_position
	if ragdoll != null and ragdoll.active and not ragdoll.partial:
		head = ragdoll.head_direction()
		hips = ragdoll.hips_position()
	head.y = 0.0
	head = head.normalized() if head.length() > 0.1 else body.global_basis.z
	var along := _lying_offset("Head") - _lying_offset("Hips")
	var yaw := atan2(head.x, head.z) - atan2(along.x, along.z)
	var offset := _lying_offset("Hips")
	var spot := hips - Basis(Vector3.UP, yaw) * Vector3(offset.x, 0.0, offset.z)
	spot.y = body.global_position.y
	if not _room_at(spot, body):
		spot = body.global_position
	if ragdoll != null:
		ragdoll.clear()
	_jolt = 0.0
	body.global_position = spot
	body.rotation.y = yaw
	end_pose()
	pose("Hit_Knockback", clip_length("Hit_Knockback"))
	return head

func _room_at(at: Vector3, body: CollisionObject3D) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), at + Vector3.UP * 0.9)
	query.collision_mask = Projectile.WORLD
	query.exclude = [body.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

## Zip-line trolley: a handle between the hands, hung from the given point on
## the cable. Vector3.INF puts it away.
func ride_cable(point: Vector3) -> void:
	_cable = point
	if point == Vector3.INF:
		if _trolley != null:
			_trolley.visible = false
		return
	if _trolley == null:
		_trolley = Node3D.new()
		_trolley.top_level = true
		var steel := flat_material(Color(0.16, 0.17, 0.19), 0.35, 0.8)
		for part in ["Handle", "Strap"]:
			var bar := MeshInstance3D.new()
			bar.name = part
			bar.mesh = _box(Vector3(0.04, 0.04, 1.0))
			bar.material_override = steel
			_trolley.add_child(bar)
		add_child(_trolley)

## A bar of unit length stretched from a to b.
func _span(bar: Node3D, a: Vector3, b: Vector3) -> void:
	var along := b - a
	var up := Vector3.UP if absf(along.normalized().y) < 0.95 else Vector3.FORWARD
	bar.global_transform = Transform3D(Basis.looking_at(along, up).scaled_local(Vector3(1, 1, along.length())), (a + b) / 2.0)

func _place_trolley() -> void:
	var grip: Array[Vector3] = []
	for bone in ["LeftHandMiddle1", "RightHandMiddle1"]:
		grip.append(skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin)
	_span(_trolley.get_node("Handle"), grip[0], grip[1])
	_span(_trolley.get_node("Strap"), (grip[0] + grip[1]) / 2.0, _cable)
	_trolley.visible = true

func end_pose() -> void:
	ride_cable(Vector3.INF)
	if posing == "":
		return
	posing = ""
	_draw_delay = 0.14
	_tree.set("parameters/body/transition_request", "normal")

## speed is metres per second along the ground.
func set_locomotion(state: String, speed: float, backwards := false) -> void:
	if is_dead:
		return
	if state != locomotion:
		locomotion = state
		_tree.set("parameters/loco/transition_request", state)
	_speed_scale = 1.0
	if CLIP_SPEED.has(state):
		_speed_scale = clampf(speed / CLIP_SPEED[state], 0.45, 1.9)
	_tree.set("parameters/speed/scale", -_speed_scale if backwards else _speed_scale)

## Turns the body, picks the gait and poses the weapon from how a fighter is
## moving and where it wants to point. Yaw 0 faces -Z.
func animate_motion(body: Node3D, velocity: Vector3, aim_yaw: float, pitch: float, aiming: bool, crouched: bool, grounded: bool, delta: float) -> void:
	if is_dead:
		return
	var planar := Vector2(velocity.x, velocity.z)
	var speed := planar.length()
	var moving := speed > 0.2
	var face := body.rotation.y
	var backwards := false
	var side := ""
	if moving:
		face = atan2(-velocity.x, -velocity.z)
		if aiming:
			# How far the travel is turned from the aim; positive is to the left.
			var off := wrapf(face - aim_yaw, -PI, PI)
			if absf(off) > 2.2:
				backwards = true
				face += PI
			elif absf(off) > 0.9 and (gun.visible or _draw_delay > 0.0) and grounded and not crouched and speed < 4.6:
				side = "strafe_l" if off > 0.0 else "strafe_r"
				face = aim_yaw
	elif aiming:
		# Standing, the chest and arms follow first. The feet only come round
		# once the aim is well off to one side, and then all the way.
		var off := absf(wrapf(aim_yaw - body.rotation.y, -PI, PI))
		_turning = off > TURN_AT or _turning and off > 0.08
		if _turning:
			face = aim_yaw
	body.rotation.y = lerp_angle(body.rotation.y, face, 1.0 - exp(-(14.0 if aiming else 10.0) * delta))
	# Without the rifle a fighter stands guard.
	var armed := gun.visible or _draw_delay > 0.0
	var state := "idle" if armed else "guard"
	if not grounded:
		state = "fall" if velocity.y < -7.0 else "air"
	elif crouched:
		state = "crouch" if moving else "crouch_idle"
	elif side != "":
		state = side
	elif moving:
		state = "walk" if speed < 2.6 else ("jog" if speed < 5.4 else "sprint")
		if state == "walk" and backwards:
			state = "aim_back" if aiming and armed else "back"
		elif state == "walk" and aiming and armed:
			state = "aim_walk"
		elif state == "jog" and not armed:
			state = "jog_free"
	# Knees take the weight after a jump, unless already running on.
	if locomotion in ["air", "fall"] and grounded and not moving:
		_one_shot("land")
	set_locomotion(state, speed, backwards and state not in ["back", "aim_back"])
	_ready_target = 0.0 if state == "sprint" or not armed else 1.0
	var twist := clampf(wrapf(aim_yaw - body.rotation.y, -PI, PI), -1.6, 1.6) if aiming else 0.0
	set_aim(1.0 if aiming else 0.0, twist, pitch)

func set_aim(weight: float, yaw_offset: float, pitch: float) -> void:
	_aim_target = weight
	_aim_yaw = yaw_offset
	_aim_pitch = pitch

func _one_shot(node: String) -> void:
	_tree.set("parameters/%s/request" % node, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func shoot() -> void:
	_recoil = 1.0
	_one_shot("shoot")

## Plays the reload so that it ends as the rounds arrive.
func reload(seconds := RELOAD_SECONDS) -> void:
	_tree.set("parameters/reload_speed/scale", _player.get_animation("Rifle reload").length / seconds)
	_one_shot("reload")

func stop_reload() -> void:
	_tree.set("parameters/reload/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)

func is_reload_animating() -> bool:
	return bool(_tree.get("parameters/reload/active"))

func melee() -> void:
	_one_shot("melee")

## Which side of the body a world position is on.
func _side_of(from: Vector3) -> String:
	if from == Vector3.INF:
		return "front"
	var local := global_transform.basis.orthonormalized().inverse() * (from - global_position)
	if absf(local.z) >= absf(local.x):
		return "front" if local.z < 0.0 else "back"
	return "right" if local.x > 0.0 else "left"

## Reacts towards where the blow came from.
func hit(from := Vector3.INF) -> void:
	_last_hit_from = from
	var side := _side_of(from)
	if gun.visible and side in ["front", "back"]:
		_hit_node.animation = "Rifle hit from " + side
	else:
		_hit_node.animation = "Hit from " + side
	_one_shot("hit")

func parry() -> void:
	_one_shot("parry")

## from: the attacker; hit_point: where a bullet struck, if one did.
func die(from := Vector3.INF, hit_point := Vector3.ZERO) -> void:
	# Shot from the front, a body goes over backwards.
	var blow := from if from != Vector3.INF else _last_hit_from
	var side := _side_of(blow)
	_death_node.animation = "Rifle death (fall backward)" if side == "front" else "Rifle death (fall forward)"
	var falling := can_ragdoll()
	var away := global_position - blow if blow != Vector3.INF else global_basis.z
	away = Vector3(away.x, 0.0, away.z).normalized()
	end_pose()
	is_dead = true
	_aim_target = 0.0
	_aim_weight = 0.0
	_modifier.active = false
	_tree.set("parameters/speed/scale", 1.0)
	if not falling:
		_tree.set("parameters/life/transition_request", "dead")
		return
	var push := [["Spine2", away * 18.0], ["Hips", away * 8.0]]
	if hit_point != Vector3.ZERO:
		# A bullet moves the part it hits.
		var height := hit_point.y - global_position.y
		var part := "Head" if height > 1.45 else "Spine2" if height > 1.05 else "Hips" if height > 0.75 else "LeftUpLeg"
		push.append([part, away * (10.0 if part == "Head" else 22.0)])
	if ragdoll.active and not ragdoll.partial:
		ragdoll.start(push)
	else:
		ragdoll.clear()
		_jolt = 0.0
		add_to_group("ragdolling")
		var body := get_parent() as CharacterBody3D
		ragdoll.start(push, body.velocity if body != null else Vector3.ZERO)
	_hide_for_ragdoll()

func revive() -> void:
	is_dead = false
	if ragdoll != null:
		ragdoll.clear()
	gun.visible = true
	_modifier.active = true
	_tree.set("parameters/life/transition_request", "alive")
	locomotion = ""
	set_locomotion("idle", 0.0)

func _process(delta: float) -> void:
	_move_face(delta)
	if ragdoll != null:
		if _jolt > 0.0:
			_jolt -= delta
			if _jolt <= 0.0 and ragdoll.active and ragdoll.partial:
				ragdoll.freeze()
				ragdoll.blend_out(0.22)
		# A body that has come to rest stops costing physics.
		if is_dead and ragdoll.active and (ragdoll.settled() or ragdoll.age > 5.0):
			ragdoll.freeze()
	if _draw_delay > 0.0:
		_draw_delay -= delta
		if _draw_delay <= 0.0 and posing == "":
			gun.visible = true
	if is_dead:
		return
	_aim_weight = move_toward(_aim_weight, _aim_target, delta * 8.0)
	_recoil = move_toward(_recoil, 0.0, delta * 9.0)
	_ready_weight = move_toward(_ready_weight, _ready_target, delta * 6.0)
	_tree.set("parameters/ready/blend_amount", _ready_weight)
	_tree.set("parameters/aim/blend_amount", _aim_weight)
	_modifier.yaw = lerp_angle(_modifier.yaw, _aim_yaw * _aim_weight, minf(1.0, delta * 14.0))
	_modifier.pitch = lerpf(_modifier.pitch, _aim_pitch * _aim_weight + _recoil * 0.05, minf(1.0, delta * 20.0))

func _shape(shape_name: String, value: float) -> void:
	var index := face.find_blend_shape_by_name(shape_name)
	if index >= 0 and absf(face.get_blend_shape_value(index) - value) > 0.01:
		face.set_blend_shape_value(index, value)

## Blinking, a fighting frown and a wince when hurt.
func _move_face(delta: float) -> void:
	if face == null:
		return
	_blink -= delta
	if _blink < -0.14:
		_blink = randf_range(2.0, 5.0)
	_wince = move_toward(_wince, 0.0, delta * 2.5)
	var lids := 1.0 if is_dead or _blink < 0.0 else _wince * 0.6
	var frown := 0.0 if is_dead else maxf(_aim_weight, 0.8 if posing != "" else 0.0)
	_shape("eyeBlinkLeft", lids)
	_shape("eyeBlinkRight", lids)
	_shape("browDownLeft", maxf(frown * 0.6, _wince))
	_shape("browDownRight", maxf(frown * 0.6, _wince))
	_shape("jawOpen", 0.25 if is_dead else _wince * 0.35)

## A soft disc underfoot, shown when real shadows are switched off.
func _add_blob_shadow() -> void:
	if _blob_material == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(0, 0, 0, 0.55))
		gradient.set_color(1, Color(0, 0, 0, 0.0))
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		texture.width = 64
		texture.height = 64
		_blob_material = StandardMaterial3D.new()
		_blob_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blob_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blob_material.albedo_texture = texture
	var disc := PlaneMesh.new()
	disc.size = Vector2(1.0, 1.0)
	var blob := MeshInstance3D.new()
	blob.mesh = disc
	blob.material_override = _blob_material
	blob.position.y = 0.03
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blob.visible = Quality.low
	blob.add_to_group("blob_shadows")
	add_child(blob)

# -------------------------------------------------------------------- weapon

func _gun_part(mesh: Mesh, at: Vector3, colour: Color, tilt := 0.0) -> void:
	_gun_parts.append([mesh, Transform3D(Basis(Vector3.RIGHT, tilt), at), colour])

## Compact carbine. Local +Z is the barrel direction, origin is the grip.
func _build_gun() -> void:
	gun = Node3D.new()
	gun.name = "Carbine"
	weapon_socket.add_child(gun)
	var dark := Color(0.07, 0.075, 0.08)
	var steel := Color(0.16, 0.17, 0.18)
	_gun_part(_box(Vector3(0.055, 0.09, 0.30)), Vector3(0, 0.055, 0.07), dark)
	_gun_part(_box(Vector3(0.05, 0.062, 0.18)), Vector3(0, 0.05, 0.29), steel)
	_gun_part(_box(Vector3(0.026, 0.026, 0.14)), Vector3(0, 0.058, 0.44), dark)
	_gun_part(_box(Vector3(0.036, 0.036, 0.05)), Vector3(0, 0.058, 0.53), steel)
	_gun_part(_box(Vector3(0.042, 0.10, 0.045)), Vector3(0, -0.035, -0.01), dark, 0.28)
	_gun_part(_box(Vector3(0.038, 0.15, 0.065)), Vector3(0, -0.055, 0.12), steel, -0.18)
	_gun_part(_box(Vector3(0.045, 0.075, 0.16)), Vector3(0, 0.035, -0.16), dark)
	_gun_part(_box(Vector3(0.026, 0.032, 0.09)), Vector3(0, 0.118, 0.06), dark)
	var body := MeshInstance3D.new()
	body.mesh = Batcher.paint(_gun_parts)
	body.material_override = Batcher.painted_material(0.45, 0.6)
	gun.add_child(body)
	_gun_parts.clear()
	muzzle = Node3D.new()
	muzzle.position = Vector3(0, 0.058, 0.58)
	gun.add_child(muzzle)

## How hard the carbine is kicking, 0 to 1.
func recoil() -> float:
	return _recoil

## The carbine's turn as the hand alone would carry it.
func carried_basis() -> Basis:
	return skeleton.global_basis.orthonormalized() * skeleton.get_bone_global_pose(_socket_bone).basis.orthonormalized() * _grip_offset

## Where the carbine sits: in the WeaponR socket, the barrel levelled along the
## aim while aiming.
func gun_pose() -> Transform3D:
	var socket := skeleton.global_transform * skeleton.get_bone_global_pose(_socket_bone)
	var carried := socket.basis.orthonormalized() * _grip_offset
	var basis_out := carried
	if _aim_weight > 0.01 and not is_dead:
		var body := global_transform.basis.orthonormalized()
		var direction := body * (Basis(Vector3.UP, _modifier.yaw) * Basis(Vector3.RIGHT, _modifier.pitch) * Vector3.FORWARD)
		var aimed := Basis.looking_at(direction, Vector3.UP, true)
		basis_out = Basis(carried.get_rotation_quaternion().slerp(aimed.get_rotation_quaternion(), _aim_weight))
	return Transform3D(basis_out, socket.origin - basis_out.z * _recoil * 0.045)

func _place_gun() -> void:
	if gun == null or not is_inside_tree():
		return
	if _cable != Vector3.INF:
		_place_trolley()
	gun.global_transform = gun_pose()
