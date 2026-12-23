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
var _melee_timer: float = 0.4
var _phase: float = 0.0
var _stagger_timer: float = 0.0
var _dodge_timer: float = 2.0
var _dodge_direction: float = 1.0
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
	_melee_timer = maxf(0.0, _melee_timer - delta)
	_dodge_timer -= delta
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
	if _dodge_timer <= 0.0 and distance < 17.0 and distance > 4.0:
		_dodge_timer = randf_range(3.2, 5.6)
		_dodge_direction = -1.0 if randf() < 0.5 else 1.0
		velocity += Vector3(-direction.z, 0.0, direction.x) * _dodge_direction * (3.8 if is_boss else 4.6)
	if _stagger_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 3.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 3.0 * delta)
	else:
		var strafe := Vector3(-direction.z, 0.0, direction.x) * sin(_phase + Time.get_ticks_msec() * 0.0012) * 0.68
		var desired := Vector3.ZERO
		if distance > 14.0:
			desired = direction
		elif distance > 5.6:
			desired = strafe - direction * 0.10
		else:
			desired = -direction * 0.85 + strafe * 0.55
		if desired.length_squared() > 0.01:
			desired = desired.normalized()
		velocity.x = move_toward(velocity.x, desired.x * move_speed, 10.0 * delta)
		velocity.z = move_toward(velocity.z, desired.z * move_speed, 10.0 * delta)
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = -0.2
	move_and_slide()
	if distance <= 2.15:
		_try_melee()
	elif distance <= attack_range and _shot_timer <= 0.0:
		_shoot_at_player()
	if _stagger_timer > 0.0:
		return
	if distance <= 2.15:
		# Preserve the currently playing punch / kick clip until its strike finishes.
		if _melee_timer <= 0.0 or _last_animation not in ["Cross Punch", "Front Kick"]:
			_play_animation("Combat Idle")
	elif distance > 14.0:
		_play_animation("Sprint" if distance > 21.0 else "Run")
	elif distance > 5.6:
		_play_animation("Combat Idle")
	else:
		_play_animation("Run", 0.1)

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

func _shoot_at_player() -> void:
	_shot_timer = attack_cooldown if attack_cooldown > 0.1 else 1.7
	_muzzle_light.visible = true
	_flash_timer = 0.05
	var start := _muzzle_position()
	var finish: Vector3 = target.global_position + Vector3.UP * 1.12
	var query := PhysicsRayQueryParameters3D.create(start, finish)
	query.exclude = [get_rid()]
	query.collision_mask = 0xFFFFFFFF
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	var end_point: Vector3 = result.get("position", finish)
	_spawn_tracer(start, end_point)
	if not result.is_empty() and result.get("collider") == target:
		target.take_damage(attack_damage)

func _try_melee() -> void:
	if _melee_timer > 0.0:
		return
	_melee_timer = 1.05 if not is_boss else 1.25
	var kick := randf() < 0.48
	_play_animation("Front Kick" if kick else "Cross Punch", 0.08)
	if is_instance_valid(target):
		target.take_damage((melee_damage + (5 if kick else 0)) if not is_boss else melee_damage + 7 + (6 if kick else 0))

func apply_knockback(impulse: Vector3) -> void:
	velocity += impulse
	_stagger_timer = 0.32 if not is_boss else 0.22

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
			velocity += knock_dir.normalized() * 2.0
	_stagger_timer = 0.26
	_play_animation("Hit React", 0.04)