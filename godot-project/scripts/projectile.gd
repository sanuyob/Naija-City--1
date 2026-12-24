extends Node3D
class_name Projectile
## A bullet that really travels: it moves each physics tick and ray-tests the
## segment it covered, so it cannot tunnel through walls or people.

const WORLD := 1
const PLAYER := 2
const ENEMY := 4
const CAR := 8

signal struck(target: Node, point: Vector3)

var velocity := Vector3.ZERO
var damage := 25
var mask := WORLD
var shooter: CollisionObject3D
var colour := Color(1.0, 0.75, 0.25)
var source_position := Vector3.ZERO
var travelled := 0.0
var maximum_range := 140.0

var _streak: Node3D
var _age := 0.0

static var _materials: Dictionary = {}

static func fire(parent: Node, from: Vector3, direction: Vector3, speed: float, hit_damage: int, hit_mask: int, owner_body: CollisionObject3D, tint: Color) -> Projectile:
	var bullet := Projectile.new()
	bullet.velocity = direction.normalized() * speed
	bullet.damage = hit_damage
	bullet.mask = hit_mask
	bullet.shooter = owner_body
	bullet.colour = tint
	bullet.source_position = owner_body.global_position
	parent.add_child(bullet)
	bullet.global_position = from
	bullet._orient()
	return bullet

static func glow_material(tint: Color, alpha: float) -> StandardMaterial3D:
	var key := tint.to_html() + str(alpha)
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
		_materials[key] = material
	return _materials[key]

func _ready() -> void:
	add_to_group("projectiles")
	_streak = Node3D.new()
	add_child(_streak)
	_segment(0.045, 0.55, -0.27, Color(1.0, 0.97, 0.85), 1.0)
	_segment(0.085, 0.75, -0.35, colour, 0.75)
	_segment(0.04, 2.6, -1.9, colour, 0.35)

func _segment(radius: float, length: float, offset: float, tint: Color, alpha: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 0.4
	mesh.height = length
	mesh.radial_segments = 6
	mesh.rings = 1
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = glow_material(tint, alpha)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.rotation.x = -PI * 0.5
	instance.position.z = -offset
	_streak.add_child(instance)

func _orient() -> void:
	var direction := velocity.normalized()
	var up := Vector3.UP if absf(direction.y) < 0.98 else Vector3.RIGHT
	look_at(global_position + direction, up)

func _physics_process(delta: float) -> void:
	_age += delta
	var from := global_position
	var to := from + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	if is_instance_valid(shooter):
		query.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var body: Node = hit.collider
		var alive_target := body.has_method("take_damage") and not body is UrbanCoupe
		if body is UrbanCoupe:
			(body as UrbanCoupe).apply_vehicle_damage(damage * 0.12)
		elif alive_target:
			body.call("take_damage", damage, source_position, hit.position)
		struck.emit(body, hit.position)
		Effects.impact(get_parent(), hit.position, hit.normal, alive_target)
		queue_free()
		return
	global_position = to
	travelled += from.distance_to(to)
	# The trail never extends back past the muzzle.
	_streak.scale.z = clampf(travelled / 3.2, 0.12, 1.0)
	if travelled > maximum_range or _age > 4.0:
		queue_free()
