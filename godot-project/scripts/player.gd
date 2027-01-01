extends CharacterBody3D
class_name UrbanPlayer

signal health_changed(current: int, maximum: int)
signal ammo_changed(current: int, reserve: int)
signal weapon_fired
## A bullet of the operator's hurt a raider.
signal hit_confirmed(region: String, amount: int, killed: bool, target: Node3D, point: Vector3)
## The trigger was pulled on an empty magazine.
signal dry_fired(has_reserve: bool)
signal player_died
signal melee_landed
signal trick_started(name: String)
## Words for the HUD: PARRY, COUNTER, GUARD BROKEN...
signal combat_call(text: String)

const PITCH_LIMIT := Vector2(-1.15, 1.05)

@export var walk_speed := 1.7
@export var jog_speed := 4.4
@export var sprint_speed := 6.8
@export var acceleration := 10.0
@export var deceleration := 16.0
@export var jump_velocity := 6.2
@export var mouse_sensitivity := 0.0025
@export var max_health := 100
@export var weapon: WeaponData = preload("res://data/carbine.tres")

var health := 100
var ammo := 0
var reserve_ammo := 0
var is_driving := false
var is_alive := true
## Set false while the player is flying the drone.
var controls_enabled := true
var fire_down := false
var sprint_toggle := false
var touch_move := Vector2.ZERO
var touch_brake := false
var touch_jump := false
var melee_down := false
## Remembers a tap too short to be seen as held.
var melee_tap := false
var block_down := false
var kick_down := false
var kick_tap := false
## One-shot presses of the CLINCH, DISARM and STYLE buttons.
var grapple_tap := false
var disarm_tap := false
var style_tap := false
var _kick_held := -1.0
var _kick_spent := false
var fighter: Fighter
var touch_slide := false
var parkour: Parkour
## A single hit this hard takes him off his feet wherever he is.
const HEAVY_HIT := 16
## Highest point since being knocked out of a move; -INF when not falling.
var _knock_peak := -INF
## Zip lines in the level: [start, end] pairs.
var zip_lines: Array = []
var vehicle: UrbanCoupe
var visual: CharacterVisual
var camera_pivot: Node3D
var camera: Camera3D
var look_yaw := 0.0
var look_pitch := -0.08
var shots_fired := 0
## Looking through the scope, and how much that slows the view turning.
var scoped := false
var look_scale := 1.0
## Where the gun's kick has thrown the view (yaw, pitch). It dies away by
## itself and never changes where the player chose to look.
var view_recoil := Vector2.ZERO
## Sighting down the weapon (AIM or SCOPE); set by the camera.
var ads := false
var _burst_left := 0

## This press has had its shot (single-shot weapons), or its dry click.
var _press_used := false
var _fire_buffer := 0.0
var _shot_timer := 0.0
var _reload_timer := 0.0
var _melee_held := -1.0
## A held button has already thrown its heavy blow.
var _melee_spent := false
var _block_was := false
var _shake := 0.0
var _aim_hold := 0.0
var _raise_time := 0.0
var _respawn_timer := -1.0
var _spawn_position := Vector3.ZERO
var _fall_peak := 0.0
var _was_airborne := false
var _collision: CollisionShape3D

func _ready() -> void:
	ammo = weapon.magazine
	reserve_ammo = weapon.reserve
	add_to_group("player")
	collision_layer = Projectile.PLAYER
	collision_mask = Projectile.WORLD | Projectile.ENEMY | Projectile.CAR
	floor_snap_length = 0.35
	health = max_health
	_spawn_position = global_position
	_collision = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.82
	_collision.shape = capsule
	_collision.position.y = 0.91
	add_child(_collision)
	visual = CharacterVisual.new("operator")
	add_child(visual)
	_build_camera()
	parkour = Parkour.new(self)
	fighter = Fighter.new(self, visual)
	fighter.health_left = func() -> int: return health if is_alive else 0
	fighter.hurt = take_damage
	fighter.landed.connect(show_blow)
	reset_fall()
	_knock_peak = -INF
	health_changed.emit(health, max_health)
	ammo_changed.emit(ammo, reserve_ammo)

