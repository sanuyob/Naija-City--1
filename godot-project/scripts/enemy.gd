extends CharacterBody3D
class_name RaiderAI
## Raider brain: patrol -> investigate -> combat (cover, peek, flank) -> search.
## It only knows where the player is when it has seen or heard something.

enum State { PATROL, INVESTIGATE, COMBAT, SEARCH, DEAD }

const SIGHT_RANGE := 30.0
const HALF_FOV := deg_to_rad(65.0)
const BULLET_SPEED := 48.0

@export var is_boss := false
@export var maximum_health := 100
@export var move_speed := 4.2
@export var attack_range := 30.0
@export var attack_damage := 7
@export var attack_cooldown := 1.5
## Fighting style; decides the combos and how often blows are answered.
@export var style := "brawler"

## grab: chance to stuff a clinch. escape: how fast a hold is broken, per second.
const STYLES := {
	"boxer":    {"art": "boxing", "combos": [["jab", "cross"], ["jab", "cross", "hook"], ["jab"]], "block": 0.42, "dodge": 0.2, "parry": 0.0, "pause": 1.3, "grab": 0.15, "escape": 0.25},
	"striker":  {"art": "karate", "combos": [["side_kick"], ["front_kick", "cross"], ["jab", "round_kick"], ["front_kick"]], "block": 0.28, "dodge": 0.12, "parry": 0.0, "pause": 1.5, "grab": 0.2, "escape": 0.25},
	"brawler":  {"art": "boxing", "combos": [["hook"], ["cross", "cross"], ["hook", "front_kick"]], "block": 0.18, "dodge": 0.08, "parry": 0.0, "pause": 1.6, "grab": 0.05, "escape": 0.2},
	"warlord":  {"art": "boxing", "combos": [["jab", "cross", "uppercut"]], "block": 0.55, "dodge": 0.22, "parry": 0.3, "pause": 0.8, "grab": 0.6, "escape": 0.65},
}
## The district boss changes art as he fights.
const BOSS_ARTS := {
	"boxing": [["jab", "cross", "hook", "uppercut"], ["jab", "jab", "cross"], ["cross", "hook"]],
	"karate": [["jab", "cross", "front_kick"], ["front_kick", "side_kick"], ["cross", "round_kick", "side_kick"]],
	"taekwondo": [["round_kick", "spin_kick"], ["front_kick", "axe_kick"], ["jab", "round_kick", "axe_kick"]],
}

## Below this share of his health a raider falls back, once.
const RETREAT_HEALTH := 0.35
## Seconds between two shouts from the squad.
const CALL_GAP := 6.0
static var _quiet_until := 0

## Only one raider presses the attack at a time; the rest circle.
static var _attacker: RaiderAI

var health := 100
var target: UrbanPlayer
var state := State.PATROL
var cover_points: Array = []
var sees_target := false
var awareness := 0.0
var last_known := Vector3.ZERO
var visual: CharacterVisual
## Ara model this raider wears, set by main.gd. Empty picks the default.
var character := ""
var shots_fired := 0
## Working round the side while another raider keeps the operator busy.
var flanking := false
## Hurt badly enough to have pulled back.
var fell_back := false
## The last thing this raider shouted.
var last_call := ""
var crouched := false
## Seconds left during which the drone keeps this raider outlined.
var tagged_time := 0.0
## Seconds left during which the health bar shows over this raider.
var hurt_time := 0.0
## Seconds before another body shot can make him flinch.
var _flinch_wait := 0.0

var _home := Vector3.ZERO
var _destination := Vector3.ZERO
var _path := PackedVector3Array()
var _path_index := 0
var _repath := 0.0
var _think := 0.0
var _wait := 0.0
var _burst := 0
var _burst_gap := 0.0
var _cooldown := 0.6
var _rounds := 12
var _reload := 0.0
var _cover_time := 0.0
var _has_cover := false
var _lost_time := 0.0
var _blind := true
var _search_left := 0
var fighter: Fighter
## The rifle has been taken: hands and feet only from now on.
var disarmed := false
var _art_time := 6.0
var _leap_wait := 2.0
## Seconds spent stepping back to make room for a leap.
var _backing := 0.0
var _hold_wait := 0.6
var _hold_blows := 0
var _mount_wait := 0.0
## A vault or climb under way: {from, to, time, length, clip, rise}.
var _vault: Dictionary = {}
## A ride in a lift under way, and how long before looking for another.
var _ride: LiftRide
var _lift_wait := 0.0
var _combo: Array = []
var _pause := 0.6
var _guard_time := 0.0
var _seen_serial := 0
var _circle := 1.0
var _aim_yaw := 0.0
var _aim_pitch := 0.0
var _collision: CollisionShape3D
var _capsule: CapsuleShape3D
var _height := 1.82

