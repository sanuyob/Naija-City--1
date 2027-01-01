extends FleetVehicle
class_name FleetHelicopter
## Held up by its rotor: it leans to travel, turns with the tail rotor, holds
## its height when the collective is left alone, and suffers for a bent blade.

## 0 to 1: the rotor takes a few seconds to come up to speed.
var spool := 0.0

func _balance() -> float:
	return 0.9

func _build() -> void:
	angular_damp = 2.5
	_box(Vector3(0, 1.55, -0.3), Vector3(2.0, 1.9, 4.4))
	_box(Vector3(0, 2.1, 3.8), Vector3(0.5, 0.6, 4.4))
	for side: float in [-0.95, 0.95]:
		_box(Vector3(side, 0.14, -0.3), Vector3(0.14, 0.28, 3.3))

func view_arm() -> float:
	return 14.0

func _drive(delta: float) -> void:
	var run := driver != null and condition > 0.0
	spool = move_toward(spool, 1.0 if run else 0.0, delta * (0.45 if run else 0.2))
	if spool <= 0.01:
		return
	var up := global_basis.y
	var health := damage.rotor * spool
	var climb := lift_input * 7.0 if run else -2.0
	var wanted := _g() + (climb - linear_velocity.y) * 2.2
	var lift := clampf(wanted, 0.0, _g() * 1.7) * mass * health
	if spool > 0.9:
		apply_central_force(up * lift / maxf(0.75, up.y))
	# Lean forward to go forward; level again when the stick is let go.
	var forward := -global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	var grounded := _on_ground()
	var pitch := 0.0 if grounded or not run else throttle_input * 0.32
	var bank := 0.0 if grounded or not run else steering_input * 0.16
	var target := Vector3.UP.rotated(right, -pitch).rotated(forward, bank)
	apply_torque((up.cross(target) * 9.0 - (angular_velocity - Vector3.UP * angular_velocity.y) * 4.0) * mass)
	var turn := -steering_input * 1.1 if run and not grounded else 0.0
	if damage.rotor < 0.4 and not grounded:
		turn += 2.5 * (1.0 - damage.rotor)
	angular_velocity.y = move_toward(angular_velocity.y, turn, delta * 2.5)
	var drift := Vector3(linear_velocity.x, 0, linear_velocity.z)
	apply_central_force(-drift * mass * (1.6 if grounded else 0.18))

func _on_ground() -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.4, global_position + Vector3.DOWN * 0.3, Projectile.WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _process(delta: float) -> void:
	super(delta)
	if parts.has("Rotor"):
		parts.Rotor.rotate_y(spool * 24.0 * delta)
	if parts.has("TailRotor"):
		parts.TailRotor.rotate_x(spool * 40.0 * delta)
