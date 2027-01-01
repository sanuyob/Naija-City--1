extends VehicleBody3D
class_name UrbanCoupe

signal condition_changed(current: float, maximum: float)
signal vehicle_disabled
signal impact_registered(intensity: float, point: Vector3, target: Node)
signal thruster_state_changed(active: bool, overheated: bool)

@export var maximum_condition: float = 100.0
@export var maximum_engine_force: float = 6200.0
@export var maximum_brake: float = 54.0
@export var maximum_steering: float = 0.5
@export var normal_top_speed_kph: float = 260.0
@export var boosted_top_speed_kph: float = 520.0
@export var thruster_top_speed_kph: float = 1000.0
@export var thruster_force: float = 60000.0
@export var boost_force: float = 28000.0

var condition: float = 100.0
var driver: Node3D
var throttle_input: float = 0.0
var steering_input: float = 0.0
var brake_input: bool = false
var thrust_pressed: bool = false
var boost_pressed: bool = false
var drift_pressed: bool = false
var nitro_active: bool = false
var autopilot_enabled: bool = false
var autopilot_target: Vector3 = Vector3.ZERO
var camera_mode: int = 0
var thruster_energy: float = 100.0
var boost_energy: float = 100.0
var nitro_energy: float = 100.0
var thruster_temperature: float = 22.0
var thruster_overheated: bool = false
var engine_rpm: float = 850.0
var current_gear: int = 1
var engine_status: String = "READY"
var last_impact_intensity: float = 0.0
var last_impact_point: Vector3 = Vector3.ZERO

var _speed_before_impact: float = 0.0
var _last_impact_time: float = -10.0
var _last_telemetry_time: float = 0.0
var _thrusters_active: bool = false
var _wheel_nodes: Array[VehicleWheel3D] = []
var _rear_wheels: Array[VehicleWheel3D] = []
var _thruster_materials: Array[StandardMaterial3D] = []
var _thruster_lights: Array[OmniLight3D] = []
var _thruster_particles: Array[GPUParticles3D] = []
var _drift_smoke: Array[GPUParticles3D] = []
var _damage_meshes: Array[MeshInstance3D] = []
var _damage_seed: int = 0

func _ready() -> void:
	condition = maximum_condition
	mass = 1760.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.38, 0.0)
	linear_damp = 0.055
	angular_damp = 0.82
	contact_monitor = true
	max_contacts_reported = 16
	can_sleep = false
	body_entered.connect(_on_body_entered)
	for node in find_children("*", "VehicleWheel3D", true, false):
		var wheel := node as VehicleWheel3D
		if wheel == null:
			continue
		_wheel_nodes.append(wheel)
		wheel.wheel_friction_slip = 1.65
		wheel.suspension_stiffness = 38.0
		wheel.suspension_max_force = 7800.0
		wheel.wheel_roll_influence = 0.09
		wheel.damping_compression = 0.36
		wheel.damping_relaxation = 0.52
		wheel.wheel_radius = 0.43
		if not wheel.use_as_steering:
			_rear_wheels.append(wheel)
	_create_thruster_fx()
	_create_drift_fx()
	brake = 1.8
	condition_changed.emit(condition, maximum_condition)

