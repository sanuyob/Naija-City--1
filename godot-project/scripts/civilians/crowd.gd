extends Node3D
class_name Crowd
## The people of the waterfront: where the pavements run, who does what and
## when, who is near enough to be drawn and thought about properly, and what
## happens among them.

const GROUND := 3.18
const KERB := 5.5
## Real seconds to one hour on the district's clock.
const HOUR := 60.0
## Full attention, reduced, and rough; beyond the last they are only numbers.
const NEAR := 28.0
const MIDDLE := 60.0
const FAR := 110.0

## name, job, and how many
const CAST := [["Iya_Bisi_Trader", "trader"], ["Aunty_Kemi", "trader"], ["Emeka", "office"], ["Ngozi", "office"], ["Chidi", "commuter"],
	["Zainab_Student", "commuter"], ["Amaka", "commuter"], ["Mama_Ronke", "shopper"], ["Baba_Sule", "elder"], ["Alhaji_Bello", "shopper"],
	["Guard_Okon", "security"], ["Officer_Musa", "police"], ["Nurse_Funmi", "commuter"], ["Bayo_Mechanic", "mechanic"],
	["Ifeanyi_Builder", "builder"], ["Tope_Rider", "rider"]]

var player: UrbanPlayer
var traffic: Traffic
var layout: WaterfrontLayout
var district: Node
var people: Array[Civilian] = []
var clock := 0.0
var hour := 9.0
## How many may be drawn at once, and how many people there are.
var drawn_limit := 16
var population := 40
var reports: Array = []
var responders: Array[Civilian] = []
var _paths := AStar3D.new()
var _lod_in := 0.0
var _social_in := 2.0
var _stalls: Array[Vector3] = []
var _seen_shot := 0

func _ready() -> void:
	drawn_limit = 9 if Quality.low else 18
	population = 28 if Quality.low else 48
	add_to_group("crowd")
	_lay_pavements()
	for i in population:
		var entry: Array = CAST[i % CAST.size()]
		_add(entry[0], entry[1], i)

# --------------------------------------------------------------- pavements

static func _id(x: int, z: int, corner: int) -> int:
	return (x * 16 + z) * 4 + corner

## Four corners a junction, joined along the blocks and across the roads.
func _lay_pavements() -> void:
	for x in Traffic.XS_COUNT:
		for z in Traffic.ZS.size():
			var middle := Traffic.node(Vector2i(x, z))
			for corner in 4:
				var offset := Vector3(KERB if corner & 1 else -KERB, 0, KERB if corner & 2 else -KERB)
				_paths.add_point(_id(x, z, corner), Vector3(middle.x, GROUND, middle.z) + offset)
			for pair: Array in [[0, 1], [2, 3], [0, 2], [1, 3]]:
				_paths.connect_points(_id(x, z, pair[0]), _id(x, z, pair[1]))
			if x > 0:
				_paths.connect_points(_id(x - 1, z, 1), _id(x, z, 0))
				_paths.connect_points(_id(x - 1, z, 3), _id(x, z, 2))
			if z > 0:
				_paths.connect_points(_id(x, z - 1, 2), _id(x, z, 0))
				_paths.connect_points(_id(x, z - 1, 3), _id(x, z, 1))

## The nearest spot on a pavement, and the ends of the stretch it is on.
func _onto(point: Vector3) -> Array:
	var spot := _paths.get_closest_position_in_segment(point)
	var ends: Array = []
	var corner := _paths.get_closest_point(spot)
	for other in _paths.get_point_connections(corner):
		var near := Geometry3D.get_closest_point_to_segment(spot, _paths.get_point_position(corner), _paths.get_point_position(other))
		if near.distance_to(spot) < 0.05:
			ends = [corner, other]
			break
	if ends.is_empty():
		ends = [corner, corner]
	return [spot, ends]