## The camera itself; where it is put each frame is camera_rig.gd's business.
func _build_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.top_level = true
	add_child(camera_pivot)
	camera = Camera3D.new()
	camera.name = "PlayerCamera"
	camera.top_level = true
	camera.fov = 68.0
	camera.near = 0.08
	camera.far = 230.0
	camera.current = true
	camera_pivot.add_child(camera)
	camera.global_position = global_position + Vector3(0.55, 1.67, 2.3)

func add_look(yaw_delta: float, pitch_delta: float) -> void:
	look_yaw = wrapf(look_yaw + yaw_delta, -PI, PI)
	look_pitch = clampf(look_pitch + pitch_delta, PITCH_LIMIT.x, PITCH_LIMIT.y)

func request_fire(pressed: bool) -> void:
	fire_down = pressed
	if pressed:
		_press_used = false
		# A quick tap still produces one shot once the weapon is raised.
		_fire_buffer = 0.35

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		request_fire(event.pressed)
	elif event.is_action("fire") and not event.is_echo():
		request_fire(event.is_pressed())
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		add_look(-event.relative.x * mouse_sensitivity * look_scale, -event.relative.y * mouse_sensitivity * 0.75 * look_scale)

func _physics_process(delta: float) -> void:
	# Counted a little past zero, so that the part of a tick left over goes to
	# the next shot and the rate of fire is exactly the weapon's.
	_shot_timer = maxf(-delta, _shot_timer - delta)
	_fire_buffer = maxf(0.0, _fire_buffer - delta)
	_aim_hold = maxf(0.0, _aim_hold - delta)
	if _reload_timer > 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()
	if not is_alive:
		velocity.x = move_toward(velocity.x, 0.0, deceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, deceleration * delta)
		velocity.y -= 18.0 * delta
		move_and_slide()
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return
	parkour.cooldown = maxf(0.0, parkour.cooldown - delta)
	if controls_enabled and not parkour.active():
		if Input.is_action_just_pressed("interact"):
			try_enter_or_exit_vehicle()
		if Input.is_action_just_pressed("reload"):
			reload_weapon()
	if is_driving:
		_drive()
		return

	var input := Vector2.ZERO
	if controls_enabled:
		input = (Input.get_vector("move_left", "move_right", "move_forward", "move_back") + touch_move).limit_length(1.0)
	var strength := input.length()
	var forward := Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))
	var right := Vector3(cos(look_yaw), 0.0, -sin(look_yaw))
	var direction := (right * input.x - forward * input.y).normalized()
	var jump_pressed := controls_enabled and (Input.is_action_just_pressed("jump") or touch_jump)
	var drop_pressed := controls_enabled and (Input.is_action_just_pressed("slide") or touch_slide)
	touch_jump = false
	touch_slide = false
	if parkour.active():
		parkour.update(delta, direction * strength, jump_pressed, drop_pressed)
		_melee_held = -1.0
		melee_tap = false
		_kick_held = -1.0
		kick_tap = false
		grapple_tap = false
		disarm_tap = false
		_raise_time = 0.0
		return
	fighter.tick(delta)
	_shake_camera(delta)
	drop_pressed = _fight_input(delta, direction * strength, drop_pressed, sprinting_input(strength))
	if fighter.busy():
		fighter.update(delta)
		if _knock_peak > -INF:
			_land_knocked()
		_raise_time = 0.0
		reset_fall()
		return
	var aiming := controls_enabled and (fire_down or _fire_buffer > 0.0 or _aim_hold > 0.0 or ads) and _reload_timer <= 0.0
	var sprinting := strength > 0.9 and not aiming and (Input.is_key_pressed(KEY_SHIFT) or sprint_toggle)
	var speed := 0.0
	if strength > 0.12:
		if sprinting:
			speed = sprint_speed
		elif strength < 0.65 or Input.is_key_pressed(KEY_CTRL):
			speed = walk_speed
		else:
			speed = jog_speed * (0.75 if aiming else 1.0)
	var wanted := Vector2(direction.x, direction.z) * speed * fighter.move_speed_scale()
	var rate := acceleration if wanted.length() > Vector2(velocity.x, velocity.z).length() else deceleration
	var planar := Vector2(velocity.x, velocity.z).move_toward(wanted, rate * delta)
	velocity.x = planar.x
	velocity.z = planar.y
	var facing := direction if strength > 0.2 else -global_basis.z
	if is_on_floor():
		if jump_pressed:
			if _try_zip() or parkour.try_jump(facing, sprinting):
				return
			velocity.y = jump_velocity
		elif drop_pressed:
			if (sprinting or Vector2(velocity.x, velocity.z).length() > 4.0) and parkour.start_slide(facing):
				return
			if parkour.try_climb_down(facing):
				return
		elif strength > 0.5 and parkour.cooldown <= 0.0 and parkour.try_auto(direction, sprinting):
			return
	else:
		velocity.y -= 18.0 * delta
		if strength > 0.3 and parkour.try_catch(direction):
			return
		if jump_pressed and parkour.try_wall_run():
			return
	move_and_slide()
	if _check_landing():
		return
	visual.animate_motion(self, velocity, look_yaw, look_pitch, aiming, false, is_on_floor(), delta)
	# The head goes where the camera looks.
	visual.ik.look_point = global_position + Vector3.UP * 1.65 - camera.global_basis.z * 12.0

	_raise_time = _raise_time + delta if aiming else 0.0
	_weapon_trigger(delta)