func _ready() -> void:
	add_to_group("enemies")
	collision_layer = Projectile.ENEMY
	collision_mask = Projectile.WORLD | Projectile.PLAYER | Projectile.ENEMY | Projectile.CAR
	floor_snap_length = 0.35
	health = maximum_health
	_home = global_position
	_destination = _home
	_height = 2.05 if is_boss else 1.82
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.42 if is_boss else 0.36
	_capsule.height = _height
	_collision = CollisionShape3D.new()
	_collision.shape = _capsule
	_collision.position.y = _height * 0.5
	add_child(_collision)
	visual = CharacterVisual.new("warlord" if is_boss else "raider", character)
	if is_boss:
		visual.scale = Vector3.ONE * 1.13
	add_child(visual)
	_think = randf_range(0.0, 0.15)
	_aim_yaw = rotation.y
	fighter = Fighter.new(self, visual)
	fighter.health_left = func() -> int: return health
	fighter.hurt = func(amount: int, from: Vector3) -> void: take_damage(amount, from)
	fighter.unaware = func() -> bool: return state != State.COMBAT
	fighter.armed = func() -> bool: return not disarmed and health > 0 and (not is_boss or fighter.state in ["broken", "hit"])
	fighter.take_weapon = func() -> void:
		var grab := get_tree().get_first_node_in_group("grab")
		if grab != null:
			grab._disarm(self)
	_apply_style()
	_circle = 1.0 if randf() < 0.5 else -1.0
	_wait = randf_range(3.0, 6.0)

func _apply_style() -> void:
	var skill: Dictionary = STYLES[style]
	fighter.style = skill.art
	fighter.grab_defence = skill.grab
	fighter.escape_rate = skill.escape

## The boss below half health hits sooner and more often.
func enraged() -> bool:
	return is_boss and health < maximum_health / 2

func chest_position() -> Vector3:
	if fighter != null and fighter.state in ["down", "mounted"]:
		return visual.joint("Spine2")
	return global_position + Vector3.UP * (0.8 if crouched else _height * 0.66)

func _eye_position() -> Vector3:
	return global_position + Vector3.UP * (1.0 if crouched else _height * 0.9)

func state_name() -> String:
	return State.keys()[state]

# ------------------------------------------------------------------- senses

func _line_clear(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Projectile.WORLD | Projectile.CAR)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _can_see_target() -> bool:
	if not is_instance_valid(target) or not target.is_alive:
		return false
	var offset := target.global_position - global_position
	var distance := offset.length()
	if distance > SIGHT_RANGE:
		return false
	var facing := -global_transform.basis.z
	var alert := state == State.COMBAT
	if not alert and distance > 3.5 and facing.angle_to(Vector3(offset.x, 0.0, offset.z)) > HALF_FOV:
		return false
	var eye := global_position + Vector3.UP * _height * 0.9
	return _line_clear(eye, target.global_position + Vector3.UP * 1.5) or _line_clear(eye, target.global_position + Vector3.UP * 0.9)

func hear_noise(at: Vector3, radius: float) -> void:
	if state == State.DEAD or state == State.COMBAT:
		return
	if global_position.distance_to(at) <= radius:
		_investigate(at)

func forget_target() -> void:
	if state == State.DEAD:
		return
	state = State.PATROL
	awareness = 0.0
	sees_target = false
	_has_cover = false
	crouched = false
	flanking = false
	_go_to(_home)

func _investigate(at: Vector3) -> void:
	state = State.INVESTIGATE
	flanking = false
	last_known = at
	_wait = 0.0
	_go_to(at)

func alert_to(at: Vector3) -> void:
	if state == State.DEAD:
		return
	last_known = at
	_lost_time = 0.0
	if state != State.COMBAT:
		state = State.COMBAT
		awareness = 1.0
		_cooldown = randf_range(0.35, 0.7)
		_cover_time = 0.0

func _alert_allies() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		var ally := node as RaiderAI
		if ally != self and ally.state != State.COMBAT and ally.global_position.distance_to(global_position) < 24.0:
			ally._investigate(last_known)

# --------------------------------------------------------------- navigation

func _go_to(point: Vector3) -> void:
	_destination = point
	_repath = 0.0