## Along the pavements from one place to another, then the last few steps.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var start := _onto(from)
	var finish := _onto(to)
	var out := PackedVector3Array([start[0]])
	var same: bool = start[1][0] in finish[1] and start[1][1] in finish[1]
	if not same:
		var best := PackedVector3Array()
		var shortest := INF
		for a: int in start[1]:
			for b: int in finish[1]:
				var way := _paths.get_point_path(a, b)
				var length: float = start[0].distance_to(_paths.get_point_position(a)) + finish[0].distance_to(_paths.get_point_position(b))
				for i in range(1, way.size()):
					length += way[i - 1].distance_to(way[i])
				if length < shortest:
					shortest = length
					best = way
		out.append_array(best)
	out.append(finish[0])
	out.append(Vector3(to.x, GROUND, to.z))
	return out

## Is this stretch a crossing, and against the lights?
func must_wait(at: Vector3, from: Vector3, to: Vector3) -> bool:
	if traffic == null or at.distance_to(from) > 0.3 or absf(from.distance_to(to) - KERB * 2.0) > 0.3:
		return false
	# Walking along x crosses a north-south road, which is safe while east-west has the green.
	var wanted := 0 if absf(to.x - from.x) > absf(to.z - from.z) else 2
	return traffic.phase() != wanted

func away_from(at: Vector3, threat: Vector3) -> PackedVector3Array:
	var best := at
	var score := -INF
	for i in 12:
		var spot := at + Vector3(randf_range(-45, 45), 0, randf_range(-45, 45))
		spot = _onto(spot)[0]
		var merit := spot.distance_to(threat) - at.distance_to(spot) * 0.35
		if merit > score:
			score = merit
			best = spot
	return path(at, best)

## The nearest way indoors.
func refuge(at: Vector3) -> Vector3:
	var best := _onto(at)[0] as Vector3
	var nearest := INF
	if layout:
		for record: Dictionary in layout.buildings:
			var door: Vector3 = record.door
			var spot := Vector3(door.x, GROUND, door.z + 2.0)
			if spot.distance_to(at) < nearest:
				nearest = spot.distance_to(at)
				best = spot
	return best

# ------------------------------------------------------------------- the cast

func _add(who: String, role: String, index: int) -> Civilian:
	var person := Civilian.new()
	person.setup(who, role, 1000 + index * 37)
	person.crowd = self
	# Most of them live their day round the streets near where he arrives.
	var luck := RandomNumberGenerator.new()
	luck.seed = 99 + index
	var home := Vector3(luck.randf_range(-170, 110), GROUND, luck.randf_range(-60, 75))
	home = _onto(home)[0]
	person.position = home
	person.routine = _day(role, home, luck)
	if role == "office" and district != null:
		var record: Dictionary = district.record_of(OfficeDay.WORKPLACES[index % OfficeDay.WORKPLACES.size()])
		if not record.is_empty():
			person.work = OfficeDay.new(person, district, record, 1 + index % 3)
			for task: Dictionary in person.routine:
				if task.do == "inside" and task.get("hours", Vector2(0, 24)).x < 17.0:
					task.do = "office"
					task.at = person.work.outside()
	person.step = luck.randi() % person.routine.size()
	add_child(person)
	people.append(person)
	person.begin_step()
	return person