## FIRE, by the kind of weapon: an automatic repeats while it is held, a single
## shot wants a fresh press each time, a burst weapon gives its burst per press.
func _weapon_trigger(delta: float) -> void:
	var burst := weapon.burst > 1
	var pressing := fire_down or _fire_buffer > 0.0
	if pressing and controls_enabled and not _facing_aim():
		# Aiming behind him: the body comes round quickly, not in one jump.
		var was := rotation.y
		rotation.y = lerp_angle(was, look_yaw, 1.0 - exp(-28.0 * delta))
		visual.ik.turned(wrapf(was - rotation.y, -PI, PI))
	if pressing and controls_enabled and ammo <= 0 and not _press_used:
		_burst_left = 0
		_dry_fire()
		return
	var wants := false
	if burst:
		if _fire_buffer > 0.0 and not _press_used and _burst_left == 0 and _shot_timer <= 0.0:
			_burst_left = weapon.burst
		wants = _burst_left > 0
	elif weapon.automatic:
		# A tap too short to have fired yet still gets its round.
		wants = fire_down or _fire_buffer > 0.0 and not _press_used
	else:
		wants = pressing and not _press_used
	if controls_enabled and wants and _raise_time >= weapon.raise_seconds:
		_fire_weapon()

## Click, say so, and reload if there is anything to reload with.
func _dry_fire() -> void:
	_press_used = true
	_fire_buffer = 0.0
	if _reload_timer > 0.0:
		return
	Effects.sound(get_parent(), "click", global_position + Vector3.UP * 1.3, 6.0)
	dry_fired.emit(reserve_ammo > 0)
	reload_weapon()


func sprinting_input(strength: float) -> bool:
	return strength > 0.9 and (Input.is_key_pressed(KEY_SHIFT) or sprint_toggle)

## True when a raider is close enough for hands to matter.
func in_brawl() -> bool:
	return is_alive and not is_driving and (fighter.partner != null or fighter.nearest(4.5) != null or fighter.floored(4.5) != null)

## Where the chest is, for line of sight checks.
func chest_height() -> Vector3:
	return global_position + Vector3.UP * 1.2

