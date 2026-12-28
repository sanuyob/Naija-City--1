extends Node
## Hands, gravity gun and physgun. X grab/drop, Z throw/freeze, B mode, wheel distance.
## Also pulls rifles out of enemies' hands. Fast moving props hurt enemies.

const MODES := ["HANDS", "GRAVITY", "PHYSGUN"]
const REACH := [3.0, 18.0, 35.0]

var player: UrbanPlayer
var held: RigidBody3D
var mode := 0
var props: Array[RigidBody3D] = []
var disarmed: Array = []
var _distance := 1.3
var _tug: RaiderAI
var _tug_time := 0.0
var _controls: TouchControls
var _beam: MeshInstance3D
var _wait := 0

func _ready() -> void:
	add_to_group("grab")

var _holding := 0.0

func _process(_delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as UrbanPlayer
		props.clear()
		disarmed.clear()
		held = null
		_tug = null
		_controls = null
		_wait = 0
		return
	_wait += 1
	# Spawn after the scenery has been batched, so props stay movable.
	if _wait == 5:
		_spawn_world()
	var hud = player.get_parent().get("hud")
	if hud == null or hud.controls == null:
		return
	if _controls == null:
		_controls = hud.controls
		for id in ["grab", "throw", "mode", "far", "near"]:
			_controls._add(id, id.to_upper(), Vector2(-374, -358), 46, Color(0.1, 0.6, 0.7), "foot")
		_controls.pressed.connect(_on_button)
	var b := _controls.buttons
	var spots := {"throw": Vector2(70, 355), "far": Vector2(185, 240), "near": Vector2(185, 355)}
	for id in spots:
		b[id].from = spots[id] - _controls.size
	b.grab.label = "DROP" if held != null or _tug != null else "GRAB"
	# SCOPE has the old HANDS spot: holding GRAB changes mode instead.
	b.mode.group = "off"
	if mode != 0 and held == null and _tug == null:
		b.grab.label = MODES[mode]
	if b.grab.down > 0 and held == null and _tug == null:
		_holding += _delta
		if _holding > 0.7:
			_holding = -100.0
			cycle()
			hud.show_toast("GRAB: " + MODES[mode])
	else:
		_holding = 0.0
	b.throw.label = "FREEZE" if mode == 2 else "THROW"
	b.throw.group = "foot" if held != null else "off"
	b.far.group = "foot" if held != null and mode == 2 else "off"
	b.near.group = b.far.group

func _on_button(id: String) -> void:
	match id:
		"grab": use()
		"throw": throw()
		"mode": cycle()
		"far": _distance = minf(_distance + 2.0, 30.0)
		"near": _distance = maxf(_distance - 2.0, 1.3)

func cycle() -> void:
	_drop(Vector3.ZERO)
	mode = (mode + 1) % 3

func use() -> void:
	if held != null or _tug != null:
		_drop(Vector3.ZERO)
		return
	if not player.controls_enabled or not player.is_alive or player.is_driving or player.parkour.active():
		return
	var origin := player.camera.global_position
	var forward := -player.camera.global_basis.z
	var chest := player.global_position + Vector3.UP * 1.3
	var best := 0.3
	var prop: RigidBody3D = null
	var enemy: RaiderAI = null
	for item in props:
		var away := chest.distance_to(item.global_position)
		var angle := forward.angle_to(item.global_position - origin)
		# Anything at your feet can be picked up without aiming exactly.
		if away < 2.2:
			angle *= 0.25
		if away < REACH[mode] and angle < best and _clear(item.global_position):
			best = angle
			prop = item
	for other in player.get_parent().enemies:
		if not is_instance_valid(other) or other.health <= 0 or disarmed.has(other):
			continue
		var angle := forward.angle_to(other.chest_position() - origin)
		if chest.distance_to(other.chest_position()) < REACH[mode] and angle < best and _clear(other.chest_position()):
			best = angle
			enemy = other
	if enemy != null:
		_tug = enemy
		_tug_time = 1.0
		enemy.visual.hit()
		enemy.alert_to(player.global_position)
	elif prop != null:
		_hold(prop)

func _clear(point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 1.5, point, Projectile.WORLD)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.position.distance_to(point) < 0.8

func _hold(prop: RigidBody3D) -> void:
	held = prop
	_distance = clampf(player.global_position.distance_to(prop.global_position), 1.3, 30.0) if mode == 2 else 1.3
	prop.freeze = false
	prop.sleeping = false
	prop.gravity_scale = 0.0
	prop.collision_layer = 0
	prop.add_collision_exception_with(player)

func throw() -> void:
	if held == null:
		return
	if mode == 2:
		var frozen := held
		_drop(Vector3.ZERO)
		frozen.freeze = true
		return
	_drop(-player.camera.global_basis.z * (26.0 if mode == 1 else 13.0) + Vector3.UP * 2.0)

func _drop(velocity: Vector3) -> void:
	_tug = null
	if held == null:
		return
	var prop := held
	held = null
	prop.gravity_scale = 1.0
	prop.collision_layer = prop.get_meta("layer")
	prop.linear_velocity = velocity
	get_tree().create_timer(0.4).timeout.connect(func():
		if is_instance_valid(prop) and is_instance_valid(player) and held != prop:
			prop.remove_collision_exception_with(player))

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var busy := not player.is_alive or player.is_driving or player.parkour.active() or player.fighter.busy()
	if busy and (held != null or _tug != null):
		_drop(Vector3.ZERO)
	var forward := -player.camera.global_basis.z
	var hands := player.global_position + Vector3.UP * 1.35
	if held != null:
		var goal := hands + forward * _distance
		held.linear_velocity = ((goal - held.global_position) * 14.0).limit_length(30.0)
		held.angular_velocity *= 0.85
	if _tug != null:
		_pull(delta, hands)
	for other in player.get_parent().enemies:
		if not is_instance_valid(other):
			continue
		# A fallen raider drops the rifle.
		if other.health <= 0 and not disarmed.has(other):
			_disarm(other)
		if disarmed.has(other):
			other._reload = 5.0
			other._cooldown = 5.0
			other._burst = 0
			other.visual.gun.visible = false
			continue
		if other.health <= 0:
			continue
		for prop in props:
			var speed := prop.linear_velocity.length()
			if speed > 6.0 and prop.global_position.distance_to(other.chest_position()) < 1.1 and Time.get_ticks_msec() > prop.get_meta("hit", 0):
				prop.set_meta("hit", Time.get_ticks_msec() + 600)
				other.take_damage(int(minf(speed * (2.0 + prop.mass * 0.4), 90.0)), player.global_position)
				# Something heavy and fast takes the legs from under a raider.
				if speed * prop.mass > 60.0:
					other.fighter.knockdown(prop.global_position, clampf(speed * prop.mass * 0.6, 80.0, 180.0))
				prop.linear_velocity *= -0.2
	_draw_beam()

## The raider hangs on for a moment and gets dragged before the rifle comes free.
func _pull(delta: float, hands: Vector3) -> void:
	if not is_instance_valid(_tug) or _tug.health <= 0:
		_tug = null
		return
	var toward := hands - _tug.chest_position()
	toward.y = 0.0
	if toward.length() > 1.4:
		_tug.move_and_collide(toward.normalized() * 2.2 * delta)
	_tug.velocity = Vector3.ZERO
	_tug._burst = 0
	_tug._cooldown = 1.0
	_tug_time -= delta
	if _tug_time <= 0.0:
		var rifle := _disarm(_tug)
		_tug.visual.hit()
		_tug = null
		_hold(rifle)

func _disarm(enemy: RaiderAI) -> RigidBody3D:
	disarmed.append(enemy)
	enemy.disarmed = true
	var rifle := _prop(Vector3(0.12, 0.2, 0.8), enemy.chest_position(), 3.5, Color(0.08, 0.08, 0.09))
	rifle.get_child(1).mesh = enemy.visual.gun.get_child(0).mesh
	rifle.get_child(1).material_override = enemy.visual.gun.get_child(0).material_override
	enemy.visual.gun.visible = false
	return rifle

func _draw_beam() -> void:
	if not is_instance_valid(_beam):
		_beam = MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.015
		mesh.bottom_radius = 0.015
		mesh.height = 1.0
		_beam.mesh = mesh
		player.get_parent().add_child(_beam)
	var end := Vector3.ZERO
	if _tug != null:
		end = _tug.chest_position()
	elif held != null and mode > 0:
		end = held.global_position
	_beam.visible = end != Vector3.ZERO
	var start := player.global_position + Vector3.UP * 1.2
	if not _beam.visible or start.distance_to(end) < 0.2:
		return
	_beam.material_override = Projectile.glow_material(Color(1.0, 0.55, 0.1) if mode == 1 else Color(0.2, 0.85, 1.0), 0.8)
	_beam.global_position = (start + end) * 0.5
	_beam.quaternion = Quaternion(Vector3.UP, (end - start).normalized())
	_beam.scale = Vector3(1.0, start.distance_to(end), 1.0)

func _prop(size: Vector3, at: Vector3, mass: float, colour: Color, round_shape := false) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass
	body.continuous_cd = true
	# Small things do not block walking or bullets.
	body.set_meta("layer", Projectile.WORLD if size.x * size.y * size.z > 0.05 else 0)
	body.collision_layer = body.get_meta("layer")
	body.collision_mask = Projectile.WORLD | Projectile.ENEMY | Projectile.CAR
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	if round_shape:
		var tube := CylinderMesh.new()
		tube.top_radius = size.x * 0.5
		tube.bottom_radius = size.x * 0.5
		tube.height = size.y
		mesh.mesh = tube
	else:
		var cube := BoxMesh.new()
		cube.size = size
		mesh.mesh = cube
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.roughness = 0.5
	mesh.material_override = paint
	body.add_child(mesh)
	body.position = at
	player.get_parent().add_child(body)
	body.add_to_group("combat_props")
	body.set_meta("surface", "metal" if round_shape and size.x > 0.5 else "wood")
	props.append(body)
	return body

func _spawn_world() -> void:
	var wood := Color(0.55, 0.34, 0.14)
	for at in [Vector3(2.0, 0.4, 19.0), Vector3(-2.2, 0.4, 21.0), Vector3(1.0, 0.4, 24.0)]:
		_prop(Vector3.ONE * 0.6, at, 8.0, wood)
	for x in [-6.0, 6.0]:
		_prop(Vector3(0.7, 1.0, 0.7), Vector3(x, 0.6, 22.0), 14.0, Color(0.1, 0.3, 0.55), true)
		_prop(Vector3(2.0, 0.1, 0.3), Vector3(x, 0.2, 25.0), 5.0, wood)
		for i in 3:
			_prop(Vector3(0.4, 0.2, 0.2), Vector3(x, 0.2 + i * 0.22, 18.0), 2.0, Color(0.55, 0.18, 0.1))
	# A market table with bottles and knives on it.
	var table := _prop(Vector3(1.8, 0.8, 0.8), Vector3(-5.0, 0.45, 15.0), 30.0, wood)
	table.set_meta("table", true)
	for i in 3:
		_prop(Vector3(0.1, 0.32, 0.1), Vector3(-5.6 + i * 0.4, 1.05, 15.0), 0.6, Color(0.1, 0.45, 0.18), true)
	for i in 2:
		_prop(Vector3(0.06, 0.04, 0.36), Vector3(-4.5 + i * 0.25, 0.9, 15.0), 0.4, Color(0.75, 0.78, 0.8))
	# Broken bottles and a knife lying on the road.
	for at in [Vector3(3.5, 0.2, 17.0), Vector3(-3.0, 0.2, 18.0)]:
		_prop(Vector3(0.09, 0.2, 0.09), at, 0.4, Color(0.2, 0.55, 0.25), true)
	_prop(Vector3(0.06, 0.04, 0.36), Vector3(1.5, 0.2, 17.0), 0.4, Color(0.75, 0.78, 0.8))
	# One hanging in the air.
	_prop(Vector3.ONE * 0.6, Vector3(4.5, 3.0, 23.0), 8.0, wood).freeze = true

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(player):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_X: use()
			KEY_Z: throw()
			KEY_B: cycle()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_on_button("far")
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_on_button("near")
