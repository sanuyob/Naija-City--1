extends FleetVehicle
class_name FleetPlane
## Flies by its wings: lift from the angle the air meets them, drag that rises
## with lift, a stall when that angle is too steep, and control surfaces that
## only bite when there is air over them. Rolls on three wheels on the ground.

const AIR := 1.2
const STALL := 0.27

## The power lever, 0 to 1, moved by the up and down buttons.
var power := 0.0
var stalled := false
var _area := 16.0

func _balance() -> float:
	return size.y * 0.3

## The legs are three balls under the wheels that slide freely; their grip is
## worked out here, which stays steady at any speed and load.
func _build() -> void:
	angular_damp = 1.2
	linear_damp = 0.0
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	_area = mass / 42.0
	var slick := PhysicsMaterial.new()
	slick.friction = 0.0
	physics_material_override = slick
	var source: Node3D = VehicleCatalog.scene(model).instantiate()
	var lowest := 0.3
	for part: MeshInstance3D in source.find_children("Wheel_*", "MeshInstance3D", true, false):
		var radius := part.mesh.get_aabb().size.y * 0.5
		var ball := CollisionShape3D.new()
		ball.shape = SphereShape3D.new()
		ball.shape.radius = radius
		ball.position = Vector3(part.position.x, radius, part.position.z)
		add_child(ball)
		lowest = maxf(lowest, radius)
	source.free()
	var axis := lowest * 2.6 + size.z * 0.06
	_box(Vector3(0, axis, 0), Vector3(size.z * 0.12, size.z * 0.11, size.z * 0.82))
	_box(Vector3(0, axis - 0.15, -size.z * 0.02), Vector3(size.x * 0.96, 0.18, size.z * 0.16))

func view_arm() -> float:
	return clampf(size.z * 1.4 + 3.0, 12.0, 30.0)

func airborne() -> bool:
	var from := global_position + global_basis.y * 0.5
	var query := PhysicsRayQueryParameters3D.create(from, from - global_basis.y * 0.75, Projectile.WORLD)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func angle_of_attack() -> float:
	var local := global_basis.inverse() * linear_velocity
	if -local.z < 4.0:
		return 0.0
	return atan2(-local.y, -local.z)

func _drive(delta: float) -> void:
	var flying := driver != null and condition > 0.0
	power = clampf(power + lift_input * delta * 0.6, 0.0, 1.0) if flying else move_toward(power, 0.0, delta)
	var forward := -global_basis.z
	var up := global_basis.y
	var right := global_basis.x
	var speed := linear_velocity.length()
	var pressure := 0.5 * AIR * speed * speed
	var ratio := clampf(speed * 3.6 / top_kph, 0.0, 1.0)
	apply_central_force(forward * drive_force * power * (1.0 - ratio * ratio) * lerpf(0.2, 1.0, damage.engine))
	var on_ground := not airborne()
	if on_ground:
		_roll_along(flying, speed)
	if speed < 1.0:
		stalled = false
		return
	var angle := angle_of_attack()
	stalled = absf(angle) > STALL and speed > 6.0
	var lift := clampf(0.35 + angle * 5.2, -1.0, 1.75)
	if stalled:
		lift *= 0.45
	var wing := right.cross(linear_velocity).normalized()
	apply_central_force(wing * pressure * _area * lift * lerpf(0.5, 1.0, condition / maximum_condition))
	var drag := 0.03 + 0.055 * lift * lift + (0.25 if stalled else 0.0)
	apply_central_force(-linear_velocity.normalized() * pressure * _area * drag)
	# The tail keeps the nose into the air; the surfaces pull against it.
	var bite := clampf(pressure / 700.0, 0.0, 2.2)
	var span := size.x
	var wind := linear_velocity.normalized()
	var weather := forward.cross(wind)
	apply_torque(weather * mass * bite * 3.0 * (2.0 if stalled else 1.0))
	if not flying:
		return
	# Stick back (down the screen) raises the nose.
	var pitch := -throttle_input
	var roll := steering_input
	if on_ground:
		# Nose-wheel steering; the wings stay level and only the elevator works.
		# Rotation: with air enough over the tail the elevator lifts the nose,
		# at a steady rate and no further than the tail allows.
		if bite > 0.75:
			var wanted := pitch * 0.35 if forward.y < 0.16 else minf(0.0, pitch * 0.35)
			angular_velocity += right * (wanted - angular_velocity.dot(right)) * minf(1.0, delta * 20.0)
			if pitch > 0.0 and forward.y < 0.16:
				apply_torque(right * pitch * mass * _g() * 0.9)
		return
	var spin := global_basis.inverse() * angular_velocity
	apply_torque(right * (pitch * 3.4 - spin.x * 1.8) * mass * bite)
	apply_torque(forward * (roll * 7.0 + spin.z * 5.0) * mass * bite * span / 10.0)
	apply_torque(up * (-roll * 1.2 - spin.y * 1.4) * mass * bite)
	# It will not be pulled over backwards or pushed straight down, and with
	# the stick let go the nose settles gently on the horizon.
	if absf(forward.y) > 0.42 and signf(pitch) != -signf(forward.y):
		apply_torque(-right * signf(forward.y) * (absf(forward.y) - 0.42) * mass * bite * 14.0)
	if absf(pitch) < 0.05 and not stalled:
		apply_torque(-right * forward.y * mass * bite * 2.0)
	if absf(roll) < 0.05:
		# Gentle return to wings level.
		apply_torque(forward * right.y * mass * bite * 6.0 * span / 10.0)

## Tyres on the ground: no sliding sideways, brakes, and the nose wheel steers.
func _roll_along(flying: bool, speed: float) -> void:
	var ahead := -global_basis.z
	var side := global_basis.x
	apply_central_force(-side * linear_velocity.dot(side) * mass * 6.0)
	var slowing := 9.0 if (brake_input or not flying) else 0.25
	apply_central_force(-ahead * clampf(linear_velocity.dot(ahead), -1.0, 1.0) * mass * slowing)
	var turn := -steering_input * clampf(speed / 6.0, 0.0, 1.0) * clampf(1.0 - speed / 45.0, 0.25, 1.0) if flying else 0.0
	angular_velocity.y = move_toward(angular_velocity.y, turn, get_physics_process_delta_time() * 3.0)

func _process(delta: float) -> void:
	super(delta)
	for name: String in parts:
		if name.begins_with("Prop_"):
			parts[name].rotate_z(delta * (6.0 + power * 45.0) * (1.0 if driver != null else 0.0))
	if driver != null:
		engine_status = "STALL" if stalled else "POWER %d%%" % roundi(power * 100.0)
