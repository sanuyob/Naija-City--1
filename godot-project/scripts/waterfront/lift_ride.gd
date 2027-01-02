extends RefCounted
class_name LiftRide
## One journey by lift for somebody who is not the player: walk to the doors,
## call the car, step in, ride, step out. Far from the player no lift is built,
## and the journey just takes as long as it would have.

## How long to stand at a lift that never comes before giving up.
const PATIENCE := 25.0

var district: Node
var record: Dictionary
var body: Node3D
var from_level := 0
var to_level := 0
## "approach", "board", "enter", "ride", "leave", "done".
var phase := "approach"
var failed := false
## What the body is doing this step, for its animation.
var velocity := Vector3.ZERO
var _route := PackedVector3Array()
var _index := 0
var _waited := 0.0
var _lift_id := 0

func _init(of_district: Node, building: Dictionary, who: Node3D, from: int, to: int, route: PackedVector3Array) -> void:
	district = of_district
	record = building
	body = who
	from_level = from
	to_level = to
	_route = route
	_route.append(front(from))

## In front of the doors on a floor.
func front(level: int) -> Vector3:
	var shaft: AABB = record.lifts[0]
	return Vector3(shaft.position.x + shaft.size.x * 0.5, record.floors[level], shaft.end.z + 0.7)

func car_spot(level: int) -> Vector3:
	var shaft: AABB = record.lifts[0]
	return Vector3(shaft.position.x + shaft.size.x * 0.5, float(record.floors[level]) + 0.02, shaft.position.z + 0.04 + (shaft.size.z - 0.14) * 0.5)

static func level_of(building: Dictionary, height: float) -> int:
	var found := 0
	for i in building.floors.size():
		if height > float(building.floors[i]) - 1.0:
			found = i
	return found

func aboard() -> bool:
	return phase == "ride"

## Carries on for `delta` seconds; true once it is over.
func tick(delta: float, speed: float) -> bool:
	velocity = Vector3.ZERO
	var lift: Lift = district.lift_of(record.name)
	if lift != null and lift.get_instance_id() != _lift_id:
		_lift_id = lift.get_instance_id()
		# Just built, with someone already half way: the car is where they are.
		if phase == "ride":
			lift.place(level_of(record, body.global_position.y), body.global_position.y)
	match phase:
		"approach":
			if _walk(delta, speed):
				phase = "board"
				_waited = 0.0
		"board":
			_waited += delta
			if lift == null:
				if _waited > 2.0:
					phase = "enter"
					_aim(car_spot(from_level))
			elif _waited > PATIENCE:
				failed = true
				phase = "done"
			elif not lift.moving() and not lift.player_aboard():
				if lift.at_floor != from_level or not lift.doors[from_level].wanted:
					lift.call_to(from_level)
				elif lift.doors[from_level].open_amount > 0.8:
					phase = "enter"
					_aim(car_spot(from_level))
		"enter":
			if lift != null and not lift.moving() and lift.at_floor == from_level:
				lift.doors[from_level].hold()
			if _walk(delta, speed):
				phase = "ride"
				_waited = 0.0
		"ride":
			_waited += delta
			if lift == null:
				var height := absf(float(record.floors[to_level]) - float(record.floors[from_level]))
				if _waited > height / Lift.SPEED + 1.5:
					body.global_position = car_spot(to_level)
					phase = "leave"
					_aim(front(to_level))
			else:
				body.global_position.y = lift.car.position.y + 0.02
				if not lift.moving():
					if lift.at_floor != to_level:
						if not lift.player_aboard() or _waited > 4.0:
							lift.call_to(to_level)
					elif lift.doors[to_level].open_amount > 0.8:
						phase = "leave"
						_aim(front(to_level))
					else:
						lift.doors[to_level].hold()
		"leave":
			if lift != null and not lift.moving() and lift.at_floor == to_level:
				lift.doors[to_level].hold()
			if _walk(delta, speed):
				phase = "done"
	return phase == "done"

func _aim(point: Vector3) -> void:
	_route = PackedVector3Array([point])
	_index = 0

func _walk(delta: float, speed: float) -> bool:
	var left := speed * delta
	while left > 0.0 and _index < _route.size():
		var offset := _route[_index] - body.global_position
		var distance := offset.length()
		if distance > 0.02:
			velocity = offset / distance * speed
		if distance <= left:
			body.global_position = _route[_index]
			left -= distance
			_index += 1
		else:
			body.global_position += offset / distance * left
			left = 0.0
	return _index >= _route.size()
