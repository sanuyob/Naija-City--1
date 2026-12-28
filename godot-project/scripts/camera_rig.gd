extends Node
## Responsive third person / first person camera.
## Runs after the game code each rendered frame and takes over the camera.
## T or VIEW switches view. Right mouse or AIM aims down sights.

const TPP_ARM := 2.3
const TPP_SIDE := 0.55
const TPP_FOV := 68.0
const FPP_FOV := 80.0
const SCOPE_FOV := 24.0
const SCOPE_LOOK := 0.35
const HIP := Vector3(0.17, -0.17, -0.34)
const SIGHTS := Vector3(0.0, -0.092, -0.28)

var first_person := false
## Toggled by SCOPE; the view goes through it only while that makes sense.
var scope_wanted := false
var _punch := 0.0
var aiming := false

var player: UrbanPlayer
var gun: Node3D
var muzzle: Node3D
var _height := 1.55
var _foot_y := 0.0
var _ads := 0.0
var _kick := 0.0
var _bob := 0.0
var _sway := Vector2.ZERO
var _last_look := Vector2.ZERO
var _controls: TouchControls

func _ready() -> void:
	process_priority = 100

func _attach() -> void:
	player = get_tree().get_first_node_in_group("player") as UrbanPlayer
	if player == null or player.camera == null:
		player = null
		return
	aiming = false
	scope_wanted = false
	_controls = null
	_foot_y = player.global_position.y
	_build_gun()
	player.weapon_fired.connect(_on_fired)