func _create_thruster_fx() -> void:
	for side in [-1.0, 1.0]:
		var light := OmniLight3D.new()
		light.name = "Thruster_Glow_L" if side < 0.0 else "Thruster_Glow_R"
		light.position = Vector3(side * 0.51, 0.12, 2.58)
		light.light_color = Color(0.22, 0.48, 1.0)
		light.light_energy = 0.0
		light.omni_range = 5.5
		add_child(light)
		_thruster_lights.append(light)
		var particles := GPUParticles3D.new()
		particles.name = "Thruster_Plasma_L" if side < 0.0 else "Thruster_Plasma_R"
		particles.position = Vector3(side * 0.51, 0.12, 2.62)
		particles.amount = 72
		particles.lifetime = 0.42
		particles.emitting = false
		particles.explosiveness = 0.0
		particles.randomness = 0.25
		var process := ParticleProcessMaterial.new()
		process.direction = Vector3(0.0, 0.0, 1.0)
		process.spread = 9.0
		process.initial_velocity_min = 9.0
		process.initial_velocity_max = 31.0
		process.gravity = Vector3(0.0, -0.8, 0.0)
		process.scale_min = 0.045
		process.scale_max = 0.13
		process.color = Color(0.42, 0.72, 1.0, 0.92)
		particles.process_material = process
		var plume := SphereMesh.new()
		plume.radius = 0.055
		plume.height = 0.11
		var plume_material := StandardMaterial3D.new()
		plume_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		plume_material.albedo_color = Color(0.35, 0.72, 1.0, 0.92)
		plume_material.emission_enabled = true
		plume_material.emission = Color(0.12, 0.42, 1.0)
		plume_material.emission_energy_multiplier = 2.8
		plume.material = plume_material
		particles.draw_pass_1 = plume
		add_child(particles)
		_thruster_particles.append(particles)

func _create_drift_fx() -> void:
	for wheel in _rear_wheels:
		var smoke := GPUParticles3D.new()
		smoke.name = "Rear_Tire_Drift_Smoke"
		smoke.position = wheel.position + Vector3(0.0, -0.22, 0.0)
		smoke.amount = 26
		smoke.lifetime = 0.75
		smoke.emitting = false
		var process := ParticleProcessMaterial.new()
		process.direction = Vector3.UP
		process.spread = 32.0
		process.initial_velocity_min = 0.35
		process.initial_velocity_max = 2.8
		process.gravity = Vector3(0.0, 1.6, 0.0)
		process.scale_min = 0.08
		process.scale_max = 0.26
		process.color = Color(0.48, 0.58, 0.68, 0.36)
		smoke.process_material = process
		var puff := SphereMesh.new()
		puff.radius = 0.12
		puff.height = 0.24
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.5, 0.58, 0.66, 0.3)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		puff.material = material
		smoke.draw_pass_1 = puff
		add_child(smoke)
		_drift_smoke.append(smoke)

func bind_thruster_meshes(root: Node) -> void:
	_thruster_materials.clear()
	_damage_meshes.clear()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		var name := mesh_node.name.to_upper()
		if name.contains("THRUSTER_CORE") or name.contains("THRUSTER_ION_RING") or name.contains("THRUSTER_NOZZLE"):
			if mesh_node.mesh == null:
				continue
			for surface in mesh_node.mesh.get_surface_count():
				var source := mesh_node.get_active_material(surface)
				if source is StandardMaterial3D:
					var glow := source.duplicate() as StandardMaterial3D
					glow.emission_enabled = true
					glow.emission = Color(0.18, 0.48, 1.0)
					glow.emission_energy_multiplier = 0.15
					mesh_node.set_surface_override_material(surface, glow)
					_thruster_materials.append(glow)
		if name == "KORA_A9_GT_BODY" or name.contains("BONNET") or name.contains("BUMPER"):
			_damage_meshes.append(mesh_node)

## How near the player must be to get in, and how the camera follows.
func reach() -> float:
	return 4.5

func view_arm() -> float:
	return 7.0

func view_height() -> float:
	return 2.1

## Where the driver is set down.
func exit_spot(look_yaw: float) -> Vector3:
	var side := Vector3(cos(look_yaw), 0.0, -sin(look_yaw))
	return global_position + side * -2.2 + Vector3.UP * 0.3

func set_controls(throttle: float, steering_value: float, braking: bool) -> void:
	throttle_input = clampf(throttle, -1.0, 1.0)
	steering_input = clampf(steering_value, -1.0, 1.0)
	brake_input = braking

func set_thrust_pressed(value: bool) -> void:
	thrust_pressed = value

