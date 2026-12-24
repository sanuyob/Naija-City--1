extends Node3D
class_name ReconDrone
## Flyable quadcopter. Its scan tags raiders, which then stay outlined through
## walls for the operator and on the holographic map.

signal deployed_changed(active: bool)
signal scanned(found: int)
signal status(message: String)

const MAX_BATTERY := 40.0
const LINK_RANGE := 75.0
const SCAN_RANGE := 42.0
const SCAN_TIME := 1.2
const SCAN_COOLDOWN := 4.0
const TAG_SECONDS := 20.0

var operator: UrbanPlayer
var camera: Camera3D
var interface: DroneHUD
var deployed := false
var battery := MAX_BATTERY
var scan_cooldown := 0.0
var scan_age := -1.0
var look_yaw := 0.0
var look_pitch := -0.55
var move_input := Vector2.ZERO
var climb_input := 0.0

var _velocity := Vector3.ZERO
var _body: Node3D
var _rotors: Array[Node3D] = []
var _wave: MeshInstance3D
var _wave_material: ShaderMaterial
var _markers: Dictionary = {}
var _layer: CanvasLayer
var _hum: AudioStreamPlayer3D
var _health_at_deploy := 100
var _time := 0.0

func _ready() -> void:
	_build_model()
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.far = 260.0
	camera.position.y = -0.28
	add_child(camera)
	_layer = CanvasLayer.new()
	_layer.layer = 0
	_layer.visible = false
	add_child(_layer)
	interface = DroneHUD.new()
	interface.drone = self
	_layer.add_child(interface)
	_build_wave()
	visible = false

func _build_model() -> void:
	_body = Node3D.new()
	add_child(_body)
	var dark := CharacterVisual.flat_material(Color(0.09, 0.11, 0.13), 0.35, 0.7)
	var glow := Projectile.glow_material(Color(0.2, 0.95, 1.0), 0.95)
	var hull := SphereMesh.new()
	hull.radius = 0.19
	hull.height = 0.19
	_part(_body, hull, Vector3.ZERO, dark)
	for i in 4:
		var angle := PI * 0.25 + PI * 0.5 * i
		var tip := Vector3(cos(angle), 0.0, sin(angle)) * 0.42
		var arm := BoxMesh.new()
		arm.size = Vector3(0.42, 0.03, 0.045)
		_part(_body, arm, tip * 0.5, dark).rotation.y = -angle
		var rotor := Node3D.new()
		rotor.position = tip + Vector3.UP * 0.05
		_body.add_child(rotor)
		var blade := BoxMesh.new()
		blade.size = Vector3(0.34, 0.008, 0.035)
		_part(rotor, blade, Vector3.ZERO, dark)
		var guard := TorusMesh.new()
		guard.inner_radius = 0.175
		guard.outer_radius = 0.19
		_part(rotor, guard, Vector3.ZERO, glow)
		_rotors.append(rotor)
	var eye := SphereMesh.new()
	eye.radius = 0.06
	eye.height = 0.12
	_part(_body, eye, Vector3(0, -0.07, -0.15), glow)
	_hum = AudioStreamPlayer3D.new()
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(4410 * 2)
	for i in 4410:
		var t := float(i) / 22050.0
		data.encode_s16(i * 2, int((sin(TAU * 180.0 * t) * 0.5 + sin(TAU * 275.0 * t) * 0.3) * 9000.0))
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = 4410
	_hum.stream = stream
	_hum.volume_db = -12.0
	add_child(_hum)

func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _build_wave() -> void:
	_wave = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 40
	sphere.rings = 20
	_wave.mesh = sphere
	_wave_material = ShaderMaterial.new()
	_wave_material.shader = preload("res://shaders/hologram.gdshader")
	_wave.material_override = _wave_material
	_wave.top_level = true
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave.visible = false
	add_child(_wave)

func distance_to_operator() -> float:
	return global_position.distance_to(operator.global_position)

func toggle() -> void:
	if deployed:
		recall("Drone recalled")
	else:
		deploy()

