extends CharacterBody3D
class_name UrbanPlayer

signal health_changed(current: int, maximum: int)
signal ammo_changed(current: int, reserve: int)
signal weapon_fired
signal player_died

@export var walk_speed: float = 5.4
@export var sprint_speed: float = 8.1
@export var jump_velocity: float = 6.8
@export var mouse_sensitivity: float = 0.0025
@export var max_health: int = 100

var health: int = 100
var ammo: int = 24
var reserve_ammo: int = 120
var is_driving: bool = false
var fire_down: bool = false
var touch_move: Vector2 = Vector2.ZERO
var vehicle: UrbanCoupe
var touch_brake: bool = false
var touch_jump: bool = false
var camera_pivot: Node3D
var camera_arm: SpringArm3D
var camera: Camera3D
var look_yaw: float = 0.0
var look_pitch: float = -0.12
var _shot_timer: float = 0.0
var _reload_timer: float = 0.0
var _respawn_timer: float = -1.0
var _spawn_position: Vector3 = Vector3(0.3, 0.0, 15.3)
var _collision_shape: CollisionShape3D
var _visual: Node3D

func _ready() -> void:
	add_to_group("player")
	health = max_health
	_spawn_position = global_position
	_collision_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.39
	capsule.height = 1.92
	_collision_shape.shape = capsule
	_collision_shape.position.y = 0.96
	add_child(_collision_shape)
	_build_character_model()
	_build_camera()
	health_changed.emit(health, max_health)
	ammo_changed.emit(ammo, reserve_ammo)

func _build_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position = Vector3(0, 1.48, 0)
	add_child(camera_pivot)
	camera_arm = SpringArm3D.new()
	camera_arm.name = "ThirdPersonSpringArm"
	camera_arm.spring_length = 5.6
	camera_arm.margin = 0.18
	camera_pivot.add_child(camera_arm)
	camera = Camera3D.new()
	camera.name = "PlayerCamera"
	camera.fov = 67.0
	camera.near = 0.08
	camera.far = 230.0
	camera.current = true
	camera.position = Vector3.ZERO
	camera_arm.add_child(camera)
	_update_camera_rotation()

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.72) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material

func _mesh(parent: Node3D, mesh_resource: Mesh, mesh_name: String, pos: Vector3, material: Material, scale_value: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = mesh_resource
	instance.position = pos
	instance.rotation = rot
	instance.scale = scale_value
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)
	return instance

