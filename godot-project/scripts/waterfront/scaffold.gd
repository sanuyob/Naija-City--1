extends RefCounted
class_name Scaffold
## Builders' staging against a wall: decks set back one behind another, each a
## standing climb above the last, up to a roof. Steel tube and planks.

const DEPTH := 1.7
const WIDTH := 3.0
## The boards along a deck's edge, which hands take hold of.
const FASCIA := 0.5
## The highest a single climb goes.
const STEP := 2.3

## at: the middle of the wall's foot, on the ground, the wall facing +Z.
## rise: from there up to the roof.
static func build(at: Vector3, rise: float) -> Node3D:
	var root := Node3D.new()
	root.position = at
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.45, 0.47, 0.5)
	steel.metallic = 0.7
	steel.roughness = 0.45
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.38, 0.2)
	wood.roughness = 0.9
	var steps := ceili(rise / STEP)
	var each := rise / steps
	for level in range(1, steps):
		var top := each * level
		# The lowest deck stands furthest out.
		var back := DEPTH * (steps - 1 - level)
		var middle := back + DEPTH * 0.5
		_block(root, Vector3(0, top - 0.06, middle), Vector3(WIDTH, 0.12, DEPTH), wood)
		_block(root, Vector3(0, top - FASCIA * 0.5, back + DEPTH - 0.04), Vector3(WIDTH, FASCIA, 0.08), wood)
		for x: float in [-WIDTH * 0.5 + 0.06, WIDTH * 0.5 - 0.06]:
			for z: float in [back + 0.06, back + DEPTH - 0.06]:
				_tube(root, Vector3(x, 0, z), Vector3(x, top - 0.1, z), steel)
			_tube(root, Vector3(x, 0.2, back + 0.06), Vector3(x, top - 0.2, back + DEPTH - 0.06), steel)
	return root

## A board: seen and stood on.
static func _block(root: Node3D, at: Vector3, size: Vector3, look: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = look
	mesh.position = at
	root.add_child(mesh)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	root.add_child(body)

## A pole, too thin to matter to a body, so only drawn.
static func _tube(root: Node3D, from: Vector3, to: Vector3, look: Material) -> void:
	var mesh := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.035
	tube.bottom_radius = 0.035
	tube.height = from.distance_to(to)
	tube.radial_segments = 6
	tube.rings = 1
	mesh.mesh = tube
	mesh.material_override = look
	var up := (to - from).normalized()
	mesh.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), (from + to) * 0.5)
	root.add_child(mesh)
