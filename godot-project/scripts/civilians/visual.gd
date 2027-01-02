extends Node3D
class_name CivilianVisual
## One civilian's body: an Ara character with the clips they all share.

const FOLDER := "res://assets/civilians/%s.glb"
## The one file that still carries the animations.
const CLIPS_IN := "Chidi"
const ONCE := ["Knockdown", "Wave", "Sit down", "Stand up", "Point", "Handshake"]
## Ara's clip names by the short names the brain uses.
const NAMES := {"idle": "Idle", "walk": "Walk", "run": "Run", "look": "Look around", "talk": "Talk with gestures", "phone": "Phone call",
	"sweep": "Sweep", "sit_down": "Sit down", "sit": "Sit idle", "stand": "Stand up", "wave": "Wave", "cover": "Take cover", "cower": "Cover idle",
	"handshake": "Handshake", "lean": "Lean on wall", "carry_idle": "Head load idle", "carry_walk": "Head load walk", "fall": "Knockdown",
	"text": "Texting", "point": "Point", "cry": "Cry"}
## Standing heights in metres.
const HEIGHT := {"Amaka": 1.68, "Chidi": 1.79, "Mama_Ronke": 1.63, "Baba_Sule": 1.7, "Ngozi": 1.72, "Emeka": 1.75, "Officer_Musa": 1.83,
	"Guard_Okon": 1.77, "Nurse_Funmi": 1.66, "Bayo_Mechanic": 1.76, "Ifeanyi_Builder": 1.8, "Tope_Rider": 1.76, "Zainab_Student": 1.58,
	"Iya_Bisi_Trader": 1.6, "Aunty_Kemi": 1.67, "Alhaji_Bello": 1.78}

static var _library: AnimationLibrary
static var _hip_height := 1.0
static var _fitted := {}

var who := ""
var player: AnimationPlayer
var clip := ""
var _known := {}

func _init(name_of := "Chidi") -> void:
	who = name_of

## Clip names as the file has them, found whatever their spelling.
static func plain(text: String) -> String:
	return text.to_lower().replace("_", "").replace(" ", "").replace("-", "")

static func _load_library() -> void:
	if _library != null:
		return
	var source: Node3D = (load(FOLDER % CLIPS_IN) as PackedScene).instantiate()
	var from: AnimationPlayer = source.find_children("*", "AnimationPlayer", true, false)[0]
	var skeleton: Skeleton3D = source.find_children("*", "Skeleton3D", true, false)[0]
	_hip_height = skeleton.get_bone_global_rest(skeleton.find_bone("Hips")).origin.y
	_library = AnimationLibrary.new()
	for name_of in from.get_animation_list():
		_library.add_animation(name_of, from.get_animation(name_of))
	source.free()

## The shared clips refitted to this body: only the hips travel, and they
## travel as far as this body's legs are long.
func _fit(skeleton: Skeleton3D) -> AnimationLibrary:
	if _fitted.has(who):
		return _fitted[who]
	var share := skeleton.get_bone_global_rest(skeleton.find_bone("Hips")).origin.y / _hip_height
	var library := AnimationLibrary.new()
	for name_of in _library.get_animation_list():
		var copy: Animation = _library.get_animation(name_of).duplicate()
		for track in range(copy.get_track_count() - 1, -1, -1):
			var path := String(copy.track_get_path(track))
			if copy.track_get_type(track) == Animation.TYPE_SCALE_3D:
				copy.remove_track(track)
			elif copy.track_get_type(track) == Animation.TYPE_POSITION_3D:
				if not path.ends_with(":Hips"):
					copy.remove_track(track)
					continue
				for key in copy.track_get_key_count(track):
					copy.track_set_key_value(track, key, (copy.track_get_key_value(track, key) as Vector3) * share)
		var once := false
		for word: String in ONCE:
			once = once or plain(String(name_of)).begins_with(plain(word))
		copy.loop_mode = Animation.LOOP_NONE if once else Animation.LOOP_LINEAR
		library.add_animation(name_of, copy)
	_fitted[who] = library
	return library

func _ready() -> void:
	_load_library()
	var model: Node3D = (load(FOLDER % who) as PackedScene).instantiate()
	model.rotation.y = PI
	add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var top := skeleton.get_bone_global_rest(skeleton.find_bone("HeadTop_End")).origin.y
	model.scale = Vector3.ONE * (float(HEIGHT[who]) / top)
	var found := model.find_children("*", "AnimationPlayer", true, false)
	if found.is_empty():
		player = AnimationPlayer.new()
		model.add_child(player)
		player.root_node = player.get_path_to(model)
	else:
		player = found[0]
		player.stop()
		for library in player.get_animation_library_list():
			player.remove_animation_library(library)
	player.add_animation_library("", _fit(skeleton))
	for name_of in player.get_animation_list():
		for short: String in NAMES:
			if plain(name_of).begins_with(plain(NAMES[short])) and not _known.has(short):
				_known[short] = name_of
	for mesh: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		mesh.visibility_range_end = 120.0
	play(clip if clip != "" else "idle")

func has_clip(short: String) -> bool:
	return _known.has(short)

func play(short: String, speed := 1.0) -> void:
	clip = short
	if player == null or not _known.has(short):
		return
	player.speed_scale = speed
	if player.current_animation != _known[short]:
		player.play(_known[short], 0.25)

## Held still when too far off to tell.
func animate(on: bool) -> void:
	if player:
		player.active = on
