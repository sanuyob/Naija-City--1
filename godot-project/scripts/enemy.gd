extends CharacterBody3D
class_name RaiderAI

@export var is_boss: bool = false
@export var maximum_health: int = 95
@export var move_speed: float = 3.1
@export var attack_range: float = 26.0
@export var attack_damage: int = 7
@export var attack_cooldown: float = 1.75
@export var melee_damage: int = 12

var health: int
var target: UrbanPlayer
var _shot_timer: float = 0.7
var _burst_gap: float = 0.0
var _burst_remaining: int = 0
var _melee_timer: float = 0.4
var _melee_windup: float = 0.0
var _pending_kick: bool = false
var _combo_step: int = 0
var _phase: float = 0.0
var _stagger_timer: float = 0.0
var _dodge_timer: float = 1.5
var _dodge_direction: float = 1.0
var _flank_timer: float = 0.0
var _flank_sign: float = 1.0
var _visual: Node3D
var _anim_player: AnimationPlayer
var _last_animation: String = ""
var _muzzle_light: OmniLight3D
var _flash_timer: float = 0.0
var _dead: bool = false

func _ready() -> void:
	add_to_group("enemies")
	health = maximum_health
	_phase = randf_range(0.0, TAU)
	_flank_sign = -1.0 if randf() < 0.5 else 1.0
	var shape := CapsuleShape3D.new()
	shape.radius = 0.40 if not is_boss else 0.47
	shape.height = 1.96 if not is_boss else 2.18
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = shape.height * 0.5
	add_child(collision)
	_build_character()
	_build_weapon_flash()
	_play_animation("Combat Idle", 0.0)

func _build_character() -> void:
	var scene_path := "res://assets/models/Naija_Raider.glb"
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("Naija_Raider.glb failed to load")
		return
	_visual = packed.instantiate() as Node3D
	_visual.name = "Warlord_Rigged_Model" if is_boss else "Raider_Rigged_Model"
	_visual.scale = Vector3.ONE * (1.12 if is_boss else 1.0)
	add_child(_visual)
	_anim_player = _find_animation_player(_visual)

func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _play_animation(animation_name: String, blend: float = 0.18) -> void:
	if _anim_player == null or not _anim_player.has_animation(animation_name):
		return
	if _last_animation == animation_name and _anim_player.is_playing():
		return
	_last_animation = animation_name
	_anim_player.play(animation_name, blend)

func _build_weapon_flash() -> void:
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "Raider_Muzzle_Flash"
	_muzzle_light.position = Vector3(0.18, 1.38, -0.85)
	_muzzle_light.light_color = Color(1.0, 0.42, 0.12)
	_muzzle_light.light_energy = 2.3
	_muzzle_light.omni_range = 3.6
	_muzzle_light.visible = false
	add_child(_muzzle_light)

func _physics_process(delta: float) -> void:
	if _dead or not is_instance_valid(target):
		return
	_shot_timer = maxf(0.0, _shot_timer - delta)
	_burst_gap = maxf(0.0, _burst_gap - delta)
	_melee_timer = maxf(0.0, _melee_timer - delta)
	_melee_windup = maxf(0.0, _melee_windup - delta)
	_dodge_timer -= delta
	_flank_timer -= delta
	_stagger_timer = maxf(0.0, _stagger_timer - delta)
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_muzzle_light.visible = false

	var offset: Vector3 = target.global_position - global_position
	offset.y = 0.0
	var distance := offset.length()
	if distance < 0.01:
		return
	var direction := offset / distance
	look_at(global_position + direction, Vector3.UP)
	var enraged := is_boss and health <= int(maximum_health * 0.38)
	var current_speed := move_speed * (1.24 if enraged else 1.0)

	# Evade when the player is firing, then switch flank side so enemies do not
	# all march down the same straight line.
	if _dodge_timer <= 0.0 and distance < 20.0 and distance > 3.3:
		_dodge_timer = randf_range(2.5, 4.4) if not is_boss else randf_range(1.8, 3.0)
		_flank_sign = -_flank_sign
		_flank_timer = randf_range(0.55, 0.9)
		var lateral := Vector3(-direction.z, 0.0, direction.x) * _flank_sign
		velocity += (lateral * 4.2 + -direction * 0.9) * (1.22 if is_boss else 1.0)
	if _flank_timer <= 0.0 and randf() < 0.012:
		_flank_sign = -_flank_sign
		_flank_timer = 0.6

	if _stagger_timer > 0.0 or _melee_windup > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 7.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 7.0 * delta)
	else:
		var lateral := Vector3(-direction.z, 0.0, direction.x) * _flank_sign
		var orbit := sin(_phase + Time.get_ticks_msec() * 0.0014) * 0.28
		var desired := Vector3.ZERO
		if distance > 16.0:
			desired = direction * (1.0 + (0.3 if is_boss else 0.0)) + lateral * orbit
		elif distance > 7.5:
			desired = direction * 0.32 + lateral * (0.84 + orbit)
		elif distance > 3.0:
			desired = lateral * 0.90 - direction * 0.12
		else:
			desired = -direction * 0.64 + lateral * 0.22
		if desired.length_squared() > 0.01:
			desired = desired.normalized()
		velocity.x = move_toward(velocity.x, desired.x * current_speed, 12.0 * delta)
		velocity.z = move_toward(velocity.z, desired.z * current_speed, 12.0 * delta)

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = -0.2
	move_and_slide()

	if distance <= 2.65:
		_start_melee_attack()
	elif distance <= attack_range and _shot_timer <= 0.0:
		_start_burst(enraged)
	if _burst_remaining > 0 and _burst_gap <= 0.0 and distance <= attack_range:
		_fire_burst_round()

	if _stagger_timer > 0.0 or _melee_windup > 0.0:
		return
	if distance > 16.0:
		_play_animation("Sprint" if distance > 23.0 else "Run")
	elif distance > 7.5:
		_play_animation("Run", 0.12)
	elif distance <= 2.65 and _melee_timer > 0.5:
		_play_animation("Combat Idle")
	else:
		_play_animation("Combat Idle")

