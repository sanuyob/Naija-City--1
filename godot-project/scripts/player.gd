extends CharacterBody3D
class_name UrbanPlayer

signal health_changed(current: int, maximum: int)
signal ammo_changed(current: int, reserve: int)
signal weapon_fired
signal hit_confirmed
signal player_died
signal melee_landed

@export var walk_speed: float = 5.4
@export var sprint_speed: float = 8.1
@export var jump_velocity: float = 6.8
@export var mouse_sensitivity: float = 0.0025
@export var max_health: int = 100
@export var shot_damage: int = 34
@export var headshot_damage: int = 58
@export var melee_damage: int = 42

var health: int = 100
var ammo: int = 24
var reserve_ammo: int = 120
var is_driving: bool = false
var fire_down: bool = false
var _fire_request_pending: bool = false
var _shots_fired: int = 0
var touch_move: Vector2 = Vector2.ZERO
var touch_brake: bool = false
var touch_jump: bool = false
var touch_melee: bool = false
var vehicle: UrbanCoupe
var camera_pivot: Node3D
var camera_arm: SpringArm3D
var camera: Camera3D
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var _shot_timer: float = 0.0
var _reload_timer: float = 0.0
var _melee_timer: float = 0.0
var _respawn_timer: float = -1.0
var _flash_timer: float = 0.0
var _recoil_pitch: float = 0.0
var _react_timer: float = 0.0
var _combo_step: int = 0
var _spawn_position: Vector3 = Vector3(0.3, 0.0, 15.3)
var _collision_shape: CollisionShape3D
var _visual: Node3D
var _anim_player: AnimationPlayer
var _muzzle_light: OmniLight3D
var _muzzle_mesh: MeshInstance3D
var _last_animation: String = ""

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
	_build_weapon_effects()
	_build_camera()
	health_changed.emit(health, max_health)
	ammo_changed.emit(ammo, reserve_ammo)

func _build_character_model() -> void:
	var packed := load("res://assets/models/Naija_Operator.glb") as PackedScene
	if packed == null:
		push_error("Naija_Operator.glb could not be loaded; no player visual is available.")
		return
	_visual = packed.instantiate() as Node3D
	_visual.name = "Naija_Operator_Animated_Model"
	_visual.position = Vector3.ZERO
	_visual.scale = Vector3.ONE
	add_child(_visual)
	_anim_player = _find_animation_player(_visual)
	_play_animation("Combat Idle", 0.0)

func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _play_animation(animation_name: String, blend: float = 0.16) -> void:
	if _anim_player == null or not _anim_player.has_animation(animation_name):
		return
	if _last_animation == animation_name and _anim_player.is_playing():
		return
	_last_animation = animation_name
	_anim_player.play(animation_name, blend)

func _build_weapon_effects() -> void:
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "Carbine_Muzzle_Flash_Light"
	_muzzle_light.position = Vector3(0.17, 1.3, -1.04)
	_muzzle_light.light_color = Color(1.0, 0.55, 0.16)
	_muzzle_light.light_energy = 2.7
	_muzzle_light.omni_range = 4.0
	_muzzle_light.visible = false
	add_child(_muzzle_light)
	_muzzle_mesh = MeshInstance3D.new()
	_muzzle_mesh.name = "Carbine_Muzzle_Flash"
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.085
	flash_mesh.height = 0.20
	flash_mesh.radial_segments = 10
	flash_mesh.rings = 6
	_muzzle_mesh.mesh = flash_mesh
	_muzzle_mesh.position = _muzzle_light.position
	var flash_material := StandardMaterial3D.new()
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_material.albedo_color = Color(1.0, 0.48, 0.09, 0.96)
	flash_material.emission_enabled = true
	flash_material.emission = Color(1.0, 0.35, 0.055)
	flash_material.emission_energy_multiplier = 4.0
	_muzzle_mesh.material_override = flash_material
	_muzzle_mesh.visible = false
	add_child(_muzzle_mesh)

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

func _update_camera_rotation() -> void:
	if camera_pivot != null:
		# Apply visible weapon kick to the camera, then recover smoothly in physics.
		camera_pivot.global_rotation = Vector3(look_pitch - _recoil_pitch, look_yaw, 0.0)