func _path_velocity(speed: float, delta: float) -> Vector3:
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.6
		var map := get_world_3d().navigation_map
		_path = NavigationServer3D.map_get_path(map, global_position, _destination, true)
		_path_index = 0
	while _path_index < _path.size():
		var step := _path[_path_index] - global_position
		step.y = 0.0
		if step.length() > 0.45:
			return step.normalized() * speed
		_path_index += 1
	return Vector3.ZERO

func _arrived() -> bool:
	var offset := _destination - global_position
	offset.y = 0.0
	return offset.length() < 0.8 or (_path.size() > 0 and _path_index >= _path.size())

## Somewhere close that puts an obstacle between this raider and the player.
## A raider falling back wants distance more than a short walk.
func _find_cover(falling_back := false) -> Variant:
	var best: Variant = null
	var best_score := 1e9
	var now := global_position.distance_to(last_known)
	for obstacle in cover_points:
		var away: Vector3 = obstacle - last_known
		away.y = 0.0
		var spot: Vector3 = obstacle + away.normalized() * 1.25
		var walk := global_position.distance_to(spot)
		var range_to_player := spot.distance_to(last_known)
		if walk > (20.0 if falling_back else 14.0) or range_to_player < 6.0 or range_to_player > attack_range:
			continue
		if falling_back and range_to_player < now + 2.0:
			continue
		if _line_clear(spot + Vector3.UP * 0.55, last_known + Vector3.UP * 1.4):
			continue
		var taken := false
		for node in get_tree().get_nodes_in_group("enemies"):
			if node != self and (node as RaiderAI)._destination.distance_to(spot) < 1.2:
				taken = true
		var score := walk - range_to_player * 0.8 if falling_back else walk + absf(range_to_player - 14.0) * 0.4
		if not taken and score < best_score:
			best_score = score
			best = spot
	return best

# -------------------------------------------------------------------- squad

## Shout to the squad; the operator hears it too.
func _call_out(text: String) -> void:
	last_call = text
	if Time.get_ticks_msec() < _quiet_until or not is_instance_valid(target) or global_position.distance_to(target.global_position) > 40.0:
		return
	_quiet_until = Time.get_ticks_msec() + int(CALL_GAP * 1000.0)
	target.combat_call.emit("RAIDER: " + text)

## Worth going round if a mate nearer the operator has him in sight and nobody
## else is already on the way.
func _should_flank() -> bool:
	if is_boss or fell_back or disarmed:
		return false
	var pinned := false
	var mine := global_position.distance_to(last_known)
	for node in get_tree().get_nodes_in_group("enemies"):
		var ally := node as RaiderAI
		if ally == self or ally.state != State.COMBAT:
			continue
		if ally.flanking:
			return false
		if ally.sees_target and ally.global_position.distance_to(last_known) < mine:
			pinned = true
	return pinned

## A point off to one side of the operator that can be walked to and has a shot.
func _flank_spot() -> Variant:
	var back := global_position - last_known
	back.y = 0.0
	back = back.normalized()
	var map := get_world_3d().navigation_map
	for turn: float in [_circle * 1.3, -_circle * 1.3, _circle * 0.9, -_circle * 0.9, _circle * 0.55, -_circle * 0.55]:
		var wish := last_known + back.rotated(Vector3.UP, turn) * 11.0
		var spot := NavigationServer3D.map_get_closest_point(map, wish)
		if spot.distance_to(wish) > 2.5 or global_position.distance_to(spot) > 24.0:
			continue
		if _line_clear(spot + Vector3.UP * 1.5, last_known + Vector3.UP * 1.2):
			return spot
	return null

## Whoever is on his way round is told where the operator has moved to.
func _share_sighting() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		var ally := node as RaiderAI
		if ally != self and ally.flanking and ally.state == State.COMBAT and ally.global_position.distance_to(global_position) < 30.0:
			ally.last_known = last_known
			ally._lost_time = 0.0

