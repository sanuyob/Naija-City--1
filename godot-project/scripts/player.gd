extends CharacterBody3D
class_name UrbanPlayer

signal health_changed(current: int, maximum: int)
signal ammo_changed(current: int, reserve: int)
signal weapon_fired
signal hit_confirmed
signal player_died
signal melee_landed

const MAGAZINE := 30
const FIRE_INTERVAL := 0.12
const RELOAD_TIME := 1.45
const BULLET_SPEED := 75.0
const PITCH_LIMIT := Vector2(-0.75, 0.62)

@export var walk_speed := 1.7
@export var jog_speed := 4.4
@export var sprint_speed := 6.8
@export var acceleration := 10.0
@export var deceleration := 16.0
@export var jump_velocity := 6.2
@export var mouse_sensitivity := 0.0025
@export var max_health := 100
@export var shot_damage := 34
@export var headshot_damage := 68
@export var melee_damage := 45

var health := 100
var ammo := MAGAZINE
var reserve_ammo := 150
var is_driving := false
var is_alive := true
## Set false while the player is flying the drone.
var controls_enabled := true
var fire_down := false
var sprint_toggle := false
var touch_move := Vector2.ZERO
var touch_brake := false
var touch_jump := false
var touch_melee := false
var touch_slide := false
var parkour: Parkour
## Zip lines in the level: [start, end] pairs.
var zip_lines: Array = []
var vehicle: UrbanCoupe
var visual: CharacterVisual
var camera_pivot: Node3D
var camera_arm: SpringArm3D
var camera: Camera3D
var look_yaw := 0.0
var look_pitch := -0.08
var shots_fired := 0

var _fire_buffer := 0.0
var _shot_timer := 0.0
var _reload_timer := 0.0
var _melee_timer := 0.0
var _aim_hold := 0.0
var _raise_time := 0.0
var _respawn_timer := -1.0
var _spawn_position := Vector3.ZERO
var _fall_peak := 0.0
var _was_airborne := false
var _collision: CollisionShape3D

func _ready() -> void:
	add_to_group("player")
	collision_layer = Projectile.PLAYER
	collision_mask = Projectile.WORLD | Projectile.ENEMY | Projectile.CAR
	floor_snap_length = 0.35
	health = max_health
	_spawn_position = global_position
	_collision = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.82
	_collision.shape = capsule
	_collision.position.y = 0.91
	add_child(_collision)
	visual = CharacterVisual.new("operator")
	add_child(visual)
	_build_camera()
	parkour = Parkour.new(self)
	reset_fall()
	health_changed.emit(health, max_health)
	ammo_changed.emit(ammo, reserve_ammo)

func _build_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.top_level = true
	add_child(camera_pivot)
	camera_arm = SpringArm3D.new()
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	camera_arm.shape = probe
	camera_arm.collision_mask = Projectile.WORLD
	camera_arm.spring_length = 3.4
	camera_pivot.add_child(camera_arm)
	camera = Camera3D.new()
	camera.name = "PlayerCamera"
	camera.fov = 66.0
	camera.near = 0.08
	camera.far = 230.0
	camera.h_offset = 0.65
	camera.v_offset = 0.18
	camera.current = true
	camera_arm.add_child(camera)
	_follow_camera(1.0)

func _follow_camera(weight: float) -> void:
	var anchor := global_position + Vector3.UP * (2.1 if is_driving else 1.55)
	camera_pivot.global_position = camera_pivot.global_position.lerp(anchor, weight)
	camera_pivot.global_rotation = Vector3(look_pitch, look_yaw, 0.0)

func add_look(yaw_delta: float, pitch_delta: float) -> void:
	look_yaw = wrapf(look_yaw + yaw_delta, -PI, PI)
	look_pitch = clampf(look_pitch + pitch_delta, PITCH_LIMIT.x, PITCH_LIMIT.y)