## What each kind of person does with the day.
func _day(role: String, home: Vector3, luck: RandomNumberGenerator) -> Array:
	var near := func(spread: float) -> Vector3: return _onto(home + Vector3(luck.randf_range(-spread, spread), 0, luck.randf_range(-spread, spread)))[0]
	var door := refuge(near.call(30.0))
	var stops: Array = ParkourRoutes.SHELTERS
	var stop: Vector3 = stops[luck.randi() % 3] + Vector3(luck.randf_range(-1.5, 1.5), 0, 0.2)
	var eats: Vector3 = near.call(25.0) if _stalls.is_empty() else _stalls[luck.randi() % _stalls.size()]
	match role:
		"trader":
			_stalls.append(home)
			return [{"do": "sweep", "at": home, "clip": "sweep", "secs": 12.0, "hours": Vector2(6, 19)},
				{"do": "sell", "at": home, "clip": "talk", "secs": 25.0, "hours": Vector2(6, 19)},
				{"do": "arrange", "at": home + Vector3(1.6, 0, 0), "clip": "look", "secs": 10.0, "hours": Vector2(6, 19)},
				{"do": "serve", "at": home, "clip": "idle", "secs": 30.0, "hours": Vector2(6, 19)},
				{"do": "break", "at": home + Vector3(-1.6, 0, 0), "clip": "sit", "secs": 14.0, "hours": Vector2(6, 19)},
				{"do": "inside", "at": door, "secs": 60.0, "hours": Vector2(19, 24)}]
		"office":
			return [{"do": "inside", "at": door, "secs": 90.0, "hours": Vector2(7, 13)},
				{"do": "phone", "at": near.call(15.0), "clip": "phone", "secs": 10.0},
				{"do": "buy", "at": eats + Vector3(1.4, 0, 0.6), "clip": "talk", "secs": 10.0, "hours": Vector2(12, 15)},
				{"do": "inside", "at": door, "secs": 70.0, "hours": Vector2(13, 17)},
				{"do": "bus", "at": stop, "hours": Vector2(16, 24)},
				{"do": "inside", "at": door, "secs": 60.0, "hours": Vector2(18, 24)}]
		"commuter":
			return [{"do": "walk", "at": near.call(25.0), "clip": "text", "secs": 5.0},
				{"do": "bus", "at": stop},
				{"do": "inside", "at": door, "secs": 40.0},
				{"do": "meet", "at": near.call(30.0), "clip": "idle", "secs": 8.0}]
		"shopper", "elder":
			return [{"do": "buy", "at": eats + Vector3(-1.4, 0, 0.6), "clip": "talk", "secs": 14.0},
				{"do": "stroll", "at": near.call(35.0), "clip": "look", "secs": 8.0},
				{"do": "rest", "at": near.call(20.0), "clip": "lean" if role == "shopper" else "sit", "secs": 18.0},
				{"do": "inside", "at": door, "secs": 25.0}]
		"security":
			var post: Vector3 = door
			return [{"do": "watch", "at": post, "clip": "idle", "secs": 20.0}, {"do": "patrol", "at": near.call(18.0), "clip": "look", "secs": 5.0},
				{"do": "patrol", "at": near.call(18.0), "clip": "look", "secs": 5.0}]
		"police":
			return [{"do": "patrol", "at": near.call(60.0), "clip": "look", "secs": 6.0}, {"do": "patrol", "at": near.call(60.0), "clip": "idle", "secs": 8.0},
				{"do": "patrol", "at": home, "clip": "phone", "secs": 5.0}]
		"mechanic", "builder":
			return [{"do": "work", "at": home, "clip": "look" if role == "mechanic" else "sweep", "secs": 30.0, "hours": Vector2(7, 18)},
				{"do": "work", "at": home + Vector3(2, 0, 0), "clip": "point", "secs": 6.0, "hours": Vector2(7, 18)},
				{"do": "buy", "at": eats + Vector3(0.4, 0, 1.4), "clip": "talk", "secs": 10.0},
				{"do": "break", "at": home, "clip": "phone", "secs": 10.0}]
		_:
			return [{"do": "deliver", "at": near.call(70.0), "clip": "phone", "secs": 6.0}, {"do": "deliver", "at": near.call(70.0), "clip": "wave", "secs": 3.0},
				{"do": "inside", "at": door, "secs": 12.0}]

## The dead are cleared away, and the town carries on with someone else.
func replace(person: Civilian) -> void:
	var index := people.find(person)
	var who := person.who
	var role := person.role
	people.erase(person)
	responders.erase(person)
	person.queue_free()
	if role != "responder":
		_add(who, role, index + int(clock))

# ------------------------------------------------------------------- events

## Something to hear, for everyone close enough.
func sound(what: String, at: Vector3, but: Civilian = null) -> void:
	for person in people:
		if person != but:
			person.hear(what, at)

