extends Node
## Optional aim assist, off unless chosen in the pause menu: while shooting, the
## camera eases towards the enemy under the crosshair. Swipe away to break off.

var player: UrbanPlayer
var target: RaiderAI
var _skip: RaiderAI
var _last := Vector2.ZERO
var _drag := Vector2.ZERO
var _hold := 0.0
var _skip_time := 0.0

func _ready() -> void:
	process_priority = 90

func _process(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as UrbanPlayer
		target = null
		return
	var look := Vector2(player.look_yaw, player.look_pitch)
	var moved := Vector2(wrapf(look.x - _last.x, -PI, PI), look.y - _last.y)
	_drag = _drag * exp(-8.0 * delta) + moved
	_skip_time -= delta
	_hold = 0.5 if player.fire_down else _hold - delta
	if not LookSettings.aim_assist or _hold <= 0.0 or not player.controls_enabled or not player.is_alive or player.is_driving or player.scoped:
		target = null
	else:
		if target != null and (not is_instance_valid(target) or not _visible(target)):
			target = null
		if target != null and _drag.length() > 0.08:
			_skip = target
			_skip_time = 0.7
			target = null
			_drag = Vector2.ZERO
		if target == null:
			target = _pick()
	# A crosshair already on the head is left there, not pulled to the chest.
	if target != null and not _on_head(target):
		var d := (target.chest_position() - _origin()).normalized()
		var weight := 1.0 - exp(-9.0 * delta)
		# The finger still moves the view a little, so a swipe can break free.
		player.add_look(wrapf(atan2(-d.x, -d.z) - player.look_yaw, -PI, PI) * weight, (asin(d.y) - player.look_pitch) * weight)
	_last = Vector2(player.look_yaw, player.look_pitch)

func _origin() -> Vector3:
	return player.camera.project_ray_origin(player.camera.get_viewport().get_visible_rect().size * 0.5)

func _on_head(enemy: RaiderAI) -> bool:
	var from := _origin()
	var part := HitRegions.test(enemy.visual, from, from - player.camera.global_basis.z * 60.0)
	return part.get("region", "") == "head"

func _visible(enemy: RaiderAI) -> bool:
	if enemy.health <= 0 or player.global_position.distance_to(enemy.global_position) > 55.0:
		return false
	var query := PhysicsRayQueryParameters3D.create(_origin(), enemy.chest_position(), Projectile.WORLD)
	return player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _pick() -> RaiderAI:
	var forward := -player.camera.global_basis.z
	var best := deg_to_rad(14.0)
	var found: RaiderAI = null
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as RaiderAI
		if enemy == null or (enemy == _skip and _skip_time > 0.0) or not _visible(enemy):
			continue
		var angle := forward.angle_to(enemy.chest_position() - _origin())
		if angle < best:
			best = angle
			found = enemy
	return found