func set_boost_pressed(value: bool) -> void:
	boost_pressed = value

func set_drift_pressed(value: bool) -> void:
	drift_pressed = value

func activate_nitro() -> void:
	if nitro_energy >= 12.0 and condition > 0.0:
		nitro_active = true

func toggle_autopilot() -> void:
	autopilot_enabled = not autopilot_enabled
	if autopilot_enabled and autopilot_target == Vector3.ZERO:
		autopilot_target = global_position - global_basis.z * 160.0
	if not autopilot_enabled:
		set_controls(0.0, 0.0, false)

func set_autopilot_target(target: Vector3) -> void:
	autopilot_target = target
	if autopilot_target.distance_to(global_position) < 1.0:
		autopilot_enabled = false

func toggle_camera() -> void:
	camera_mode = 1 - camera_mode

func get_speed_kph() -> float:
	return linear_velocity.length() * 3.6

func get_forward_speed_kph() -> float:
	return linear_velocity.dot(-global_basis.z) * 3.6

func is_thruster_active() -> bool:
	return _thrusters_active

func get_engine_status() -> String:
	return engine_status

func _process(delta: float) -> void:
	var desired_thruster := driver != null and condition > 0.0 and thrust_pressed and throttle_input > 0.0 and thruster_energy > 0.5 and not thruster_overheated
	if desired_thruster != _thrusters_active:
		_thrusters_active = desired_thruster
		thruster_state_changed.emit(_thrusters_active, thruster_overheated)
	if _thrusters_active:
		thruster_energy = maxf(0.0, thruster_energy - 10.0 * delta)
		thruster_temperature = minf(110.0, thruster_temperature + 7.2 * delta)
	else:
		thruster_energy = minf(100.0, thruster_energy + 8.0 * delta)
		thruster_temperature = maxf(22.0, thruster_temperature - 17.0 * delta)
	if thruster_temperature >= 100.0:
		thruster_overheated = true
	elif thruster_overheated and thruster_temperature <= 43.0:
		thruster_overheated = false
	if boost_pressed and driver != null and throttle_input > 0.0 and condition > 0.0 and boost_energy > 0.0:
		boost_energy = maxf(0.0, boost_energy - 34.0 * delta)
	else:
		boost_energy = minf(100.0, boost_energy + 15.0 * delta)
	if nitro_active and driver != null and throttle_input > 0.0:
		nitro_energy = maxf(0.0, nitro_energy - 42.0 * delta)
		if nitro_energy <= 0.0:
			nitro_active = false
	else:
		nitro_energy = minf(100.0, nitro_energy + 8.0 * delta)
	_update_thruster_visuals()
	for smoke in _drift_smoke:
		smoke.emitting = driver != null and drift_pressed and get_speed_kph() > 38.0 and not brake_input
	_update_engine_telemetry()