## Tap MELEE for a quick blow, hold it for a heavy one. Returns whether the
## SLIDE/DODGE press is still unused.
func _fight_input(delta: float, stick: Vector3, drop_pressed: bool, sprinting: bool) -> bool:
	var style_pressed := style_tap or Input.is_action_just_pressed("style")
	var grapple_pressed := grapple_tap or Input.is_action_just_pressed("clinch")
	var disarm_pressed := disarm_tap or Input.is_action_just_pressed("disarm")
	style_tap = false
	grapple_tap = false
	disarm_tap = false
	if not controls_enabled or not is_on_floor():
		_melee_held = -1.0
		_kick_held = -1.0
		kick_tap = false
		return drop_pressed
	if style_pressed:
		combat_call.emit(fighter.cycle_style())
	if fighter.state in Fighter.GRAPPLES:
		_hold_input(stick, grapple_pressed, drop_pressed)
		return false
	var aim := stick.normalized() if stick.length() > 0.2 else Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))
	if grapple_pressed:
		fighter.block(false)
		if fighter.grapple(aim) != "":
			cancel_weapon()
	if disarm_pressed:
		fighter.block(false)
		if fighter.disarm(aim):
			cancel_weapon()
	var kicking := kick_down or Input.is_action_pressed("kick")
	if Input.is_action_just_pressed("kick"):
		kick_tap = true
	if not kicking:
		_kick_spent = false
	if (kicking or kick_tap) and not _kick_spent:
		_kick_held = maxf(_kick_held, 0.0) + (delta if kicking else 0.0)
	if _kick_held >= 0.0 and (not kicking or _kick_held >= 0.45):
		_kick_spent = kicking
		var power_kick := _kick_held >= 0.3
		_kick_held = -1.0
		fighter.block(false)
		if fighter.kick(aim, power_kick, sprinting):
			cancel_weapon()
	kick_tap = false
	var held := melee_down or Input.is_action_pressed("melee")
	if not held:
		_melee_spent = false
	if (held or melee_tap) and not _melee_spent:
		_melee_held = maxf(_melee_held, 0.0) + (delta if held else 0.0)
	if _melee_held >= 0.0 and (not held or _melee_held >= 0.9):
		_melee_spent = held
		var charge := _melee_held
		_melee_held = -1.0
		_strike(stick, charge)
	melee_tap = false
	var guarding := block_down or Input.is_action_pressed("block")
	if guarding:
		if fighter.state == "":
			# Only a fresh press can parry; holding the button just blocks.
			fighter.block(true, not _block_was)
			cancel_weapon()
	else:
		fighter.block(false)
	_block_was = guarding
	if (drop_pressed or Input.is_action_just_pressed("dodge")) and in_brawl() and not sprinting:
		if fighter.dodge(stick.normalized()):
			cancel_weapon()
		return false
	return drop_pressed

## In a hold the buttons change: MELEE and KICK hit, CLINCH throws or lets go.
## Held by someone else, any of them helps to break free.
func _hold_input(stick: Vector3, grapple_pressed: bool, drop_pressed: bool) -> void:
	cancel_weapon()
	var melee := melee_tap or Input.is_action_just_pressed("melee")
	var kick := kick_tap or Input.is_action_just_pressed("kick")
	melee_tap = false
	kick_tap = false
	_melee_held = -1.0
	_kick_held = -1.0
	_melee_spent = melee_down
	_kick_spent = kick_down
	match fighter.state:
		"clinch", "mount":
			if grapple_pressed:
				if fighter.state == "clinch":
					fighter.throw(stick.normalized() if stick.length() > 0.2 else Vector3.ZERO)
				else:
					fighter.release()
			elif melee or kick:
				fighter.grapple_strike(kick)
		"clinched", "mounted":
			if melee or kick or grapple_pressed or drop_pressed or Input.is_action_just_pressed("dodge"):
				fighter.struggle += 0.22

func _strike(stick: Vector3, charge: float) -> void:
	var aim := stick.normalized() if stick.length() > 0.2 else Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))
	var other := fighter.nearest(2.3, aim)
	if fighter.ready() and other != null:
		var behind := other.forward().dot((other.body.global_position - global_position).normalized()) > 0.4
		if other.vulnerable() or (behind and other.unaware.call()):
			var boss: bool = other.body is RaiderAI and other.body.is_boss
			fighter.block(false)
			fighter.takedown(other, 140 if boss else 999)
			cancel_weapon()
			return
	fighter.block(false)
	var started := fighter.light(aim) if charge < 0.3 else fighter.heavy(aim, 1.5 if charge >= 0.75 else 1.0)
	if started:
		cancel_weapon()

