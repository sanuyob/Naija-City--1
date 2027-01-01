extends CharacterBody3D
class_name Captive
## The one the raiders are holding. Huddled until he cuts them loose, then
## keeps behind him. His own stray rounds can hurt them; that costs a star.

signal freed
signal hurt_by_player
signal killed

const REACH := 2.4

var player: UrbanPlayer
var who := "Amaka"
var free_now := false
var health := 100
var body: CivilianVisual
var _path := PackedVector3Array()
var _step := 0
var _repath := 0.0

func _ready() -> void:
	add_to_group("captives")
	collision_layer = Projectile.CAR
	collision_mask = Projectile.WORLD
	floor_snap_length = 0.35
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.3
	shape.shape.height = 1.4
	shape.position.y = 0.72
	add_child(shape)
	body = CivilianVisual.new(who)
	body.clip = "cower"
	add_child(body)

func in_reach() -> bool:
	return not free_now and health > 0 and is_instance_valid(player) and not player.is_driving \
		and player.global_position.distance_to(global_position) <= REACH

func release() -> bool:
	if not in_reach():
		return false
	free_now = true
	body.play("idle")
	freed.emit()
	return true

func take_damage(amount: int, from: Vector3, _point: Vector3) -> void:
	# Only rounds from his own rifle count: the raiders want the captive alive.
	if health <= 0 or not is_instance_valid(player) or from.distance_to(player.global_position) > 2.5:
		return
	health = maxi(0, health - amount)
	hurt_by_player.emit()
	if health == 0:
		body.play("fall")
		killed.emit()

func _physics_process(delta: float) -> void:
	if health <= 0:
		return
	var wanted := Vector3.ZERO
	if free_now and is_instance_valid(player):
		var away := global_position.distance_to(player.global_position)
		if away > 3.0 and away < 60.0:
			_repath -= delta
			if _repath <= 0.0:
				_repath = 0.5
				_path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, player.global_position, true)
				_step = 0
			while _step < _path.size() and Vector2(_path[_step].x - global_position.x, _path[_step].z - global_position.z).length() < 0.45:
				_step += 1
			if _step < _path.size():
				var to := _path[_step] - global_position
				to.y = 0.0
				wanted = to.normalized() * (4.6 if away > 8.0 else 2.2)
				rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 10.0))
		body.play("run" if wanted.length() > 3.0 else ("walk" if wanted.length() > 0.2 else "idle"))
	velocity.x = wanted.x
	velocity.z = wanted.z
	velocity.y = velocity.y - 18.0 * delta if not is_on_floor() else 0.0
	move_and_slide()
