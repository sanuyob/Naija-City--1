extends FleetVehicle
class_name FleetBoat
## Floats by the water it pushes aside at four corners of the hull, is driven
## by its screw, and only answers the helm while moving through the water.

const WATER := -1.85

func _balance() -> float:
	return -0.3

func _build() -> void:
	gravity_scale = 1.0
	angular_damp = 2.2
	linear_damp = 0.25
	var box := VehicleCatalog.merged(model).get_aabb()
	size = Vector3(box.size.x, maxf(1.0, box.end.y), box.size.z)
	_box(Vector3(0, 0.05, 0), Vector3(size.x * 0.9, 0.7, size.z * 0.92))

## Metres of water over a point of the keel.
func _under(point: Vector3) -> float:
	return WATER - (point.y - 0.3)

func afloat() -> bool:
	return _under(global_position) > -0.1

func _drive(delta: float) -> void:
	var wet := 0
	var now := Time.get_ticks_msec() * 0.001
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.4, 0.4]:
			var point := global_transform * Vector3(x * size.x, 0, z * size.z)
			var swell := sin(now * 1.3 + point.x * 0.2 + point.z * 0.15) * 0.07
			var deep := _under(point) + swell
			if deep <= 0.0:
				continue
			wet += 1
			var offset := point - global_position
			var rising := (linear_velocity + angular_velocity.cross(offset)).y
			var lift := mass * _g() * 0.25 * clampf(deep / 0.3, 0.0, 3.0) - rising * mass * 0.7
			apply_force(Vector3.UP * lift, offset)
	_stay_upright(5.0)
	if wet == 0:
		return
	var forward := -global_basis.z
	var speed := linear_velocity.dot(forward)
	# Water drags hardest against the side of the hull.
	apply_central_force(-global_basis.x * linear_velocity.dot(global_basis.x) * mass * 1.6)
	apply_central_force(-forward * speed * absf(speed) * mass * 0.008)
	if driver == null or condition <= 0.0:
		apply_central_force(-linear_velocity * mass * 0.5)
		return
	var ratio := clampf(absf(speed) * 3.6 / top_kph, 0.0, 1.0)
	var push := throttle_input * drive_force * (1.0 if throttle_input > 0.0 else 0.4) * (1.0 - ratio * ratio) * lerpf(0.3, 1.0, damage.engine)
	apply_central_force(Vector3(forward.x, 0, forward.z).normalized() * push)
	if brake_input:
		apply_central_force(-linear_velocity * mass * 1.2)
	angular_velocity.y = move_toward(angular_velocity.y, -steering_input * lock * clampf(speed / 5.0, -1.0, 1.0), delta * 1.6)

## He steps off only on to something solid.
func exit_spot(look_yaw: float) -> Vector3:
	return super(look_yaw)
