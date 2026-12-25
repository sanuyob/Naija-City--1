extends Node3D
class_name CharacterVisual
## Animated humanoid: CC0 Quaternius rig and clips, dressed at load time.
## The parent body faces -Z; the imported model faces +Z and is turned here.

const MODEL := preload("res://assets/characters/AnimationLibrary_Godot_Standard.gltf")
const PARKOUR_CLIPS := preload("res://assets/parkour/parkour_library.res")
const POSES := ["StepUp", "SafetyVault", "ClimbUp_1m", "ClimbUp_2m", "Slide_Start", "Slide_Loop", "Slide_Exit", "WallRun_L_Loop", "WallRun_R_Loop", "Roll",
	"Punch_Jab", "Punch_Cross", "Punch_Enter", "Hit_Chest", "Hit_Head", "Melee_Hook", "Melee_Knee", "Melee_Uppercut", "Hit_Knockback", "KipUp"]
const AIM_MODIFIER := preload("res://scripts/aim_modifier.gd")

## Ground speed (m/s) each clip was authored at, used to stop foot sliding.
const CLIP_SPEED := {"walk": 1.1, "jog": 5.0, "sprint": 7.8, "crouch": 0.75}

const PALETTES := {
	"operator": {"skin": Color(0.36, 0.20, 0.12), "shirt": Color(0.20, 0.27, 0.16), "trousers": Color(0.16, 0.18, 0.13), "boots": Color(0.07, 0.055, 0.04), "gloves": Color(0.05, 0.05, 0.05), "vest": Color(0.08, 0.10, 0.08), "cap": Color(0.015, 0.012, 0.01)},
	"raider": {"skin": Color(0.33, 0.18, 0.10), "shirt": Color(0.45, 0.09, 0.07), "trousers": Color(0.09, 0.11, 0.16), "boots": Color(0.12, 0.08, 0.05), "gloves": Color(0.33, 0.18, 0.10), "vest": Color(0.12, 0.10, 0.08), "cap": Color(0.02, 0.015, 0.012)},
	"warlord": {"skin": Color(0.27, 0.15, 0.09), "shirt": Color(0.06, 0.06, 0.07), "trousers": Color(0.20, 0.17, 0.11), "boots": Color(0.04, 0.03, 0.025), "gloves": Color(0.04, 0.035, 0.03), "vest": Color(0.30, 0.20, 0.06), "cap": Color(0.45, 0.04, 0.04)},
}

static var _mesh_cache: Dictionary = {}

var palette_name := "operator"
var skeleton: Skeleton3D
var muzzle: Node3D
var gun: Node3D
var locomotion := "idle"
var is_dead := false
var posing := ""

var _player: AnimationPlayer
var _tree: AnimationTree
var _modifier: AimModifier
var _hand: int = -1
var _ready_weight := 1.0
var _ready_target := 1.0
var _aim_weight := 0.0
var _aim_target := 0.0
var _aim_yaw := 0.0
var _aim_pitch := 0.0
var _recoil := 0.0
var _speed_scale := 1.0
var _gear_parts := {}
var _gun_parts: Array = []
static var _blob_material: StandardMaterial3D
var _ara_mode: bool = false
var _ara_model: Node3D
var _gun_parent: Node3D
var _current_animation: String = ""
var _ara_pose_override: bool = false

func _init(palette: String = "operator") -> void:
	palette_name = palette

func _ready() -> void:
	if _ready_ara_character():
		return
	var model := MODEL.instantiate() as Node3D
	model.rotation.y = PI
	add_child(model)
	_player = model.find_children("*", "AnimationPlayer", true, false)[0]
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_hand = skeleton.find_bone("DEF-hand.R")
	var mesh := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_dress(mesh)
	_add_gear()
	_attach_gear()
	_add_blob_shadow()
	_player.add_animation_library("parkour", PARKOUR_CLIPS)
	_modifier = AIM_MODIFIER.new()
	skeleton.add_child(_modifier)
	_build_tree(model)
	_build_gun()
	if not _ara_mode:
		skeleton.skeleton_updated.connect(_place_gun)

