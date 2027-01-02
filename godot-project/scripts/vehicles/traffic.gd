extends Node3D
class_name Traffic
## Lagos traffic on the waterfront's road grid: drives on the right, keeps its
## distance, obeys the lights, stops for whoever is in the way, goes round what
## will not move, and now and then pulls in to the kerb. Only what is near the
## player is simulated, each car as one mesh and one box.

const XS_FROM := -276.0
const XS_STEP := 60.0
const XS_COUNT := 11
const ZS: Array[float] = [-145.0, -98.0, -53.0, -8.0, 35.0, 82.0]
const ROAD_Y := 3.2
const LANE := 2.0
## Where a car waits, short of the middle of a junction.
const STOP := 6.0
## Seconds each way has the green, then the red for everyone.
const GREEN := 9.0
const CLEAR := 2.0
const NEAR := 150.0
const FAR := 200.0
const KINDS := ["danfo", "danfo", "danfo", "keke_napep", "keke_napep", "okada", "okada", "lagos_taxi", "sedan", "sedan",
	"hatchback", "suv", "pickup", "minibus", "brt_bus", "box_truck", "delivery_bike", "police_patrol", "ride_hail_taxi", "tipper_truck"]

var player: UrbanPlayer
var fleet: DistrictFleet
var cars: Array[TrafficCar] = []
var most := 16
## Whether cars pull in to the kerb of their own accord.
var parking := true
var clock := 0.0
var _lamps: Array = []

class TrafficCar extends AnimatableBody3D:
	var model := ""
	var from := Vector2i.ZERO
	var to := Vector2i.ZERO
	var next := Vector2i.ZERO
	## Metres along the road from `from`.
	var along := 0.0
	var speed := 0.0
	var cruise := 10.0
	var length := 4.0
	## Offset towards the kerb (parking) or the crown of the road (overtaking).
	var aside := 0.0
	var blocked_for := 0.0
	var park_for := 0.0
	var health := 100.0
	## A kerbside spot it has been asked to stop at, and for how much longer.
	var halt := Vector3.INF
	var halt_left := 0.0
	## Seconds left of getting a move on after being hooted at.
	var hurry := 0.0

func _ready() -> void:
	most = 9 if Quality.low else 16
	_build_lamps()

static func node(at: Vector2i) -> Vector3:
	return Vector3(XS_FROM + at.x * XS_STEP, ROAD_Y, ZS[at.y])

static func inside(at: Vector2i) -> bool:
	return at.x >= 0 and at.x < XS_COUNT and at.y >= 0 and at.y < ZS.size()

## Where to go on from a junction: mostly straight, never back the way it came
## unless there is nowhere else.
func choose(from: Vector2i, at: Vector2i) -> Vector2i:
	var way := at - from
	var ways: Array = []
	for turn: Vector2i in [way, way, way, Vector2i(-way.y, way.x), Vector2i(way.y, -way.x)]:
		if inside(at + turn):
			ways.append(at + turn)
	return ways.pick_random() if not ways.is_empty() else from

## 0: east-west has the green. 2: north-south. 1 and 3: all red.
func phase() -> int:
	var t := fmod(clock, (GREEN + CLEAR) * 2.0)
	var half := 0 if t < GREEN + CLEAR else 2
	return half + (1 if fmod(t, GREEN + CLEAR) >= GREEN else 0)

func green(from: Vector2i, to: Vector2i) -> bool:
	return phase() == (0 if from.y == to.y else 2)

func spawn(model: String, from: Vector2i, to: Vector2i, along: float) -> TrafficCar:
	var car := TrafficCar.new()
	car.model = model
	car.from = from
	car.to = to
	car.next = choose(from, to)
	car.along = along
	var box := VehicleCatalog.merged(model).get_aabb()
	car.length = box.size.z
	car.cruise = randf_range(7.0, 12.0)
	car.speed = car.cruise * 0.6
	car.collision_layer = Projectile.CAR
	car.collision_mask = 0
	car.sync_to_physics = false
	car.add_child(VehicleCatalog.instance(model, FAR))
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(box.size.x * 0.92, box.size.y * 0.8, box.size.z)
	shape.position.y = box.size.y * 0.55
	car.add_child(shape)
	add_child(car)
	cars.append(car)
	_place(car)
	return car