## Impact feedback for a blow dealt or taken.
func show_blow(victim: Fighter, move: Dictionary, result: String) -> void:
	if result == "dodged":
		if victim == fighter and fighter.counter_time > 0.0:
			combat_call.emit("PERFECT DODGE")
		return
	var at := victim.body.global_position + Vector3.UP * 1.45
	var heavy: bool = result in ["down", "broken", "takedown", "parried", "throw", "slam"] or move.react != "light"
	Effects.sound(get_parent(), "punch" if result not in ["blocked", "parried"] else "block", at, 4.0 if heavy else 0.0)
	Effects.impact(get_parent(), at, Vector3.UP, false)
	_shake = maxf(_shake, 0.11 if heavy else 0.045)
	_hit_stop(0.09 if heavy else 0.045)
	var words := {"parried": "PARRY!", "broken": "GUARD BROKEN", "takedown": "TAKEDOWN", "blocked": "BLOCKED",
		"clinch": "CLINCH", "throw": "THROW", "mount": "MOUNTED", "disarm": "DISARMED", "slam": "SLAM!", "stuffed": "GRAB STUFFED", "escape": "BROKE FREE"}
	if words.has(result):
		combat_call.emit(words[result])
	elif result == "down":
		combat_call.emit("KNOCKDOWN")
	if victim != fighter:
		melee_landed.emit()

## A few frames of near stillness sell the weight of a hit.
func _hit_stop(seconds: float) -> void:
	if DisplayServer.get_name() == "headless" or Engine.time_scale < 1.0:
		return
	Engine.time_scale = 0.08
	get_tree().create_timer(seconds, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

func _shake_camera(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, delta * 0.5)

func _try_zip() -> bool:
	for line in zip_lines:
		var hands: Vector3 = global_position + Vector3.UP * 2.0
		if hands.distance_to(line[0]) < 1.5:
			parkour.start_zip(line[0], line[1])
			return true
	return false

func reset_fall() -> void:
	_fall_peak = global_position.y
	_was_airborne = false

## Long drops need a roll; very long ones hurt even then.
func _check_landing() -> bool:
	if not is_on_floor():
		_fall_peak = maxf(_fall_peak, global_position.y) if _was_airborne else global_position.y
		_was_airborne = true
		return false
	# Feet on the ground again: the next wall run is allowed.
	parkour.wall_run_used = false
	if not _was_airborne:
		return false
	var fall := _fall_peak - global_position.y
	reset_fall()
	if fall < 2.0:
		return false
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var rolls := planar.length() > 1.5
	var damage := int(maxf(0.0, fall - (4.0 if rolls else 3.0)) * (18.0 if rolls else 24.0))
	if damage > 0:
		take_damage(damage)
	if rolls and is_alive:
		parkour.start_roll(planar.normalized())
		return true
	return false

## Both hands are needed for parkour.
func cancel_weapon() -> void:
	_fire_buffer = 0.0
	_burst_left = 0
	_aim_hold = 0.0
	# A reload cut off gives no rounds, so its animation stops too.
	if _reload_timer > 0.0:
		visual.stop_reload()
	_reload_timer = 0.0

func set_body_height(height: float) -> void:
	var capsule := _collision.shape as CapsuleShape3D
	capsule.height = height
	_collision.position.y = height * 0.5

func _facing_aim() -> bool:
	return absf(wrapf(look_yaw - rotation.y, -PI, PI)) < 1.65

func _drive() -> void:
	if not is_instance_valid(vehicle):
		is_driving = false
		return
	global_position = vehicle.global_position
	var throttle := 0.0
	var steer := 0.0
	var brake := false
	if controls_enabled:
		throttle = Input.get_axis("move_back", "move_forward") - touch_move.y
		steer = Input.get_axis("move_left", "move_right") + touch_move.x
		brake = Input.is_action_pressed("brake") or touch_brake
	vehicle.set_controls(clampf(throttle, -1.0, 1.0), clampf(steer, -1.0, 1.0), brake)

## The point under the crosshair: the first thing along the line from the
## camera through the middle of the screen. With aim assist chosen, a raider
## very near that line is taken instead.
func aim_point() -> Vector3:
	var centre := camera.get_viewport().get_visible_rect().size * 0.5
	var from := camera.project_ray_origin(centre)
	var direction := camera.project_ray_normal(centre)
	# Starting level with the player: what is between camera and back is not a target.
	var origin := from + direction * maxf(0.0, (global_position + Vector3.UP * 1.4 - from).dot(direction))
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 140.0, Projectile.WORLD | Projectile.CAR)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	var point: Vector3 = hit.get("position", origin + direction * 90.0)
	# A raider under the crosshair, wherever their body is, is what is aimed at.
	var part := HitRegions.first(get_tree(), origin, point)
	if not part.is_empty():
		return part.point
	if not LookSettings.aim_assist:
		return point
	var best_dot := cos(deg_to_rad(4.5 * look_scale))
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as RaiderAI
		if enemy == null or enemy.health <= 0:
			continue
		var chest := enemy.chest_position()
		var dot := direction.dot((chest - origin).normalized())
		if dot <= best_dot or origin.distance_to(chest) > 70.0:
			continue
		var sight := PhysicsRayQueryParameters3D.create(origin, chest, Projectile.WORLD)
		if space.intersect_ray(sight).is_empty():
			best_dot = dot
			point = chest
	return point