func _box_mesh(mesh_size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = mesh_size
	return mesh

func _capsule_mesh(radius: float, height: float) -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	return mesh

func _sphere_mesh(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 8
	return mesh

func _build_character_model() -> void:
	_visual = Node3D.new()
	_visual.name = "Operator_Model"
	add_child(_visual)
	var uniform := _mat(Color(0.075, 0.19, 0.19))
	var armour := _mat(Color(0.035, 0.06, 0.065), 0.25)
	var webbing := _mat(Color(0.19, 0.22, 0.18))
	var skin := _mat(Color(0.39, 0.25, 0.17))
	var boots := _mat(Color(0.035, 0.04, 0.042))
	var visor := _mat(Color(0.08, 0.22, 0.25), 0.5, 0.2)
	var metal := _mat(Color(0.055, 0.07, 0.075), 0.7)
	_mesh(_visual, _capsule_mesh(0.19, 0.72), "Left_Trouser", Vector3(-0.19, 0.48, 0), uniform)
	_mesh(_visual, _capsule_mesh(0.19, 0.72), "Right_Trouser", Vector3(0.19, 0.48, 0), uniform)
	_mesh(_visual, _box_mesh(Vector3(0.34, 0.19, 0.44)), "Left_Boot", Vector3(-0.19, 0.12, -0.09), boots)
	_mesh(_visual, _box_mesh(Vector3(0.34, 0.19, 0.44)), "Right_Boot", Vector3(0.19, 0.12, -0.09), boots)
	_mesh(_visual, _capsule_mesh(0.35, 0.86), "Combat_Torso", Vector3(0, 1.2, 0), uniform)
	_mesh(_visual, _box_mesh(Vector3(0.67, 0.69, 0.22)), "Ballistic_Carrier", Vector3(0, 1.23, -0.20), armour)
	for i in range(4):
		_mesh(_visual, _box_mesh(Vector3(0.13, 0.24, 0.10)), "Magazine_Pouch_%d" % i, Vector3(-0.24 + i * 0.16, 1.13, -0.345), webbing)
	_mesh(_visual, _box_mesh(Vector3(0.22, 0.12, 0.035)), "Chest_Patch", Vector3(0, 1.49, -0.33), _mat(Color(0.78, 0.28, 0.08)))
	_mesh(_visual, _box_mesh(Vector3(0.52, 0.62, 0.22)), "Radio_Pack", Vector3(0, 1.24, 0.29), armour)
	for side in [-1, 1]:
		_mesh(_visual, _capsule_mesh(0.13, 0.66), "Arm_%d" % side, Vector3(side * 0.47, 1.19, -0.08), uniform, Vector3.ONE, Vector3(0, 0, deg_to_rad(side * -9)))
		_mesh(_visual, _sphere_mesh(0.19), "Shoulder_Pad_%d" % side, Vector3(side * 0.48, 1.48, -0.02), armour, Vector3(1.15, 0.75, 1.0))
		_mesh(_visual, _box_mesh(Vector3(0.12, 0.22, 0.10)), "Knee_Guard_%d" % side, Vector3(side * 0.19, 0.53, -0.18), webbing)
	_mesh(_visual, _sphere_mesh(0.19), "Head", Vector3(0, 1.83, 0), skin, Vector3(0.9, 1.08, 0.9))
	_mesh(_visual, _sphere_mesh(0.23), "Combat_Helmet", Vector3(0, 1.98, 0.01), armour, Vector3(1.12, 0.72, 1.0))
	_mesh(_visual, _box_mesh(Vector3(0.42, 0.085, 0.055)), "Eye_Protection", Vector3(0, 1.86, -0.17), visor)
	_mesh(_visual, _box_mesh(Vector3(0.16, 0.13, 0.72)), "Rifle_Receiver", Vector3(0.36, 1.18, -0.49), metal)
	_mesh(_visual, _box_mesh(Vector3(0.13, 0.12, 0.56)), "Rifle_Handguard", Vector3(0.36, 1.18, -1.03), armour)
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.035
	barrel.bottom_radius = 0.035
	barrel.height = 0.42
	_mesh(_visual, barrel, "Rifle_Barrel", Vector3(0.36, 1.18, -1.49), metal, Vector3.ONE, Vector3(deg_to_rad(90), 0, 0))
	_mesh(_visual, _box_mesh(Vector3(0.11, 0.28, 0.16)), "Rifle_Magazine", Vector3(0.36, 0.99, -0.68), metal)

func _update_camera_rotation() -> void:
	if camera_pivot != null:
		camera_pivot.global_rotation = Vector3(look_pitch, look_yaw, 0.0)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not is_driving:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not is_driving:
		look_yaw -= event.relative.x * mouse_sensitivity
		look_pitch = clamp(look_pitch - event.relative.y * mouse_sensitivity * 0.72, -0.42, 0.38)
		_update_camera_rotation()
	elif event is InputEventScreenDrag:
		var width := get_viewport().get_visible_rect().size.x
		if event.position.x > width * 0.39:
			look_yaw -= event.relative.x * 0.004
			look_pitch = clamp(look_pitch - event.relative.y * 0.0026, -0.42, 0.38)
			_update_camera_rotation()

func _physics_process(delta: float) -> void:
	_shot_timer = maxf(0.0, _shot_timer - delta)
	_reload_timer = maxf(0.0, _reload_timer - delta)
	if _respawn_timer >= 0.0:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return
	if Input.is_action_just_pressed("interact"):
		try_enter_or_exit_vehicle()
	if Input.is_action_just_pressed("reload"):
		reload_weapon()
	if fire_down or Input.is_action_pressed("fire"):
		_fire_weapon()
	if is_driving and is_instance_valid(vehicle):
		global_position = vehicle.global_position
		var throttle := Input.get_axis("move_back", "move_forward") - touch_move.y
		var steering := Input.get_axis("move_left", "move_right") + touch_move.x
		var brake_pressed := Input.is_action_pressed("brake") or touch_brake
		vehicle.set_controls(clampf(throttle, -1.0, 1.0), clampf(steering, -1.0, 1.0), brake_pressed)
		return
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	input_vector += touch_move
	input_vector = input_vector.limit_length(1.0)
	var forward := Vector3(sin(look_yaw), 0.0, -cos(look_yaw))
	var right := Vector3(cos(look_yaw), 0.0, sin(look_yaw))
	var direction := right * input_vector.x + forward * -input_vector.y
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	var target_speed := sprint_speed if Input.is_key_pressed(KEY_SHIFT) else walk_speed
	velocity.x = move_toward(velocity.x, direction.x * target_speed, 24.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * target_speed, 24.0 * delta)
	if is_on_floor():
		if Input.is_action_just_pressed("jump") or touch_jump:
			velocity.y = jump_velocity
		touch_jump = false
	else:
		velocity.y -= 18.0 * delta
	if direction.length_squared() > 0.03:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 12.0 * delta)
	move_and_slide()

func try_enter_or_exit_vehicle() -> void:
	if is_driving:
		exit_vehicle()
		return
	if not is_instance_valid(vehicle):
		return
	if vehicle.get_condition() <= 0.0:
		return
	if global_position.distance_to(vehicle.global_position) <= 6.2:
		is_driving = true
		vehicle.driver = self
		visible = false
		_collision_shape.disabled = true
		camera_pivot.position.y = 2.05
		camera_arm.spring_length = 7.0

func exit_vehicle() -> void:
	if not is_driving:
		return
	var side := Vector3(cos(look_yaw), 0.0, sin(look_yaw))
	global_position = vehicle.global_position + side * 2.3
	vehicle.set_controls(0.0, 0.0, true)
	vehicle.driver = null
	is_driving = false
	visible = true
	_collision_shape.disabled = false
	camera_pivot.position.y = 1.48
	camera_arm.spring_length = 5.6

func take_damage(amount: int) -> void:
	if amount <= 0 or _respawn_timer >= 0.0:
		return
	health = maxi(0, health - amount)
	health_changed.emit(health, max_health)
	if health == 0:
		player_died.emit()
		if is_driving:
			exit_vehicle()
		visible = false
		velocity = Vector3.ZERO
		_collision_shape.disabled = true
		_respawn_timer = 4.0

func _respawn() -> void:
	global_position = _spawn_position
	velocity = Vector3.ZERO
	health = max_health
	ammo = 24
	reserve_ammo = 120
	visible = true
	_collision_shape.disabled = false
	_respawn_timer = -1.0
	health_changed.emit(health, max_health)
	ammo_changed.emit(ammo, reserve_ammo)

func reload_weapon() -> void:
	if _reload_timer > 0.0 or ammo >= 24 or reserve_ammo <= 0:
		return
	_reload_timer = 1.15
	var amount := mini(24 - ammo, reserve_ammo)
	ammo += amount
	reserve_ammo -= amount
	ammo_changed.emit(ammo, reserve_ammo)

func _fire_weapon() -> void:
	if is_driving or _shot_timer > 0.0 or _reload_timer > 0.0:
		return
	if ammo <= 0:
		reload_weapon()
		return
	_shot_timer = 0.16
	ammo -= 1
	ammo_changed.emit(ammo, reserve_ammo)
	weapon_fired.emit()
	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 90.0)
	query.exclude = [get_rid()]
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit.get("collider")
		if collider != null and collider.has_method("take_damage"):
			collider.take_damage(27)