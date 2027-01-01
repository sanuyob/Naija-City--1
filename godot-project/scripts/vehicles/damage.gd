extends RefCounted
class_name VehicleDamage
## What a knock breaks, decided by where on the vehicle it lands and how hard:
## glass cracks and then goes, lamps die, bumpers and doors give way, panels
## dent, tyres burst, and the engine and suspension wear.

const DEBRIS_LIMIT := 10
static var _debris: Array = []
static var _cracked: StandardMaterial3D

var car: FleetVehicle
var engine := 1.0
var suspension := 1.0
var rotor := 1.0
## -1 to 1: how hard a damaged wheel pulls the steering to one side.
var pull := 0.0
var burst: PackedStringArray = []
var broken: PackedStringArray = []
var _hits := {}
var _dented := {}

func _init(owner: FleetVehicle) -> void:
	car = owner

## at: the point of contact in the vehicle's own space. force: the change of
## speed it caused, in metres a second.
func strike(at: Vector3, force: float) -> void:
	if force < 2.5 or car.parts.is_empty():
		return
	var half: Vector3 = car.size * 0.5
	if at.z < -half.z * 0.45:
		engine = maxf(0.0, engine - (force - 2.5) * 0.035)
	if at.y < car.size.y * 0.35:
		suspension = maxf(0.3, suspension - (force - 2.5) * 0.02)
	if at.y > car.size.y * 0.7 and car.parts.has("Rotor"):
		rotor = maxf(0.0, rotor - (force - 2.5) * 0.08)
	_dent(at, force)
	var reach := 0.7 + force * 0.09
	for name: String in car.parts.keys():
		var part: Node3D = car.parts[name]
		if not is_instance_valid(part):
			continue
		var near := _distance(part, at)
		if near > reach:
			continue
		if name.begins_with("Glass_"):
			_glass(name, part, force)
		elif name.begins_with("Light_") and force > 3.5:
			_break(name, part, false)
		elif name.begins_with("Mirror_") and force > 3.5:
			_break(name, part, true)
		elif name.begins_with("Bumper_"):
			_hits[name] = _hits.get(name, 0.0) + force
			if _hits[name] > 11.0:
				_break(name, part, true)
			else:
				part.rotation.z = clampf(part.rotation.z + 0.04 * signf(at.x + 0.01), -0.2, 0.2)
		elif name.begins_with("Door_"):
			_hits[name] = _hits.get(name, 0.0) + force
			part.position.x -= signf(at.x) * minf(force * 0.006, 0.05)
			if _hits[name] > 14.0:
				part.rotation.y = signf(at.x) * 0.3
		elif name.begins_with("Wheel_") and force > 7.0 and name not in burst:
			burst.append(name)
			pull = clampf(pull + (0.14 if at.x > 0.0 else -0.14), -0.3, 0.3)
			car.burst_tyre(name)

## From the point to the nearest part of the thing, roughly.
func _distance(part: Node3D, at: Vector3) -> float:
	var mesh := part as MeshInstance3D
	var place := car.global_transform.affine_inverse() * part.global_transform
	if mesh == null or mesh.mesh == null:
		return place.origin.distance_to(at)
	var box := place * mesh.mesh.get_aabb()
	return at.distance_to(at.clamp(box.position, box.end))

func _glass(name: String, part: Node3D, force: float) -> void:
	_hits[name] = _hits.get(name, 0.0) + force
	if _hits[name] > 9.0:
		_break(name, part, false)
		_shards(part)
		return
	if _cracked == null:
		_cracked = StandardMaterial3D.new()
		_cracked.albedo_color = Color(0.75, 0.82, 0.86, 0.75)
		_cracked.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cracked.roughness = 0.9
		var cells := FastNoiseLite.new()
		cells.noise_type = FastNoiseLite.TYPE_CELLULAR
		cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		cells.frequency = 0.08
		var texture := NoiseTexture2D.new()
		texture.width = 128
		texture.height = 128
		texture.noise = cells
		_cracked.albedo_texture = texture
		_cracked.uv1_triplanar = true
		_cracked.uv1_scale = Vector3.ONE * 1.6
	(part as MeshInstance3D).material_override = _cracked

func _break(name: String, part: Node3D, thrown: bool) -> void:
	if name in broken:
		return
	broken.append(name)
	if thrown and part is MeshInstance3D:
		_throw((part as MeshInstance3D).mesh, part.global_transform)
	part.visible = false

## Loose pieces lie about for a while; never more than a few at once.
func _throw(mesh: Mesh, where: Transform3D, size := Vector3.ZERO) -> void:
	_debris = _debris.filter(func(d): return is_instance_valid(d))
	while _debris.size() >= DEBRIS_LIMIT:
		_debris.pop_front().queue_free()
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = Projectile.WORLD
	body.mass = 8.0
	var box := BoxShape3D.new()
	var bounds := mesh.get_aabb()
	box.size = (bounds.size if size == Vector3.ZERO else size).max(Vector3.ONE * 0.05)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = bounds.get_center()
	body.add_child(shape)
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	body.add_child(shown)
	car.get_parent().add_child(body)
	body.global_transform = where
	body.linear_velocity = car.linear_velocity * 0.6 + Vector3(randf_range(-2, 2), 2.5, randf_range(-2, 2))
	body.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	_debris.append(body)
	body.get_tree().create_timer(8.0).timeout.connect(func():
		if is_instance_valid(body):
			body.queue_free())

func _shards(part: Node3D) -> void:
	var box := (part as MeshInstance3D).mesh.get_aabb()
	var burst_of := CPUParticles3D.new()
	burst_of.one_shot = true
	burst_of.explosiveness = 0.95
	burst_of.amount = 24
	burst_of.lifetime = 0.8
	burst_of.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	burst_of.emission_box_extents = box.size * 0.5
	burst_of.direction = Vector3.UP
	burst_of.spread = 80.0
	burst_of.initial_velocity_min = 1.0
	burst_of.initial_velocity_max = 3.0
	var chip := BoxMesh.new()
	chip.size = Vector3(0.05, 0.05, 0.008)
	chip.material = part.get_parent().get_meta("glass_look", null)
	burst_of.mesh = chip
	car.add_child(burst_of)
	burst_of.global_position = part.global_transform * box.get_center()
	burst_of.finished.connect(burst_of.queue_free)
	burst_of.emitting = true

## Pushes the bodywork in around the point of contact.
func _dent(at: Vector3, force: float) -> void:
	var body := car.parts.get("Body") as MeshInstance3D
	if body == null:
		return
	var into_part := body.global_transform.affine_inverse() * car.global_transform
	var point := into_part * at
	var inward := (into_part * Vector3(0, car.size.y * 0.5, 0) - point).normalized()
	var radius := 0.55 + force * 0.04
	var depth := minf((force - 2.5) * 0.022, 0.22)
	if not _dented.has(body):
		# This vehicle's own copy, so that others of the model stay whole.
		body.mesh = body.mesh.duplicate()
		_dented[body] = 0.0
	if _dented[body] > 1.2:
		return
	_dented[body] += depth
	var old := body.mesh as ArrayMesh
	var made := ArrayMesh.new()
	for surface in old.get_surface_count():
		var arrays := old.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in vertices.size():
			var away := vertices[i].distance_to(point)
			if away < radius:
				vertices[i] += inward * depth * (1.0 - away / radius)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		made.surface_set_material(surface, old.surface_get_material(surface))
	body.mesh = made