func remove(car: TrafficCar) -> void:
	cars.erase(car)
	car.queue_free()

## New traffic appears down a road near the player, never right beside him.
func _fill() -> void:
	var at := player.global_position
	for car in cars.duplicate():
		if car.global_position.distance_to(at) > FAR:
			remove(car)
	var tries := 0
	while cars.size() < most and tries < 30:
		tries += 1
		var from := Vector2i(randi() % XS_COUNT, randi() % ZS.size())
		var ways := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN].filter(func(d): return inside(from + d))
		var to: Vector2i = from + ways.pick_random()
		var length := node(from).distance_to(node(to))
		var along := randf_range(8.0, length - STOP - 2.0)
		var spot := node(from).lerp(node(to), along / length)
		var away := spot.distance_to(at)
		if away > NEAR or away < 28.0:
			continue
		if cars.any(func(c): return c.global_position.distance_to(spot) < 16.0):
			continue
		spawn(KINDS.pick_random(), from, to, along)

## A danfo put on the road up from a stop where someone is waiting.
func send_bus(stop: Vector3) -> TrafficCar:
	var road := 0
	for i in ZS.size():
		if absf(ZS[i] - stop.z) < absf(ZS[road] - stop.z):
			road = i
	var x := clampi(ceili((stop.x + 30.0 - XS_FROM) / XS_STEP), 1, XS_COUNT - 1)
	var from := Vector2i(x, road)
	var along := node(from).x - (stop.x + 30.0)
	var car := spawn("danfo", from, from + Vector2i.LEFT, clampf(along, 0.0, XS_STEP - 10.0))
	car.halt = stop
	car.halt_left = 30.0
	return car

## Whoever is just ahead going the same way gets a move on.
func horn(at: Vector3, forward: Vector3) -> void:
	for car in cars:
		var offset := car.global_position - at
		var along := offset.dot(forward)
		if along > 2.0 and along < 25.0 and absf(offset.dot(forward.cross(Vector3.UP))) < 3.0 and (-car.global_basis.z).dot(forward) > 0.6:
			car.hurry = 4.0

## Metres to the nearest thing in this lane ahead, and whether it moves.
func _ahead(car: TrafficCar) -> Array:
	var best := INF
	var moving := false
	var forward := -car.global_basis.z
	var side := car.global_basis.x
	var others: Array = []
	for other in cars:
		if other != car:
			others.append([other.global_position, other.length, other.speed > 0.5])
	if player.is_driving and is_instance_valid(player.vehicle):
		others.append([player.vehicle.global_position, 4.5, player.vehicle.linear_velocity.length() > 0.5])
	else:
		others.append([player.global_position, 0.8, false])
	if fleet:
		for vehicle in fleet.vehicles:
			if is_instance_valid(vehicle) and absf(vehicle.global_position.z - car.global_position.z) < 40.0 and vehicle != player.vehicle:
				others.append([vehicle.global_position, 4.5, false])
	for person in get_tree().get_nodes_in_group("pedestrians") + get_tree().get_nodes_in_group("enemies"):
		if person is Civilian:
			if person.state not in ["inside", "riding"]:
				others.append([person.global_position, 0.8, true, person])
		else:
			others.append([person.global_position, 0.8, true])
	for other: Array in others:
		var offset: Vector3 = other[0] - car.global_position
		if absf(offset.y) > 2.5:
			continue
		var forth := offset.dot(forward)
		if forth <= 0.0 or forth > 30.0 or absf(offset.dot(side)) > 1.9:
			continue
		var gap: float = forth - (car.length + other[1]) * 0.5
		if other.size() > 3 and gap < 6.0 and car.speed > 1.0:
			# A horn for whoever is in the way.
			other[3].hear("horn", car.global_position)
		if gap < best:
			best = gap
			moving = other[2]
	return [best, moving]