func request_fire(pressed: bool) -> void:
	if pressed:
		_fire_request_pending = true
		fire_down = true
	else:
		fire_down = false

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
	_melee_timer = maxf(0.0, _melee_timer - delta)
	_recoil_pitch = move_toward(_recoil_pitch, 0.0, delta * 0.12)
	_react_timer = maxf(0.0, _react_timer - delta)
	_update_camera_rotation()
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_muzzle_light.visible = false
			_muzzle_mesh.visible = false
	if _respawn_timer >= 0.0:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return
	if Input.is_action_just_pressed("interact"):
		try_enter_or_exit_vehicle()
	if Input.is_action_just_pressed("reload"):
		reload_weapon()
	if _fire_request_pending or fire_down or Input.is_action_pressed("fire"):
		_fire_weapon()
	if Input.is_action_just_pressed("melee") or touch_melee:
		_try_melee_attack()
		touch_melee = false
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
	var sprinting := Input.is_key_pressed(KEY_SHIFT) and direction.length_squared() > 0.03
	var target_speed := sprint_speed if sprinting else walk_speed
	velocity.x = move_toward(velocity.x, direction.x * target_speed, 24.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * target_speed, 24.0 * delta)
	if is_on_floor():
		if Input.is_action_just_pressed("jump") or touch_jump:
			velocity.y = jump_velocity
			_play_animation("Jump", 0.06)
		touch_jump = false
	else:
		velocity.y -= 18.0 * delta
	if direction.length_squared() > 0.03:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 12.0 * delta)
		if is_on_floor() and _react_timer <= 0.0:
			_play_animation("Sprint" if sprinting else "Run")
	elif is_on_floor() and not fire_down and _react_timer <= 0.0 and _melee_timer <= 0.0:
		_play_animation("Combat Idle")
	move_and_slide()

func _muzzle_position() -> Vector3:
	return global_position + Vector3.UP * 1.30 - global_transform.basis.z * 0.66 + global_transform.basis.x * 0.18

func _show_muzzle_flash() -> void:
	if _muzzle_light == null:
		return
	var point := Vector3(0.18, 1.30, -1.00)
	_muzzle_light.position = point
	_muzzle_mesh.position = point
	_muzzle_light.visible = true
	_muzzle_mesh.visible = true
	_flash_timer = 0.055

func _spawn_tracer(start: Vector3, finish: Vector3, enemy_style: bool = false) -> void:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.72, 0.28, 0.8) if not enemy_style else Color(1.0, 0.35, 0.16, 0.66)
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 2.2
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	mesh.surface_add_vertex(to_local(start))
	mesh.surface_add_vertex(to_local(finish))
	mesh.surface_end()
	var tracer := MeshInstance3D.new()
	tracer.name = "Hitscan_Tracer"
	tracer.mesh = mesh
	add_child(tracer)
	get_tree().create_timer(0.075).timeout.connect(func(): if is_instance_valid(tracer): tracer.queue_free())

func _enemy_for_collider(collider: Object) -> RaiderAI:
	if not collider is Node:
		return null
	var current := collider as Node
	while current != null:
		if current is RaiderAI:
			return current as RaiderAI
		current = current.get_parent()
	return null

func _try_acquire_target(origin: Vector3, direction: Vector3, max_distance: float) -> Dictionary:
	var best: RaiderAI
	var best_distance := max_distance
	# A wider but still directional cone makes touch aiming practical without
	# shooting through walls; every acquired target must still pass a LOS ray.
	var best_dot := 0.92
	for candidate in get_tree().get_nodes_in_group("enemies"):
		var enemy := candidate as RaiderAI
		if enemy == null or not is_instance_valid(enemy) or enemy.health <= 0:
			continue
		var aim_point: Vector3 = enemy.global_position + Vector3.UP * (1.22 if not enemy.is_boss else 1.55)
		var offset := aim_point - origin
		var distance := offset.length()
		var alignment := direction.dot(offset.normalized())
		if alignment < best_dot or (absf(alignment - best_dot) < 0.0001 and distance >= best_distance):
			continue
		var los := PhysicsRayQueryParameters3D.create(origin, aim_point)
		los.exclude = [get_rid()]
		los.collision_mask = 0xFFFFFFFF
		var los_hit := get_world_3d().direct_space_state.intersect_ray(los)
		if los_hit.is_empty() or _enemy_for_collider(los_hit.get("collider")) == enemy:
			best = enemy
			best_distance = distance
			best_dot = alignment
	if best != null:
		return {"target": best, "position": best.global_position + Vector3.UP * 1.2, "distance": best_distance}
	return {}

