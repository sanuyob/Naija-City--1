extends CharacterBody3D
class_name PoliceOfficer
## An officer on his side: advances on the nearest raider, takes a firing
## distance and shoots in bursts. Raiders do not target officers.

const SIGHT := 40.0
const RANGE := 26.0
const HOLD := 14.0

var player: UrbanPlayer
var visual: CharacterVisual
var target: RaiderAI
var shots_fired := 0
var _path := PackedVector3Array()
var _step := 0
var _repath := 0.0
var _think := 0.0
var _sees := false
var _burst := 0
var _gap := 0.0
var _cooldown := 1.0
var _rounds := 15
var _reload := 0.0
var _aim_yaw := 0.0
var _aim_pitch := 0.0

func _ready() -> void:
	add_to_group("police")
	add_to_group("pedestrians")
	# Rounds stop on him but do nothing: he cannot be shot down in this version.
	collision_layer = Projectile.CAR
	collision_mask = Projectile.WORLD | Projectile.CAR
	floor_snap_length = 0.35
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.36
	shape.shape.height = 1.8
	shape.position.y = 0.9
	add_child(shape)
	visual = CharacterVisual.new("raider", "Musa")
	add_child(visual)
	_think = randf_range(0.0, 0.3)
	_aim_yaw = rotation.y

func _clear_to(point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.6, point, Projectile.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _look_for_trouble() -> void:
	target = null
	var nearest := SIGHT
	for node in get_tree().get_nodes_in_group("enemies"):
		var raider := node as RaiderAI
		if raider.health <= 0:
			continue
		var away := raider.global_position.distance_to(global_position)
		if away < nearest and _clear_to(raider.chest_position()):
			nearest = away
			target = raider
	_sees = target != null
	visual.set_animated(not Quality.low or global_position.distance_to(player.global_position) < 45.0)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	_think -= delta
	if _think <= 0.0:
		_think = 0.3
		_look_for_trouble()
	_cooldown -= delta
	_gap -= delta
	if _reload > 0.0:
		_reload -= delta
		if _reload <= 0.0:
			_rounds = 15
	var goal := Vector3.INF
	var speed := 3.6
	var aiming := _sees and is_instance_valid(target) and target.health > 0
	if aiming:
		var to := target.chest_position() - (global_position + Vector3.UP * 1.45)
		_aim_yaw = atan2(-to.x, -to.z)
		_aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())
		rotation.y = lerp_angle(rotation.y, _aim_yaw, minf(1.0, delta * 8.0))
		if to.length() > HOLD:
			goal = target.global_position
			speed = 2.6
		if to.length() < RANGE and _reload <= 0.0:
			if _burst <= 0 and _cooldown <= 0.0:
				_burst = 3
			if _burst > 0 and _gap <= 0.0:
				_fire()
	elif global_position.distance_to(player.global_position) > 7.0 and global_position.distance_to(player.global_position) < 70.0:
		goal = player.global_position
	var wanted := Vector3.ZERO
	if goal != Vector3.INF:
		_repath -= delta
		if _repath <= 0.0:
			_repath = 0.7
			_path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, goal, true)
			_step = 0
		while _step < _path.size() and Vector2(_path[_step].x - global_position.x, _path[_step].z - global_position.z).length() < 0.5:
			_step += 1
		if _step < _path.size():
			var along := _path[_step] - global_position
			along.y = 0.0
			wanted = along.normalized() * speed
			if not aiming:
				_aim_yaw = atan2(-along.x, -along.z)
				_aim_pitch = 0.0
				rotation.y = lerp_angle(rotation.y, _aim_yaw, minf(1.0, delta * 8.0))
	velocity.x = move_toward(velocity.x, wanted.x, delta * 16.0)
	velocity.z = move_toward(velocity.z, wanted.z, delta * 16.0)
	velocity.y = velocity.y - 18.0 * delta if not is_on_floor() else 0.0
	move_and_slide()
	visual.animate_motion(self, velocity, _aim_yaw, _aim_pitch, aiming, false, true, delta)

func _fire() -> void:
	_burst -= 1
	_gap = 0.16
	_rounds -= 1
	shots_fired += 1
	if _burst <= 0:
		_cooldown = randf_range(1.1, 1.9)
	if _rounds <= 0:
		_burst = 0
		_reload = 2.0
		visual.reload()
	var muzzle := visual.muzzle.global_position
	var error := 0.2 + muzzle.distance_to(target.global_position) * 0.022
	var aim := target.chest_position() + Vector3(randf_range(-error, error), randf_range(-error, error) * 0.5, randf_range(-error, error))
	Projectile.fire(get_parent(), muzzle, aim - muzzle, RaiderAI.BULLET_SPEED, 7, Projectile.WORLD | Projectile.ENEMY | Projectile.CAR, self, Color(0.3, 0.55, 1.0))
	visual.shoot()
	Effects.muzzle_flash(visual.muzzle, Color(0.5, 0.7, 1.0))
	Effects.sound(get_parent(), "shot", muzzle, -11.0)