# -------------------------------------------------------- Ara 3D Gen characters

func _ara_character_path() -> String:
	if palette_name == "operator":
		return "res://assets/characters/ara/Mija.glb"
	if palette_name == "warlord":
		return "res://assets/characters/ara/Kola.glb"
	var variants := ["Bala", "Tunde", "Kola"]
	var picked: String = variants[randi_range(0, variants.size() - 1)]
	return "res://assets/characters/ara/%s.glb" % picked

func _ready_ara_character() -> bool:
	var path := _ara_character_path()
	if not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("Ara character GLB could not be loaded: " + path)
		return false
	_ara_mode = true
	_ara_model = packed.instantiate() as Node3D
	_ara_model.name = "Ara_Realistic_Human"
	_ara_model.rotation.y = PI
	_ara_model.scale = Vector3.ONE * 0.9
	add_child(_ara_model)
	var animation_players := _ara_model.find_children("*", "AnimationPlayer", true, false)
	var skeletons := _ara_model.find_children("*", "Skeleton3D", true, false)
	if animation_players.is_empty() or skeletons.is_empty():
		push_warning("Ara character is missing its animation player or skeleton: " + path)
		_ara_model.queue_free()
		_ara_mode = false
		return false
	_player = animation_players[0] as AnimationPlayer
	skeleton = skeletons[0] as Skeleton3D
	_modifier = AIM_MODIFIER.new()
	skeleton.add_child(_modifier)
	var weapon_socket := skeleton.find_bone("WeaponR")
	if weapon_socket >= 0:
		var attachment := BoneAttachment3D.new()
		attachment.name = "Weapon_Attachment"
		attachment.bone_name = "WeaponR"
		skeleton.add_child(attachment)
		_gun_parent = attachment
	else:
		_gun_parent = _ara_model
	_build_gun()
	_set_ara_looping_animations()
	_add_blob_shadow()
	_current_animation = ""
	_play_ara_animation("Idle", true, 0.12)
	return true

func _set_ara_looping_animations() -> void:
	var looping := ["Idle", "Fighting stance", "Walk", "Walk backwards", "Run", "Run leaning left", "Run leaning right", "Strafe left", "Strafe right", "Slouch walk", "Crouch aim idle", "Crouch walk (aiming)", "Rifle idle (low ready)", "Rifle aim idle", "Rifle walk (aiming)", "Rifle walk back (aiming)", "Rifle run", "Rifle sprint", "Rifle strafe left (aiming)", "Rifle strafe right (aiming)", "Pistol idle (low ready)", "Pistol aim", "Pistol walk", "Pistol run", "Pistol sprint", "Cover idle"]
	for clip in looping:
		if _player.has_animation(clip):
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR

func _ara_clip_name(clip: String) -> String:
	var aliases := {
		"Punch_Jab": "Punch",
		"Punch_Cross": "Punch combo (jab_ cross_ hook)",
		"Punch_Enter": "Fighting stance",
		"Hit_Chest": "Hit from front",
		"Hit_Head": "Shot in the head",
		"Melee_Hook": "Punch combo (jab_ cross_ hook)",
		"Melee_Knee": "Front kick",
		"Melee_Uppercut": "Punch",
		"Hit_Knockback": "Knockdown",
		"KipUp": "Get up (from back)",
		"StepUp": "Jump",
		"SafetyVault": "Forward roll",
		"ClimbUp_1m": "Get up (from front)",
		"ClimbUp_2m": "Get up (from front)",
		"Slide_Start": "Running slide",
		"Slide_Loop": "Running slide",
		"Slide_Exit": "Running slide",
		"WallRun_L_Loop": "Run",
		"WallRun_R_Loop": "Run",
		"Roll": "Forward roll"
	}
	if aliases.has(clip):
		return aliases[clip]
	return clip