# -------------------------------------------------------------------- brain

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	tagged_time = maxf(0.0, tagged_time - delta)
	hurt_time = maxf(0.0, hurt_time - delta)
	_flinch_wait = maxf(0.0, _flinch_wait - delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	_burst_gap = maxf(0.0, _burst_gap - delta)
	_think -= delta
	if _reload > 0.0:
		_reload -= delta
		if _reload <= 0.0:
			_rounds = 12
	if _think <= 0.0:
		_think = 0.15
		if visual != null and target != null:
			visual.set_animated(not Quality.low or global_position.distance_to(target.global_position) < 45.0)
		_sense(0.15)

	fighter.tick(delta)
	_leap_wait = maxf(0.0, _leap_wait - delta)
	_mount_wait = maxf(0.0, _mount_wait - delta)
	if not _vault.is_empty():
		_update_vault(delta)
		return
	_lift_wait = maxf(0.0, _lift_wait - delta)
	if _ride != null or _want_lift():
		_update_ride(delta)
		return
	_pause = maxf(0.0, _pause - delta)
	if fighter.state == "block":
		_guard_time -= delta
		if _guard_time <= 0.0:
			fighter.block(false)
	_read_attack()
	_work_hold(delta)
	if fighter.busy():
		fighter.update(delta)
		_aim_yaw = rotation.y
		return

	var wanted := Vector3.ZERO
	var aiming := false
	match state:
		State.PATROL:
			if _wait > 0.0:
				_wait -= delta
				if _wait <= 0.0:
					_go_to(_home + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-6.0, 6.0)))
			else:
				wanted = _path_velocity(1.4, delta)
				if _arrived():
					_wait = randf_range(1.5, 3.5)
		State.INVESTIGATE:
			# Up after him, if that is where the trail leads.
			if last_known.y > global_position.y + 0.9 and _try_vault(last_known - global_position, true):
				return
			wanted = _path_velocity(move_speed * 0.65, delta)
			aiming = true
			if _arrived():
				state = State.SEARCH
				_search_left = 3
				_wait = 1.0
		State.SEARCH:
			aiming = true
			if _wait > 0.0:
				_wait -= delta
				_aim_yaw += delta * 1.6
				if _wait <= 0.0:
					_search_left -= 1
					if _search_left <= 0:
						forget_target()
					else:
						_go_to(last_known + Vector3(randf_range(-7.0, 7.0), 0.0, randf_range(-7.0, 7.0)))
			else:
				wanted = _path_velocity(1.8, delta)
				if _arrived():
					_wait = 1.4
		State.COMBAT:
			wanted = _fight(delta)
			aiming = not disarmed and _reload <= 0.0 and not (crouched and _cooldown > 0.35) and not _brawling()

	if wanted.length() > 0.1 and state != State.SEARCH and not (state == State.COMBAT and sees_target):
		_aim_yaw = atan2(-wanted.x, -wanted.z)
		_aim_pitch = 0.0
	if state == State.PATROL and wanted.length() < 0.1:
		_aim_yaw = rotation.y
	wanted *= fighter.move_speed_scale() * (1.2 if enraged() else 1.0)
	var planar := Vector2(velocity.x, velocity.z).move_toward(Vector2(wanted.x, wanted.z), 12.0 * delta)
	velocity.x = planar.x
	velocity.z = planar.y
	velocity.y = -0.5 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
	_set_height(crouched)
	visual.animate_motion(self, velocity, _aim_yaw, _aim_pitch, aiming, crouched, true, delta)
	# An alerted raider watches the target, or where it was last seen.
	visual.ik.look_point = Vector3.INF
	if target != null and sees_target:
		visual.ik.look_point = target.global_position + Vector3.UP * 1.6
	elif state == State.COMBAT or state == State.SEARCH:
		visual.ik.look_point = last_known + Vector3.UP * 1.6

func _set_height(low: bool) -> void:
	var height := _height * (0.66 if low else 1.0)
	if not is_equal_approx(_capsule.height, height):
		_capsule.height = height
		_collision.position.y = height * 0.5

func _sense(step: float) -> void:
	sees_target = _can_see_target()
	if sees_target:
		var distance := global_position.distance_to(target.global_position)
		if state == State.COMBAT:
			awareness = 1.0
		else:
			# Nearby figures are noticed quickly, distant ones take a moment.
			awareness = minf(1.0, awareness + step * clampf(2.6 - distance / 16.0, 0.5, 2.5))
		if awareness >= 1.0:
			var was_fighting := state == State.COMBAT
			alert_to(target.global_position)
			if not was_fighting:
				_alert_allies()
				_call_out("THERE HE IS!")
			else:
				_share_sighting()
	else:
		awareness = maxf(0.0, awareness - step * 0.4)

func _face_target() -> void:
	var offset := last_known + Vector3.UP * 1.1 - _eye_position()
	_aim_yaw = atan2(-offset.x, -offset.z)
	_aim_pitch = atan2(offset.y, Vector2(offset.x, offset.z).length())

