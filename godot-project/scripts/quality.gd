extends RefCounted
class_name Quality
## Graphics settings. Phones start on LOW; the choice is remembered.

const PATH := "user://graphics.cfg"

static var low := false
static var _loaded := false

static func load_choice() -> void:
	if _loaded:
		return
	_loaded = true
	low = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		low = file.get_value("graphics", "low", low)

static func save_choice() -> void:
	var file := ConfigFile.new()
	file.set_value("graphics", "low", low)
	file.save(PATH)

static func apply(game: Node) -> void:
	var viewport := game.get_viewport()
	viewport.scaling_3d_scale = 0.75 if low else 1.0
	# A slow phone must not fall further behind by simulating more steps.
	Engine.max_physics_steps_per_frame = 4 if low else 8
	for node in game.find_children("*", "WorldEnvironment", true, false):
		var environment: Environment = node.environment
		environment.glow_enabled = not low
		environment.ambient_light_energy = 0.95 if low else 0.8
	for node in game.find_children("*", "DirectionalLight3D", true, false):
		if node.name == "Late_Afternoon_Sun":
			node.shadow_enabled = not low
		else:
			node.visible = not low
	for material: StandardMaterial3D in game.scenery_materials():
		if not material.has_meta("full"):
			material.set_meta("full", [material.normal_enabled, material.roughness_texture, material.shading_mode, material.texture_filter])
		var full: Array = material.get_meta("full")
		material.normal_enabled = full[0] and not low
		material.roughness_texture = null if low else full[1]
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if low else full[2]
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if low else full[3]
	game.get_tree().call_group("blob_shadows", "set_visible", low)
