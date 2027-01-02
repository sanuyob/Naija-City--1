extends Node3D
class_name Lift
## A working lift: a car that carries whoever stands in it, a sliding door at
## every floor that opens only when the car is there, and a floor readout.

signal arrived(floor_index: int)

const SPEED := 3.0

## shaft: x and z of the car. floors: heights of the floor tops.
var shaft := AABB()
var floors: Array = []
var at_floor := 0
var target := 0
## Chosen inside the car, before GO.
var chosen := 0
var car: AnimatableBody3D
var doors: Array = []
var _wait := 0.0
var _readouts: Array = []

func _ready() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.55, 0.57, 0.6)
	steel.metallic = 0.6
	steel.roughness = 0.35
	var w := shaft.size.x - 0.12
	var d := shaft.size.z - 0.14
	car = AnimatableBody3D.new()
	car.sync_to_physics = false
	car.position = Vector3(shaft.position.x + shaft.size.x * 0.5, floors[0], shaft.position.z + 0.04 + d * 0.5)
	add_child(car)
	for part: Array in [[Vector3(0, -0.08, 0), Vector3(w, 0.16, d)], [Vector3(0, 2.75, 0), Vector3(w, 0.1, d)],
			[Vector3(0, 1.35, -d * 0.5), Vector3(w, 2.7, 0.06)], [Vector3(-w * 0.5, 1.35, 0), Vector3(0.06, 2.7, d)], [Vector3(w * 0.5, 1.35, 0), Vector3(0.06, 2.7, d)]]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.mesh.size = part[1]
		mesh.material_override = steel
		mesh.position = part[0]
		car.add_child(mesh)
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = part[1]
		shape.position = part[0]
		car.add_child(shape)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.4, 0)
	lamp.omni_range = 3.0
	car.add_child(lamp)
	_readout(car, Vector3(0, 2.3, -d * 0.5 + 0.06), 0.0)
	for i in floors.size():
		var door := SlidingDoor.new()
		door.width = w
		door.height = 2.35
		door.position = Vector3(car.position.x, floors[i], shaft.end.z)
		add_child(door)
		doors.append(door)
		_readout(self, Vector3(car.position.x, floors[i] + 2.55, shaft.end.z + 0.08), 0.0)
	_show()

func _readout(parent: Node3D, at: Vector3, yaw: float) -> void:
	var label := Label3D.new()
	label.position = at
	label.rotation.y = yaw
	label.font_size = 56
	label.modulate = Color(1.0, 0.75, 0.2)
	parent.add_child(label)
	_readouts.append(label)

static func floor_name(i: int) -> String:
	return "G" if i == 0 else str(i)

func _show() -> void:
	var arrow := "" if target == at_floor else (" ▲" if target > at_floor else " ▼")
	var near := 0
	for i in floors.size():
		if absf(floors[i] - car.position.y) < absf(floors[near] - car.position.y):
			near = i
	for label: Label3D in _readouts:
		label.text = floor_name(near) + arrow
	if target == at_floor and chosen != at_floor:
		_readouts[0].text = "%s → %s" % [floor_name(at_floor), floor_name(chosen)]

func moving() -> bool:
	return target != at_floor

## Is this point standing in the car.
func holds(point: Vector3) -> bool:
	var local := point - car.position
	return absf(local.x) < shaft.size.x * 0.5 and absf(local.z) < shaft.size.z * 0.5 and local.y > -0.3 and local.y < 2.5

## The floor this point is on.
func floor_of(point: Vector3) -> int:
	var found := 0
	for i in floors.size():
		if point.y > floors[i] - 1.0:
			found = i
	return found

## Is the player standing in the car.
func player_aboard() -> bool:
	var player := get_tree().get_first_node_in_group("player") as UrbanPlayer
	return player != null and holds(player.global_position)

## Set the car where somebody already riding it has got to.
func place(level: int, height: float) -> void:
	at_floor = level
	target = level
	chosen = level
	car.position.y = height

func call_to(index: int) -> void:
	index = clampi(index, 0, floors.size() - 1)
	chosen = index
	if index == at_floor and not moving():
		doors[index].wanted = true
		return
	target = index
	_wait = 0.7
	_show()

func choose(by: int) -> void:
	chosen = clampi(chosen + by, 0, floors.size() - 1)
	_show()

func go() -> void:
	call_to(chosen)

func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as UrbanPlayer
	for i in doors.size():
		var near: bool = player != null and player.global_position.distance_to(doors[i].global_position) < 2.0
		var door: SlidingDoor = doors[i]
		if moving() or i != at_floor:
			door.wanted = false
		door.step(delta, near)
	if not moving():
		return
	# Nothing moves until the door has shut.
	if doors[at_floor].open_amount > 0.0:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var was := car.position.y
	car.position.y = move_toward(was, floors[target], SPEED * delta)
	# A rider goes exactly with the car.
	if player != null and holds(player.global_position - Vector3.UP * (car.position.y - was)):
		player.global_position.y = car.position.y + 0.01
		player.velocity.y = 0.0
		player.reset_fall()
	_show()
	if is_equal_approx(car.position.y, floors[target]):
		at_floor = target
		chosen = target
		doors[at_floor].wanted = true
		_show()
		arrived.emit(at_floor)