func _drive(car: TrafficCar, delta: float) -> void:
	var length := node(car.from).distance_to(node(car.to))
	var left := length - car.along
	car.hurry = maxf(0.0, car.hurry - delta)
	var wanted := car.cruise * (1.4 if car.hurry > 0.0 else 1.0)
	var ahead := _ahead(car)
	var gap: float = ahead[0]
	if gap < INF:
		wanted = minf(wanted, maxf(0.0, (gap - 2.5) * 0.8))
	# The lights: stop at the line, unless already over it.
	var to_line := left - STOP - car.length * 0.5
	if not green(car.from, car.to) and to_line > -0.5 and to_line < 24.0:
		wanted = minf(wanted, maxf(0.0, to_line * 0.9))
	# Slower through a turn.
	if car.next - car.to != car.to - car.from and left < 16.0:
		wanted = minf(wanted, 5.0)
	# Round something that has stood still in the way, if nothing is coming.
	car.blocked_for = car.blocked_for + delta if gap < 5.0 and not ahead[1] else 0.0
	var aside := 0.0
	if car.blocked_for > 4.0 and left > 20.0 and not _oncoming(car):
		aside = -LANE * 2.0
	elif car.aside < -0.5 and car.blocked_for > 0.0:
		aside = car.aside
	# Now and then, into the kerb for a while: a passenger, or a parking place.
	if car.park_for > 0.0:
		car.park_for -= delta
		aside = 1.7
		wanted = 0.0 if absf(car.aside - 1.7) < 0.3 else 3.0
	elif parking and left > 25.0 and car.along > 15.0 and randf() < delta * 0.012:
		car.park_for = randf_range(5.0, 12.0)
	if car.halt != Vector3.INF:
		var to_halt: float = (car.halt - car.global_position).dot(-car.global_basis.z)
		car.halt_left -= delta
		if to_halt < -6.0 or car.halt_left <= 0.0:
			car.halt = Vector3.INF
		elif to_halt < 25.0:
			aside = 1.7
			wanted = minf(wanted, maxf(0.0, to_halt * 0.8))
			if to_halt < 1.0:
				wanted = 0.0
	car.aside = move_toward(car.aside, aside, delta * 2.5)
	if car.aside < -1.0:
		wanted = minf(car.cruise, 5.0)
		car.blocked_for = maxf(car.blocked_for, 0.1) if gap < 12.0 else car.blocked_for
	car.speed = move_toward(car.speed, wanted, delta * (10.0 if wanted < car.speed else 3.0))
	car.along += car.speed * delta
	if car.along >= length - 0.01:
		car.along -= length
		car.from = car.to
		car.to = car.next
		car.next = choose(car.from, car.to)
	_place(car)

func _oncoming(car: TrafficCar) -> bool:
	return cars.any(func(other):
		if other == car or other.from != car.to or other.to != car.from:
			return false
		var offset: Vector3 = other.global_position - car.global_position
		var forth := offset.dot(-car.global_basis.z)
		return forth > -4.0 and forth < 35.0)

