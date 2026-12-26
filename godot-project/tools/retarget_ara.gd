extends SceneTree
## Retargets the game's parkour and fighting clips (authored on the Quaternius
## rig) onto each Ara character, so their timing stays exactly what parkour.gd
## and combat.gd are synced to. Run after the characters are imported:
##   godot --headless --path godot-project -s tools/retarget_ara.gd

const SOURCE := "res://assets/characters/AnimationLibrary_Godot_Standard.gltf"
const PARKOUR := "res://assets/parkour/parkour_library.res"
const OUT := "res://assets/parkour/ara/%s.res"
const NAMES := ["Mija", "Bala", "Tunde", "Kola"]
const CLIPS := ["StepUp", "SafetyVault", "ClimbUp_1m", "ClimbUp_2m", "Slide_Start", "Slide_Loop", "Slide_Exit", "Roll",
	"Punch_Jab", "Punch_Cross", "Hit_Chest", "Hit_Head", "Melee_Knee", "Melee_Uppercut", "KipUp"]
const FPS := 30.0
const Authored := preload("res://tools/authored_ara.gd")

## Source bone -> [Ara bone, source child, Ara child]. Limbs are lined up by the
## direction of the bone, because the two rest poses differ (T against A).
static func bone_map() -> Dictionary:
	var map := {"DEF-hips": ["Hips"], "DEF-spine.001": ["Spine"], "DEF-spine.002": ["Spine1"], "DEF-spine.003": ["Spine2"], "DEF-neck": ["Neck"], "DEF-head": ["Head"]}
	for pair in [["L", "Left"], ["R", "Right"]]:
		var s: String = "." + pair[0]
		var t: String = pair[1]
		map["DEF-shoulder" + s] = [t + "Shoulder"]
		map["DEF-upper_arm" + s] = [t + "Arm", "DEF-forearm" + s, t + "ForeArm"]
		map["DEF-forearm" + s] = [t + "ForeArm", "DEF-hand" + s, t + "Hand"]
		map["DEF-hand" + s] = [t + "Hand", "DEF-f_middle.01" + s, t + "HandMiddle1"]
		map["DEF-thigh" + s] = [t + "UpLeg", "DEF-shin" + s, t + "Leg"]
		map["DEF-shin" + s] = [t + "Leg", "DEF-foot" + s, t + "Foot"]
		map["DEF-foot" + s] = [t + "Foot"]
		map["DEF-toe" + s] = [t + "ToeBase"]
		for finger in [["thumb", "Thumb"], ["f_index", "Index"], ["f_middle", "Middle"], ["f_ring", "Ring"], ["f_pinky", "Pinky"]]:
			for joint in [1, 2, 3]:
				var from := "DEF-%s.0%d%s" % [finger[0], joint, s]
				var to := "%sHand%s%d" % [t, finger[1], joint]
				if joint < 3:
					map[from] = [to, "DEF-%s.0%d%s" % [finger[0], joint + 1, s], "%sHand%s%d" % [t, finger[1], joint + 1]]
				else:
					map[from] = [to]
	return map

func _initialize() -> void:
	var source_scene: Node = load(SOURCE).instantiate()
	var source: Skeleton3D = source_scene.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = source_scene.find_children("*", "AnimationPlayer", true, false)[0]
	player.add_animation_library("parkour", load(PARKOUR))
	DirAccess.make_dir_recursive_absolute("res://assets/parkour/ara")
	var failed := false
	for who: String in NAMES:
		var scene: Node3D = load("res://assets/characters/ara/%s.glb" % who).instantiate()
		var target: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
		var library := _retarget(source, player, target, String(scene.get_path_to(target)))
		var own: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
		Authored.new(scene, target, own, library, who).build()
		failed = ResourceSaver.save(library, OUT % who, ResourceSaver.FLAG_COMPRESS) != OK or failed
		print("retargeted ", library.get_animation_list().size(), " clips for ", who)
		scene.free()
	source_scene.free()
	quit(1 if failed else 0)

