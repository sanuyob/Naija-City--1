extends UrbanCoupe
class_name FleetVehicle
## Any of the generated vehicles, driven with the same controls and HUD as the
## KORA but with the weight, grip and habits of its own kind.

const REST := 0.18
## Made for rough ground: they lose far less off the road.
const ROUGH := ["suv", "luxury_suv", "pickup", "security_pickup", "road_maintenance", "military_transport", "okada", "tipper_truck", "excavator", "bulldozer"]

var model := "sedan"
var kind := "car"
var drive_force := 4600.0
var top_kph := 180.0
var lock := 0.55
var size := Vector3(1.8, 1.5, 4.5)
var parts := {}
var damage: VehicleDamage
## Which of the up and down buttons is held: climb, or the plane's power lever.
var lift_input := 0.0
## How well the ground under it holds: 1 on tarmac.
var grip := 1.0

var _whole: MeshInstance3D
var _detail: Node3D
## Speed taken or given by this step's knocks, in metres a second.
var _knock := 0.0
var _contact := Vector3.ZERO
var _lean: Node3D
var _fire: CPUParticles3D
var _burning := 0.0
var _struck_at := 0.0

static func make(name_of: String) -> FleetVehicle:
	var table: Array = VehicleCatalog.MODELS[name_of]
	var vehicle: FleetVehicle
	match table[0]:
		"boat": vehicle = FleetBoat.new()
		"heli": vehicle = FleetHelicopter.new()
		"plane": vehicle = FleetPlane.new()
		_: vehicle = FleetVehicle.new()
	vehicle.model = name_of
	vehicle.kind = table[0]
	vehicle.mass = table[1]
	vehicle.drive_force = table[2]
	vehicle.top_kph = table[3]
	vehicle.lock = table[4]
	vehicle.name = name_of
	return vehicle

func _ready() -> void:
	damage = VehicleDamage.new(self)
	condition = maximum_condition
	collision_layer = Projectile.CAR
	collision_mask = Projectile.WORLD | Projectile.CAR | Projectile.PLAYER | Projectile.ENEMY
	contact_monitor = true
	max_contacts_reported = 6
	# A sleeping body ignores the forces that fly and float it; idle ones are frozen instead.
	can_sleep = false
	body_entered.connect(_on_body_entered)
	_measure()
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, _balance(), 0)
	angular_damp = 0.8
	linear_damp = 0.05
	_whole = VehicleCatalog.instance(model)
	add_child(_whole)
	_build()
	brake = 4.0

func _balance() -> float:
	return size.y * (0.14 if kind in ["truck", "bus", "tracked"] else 0.2)

func _measure() -> void:
	size = VehicleCatalog.merged(model).get_aabb().size

## Wheels and collision, from where the model's own wheels are.
func _build() -> void:
	var source: Node3D = VehicleCatalog.scene(model).instantiate()
	var spots := {}
	for part: Node3D in source.find_children("Wheel_*", "MeshInstance3D", true, false):
		spots[String(part.name)] = [part.position, (part as MeshInstance3D).mesh.get_aabb().size.y * 0.5]
	source.free()
	if kind == "tracked":
		for x in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				spots["Track%d%d" % [x, z]] = [Vector3(x * size.x * 0.3, 0.45, z * 1.4), 0.45]
	var share := mass * _g() / maxf(1.0, spots.size())
	for name: String in spots:
		var wheel := VehicleWheel3D.new()
		wheel.name = name
		var front: bool = name.begins_with("Wheel_F")
		wheel.use_as_steering = front and kind != "tracked"
		wheel.use_as_traction = not front or kind in ["tracked", "truck"]
		wheel.wheel_radius = spots[name][1]
		wheel.wheel_rest_length = REST
		wheel.suspension_travel = 0.16
		# Stiff enough to sag about a third of the travel under its share.
		wheel.suspension_stiffness = clampf(_g() / (spots.size() * 0.045), 30.0, 120.0)
		wheel.suspension_max_force = share * 4.0
		wheel.damping_compression = 0.8
		wheel.damping_relaxation = 0.9
		wheel.wheel_friction_slip = 2.4 if kind in ["bike", "keke"] else (2.6 if kind in ["truck", "bus"] else 1.9)
		wheel.set_meta("slip", wheel.wheel_friction_slip)
		wheel.wheel_roll_influence = 0.0 if kind == "bike" else 0.12
		wheel.position = spots[name][0] + Vector3.UP * (REST - 0.06)
		add_child(wheel)
		_wheel_nodes.append(wheel)
		if not front:
			_rear_wheels.append(wheel)
	var floor_at := 0.32
	for spot in spots.values():
		floor_at = maxf(floor_at, spot[1] * 0.95)
	# Two wheels sag further, so a motorcycle's body rides higher.
	if kind == "bike":
		floor_at *= 1.6
	_box(Vector3(0, (floor_at + size.y * 0.55) * 0.5, 0), Vector3(size.x * 0.9, maxf(0.2, size.y * 0.55 - floor_at), size.z * 0.98))
	_box(Vector3(0, size.y * 0.75, size.z * 0.06), Vector3(size.x * 0.82, size.y * 0.42, size.z * (0.85 if kind in ["bus", "truck"] else 0.55)))

