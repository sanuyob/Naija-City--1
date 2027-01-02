extends Node3D
class_name SlidingDoor
## Two leaves that part when used, carry their collision with them, and close
## again once nobody is in the way.

var width := 1.7
var height := 2.45
var open_amount := 0.0
var wanted := false
var _leaves: Array = []
var _idle := 0.0

func _ready() -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.18, 0.32, 0.38)
	glass.metallic = 0.4
	glass.roughness = 0.25
	for side: float in [-1.0, 1.0]:
		var leaf := AnimatableBody3D.new()
		var size := Vector3(width * 0.5, height, 0.08)
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.mesh.size = size
		mesh.material_override = glass
		var handle := MeshInstance3D.new()
		handle.mesh = BoxMesh.new()
		handle.mesh.size = Vector3(0.05, 0.5, 0.16)
		handle.position = Vector3(-side * (width * 0.25 - 0.12), -0.1, 0)
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = size
		leaf.add_child(mesh)
		leaf.add_child(handle)
		leaf.add_child(shape)
		leaf.position = Vector3(side * width * 0.25, height * 0.5, 0)
		leaf.set_meta("side", side)
		add_child(leaf)
		_leaves.append(leaf)

## Kept open for someone going through.
func hold() -> void:
	wanted = true
	_idle = 0.0

func use() -> void:
	wanted = not wanted
	_idle = 0.0

func step(delta: float, near: bool) -> void:
	if wanted:
		_idle = 0.0 if near else _idle + delta
		if _idle > 2.0:
			wanted = false
	var target := 1.0 if wanted else 0.0
	if open_amount == target:
		return
	open_amount = move_toward(open_amount, target, delta * 2.2)
	for leaf: AnimatableBody3D in _leaves:
		var side: float = leaf.get_meta("side")
		leaf.position.x = side * (width * 0.25 + open_amount * width * 0.5)
