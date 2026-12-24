extends SceneTree
## Builds assets/parkour/parkour_library.res: the parkour clips of Quaternius'
## Universal Animation Library 2 (CC0), retargeted onto the game's rig.
## Source: UAL2.glb ("Unreal-Godot" folder of the pack, quaternius.com). Run:
##   godot --headless --path godot-project -s tools/build_parkour_library.gd -- /path/to/UAL2.glb

const TARGET := "res://assets/characters/AnimationLibrary_Godot_Standard.gltf"
const OUT := "res://assets/parkour/parkour_library.res"
const CLIPS := ["StepUp", "SafetyVault", "ClimbUp_1m", "ClimbUp_2m", "Slide_Start", "Slide_Loop", "Slide_Exit", "WallRun_L_Loop", "WallRun_R_Loop",
	"Melee_Hook", "Melee_Knee", "Melee_Uppercut", "Hit_Knockback", "KipUp"]
const FPS := 30.0

func source_name(bone: String) -> String:
	var side := ""
	var base := bone.trim_prefix("DEF-")
	if base.ends_with(".L") or base.ends_with(".R"):
		side = "_" + base.right(1).to_lower()
		base = base.left(-2)
	var direct := {"hips": "pelvis", "spine.001": "spine_01", "spine.002": "spine_02", "spine.003": "spine_03", "neck": "neck_01", "head": "Head", "shoulder": "clavicle", "upper_arm": "upperarm", "forearm": "lowerarm", "hand": "hand", "thigh": "thigh", "shin": "calf", "foot": "foot", "toe": "ball", "root": "root"}
	if direct.has(base):
		return direct[base] + side
	var parts := base.trim_prefix("f_").split(".")
	return "%s_%s%s" % [parts[0], parts[1], side]

func _initialize() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(OS.get_cmdline_user_args()[0], state) != OK:
		push_error("cannot read source")
		quit(1)
		return
	var source_scene := doc.generate_scene(state)
	var target_scene: Node = load(TARGET).instantiate()
	var source: Skeleton3D = source_scene.find_children("*", "Skeleton3D", true, false)[0]
	var target: Skeleton3D = target_scene.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = source_scene.find_children("*", "AnimationPlayer", true, false)[0]
	var library := AnimationLibrary.new()
	for clip in CLIPS:
		var animation := player.get_animation(clip)
		assert(animation != null, clip)
		var rotation_tracks := {}
		var position_tracks := {}
		for t in animation.get_track_count():
			var bone := String(animation.track_get_path(t)).get_slice(":", 1)
			if animation.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				rotation_tracks[bone] = t
			elif animation.track_get_type(t) == Animation.TYPE_POSITION_3D:
				position_tracks[bone] = t
		var out := Animation.new()
		out.length = animation.length
		if clip.ends_with("_Loop"):
			out.loop_mode = Animation.LOOP_LINEAR
		var out_rotation := []
		for i in target.get_bone_count():
			var track := out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(track, NodePath("Rig/Skeleton3D:" + target.get_bone_name(i)))
			out_rotation.append(track)
		var hips := target.find_bone("DEF-hips")
		var hips_track := out.add_track(Animation.TYPE_POSITION_3D)
		out.track_set_path(hips_track, NodePath("Rig/Skeleton3D:DEF-hips"))
		var steps := int(ceil(animation.length * FPS))
		for step in steps + 1:
			var time := minf(step / FPS, animation.length)
			# Source global poses for this instant.
			var poses: Array[Transform3D] = []
			for i in source.get_bone_count():
				var bone := source.get_bone_name(i)
				var local := source.get_bone_rest(i)
				if rotation_tracks.has(bone):
					local.basis = Basis(animation.rotation_track_interpolate(rotation_tracks[bone], time))
				if position_tracks.has(bone):
					local.origin = animation.position_track_interpolate(position_tracks[bone], time)
				var parent := source.get_bone_parent(i)
				poses.append(local if parent < 0 else poses[parent] * local)
			var made: Array[Basis] = []
			var origins: Array[Vector3] = []
			for i in target.get_bone_count():
				var from := source.find_bone(source_name(target.get_bone_name(i)))
				assert(from >= 0, target.get_bone_name(i))
				var delta := poses[from].basis.orthonormalized() * source.get_bone_global_rest(from).basis.orthonormalized().inverse()
				var global := (delta * target.get_bone_global_rest(i).basis.orthonormalized()).orthonormalized()
				var parent := target.get_bone_parent(i)
				var parent_basis := Basis() if parent < 0 else made[parent]
				made.append(global)
				out.rotation_track_insert_key(out_rotation[i], time, (parent_basis.inverse() * global).orthonormalized().get_rotation_quaternion())
				if i == hips:
					var moved := poses[from].origin - source.get_bone_global_rest(from).origin
					var wanted := target.get_bone_global_rest(i).origin + moved
					var parent_origin := target.get_bone_global_rest(parent).origin
					out.position_track_insert_key(hips_track, time, parent_basis.inverse() * (wanted - parent_origin))
		library.add_animation(clip, out)
		print("  ", clip, "  ", snappedf(out.length, 0.01), " s")
	var error := ResourceSaver.save(library, OUT, ResourceSaver.FLAG_COMPRESS)
	print("saved ", OUT, " ", error_string(error))
	source_scene.free()
	target_scene.free()
	quit(0 if error == OK else 1)