func _box(at: Vector3, extent: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = extent
	shape.position = at
	add_child(shape)

## The project's gravity is heavier than Earth's.
func _g() -> float:
	return float(ProjectSettings.get_setting("physics/3d/default_gravity"))

## Swaps the single distant mesh for the parts, which can move and break.
func detail() -> void:
	if _detail != null:
		return
	_detail = VehicleCatalog.scene(model).instantiate()
	_lean = _detail
	add_child(_detail)
	for part: MeshInstance3D in _detail.find_children("*", "MeshInstance3D", true, false):
		parts[String(part.name)] = part
		if String(part.name).begins_with("Glass_"):
			_detail.set_meta("glass_look", part.mesh.surface_get_material(0))
	for wheel: VehicleWheel3D in _wheel_nodes:
		var shown: Node3D = parts.get(String(wheel.name))
		if shown:
			shown.get_parent().remove_child(shown)
			shown.owner = null
			shown.position = Vector3.ZERO
			wheel.add_child(shown)
	_whole.visible = false

# -------------------------------------------------- what the player code asks

## How near he must be to get in: a lorry is longer than a car.
func reach() -> float:
	return maxf(4.5, size.z * 0.5 + 1.6)

func view_arm() -> float:
	return clampf(size.z * 1.25 + 2.5, 5.0, 26.0)

func view_height() -> float:
	return maxf(2.1, size.y * 0.9)

## Where he is set down: beside the door, on whichever side is open. INF when
## there is nowhere to stand.
func exit_spot(_look_yaw: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var side := global_basis.x
	side.y = 0.0
	side = side.normalized()
	for way: Vector3 in [-side, side, global_basis.z.normalized(), -global_basis.z.normalized()]:
		var out := (size.x if absf(way.dot(side)) > 0.5 else size.z) * 0.5 + 0.9
		var at := global_position + way * out + Vector3.UP * 1.5
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 5.0, Projectile.WORLD))
		if down.is_empty():
			continue
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.34
		capsule.height = 1.82
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(Basis(), down.position + Vector3.UP * 0.98)
		query.collision_mask = Projectile.WORLD | Projectile.CAR
		if space.intersect_shape(query, 1).is_empty():
			return down.position + Vector3.UP * 0.05
	return Vector3.INF

# The KORA's thrusters and boosters are its own.
func set_thrust_pressed(_value: bool) -> void:
	pass

func set_boost_pressed(_value: bool) -> void:
	pass

func activate_nitro() -> void:
	pass

func toggle_autopilot() -> void:
	pass

# ------------------------------------------------------------------- running

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var hardest := 0.0
	var total := Vector3.ZERO
	for i in state.get_contact_count():
		var push := state.get_contact_impulse(i)
		total += push
		if push.length() >= hardest:
			hardest = push.length()
			_contact = to_local(state.get_contact_collider_position(i))
	_knock = total.length() / mass

func _physics_process(delta: float) -> void:
	_feel_impact()
	_drive(delta)

## Only contacts count: the wheels are not among them, so driving does no harm.
func _feel_impact() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _knock > 3.0 and now - _struck_at > 0.3:
		_struck_at = now
		crash(_contact, _knock)
	_knock = 0.0

func crash(at: Vector3, force: float) -> void:
	detail()
	damage.strike(at, force)
	get_tree().call_group("crowd", "sound", "crash", global_position)
	apply_vehicle_damage((force - 2.5) * 2.2)
	last_impact_intensity = clampf(force / 18.0, 0.08, 1.0)
	last_impact_point = to_global(at)
	impact_registered.emit(last_impact_intensity, last_impact_point, self)
	_spawn_impact_fx(last_impact_point, -global_basis.z, last_impact_intensity)

## Raiders run into are knocked down as by the KORA; other knocks are judged by
## what they do to this vehicle's speed.
func _on_body_entered(body: Node) -> void:
	if body is RaiderAI:
		super(body)

func burst_tyre(name_of: String) -> void:
	for wheel: VehicleWheel3D in _wheel_nodes:
		if String(wheel.name) == name_of:
			wheel.wheel_radius *= 0.82
			wheel.set_meta("slip", float(wheel.get_meta("slip")) * 0.55)
			wheel.wheel_friction_slip = float(wheel.get_meta("slip")) * grip

## Tarmac on the roads, the motor park and everything built out over the water;
## bare earth between the buildings.
static func surface(at: Vector3) -> String:
	if at.z > 86.0 or at.z < -150.0:
		return "tarmac"
	if absf(fposmod(at.x - Traffic.XS_FROM + 30.0, 60.0) - 30.0) < 5.0:
		return "tarmac"
	return "tarmac" if Traffic.ZS.any(func(z): return absf(at.z - z) < 5.0) else "earth"