func _fight(delta: float) -> Vector3:
	if not is_instance_valid(target) or not target.is_alive:
		forget_target()
		return Vector3.ZERO
	if sees_target:
		# A fresh sighting makes the old plan stale: decide again straight away.
		if _blind:
			_cover_time = minf(_cover_time, 0.2)
			_blind = false
		last_known = target.global_position
		_lost_time = 0.0
		_face_target()
	else:
		_lost_time += delta
		if _lost_time > 0.8:
			_blind = true
	# Cover hides the player from a crouched raider; that is not "losing" them.
	if _lost_time > (5.0 if _has_cover else 2.2):
		crouched = false
		_has_cover = false
		_investigate(last_known)
		return Vector3.ZERO

	var distance := global_position.distance_to(target.global_position)
	var above := last_known.y > global_position.y + 0.9
	if above or is_boss and not sees_target:
		if _try_vault(last_known - global_position, above):
			return Vector3.ZERO
	if _brawling():
		return _brawl(distance)
	_release_attack()
	if disarmed:
		# Nothing to shoot with: close in.
		_go_to(last_known)
		return _path_velocity(move_speed, delta)

	_cover_time -= delta
	if _cover_time <= 0.0:
		_cover_time = randf_range(5.0, 8.0)
		var spot: Variant = null
		flanking = false
		crouched = false
		if fell_back and health <= maximum_health * RETREAT_HEALTH:
			spot = _find_cover(true)
		elif _reload <= 0.0 and _should_flank():
			var round_side: Variant = _flank_spot()
			if round_side != null:
				flanking = true
				_has_cover = false
				_cover_time = 6.0
				_go_to(round_side)
				_call_out("GOING ROUND THE SIDE!")
		if spot == null and not flanking and not is_boss:
			spot = _find_cover()
		_has_cover = spot != null
		if flanking:
			pass
		elif _has_cover:
			_go_to(spot)
		elif distance > 13.0 or not sees_target:
			_go_to(last_known + (global_position - last_known).normalized() * (8.0 if is_boss else 11.0))
		else:
			var side := (last_known - global_position).cross(Vector3.UP).normalized()
			_go_to(global_position + side * (4.0 if randf() < 0.5 else -4.0))

	var moving := not _arrived()
	# In the open and already close: stand and shoot rather than charge.
	if flanking and not moving:
		flanking = false
	if sees_target and not _has_cover and not flanking and distance < 9.0 and last_known.distance_to(_destination) < distance:
		moving = false
	var wanted := _path_velocity(move_speed, delta) if moving else Vector3.ZERO
	if _has_cover and not moving:
		# Duck while waiting or reloading, stand up to shoot.
		crouched = _burst <= 0 and (_cooldown > 0.25 or _reload > 0.0)
	else:
		crouched = false
	if not sees_target and not moving and not crouched:
		_face_target()

	if _reload <= 0.0 and not crouched and distance <= attack_range and _facing_target():
		if _burst <= 0 and _cooldown <= 0.0 and sees_target:
			_burst = 5 if is_boss else 3
			_burst_gap = 0.18
		if _burst > 0 and _burst_gap <= 0.0:
			_fire_round()
	return wanted

func _facing_target() -> bool:
	return absf(wrapf(_aim_yaw - rotation.y, -PI, PI)) < 1.5

func _fire_round() -> void:
	_burst -= 1
	_burst_gap = 0.14
	_rounds -= 1
	shots_fired += 1
	if _burst <= 0:
		_cooldown = attack_cooldown * randf_range(0.8, 1.3)
	if _rounds <= 0:
		_burst = 0
		_reload = 2.0
		visual.reload()
		# Caught empty in the open: get behind something.
		if not _has_cover:
			_cover_time = 0.0
		_call_out("RELOADING, COVER ME!")
	var muzzle := visual.muzzle.global_position
	var chest := chest_position()
	if not _line_clear(chest, muzzle):
		muzzle = chest
	# A running player is harder to hit, and so is a distant one.
	var error := 0.25 + muzzle.distance_to(target.global_position) * 0.018 + Vector2(target.velocity.x, target.velocity.z).length() * 0.09
	var aim := last_known + Vector3.UP * 1.15 + Vector3(randf_range(-error, error), randf_range(-error, error) * 0.6, randf_range(-error, error))
	Projectile.fire(get_parent(), muzzle, aim - muzzle, BULLET_SPEED, attack_damage, Projectile.WORLD | Projectile.PLAYER | Projectile.CAR, self, Color(1.0, 0.28, 0.12))
	visual.shoot()
	Effects.muzzle_flash(visual.muzzle, Color(1.0, 0.4, 0.15))
	Effects.sound(get_parent(), "shot", muzzle, -9.0)
	get_tree().call_group("crowd", "sound", "gunshot", muzzle)