func request_fire(pressed: bool) -> void:
	fire_down = pressed
	if pressed:
		# A quick tap still produces one shot once the weapon is raised.
		_fire_buffer = 0.35

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		request_fire(event.pressed)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		add_look(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity * 0.75)

func _physics_process(delta: float) -> void:
	_shot_timer = maxf(0.0, _shot_timer - delta)
	_melee_timer = maxf(0.0, _melee_timer - delta)
	_fire_buffer = maxf(0.0, _fire_buffer - delta)
	_aim_hold = maxf(0.0, _aim_hold - delta)
	if _reload_timer > 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()
	if not is_alive:
		velocity.x = move_toward(velocity.x, 0.0, deceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, deceleration * delta)
		velocity.y -= 18.0 * delta
		move_and_slide()
		_follow_camera(minf(1.0, delta * 8.0))
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return
	parkour.cooldown = maxf(0.0, parkour.cooldown - delta)
	if controls_enabled and not parkour.active():
		if Input.is_action_just_pressed("interact"):
			try_enter_or_exit_vehicle()
		if Input.is_action_just_pressed("reload"):
			reload_weapon()
	if is_driving:
		_drive()
		_follow_camera(minf(1.0, delta * 14.0))
		return

	var input := Vector2.ZERO
	if controls_enabled:
		input = (Input.get_vector("move_left", "move_right", "move_forward", "move_back") + touch_move).limit_length(1.0)
	var strength := input.length()
	var forward := Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))
	var right := Vector3(cos(look_yaw), 0.0, -sin(look_yaw))
	var direction := (right * input.x - forward * input.y).normalized()
	var jump_pressed := controls_enabled and (Input.is_action_just_pressed("jump") or touch_jump)
	var drop_pressed := controls_enabled and (Input.is_action_just_pressed("slide") or touch_slide)
	touch_jump = false
	touch_slide = false
	if parkour.active():
		parkour.update(delta, direction * strength, jump_pressed, drop_pressed)
		touch_melee = false
		_raise_time = 0.0
		_follow_camera(minf(1.0, delta * 12.0))
		return
	var aiming := controls_enabled and (fire_down or _fire_buffer > 0.0 or _aim_hold > 0.0) and _reload_timer <= 0.0
	var sprinting := strength > 0.9 and not aiming and (Input.is_key_pressed(KEY_SHIFT) or sprint_toggle)
	var speed := 0.0
	if strength > 0.12:
		if sprinting:
			speed = sprint_speed
		elif strength < 0.65 or Input.is_key_pressed(KEY_CTRL):
			speed = walk_speed
		else:
			speed = jog_speed * (0.75 if aiming else 1.0)
	var wanted := Vector2(direction.x, direction.z) * speed
	var rate := acceleration if wanted.length() > Vector2(velocity.x, velocity.z).length() else deceleration
	var planar := Vector2(velocity.x, velocity.z).move_toward(wanted, rate * delta)
	velocity.x = planar.x
	velocity.z = planar.y
	var facing := direction if strength > 0.2 else -global_basis.z
	if is_on_floor():
		if jump_pressed:
			if _try_zip() or parkour.try_jump(facing, sprinting):
				return
			velocity.y = jump_velocity
		elif drop_pressed:
			if (sprinting or Vector2(velocity.x, velocity.z).length() > 4.0) and parkour.start_slide(facing):
				return
			if parkour.try_climb_down(facing):
				return
		elif strength > 0.5 and parkour.cooldown <= 0.0 and parkour.try_auto(direction, sprinting):
			return
	else:
		velocity.y -= 18.0 * delta
		if strength > 0.3 and parkour.try_catch(direction):
			return
		if jump_pressed and parkour.try_wall_run():
			return
	move_and_slide()
	if _check_landing():
		return
	visual.animate_motion(self, velocity, look_yaw, look_pitch, aiming, false, is_on_floor(), delta)
	_follow_camera(minf(1.0, delta * 18.0))

	_raise_time = _raise_time + delta if aiming else 0.0
	var wants_shot := controls_enabled and (fire_down or _fire_buffer > 0.0)
	if wants_shot and _raise_time >= 0.11 and _facing_aim():
		_fire_weapon()
	if controls_enabled and (Input.is_action_just_pressed("melee") or touch_melee):
		_try_melee_attack()
	touch_melee = false

