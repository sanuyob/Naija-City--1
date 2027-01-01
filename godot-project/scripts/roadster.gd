extends Node
## KORA A9 GT extras modelled on the 2026 Tesla Roadster reveal:
## cold gas HOP and HOVER, mid-air levelling and turning, FAN suction.
## Also mounts the imported wheels upright and removes the backwards yard sign.

var player: UrbanPlayer
var car: UrbanCoupe
var hovering := false
var fans := false
var _controls: TouchControls
var _last_yaw := 0.0
var _swiped := 0.0

func _process(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as UrbanPlayer
		car = null
		_controls = null
		return
	if not player.is_inside_tree():
		return
	# The player may now be beside another vehicle.
	if car != null and player.vehicle != car and not player.is_driving:
		if _controls != null:
			_controls.groups.erase("kora")
		hovering = false
		fans = false
		car = null
		_controls = null
	if car == null:
		if player.vehicle == null or player.vehicle is FleetVehicle:
			return
		car = player.vehicle
		hovering = false
		fans = false
		_mount_wheels()
		for label: Label3D in player.get_parent().find_children("*", "Label3D", true, false):
			if label.text == "PARKOUR YARD":
				label.queue_free()
	var hud = player.get_parent().get("hud")
	if hud == null or hud.controls == null:
		return
	if _controls == null:
		_controls = hud.controls
		if not _controls.buttons.has("hover"):
			for id in ["hover", "hop", "fans"]:
				_controls._add(id, id.to_upper(), Vector2.ZERO, 44, Color(0.1, 0.45, 0.85), "kora")
			_controls.pressed.connect(use)
	var spots := {"hover": Vector2(70, 320), "hop": Vector2(172, 320), "fans": Vector2(274, 320)}
	for id in spots:
		_controls.buttons[id].from = spots[id] - _controls.size
	_controls.buttons.hover.lit = hovering
	_controls.buttons.fans.lit = fans
	if player.is_driving and not _controls.groups.has("kora"):
		_controls.groups.append("kora")
	elif not player.is_driving:
		_controls.groups.erase("kora")
	# Chase view: settle behind the car unless the player is looking around.
	_swiped -= delta
	if player.is_driving:
		if absf(wrapf(player.look_yaw - _last_yaw, -PI, PI)) > 0.002:
			_swiped = 1.2
		if _swiped <= 0.0 and LookSettings.car_recentre:
			var ahead := -car.global_basis.z
			player.add_look(wrapf(atan2(-ahead.x, -ahead.z) - player.look_yaw, -PI, PI) * (1.0 - exp(-6.0 * delta)), 0.0)
	_last_yaw = player.look_yaw
	# Bigger gas tanks, so the thrusters last long enough to reach 1000 km/h.
	if car.is_thruster_active():
		car.thruster_energy = minf(100.0, car.thruster_energy + 5.0 * delta)
		car.thruster_temperature -= 3.6 * delta

func use(id: String) -> void:
	if car == null or not player.is_driving or car.condition <= 0.0:
		return
	match id:
		"hover": hovering = not hovering
		"fans": fans = not fans
		"hop":
			if _ground(1.6) >= 0.0:
				car.linear_velocity.y = 11.0

## Height of the car above solid ground, or -1 when there is none within reach.
func _ground(reach: float) -> float:
	var from := car.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * reach, Projectile.WORLD)
	var hit := car.get_world_3d().direct_space_state.intersect_ray(query)
	return -1.0 if hit.is_empty() else from.y - hit.position.y

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(car) or not is_instance_valid(player):
		return
	if not player.is_driving or car.condition <= 0.0:
		hovering = false
		return
	var height := _ground(14.0)
	if hovering:
		# Hold about 4 m up; steer turns on the spot and throttle pushes along.
		var error := 4.0 - (height if height >= 0.0 else 14.0)
		var lift := 18.0 + error * 9.0 - car.linear_velocity.y * 5.0
		car.apply_central_force(Vector3.UP * car.mass * clampf(lift, 0.0, 50.0))
		car.angular_velocity.y = -car.steering_input * 1.8
		if not car.is_thruster_active():
			var forward := -car.global_basis.z
			car.apply_central_force(forward * car.throttle_input * car.mass * 9.0)
	var airborne := hovering or height < 0.0 or height > 1.6
	if airborne:
		var tilt := car.global_basis.y.cross(Vector3.UP)
		var spin := Vector3(car.angular_velocity.x, 0.0, car.angular_velocity.z)
		car.apply_torque(tilt * car.mass * 22.0 - spin * car.mass * 7.0)
	elif fans:
		car.apply_central_force(-car.global_basis.y * car.mass * 24.0)

## The imported wheels arrive tipped on their side. Keep the wheel node upright
## and turn only its visible parts, then re-add it so physics reads the new mount.
func _mount_wheels() -> void:
	var visual := car.get_node_or_null("KORA_A9_GT_Visual") as Node3D
	if visual == null:
		return
	visual.position.y = -0.55
	for wheel: VehicleWheel3D in car.find_children("*", "VehicleWheel3D", false, false):
		var tipped := wheel.basis
		car.remove_child(wheel)
		wheel.basis = Basis.IDENTITY
		wheel.position.y = -0.01
		for part: Node3D in wheel.get_children():
			part.transform = Transform3D(tipped, Vector3.ZERO) * part.transform
		car.add_child(wheel)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_H: use("hover")
			KEY_J: use("hop")
			KEY_N: use("fans")
