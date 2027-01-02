extends RefCounted
class_name OfficeDay
## An office worker's time at work: in at the door, up in the lift, to a desk,
## sit and work, take a call, have a word, and down again at the end.

## Buildings with lifts near where people live their day.
const WORKPLACES := ["BLD_Block_003", "BLD_Block_013", "BLD_Block_023"]
## At the desk: what, the clip, and for how long.
const AT_DESK := [["work", "sit", 22.0], ["phone", "phone", 7.0], ["work", "sit", 18.0], ["talk", "talk", 7.0], ["work", "sit", 14.0]]

var person: Civilian
var district: Node
var record: Dictionary
var level := 1
var desk := Vector3.INF
## "", "in", "up", "to_desk", "work", "down", "out".
var phase := ""
var ride: LiftRide
var _route := PackedVector3Array()
var _index := 0
var _item := 0
var _left := 0.0
var _scared := 0.0

func _init(who: Civilian, of_district: Node, building: Dictionary, on_level: int) -> void:
	person = who
	district = of_district
	record = building
	level = clampi(on_level, 1, record.floors.size() - 1)

func indoors() -> bool:
	return phase != ""

## The pavement in front of the door.
func outside() -> Vector3:
	return Vector3(record.door.x, Crowd.GROUND, record.door.z + 2.0)

func _inside_door() -> Vector3:
	return Vector3(record.door.x, record.door.y, record.door.z - 1.2)

func start() -> void:
	person.state = "office"
	desk = district.desk_for(record, level)
	if desk == Vector3.INF:
		# Nowhere to sit on that floor: they are simply inside for a while.
		person.state = "inside"
		person.time_left = 60.0
		return
	var lift := LiftRide.new(district, record, person, 0, level, PackedVector3Array())
	var route := PackedVector3Array([outside(), _inside_door()])
	route.append_array(district.walk_route(_inside_door(), lift.front(0)))
	ride = LiftRide.new(district, record, person, 0, level, route)
	phase = "up"
	person.shown_clip = "walk"

## Something alarming while indoors: down under the desk until it passes.
func scare() -> void:
	_scared = 9.0

func tick(delta: float) -> void:
	match phase:
		"up", "down":
			var door: Variant = district.door_of(record.name)
			if door != null and person.global_position.distance_to(door.position) < 2.4:
				door.hold()
			var over := ride.tick(delta, person.walk_speed)
			person.shown_clip = "walk" if ride.velocity.length() > 0.1 else "idle"
			_turn(ride.velocity)
			if over:
				if ride.failed:
					_end()
				elif phase == "up":
					phase = "to_desk"
					_follow(district.walk_route(person.global_position, desk))
				else:
					phase = "out"
					var route: PackedVector3Array = district.walk_route(person.global_position, _inside_door())
					route.append_array([_inside_door(), outside()])
					_follow(route)
		"to_desk":
			if _walk(delta):
				phase = "work"
				_item = 0
				_left = AT_DESK[0][2]
				person.face(desk + Vector3(0, 0, -1.0))
		"work":
			if _scared > 0.0:
				_scared -= delta
				person.shown_clip = "cower"
				return
			_left -= delta
			person.shown_clip = AT_DESK[_item][1]
			if _left <= 0.0:
				_item += 1
				if _item >= AT_DESK.size():
					leave()
				else:
					_left = AT_DESK[_item][2]
		"out":
			if _walk(delta):
				_end()

func leave() -> void:
	var lift := LiftRide.new(district, record, person, level, 0, PackedVector3Array())
	var route: PackedVector3Array = district.walk_route(person.global_position, lift.front(level))
	ride = LiftRide.new(district, record, person, level, 0, route)
	phase = "down"

func _end() -> void:
	phase = ""
	ride = null
	person.global_position = outside()
	person.finish_step()

func _follow(points: PackedVector3Array) -> void:
	_route = points
	_index = 0

func _walk(delta: float) -> bool:
	var left := person.walk_speed * delta
	person.shown_clip = "walk"
	while left > 0.0 and _index < _route.size():
		var offset := _route[_index] - person.global_position
		var distance := offset.length()
		_turn(offset)
		if distance <= left:
			person.global_position = _route[_index]
			left -= distance
			_index += 1
		else:
			person.global_position += offset / distance * left
			left = 0.0
	return _index >= _route.size()

func _turn(way: Vector3) -> void:
	if Vector2(way.x, way.z).length() > 0.05:
		person.rotation.y = atan2(-way.x, -way.z)