func _play_ara_animation(clip: String, restart: bool = false, blend: float = 0.14) -> void:
	if not _ara_mode or _player == null:
		return
	var resolved := _ara_clip_name(clip)
	if not _player.has_animation(resolved):
		resolved = "Idle" if _player.has_animation("Idle") else _player.get_animation_list()[0]
	if not restart and _current_animation == resolved and _player.is_playing():
		return
	_current_animation = resolved
	_player.play(resolved, blend, _speed_scale)

func _ara_animate_motion(body: Node3D, velocity: Vector3, aim_yaw: float, pitch: float, aiming: bool, crouched: bool, grounded: bool, delta: float) -> void:
	var planar := Vector2(velocity.x, velocity.z)
	var speed := planar.length()
	var moving := speed > 0.2
	var face := body.rotation.y
	var backwards := false
	if moving:
		face = atan2(-velocity.x, -velocity.z)
		if aiming and absf(wrapf(aim_yaw - face, -PI, PI)) > 1.75:
			face += PI
			backwards = true
	elif aiming:
		face = aim_yaw
	body.rotation.y = lerp_angle(body.rotation.y, face, minf(1.0, delta * (16.0 if aiming else 10.0)))
	var state := "idle"
	var clip := "Idle"
	if not grounded:
		state = "air"
		clip = "Jump (in air)" if _player.has_animation("Jump (in air)") else "Fall"
	elif crouched:
		state = "crouch" if moving else "crouch_idle"
		clip = "Crouch walk (aiming)" if moving else "Crouch aim idle"
	elif moving:
		state = "walk" if speed < 2.6 else ("jog" if speed < 5.4 else "sprint")
		if aiming:
			clip = "Rifle walk back (aiming)" if backwards and speed < 2.6 else ("Rifle walk (aiming)" if speed < 2.6 else ("Rifle run" if speed < 5.4 else "Rifle sprint"))
		else:
			clip = "Walk backwards" if backwards and _player.has_animation("Walk backwards") else ("Walk" if state == "walk" else "Run")
	elif aiming:
		clip = "Rifle aim idle"
	if _ara_pose_override:
		set_aim(1.0 if aiming else 0.0, clampf(wrapf(aim_yaw - body.rotation.y, -1.6, 1.6), -1.6, 1.6) if aiming else 0.0, pitch)
		return
	if state != locomotion:
		locomotion = state
		_play_ara_animation(clip, false, 0.18)
	elif _current_animation != clip and not _ara_pose_override:
		_play_ara_animation(clip, true, 0.12)
	var expected := 1.5 if state == "walk" else (6.8 if state == "sprint" else 4.8)
	_speed_scale = clampf(speed / expected, 0.65, 1.55) if moving else 1.0
	_player.speed_scale = _speed_scale
	_ready_target = 1.0 if aiming else 0.0
	set_aim(1.0 if aiming else 0.0, clampf(wrapf(aim_yaw - body.rotation.y, -1.6, 1.6), -1.6, 1.6) if aiming else 0.0, pitch)

# ---------------------------------------------------------------- appearance

func _bone_colour(bone: String, pos: Vector3, p: Dictionary) -> Color:
	if bone == "DEF-head" or bone == "DEF-neck":
		return p.skin
	if bone.begins_with("DEF-hand") or bone.begins_with("DEF-f_") or bone.begins_with("DEF-thumb"):
		return p.gloves
	if bone.begins_with("DEF-forearm"):
		return p.skin if absf(pos.x) > 0.52 else p.shirt
	if bone.begins_with("DEF-foot") or bone.begins_with("DEF-toe") or pos.y < 0.22:
		return p.boots
	if bone == "DEF-hips" or bone.begins_with("DEF-thigh") or bone.begins_with("DEF-shin"):
		return Color(0.05, 0.04, 0.03) if pos.y > 0.96 and pos.y < 1.02 else p.trousers
	return p.shirt