func _process(delta: float) -> void:
	if not is_instance_valid(player):
		_attach()
		if player == null:
			return
	_add_buttons()
	var on_foot := player.is_alive and not player.is_driving
	var sprinting := player.sprint_toggle and Vector2(player.velocity.x, player.velocity.z).length() > 5.0
	if not on_foot or not player.controls_enabled or player.parkour.active() or player.fighter.busy() or sprinting:
		scope_wanted = false
	if Input.is_action_just_pressed("scope") and on_foot and player.controls_enabled:
		scope_wanted = not scope_wanted
	# Lowered while reloading, and back up after.
	player.scoped = scope_wanted and not player.is_reloading()
	player.look_scale = SCOPE_LOOK if player.scoped else 1.0
	if _controls != null:
		_controls.buttons.scope.lit = scope_wanted
		# Nothing sits over the sight picture.
		for id in ["aim", "view"]:
			_controls.buttons[id].group = "off" if player.scoped else "foot"
	_punch = move_toward(_punch, 0.0, delta * 9.0)
	var fpp := (first_person or player.scoped) and on_foot
	var want_ads := on_foot and player.controls_enabled and not player.is_reloading() and (aiming or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	_ads = move_toward(_ads, 1.0 if want_ads else 0.0, delta * 8.0)

	# Position: locked sideways so it never drifts, softened only up and down (steps).
	var at := player.global_position
	_foot_y = at.y if absf(at.y - _foot_y) > 1.0 else lerpf(_foot_y, at.y, 1.0 - exp(-25.0 * delta))
	var cockpit := player.is_driving and is_instance_valid(player.vehicle) and player.vehicle.camera_mode == 1
	var height := (1.02 if cockpit else 2.1) if player.is_driving else 1.55
	if fpp:
		height = (player._collision.shape as CapsuleShape3D).height * 0.92
	_height = lerpf(_height, height, 1.0 - exp(-18.0 * delta))
	player.camera_pivot.global_position = Vector3(at.x, _foot_y + _height, at.z)
	# Rotation: applied straight away, with no smoothing.
	player.camera_pivot.global_rotation = Vector3(player.look_pitch, player.look_yaw, 0.0)

	var shake := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * player._shake
	if fpp:
		player.camera_arm.spring_length = 0.0
		player.camera.h_offset = shake.x * 0.3
		player.camera.v_offset = shake.y * 0.3
		player.camera.near = 0.03
		player.camera.fov = SCOPE_FOV if player.scoped else lerpf(FPP_FOV, 55.0, _ads)
		player.camera.fov -= _punch * (0.35 if player.scoped else 0.9)
		if not player.parkour.active() and not player.fighter.busy():
			player.rotation.y = player.look_yaw
	else:
		if player.is_driving:
			player.camera_arm.spring_length = 0.0 if cockpit else 7.0
			player.camera.h_offset = shake.x * 0.5
			player.camera.v_offset = shake.y * 0.35
			player.camera.near = 0.035 if cockpit else 0.08
			var speed_mix := clampf(player.vehicle.get_speed_kph() / 1000.0, 0.0, 1.0) if is_instance_valid(player.vehicle) else 0.0
			player.camera.fov = lerpf(76.0 if cockpit else 72.0, 91.0, speed_mix)
		else:
			player.camera_arm.spring_length = lerpf(TPP_ARM, 1.4, _ads)
			player.camera.h_offset = TPP_SIDE + shake.x
			player.camera.v_offset = 0.12 + shake.y
			player.camera.near = 0.08
			player.camera.fov = lerpf(TPP_FOV, 50.0, _ads) - _punch * 0.9
	if not player.is_driving:
		player.visual.visible = not fpp
	gun.visible = fpp and not player.scoped and not player.parkour.active() and not player.fighter.busy()
	_move_gun(delta)

func _move_gun(delta: float) -> void:
	var look := Vector2(player.look_yaw, player.look_pitch)
	var turn := Vector2(wrapf(look.x - _last_look.x, -PI, PI), look.y - _last_look.y)
	_last_look = look
	_sway = _sway.lerp((turn * 0.6).limit_length(0.04), 1.0 - exp(-14.0 * delta))
	var speed := Vector2(player.velocity.x, player.velocity.z).length() if player.is_on_floor() else 0.0
	_bob += delta * speed * 2.0
	var bob := Vector2(cos(_bob) * 0.006, -absf(sin(_bob)) * 0.008) * clampf(speed / 4.0, 0.0, 1.5) * (1.0 - _ads * 0.85)
	_kick = move_toward(_kick, 0.0, delta * 0.4)
	var rest := HIP.lerp(SIGHTS, _ads)
	gun.position = rest + Vector3(bob.x + _sway.x * (1.0 - _ads), bob.y - _sway.y * (1.0 - _ads), _kick)
	var dip := -0.7 if player.is_reloading() else 0.0
	gun.rotation.x = lerpf(gun.rotation.x, dip + _kick * 1.5, 1.0 - exp(-16.0 * delta))

func _on_fired() -> void:
	_kick = 0.045
	_punch = 1.0
	if first_person and not player.scoped:
		Effects.muzzle_flash(muzzle, Color(1.0, 0.66, 0.22))

func _part(size: Vector3, at: Vector3, colour: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.55
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gun.add_child(part)

func _build_gun() -> void:
	gun = Node3D.new()
	gun.visible = false
	player.camera.add_child(gun)
	var metal := Color(0.08, 0.09, 0.1)
	var glove := Color(0.12, 0.13, 0.11)
	var sleeve := Color(0.22, 0.25, 0.18)
	_part(Vector3(0.055, 0.085, 0.34), Vector3(0, 0, 0), metal)          # receiver
	_part(Vector3(0.022, 0.022, 0.26), Vector3(0, 0.012, -0.29), metal)  # barrel
	_part(Vector3(0.042, 0.14, 0.06), Vector3(0, -0.1, -0.05), metal)    # magazine
	_part(Vector3(0.008, 0.045, 0.012), Vector3(0, 0.07, -0.13), metal)  # front sight
	_part(Vector3(0.012, 0.03, 0.012), Vector3(-0.018, 0.058, 0.11), metal)
	_part(Vector3(0.012, 0.03, 0.012), Vector3(0.018, 0.058, 0.11), metal)
	_part(Vector3(0.07, 0.08, 0.08), Vector3(0.005, -0.075, 0.1), glove)
	_part(Vector3(0.07, 0.06, 0.09), Vector3(-0.025, -0.055, -0.14), glove)
	_part(Vector3(0.085, 0.085, 0.28), Vector3(0.05, -0.14, 0.25), sleeve)
	_part(Vector3(0.08, 0.08, 0.28), Vector3(-0.1, -0.13, 0.02), sleeve)
	muzzle = Node3D.new()
	muzzle.position = Vector3(0, 0.012, -0.43)
	gun.add_child(muzzle)

func toggle_view() -> void:
	first_person = not first_person

func _add_buttons() -> void:
	if _controls != null:
		return
	var hud = player.get_parent().get("hud")
	if hud == null or hud.controls == null:
		return
	_controls = hud.controls
	_controls._add("view", "VIEW", Vector2(-72, -510), 36, Color(0.20, 0.26, 0.30), "foot")
	_controls._add("aim", "AIM", Vector2(-290, -500), 44, Color(0.20, 0.26, 0.30), "foot")
	_controls._add("scope", "SCOPE", Vector2(-940, -480), 50, Color(0.08, 0.45, 0.55), "foot")
	_controls.pressed.connect(func(id: String):
		if id == "scope":
			scope_wanted = not scope_wanted
		elif id == "view":
			toggle_view()
		elif id == "aim":
			aiming = not aiming
			_controls.buttons.aim.lit = aiming)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
		toggle_view()
