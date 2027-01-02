extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ENEMY_SCRIPT = preload("res://scripts/enemy.gd")
const VEHICLE_SCRIPT = preload("res://scripts/vehicle.gd")
const CAPTIVE_SPOT := Vector3(-6.0, 0.05, -44.0)
const HUD_SCRIPT = preload("res://scripts/hud.gd")
const VEHICLE_HUD_SCRIPT = preload("res://scripts/vehicle_hud.gd")
const ALIMOSHO_HOUSE_SCENE = preload("res://assets/blender/Alimosho_Compound_v10.glb")

var player: UrbanPlayer
var car: UrbanCoupe
var hud: UrbanHUD
var vehicle_hud: VehicleHUD
var enemies: Array[RaiderAI] = []
var mission: Mission
var drone: ReconDrone
var holo_map: HoloMap
var cover_points: Array = []
var navigation_region: NavigationRegion3D
var _materials: Dictionary = {}

func _ready() -> void:
	_setup_input()
	_setup_world_environment()
	_load_materials()
	_build_district_ground()
	_build_road_network()
	_build_buildings()
	_spawn_alimosho_houses()
	_build_street_props()
	_build_combat_cover()
	_build_parkour_yard()
	_bake_navigation()
	_spawn_player()
	_spawn_car()
	_spawn_enemies()
	_spawn_recon_gear()
	_spawn_hud()
	_link_fighters()
	_start_mission()
	_open_gate()
	# Show the first playable frame before doing CPU-heavy scenery batching.
	call_deferred("_optimise_after_first_frame")

## Mission 1: beat the raiders and get their hostage out.
func _start_mission() -> void:
	var captive := Captive.new()
	captive.player = player
	captive.position = CAPTIVE_SPOT
	captive.rotation.y = PI
	add_child(captive)
	mission = Mission.new()
	mission.number = 1
	mission.title = "Alimosho: take the street back"
	mission.player = player
	mission.hud = hud
	mission.captive = captive
	add_child(mission)

## The road to the waterfront, at the south end of the main road.
func _open_gate() -> void:
	if not Travel.open():
		return
	var gate := DistrictGate.new()
	gate.name = "Waterfront_Gate"
	gate.player = player
	gate.leads_to = Travel.WATERFRONT
	# Mission 2 is over there: the road opens when mission 1 is done.
	gate.locked = not Progress.done(1)
	gate.title = "FINISH MISSION 1" if gate.locked else "LAGOS WATERFRONT"
	mission.completed.connect(func(_stars: int): gate.open_up("LAGOS WATERFRONT"))
	gate.position = Vector3(0, 0, -57)
	add_child(gate)
	# Back from the waterfront, you step out beside the gate you left by.
	if not Travel.carried.is_empty():
		player.global_position = Vector3(0, 0.2, -50)
		player.reset_fall()
	Travel.arrive(player)

func _optimise_after_first_frame() -> void:
	await get_tree().process_frame
	if is_inside_tree():
		_optimise()

## Tell each fighter who it can hit.
func _link_fighters() -> void:
	for enemy: RaiderAI in enemies:
		player.fighter.targets.append(enemy.fighter)
		enemy.fighter.targets.append(player.fighter)
		enemy.fighter.landed.connect(player.show_blow)

## Batch the scenery and apply the graphics setting.
func _optimise() -> void:
	Batcher.merge(self, [player, car, mission.captive] + enemies + [drone, holo_map, hud], 128.0)
	var wheels := car.find_children("*", "VehicleWheel3D", true, false)
	Batcher.merge(car, wheels)
	Quality.load_choice()
	Quality.apply(self)

func scenery_materials() -> Array:
	var found: Array = []
	for node in find_children("*", "MeshInstance3D", true, false):
		var material = node.material_override
		if material is StandardMaterial3D and node.name.begins_with("Batch") and not found.has(material):
			found.append(material)
	return found

func _setup_input() -> void:
	_add_key("move_forward", KEY_W)
	_add_key("move_forward", KEY_UP)
	_add_key("move_back", KEY_S)
	_add_key("move_back", KEY_DOWN)
	_add_key("move_left", KEY_A)
	_add_key("move_left", KEY_LEFT)
	_add_key("move_right", KEY_D)
	_add_key("move_right", KEY_RIGHT)
	_add_key("jump", KEY_SPACE)
	_add_key("slide", KEY_C)
	_add_key("interact", KEY_F)
	_add_key("reload", KEY_R)
	_add_key("melee", KEY_Q)
	_add_key("block", KEY_V)
	_add_key("dodge", KEY_C)
	_add_key("fire", KEY_ENTER)
	_add_key("scope", KEY_O)
	_add_key("kick", KEY_J)
	_add_key("clinch", KEY_K)
	_add_key("style", KEY_L)
	_add_key("disarm", KEY_U)
	_add_key("drone", KEY_G)
	_add_key("drone_scan", KEY_E)
	_add_key("holo_map", KEY_M)
	_add_key("brake", KEY_SPACE)

func _add_key(action_name: String, key_code: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for existing in InputMap.action_get_events(action_name):
		if existing is InputEventKey and existing.keycode == key_code:
			return
	var event := InputEventKey.new()
	event.keycode = key_code
	event.physical_keycode = key_code
	InputMap.action_add_event(action_name, event)

func _setup_world_environment() -> void:
	var world_env := WorldEnvironment.new()
	world_env.name = "District_Atmosphere"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.19, 0.35, 0.49)
	sky_material.sky_horizon_color = Color(0.76, 0.78, 0.72)
	sky_material.ground_bottom_color = Color(0.14, 0.16, 0.15)
	sky_material.ground_horizon_color = Color(0.47, 0.48, 0.43)
	sky_material.sun_angle_max = 18.0
	sky_material.use_debanding = true
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 0.72
	environment.ambient_light_energy = 0.8
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.92
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.62, 0.69, 0.7)
	environment.fog_density = 0.0018
	environment.glow_enabled = true
	environment.glow_intensity = 0.28
	world_env.environment = environment
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Late_Afternoon_Sun"
	sun.rotation_degrees = Vector3(-43, -31, 0)
	sun.light_color = Color(1.0, 0.84, 0.67)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 95.0
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "Sky_Fill"
	fill.rotation_degrees = Vector3(-22, 148, 0)
	fill.light_color = Color(0.53, 0.68, 0.81)
	fill.light_energy = 0.28
	fill.shadow_enabled = false
	add_child(fill)