func _dress(instance: MeshInstance3D) -> void:
	if not _mesh_cache.has(palette_name):
		var source := instance.mesh as ArrayMesh
		var dressed := ArrayMesh.new()
		var palette: Dictionary = PALETTES[palette_name]
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.85
		for surface in source.get_surface_count():
			var arrays := source.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var stride := bones.size() / vertices.size()
			var colours := PackedColorArray()
			colours.resize(vertices.size())
			for v in vertices.size():
				var best := 0
				for k in range(1, stride):
					if weights[v * stride + k] > weights[v * stride + best]:
						best = k
				var bind := bones[v * stride + best]
				var bone_name := String(instance.skin.get_bind_name(bind))
				if bone_name.is_empty():
					bone_name = skeleton.get_bone_name(instance.skin.get_bind_bone(bind))
				colours[v] = _bone_colour(bone_name, vertices[v], palette)
			arrays[Mesh.ARRAY_COLOR] = colours
			var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
			dressed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
			dressed.surface_set_material(dressed.get_surface_count() - 1, material)
		_mesh_cache[palette_name] = dressed
	instance.mesh = _mesh_cache[palette_name]
	for surface in instance.mesh.get_surface_count():
		instance.set_surface_override_material(surface, null)

static func flat_material(colour: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metallic
	return material

## Queues a primitive that follows a bone, positioned in model rest space.
func _gear(bone_name: String, mesh: Mesh, position_in_model: Vector3, colour: Color, scale_by := Vector3.ONE) -> void:
	if not _gear_parts.has(bone_name):
		_gear_parts[bone_name] = []
	var bone := skeleton.find_bone(bone_name)
	var at := skeleton.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis.from_scale(scale_by), position_in_model)
	_gear_parts[bone_name].append([mesh, at, colour])

## One mesh per bone keeps each character to a handful of draw calls.
func _attach_gear() -> void:
	for bone_name in _gear_parts:
		var attachment := BoneAttachment3D.new()
		attachment.bone_name = bone_name
		skeleton.add_child(attachment)
		var instance := MeshInstance3D.new()
		instance.mesh = Batcher.paint(_gear_parts[bone_name])
		instance.material_override = Batcher.painted_material()
		attachment.add_child(instance)
	_gear_parts.clear()

func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