func _try_zip() -> bool:
	for line in zip_lines:
		var hands: Vector3 = global_position + Vector3.UP * 2.0
		if hands.distance_to(line[0]) < 1.5:
			parkour.start_zip(line[0], line[1])
			return true
	return false

func reset_fall() -> void:
	_fall_peak = global_position.y
	_was_airborne = false

## Long drops need a roll; very long ones hurt even then.
func _check_landing() -> bool:
	if not is_on_floor():
		_fall_peak = maxf(_fall_peak, global_position.y) if _was_airborne else global_position.y
		_was_airborne = true
		return false
	if not _was_airborne:
		return false
	var fall := _fall_peak - global_position.y
	reset_fall()
	parkour.wall_run_used = false
	if fall < 2.0:
		return false
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var rolls := planar.length() > 1.5
	var damage := int(maxf(0.0, fall - (4.0 if rolls else 3.0)) * (18.0 if rolls else 24.0))
	if damage > 0:
		take_damage(damage)
	if rolls and is_alive:
		parkour.start_roll(planar.normalized())
		return true
	return false

## Both hands are needed for parkour.
func cancel_weapon() -> void:
	_fire_buffer = 0.0
	_aim_hold = 0.0
	_reload_timer = 0.0

func set_body_height(height: float) -> void:
	var capsule := _collision.shape as CapsuleShape3D
	capsule.height = height
	_collision.position.y = height * 0.5

func _facing_aim() -> bool:
	return absf(wrapf(look_yaw - rotation.y, -PI, PI)) < 1.65

func _drive() -> void:
	if not is_instance_valid(vehicle):
		is_driving = false
		return
	global_position = vehicle.global_position
	var throttle := 0.0
	var steer := 0.0
	var brake := false
	if controls_enabled:
		throttle = Input.get_axis("move_back", "move_forward") - touch_move.y
		steer = Input.get_axis("move_left", "move_right") + touch_move.x
		brake = Input.is_action_pressed("brake") or touch_brake
	vehicle.set_controls(clampf(throttle, -1.0, 1.0), clampf(steer, -1.0, 1.0), brake)

## The point under the crosshair, with a little help for touch aiming.
func aim_point() -> Vector3:
	var centre := camera.get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(centre)
	var direction := camera.project_ray_normal(centre)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 140.0, Projectile.WORLD | Projectile.ENEMY | Projectile.CAR)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	var point: Vector3 = hit.get("position", origin + direction * 90.0)
	if not hit.is_empty() and hit.collider is RaiderAI:
		return point
	var best_dot := cos(deg_to_rad(4.5))
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as RaiderAI
		if enemy == null or enemy.health <= 0:
			continue
		var chest := enemy.chest_position()
		var dot := direction.dot((chest - origin).normalized())
		if dot <= best_dot or origin.distance_to(chest) > 70.0:
			continue
		var sight := PhysicsRayQueryParameters3D.create(origin, chest, Projectile.WORLD)
		if space.intersect_ray(sight).is_empty():
			best_dot = dot
			point = chest
	return point