func _load_materials() -> void:
	_materials["road"] = _pbr("Road001", "Road001_1K-JPG", Vector3(10, 14, 1), 0.0, 0.94)
	_materials["concrete"] = _pbr("Concrete036", "Concrete036_1K-JPG", Vector3(3, 5, 1), 0.0, 0.9)
	_materials["facade"] = _pbr("Facade021A", "Facade021A_1K-JPG", Vector3(2, 3, 1), 0.05, 0.66)
	_materials["brick"] = _pbr("Bricks061", "Bricks061_1K-JPG", Vector3(3, 3, 1), 0.0, 0.86)
	# World-space mapping keeps the ground from stretching along long slabs.
	for key in ["road", "concrete"]:
		_materials[key].uv1_triplanar = true
		_materials[key].uv1_world_triplanar = true
		_materials[key].uv1_scale = Vector3.ONE * 0.22
	# The raw concrete map washes out in full sun.
	_materials["concrete"].albedo_color = Color(0.62, 0.61, 0.59)
	_materials["glass"] = _mat(Color(0.1, 0.24, 0.29), 0.42, 0.2)
	_materials["dark_metal"] = _mat(Color(0.045, 0.06, 0.065), 0.68, 0.36)
	_materials["aged_metal"] = _mat(Color(0.13, 0.25, 0.22), 0.42, 0.4)
	_materials["lane"] = _mat(Color(0.88, 0.83, 0.7), 0.0, 0.5)
	_materials["kerb"] = _mat(Color(0.46, 0.46, 0.42), 0.0, 0.86)
	_materials["plaster"] = _mat(Color(0.62, 0.54, 0.43), 0.0, 0.83)
	_materials["wood"] = _mat(Color(0.3, 0.18, 0.1), 0.0, 0.9)
	_materials["foliage"] = _mat(Color(0.09, 0.27, 0.12), 0.0, 0.9)
	_materials["leaf"] = _mat(Color(0.21, 0.37, 0.13), 0.0, 0.9)
	_materials["sandbag"] = _mat(Color(0.48, 0.38, 0.23), 0.0, 0.96)
	_materials["sign"] = _mat(Color(0.78, 0.3, 0.08), 0.05, 0.56)
	_materials["warm"] = _mat(Color(1.0, 0.76, 0.43), 0.0, 0.32)
	_materials["rubber"] = _mat(Color(0.025, 0.03, 0.034), 0.0, 0.94)
	_materials["wheel"] = _mat(Color(0.13, 0.15, 0.16), 0.82, 0.28)

func _pbr(folder: String, prefix: String, tiling: Vector3, metallic: float, roughness: float) -> StandardMaterial3D:
	var base := "res://assets/materials/%s/%s" % [folder, prefix]
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(base + "_Color.jpg")
	material.uv1_scale = tiling
	material.metallic = metallic
	material.roughness = roughness
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var normal_path := base + "_NormalGL.jpg"
	if ResourceLoader.exists(normal_path):
		material.normal_enabled = true
		material.normal_texture = load(normal_path)
		material.normal_scale = 0.8
	var rough_path := base + "_Roughness.jpg"
	if ResourceLoader.exists(rough_path):
		material.roughness_texture = load(rough_path)
	var ao_path := base + "_AmbientOcclusion.jpg"
	if ResourceLoader.exists(ao_path):
		material.ao_enabled = true
		material.ao_texture = load(ao_path)
		material.ao_light_affect = 0.45
	return material

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.8) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material

func _box_mesh(parent: Node3D, mesh_name: String, pos: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)
	return instance

