extends CharacterBody3D
class_name RaiderAI

@export var is_boss: bool = false
@export var maximum_health: int = 95
@export var move_speed: float = 3.1
@export var attack_range: float = 20.0
@export var attack_damage: int = 7
@export var attack_cooldown: float = 1.7

var health: int
var target: Node3D
var _attack_timer: float = 0.8
var _phase: float = 0.0
var _visual: Node3D

func _ready() -> void:
	add_to_group("enemies")
	health = maximum_health
	_phase = randf() * TAU
	var shape := CapsuleShape3D.new()
	shape.radius = 0.48 if is_boss else 0.38
	shape.height = 2.75 if is_boss else 2.0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = shape.height * 0.5
	add_child(collision)
	_build_character()

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.76) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

func _add_mesh(mesh_resource: Mesh, mesh_name: String, pos: Vector3, material: Material, scale_value: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = mesh_resource
	instance.position = pos
	instance.scale = scale_value
	instance.material_override = material
	add_child(instance)
	return instance

func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

func _capsule(radius: float, height: float) -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	return mesh

func _sphere(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	return mesh

func _build_character() -> void:
	_visual = Node3D.new()
	_visual.name = "Boss_Armor_Model" if is_boss else "Raider_Armor_Model"
	add_child(_visual)
	var uniform := _mat(Color(0.13, 0.09, 0.085) if is_boss else Color(0.38, 0.12, 0.07))
	var armour := _mat(Color(0.075, 0.065, 0.07) if is_boss else Color(0.18, 0.12, 0.095), 0.16)
	var trim := _mat(Color(0.45, 0.15, 0.07) if is_boss else Color(0.62, 0.25, 0.08))
	var skin := _mat(Color(0.33, 0.21, 0.15))
	var visor := _mat(Color(0.12, 0.25, 0.27), 0.35, 0.24)
	var body_scale := 1.32 if is_boss else 1.0
	_add_mesh(_capsule(0.34, 0.85), "Armored_Torso", Vector3(0, 1.16, 0), uniform, Vector3(body_scale, body_scale, body_scale))
	_add_mesh(_box(Vector3(0.69, 0.72, 0.24) * body_scale), "Plate_Carrier", Vector3(0, 1.18, -0.18), armour)
	_add_mesh(_box(Vector3(0.56, 0.56, 0.24)), "Back_Pack", Vector3(0, 1.2, 0.26), armour)
	for side in [-1, 1]:
		_add_mesh(_capsule(0.15, 0.68), "Leg_%d" % side, Vector3(side * 0.2, 0.48, 0), uniform)
		_add_mesh(_box(Vector3(0.32, 0.2, 0.44)), "Boot_%d" % side, Vector3(side * 0.2, 0.13, -0.1), armour)
		_add_mesh(_capsule(0.13, 0.62), "Arm_%d" % side, Vector3(side * 0.48 * body_scale, 1.15, -0.02), uniform)
		_add_mesh(_sphere(0.18), "Shoulder_%d" % side, Vector3(side * 0.49 * body_scale, 1.49, 0), armour, Vector3(1.2, 0.78, 1.0))
	_add_mesh(_sphere(0.2), "Head", Vector3(0, 1.82 * body_scale, 0), skin, Vector3(0.92, 1.1, 0.9))
	_add_mesh(_sphere(0.235), "Helmet", Vector3(0, 1.98 * body_scale, 0), armour, Vector3(1.12, 0.72, 1.0))
	_add_mesh(_box(Vector3(0.44, 0.1, 0.05)), "Visor", Vector3(0, 1.86 * body_scale, -0.17), visor)
	_add_mesh(_box(Vector3(0.2, 0.14, 0.7)), "Rifle", Vector3(0.35, 1.15, -0.46), _mat(Color(0.055, 0.06, 0.065), 0.65))
	_add_mesh(_box(Vector3(0.2, 0.2, 0.03)), "Chest_Insignia", Vector3(0, 1.42, -0.32), trim)
	if is_boss:
		_add_mesh(_box(Vector3(0.8, 0.14, 0.25)), "Warlord_Shoulder_Crest", Vector3(0, 1.6, -0.02), trim)
		var tag := Label3D.new()
		tag.text = "WARLORD"
		tag.position = Vector3(0, 3.0, 0)
		tag.font_size = 34
		tag.pixel_size = 0.0045
		tag.modulate = Color(1.0, 0.52, 0.38)
		tag.outline_size = 6
		_visual.add_child(tag)

func _physics_process(delta: float) -> void:
	_attack_timer -= delta
	if not is_instance_valid(target):
		velocity = Vector3.ZERO
		return
	var offset := target.global_position - global_position
	offset.y = 0.0
	var distance := offset.length()
	if distance > 0.12:
		var direction := offset.normalized()
		look_at(global_position + direction, Vector3.UP)
		if distance > 9.0:
			velocity.x = direction.x * move_speed
			velocity.z = direction.z * move_speed
		else:
			velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = -0.2
	move_and_slide()
	if distance <= attack_range and _attack_timer <= 0.0:
		_attack_timer = attack_cooldown
		if _has_line_of_sight():
			target.take_damage(attack_damage)

func _has_line_of_sight() -> bool:
	if not is_instance_valid(target):
		return false
	var start := global_position + Vector3.UP * (2.1 if is_boss else 1.6)
	var finish: Vector3 = target.global_position + Vector3.UP * 1.1
	var query := PhysicsRayQueryParameters3D.create(start, finish)
	query.exclude = [get_rid()]
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	return result.is_empty() or result.get("collider") == target

func take_damage(amount: int) -> void:
	if amount <= 0 or health <= 0:
		return
	health = maxi(0, health - amount)
	if health <= 0:
		queue_free()