func _fire_weapon() -> void:
	if _shot_timer > 0.0 or _reload_timer > 0.0:
		return
	if ammo <= 0:
		_fire_buffer = 0.0
		reload_weapon()
		return
	_shot_timer = FIRE_INTERVAL
	_fire_buffer = 0.0
	_aim_hold = 0.55
	ammo -= 1
	shots_fired += 1
	var muzzle := visual.muzzle.global_position
	var chest := global_position + Vector3.UP * 1.4
	# Never let a muzzle poking through a wall shoot from the far side.
	var blocked := PhysicsRayQueryParameters3D.create(chest, muzzle, Projectile.WORLD)
	if not get_world_3d().direct_space_state.intersect_ray(blocked).is_empty():
		muzzle = chest
	var bullet := Projectile.fire(get_parent(), muzzle, aim_point() - muzzle, BULLET_SPEED, shot_damage, Projectile.WORLD | Projectile.ENEMY | Projectile.CAR, self, Color(1.0, 0.72, 0.2))
	bullet.struck.connect(_on_bullet_struck)
	visual.shoot()
	Effects.muzzle_flash(visual.muzzle, Color(1.0, 0.66, 0.22))
	Effects.sound(get_parent(), "shot", muzzle, -4.0)
	add_look(randf_range(-0.004, 0.004), 0.006)
	ammo_changed.emit(ammo, reserve_ammo)
	weapon_fired.emit()
	get_tree().call_group("enemies", "hear_noise", global_position, 45.0)

func _on_bullet_struck(target: Node, _point: Vector3) -> void:
	if target is RaiderAI:
		hit_confirmed.emit()

func reload_weapon() -> void:
	if not is_alive or is_driving or parkour.active() or _reload_timer > 0.0 or ammo >= MAGAZINE or reserve_ammo <= 0:
		return
	_reload_timer = RELOAD_TIME
	visual.reload()
	Effects.sound(get_parent(), "click", global_position + Vector3.UP, 0.0)

func is_reloading() -> bool:
	return _reload_timer > 0.0

func _finish_reload() -> void:
	var amount := mini(MAGAZINE - ammo, reserve_ammo)
	ammo += amount
	reserve_ammo -= amount
	ammo_changed.emit(ammo, reserve_ammo)

func _try_melee_attack() -> void:
	if _melee_timer > 0.0:
		return
	_melee_timer = 0.7
	visual.melee()
	var forward := Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))
	rotation.y = look_yaw
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as RaiderAI
		if enemy == null or enemy.health <= 0:
			continue
		var offset := enemy.global_position - global_position
		offset.y = 0.0
		if offset.length() < 2.1 and forward.dot(offset.normalized()) > 0.25:
			enemy.take_damage(melee_damage, global_position)
			melee_landed.emit()
			return

func try_enter_or_exit_vehicle() -> void:
	if parkour.active():
		return
	if is_driving:
		exit_vehicle()
		return
	if not is_alive or not is_instance_valid(vehicle) or vehicle.get_condition() <= 0.0:
		return
	if global_position.distance_to(vehicle.global_position) <= 4.5:
		is_driving = true
		fire_down = false
		vehicle.driver = self
		visual.visible = false
		_collision.disabled = true
		camera_arm.spring_length = 7.5
		camera.h_offset = 0.0

func exit_vehicle() -> void:
	if not is_driving:
		return
	var side := Vector3(cos(look_yaw), 0.0, -sin(look_yaw))
	global_position = vehicle.global_position + side * -2.2 + Vector3.UP * 0.3
	velocity = Vector3.ZERO
	vehicle.set_controls(0.0, 0.0, true)
	vehicle.driver = null
	is_driving = false
	visual.visible = true
	_collision.disabled = false
	camera_arm.spring_length = 3.4
	camera.h_offset = 0.65

func take_damage(amount: int, attacker_position: Vector3 = Vector3.ZERO, _hit_point: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0 or not is_alive:
		return
	health = maxi(0, health - amount)
	health_changed.emit(health, max_health)
	if health > 0:
		visual.hit()
		return
	if is_driving:
		exit_vehicle()
	is_alive = false
	parkour.cancel()
	fire_down = false
	_reload_timer = 0.0
	_respawn_timer = 4.5
	visual.die()
	player_died.emit()

func _respawn() -> void:
	is_alive = true
	global_position = _spawn_position
	velocity = Vector3.ZERO
	health = max_health
	ammo = MAGAZINE
	reserve_ammo = 150
	visual.revive()
	reset_fall()
	health_changed.emit(health, max_health)
	ammo_changed.emit(ammo, reserve_ammo)
	get_tree().call_group("enemies", "forget_target")
