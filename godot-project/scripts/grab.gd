extends Node
## Physics pickup: GRAB (or X) lifts the nearest crate, press again to throw it.

var player: UrbanPlayer
var held: RigidBody3D
var crates: Array[RigidBody3D] = []
var _controls: TouchControls
var _wait := 0

func _process(_delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as UrbanPlayer
		crates.clear()
		held = null
		_controls = null
		_wait = 0
		return
	_wait += 1
	# Spawn after the scenery has been batched, so the crates stay movable.
	if _wait == 5:
		for spot in [Vector3(2.0, 0.6, 19.0), Vector3(-2.2, 0.6, 21.0), Vector3(1.0, 0.6, 24.0), Vector3(-3.0, 0.6, 28.0)]:
			_spawn(spot)
	var hud = player.get_parent().get("hud")
	if hud == null or hud.controls == null:
		return
	if _controls == null:
		_controls = hud.controls
		_controls._add("grab", "GRAB", Vector2(-374, -358), 52, Color(0.1, 0.6, 0.7), "foot")
		_controls.pressed.connect(func(id: String):
			if id == "grab":
				use())
	_controls.buttons.grab.label = "THROW" if held != null else "GRAB"

func _physics_process(_delta: float) -> void:
	if held == null or not is_instance_valid(player):
		return
	if not player.is_alive or player.is_driving or player.parkour.active() or player.fighter.busy():
		_release(Vector3.ZERO)
		return
	var target := player.global_position + _forward() * 1.2 + Vector3.UP * 1.15
	held.linear_velocity = ((target - held.global_position) * 14.0).limit_length(12.0)
	held.angular_velocity *= 0.8

func _forward() -> Vector3:
	return Vector3(-sin(player.look_yaw), 0.0, -cos(player.look_yaw))

func use() -> void:
	if held != null:
		_release(_forward() * 11.0 + Vector3.UP * (3.5 + player.look_pitch * 8.0))
		return
	if not player.controls_enabled or not player.is_alive or player.is_driving or player.parkour.active():
		return
	var best := 2.6
	for crate in crates:
		var distance := crate.global_position.distance_to(player.global_position + Vector3.UP)
		if distance < best:
			best = distance
			held = crate
	if held != null:
		held.add_collision_exception_with(player)
		held.collision_layer = 0
		held.gravity_scale = 0.0
		held.sleeping = false

func _release(velocity: Vector3) -> void:
	var crate := held
	held = null
	crate.gravity_scale = 1.0
	crate.collision_layer = Projectile.WORLD
	crate.linear_velocity = velocity
	get_tree().create_timer(0.35).timeout.connect(func():
		if is_instance_valid(crate) and is_instance_valid(player) and held != crate:
			crate.remove_collision_exception_with(player))

func _spawn(at: Vector3) -> void:
	var crate := RigidBody3D.new()
	crate.mass = 8.0
	crate.collision_layer = Projectile.WORLD
	crate.collision_mask = Projectile.WORLD | Projectile.ENEMY | Projectile.CAR | Projectile.PLAYER
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * 0.6
	shape.shape = box
	crate.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = box.size
	mesh.mesh = cube
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.34, 0.14)
	mesh.material_override = wood
	crate.add_child(mesh)
	crate.position = at
	player.get_parent().add_child(crate)
	crates.append(crate)

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(player) and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_X:
		use()