# ------------------------------------------------------------- hand to hand

func _brawling() -> bool:
	var reach := 6.5 if is_boss else 5.0 if disarmed else 3.4
	return sees_target and is_instance_valid(target) and not target.is_driving and global_position.distance_to(target.global_position) < reach and absf(global_position.y - target.global_position.y) < 1.2

## Guard or slip when the operator throws something this way.
func _read_attack() -> void:
	if state != State.COMBAT or not is_instance_valid(target):
		return
	var theirs: Fighter = target.fighter
	if theirs.state != "attack" or theirs.serial == _seen_serial:
		return
	_seen_serial = theirs.serial
	var offset := target.global_position - global_position
	if offset.length() > 2.6 or not fighter.ready() or (-global_basis.z).dot(offset.normalized()) < 0.3:
		return
	var skill: Dictionary = STYLES[style]
	var roll := randf()
	if roll < skill.block:
		fighter.block(true, randf() < skill.parry)
		_guard_time = 0.55
		_combo.clear()
	elif roll < skill.block + skill.dodge:
		var side := offset.cross(Vector3.UP).normalized() * _circle
		fighter.dodge((-offset.normalized() + side).normalized())
		_combo.clear()

func _release_attack() -> void:
	if _attacker == self:
		_attacker = null
	_combo.clear()

func _brawl(distance: float) -> Vector3:
	crouched = false
	_has_cover = false
	_burst = 0
	var offset := target.global_position - global_position
	offset.y = 0.0
	var toward := offset.normalized()
	_aim_yaw = atan2(-toward.x, -toward.z)
	_aim_pitch = 0.0
	rotation.y = _aim_yaw
	if not is_instance_valid(_attacker) or _attacker.state == State.DEAD or not _attacker._brawling():
		_attacker = null
	# The boss drops on top of a floored operator.
	if is_boss and fighter.ready() and target.fighter.state == "down" and _mount_wait <= 0.0:
		if distance < 1.8 and fighter.floored() != null:
			_mount_wait = 9.0
			_release_attack()
			_start_hold()
			return Vector3.ZERO
		if distance < 4.0:
			return toward * move_speed
	if target.fighter.untouchable():
		return Vector3.ZERO
	if is_boss:
		if _try_vault(offset, false):
			return Vector3.ZERO
		# A parry or a slipped blow is answered at once.
		if fighter.counter_time > 0.0 and fighter.ready() and distance < 2.4:
			fighter.block(false)
			_attacker = self
			fighter.heavy(toward)
			return Vector3.ZERO
		# Now and then he steps out, to come back through the air.
		if _leap_wait <= 0.0 and distance <= 3.0 and _combo.is_empty() and fighter.ready():
			_backing += get_physics_process_delta_time()
			if _backing > 1.4:   # no room behind him
				_leap_wait = 4.0
				_backing = 0.0
			return -toward * move_speed
		# Leap across the gap.
		if _leap_wait <= 0.0 and distance > 2.8 and distance < 5.2 and fighter.ready() and _line_clear(chest_position(), target.chest_height()):
			_backing = 0.0
			_leap_wait = 3.5 if enraged() else 6.0
			_attacker = self
			_combo.clear()
			fighter.telegraphed(Fighter.STYLES[fighter.style].flying, 1.05 if enraged() else 1.2)
			return Vector3.ZERO
	if not _combo.is_empty():
		# Keep the string going unless the operator has left.
		if distance < 2.4 and fighter.ready():
			var slow := 1.45 if _combo.size() > 1 else 1.3
			if is_boss:
				slow = 1.02 if enraged() else 1.15
			fighter.telegraphed(_combo.pop_front(), slow)
			if _combo.is_empty():
				_attacker = null
				_pause = STYLES[style].pause * randf_range(0.8, 1.3) * (0.6 if enraged() else 1.0)
		elif distance >= 2.4:
			_release_attack()
		return Vector3.ZERO
	var mine := is_boss or _attacker == null or _attacker == self
	if mine and _pause <= 0.0 and distance < 1.8:
		_attacker = self
		# A guard is answered with a clinch, which goes straight through it.
		if is_boss and distance < 1.6 and fighter.ready() and (target.fighter.state == "block" or randf() < 0.18):
			_pause = 1.2
			_start_hold()
			return Vector3.ZERO
		var combos: Array = BOSS_ARTS[fighter.style] if is_boss else STYLES[style].combos
		_combo = (combos.pick_random() as Array).duplicate()
		return Vector3.ZERO
	var keep := 1.3 if mine else 2.6
	if distance > keep:
		return toward * move_speed * 0.6
	if not mine:
		return toward.cross(Vector3.UP) * _circle * 1.2
	return Vector3.ZERO