func _fire_weapon() -> void:
	if is_driving or _shot_timer > 0.0 or _reload_timer > 0.0:
		return
	if camera == null or not is_instance_valid(camera):
		return
	if ammo <= 0:
		_fire_request_pending = false
		reload_weapon()
		return
	_fire_request_pending = false
	_shot_timer = 0.13
	_shots_fired += 1
	_recoil_pitch = minf(0.035, _recoil_pitch + 0.014)
	ammo -= 1
	ammo_changed.emit(ammo, reserve_ammo)
	weapon_fired.emit()
	_show_muzzle_flash()
	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z.normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 100.0)
	query.exclude = [get_rid()]
	query.collision_mask = 0xFFFFFFFF
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var enemy := _enemy_for_collider(hit.get("collider")) if not hit.is_empty() else null
	var impact_point: Vector3 = hit.get("position", origin + direction * 48.0)
	if enemy == null:
		var acquired := _try_acquire_target(origin, direction, 90.0)
		if not acquired.is_empty():
			enemy = acquired.target
			impact_point = acquired.position
	if enemy != null and is_instance_valid(enemy):
		var damage := headshot_damage if impact_point.y > enemy.global_position.y + (1.55 if enemy.is_boss else 1.43) else shot_damage
		enemy.take_damage(damage, global_position)
		hit_confirmed.emit()
		impact_point = impact_point
	elif not hit.is_empty():
		impact_point = hit.position
	else:
		impact_point = origin + direction * 42.0
	_spawn_tracer(_muzzle_position(), impact_point)
	# A brief impact spark is visible even when a round hits scenery.
	_spawn_impact_spark(impact_point, enemy != null)

func _spawn_impact_spark(point: Vector3, is_flesh: bool) -> void:
	var marker := MeshInstance3D.new()
	marker.name = "Shot_Impact_Spark"
	var sphere := SphereMesh.new()
	sphere.radius = 0.055 if is_flesh else 0.035
	sphere.height = sphere.radius * 2.0
	marker.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.28, 0.08) if is_flesh else Color(1.0, 0.72, 0.28)
	mat.emission_energy_multiplier = 2.5
	marker.material_override = mat
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		scene_root = get_tree().root
	scene_root.add_child(marker)
	marker.global_position = point
	get_tree().create_timer(0.11).timeout.connect(func(): if is_instance_valid(marker): marker.queue_free())

func _try_melee_attack() -> void:
	if is_driving or _melee_timer > 0.0:
		return
	_combo_step = (_combo_step + 1) % 3
	var kick := _combo_step == 2
	_melee_timer = 0.84 if kick else 0.62
	_play_animation("Front Kick" if kick else "Cross Punch", 0.06)
	var forward := -global_transform.basis.z.normalized()
	var best: RaiderAI
	var best_distance := 2.25
	for candidate in get_tree().get_nodes_in_group("enemies"):
		var enemy := candidate as RaiderAI
		if enemy == null or not is_instance_valid(enemy) or enemy.health <= 0:
			continue
		var offset: Vector3 = enemy.global_position - global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < best_distance and distance > 0.05 and forward.dot(offset.normalized()) > 0.25:
			best = enemy
			best_distance = distance
	if best != null:
		best.take_damage(melee_damage + (18 if kick else 0), global_position)
		if best.has_method("apply_knockback"):
			best.apply_knockback(forward * 4.2 + Vector3.UP * 1.0)
		melee_landed.emit()

func try_enter_or_exit_vehicle() -> void:
	if is_driving:
		exit_vehicle()
		return
	if not is_instance_valid(vehicle) or vehicle.get_condition() <= 0.0:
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

func take_damage(amount: int, attacker_position: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0 or _respawn_timer >= 0.0:
		return
	health = maxi(0, health - amount)
	if health > 0:
		_react_timer = 0.30
		if attacker_position != Vector3.ZERO:
			var push := global_position - attacker_position
			push.y = 0.0
			if push.length_squared() > 0.001:
				velocity += push.normalized() * 2.2
		_play_animation("Hit React", 0.05)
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
	_play_animation("Combat Idle", 0.0)

func reload_weapon() -> void:
	if _reload_timer > 0.0 or ammo >= 24 or reserve_ammo <= 0:
		return
	_reload_timer = 1.15
	var amount := mini(24 - ammo, reserve_ammo)
	ammo += amount
	reserve_ammo -= amount
	ammo_changed.emit(ammo, reserve_ammo)