func _fire_weapon() -> void:
	if _shot_timer > 0.0 or _reload_timer > 0.0:
		return
	if ammo <= 0:
		_burst_left = 0
		return
	_press_used = true
	if weapon.burst > 1:
		_burst_left -= 1
		_shot_timer += weapon.burst_interval if _burst_left > 0 else weapon.fire_interval
	else:
		_shot_timer += weapon.fire_interval
	_fire_buffer = 0.0
	_aim_hold = 0.55
	ammo -= 1
	shots_fired += 1
	var muzzle := visual.muzzle.global_position
	var chest := global_position + Vector3.UP * 1.4
	# On the very first frame the rifle is still coming up.
	if _raise_time < 0.1:
		muzzle = global_position + Vector3.UP * 1.45 + Basis(Vector3.UP, look_yaw) * Vector3(0.18, 0.0, -0.6)
	# Never let a muzzle poking through a wall shoot from the far side.
	var blocked := PhysicsRayQueryParameters3D.create(chest, muzzle, Projectile.WORLD)
	if not get_world_3d().direct_space_state.intersect_ray(blocked).is_empty():
		muzzle = chest
	# From the muzzle to what the camera is on. Something right against the
	# wall can put that point behind the muzzle: then straight ahead.
	var ahead := -camera.global_basis.z
	var toward := aim_point() - muzzle
	if toward.dot(ahead) < 0.3:
		toward = ahead
	var bullet := Projectile.fire(get_parent(), muzzle, toward, weapon.bullet_speed, weapon.body_damage, Projectile.WORLD | Projectile.ENEMY | Projectile.CAR, self, Color(1.0, 0.72, 0.2))
	bullet.head_damage = weapon.head_damage
	bullet.wounded.connect(_on_bullet_wounded)
	visual.shoot()
	Effects.muzzle_flash(visual.muzzle, Color(1.0, 0.66, 0.22))
	Effects.sound(get_parent(), "shot", muzzle, -4.0)
	var kick := Vector2(randf_range(-weapon.recoil_side, weapon.recoil_side), weapon.recoil_up) * (0.5 if scoped or ads else 1.0)
	view_recoil += kick
	view_recoil.x = clampf(view_recoil.x, -weapon.recoil_limit * 0.5, weapon.recoil_limit * 0.5)
	view_recoil.y = minf(view_recoil.y, weapon.recoil_limit)
	ammo_changed.emit(ammo, reserve_ammo)
	weapon_fired.emit()
	get_tree().call_group("enemies", "hear_noise", global_position, 45.0)
	get_tree().call_group("crowd", "sound", "gunshot", global_position)

func _on_bullet_wounded(target: Node, region: String, amount: int, killed: bool, point: Vector3) -> void:
	hit_confirmed.emit(region, amount, killed, target as Node3D, point)

func reload_weapon() -> void:
	if not is_alive or is_driving or parkour.active() or _reload_timer > 0.0 or ammo >= weapon.magazine or reserve_ammo <= 0:
		return
	_reload_timer = weapon.reload_seconds
	_burst_left = 0
	visual.reload(weapon.reload_seconds)
	Effects.sound(get_parent(), "click", global_position + Vector3.UP, 0.0)

func is_reloading() -> bool:
	return _reload_timer > 0.0

