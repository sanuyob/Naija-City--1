extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ENEMY_SCRIPT = preload("res://scripts/enemy.gd")
const VEHICLE_SCRIPT = preload("res://scripts/vehicle.gd")
const HUD_SCRIPT = preload("res://scripts/hud.gd")
const ALIMOSHO_HOUSE_SCENE = preload("res://assets/blender/Alimosho_Compound_v10.glb")

var player: UrbanPlayer
var car: UrbanCoupe
var hud: UrbanHUD
var enemies: Array[RaiderAI] = []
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
	# Let the browser paint the loading overlay and first world frame before static batching.
	call_deferred("_optimise_after_first_frame")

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
	Batcher.merge(self, [player, car] + enemies + [drone, holo_map, hud], 128.0)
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
	return body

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
	_static_box(self, "Warehouse_Access_Road", Vector3(0, -0.03, -31), Vect
[... 11640 bytes omitted ...]
lm_Frond", Vector3(cos(angle) * 1.0, height + 0.1, sin(angle) * 1.0), Vector3(2.8, 0.075, 0.24), _materials["leaf"] if i % 3 == 0 else _materials["foliage"])
		leaf.rotation = Vector3(deg_to_rad(-20), -angle, deg_to_rad(18))
	_sphere(root, "Crown_Core", Vector3(0, height, 0), Vector3(0.55, 0.5, 0.55), _materials["leaf"])

func _build_power_pole(pos: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Utility_Pole"
	root.position = pos
	add_child(root)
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
	var root := Node3D.new()
	root.position = pos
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

func _spawn_car() -> void:
	car = UrbanCoupe.new()
	car.name = "Naija_Street_Coupe"
	car.position = Vector3(2.9, 0.58, 13.2)
	car.rotation.y = PI
	car.collision_layer = Projectile.CAR
	car.collision_mask = Projectile.WORLD | Projectile.CAR | Projectile.PLAYER | Projectile.ENEMY
	add_child(car)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(1.95, 0.72, 4.15)
	shape.shape = box_shape
	shape.position.y = 0.47
	car.add_child(shape)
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
	_box_mesh(car, "Front_Grille", Vector3(0, 0.47, -2.06), Vector3(0.75, 0.25, 0.05), trim)
	for x in [-0.66, 0.66]:
		_box_mesh(car, "LED_Headlight", Vector3(x, 0.64, -2.075), Vector3(0.42, 0.16, 0.045), _materials["warm"])
		_box_mesh(car, "Tail_Light", Vector3(x, 0.65, 2.075), Vector3(0.39, 0.18, 0.045), _mat(Color(0.7, 0.06, 0.07)))
		_box_mesh(car, "Side_Mirror", Vector3(x * 1.35, 1.08, -0.52), Vector3(0.2, 0.16, 0.23), trim)
		_box_mesh(car, "Door_Handle", Vector3(x * 1.02, 0.78, 0.18), Vector3(0.035, 0.055, 0.28), wheel_material)
		_box_mesh(car, "Side_Skirt", Vector3(x * 1.0, 0.28, 0), Vector3(0.08, 0.15, 2.1), trim)
	_box_mesh(car, "Dashboard", Vector3(0, 0.84, -0.68), Vector3(1.35, 0.22, 0.35), trim)
	_box_mesh(car, "Driver_Seat", Vector3(-0.38, 0.88, 0.4), Vector3(0.56, 0.62, 0.54), rubber)
	_box_mesh(car, "Passenger_Seat", Vector3(0.38, 0.88, 0.4), Vector3(0.56, 0.62, 0.54), rubber)
	for wheel_x in [-0.95, 0.95]:
		for wheel_z in [-1.28, 1.28]:
			var wheel := VehicleWheel3D.new()
			wheel.name = "Wheel_FL" if wheel_x < 0 and wheel_z < 0 else "Wheel_FR" if wheel_x > 0 and wheel_z < 0 else "Wheel_RL" if wheel_x < 0 else "Wheel_RR"
			wheel.position = Vector3(wheel_x, -0.2, wheel_z)
			wheel.wheel_radius = 0.38
			wheel.wheel_rest_length = 0.23
			wheel.use_as_steering = wheel_z < 0
			wheel.use_as_traction = wheel_z > 0
			wheel.wheel_friction_slip = 1.45
			wheel.suspension_stiffness = 34.0
			wheel.suspension_max_force = 6000.0
			wheel.wheel_roll_influence = 0.12
			car.add_child(wheel)
			var visual := Node3D.new()
			visual.name = "Wheel_Visual"
			wheel.add_child(visual)
			var tire := CylinderMesh.new()
			tire.radial_segments = 14
			tire.top_radius = 0.38
			tire.bottom_radius = 0.38
			tire.height = 0.24
			var tire_mesh := MeshInstance3D.new()
			tire_mesh.mesh = tire
			tire_mesh.rotation.z = PI * 0.5
			tire_mesh.material_override = rubber
			visual.add_child(tire_mesh)
			var rim := CylinderMesh.new()
			rim.radial_segments = 10
			rim.top_radius = 0.22
			rim.bottom_radius = 0.22
			rim.height = 0.255
			var rim_mesh := MeshInstance3D.new()
			rim_mesh.mesh = rim
			rim_mesh.rotation.z = PI * 0.5
			rim_mesh.material_override = wheel_material
			visual.add_child(rim_mesh)
	car.set_paint(paint)
	player.vehicle = car

func _spawn_enemies() -> void:
	_spawn_enemy("Raider_Alpha", Vector3(-4.3, 0, -17.0), false)
	_spawn_enemy("Raider_Bravo", Vector3(4.8, 0, -22), false)
	_spawn_enemy("Raider_Charlie", Vector3(-3.8, 0, -34), false)
	_spawn_enemy("WARLORD_District_Boss", Vector3(0, 0, -48), true)

func _spawn_enemy(enemy_name: String, pos: Vector3, boss: bool) -> void:
	var enemy := RaiderAI.new()
	enemy.name = enemy_name
	enemy.position = pos
	enemy.is_boss = boss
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
	player.health_changed.connect(_on_player_health_changed)
	car.condition_changed.connect(_on_car_condition_changed)
	car.vehicle_disabled.connect(func(): hud.show_toast("VEHICLE DISABLED - ENGINE DAMAGED", 2.0))
	player.player_died.connect(func(): hud.show_toast("RESPAWNING...", 3.0))
	player.hit_confirmed.connect(hud.show_hit_marker)
	player.combat_call.connect(func(text: String): hud.show_toast(text, 0.7))

func _on_player_health_changed(current: int, _maximum: int) -> void:
	if current <= 30 and current > 0:
		hud.show_toast("LOW HEALTH", 0.8)

func _on_car_condition_changed(current: float, _maximum: float) -> void:
	if current <= 25.0 and current > 0.0:
		hud.show_toast("VEHICLE DAMAGE CRITICAL", 0.7)