## In its lane, rounding off the corner at each junction.
func _place(car: TrafficCar) -> void:
	var a := node(car.from)
	var b := node(car.to)
	var way := (b - a).normalized()
	var right := way.cross(Vector3.UP)
	var at := a + way * car.along + right * (LANE + car.aside)
	var length := a.distance_to(b)
	var turn := 7.0
	var into := node(car.next) - b
	if car.to != car.from and into.length() > 0.1:
		var out := into.normalized()
		if car.along > length - turn and out.dot(way) < 0.9:
			var start := b - way * turn + right * LANE
			var finish := b + out * turn + out.cross(Vector3.UP) * LANE
			var corner := b + right * LANE + out.cross(Vector3.UP) * LANE
			# The first half of the curve is driven on this road.
			var t := (car.along - (length - turn)) / turn * 0.5
			at = start.lerp(corner, t).lerp(corner.lerp(finish, t), t)
			way = (corner - start).lerp(finish - corner, t).normalized()
	var previous := car.get_meta("came", Vector2i(-99, -99)) as Vector2i
	if car.along < turn and previous != Vector2i(-99, -99):
		var before := (a - node(previous)).normalized()
		if before.dot((b - a).normalized()) < 0.9 and before.length() > 0.5:
			var now := (b - a).normalized()
			var start := a - before * turn + before.cross(Vector3.UP) * LANE
			var finish := a + now * turn + right * LANE
			var corner := a + before.cross(Vector3.UP) * LANE + right * LANE
			var t := 0.5 + car.along / turn * 0.5
			at = start.lerp(corner, t).lerp(corner.lerp(finish, t), t)
			way = (corner - start).lerp(finish - corner, t).normalized()
	car.global_position = at
	car.global_rotation = Vector3(0, atan2(-way.x, -way.z), 0)
	if car.along > length - 1.0:
		car.set_meta("came", car.from)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	clock += delta
	if Engine.get_physics_frames() % 30 == 0:
		_fill()
	for car in cars:
		_drive(car, delta)
	_light_lamps()

## The nearest car slow enough to be taken over.
func stopped_near(at: Vector3) -> TrafficCar:
	var best: TrafficCar = null
	var nearest := INF
	for car in cars:
		var away := car.global_position.distance_to(at)
		if car.speed < 2.0 and away < maxf(3.5, car.length * 0.5 + 1.6) and away < nearest:
			nearest = away
			best = car
	return best

## He takes the wheel: the passing car becomes one he can drive.
func take(car: TrafficCar) -> FleetVehicle:
	var vehicle := fleet.add_vehicle(car.model, car.global_position, car.global_rotation.y)
	vehicle.freeze = false
	remove(car)
	return vehicle

## A pair of lamps over every junction near the middle of things.
func _build_lamps() -> void:
	for colour: Color in [Color(0.05, 0.9, 0.2), Color(0.95, 0.06, 0.03)]:
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.albedo_color = colour
		_lamps.append(look)
	var post := StandardMaterial3D.new()
	post.albedo_color = Color(0.1, 0.11, 0.12)
	for axis in 2:
		var heads := MultiMesh.new()
		heads.transform_format = MultiMesh.TRANSFORM_3D
		var shape := BoxMesh.new()
		shape.size = Vector3(0.3, 0.3, 0.3)
		heads.mesh = shape
		heads.instance_count = XS_COUNT * ZS.size() * 2
		var i := 0
		for x in XS_COUNT:
			for z in ZS.size():
				var middle := node(Vector2i(x, z))
				for side: float in [-1.0, 1.0]:
					var at := middle + Vector3(5.0 * side, 3.6 - axis * 0.4, 5.0 * side if axis == 0 else -5.0 * side)
					heads.set_instance_transform(i, Transform3D(Basis(), at))
					i += 1
		var shown := MultiMeshInstance3D.new()
		shown.multimesh = heads
		shown.visibility_range_end = 400.0
		shown.name = "Lamps%d" % axis
		add_child(shown)
	var poles := MultiMesh.new()
	poles.transform_format = MultiMesh.TRANSFORM_3D
	var pole := BoxMesh.new()
	pole.size = Vector3(0.14, 3.6, 0.14)
	pole.material = post
	poles.mesh = pole
	poles.instance_count = XS_COUNT * ZS.size() * 4
	var n := 0
	for x in XS_COUNT:
		for z in ZS.size():
			for corner: Vector2 in [Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]:
				poles.set_instance_transform(n, Transform3D(Basis(), node(Vector2i(x, z)) + Vector3(5.0 * corner.x, 1.7, 5.0 * corner.y)))
				n += 1
	var standing := MultiMeshInstance3D.new()
	standing.multimesh = poles
	add_child(standing)

func _light_lamps() -> void:
	var now := phase()
	(get_node("Lamps0") as MultiMeshInstance3D).material_override = _lamps[0 if now == 0 else 1]
	(get_node("Lamps1") as MultiMeshInstance3D).material_override = _lamps[0 if now == 2 else 1]