func _ball(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	return mesh

func _add_gear() -> void:
	var p: Dictionary = PALETTES[palette_name]
	var cap := _ball(0.108)
	cap.is_hemisphere = true
	cap.height = 0.108
	_gear("DEF-head", cap, Vector3(0, 1.735, -0.005), p.cap, Vector3(1.0, 0.95, 1.12))
	for side in [-1.0, 1.0]:
		_gear("DEF-head", _ball(0.016), Vector3(side * 0.036, 1.70, 0.093), Color(0.92, 0.9, 0.86))
		_gear("DEF-head", _ball(0.008), Vector3(side * 0.036, 1.70, 0.108), Color(0.05, 0.025, 0.01))
		_gear("DEF-head", _box(Vector3(0.042, 0.009, 0.012)), Vector3(side * 0.036, 1.724, 0.102), Color(0.04, 0.02, 0.01))
	_gear("DEF-head", _ball(0.018), Vector3(0, 1.672, 0.102), p.skin, Vector3(0.9, 1.2, 0.9))
	if palette_name == "operator":
		_gear("DEF-head", _box(Vector3(0.05, 0.013, 0.012)), Vector3(0, 1.632, 0.094), Color(0.2, 0.07, 0.06))
	else:
		_gear("DEF-head", _box(Vector3(0.125, 0.07, 0.04)), Vector3(0, 1.635, 0.075), Color(0.06, 0.06, 0.06) if palette_name == "warlord" else Color(0.14, 0.02, 0.02))
	_gear("DEF-spine.002", _box(Vector3(0.29, 0.27, 0.07)), Vector3(0, 1.29, 0.105), p.vest)
	_gear("DEF-spine.002", _box(Vector3(0.29, 0.31, 0.07)), Vector3(0, 1.30, -0.105), p.vest)
	for x in [-0.085, 0.0, 0.085]:
		_gear("DEF-spine.001", _box(Vector3(0.072, 0.10, 0.05)), Vector3(x, 1.125, 0.125), p.vest.lightened(0.1))
	if palette_name == "operator":
		var stripes := [Color(0.0, 0.45, 0.25), Color(0.95, 0.95, 0.92), Color(0.0, 0.45, 0.25)]
		for i in 3:
			_gear("DEF-spine.002", _box(Vector3(0.034, 0.062, 0.008)), Vector3(-0.034 + i * 0.034, 1.36, -0.145), stripes[i])

# ----------------------------------------------------------------- animation

func _clip(clip_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node

func _upper_body_filter(node: AnimationNode, from_bones: Array = ["DEF-spine.001"]) -> void:
	node.filter_enabled = true
	for i in skeleton.get_bone_count():
		var walker := i
		while walker >= 0:
			if from_bones.has(skeleton.get_bone_name(walker)):
				node.set_filter_path(NodePath("Rig/Skeleton3D:" + skeleton.get_bone_name(i)), true)
				break
			walker = skeleton.get_bone_parent(walker)

func _build_tree(model: Node3D) -> void:
	var tree := AnimationNodeBlendTree.new()
	var moves := {"idle": "Idle", "walk": "Walk", "jog": "Jog_Fwd", "sprint": "Sprint", "crouch": "Crouch_Fwd", "crouch_idle": "Crouch_Idle", "air": "Jump", "drive": "Driving"}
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
	_upper_body_filter(ready, ["DEF-shoulder.L", "DEF-shoulder.R"])
	tree.add_node("ready_pose", _clip("Pistol_Aim_Down"))
	tree.add_node("ready", ready)
	tree.connect_node("ready", 0, "speed")
	tree.connect_node("ready", 1, "ready_pose")

	var aim := AnimationNodeBlend2.new()
	_upper_body_filter(aim)
	tree.add_node("aim_pose", _clip("Pistol_Aim_Neutral"))
	tree.add_node("aim", aim)
	tree.connect_node("aim", 0, "ready")
	tree.connect_node("aim", 1, "aim_pose")

	var previous := "aim"
	for entry in [["shoot", "Pistol_Shoot", 0.02, 0.08], ["reload", "Pistol_Reload", 0.1, 0.2], ["melee", "Punch_Cross", 0.05, 0.15], ["hit", "Hit_Chest", 0.04, 0.12]]:
		var shot := AnimationNodeOneShot.new()
		shot.fadein_time = entry[2]
		shot.fadeout_time = entry[3]
		_upper_body_filter(shot)
		tree.add_node(entry[0], shot)
		tree.add_node("clip_" + entry[0], _clip(entry[1]))
		tree.connect_node(entry[0], 0, previous)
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
	tree.add_node("clip_death", _clip("Death01"))
	tree.connect_node("life", 0, previous)
	tree.connect_node("life", 1, "clip_death")
	tree.connect_node("output", 0, "life")

	_tree = AnimationTree.new()
	_tree.tree_root = tree
	model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	_tree.active = true
	_tree.set("parameters/loco/transition_request", "idle")
	_tree.set("parameters/life/transition_request", "alive")
	_tree.set("parameters/body/transition_request", "normal")
	_tree.set("parameters/pose_speed/scale", 0.0)

func _full_name(clip: String) -> String:
	return "parkour/" + clip if _player.has_animation("parkour/" + clip) else clip

## Stops the animation of characters too far away to matter.
func set_animated(on: bool) -> void:
	if _ara_mode:
		if on:
			if not _player.is_playing():
				_player.play(_current_animation if _current_animation != "" else "Idle")
		else:
			_player.pause()
		return
	if _tree.active != on:
		_tree.active = on

func clip_length(clip: String) -> float:
	if _ara_mode:
		var resolved := _ara_clip_name(clip)
		return _player.get_animation(resolved).length if _player.has_animation(resolved) else 1.0
	return _player.get_animation(_full_name(clip)).length

## Holds a parkour clip at the given time. The weapon is slung meanwhile.
func pose(clip: String, at: float) -> void:
	if _ara_mode:
		if is_dead:
			return
		posing = clip
		_ara_pose_override = true
		gun.visible = false
		set_aim(0.0, 0.0, 0.0)
		_aim_weight = 0.0
		var resolved := _ara_clip_name(clip)
		if not _player.has_animation(resolved):
			return
		if posing != clip:
			posing = clip
			_current_animation = resolved
			_player.play(resolved, 0.02)
		_player.seek(clampf(at, 0.0, _player.get_animation(resolved).length - 0.001), true)
		return
	if is_dead:
		return
	if posing != clip:
		if posing == "":
			_tree.set("parameters/body/transition_request", "parkour")
		posing = clip
		_tree.set("parameters/poses/transition_request", clip)
		gun.visible = false
		set_aim(0.0, 0.0, 0.0)
		_aim_weight = 0.0
		locomotion = ""
	_tree.set("parameters/pose_seek/seek_request", clampf(at, 0.0, clip_length(clip) - 0.001))

func end_pose() -> void:
	if _ara_mode:
		if posing != "":
			posing = ""
			_current_animation = ""
			locomotion = ""
			_ara_pose_override = false
			gun.visible = true
		return
	if posing == "":
		return
	posing = ""
	gun.visible = true
	_tree.set("parameters/body/transition_request", "normal")

## speed is metres per second along the ground.
func set_locomotion(state: String, speed: float, backwards := false) -> void:
	if _ara_mode:
		var clip := "Idle" if state == "idle" else ("Walk backwards" if backwards else ("Walk" if state == "walk" else "Run"))
		if clip != locomotion:
			locomotion = clip
			_play_ara_animation(clip)
		_speed_scale = clampf(speed / (1.5 if state == "walk" else 5.0), 0.65, 1.55) if speed > 0.2 else 1.0
		_player.speed_scale = _speed_scale
		return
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
	if _ara_mode:
		if is_dead:
			return
		_ara_animate_motion(body, velocity, aim_yaw, pitch, aiming, crouched, grounded, delta)
		return
	if is_dead:
		return
	var planar := Vector2(velocity.x, velocity.z)
	var speed := planar.length()
	var moving := speed > 0.2
	var face := body.rotation.y
	var backwards := false
	if moving:
		face = atan2(-velocity.x, -velocity.z)
		if aiming and absf(wrapf(aim_yaw - face, -PI, PI)) > 1.75:
			face += PI
			backwards = true
	elif aiming:
		face = aim_yaw
	body.rotation.y = lerp_angle(body.rotation.y, face, minf(1.0, delta * (16.0 if aiming else 10.0)))
	var state := "idle"
	if not grounded:
		state = "air"
	elif crouched:
		state = "crouch" if moving else "crouch_idle"
	elif moving:
		state = "walk" if speed < 2.6 else ("jog" if speed < 5.4 else "sprint")
	set_locomotion(state, speed, backwards)
	_ready_target = 0.0 if state == "sprint" else 1.0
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
	if _ara_mode:
		_ara_pose_override = true
		_play_ara_animation("Rifle fire (single)", true, 0.035)
	else:
		_one_shot("shoot")

func reload() -> void:
	if _ara_mode:
		_ara_pose_override = true
		_play_ara_animation("Rifle reload", true, 0.08)
	else:
		_one_shot("reload")

func is_reload_animating() -> bool:
	if _ara_mode:
		return _player.current_animation == "Rifle reload" and _player.is_playing()
	return bool(_tree.get("parameters/reload/active"))

func melee() -> void:
	if _ara_mode:
		_ara_pose_override = true
		_play_ara_animation("Punch combo (jab_ cross_ hook)", true, 0.06)
	else:
		_one_shot("melee")

func hit() -> void:
	if _ara_mode:
		_ara_pose_override = true
		_play_ara_animation("Rifle hit from front", true, 0.04)
	else:
		_one_shot("hit")

func die() -> void:
	end_pose()
	if _ara_mode:
		is_dead = true
		_ara_pose_override = true
		_aim_target = 0.0
		if _modifier != null:
			_modifier.active = false
		_play_ara_animation("Rifle death (fall forward)", true, 0.08)
		return
	is_dead = true
	_aim_target = 0.0
	_aim_weight = 0.0
	_modifier.active = false
	_tree.set("parameters/speed/scale", 1.0)
	_tree.set("parameters/life/transition_request", "dead")

func revive() -> void:
	if _ara_mode:
		is_dead = false
		_ara_pose_override = false
		posing = ""
		if _modifier != null:
			_modifier.active = true
		locomotion = ""
		_play_ara_animation("Idle", true, 0.08)
		return
	is_dead = false
	_modifier.active = true
	_tree.set("parameters/life/transition_request", "alive")
	locomotion = ""
	set_locomotion("idle", 0.0)

func _process(delta: float) -> void:
	if _ara_mode:
		if _ara_pose_override and posing == "" and not is_dead and not _player.is_playing():
			_ara_pose_override = false
			locomotion = ""
		if is_dead:
			return
		_aim_weight = move_toward(_aim_weight, _aim_target, delta * 8.0)
		_recoil = move_toward(_recoil, 0.0, delta * 9.0)
		_ready_weight = move_toward(_ready_weight, _ready_target, delta * 6.0)
		if _modifier != null:
			_modifier.yaw = lerp_angle(_modifier.yaw, _aim_yaw * _aim_weight, minf(1.0, delta * 14.0))
			_modifier.pitch = lerpf(_modifier.pitch, _aim_pitch * _aim_weight + _recoil * 0.05, minf(1.0, delta * 20.0))
		return
	if is_dead:
		return
	_aim_weight = move_toward(_aim_weight, _aim_target, delta * 8.0)
	_recoil = move_toward(_recoil, 0.0, delta * 9.0)
	_ready_weight = move_toward(_ready_weight, _ready_target, delta * 6.0)
	_tree.set("parameters/ready/blend_amount", _ready_weight)
	_tree.set("parameters/aim/blend_amount", _aim_weight)
	_modifier.yaw = lerp_angle(_modifier.yaw, _aim_yaw * _aim_weight, minf(1.0, delta * 14.0))
	_modifier.pitch = lerpf(_modifier.pitch, _aim_pitch * _aim_weight + _recoil * 0.05, minf(1.0, delta * 20.0))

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
	if _gun_parent != null:
		_gun_parent.add_child(gun)
	else:
		add_child(gun)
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

## Held in the right hand; while aiming the barrel is levelled along the aim.
func _place_gun() -> void:
	if gun == null or not is_inside_tree():
		return
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(_hand)
	var hand_basis := hand.basis.orthonormalized()
	# The hand bone's +Y runs along the fingers.
	var carried := Basis.looking_at(hand_basis.y, Vector3.UP if absf(hand_basis.y.y) < 0.95 else Vector3.FORWARD, true)
	var grip := hand.origin + hand_basis.y * 0.075
	var basis_out := carried
	if _aim_weight > 0.01 and not is_dead:
		var body := global_transform.basis.orthonormalized()
		var direction := body * (Basis(Vector3.UP, _modifier.yaw) * Basis(Vector3.RIGHT, _modifier.pitch) * Vector3.FORWARD)
		var aimed := Basis.looking_at(direction, Vector3.UP, true)
		basis_out = Basis(carried.get_rotation_quaternion().slerp(aimed.get_rotation_quaternion(), _aim_weight))
	gun.global_transform = Transform3D(basis_out, grip - basis_out.z * _recoil * 0.045)