func deploy() -> void:
	if deployed or not operator.is_alive or operator.is_driving:
		return
	if battery < 6.0:
		status.emit("DRONE RECHARGING")
		return
	deployed = true
	look_yaw = operator.look_yaw
	look_pitch = -0.55
	_velocity = Vector3.ZERO
	var start := operator.global_position + Vector3.UP * 2.3
	var ceiling := PhysicsRayQueryParameters3D.create(start, start + Vector3.UP * 7.0, Projectile.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(ceiling)
	global_position = (hit.position - Vector3.UP * 0.6) if not hit.is_empty() else start + Vector3.UP * 7.0
	_health_at_deploy = operator.health
	operator.controls_enabled = false
	operator.fire_down = false
	operator.touch_move = Vector2.ZERO
	visible = true
	_layer.visible = true
	interface.restart()
	camera.current = true
	_orient()
	_hum.play()
	deployed_changed.emit(true)

func recall(message: String) -> void:
	if not deployed:
		return
	deployed = false
	move_input = Vector2.ZERO
	climb_input = 0.0
	visible = false
	_layer.visible = false
	_wave.visible = false
	scan_age = -1.0
	operator.controls_enabled = true
	operator.camera.current = true
	_hum.stop()
	status.emit(message)
	deployed_changed.emit(false)

func add_look(yaw_delta: float, pitch_delta: float) -> void:
	look_yaw = wrapf(look_yaw + yaw_delta, -PI, PI)
	look_pitch = clampf(look_pitch + pitch_delta, -1.45, 0.2)

func scan() -> void:
	if not deployed or scan_cooldown > 0.0:
		return
	scan_cooldown = SCAN_COOLDOWN
	scan_age = 0.0
	_wave.global_position = global_position
	_wave.visible = true
	Effects.sound(get_parent(), "ping", global_position, 2.0)

func _orient() -> void:
	_body.rotation = Vector3(_velocity.dot(Basis(Vector3.UP, look_yaw).z) * 0.035, look_yaw, -_velocity.dot(Basis(Vector3.UP, look_yaw).x) * 0.035)
	camera.global_rotation = Vector3(look_pitch, look_yaw, 0.0)

func _unhandled_input(event: InputEvent) -> void:
	if not deployed:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		add_look(-event.relative.x * 0.0025, -event.relative.y * 0.002)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		scan()

func _physics_process(delta: float) -> void:
	_time += delta
	scan_cooldown = maxf(0.0, scan_cooldown - delta)
	_update_markers(delta)
	if not deployed:
		battery = minf(MAX_BATTERY, battery + delta * 1.6)
		return
	battery = maxf(0.0, battery - delta)
	for i in _rotors.size():
		_rotors[i].rotation.y += delta * (38.0 if i % 2 == 0 else -38.0)
	var input := (Input.get_vector("move_left", "move_right", "move_forward", "move_back") + move_input).limit_length(1.0)
	var climb := climb_input
	if Input.is_action_pressed("jump"):
		climb += 1.0
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C):
		climb -= 1.0
	var heading := Basis(Vector3.UP, look_yaw)
	var wanted := heading * Vector3(input.x, 0.0, input.y) * 11.0 + Vector3.UP * clampf(climb, -1.0, 1.0) * 6.0
	_velocity = _velocity.move_toward(wanted, delta * 22.0)
	_move(_velocity * delta)
	global_position.y = clampf(global_position.y, 1.2, 34.0)
	_orient()

	if scan_age >= 0.0:
		scan_age += delta
		_advance_scan()
	if battery <= 0.0:
		recall("BATTERY DEPLETED")
	elif distance_to_operator() > LINK_RANGE:
		recall("SIGNAL LOST")
	elif operator.health < _health_at_deploy or not operator.is_alive:
		recall("OPERATOR UNDER FIRE")

func _move(step: Vector3) -> void:
	if step.length() < 0.0001:
		return
	var reach := step + step.normalized() * 0.55
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position + reach, Projectile.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position += step
	else:
		# Slide along the wall instead of passing through it.
		var slide := step.slide(hit.normal)
		var again := PhysicsRayQueryParameters3D.create(global_position, global_position + slide + slide.normalized() * 0.55, Projectile.WORLD)
		if get_world_3d().direct_space_state.intersect_ray(again).is_empty():
			global_position += slide
		_velocity = _velocity.slide(hit.normal)

func _advance_scan() -> void:
	var progress := clampf(scan_age / SCAN_TIME, 0.0, 1.0)
	var radius := maxf(0.5, SCAN_RANGE * progress)
	_wave.scale = Vector3.ONE * radius
	_wave_material.set_shader_parameter("strength", 0.45 * (1.0 - progress))
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as RaiderAI
		if enemy.health > 0 and enemy.global_position.distance_to(_wave.global_position) <= radius:
			enemy.tagged_time = TAG_SECONDS
	if progress >= 1.0:
		scan_age = -1.0
		_wave.visible = false
		var found := 0
		for node in get_tree().get_nodes_in_group("enemies"):
			if (node as RaiderAI).health > 0 and (node as RaiderAI).tagged_time > 0.0:
				found += 1
		scanned.emit(found)

## Floating 3D markers over tagged raiders, visible through walls.
func _update_markers(delta: float) -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as RaiderAI
		var show_it := enemy.health > 0 and enemy.tagged_time > 0.0
		if show_it and not _markers.has(enemy):
			_markers[enemy] = _make_marker()
			enemy.add_child(_markers[enemy])
		if _markers.has(enemy) and is_instance_valid(_markers[enemy]):
			var marker: Node3D = _markers[enemy]
			marker.visible = show_it
			marker.get_child(0).rotate_y(delta * 2.5)
			marker.get_child(1).position.y = 2.45 + sin(_time * 4.0) * 0.08
			marker.get_child(1).rotate_y(-delta * 3.0)

func _make_marker() -> Node3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.24, 0.18, 0.85)
	material.no_depth_test = true
	material.render_priority = 5
	var marker := Node3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.62
	ring.outer_radius = 0.68
	ring.rings = 6
	ring.ring_segments = 4
	_part(marker, ring, Vector3(0, 0.08, 0), material)
	var diamond := SphereMesh.new()
	diamond.radius = 0.16
	diamond.height = 0.42
	diamond.radial_segments = 4
	diamond.rings = 1
	_part(marker, diamond, Vector3(0, 2.45, 0), material)
	return marker
