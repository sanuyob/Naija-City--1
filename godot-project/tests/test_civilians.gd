extends "res://tests/test_waterfront.gd"
## The townspeople: bodies and clips, days, senses, choices, the police, the
## buses and what it costs.
##   godot --headless --fixed-fps 60 --path . -s tests/test_civilians.gd

var crowd: Node3D

## One person on their own, placed and facing as wanted.
func one(who: String, job: String, nature: int, at: Vector3, yaw := 0.0) -> Civilian:
	var person := Civilian.new()
	person.setup(who, job, nature)
	person.crowd = crowd
	person.position = at
	person.rotation.y = yaw
	crowd.add_child(person)
	crowd.people.append(person)
	person.time_left = 999.0
	return person

func clear() -> void:
	for person in crowd.people.duplicate():
		crowd.people.erase(person)
		person.queue_free()
	crowd.responders.clear()
	crowd.reports.clear()
	await frames(2)

func _run() -> void:
	root.size = Vector2i(1280, 720)
	Travel.destination = ""
	Travel.carried = {}
	seed(5)
	await load_district()
	crowd = district.crowd
	await place(Vector3(-60.0, 3.25, 29.5))
	await frames(240)
	var names := {}
	for person in crowd.people:
		names[person.who] = true
	check(crowd.people.size() >= 28 and names.size() >= 16, "the streets have people", "%d people, %d looks" % [crowd.people.size(), names.size()])
	var dressed: Array = crowd.people.filter(func(p): return p.body != null)
	check(dressed.size() > 0 and dressed.size() <= crowd.drawn_limit, "only the nearest are drawn", "%d of %d" % [dressed.size(), crowd.drawn_limit])
	var without: Array = []
	for who: String in CivilianVisual.HEIGHT:
		var body := CivilianVisual.new(who)
		district.add_child(body)
		for clip: String in CivilianVisual.NAMES:
			if not body.has_clip(clip):
				without.append(who + " " + clip)
		body.queue_free()
	check(without.is_empty(), "all sixteen have all their clips", str(without.slice(0, 5)))
	# A walk along the pavements, never down the middle of a road.
	var way: PackedVector3Array = crowd.path(Vector3(-66, 3.18, 29.5), Vector3(60, 3.18, -13.5))
	var in_road := 0
	for i in range(1, way.size() - 2):
		for s in 10:
			var p := way[i].lerp(way[i + 1], (s + 0.5) / 10.0)
			var off_x := absf(fposmod(p.x - Traffic.XS_FROM + 30.0, 60.0) - 30.0)
			var off_z := 1000.0
			for z in Traffic.ZS:
				off_z = minf(off_z, absf(p.z - z))
			# In a road, and going along it rather than over it.
			var along := way[i + 1] - way[i]
			if (off_z < 3.8 and absf(along.x) > absf(along.z)) or (off_x < 3.8 and absf(along.z) > absf(along.x)):
				in_road += 1
	check(way.size() > 3 and in_road == 0, "routes keep to the pavement", "%d points, %d in a road" % [way.size(), in_road])
	var moved := {}
	for person in crowd.people:
		moved[person] = person.global_position
	await frames(900)
	var walking := 0
	for person in moved:
		if is_instance_valid(person) and person.global_position.distance_to(moved[person]) > 4.0:
			walking += 1
	check(walking >= 10, "they go about", "%d of %d moved" % [walking, moved.size()])
	await clear()

	# Senses.
	var spot := Vector3(-60.0, 3.18, 29.5)
	await place(spot + Vector3(0, 0.07, 0))
	# Along the pavement: there are buildings to either side of it.
	var watcher := one("Emeka", "office", 3, spot + Vector3(-12, 0, 0), -PI * 0.5)
	await frames(3)
	check(watcher.sees(player.global_position), "sees him in front")
	watcher.rotation.y = PI * 0.5
	check(not watcher.sees(player.global_position), "not behind their back")
	watcher.rotation.y = -PI * 0.5
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.4, 4, 8)
	wall.add_child(shape)
	district.add_child(wall)
	wall.global_position = spot + Vector3(-6, 2, 0)
	await frames(3)
	check(not watcher.sees(player.global_position), "nor through a wall")
	wall.queue_free()
	watcher.global_position = spot + Vector3(60, 0, 0)
	watcher.hear("gunshot", spot)
	check(watcher.recall("gunshot").is_empty(), "too far to hear the shot")
	watcher.global_position = spot + Vector3(25, 0, 0)
	watcher.hear("gunshot", spot)
	check(not watcher.recall("gunshot").is_empty() and watcher.recall("gunshot").at == spot, "hears it nearer, and where it was")
	var clock: float = crowd.clock
	crowd.clock += 90.0
	check(watcher.recall("gunshot").is_empty(), "and forgets in time")
	crowd.clock = clock
	await clear()

	# Different people, different choices.
	var choices := {}
	for i in 40:
		var person := one("Chidi", "commuter", 500 + i, spot + Vector3(12, 0, 0))
		var what: String = person.choose_response("gunshot", spot)
		choices[what] = choices.get(what, 0) + 1
	check(choices.size() >= 3, "a shot gets different answers", str(choices))
	var officer := one("Officer_Musa", "police", 1, spot + Vector3(12, 0, 0))
	check(officer.choose_response("gunshot", spot) == "investigate", "the police go to see")
	await clear()

	# A real shot from his own rifle.
	var crowd_of: Array = []
	for i in 8:
		crowd_of.append(one("Amaka", "commuter", 40 + i, spot + Vector3(6 + i * 1.5, 0, 1.0)))
	await frames(5)
	player.look_yaw = PI * 0.5
	await press("fire")
	await frames(20)
	var reacting := crowd_of.filter(func(p): return p.state in ["flee", "hide", "cower", "investigate"])
	check(reacting.size() >= 6, "his shot sends them running or down", str(crowd_of.map(func(p): return p.state)))
	var start: Array = crowd_of.map(func(p): return p.global_position)
	await frames(360)
	var ran := 0
	for i in crowd_of.size():
		if is_instance_valid(crowd_of[i]) and crowd_of[i].global_position.distance_to(spot) > start[i].distance_to(spot) + 4.0:
			ran += 1
	check(ran >= 1, "some get well away", str(ran))
	await clear()

	# A call brings an officer from elsewhere.
	crowd.report(spot)
	await frames(420)
	check(crowd.responders.size() == 1 and crowd.responders[0].global_position.distance_to(spot) > 5.0, "an officer is sent", str(crowd.responders.size()))
	if crowd.responders.size() == 1:
		var before: float = crowd.responders[0].global_position.distance_to(spot)
		await frames(480)
		check(crowd.responders[0].global_position.distance_to(spot) < before - 8.0, "and comes", "%.0f to %.0f m" % [before, crowd.responders[0].global_position.distance_to(spot)])
	await clear()

	# A greeting, a chat, a hand up.
	await place(spot + Vector3(0, 0.07, 0))
	await frames(60)
	var friend := one("Ngozi", "office", 2, spot + Vector3(-2.5, 0, 0), -PI * 0.5)
	friend.friendly = 1.0
	friend.state = "do"
	await frames(30)
	check(friend.state == "greet", "the friendly say hello", "%s sees %s at %s, him %s" % [friend.state, friend.sees(player.global_position), friend.global_position, player.global_position])
	await clear()
	var a := one("Aunty_Kemi", "trader", 8, spot + Vector3(12, 0, 0))
	var b := one("Baba_Sule", "elder", 9, spot + Vector3(13.6, 0, 0))
	a.friendly = 1.0
	a.state = "do"
	b.state = "do"
	await frames(120)
	check(a.state == "talk" and b.state == "talk" and a.partner == b, "neighbours talk", a.state + " " + b.state)
	b.knock_down(30.0)
	a.friendly = 0.9
	await frames(240)
	check(a.state in ["help", "do"] and a.global_position.distance_to(b.global_position) < 2.0, "and help one who falls", a.state)
	await clear()

	# A bullet.
	var hurt := one("Chidi", "commuter", 4, spot + Vector3(8, 0, 0))
	hurt.take_damage(30, spot, spot)
	check(hurt.state == "down" and hurt.health == 30, "a hit puts them down", str(hurt.health))
	await clear()

	# Waiting for the bus.
	await place(Vector3(-40.0, 3.25, 27.0))
	var rider := one("Zainab_Student", "commuter", 6, Vector3(-31.0, 3.18, 29.5))
	rider.routine = [{"do": "bus", "at": Vector3(-31.0, 3.18, 29.5)}, {"do": "meet", "at": Vector3(-31.0, 3.18, 29.5), "secs": 60.0}]
	rider.begin_step()
	var boarded := false
	var got_off := false
	for i in 3600:
		await frames(1)
		boarded = boarded or rider.state == "riding"
		got_off = boarded and rider.state != "riding"
		if got_off:
			break
	check(boarded, "a danfo takes them", rider.state)
	check(got_off and rider.visible and rider.global_position.distance_to(Vector3(-31, 3.18, 29.5)) > 15.0, "and sets them down further on", str(rider.global_position))
	await clear()

	# Traffic stops for someone in the road.
	var traffic = district.fleet.traffic
	for car in traffic.cars.duplicate():
		traffic.remove(car)
	traffic.most = 0
	traffic.parking = false
	var car = traffic.spawn("sedan", Vector2i(3, 4), Vector2i(4, 4), 10.0)
	var stander := one("Emeka", "office", 5, Vector3(car.global_position.x + 22.0, 3.18, car.global_position.z))
	stander.state = "inside"
	stander.state = "do"
	stander.global_position.z = car.global_position.z
	traffic.clock = 0.0
	stander.calm = 1.0
	var closest := 100.0
	for i in 300:
		traffic.clock = 0.0
		stander.global_position = Vector3(stander.global_position.x, 3.18, car.global_position.z)
		await frames(1)
		closest = minf(closest, stander.global_position.x - car.global_position.x)
	check(closest > car.length * 0.5, "cars stop short of people", "%.1f m" % closest)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