func _physics_process(delta: float) -> void:
	_speed_before_impact = linear_velocity.length()
	if driver == null and condition > 0.0:
		engine_force = 0.0
		steering = 0.0
		brake = 1.8
		thrust_pressed = false
		boost_pressed = false
		nitro_active = false
	elif condition <= 0.0:
		engine_force = 0.0
		brake = 18.0
		steering = 0.0
		thrust_pressed = false
		boost_pressed = false
		nitro_active = false
		return
	if driver != null and autopilot_enabled:
		_apply_autopilot_controls()
	var forward := -global_basis.z
	var forward_speed := linear_velocity.dot(forward)
	var target_kph := normal_top_speed_kph
	if boost_pressed and boost_energy > 0.0:
		target_kph = boosted_top_speed_kph
	if _thrusters_active or nitro_active:
		target_kph = thruster_top_speed_kph
	var speed_ratio := clampf(absf(forward_speed) * 3.6 / target_kph, 0.0, 1.0)
	var torque_factor := lerpf(1.0, 0.12, pow(speed_ratio, 1.7))
	engine_force = -throttle_input * maximum_engine_force * torque_factor
	if brake_input:
		brake = maximum_brake
	else:
		brake = 0.9 if absf(throttle_input) < 0.03 else 0.0
	var steering_limit := lerpf(1.0, 0.34, clampf(absf(forward_speed) / 55.0, 0.0, 1.0))
	steering = -steering_input * maximum_steering * steering_limit
	if _thrusters_active:
		apply_central_force(forward * thruster_force)
	if boost_pressed and throttle_input > 0.0 and boost_energy > 0.0:
		apply_central_force(forward * boost_force)
	if nitro_active and throttle_input > 0.0:
		apply_central_force(forward * (thruster_force * 0.85))
	if drift_pressed:
		for wheel in _rear_wheels:
			wheel.wheel_friction_slip = 0.78
	else:
		for wheel in _rear_wheels:
			wheel.wheel_friction_slip = 1.65
	var speed_limit := target_kph / 3.6
	var planar := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if planar.length() > speed_limit:
		var limited := planar.normalized() * speed_limit
		linear_velocity.x = limited.x
		linear_velocity.z = limited.z
	# Sideways drag is stronger when the driver releases the drift control.
	if not drift_pressed and planar.length() > 2.0:
		var side := global_basis.x
		var lateral := linear_velocity.dot(side)
		apply_central_force(-side * lateral * mass * (1.25 if not drift_pressed else 0.28))

func _apply_autopilot_controls() -> void:
	if autopilot_target == Vector3.ZERO:
		autopilot_target = global_position - global_basis.z * 160.0
	var to_target := autopilot_target - global_position
	to_target.y = 0.0
	if to_target.length() < 9.0:
		autopilot_enabled = false
		set_controls(0.0, 0.0, true)
		return
	var desired := to_target.normalized()
	var forward := -global_basis.z
	var angle := atan2(forward.cross(desired).y, forward.dot(desired))
	var steer := clampf(angle * 1.75, -1.0, 1.0)
	var throttle := 1.0 if absf(angle) < 0.9 else 0.42
	var ray_from := global_position + Vector3.UP * 0.65
	var ray_to := ray_from + forward * 8.0
	var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, Projectile.WORLD)
	query.exclude = [get_rid()]
	var obstacle := get_world_3d().direct_space_state.intersect_ray(query)
	if not obstacle.is_empty():
		var normal: Vector3 = obstacle.normal
		steer = signf(forward.cross(normal).y) * 0.8
		throttle = 0.28
	set_controls(throttle, steer, false)

func _update_thruster_visuals() -> void:
	var intensity := 0.0
	if _thrusters_active:
		intensity = 1.7 + sin(Time.get_ticks_msec() * 0.026) * 0.18
	elif nitro_active:
		intensity = 2.4
	for light in _thruster_lights:
		light.light_energy = move_toward(light.light_energy, intensity * 2.4, 10.0 * get_process_delta_time())
	for particles in _thruster_particles:
		particles.emitting = _thrusters_active or nitro_active
	for material in _thruster_materials:
		material.emission_energy_multiplier = move_toward(material.emission_energy_multiplier, intensity, 9.0 * get_process_delta_time())

func _update_engine_telemetry() -> void:
	var speed := absf(get_forward_speed_kph())
	engine_rpm = lerpf(850.0, 9200.0, clampf(speed / 1000.0, 0.0, 1.0))
	current_gear = 1 if speed < 70.0 else (2 if speed < 160.0 else (3 if speed < 280.0 else (4 if speed < 480.0 else 5)))
	if condition <= 0.0:
		engine_status = "DISABLED"
	elif thruster_overheated:
		engine_status = "THRUSTER OVERHEAT"
	elif condition <= 25.0:
		engine_status = "CRITICAL DAMAGE"
	elif nitro_active:
		engine_status = "NITRO ENGAGED"
	elif _thrusters_active:
		engine_status = "THRUST ACTIVE"
	elif boost_pressed:
		engine_status = "BOOSTING"
	else:
		engine_status = "OPTIMAL"