func _retarget(source: Skeleton3D, player: AnimationPlayer, target: Skeleton3D, path: String) -> AnimationLibrary:
	var from_of := {}   # target bone index -> source bone index
	var align := {}     # target bone index -> rest pose correction
	var map := bone_map()
	for name: String in map:
		var entry: Array = map[name]
		var s := source.find_bone(name)
		var t := target.find_bone(entry[0])
		assert(s >= 0 and t >= 0, name)
		from_of[t] = s
		align[t] = Basis()
		if entry.size() > 1:
			var have := (target.get_bone_global_rest(target.find_bone(entry[2])).origin - target.get_bone_global_rest(t).origin).normalized()
			var want := (source.get_bone_global_rest(source.find_bone(entry[1])).origin - source.get_bone_global_rest(s).origin).normalized()
			align[t] = Basis(Quaternion(have, want))
	# Finger tips take the same correction as the joint above them.
	for t: int in from_of:
		var parent := target.get_bone_parent(t)
		if target.get_bone_name(t).ends_with("3") and align.has(parent):
			align[t] = align[parent]

	var hips := target.find_bone("Hips")
	var scale := target.get_bone_global_rest(hips).origin.y / source.get_bone_global_rest(source.find_bone("DEF-hips")).origin.y
	var library := AnimationLibrary.new()
	for clip: String in CLIPS:
		var full := "parkour/" + clip if player.has_animation("parkour/" + clip) else clip
		var animation := player.get_animation(full)
		assert(animation != null, clip)
		var rotations := {}
		var positions := {}
		for i in animation.get_track_count():
			var bone := String(animation.track_get_path(i)).get_slice(":", 1)
			if animation.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				rotations[bone] = i
			elif animation.track_get_type(i) == Animation.TYPE_POSITION_3D:
				positions[bone] = i
		var out := Animation.new()
		out.length = animation.length
		if clip.ends_with("_Loop"):
			out.loop_mode = Animation.LOOP_LINEAR
		var tracks := {}
		for t: int in from_of:
			tracks[t] = out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(tracks[t], NodePath(path + ":" + target.get_bone_name(t)))
		var hips_track := out.add_track(Animation.TYPE_POSITION_3D)
		out.track_set_path(hips_track, NodePath(path + ":Hips"))
		var steps := int(ceil(animation.length * FPS))
		for step in steps + 1:
			var time := minf(step / FPS, animation.length)
			var poses: Array[Transform3D] = []
			for i in source.get_bone_count():
				var bone := source.get_bone_name(i)
				var local := source.get_bone_rest(i)
				if rotations.has(bone):
					local.basis = Basis(animation.rotation_track_interpolate(rotations[bone], time))
				if positions.has(bone):
					local.origin = animation.position_track_interpolate(positions[bone], time)
				var parent := source.get_bone_parent(i)
				poses.append(local if parent < 0 else poses[parent] * local)
			var made: Array[Basis] = []
			for t in target.get_bone_count():
				var parent := target.get_bone_parent(t)
				var parent_basis := Basis() if parent < 0 else made[parent]
				if not from_of.has(t):
					made.append(parent_basis * target.get_bone_rest(t).basis.orthonormalized())
					continue
				var s: int = from_of[t]
				var delta := poses[s].basis.orthonormalized() * source.get_bone_global_rest(s).basis.orthonormalized().inverse()
				var global: Basis = (delta * (align[t] as Basis) * target.get_bone_global_rest(t).basis.orthonormalized()).orthonormalized()
				made.append(global)
				out.rotation_track_insert_key(tracks[t], time, (parent_basis.inverse() * global).orthonormalized().get_rotation_quaternion())
				if t == hips:
					var moved := (poses[s].origin - source.get_bone_global_rest(s).origin) * scale
					var wanted := target.get_bone_global_rest(t).origin + moved
					var parent_origin := Vector3.ZERO if parent < 0 else target.get_bone_global_rest(parent).origin
					out.position_track_insert_key(hips_track, time, parent_basis.inverse() * (wanted - parent_origin))
		library.add_animation(clip, out)
	return library