## Someone has rung for the police.
func report(at: Vector3) -> void:
	for item: Dictionary in reports:
		if item.at.distance_to(at) < 30.0:
			return
	reports.append({"at": at, "wait": 6.0, "sent": false, "age": 0.0})

## An officer comes from out of sight.
func _dispatch(at: Vector3) -> void:
	if responders.size() >= 2:
		return
	var from := at
	for i in 20:
		var spot: Vector3 = _onto(at + Vector3(randf_range(-75, 75), 0, randf_range(-75, 75)))[0]
		if spot.distance_to(at) > 35.0 and (player == null or spot.distance_to(player.global_position) > 35.0):
			from = spot
			break
	var officer := Civilian.new()
	officer.setup("Officer_Musa", "police", int(clock * 10.0))
	officer.role = "police"
	officer.crowd = self
	officer.position = from
	officer.routine = [{"do": "patrol", "at": at, "clip": "look", "secs": 20.0}, {"do": "inside", "at": from, "secs": 9999.0}]
	add_child(officer)
	people.append(officer)
	responders.append(officer)
	officer.remember("gunshot", at)
	officer.state = "investigate"
	officer.time_left = 60.0
	officer.set_route(path(from, at))

## A car horn: whoever is in front of it gets out of the way, the rest look.
func horn(at: Vector3, forward: Vector3) -> void:
	for person in people:
		if person.state in ["down", "riding", "inside", "office", "cower"]:
			continue
		var offset: Vector3 = person.global_position - at
		if absf(offset.y) > 2.0 or offset.length() > 22.0:
			continue
		var along := offset.dot(forward)
		if along > 0.0 and absf(offset.dot(forward.cross(Vector3.UP))) < 3.0:
			person.step_aside(at)
		else:
			person.face(at)
	if traffic:
		traffic.horn(at, forward)

# --------------------------------------------------------------------- buses

## A bus close by is asked to pull up; if none is about, one is sent.
func wait_for_bus(person: Civilian) -> void:
	if traffic == null:
		return
	var at := person.global_position
	var road := Vector2(0, Traffic.ZS.reduce(func(a, b): return b if absf(b - at.z) < absf(a - at.z) else a))
	if person.bus == null or not is_instance_valid(person.bus):
		person.bus = null
		# The stop is on the north side, so the bus wanted is heading west.
		for car in traffic.cars:
			var offset := car.global_position - at
			if car.model in ["danfo", "minibus", "brt_bus"] and car.from.y == car.to.y and car.to.x < car.from.x \
					and absf(car.global_position.z - road.y) < 4.0 and offset.x > 4.0 and offset.x < 60.0 and car.halt == Vector3.INF:
				person.bus = car
				car.halt = at
				car.halt_left = 30.0
				break
		if person.bus == null and person.time_left < 22.0 and person.global_position.distance_to(player.global_position) < FAR:
			person.bus = traffic.send_bus(at)
	elif person.bus.speed < 0.3 and absf(person.bus.global_position.x - at.x) < 7.0:
		person.state = "riding"
		person.time_left = 20.0
		person.bus.halt_left = minf(person.bus.halt_left, 2.5)
		person.visible = false

func ride(person: Civilian, _delta: float) -> void:
	if is_instance_valid(person.bus):
		person.global_position = Vector3(person.bus.global_position.x, GROUND, person.bus.global_position.z)
		if person.time_left > 0.0:
			return
	# Off at the pavement beside where the bus has got to.
	person.global_position = _onto(person.global_position + Vector3(0, 0, -4.0))[0]
	person.bus = null
	person.visible = true
	person.finish_step()