func _on_body_entered(body: Node) -> void:
	if body == self or body == driver:
		return
	var body_3d := body as Node3D
	if body_3d == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_impact_time < 0.24 or _speed_before_impact < 3.5:
		return
	_last_impact_time = now
	var forward := -global_basis.z
	var direction: Vector3 = (body_3d.global_position - global_position).normalized()
	if direction.length_squared() < 0.01:
		direction = forward
	var intensity := clampf(_speed_before_impact / 40.0, 0.08, 1.0)
	var point: Vector3 = body_3d.global_position
	last_impact_intensity = intensity
	last_impact_point = point
	var own_damage := clampf((_speed_before_impact - 2.5) * 0.52, 0.8, 32.0)
	apply_vehicle_damage(own_damage)
	if body is RaiderAI:
		var damage := clampi(roundi(_speed_before_impact * 5.6), 18, 320)
		body.take_damage(damage, global_position, point)
		body.velocity += direction * minf(_speed_before_impact * 0.38, 78.0) + Vector3.UP * minf(_speed_before_impact * 0.045, 7.0)
		# Momentum for the body: knocked down, or flung if the blow was fatal.
		var force := clampf(_speed_before_impact * 22.0, 80.0, 260.0)
		if body.health > 0:
			body.fighter.knockdown(global_position, force)
		elif body.visual.ragdoll.active:
			body.visual.ragdoll.start(body.visual._impulses(direction * force + Vector3.UP * force * 0.35))
	elif body_3d.has_method("apply_vehicle_impact"):
		body_3d.call("apply_vehicle_impact", _speed_before_impact, direction, point)
	elif body_3d is RigidBody3D and not body_3d is VehicleBody3D:
		var rigid := body_3d as RigidBody3D
		rigid.apply_central_impulse(direction * minf(_speed_before_impact * rigid.mass * 0.24, 18000.0))
	impact_registered.emit(intensity, point, body)
	_spawn_impact_fx(point, direction, intensity)

func _spawn_impact_fx(point: Vector3, direction: Vector3, intensity: float) -> void:
	var burst := GPUParticles3D.new()
	burst.name = "Vehicle_Impact_Sparks"
	burst.one_shot = true
	burst.explosiveness = 0.96
	burst.amount = int(18 + intensity * 64.0)
	burst.lifetime = 0.7
	burst.position = point
	var process := ParticleProcessMaterial.new()
	process.direction = direction + Vector3.UP * 0.35
	process.spread = 70.0
	process.initial_velocity_min = 2.0
	process.initial_velocity_max = 16.0 + intensity * 32.0
	process.gravity = Vector3(0.0, -12.0, 0.0)
	process.scale_min = 0.025
	process.scale_max = 0.09
	process.color = Color(1.0, 0.66, 0.28, 1.0)
	burst.process_material = process
	var spark := SphereMesh.new()
	spark.radius = 0.035
	spark.height = 0.07
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.62, 0.24)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.35, 0.08)
	material.emission_energy_multiplier = 3.0
	spark.material = material
	burst.draw_pass_1 = spark
	get_tree().current_scene.add_child(burst)
	burst.global_position = point
	burst.finished.connect(burst.queue_free)
	burst.emitting = true

func apply_vehicle_damage(amount: float) -> void:
	if amount <= 0.0 or condition <= 0.0:
		return
	condition = maxf(0.0, condition - amount)
	condition_changed.emit(condition, maximum_condition)
	if condition <= 0.0:
		set_controls(0.0, 0.0, true)
		vehicle_disabled.emit()

func get_condition() -> float:
	return condition

func get_damage_fraction() -> float:
	return 1.0 - condition / maximum_condition