func _start_burst(enraged: bool) -> void:
	_shot_timer = (1.10 if enraged else attack_cooldown) if is_boss else attack_cooldown
	_burst_remaining = 4 if is_boss and enraged else (3 if is_boss else 2)
	_burst_gap = 0.0

func _fire_burst_round() -> void:
	_burst_remaining -= 1
	_burst_gap = 0.13 if not is_boss else 0.105
	_muzzle_light.visible = true
	_flash_timer = 0.055
	var start := _muzzle_position()
	var finish: Vector3 = target.global_position + Vector3.UP * 1.1
	# Small range-dependent weapon spread keeps the volley threatening but dodgeable.
	var spread := clampf((start.distance_to(finish) / maxf(attack_range, 1.0)) * 0.42, 0.06, 0.30)
	finish += Vector3(randf_range(-spread, spread), randf_range(-spread * 0.5, spread * 0.5), randf_range(-spread, spread))
	var query := PhysicsRayQueryParameters3D.create(start, finish)
	query.exclude = [get_rid()]
	query.collision_mask = 0xFFFFFFFF
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	var end_point: Vector3 = result.get("position", finish)
	_spawn_tracer(start, end_point)
	if not result.is_empty() and result.get("collider") == target:
		target.take_damage(attack_damage + (4 if is_boss and health < maximum_health * 0.38 else 0), global_position)

func _start_melee_attack() -> void:
	if _melee_timer > 0.0 or _melee_windup > 0.0:
		return
	_combo_step = (_combo_step + 1) % 3
	_pending_kick = _combo_step == 2 or (is_boss and randf() < 0.36)
	_melee_windup = 0.30 if not is_boss else 0.38
	_melee_timer = 0.78 if not is_boss else 0.92
	_play_animation("Front Kick" if _pending_kick else "Cross Punch", 0.07)
	get_tree().create_timer(_melee_windup).timeout.connect(_resolve_melee_attack)

func _resolve_melee_attack() -> void:
	if _dead or not is_instance_valid(target) or target.health <= 0:
		return
	var delta_pos: Vector3 = target.global_position - global_position
	delta_pos.y = 0.0
	if delta_pos.length() > 2.9:
		return
	var forward := -global_transform.basis.z.normalized()
	if delta_pos.length_squared() > 0.001 and forward.dot(delta_pos.normalized()) < 0.08:
		return
	var damage := melee_damage + (13 if _pending_kick else 0)
	if is_boss:
		damage = melee_damage + (15 if _pending_kick else 7) + (8 if health < maximum_health * 0.38 else 0)
	target.take_damage(damage, global_position)

func _muzzle_position() -> Vector3:
	return global_position + Vector3.UP * (1.36 if is_boss else 1.25) + global_transform.basis.x * 0.18 - global_transform.basis.z * 0.55

func _spawn_tracer(start: Vector3, finish: Vector3) -> void:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.30, 0.11, 0.70)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.2, 0.06)
	material.emission_energy_multiplier = 1.8
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	mesh.surface_add_vertex(to_local(start))
	mesh.surface_add_vertex(to_local(finish))
	mesh.surface_end()
	var tracer := MeshInstance3D.new()
	tracer.name = "Raider_Bullet_Tracer"
	tracer.mesh = mesh
	add_child(tracer)
	get_tree().create_timer(0.08).timeout.connect(func(): if is_instance_valid(tracer): tracer.queue_free())

func apply_knockback(impulse: Vector3) -> void:
	velocity += impulse
	_stagger_timer = 0.36 if not is_boss else 0.24
	_dodge_timer = minf(_dodge_timer, 0.35)

func take_damage(amount: int, attacker_position: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0 or health <= 0 or _dead:
		return
	health = maxi(0, health - amount)
	if health <= 0:
		_dead = true
		_play_animation("Hit React", 0.05)
		set_physics_process(false)
		get_tree().create_timer(0.22).timeout.connect(func(): if is_instance_valid(self): queue_free())
		return
	if attacker_position != Vector3.ZERO:
		var knock_dir := global_position - attacker_position
		knock_dir.y = 0.0
		if knock_dir.length_squared() > 0.001:
			velocity += knock_dir.normalized() * (2.5 if not is_boss else 1.6)
	_stagger_timer = 0.29
	_play_animation("Hit React", 0.04)