func _feel_ground() -> void:
	var holds := 1.0
	if surface(global_position) == "earth":
		holds = 0.92 if model in ROUGH else 0.68
	if is_equal_approx(holds, grip):
		return
	grip = holds
	for wheel: VehicleWheel3D in _wheel_nodes:
		wheel.wheel_friction_slip = float(wheel.get_meta("slip")) * grip

## Brakes, throttle and steering for wheels and tracks.
func _drive(delta: float) -> void:
	if condition <= 0.0:
		engine_force = 0.0
		brake = mass * 0.01
		return
	if driver == null:
		engine_force = 0.0
		steering = 0.0
		brake = mass * 0.004
		if kind == "bike":
			_stay_upright(30.0)
		return
	_feel_ground()
	# Soft ground drags at the wheels.
	if grip < 1.0:
		apply_central_force(-linear_velocity * Vector3(1, 0, 1) * mass * (1.0 - grip) * 0.6)
	var forward := -global_basis.z
	var speed := linear_velocity.dot(forward)
	var power := lerpf(0.25, 1.0, damage.engine) * lerpf(0.6, 1.0, damage.suspension)
	var ratio := clampf(absf(speed) * 3.6 / top_kph, 0.0, 1.0)
	var push := throttle_input * drive_force * power * (1.0 - pow(ratio, 2.0))
	if throttle_input < 0.0:
		push = throttle_input * drive_force * 0.45 * (1.0 if speed > -8.0 else 0.0)
	engine_force = -push / maxf(1.0, _traction_count())
	brake = 0.0
	if brake_input:
		brake = mass * 0.022
	elif absf(throttle_input) < 0.03:
		brake = mass * 0.0025
	var limit := lerpf(1.0, 0.3, clampf(absf(speed) / 30.0, 0.0, 1.0))
	steering = (-steering_input + damage.pull) * lock * limit
	if kind == "tracked":
		engine_force *= 1.6
		var turn := -steering_input * 0.8
		angular_velocity.y = move_toward(angular_velocity.y, turn, delta * 3.0)
		if absf(speed) * 3.6 > top_kph:
			linear_velocity *= 0.98
		return
	# Tyres resist sliding sideways.
	var slide := linear_velocity.dot(global_basis.x)
	apply_central_force(-global_basis.x * slide * mass * (0.5 if drift_pressed else 2.2 * grip))
	if kind == "bike":
		_stay_upright(30.0)
		angular_velocity.y = move_toward(angular_velocity.y, -steering_input * clampf(speed / 6.0, -1.0, 1.0) * 1.6, delta * 8.0)
		if _lean:
			_lean.rotation.z = lerpf(_lean.rotation.z, -steering_input * clampf(absf(speed) / 16.0, 0.0, 1.0) * 0.55, 1.0 - exp(-7.0 * delta))
	elif kind == "keke":
		_stay_upright(9.0)

func _traction_count() -> float:
	return float(_wheel_nodes.filter(func(w): return w.use_as_traction).size())

func _stay_upright(strength: float) -> void:
	var tilt := global_basis.y.cross(Vector3.UP)
	if kind == "bike":
		# Only against falling over sideways; the wheels look after the rest.
		tilt = global_basis.z * tilt.dot(global_basis.z)
	var roll := global_basis.z * angular_velocity.dot(global_basis.z)
	apply_torque(tilt * mass * strength - roll * mass * strength * 0.16)

func _process(delta: float) -> void:
	_update_engine_telemetry()
	engine_rpm = lerpf(800.0, 5200.0, clampf(get_speed_kph() / maxf(40.0, top_kph), 0.0, 1.0))
	if condition <= 40.0 and condition < maximum_condition:
		_smoke(delta)

## Smoke from a hurt engine; fire when it is nearly gone, and then it dies.
func _smoke(delta: float) -> void:
	if _fire == null:
		_fire = CPUParticles3D.new()
		_fire.position = Vector3(0, size.y * 0.55, -size.z * 0.4)
		_fire.amount = 20
		_fire.lifetime = 1.4
		_fire.local_coords = false
		_fire.direction = Vector3.UP
		_fire.spread = 14.0
		_fire.gravity = Vector3(0, 1.2, 0)
		_fire.initial_velocity_min = 0.6
		_fire.initial_velocity_max = 1.6
		_fire.scale_amount_min = 0.5
		_fire.scale_amount_max = 1.6
		var puff := SphereMesh.new()
		puff.radius = 0.16
		puff.height = 0.32
		puff.radial_segments = 6
		puff.rings = 3
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.vertex_color_use_as_albedo = true
		puff.material = look
		_fire.mesh = puff
		add_child(_fire)
	var alight := condition <= 14.0
	_fire.color = Color(1.0, 0.42, 0.05, 0.85) if alight else Color(0.18, 0.18, 0.19, 0.55)
	if alight and condition > 0.0:
		_burning += delta
		if _burning > 9.0:
			apply_vehicle_damage(condition)