func _static_box(parent: Node3D, object_name: String, pos: Vector3, dimensions: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = object_name
	body.position = pos
	parent.add_child(body)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	body.add_child(collision)
	_box_mesh(body, object_name + "_Mesh", Vector3.ZERO, dimensions, material)
	body.set_meta("surface", _surface_of(material))
	return body

## What a bullet throws off a wall of this material.
func _surface_of(material: Material) -> String:
	for key: String in _materials:
		if _materials[key] == material:
			if "metal" in key or "zinc" in key or "steel" in key or key == "glass":
				return "metal"
			if key in ["wood", "brick"]:
				return key
	return "concrete"

func _cylinder(parent: Node3D, mesh_name: String, pos: Vector3, radius: float, height: float, material: Material, top_radius: float = -1.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)
	return instance

func _sphere(parent: Node3D, mesh_name: String, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	instance.mesh = mesh
	instance.position = pos
	instance.scale = size
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)
	return instance

func _build_district_ground() -> void:
	_static_box(self, "District_Base", Vector3(0, -0.76, 0), Vector3(132, 1.45, 136), _materials["concrete"])
	_static_box(self, "Main_Asphalt_Road", Vector3(0, -0.035, 0), Vector3(18, 0.12, 126), _materials["road"])
	_static_box(self, "Market_Cross_Street", Vector3(0, -0.03, 20), Vector3(116, 0.13, 13), _materials["road"])
	_static_box(self, "Warehouse_Access_Road", Vector3(0, -0.03, -31), Vector3(116, 0.13, 9), _materials["road"])
	_static_box(self, "West_Pavement", Vector3(-11.15, 0.065, 0), Vector3(4.3, 0.22, 126), _materials["concrete"])
	_static_box(self, "East_Pavement", Vector3(11.15, 0.065, 0), Vector3(4.3, 0.22, 126), _materials["concrete"])
	# Split so that no kerb crosses the main road.
	for side in [-1.0, 1.0]:
		_static_box(self, "Cross_Street_Walk_North", Vector3(side * 33.65, 0.065, 28.25), Vector3(48.7, 0.22, 2.7), _materials["concrete"])
		_static_box(self, "Cross_Street_Walk_South", Vector3(side * 33.65, 0.065, 11.75), Vector3(48.7, 0.22, 2.7), _materials["concrete"])

func _build_road_network() -> void:
	for z in range(-60, 61, 5):
		_box_mesh(self, "Center_Lane_Dash", Vector3(0, 0.038, z), Vector3(0.13, 0.025, 2.6), _materials["lane"])
		_box_mesh(self, "West_Edge_Line", Vector3(-8.3, 0.038, z), Vector3(0.08, 0.02, 2.8), _materials["lane"])
		_box_mesh(self, "East_Edge_Line", Vector3(8.3, 0.038, z), Vector3(0.08, 0.02, 2.8), _materials["lane"])
		_box_mesh(self, "West_Kerb", Vector3(-9.05, 0.17, z), Vector3(0.28, 0.32, 3.85), _materials["kerb"])
		_box_mesh(self, "East_Kerb", Vector3(9.05, 0.17, z), Vector3(0.28, 0.32, 3.85), _materials["kerb"])
		_box_mesh(self, "West_Pavement_Joint", Vector3(-11.2, 0.19, z + 1.92), Vector3(4.0, 0.01, 0.035), _materials["dark_metal"])
		_box_mesh(self, "East_Pavement_Joint", Vector3(11.2, 0.19, z + 1.92), Vector3(4.0, 0.01, 0.035), _materials["dark_metal"])
	for i in range(-4, 5):
		_box_mesh(self, "Zebra_Crossing_North", Vector3(i * 1.85, 0.045, 27.7), Vector3(1.05, 0.025, 4.0), _materials["lane"])
		_box_mesh(self, "Zebra_Crossing_South", Vector3(i * 1.85, 0.045, 12.3), Vector3(1.05, 0.025, 4.0), _materials["lane"])
	_box_mesh(self, "Stop_Line_North", Vector3(0, 0.05, 31.3), Vector3(16.6, 0.025, 0.15), _materials["lane"])
	_box_mesh(self, "Stop_Line_South", Vector3(0, 0.05, 8.7), Vector3(16.6, 0.025, 0.15), _materials["lane"])
	for side in [-1, 1]:
		_box_mesh(self, "Road_Median_Arrow", Vector3(side * 4.1, 0.055, 37), Vector3(0.16, 0.025, 1.6), _materials["lane"]).rotation.y = PI * 0.5 if side < 0 else 0.0

func _build_buildings() -> void:
	_build_building("OBA MARKET", Vector3(-23, 0, 39), 25, 17, 12, 90, _materials["brick"], true, 2, "OBA MARKET", "PROVISIONS  •  MOBILE ACCESSORIES", Color(0.82, 0.31, 0.07))
	_build_building("CITY VIEW APARTMENTS", Vector3(-23, 0, 4), 23, 18, 20, 90, _materials["plaster"], false, 5, "CITY VIEW", "RESIDENTIAL SUITES", Color(0.12, 0.27, 0.32))
	_build_building("AUTO SERVICE", Vector3(-23, 0, -34), 24, 18, 10, 90, _materials["dark_metal"], true, 1, "AUTO SERVICE", "TYRES  •  REPAIRS  •  PARTS", Color(0.72, 0.2, 0.08))
	_build_building("PALM GROVE PLAZA", Vector3(23, 0, 39), 27, 17, 14, -90, _materials["facade"], true, 3, "PALM GROVE", "FASHION  •  FOOD  •  ELECTRONICS", Color(0.08, 0.25, 0.29))
	_build_building("BLOCK 17 RESIDENCES", Vector3(23, 0, 2), 25, 18, 22, -90, _materials["brick"], false, 5, "BLOCK 17", "RESIDENCES", Color(0.57, 0.25, 0.1))
	_build_building("DISTRICT DEPOT", Vector3(23, 0, -37), 26, 20, 12, -90, _materials["plaster"], true, 1, "DISTRICT DEPOT", "CARGO  •  LOGISTICS", Color(0.14, 0.22, 0.25))
	_build_billboard(Vector3(-13.6, 10.5, 39), "DISTRICT 01", "THE CITY NEVER SLEEPS")
	_build_billboard(Vector3(13.6, 11.0, -35), "URBAN STRIKE", "MARKET DISTRICT")

func _build_building(building_name: String, center: Vector3, width: float, depth: float, height: float, yaw: float, wall_material: Material, retail: bool, floors: int, sign_text: String, subtitle: String, sign_color: Color) -> void:
	var root := StaticBody3D.new()
	root.name = building_name
	root.position = center
	root.rotation.y = deg_to_rad(yaw)
	add_child(root)
	var collision := CollisionShape3D.new()
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(width, height, depth)
	collision.shape = body_shape
	collision.position.y = height * 0.5
	root.add_child(collision)
	_box_mesh(root, "Main_Structure", Vector3(0, height * 0.5, 0), Vector3(width, height, depth), wall_material)
	var front := depth * 0.5
	_box_mesh(root, "Street_Facade", Vector3(0, height * 0.5, front + 0.08), Vector3(width * 0.96, height * 0.94, 0.13), wall_material)
	_box_mesh(root, "Shop_Fascia", Vector3(0, 3.48, front + 0.24), Vector3(width * 0.94, 0.92, 0.24), _materials["dark_metal"])
	var sign_mat := _mat(sign_color, 0.04, 0.48)
	_box_mesh(root, "Shop_Signboard", Vector3(0, 3.56, front + 0.39), Vector3(width * 0.78, 0.61, 0.07), sign_mat)
	_label(root, sign_text, Vector3(0, 3.56, front + 0.45), 32, Color.WHITE, width * 0.82)
	_label(root, subtitle, Vector3(0, 2.91, front + 0.34), 15, Color(0.95, 0.88, 0.75), width * 0.85)
	var bays := maxi(3, floori(width / 4.0))
	var bay_width := width * 0.88 / bays
	for i in range(bays):
		var x := -width * 0.44 + bay_width * (i + 0.5)
		if i == bays / 2:
			_box_mesh(root, "Shop_Door_Frame", Vector3(x, 1.52, front + 0.28), Vector3(bay_width * 0.64, 2.8, 0.22), _materials["dark_metal"])
			_box_mesh(root, "Tinted_Shop_Door", Vector3(x, 1.52, front + 0.41), Vector3(bay_width * 0.55, 2.63, 0.05), _materials["glass"])
			_box_mesh(root, "Door_Handle", Vector3(x + bay_width * 0.18, 1.52, front + 0.46), Vector3(0.035, 0.42, 0.035), _materials["warm"])
		else:
			_box_mesh(root, "Shop_Window_Frame", Vector3(x, 1.56, front + 0.25), Vector3(bay_width * 0.82, 2.55, 0.21), _materials["dark_metal"])
			_box_mesh(root, "Shopfront_Glass", Vector3(x, 1.56, front + 0.38), Vector3(bay_width * 0.74, 2.4, 0.04), _materials["glass"])
			_box_mesh(root, "Shop_Window_Sill", Vector3(x, 0.24, front + 0.39), Vector3(bay_width * 0.84, 0.12, 0.28), _materials["kerb"])
		if i % 2 == 0:
			_box_mesh(root, "Roller_Shutter_Housing", Vector3(x, 2.93, front + 0.26), Vector3(bay_width * 0.82, 0.11, 0.24), _materials["aged_metal"])
			for slat in range(7):
				_box_mesh(root, "Shutter_Slat", Vector3(x, 0.55 + slat * 0.27, front + 0.42), Vector3(bay_width * 0.68, 0.025, 0.035), _materials["dark_metal"])
	for floor_index in range(1, floors):
		var y := 4.5 + (floor_index - 1) * 3.05
		var upper_bays := maxi(3, floori(width / 3.7))
		var spacing := width * 0.86 / upper_bays
		for i in range(upper_bays):
			var x := -width * 0.43 + spacing * (i + 0.5)
			var window_width := spacing * 0.64
			_box_mesh(root, "Window_Reveal", Vector3(x, y, front + 0.18), Vector3(window_width + 0.24, 1.95, 0.16), _materials["dark_metal"])
			_box_mesh(root, "Window_Glazing", Vector3(x, y, front + 0.28), Vector3(window_width, 1.78, 0.035), _materials["glass"])
			_box_mesh(root, "Window_Mullion", Vector3(x, y, front + 0.32), Vector3(0.045, 1.78, 0.025), _materials["aged_metal"])
			_box_mesh(root, "Window_Transom", Vector3(x, y + 0.24, front + 0.32), Vector3(window_width, 0.045, 0.025), _materials["aged_metal"])
			_box_mesh(root, "Window_Sill", Vector3(x, y - 1.0, front + 0.32), Vector3(window_width + 0.2, 0.12, 0.3), _materials["kerb"])
			if (i + floor_index) % 3 == 0 and floor_index < floors - 1:
				_box_mesh(root, "Balcony_Slab", Vector3(x, y - 1.18, front + 0.72), Vector3(spacing * 0.94, 0.18, 1.08), _materials["concrete"])
				_box_mesh(root, "Balcony_Top_Rail", Vector3(x, y - 0.35, front + 1.19), Vector3(spacing * 0.9, 0.065, 0.065), _materials["dark_metal"])
				_box_mesh(root, "Balcony_Bottom_Rail", Vector3(x, y - 1.04, front + 1.19), Vector3(spacing * 0.9, 0.06, 0.06), _materials["dark_metal"])
				for post in range(7):
					var px := x - spacing * 0.43 + post * spacing * 0.86 / 6.0
					_box_mesh(root, "Balcony_Spindle", Vector3(px, y - 0.69, front + 1.19), Vector3(0.035, 0.72, 0.035), _materials["dark_metal"])
		if floor_index % 2 == 0:
			_box_mesh(root, "External_AC_Compressor", Vector3(-width * 0.36, y - 1.24, front + 0.4), Vector3(0.72, 0.48, 0.42), _materials["dark_metal"])
	for floor_index in range(floors):
		_box_mesh(root, "Facade_Floor_Band", Vector3(0, 3.95 + floor_index * 3.05, front + 0.2), Vector3(width * 0.98, 0.16, 0.25), _materials["kerb"])
	_box_mesh(root, "Roof_Parapet", Vector3(0, height + 0.45, front), Vector3(width + 0.18, 0.9, 0.42), wall_material)
	_box_mesh(root, "Roof_Coping", Vector3(0, height + 0.94, front), Vector3(width + 0.4, 0.12, 0.55), _materials["concrete"])
	_cylinder(root, "Roof_Water_Tank", Vector3(width * 0.26, height + 1.5, 0), 0.88, 2.25, _materials["dark_metal"])
	if retail:
		_box_mesh(root, "Shop_Awning", Vector3(0, 3.0, front + 1.0), Vector3(width * 0.92, 0.14, 1.4), sign_mat)
		for stripe in range(7):
			var sx := -width * 0.44 + stripe * width * 0.88 / 6.0
			_box_mesh(root, "Awning_Seam", Vector3(sx, 2.91, front + 1.0), Vector3(0.035, 0.055, 1.26), _materials["lane"])
	_label(root, "NO PARKING", Vector3(width * 0.34, 2.2, front + 0.49), 14, Color(1.0, 0.67, 0.32), 2.8)

func _label(parent: Node3D, text_value: String, pos: Vector3, size: int, color: Color, _max_width: float = 8.0) -> Label3D:
	var label := Label3D.new()
	label.text = text_value
	label.position = pos
	label.font_size = size
	label.pixel_size = 0.0045
	label.modulate = color
	label.outline_size = 5
	label.outline_modulate = Color(0.025, 0.035, 0.04, 0.96)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.rotation.y = PI
	parent.add_child(label)
	return label

func _build_billboard(pos: Vector3, title: String, subtitle: String) -> void:
	var root := Node3D.new()
	root.name = "Billboard_" + title
	root.position = pos
	add_child(root)
	_box_mesh(root, "Board_Back", Vector3.ZERO, Vector3(6.5, 2.2, 0.3), _materials["dark_metal"])
	_box_mesh(root, "Board_Face", Vector3(0, 0, -0.18), Vector3(6.2, 2.0, 0.06), _materials["sign"])
	_label(root, title, Vector3(0, 0.42, -0.22), 40, Color.WHITE, 6.0)
	_label(root, subtitle, Vector3(0, -0.4, -0.22), 17, Color(1.0, 0.9, 0.76), 6.0)
	_static_box(root, "Billboard_Pole", Vector3(0, -2.0, 0), Vector3(0.23, 4.0, 0.23), _materials["dark_metal"])

func _build_street_props() -> void:
	for z in range(-50, 51, 17):
		_build_street_lamp(Vector3(-13, 0, z))
		_build_street_lamp(Vector3(13, 0, z + 8))
		_build_palm(Vector3(-15.5, 0, z + 4), 5.3)
		_build_palm(Vector3(15.5, 0, z - 4), 5.6)
	_build_power_pole(Vector3(-16, 0, -20))
	_build_power_pole(Vector3(16, 0, 30))
	_build_cable(Vector3(-16, 7.6, -20), Vector3(16, 7.6, 30))
	_build_cable(Vector3(-16, 7.25, -20), Vector3(16, 7.25, 30))
	_build_kiosk(Vector3(-14, 0, 27.5), "COLD DRINKS")
	_build_kiosk(Vector3(14, 0, -10.5), "PHONE REPAIRS")
	_build_bench(Vector3(-12.3, 0, 7), 90)
	_build_bin(Vector3(12.5, 0, 22))
	_build_bin(Vector3(-12.5, 0, -26))
	_build_bus_shelter(Vector3(13.5, 0, 46))
	for z in range(-55, 56, 11):
		_build_drain(Vector3(-8.75, 0.04, z))
		_build_drain(Vector3(8.75, 0.04, z + 3))
	_build_manhole(Vector3(-3.4, 0.05, -4.5))
	_build_manhole(Vector3(4.8, 0.05, 37))

func _build_street_lamp(pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Street_Lamp"
	root.position = pos
	add_child(root)
	var lamp_collision := CollisionShape3D.new()
	var lamp_shape := CylinderShape3D.new()
	lamp_shape.radius = 0.12
	lamp_shape.height = 6.0
	lamp_collision.shape = lamp_shape
	lamp_collision.position = Vector3(0, 3.0, 0)
	var lamp_body := StaticBody3D.new()
	lamp_body.name = "Street_Lamp_Collision"
	lamp_body.add_child(lamp_collision)
	root.add_child(lamp_body)
	_cylinder(root, "Lamp_Post", Vector3(0, 3.0, 0), 0.095, 6.0, _materials["dark_metal"])
	_box_mesh(root, "Lamp_Arm", Vector3(0.38, 5.65, 0.35), Vector3(0.9, 0.08, 0.08), _materials["dark_metal"])
	_box_mesh(root, "LED_Fixture", Vector3(0.78, 5.57, 0.35), Vector3(0.46, 0.12, 0.32), _materials["warm"])

func _build_palm(pos: Vector3, height: float) -> void:
	var root := Node3D.new()
	root.name = "Palm_Tree"
	root.position = pos
	add_child(root)
	_cylinder(root, "Palm_Trunk", Vector3(0, height * 0.5, 0), 0.22, height, _materials["wood"], 0.13)
	for i in range(6):
		_cylinder(root, "Trunk_Ring", Vector3(0, 0.7 + i * 0.68, 0), 0.23 - i * 0.012, 0.06, _materials["kerb"])
	for i in range(10):
		var angle := i * TAU / 10.0
		var leaf := _box_mesh(root, "Palm_Frond", Vector3(cos(angle) * 1.0, height + 0.1, sin(angle) * 1.0), Vector3(2.8, 0.075, 0.24), _materials["leaf"] if i % 3 == 0 else _materials["foliage"])
		leaf.rotation = Vector3(deg_to_rad(-20), -angle, deg_to_rad(18))
	_sphere(root, "Crown_Core", Vector3(0, height, 0), Vector3(0.55, 0.5, 0.55), _materials["leaf"])

func _build_power_pole(pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Utility_Pole"
	root.position = pos
	add_child(root)
	var pole_body := StaticBody3D.new()
	pole_body.name = "Utility_Pole_Collision"
	var pole_collision := CollisionShape3D.new()
	var pole_shape := CylinderShape3D.new()
	pole_shape.radius = 0.25
	pole_shape.height = 7.6
	pole_collision.shape = pole_shape
	pole_collision.position.y = 3.8
	pole_body.add_child(pole_collision)
	root.add_child(pole_body)
	_cylinder(root, "Concrete_Pole", Vector3(0, 3.8, 0), 0.22, 7.6, _materials["kerb"])
	_box_mesh(root, "Crossbar", Vector3(0, 7.0, 0), Vector3(2.8, 0.13, 0.13), _materials["dark_metal"])
	for x in [-1, 0, 1]:
		_cylinder(root, "Insulator", Vector3(x * 1.05, 7.22, 0), 0.12, 0.36, _materials["aged_metal"])
	_box_mesh(root, "Utility_Box", Vector3(0.38, 4.5, 0.25), Vector3(0.6, 0.85, 0.42), _materials["dark_metal"])

func _build_cable(a: Vector3, b: Vector3) -> void:
	var previous := a
	for i in range(1, 13):
		var t := float(i) / 12.0
		var next := a.lerp(b, t)
		next.y -= sin(t * PI) * 1.1
		var direction := next - previous
		var segment := _cylinder(self, "Overhead_Power_Cable", (previous + next) * 0.5, 0.016, direction.length(), _materials["dark_metal"])
		segment.quaternion = Quaternion(Vector3.UP, direction.normalized())
		previous = next

func _build_kiosk(pos: Vector3, title: String) -> void:
	var root := Node3D.new()
	root.name = "Roadside_Kiosk_" + title.replace(" ", "_")
	root.position = pos
	add_child(root)
	_static_box(root, "Kiosk_Base", Vector3(0, 1.0, 0), Vector3(3.2, 2.0, 2.4), _materials["wood"])
	_box_mesh(root, "Kiosk_Counter", Vector3(0, 1.17, 1.26), Vector3(3.3, 0.22, 0.32), _materials["concrete"])
	_box_mesh(root, "Kiosk_Awning", Vector3(0, 2.25, 0), Vector3(3.65, 0.15, 2.8), _materials["sign"])
	for x in [-1.5, 0.0, 1.5]:
		_box_mesh(root, "Kiosk_Post", Vector3(x, 1.35, 0.9), Vector3(0.08, 2.2, 0.08), _materials["dark_metal"])
	_label(root, title, Vector3(0, 2.45, 1.2), 18, Color.WHITE, 3.0)
	for i in range(6):
		_box_mesh(root, "Display_Pack", Vector3(-1.1 + i * 0.42, 1.45, 1.0), Vector3(0.25, 0.42, 0.25), _materials["sign"] if i % 2 == 0 else _materials["aged_metal"])

func _build_bench(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = deg_to_rad(yaw)
	add_child(root)
	_box_mesh(root, "Bench_Seat", Vector3(0, 0.55, 0), Vector3(1.8, 0.13, 0.55), _materials["wood"])
	_box_mesh(root, "Bench_Back", Vector3(0, 1.05, -0.23), Vector3(1.8, 0.85, 0.11), _materials["wood"])
	for x in [-0.72, 0.72]:
		_box_mesh(root, "Bench_Leg", Vector3(x, 0.29, 0), Vector3(0.09, 0.58, 0.48), _materials["dark_metal"])
		_box_mesh(root, "Bench_Support", Vector3(x, 0.8, -0.18), Vector3(0.08, 1.0, 0.08), _materials["dark_metal"])

func _build_bin(pos: Vector3) -> void:
	var root := RigidBody3D.new()
	root.name = "Loose_Waste_Bin"
	root.position = pos
	root.mass = 28.0
	root.linear_damp = 0.22
	root.angular_damp = 0.35
	root.contact_monitor = true
	root.max_contacts_reported = 6
	root.collision_layer = Projectile.WORLD
	root.collision_mask = Projectile.WORLD | Projectile.CAR | Projectile.PLAYER | Projectile.ENEMY
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.4
	shape.height = 1.35
	collision.shape = shape
	collision.position.y = 0.66
	root.add_child(collision)
	add_child(root)
	_cylinder(root, "Waste_Bin", Vector3(0, 0.65, 0), 0.38, 1.3, _materials["aged_metal"])
	_cylinder(root, "Waste_Bin_Lid", Vector3(0, 1.33, 0), 0.42, 0.12, _materials["dark_metal"])

func _build_bus_shelter(pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Bus_Shelter"
	root.position = pos
	add_child(root)
	_box_mesh(root, "Shelter_Roof", Vector3(0, 2.95, 0), Vector3(4.4, 0.18, 1.8), _materials["dark_metal"])
	for x in [-2.0, 2.0]:
		_box_mesh(root, "Shelter_Upright", Vector3(x, 1.45, -0.65), Vector3(0.09, 2.9, 0.09), _materials["dark_metal"])
	for x in [-1.0, 1.0]:
		_box_mesh(root, "Shelter_Glass", Vector3(x, 1.55, -0.65), Vector3(1.8, 2.45, 0.045), _materials["glass"])
	_box_mesh(root, "Shelter_Bench", Vector3(0, 0.62, -0.3), Vector3(2.4, 0.13, 0.48), _materials["wood"])
	_label(root, "BUS STOP", Vector3(0, 2.4, 0.15), 22, Color.WHITE, 3.5)

func _build_drain(pos: Vector3) -> void:
	_box_mesh(self, "Storm_Drain_Frame", pos, Vector3(0.42, 0.04, 1.5), _materials["dark_metal"])
	for i in range(8):
		_box_mesh(self, "Storm_Drain_Slot", pos + Vector3(0, 0.025, -0.62 + i * 0.17), Vector3(0.36, 0.025, 0.045), _materials["rubber"])

func _build_manhole(pos: Vector3) -> void:
	_cylinder(self, "Manhole_Frame", pos, 0.58, 0.045, _materials["dark_metal"])
	_cylinder(self, "Manhole_Cover", pos + Vector3.UP * 0.035, 0.49, 0.035, _materials["kerb"])
	for i in range(8):
		var angle := i * PI / 4.0
		var grip := _box_mesh(self, "Manhole_Grip", pos + Vector3(cos(angle) * 0.25, 0.07, sin(angle) * 0.25), Vector3(0.1, 0.025, 0.03), _materials["dark_metal"])
		grip.rotation.y = -angle

func _build_combat_cover() -> void:
	for i in range(4):
		var z := -9.0 - i * 9.2
		_build_sandbags(Vector3(-3.4 if i % 2 == 0 else 3.4, 0, z), -12.0 if i % 2 == 0 else 12.0)
	_build_concrete_barrier(Vector3(-5.9, 0, -32), 0)
	_build_concrete_barrier(Vector3(5.8, 0, -41), 180)
	cover_points.append_array([Vector3(-5.9, 0, -32), Vector3(5.8, 0, -41), Vector3(4.8, 0, -52), Vector3(-4.8, 0, -52), Vector3(-14, 0, 27.5), Vector3(14, 0, -10.5)])
	_build_crates(Vector3(4.8, 0, -52))
	_build_crates(Vector3(-4.8, 0, -52))

## Start and end of the zip line, in the parkour yard.
const ZIP_LINE := [Vector3(-5.0, 5.3, 55.6), Vector3(3.5, 2.6, 61.0)]

## Practice course on the closed end of the main road.
func _build_parkour_yard() -> void:
	var yard := Node3D.new()
	yard.name = "Parkour_Yard"
	add_child(yard)
	var block := func(at: Vector3, size: Vector3, material: String) -> void:
		_static_box(yard, "Parkour_Block", at + Vector3.UP * size.y * 0.5, size, _materials[material])
		# A painted lip shows where hands and feet go.
		_box_mesh(yard, "Parkour_Lip", at + Vector3.UP * size.y, Vector3(size.x + 0.02, 0.07, size.z + 0.02), _materials["kerb"])
	block.call(Vector3(-5.0, 0, 34.5), Vector3(2.6, 0.45, 1.6), "concrete")   # step
	block.call(Vector3(0.0, 0, 35.0), Vector3(3.0, 1.0, 0.35), "brick")       # vault
	block.call(Vector3(4.6, 0, 35.5), Vector3(2.6, 1.4, 3.0), "concrete")     # climb
	block.call(Vector3(-5.0, 0, 41.0), Vector3(3.2, 2.2, 3.0), "brick")       # high climb
	block.call(Vector3(-5.0, 0, 47.0), Vector3(3.6, 3.0, 4.0), "plaster")     # catch and hang
	block.call(Vector3(-5.0, 0, 54.5), Vector3(3.6, 3.0, 3.6), "plaster")     # across the gap
	block.call(Vector3(6.2, 0, 46.0), Vector3(0.4, 3.6, 10.0), "brick")       # wall run
	# Rail to slide under.
	_static_box(yard, "Slide_Rail", Vector3(0.5, 1.35, 42.0), Vector3(3.0, 0.45, 0.3), _materials["dark_metal"])
	for x in [-1.0, 2.0]:
		_static_box(yard, "Slide_Post", Vector3(x, 0.8, 42.0), Vector3(0.14, 1.6, 0.14), _materials["dark_metal"])
	for end in ZIP_LINE:
		var foot := Vector3(end.x + (-1.2 if end.x < 0.0 else 1.2), 0, end.z + 0.8)
		_cylinder(yard, "Zip_Post", Vector3(foot.x, (end.y + 0.3) * 0.5, foot.z), 0.09, end.y + 0.3, _materials["dark_metal"])
		_strut(yard, Vector3(foot.x, end.y + 0.25, foot.z), end)
	_strut(yard, ZIP_LINE[0], ZIP_LINE[1])
	_label(yard, "PARKOUR YARD", Vector3(0, 4.6, 33.0), 120, Color(1.0, 0.75, 0.2)).rotation.y = PI

func _strut(parent: Node3D, a: Vector3, b: Vector3) -> void:
	var line := _cylinder(parent, "Zip_Cable", (a + b) * 0.5, 0.025, a.distance_to(b), _materials["dark_metal"])
	line.quaternion = Quaternion(Vector3.UP, (b - a).normalized())

func _build_sandbags(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = deg_to_rad(yaw)
	add_child(root)
	var wall := StaticBody3D.new()
	wall.name = "Sandbag_Collision"
	root.add_child(wall)
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(3.4, 0.95, 0.55)
	wall_shape.shape = wall_box
	wall_shape.position = Vector3(0, 0.47, 0.06)
	wall.add_child(wall_shape)
	cover_points.append(pos)
	for row in range(2):
		for i in range(5):
			_sphere(root, "Sandbag", Vector3(-1.35 + i * 0.68, 0.3 + row * 0.4, row * 0.12), Vector3(0.76, 0.42, 0.44), _materials["sandbag"])

func _build_concrete_barrier(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = deg_to_rad(yaw)
	add_child(root)
	_static_box(root, "Barrier_Foot", Vector3(0, 0.3, 0), Vector3(4.0, 0.6, 0.85), _materials["kerb"])
	_static_box(root, "Barrier_Upper", Vector3(0, 0.85, 0), Vector3(3.1, 0.75, 0.56), _materials["concrete"])
	for i in range(-2, 3):
		_box_mesh(root, "Reflective_Strip", Vector3(i * 0.56, 1.0, 0.3), Vector3(0.18, 0.34, 0.035), _materials["lane"])

func _build_crates(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	for y in range(2):
		for x in range(2):
			var px := (x - 0.5) * 1.15
			_static_box(root, "Timber_Crate", Vector3(px, 0.55 + y * 1.12, 0), Vector3.ONE * 1.05, _materials["wood"])
			for slat in range(-1, 2):
				_box_mesh(root, "Crate_Face_Board", Vector3(px + slat * 0.28, 0.55 + y * 1.12, -0.54), Vector3(0.19, 0.98, 0.04), _materials["kerb"])

func _spawn_alimosho_houses() -> void:
	# Two Alimosho family compounds placed on side streets outside the central market blocks.
	_add_alimosho_compound("Alimosho_Compound_01", Vector3(47.0, 0.0, 14.5), 1.0, 0.0)
	_add_alimosho_compound("Alimosho_Compound_02", Vector3(-47.0, 0.0, -17.0), 0.78, PI)

func _add_alimosho_compound(compound_name: String, world_position: Vector3, scale_factor: float, yaw: float) -> void:
	var house := ALIMOSHO_HOUSE_SCENE.instantiate() as Node3D
	house.name = compound_name
	house.position = world_position
	house.rotation.y = yaw
	house.scale = Vector3.ONE * scale_factor
	add_child(house)
	_add_alimosho_compound_physics(house)

func _add_alimosho_compound_physics(house: Node3D) -> void:
	# Use the approved imported meshes for collision so the real gate and compound layout stay walkable.
	var surface_material := PhysicsMaterial.new()
	surface_material.friction = 0.88
	surface_material.bounce = 0.0
	# Four coarse architectural colliders preserve the building shell, roof, gates and stairs.
	# Decorative paving/soil uses the compound floor and the district ground beneath it.
	# This avoids generating 26 unnecessary triangle-mesh shapes during mobile startup.
	var collision_meshes: Array[Array] = [
		["House_Main_Architectural_Shell", "Building_Shell"],
		["04_Roof_Combined_Mesh", "Roof_Structure"],
		["06_Compound_Wall_And_Gates_Combined_Mesh", "Compound_Walls_And_Gates"],
		["03_Entrance_And_Balcony_Combined_Mesh", "Entrance_Stairs_And_Balcony"]
	]
	for entry in collision_meshes:
		_add_imported_mesh_collision(house, String(entry[0]), String(entry[1]), surface_material)
	# Lightweight hidden anti-climb volumes complement the visible concertina/barbed-wire meshes.
	_add_barbed_wire_collision(house, "Barbed_Wire_Front_Left", Vector3(-8.75, 3.08, 13.13), Vector3(9.4, 0.46, 0.42), surface_material)
	_add_barbed_wire_collision(house, "Barbed_Wire_Front_Right", Vector3(10.55, 3.08, 13.13), Vector3(5.8, 0.46, 0.42), surface_material)
	_add_barbed_wire_collision(house, "Barbed_Wire_Left_Side", Vector3(-13.55, 3.08, 0.85), Vector3(0.42, 0.46, 24.6), surface_material)
	_add_barbed_wire_collision(house, "Barbed_Wire_Right_Side", Vector3(13.55, 3.08, 0.85), Vector3(0.42, 0.46, 24.6), surface_material)
	_add_barbed_wire_collision(house, "Barbed_Wire_Rear", Vector3(0.0, 3.08, -11.55), Vector3(26.7, 0.46, 0.42), surface_material)

func _add_barbed_wire_collision(house: Node3D, body_name: String, local_position: Vector3, dimensions: Vector3, surface_material: PhysicsMaterial) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision_" + body_name
	body.position = local_position
	body.collision_layer = 1
	body.collision_mask = 1
	body.physics_material_override = surface_material
	house.add_child(body)
	var collision := CollisionShape3D.new()
	collision.name = body_name + "_Blocking_Volume"
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	body.add_child(collision)

func _add_imported_mesh_collision(house: Node3D, source_mesh_name: String, body_name: String, surface_material: PhysicsMaterial) -> void:
	var source_mesh := house.find_child(source_mesh_name, true, false) as MeshInstance3D
	if source_mesh == null or source_mesh.mesh == null:
		push_warning("Alimosho collision mesh not found: " + source_mesh_name)
		return
	var trimesh_shape := source_mesh.mesh.create_trimesh_shape()
	if trimesh_shape == null:
		push_warning("Could not create static trimesh collision for: " + source_mesh_name)
		return
	var body := StaticBody3D.new()
	body.name = "Collision_" + body_name
	body.collision_layer = 1
	body.collision_mask = 1
	body.physics_material_override = surface_material
	body.transform = house.global_transform.affine_inverse() * source_mesh.global_transform
	house.add_child(body)
	var collision := CollisionShape3D.new()
	collision.name = body_name + "_Trimesh"
	collision.shape = trimesh_shape
	body.add_child(collision)

func _bake_navigation() -> void:
	# Navigation geometry is baked once in CI and shipped as a small resource.
	# Runtime baking used to stall the first frame on phones and WebAssembly.
	navigation_region = NavigationRegion3D.new()
	navigation_region.name = "District_Navigation"
	var baked_mesh: NavigationMesh
	if ResourceLoader.exists("res://assets/navigation/urban_district_navigation.tres"):
		baked_mesh = load("res://assets/navigation/urban_district_navigation.tres") as NavigationMesh
	if baked_mesh == null:
		push_error("Cached district navigation mesh is missing. Run tools/bake_navigation.gd before testing or exporting.")
	else:
		navigation_region.navigation_mesh = baked_mesh
	add_child(navigation_region)

func _spawn_recon_gear() -> void:
	drone = ReconDrone.new()
	drone.name = "Recon_Drone"
	drone.operator = player
	add_child(drone)
	holo_map = HoloMap.new()
	holo_map.name = "Holo_Map"
	holo_map.operator = player
	holo_map.drone = drone
	holo_map.blocks = _map_blocks()
	add_child(holo_map)

## Footprints of buildings and cover, for the holographic miniature.
func _map_blocks() -> Array:
	var found: Array = []
	for body in find_children("*", "StaticBody3D", true, false):
		for child in body.get_children():
			if child is CollisionShape3D and child.shape is BoxShape3D:
				var size: Vector3 = child.shape.size * child.global_basis.get_scale()
				if size.y < 0.5 or size.x > 40.0 or size.z > 40.0:
					continue
				var turned: Vector3 = (child.global_basis.orthonormalized() * size).abs()
				found.append({"position": child.global_position, "size": turned})
	return found

func _spawn_player() -> void:
	player = UrbanPlayer.new()
	player.name = "Player_Operator"
	player.position = Vector3(0.3, 0.0, 15.3)
	player.zip_lines = [ZIP_LINE]
	add_child(player)

func _node_transform_in_ancestor(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node3D = node
	while current != null and current != ancestor:
		result = current.transform * result
		current = current.get_parent() as Node3D
	return result

func _spawn_kora_wheels(imported: Node3D, visual_root: Node3D) -> void:
	for code in ["FL", "FR", "RL", "RR"]:
		var tire_source := imported.find_child("TIRE_%s_MESH" % code, true, false) as MeshInstance3D
		if tire_source == null or tire_source.mesh == null:
			push_warning("KORA wheel mesh not found: " + code)
			continue
		var wheel_transform := visual_root.transform * _node_transform_in_ancestor(tire_source, visual_root)
		wheel_transform.origin.y = -0.2
		var wheel := VehicleWheel3D.new()
		wheel.name = "Wheel_" + code
		wheel.transform = wheel_transform
		wheel.use_as_steering = code.begins_with("F")
		wheel.use_as_traction = code.begins_with("R")
		wheel.wheel_radius = 0.43
		wheel.wheel_rest_length = 0.23
		wheel.wheel_friction_slip = 1.65
		wheel.suspension_stiffness = 38.0
		wheel.suspension_max_force = 7800.0
		wheel.wheel_roll_influence = 0.09
		wheel.damping_compression = 0.36
		wheel.damping_relaxation = 0.52
		car.add_child(wheel)
		var tire := MeshInstance3D.new()
		tire.name = "Animated_Tire_" + code
		tire.mesh = tire_source.mesh
		tire.material_override = tire_source.get_active_material(0)
		wheel.add_child(tire)
		tire_source.visible = false
		var rim_source := imported.find_child("RIM_%s_FACE" % code, true, false) as MeshInstance3D
		if rim_source != null and rim_source.mesh != null:
			var rim := MeshInstance3D.new()
			rim.name = "Animated_Rim_" + code
			rim.mesh = rim_source.mesh
			rim.material_override = rim_source.get_active_material(0)
			var rim_transform := visual_root.transform * _node_transform_in_ancestor(rim_source, visual_root)
			rim.transform = wheel_transform.affine_inverse() * rim_transform
			wheel.add_child(rim)
			rim_source.visible = false
		for prefix in ["WHEEL_BARREL_", "BRAKE_DISC_"]:
			var detail := imported.find_child(prefix + code, true, false) as MeshInstance3D
			if detail != null:
				detail.visible = false

func _spawn_procedural_car_visual() -> void:
	# Fallback for source checkouts where the separately uploaded KORA GLB is not present.
	var paint := _mat(Color(0.025, 0.28, 0.31), 0.72, 0.28)
	var trim: Material = _materials["dark_metal"]
	var glass: Material = _materials["glass"]
	var rubber: Material = _materials["rubber"]
	var wheel_material: Material = _materials["wheel"]
	_box_mesh(car, "Body_Panels", Vector3(0, 0.38, 0), Vector3(1.9, 0.52, 4.0), paint)
	_box_mesh(car, "Bonnet", Vector3(0, 0.68, -1.18), Vector3(1.76, 0.19, 1.22), paint)
	_box_mesh(car, "Boot", Vector3(0, 0.68, 1.46), Vector3(1.76, 0.19, 0.8), paint)
	_box_mesh(car, "Cabin_Glass", Vector3(0, 1.02, 0.02), Vector3(1.56, 0.55, 1.78), glass)
	_box_mesh(car, "Roof", Vector3(0, 1.34, 0.02), Vector3(1.62, 0.14, 1.72), paint)
	_box_mesh(car, "Front_Bumper", Vector3(0, 0.2, -2.08), Vector3(1.98, 0.22, 0.16), trim)
	_box_mesh(car, "Rear_Bumper", Vector3(0, 0.2, 2.08), Vector3(1.98, 0.22, 0.16), trim)
	for x in [-0.66, 0.66]:
		_box_mesh(car, "LED_Headlight", Vector3(x, 0.64, -2.075), Vector3(0.42, 0.16, 0.045), _materials["warm"])
		_box_mesh(car, "Tail_Light", Vector3(x, 0.65, 2.075), Vector3(0.39, 0.18, 0.045), _mat(Color(0.7, 0.06, 0.07)))
	for wheel_x in [-0.95, 0.95]:
		for wheel_z in [-1.28, 1.28]:
			var wheel := VehicleWheel3D.new()
			wheel.name = "Wheel_FL" if wheel_x < 0 and wheel_z < 0 else "Wheel_FR" if wheel_x > 0 and wheel_z < 0 else "Wheel_RL" if wheel_x < 0 else "Wheel_RR"
			wheel.position = Vector3(wheel_x, -0.2, wheel_z)
			wheel.wheel_radius = 0.38
			wheel.wheel_rest_length = 0.23
			wheel.use_as_steering = wheel_z < 0
			wheel.use_as_traction = wheel_z > 0
			car.add_child(wheel)
			var tire := CylinderMesh.new()
			tire.radial_segments = 18
			tire.top_radius = 0.38
			tire.bottom_radius = 0.38
			tire.height = 0.24
			var tire_mesh := MeshInstance3D.new()
			tire_mesh.mesh = tire
			tire_mesh.rotation.z = PI * 0.5
			tire_mesh.material_override = rubber
			wheel.add_child(tire_mesh)
			var rim := CylinderMesh.new()
			rim.radial_segments = 14
			rim.top_radius = 0.22
			rim.bottom_radius = 0.22
			rim.height = 0.255
			var rim_mesh := MeshInstance3D.new()
			rim_mesh.mesh = rim
			rim_mesh.rotation.z = PI * 0.5
			rim_mesh.material_override = wheel_material
			wheel.add_child(rim_mesh)

func _spawn_car() -> void:
	car = UrbanCoupe.new()
	car.name = "KORA_A9_GT"
	car.position = Vector3(2.9, 0.58, 13.2)
	car.rotation.y = PI
	car.collision_layer = Projectile.CAR
	car.collision_mask = Projectile.WORLD | Projectile.CAR | Projectile.PLAYER | Projectile.ENEMY
	# Three overlapping convex-safe boxes protect the nose, cabin and rear diffuser.
	var collider := CollisionShape3D.new()
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(2.32, 1.72, 5.0)
	collider.shape = body_shape
	collider.position = Vector3(0.0, 0.43, 0.0)
	car.add_child(collider)
	for bumper_z in [-2.43, 2.43]:
		var bumper := CollisionShape3D.new()
		var bumper_shape := BoxShape3D.new()
		bumper_shape.size = Vector3(2.28, 0.38, 0.24)
		bumper.shape = bumper_shape
		bumper.position = Vector3(0.0, 0.28, bumper_z)
		car.add_child(bumper)
	var vehicle_path := "res://assets/vehicles/KORA_A9_GT.glb"
	if ResourceLoader.exists(vehicle_path):
		var packed := load(vehicle_path) as PackedScene
		if packed != null:
			var visual_root := Node3D.new()
			visual_root.name = "KORA_A9_GT_Visual"
			visual_root.rotation.y = PI
			visual_root.position.y = -0.43
			car.add_child(visual_root)
			var imported := packed.instantiate() as Node3D
			visual_root.add_child(imported)
			_spawn_kora_wheels(imported, visual_root)
			car.bind_thruster_meshes(visual_root)
		else:
			push_warning("KORA A9 GT GLB was found but Godot could not load it; using fallback car mesh.")
			_spawn_procedural_car_visual()
	else:
		push_warning("KORA_A9_GT.glb is not in res://assets/vehicles; using fallback car mesh.")
		_spawn_procedural_car_visual()
	add_child(car)
	player.vehicle = car

func _spawn_enemies() -> void:
	_spawn_enemy("Raider_Alpha", Vector3(-4.3, 0, -17.0), false, "Bala")
	_spawn_enemy("Raider_Bravo", Vector3(4.8, 0, -22), false, "Tunde")
	_spawn_enemy("Raider_Charlie", Vector3(-3.8, 0, -34), false, "Bala")
	_spawn_enemy("WARLORD_District_Boss", Vector3(0, 0, -48), true, "Kola")

func _spawn_enemy(enemy_name: String, pos: Vector3, boss: bool, character: String) -> void:
	var enemy := RaiderAI.new()
	enemy.name = enemy_name
	enemy.position = pos
	enemy.is_boss = boss
	enemy.character = character
	enemy.maximum_health = 520 if boss else 100
	enemy.move_speed = 3.0 if boss else 4.2
	enemy.attack_range = 34.0 if boss else 30.0
	enemy.attack_damage = 9 if boss else 6
	enemy.attack_cooldown = 1.3 if boss else 1.6
	enemy.style = "warlord" if boss else ["boxer", "striker", "brawler"][enemies.size() % 3]
	enemy.cover_points = cover_points
	# Watching the side streets: the operator gets the first move.
	enemy.rotation.y = PI * 0.5 if pos.x < 0.0 else -PI * 0.5
	add_child(enemy)
	enemy.target = player
	enemies.append(enemy)

func _spawn_hud() -> void:
	hud = UrbanHUD.new()
	hud.name = "HUD"
	hud.player = player
	hud.vehicle = car
	hud.drone = drone
	hud.holo_map = holo_map
	hud.enemies = enemies
	add_child(hud)
	vehicle_hud = VEHICLE_HUD_SCRIPT.new()
	vehicle_hud.name = "Vehicle_HUD"
	vehicle_hud.player = player
	vehicle_hud.vehicle = car
	vehicle_hud.enemies = enemies
	add_child(vehicle_hud)
	car.impact_registered.connect(vehicle_hud.show_impact)
	player.health_changed.connect(_on_player_health_changed)
	car.condition_changed.connect(_on_car_condition_changed)
	car.vehicle_disabled.connect(func(): hud.show_toast("VEHICLE DISABLED - ENGINE DAMAGED", 2.0))
	player.player_died.connect(func(): hud.show_toast("RESPAWNING...", 3.0))
	player.hit_confirmed.connect(hud.show_hit_marker)
	player.trick_started.connect(hud.show_toast)
	player.dry_fired.connect(hud.show_dry_fire)
	player.combat_call.connect(func(text: String): hud.show_toast(text, 0.7))

func _on_player_health_changed(current: int, _maximum: int) -> void:
	if current <= 30 and current > 0:
		hud.show_toast("LOW HEALTH", 0.8)

func _on_car_condition_changed(current: float, _maximum: float) -> void:
	if current <= 25.0 and current > 0.0:
		hud.show_toast("VEHICLE DAMAGE CRITICAL", 0.7)