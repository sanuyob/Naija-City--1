extends VehicleBody3D
class_name UrbanCoupe

signal condition_changed(current: float, maximum: float)
signal vehicle_disabled

@export var maximum_condition: float = 100.0
@export var maximum_engine_force: float = 2600.0
@export var maximum_brake: float = 48.0
@export var maximum_steering: float = 0.48

var condition: float = 100.0
var driver: Node3D
var throttle_input: float = 0.0
var steering_input: float = 0.0
var brake_input: bool = false
var _speed_before_impact: float = 0.0
var _last_impact_time: float = -10.0
var _paint: StandardMaterial3D
var _body_panels: Array[MeshInstance3D] = []

func _ready() -> void:
	condition = maximum_condition
	mass = 1380.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.42, 0.0)
	linear_damp = 0.04
	angular_damp = 0.72
	contact_monitor = true
	max_contacts_reported = 10
	body_entered.connect(_on_body_entered)
	for child in get_children():
		if child is VehicleWheel3D:
			child.wheel_friction_slip = 1.45
			child.suspension_stiffness = 34.0
			child.suspension_max_force = 6000.0
			child.wheel_roll_influence = 0.12
			child.damping_compression = 0.32
			child.damping_relaxation = 0.48
			child.wheel_travel = 0.24
			child.wheel_radius = 0.38
	brake = 1.8
	condition_changed.emit(condition, maximum_condition)

func set_paint(material: StandardMaterial3D) -> void:
	_paint = material
	for child in get_children():
		if child is MeshInstance3D and (child.name == "Body_Panels" or child.name == "Bonnet" or child.name == "Roof"):
			_body_panels.append(child)

func set_controls(throttle: float, steering_value: float, braking: bool) -> void:
	throttle_input = clampf(throttle, -1.0, 1.0)
	steering_input = clampf(steering_value, -1.0, 1.0)
	brake_input = braking
	if condition <= 0.0:
		engine_force = 0.0
		brake = 18.0
		steering = 0.0
		return
	# The bodywork faces -Z, while positive engine force drives toward +Z.
	engine_force = -throttle_input * maximum_engine_force
	brake = maximum_brake if brake_input else (1.2 if absf(throttle_input) < 0.04 else 0.0)
	steering = -steering_input * maximum_steering

func _physics_process(_delta: float) -> void:
	_speed_before_impact = linear_velocity.length()
	if driver == null and condition > 0.0:
		engine_force = 0.0
		steering = 0.0
		brake = 1.8
	if condition <= 0.0:
		engine_force = 0.0
		brake = 16.0

func _on_body_entered(body: Node) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_impact_time < 0.3:
		return
	if _speed_before_impact < 4.4:
		return
	_last_impact_time = now
	var damage := clampf((_speed_before_impact - 3.0) * 2.15, 0.0, 28.0)
	apply_vehicle_damage(damage)
	if body.has_method("take_damage") and _speed_before_impact > 6.0:
		body.take_damage(roundi(_speed_before_impact * 4.0))

func apply_vehicle_damage(amount: float) -> void:
	if amount <= 0.0 or condition <= 0.0:
		return
	condition = maxf(0.0, condition - amount)
	var wear := 1.0 - condition / maximum_condition
	if _paint != null:
		_paint.albedo_color = Color(0.02, 0.28, 0.31).lerp(Color(0.16, 0.105, 0.075), wear * 0.88)
	for panel in _body_panels:
		if is_instance_valid(panel):
			panel.position.y -= minf(0.04, wear * 0.02)
	condition_changed.emit(condition, maximum_condition)
	if condition <= 0.0:
		set_controls(0.0, 0.0, true)
		vehicle_disabled.emit()

func get_condition() -> float:
	return condition

func get_speed_kph() -> float:
	return linear_velocity.length() * 3.6