## Changes the boss's art every few seconds, and says so.
func _change_art(delta: float) -> void:
	_art_time -= delta
	if _art_time > 0.0 or not fighter.ready() or not _combo.is_empty():
		return
	_art_time = randf_range(6.0, 9.0)
	var arts := BOSS_ARTS.keys()
	arts.erase(fighter.style)
	fighter.style = arts.pick_random()
	if is_instance_valid(target) and _brawling():
		target.combat_call.emit("WARLORD: " + Fighter.STYLES[fighter.style].name)

func _start_hold() -> void:
	_hold_wait = 0.55
	_hold_blows = 0
	fighter.block(false)
	fighter.grapple()

## What this raider does while it has hold of the operator.
func _work_hold(delta: float) -> void:
	if is_boss and state == State.COMBAT:
		_change_art(delta)
	if not (fighter.state == "clinch" or fighter.state == "mount"):
		return
	_hold_wait -= delta
	if _hold_wait > 0.0:
		return
	_hold_wait = 0.6 if enraged() else 0.8
	if _hold_blows < 2 and fighter.grapple_strike():
		_hold_blows += 1
	elif fighter.state == "clinch":
		fighter.throw()
	else:
		fighter.release()

# ------------------------------------------------------------------- lifts

## Take the lift when the trail leads two floors or more up or down.
func _want_lift() -> bool:
	if _lift_wait > 0.0 or state not in [State.COMBAT, State.INVESTIGATE] or sees_target or not fighter.ready():
		return false
	if absf(last_known.y - global_position.y) < 5.0:
		_lift_wait = 0.5
		return false
	var district := get_tree().current_scene
	_lift_wait = 1.0
	if district == null or not district.has_method("lift_building"):
		return false
	var record: Dictionary = district.lift_building(last_known)
	if record.is_empty() or global_position.distance_to(record.door) > 25.0 and not (record.shell as AABB).has_point(global_position):
		return false
	var from := LiftRide.level_of(record, global_position.y)
	var to := LiftRide.level_of(record, last_known.y)
	if from == to:
		return false
	var probe := LiftRide.new(district, record, self, from, to, PackedVector3Array())
	var route := PackedVector3Array()
	if not (record.shell as AABB).has_point(global_position + Vector3.UP):
		var door: Vector3 = record.door
		route = district.walk_route(global_position, Vector3(door.x, door.y, door.z + 1.5))
		route.append(Vector3(door.x, door.y, door.z - 1.2))
		route.append_array(district.walk_route(Vector3(door.x, door.y, door.z - 1.2), probe.front(from)))
	else:
		route = district.walk_route(global_position, probe.front(from))
	_ride = LiftRide.new(district, record, self, from, to, route)
	_release_attack()
	flanking = false
	_has_cover = false
	crouched = false
	_call_out("TAKING THE LIFT!")
	return true

func riding_lift() -> bool:
	return _ride != null

func _update_ride(delta: float) -> void:
	var over := _ride.tick(delta, move_speed * 0.8)
	velocity = Vector3.ZERO
	var way := _ride.velocity
	if Vector2(way.x, way.z).length() > 0.1:
		_aim_yaw = atan2(-way.x, -way.z)
	_aim_pitch = 0.0
	visual.animate_motion(self, way, _aim_yaw, _aim_pitch, false, false, true, delta)
	# Seeing him on the way ends the journey, unless already in the car.
	if over or sees_target and not _ride.aboard():
		_lift_wait = 8.0 if _ride.failed else 3.0
		_ride = null
		_lost_time = 0.0
		_go_to(last_known)

# ------------------------------------------------------------------ parkour