func _finish_reload() -> void:
	var amount := mini(weapon.magazine - ammo, reserve_ammo)
	ammo += amount
	reserve_ammo -= amount
	ammo_changed.emit(ammo, reserve_ammo)

func try_enter_or_exit_vehicle() -> void:
	if parkour.active():
		return
	if is_driving:
		exit_vehicle()
		return
	if not is_alive or not is_instance_valid(vehicle) or vehicle.get_condition() <= 0.0:
		return
	if global_position.distance_to(vehicle.global_position) <= vehicle.reach():
		is_driving = true
		fire_down = false
		vehicle.driver = self
		vehicle.autopilot_enabled = false
		vehicle.camera_mode = 0
		vehicle.set_thrust_pressed(false)
		vehicle.set_boost_pressed(false)
		vehicle.set_drift_pressed(false)
		visual.visible = false
		_collision.disabled = true

func exit_vehicle() -> void:
	if not is_driving:
		return
	var spot := vehicle.exit_spot(look_yaw)
	if not spot.is_finite():
		# Nowhere to stand: out on the water, or high in the air.
		if is_alive and vehicle.condition > 0.0:
			combat_call.emit("NOWHERE TO GET OUT")
			return
		spot = vehicle.global_position + Vector3.UP * 0.5
	global_position = spot
	velocity = Vector3.ZERO
	vehicle.set_controls(0.0, 0.0, true)
	vehicle.set_thrust_pressed(false)
	vehicle.set_boost_pressed(false)
	vehicle.set_drift_pressed(false)
	vehicle.nitro_active = false
	vehicle.autopilot_enabled = false
	vehicle.driver = null
	is_driving = false
	visual.visible = true
	_collision.disabled = false

func take_damage(amount: int, attacker_position: Vector3 = Vector3.ZERO, _hit_point: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0 or not is_alive:
		return
	health = maxi(0, health - amount)
	health_changed.emit(health, max_health)
	if health > 0:
		if parkour.active() and attacker_position != Vector3.ZERO:
			_knocked_out_of_move(attacker_position, amount)
			return
		if not fighter.busy():
			visual.hit(attacker_position if attacker_position != Vector3.ZERO else Vector3.INF)
		return
	if is_driving:
		exit_vehicle()
	is_alive = false
	if parkour.active():
		# Shot dead part way over something: the body goes on as it was going.
		velocity = parkour.knock_out(true).velocity
	_knock_peak = -INF
	fighter.reset()
	Engine.time_scale = 1.0
	fire_down = false
	_reload_timer = 0.0
	_respawn_timer = 4.5
	visual.die(attacker_position if attacker_position != Vector3.ZERO else Vector3.INF, _hit_point)
	player_died.emit()

## Hit part way through a parkour move: the move is lost, and he stumbles or
## is taken off his feet, carrying on the way he was going.
func _knocked_out_of_move(from: Vector3, amount: int) -> void:
	var out := parkour.knock_out(amount >= HEAVY_HIT)
	velocity = out.velocity
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else global_basis.z
	_shake = maxf(_shake, 0.12)
	if out.fall:
		fighter.knockdown(global_position - away, 110.0 + minf(amount, 30) * 2.0)
		# He drops where he was, often against what he was on: no second hurt
		# for being driven into it.
		fighter._struck = true
		_knock_peak = global_position.y
		combat_call.emit("KNOCKED OFF" if out.high > 1.0 else "KNOCKED DOWN")
	else:
		fighter.stumble(away)
		combat_call.emit("STUMBLED")

## The hurt from coming down after being knocked off something high.
func _land_knocked() -> void:
	_knock_peak = maxf(_knock_peak, global_position.y)
	if not is_on_floor():
		return
	var fall := _knock_peak - global_position.y
	_knock_peak = -INF
	if fall > 3.0:
		take_damage(int((fall - 3.0) * 24.0))

func _respawn() -> void:
	is_alive = true
	global_position = _spawn_position
	velocity = Vector3.ZERO
	health = max_health
	ammo = weapon.magazine
	reserve_ammo = weapon.reserve
	visual.revive()
	fighter.reset()
	reset_fall()
	health_changed.emit(health, max_health)
	ammo_changed.emit(ammo, reserve_ammo)
	get_tree().call_group("enemies", "forget_target")
