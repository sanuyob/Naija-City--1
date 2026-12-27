extends Node3D
class_name Projectile
## A bullet that really travels: it moves each physics tick and ray-tests the
## segment it covered, so it cannot tunnel through walls or people.

const WORLD := 1
const PLAYER := 2
const ENEMY := 4
const CAR := 8

signal struck(target: Node, point: Vector3)
## A raider was really hurt. region is "head" or "body".
signal wounded(target: Node, region: String, amount: int, killed: bool)

var velocity := Vector3.ZERO
var damage := 25
## Damage when the head region is what was hit.
var head_damage := 25
var mask := WORLD
var shooter: CollisionObject3D
var colour := Color(1.0, 0.75, 0.25)
var source_position := Vector3.ZERO
var travelled := 0.0
var maximum_range := 140.0

var _streak: Node3D
var _age := 0.0
## Raiders whose capsule this bullet crossed without touching them.
var _passed: Array[RID] = []
var _spent := false

static var _materials: Dictionary = {}

static func fire(parent: Node, from: Vector3, direction: Vector3, speed: float, hit_damage: int, hit_mask: int, owner_body: CollisionObject3D, tint: Color) -> Projectile:
	var bullet := Projectile.new()
	bullet.velocity = direction.normalized() * speed
	bullet.damage = hit_damage
	bullet.head_damage = hit_damage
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
	if _spent:
		return
	_age += delta
	var from := global_position
	var to := from + velocity * delta
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	var skip := _passed.duplicate()
	if is_instance_valid(shooter):
		skip.append(shooter.get_rid())
	query.exclude = skip
	var hit := space.intersect_ray(query)
	while not hit.is_empty() and hit.collider is RaiderAI:
		var raider := hit.collider as RaiderAI
		var part := _find_part(raider, hit.position)
		if not part.is_empty():
			_wound(raider, part)
			return
		# Through the capsule and past the body: carry on to whatever is behind.
		_passed.append(raider.get_rid())
		skip.append(raider.get_rid())
		query.exclude = skip
		hit = space.intersect_ray(query)
	if not hit.is_empty():
		var body: Node = hit.collider
		var alive_target := body.has_method("take_damage") and not body is UrbanCoupe
		if body is UrbanCoupe:
			(body as UrbanCoupe).apply_vehicle_damage(damage * 0.12)
		elif alive_target:
			body.call("take_damage", damage, source_position, hit.position)
		_end_at(hit.position, hit.normal, alive_target)
		struck.emit(body, hit.position)
		return
	global_position = to
	travelled += from.distance_to(to)
	# The trail never extends back past the muzzle.
	_streak.scale.z = clampf(travelled / 3.2, 0.12, 1.0)
	if travelled > maximum_range or _age > 4.0:
		queue_free()

## Follows the bullet's line through a raider's capsule, stopping at any wall.
func _find_part(raider: RaiderAI, entry: Vector3) -> Dictionary:
	var direction := velocity.normalized()
	var part := HitRegions.test(raider.visual, entry - direction * 0.05, entry + direction * 1.3)
	if part.is_empty():
		return {}
	var wall := PhysicsRayQueryParameters3D.create(entry - direction * 0.05, part.point, Projectile.WORLD | Projectile.CAR)
	return part if get_world_3d().direct_space_state.intersect_ray(wall).is_empty() else {}

func _wound(raider: RaiderAI, part: Dictionary) -> void:
	var region: String = part.region
	var point: Vector3 = part.point
	var amount := raider.take_damage(head_damage if region == "head" else damage, source_position, point)
	_end_at(point, -velocity.normalized(), amount > 0)
	struck.emit(raider, point)
	if amount > 0:
		wounded.emit(raider, region, amount, raider.health <= 0)

func _end_at(point: Vector3, normal: Vector3, is_body: bool) -> void:
	_spent = true
	Effects.impact(get_parent(), point, normal, is_body)
	queue_free()