## Over or up whatever stands between the boss and the operator.
func _try_vault(toward: Vector3, climbing: bool) -> bool:
	if not fighter.ready() or not is_on_floor():
		return false
	var flat := Vector3(toward.x, 0.0, toward.z).normalized()
	if flat == Vector3.ZERO:
		return false
	var space := get_world_3d().direct_space_state
	var low := global_position + Vector3.UP * 0.55
	var ahead := space.intersect_ray(PhysicsRayQueryParameters3D.create(low, low + flat * 1.3, Projectile.WORLD))
	if ahead.is_empty():
		return false
	var over: Vector3 = ahead.position + flat * 0.25
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(over.x, global_position.y + 3.6, over.z), Vector3(over.x, global_position.y, over.z), Projectile.WORLD))
	if top.is_empty():
		return false
	var height: float = top.position.y - global_position.y
	if height < 0.4 or height > 3.2 or height > 1.3 and not climbing:
		return false
	var to: Vector3 = top.position
	var clip := "ClimbUp_2m" if height > 1.3 else "StepUp"
	if height <= 1.3 and not climbing:
		# A low wall is cleared to the floor beyond it.
		var beyond: Vector3 = ahead.position + flat * 1.5
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(beyond.x, top.position.y + 0.6, beyond.z), Vector3(beyond.x, global_position.y - 1.0, beyond.z), Projectile.WORLD))
		if not floor_hit.is_empty() and floor_hit.position.y < global_position.y + 0.35:
			to = floor_hit.position
			clip = "SafetyVault"
	if not visual._room_at(to + Vector3.UP * 0.05, self):
		return false
	_vault = {"from": global_position, "to": to + Vector3.UP * 0.02, "time": 0.0, "length": 0.75 if height <= 1.3 else 1.25, "clip": clip, "height": height}
	rotation.y = atan2(-flat.x, -flat.z)
	_aim_yaw = rotation.y
	velocity = Vector3.ZERO
	_release_attack()
	return true

func _update_vault(delta: float) -> void:
	_vault.time += delta
	var u := clampf(_vault.time / _vault.length, 0.0, 1.0)
	var from: Vector3 = _vault.from
	var to: Vector3 = _vault.to
	var at := from.lerp(to, u)
	if _vault.clip == "SafetyVault":
		at.y += sin(u * PI) * (float(_vault.height) + 0.15)
	else:
		# Up first, then on to it.
		at = from.lerp(to, smoothstep(0.4, 1.0, u))
		at.y = lerpf(from.y, to.y, smoothstep(0.0, 0.7, u))
	global_position = at
	visual.pose(_vault.clip, u * visual.clip_length(_vault.clip))
	if u >= 1.0:
		_vault = {}
		visual.end_pose()

## Returns the health actually removed; nothing once dead. Head shots are
## decided by the caller from the part that was hit, not by height here.
func take_damage(amount: int, attacker_position: Vector3 = Vector3.ZERO, hit_point: Vector3 = Vector3.ZERO) -> int:
	if amount <= 0 or state == State.DEAD:
		return 0
	var taken := mini(amount, health)
	health -= taken
	hurt_time = 3.0
	if health == 0:
		_die(attacker_position, hit_point)
		return taken
	# A burst does not restart the flinch with every round.
	if not fighter.busy() and _flinch_wait <= 0.0:
		_flinch_wait = 0.45
		visual.hit(attacker_position if attacker_position != Vector3.ZERO else Vector3.INF)
	alert_to(attacker_position if attacker_position != Vector3.ZERO else global_position)
	_alert_allies()
	if not is_boss and not fell_back and health <= maximum_health * RETREAT_HEALTH:
		fell_back = true
		flanking = false
		_cover_time = 0.0
		_call_out("I'M HIT, FALLING BACK!")
	return taken

## A round to the head rocks him back, without flooring him.
func head_snap(from: Vector3) -> void:
	if fighter.busy():
		return
	var away := global_position - from
	away.y = 0.0
	visual.jolt(away.normalized() * 38.0)

func _die(from := Vector3.ZERO, hit_point := Vector3.ZERO) -> void:
	state = State.DEAD
	_vault = {}
	_ride = null
	_release_attack()
	fighter.reset()
	sees_target = false
	crouched = false
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	flanking = false
	for node in get_tree().get_nodes_in_group("enemies"):
		var ally := node as RaiderAI
		if ally != self and ally.state == State.COMBAT and ally.global_position.distance_to(global_position) < 24.0:
			ally._call_out("MAN DOWN!")
			break
	_collision.set_deferred("disabled", true)
	visual.die(from if from != Vector3.ZERO else Vector3.INF, hit_point)
	get_tree().create_timer(9.0, false).timeout.connect(queue_free)