# ------------------------------------------------------------------- running

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	clock += delta
	hour = fposmod(9.0 + clock / HOUR, 24.0)
	var here := player.global_position
	for item: Dictionary in reports.duplicate():
		item.wait -= delta
		item.age += delta
		if item.wait <= 0.0 and not item.sent:
			item.sent = true
			_dispatch(item.at)
		if item.age > 90.0:
			reports.erase(item)
	for person in people.duplicate():
		var away: float = person.global_position.distance_to(here)
		person._owed += delta
		# The further off, the less often.
		var every := 0.0 if away < NEAR else (0.1 if away < MIDDLE else (0.4 if away < FAR else 2.0))
		if person._owed >= every:
			var slice: float = person._owed
			person._owed = 0.0
			person.advance(slice)
		person._think -= delta
		if person._think <= 0.0 and away < MIDDLE:
			person._think = 0.25 if away < NEAR else 0.8
			_notice(person, away)
	_lod_in -= delta
	if _lod_in <= 0.0:
		_lod_in = 0.5
		_dress()
	_social_in -= delta
	if _social_in <= 0.0:
		_social_in = 1.5
		_mingle()

## What one person picks up from what is going on around them.
func _notice(person: Civilian, away: float) -> void:
	if person.state in ["down", "riding", "inside", "office"]:
		return
	var at := person.global_position
	# Anything coming at them fast.
	var movers: Array = []
	if traffic:
		for car in traffic.cars:
			if car.speed > 4.0:
				movers.append([car.global_position, -car.global_basis.z * car.speed])
	if player.is_driving and is_instance_valid(player.vehicle):
		movers.append([player.vehicle.global_position, player.vehicle.linear_velocity])
	for mover: Array in movers:
		var offset: Vector3 = at - mover[0]
		if absf(offset.y) > 2.0:
			continue
		var velocity: Vector3 = mover[1]
		if offset.length() < 2.2 and velocity.length() > 5.0:
			person.knock_down()
			sound("shout", at, person)
			return
		if offset.length() < 9.0 and velocity.length() > 3.0 and velocity.normalized().dot(offset.normalized()) > 0.85:
			person.step_aside(mover[0])
			return
	for other in people:
		if other != person and other.state == "down" and other.health > 0 and person.friendly > 0.6 \
				and person.state in ["do", "go"] and at.distance_to(other.global_position) < 10.0 and person.sees(other.global_position):
			person.help(other)
			return
	if player.is_driving or person.state not in ["do", "go"]:
		return
	if away < 6.0 and player.velocity.length() > 4.5:
		person.hear("footsteps", player.global_position)
	if away > 9.0 or not person.sees(player.global_position):
		return
	# A man taking aim nearby is not someone to greet.
	if (player.ads or player.scoped or player.fire_down) and away < 9.0:
		person.remember("danger", player.global_position)
		person._react("gunshot", player.global_position)
	elif away < 3.5 and person.friendly > 0.55 and person.may_greet() and not person.dangerous(at):
		person.greet(player.global_position)

## Neighbours with nothing pressing stop for a word.
func _mingle() -> void:
	var free := people.filter(func(p): return p.state == "do" and p.partner == null and not p.dangerous(p.global_position) and p.global_position.distance_to(player.global_position) < MIDDLE)
	for i in free.size():
		var a: Civilian = free[i]
		if a.partner != null or a.friendly < 0.35:
			continue
		for j in range(i + 1, free.size()):
			var b: Civilian = free[j]
			if b.partner == null and a.global_position.distance_to(b.global_position) < 3.0 and a.global_position.distance_to(b.global_position) > 0.5:
				a.talk_with(b, randf_range(5.0, 11.0))
				break

## Bodies go to the nearest; everyone further off is just a position.
func _dress() -> void:
	var here := player.global_position
	var order := people.duplicate()
	order.sort_custom(func(a, b): return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
	var given := 0
	for person: Civilian in order:
		var away: float = person.global_position.distance_to(here)
		var wanted := away < FAR and given < drawn_limit and person.state not in ["inside", "riding"]
		if wanted:
			given += 1
			if person.body == null:
				person.body = CivilianVisual.new(person.who)
				person.body.clip = person.shown_clip
				person.add_child(person.body)
			person.body.animate(away < MIDDLE)
		elif person.body != null:
			person.body.queue_free()
			person.body = null
