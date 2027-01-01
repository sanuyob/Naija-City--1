extends "res://tests/test_waterfront.gd"
## Watches the district's traffic: lanes, lights, following, stopping for the
## player, going round, and being taken over.
##   godot --headless --fixed-fps 60 --path . -s tests/test_traffic.gd

var traffic: Node3D

func _run() -> void:
	root.size = Vector2i(1280, 720)
	Travel.destination = ""
	Travel.carried = {}
	seed(7)
	await load_district()
	traffic = district.fleet.traffic
	await place(Vector3(-66.0, 3.25, 76.0))
	await frames(300)
	check(traffic.cars.size() >= 8, "the roads near him fill", str(traffic.cars.size()))
	var on_road := 0
	var travelled := {}
	var start := {}
	for car in traffic.cars:
		start[car] = car.global_position
	var overlaps := 0
	var ran_red := 0
	for i in 1800:
		await frames(1)
		for a in traffic.cars:
			var p: Vector3 = a.global_position
			var near_x := absf(fposmod(p.x - traffic.XS_FROM + 30.0, 60.0) - 30.0) < 4.2
			var near_z: bool = traffic.ZS.any(func(z): return absf(p.z - z) < 4.2)
			if not (near_x or near_z):
				on_road += 1
		if i % 30 == 0:
			for a in traffic.cars.size():
				for b in range(a + 1, traffic.cars.size()):
					var x = traffic.cars[a]
					var y = traffic.cars[b]
					# Same lane, going the same way.
					if x.from == y.from and x.to == y.to and x.global_position.distance_to(y.global_position) < minf(x.length, y.length) * 0.7:
						overlaps += 1
	check(on_road == 0, "every car stays on the road", "%d car-frames off it" % on_road)
	var moved := 0
	for car in start:
		if is_instance_valid(car) and car.global_position.distance_to(start[car]) > 15.0:
			moved += 1
	check(moved >= 5, "the traffic moves", "%d of %d" % [moved, start.size()])
	check(overlaps < 4, "cars in a lane do not drive through each other", str(overlaps))
	# A car by itself, coming to a red light.
	for car in traffic.cars.duplicate():
		traffic.remove(car)
	traffic.most = 0
	traffic.parking = false
	traffic.clock = 11.0  # north-south green, so east-west waits
	var car = traffic.spawn("sedan", Vector2i(3, 5), Vector2i(4, 5), 25.0)
	car.cruise = 10.0
	await frames(420)
	var line: float = 60.0 - traffic.STOP - car.length * 0.5
	check(car.speed < 0.3 and car.from == Vector2i(3, 5) and car.along < line + 0.6 and car.along > line - 5.0, "waits at the line on red", "%.1f of %.1f at %.1f m/s" % [car.along, line, car.speed])
	traffic.clock = 0.0
	await frames(240)
	check(car.from != Vector2i(3, 5) or car.along > line + 3.0, "and goes on green", "%s %.1f" % [car.from, car.along])
	traffic.remove(car)
	# Him standing in the road.
	car = traffic.spawn("sedan", Vector2i(3, 5), Vector2i(4, 5), 8.0)
	traffic.clock = 0.0
	await place(Vector3(traffic.node(Vector2i(3, 5)).x + 30.0, 3.25, 84.0))
	await frames(290)
	var short: float = player.global_position.x - car.global_position.x
	check(car.speed < 0.5 and short > car.length * 0.5 + 0.5 and short < 12.0, "stops short of him", "%.1f m, %.1f m/s" % [short, car.speed])
	# Standing there long enough, it goes round.
	var passed_him := false
	for i in 900:
		traffic.clock = 0.0
		await frames(1)
		passed_him = passed_him or (is_instance_valid(car) and car.global_position.x > player.global_position.x + 4.0)
	check(passed_him, "then goes round him")
	traffic.remove(car)
	# A second car keeps behind a standing one.
	var first = traffic.spawn("danfo", Vector2i(3, 4), Vector2i(4, 4), 30.0)
	first.cruise = 0.0
	first.speed = 0.0
	var second = traffic.spawn("sedan", Vector2i(3, 4), Vector2i(4, 4), 10.0)
	await place(Vector3(-66.0, 3.25, 76.0))
	await frames(150)
	var gap: float = first.along - second.along - (first.length + second.length) * 0.5
	check(gap > 0.5, "keeps its distance", "%.1f m" % gap)
	traffic.remove(second)
	# Taking a stopped one.
	var at: Vector3 = first.global_position
	await place(at + Vector3(0, 0.05, -2.2))
	await frames(40)
	check(player.vehicle is FleetVehicle and player.vehicle.model == "danfo", "a stopped danfo can be taken", player.vehicle.name)
	await press("car")
	check(player.is_driving, "and driven")
	await frames(60)
	var from: Vector3 = player.vehicle.global_position
	stick(0, Vector2(0, -1))
	await frames(150)
	still()
	check(player.vehicle.global_position.distance_to(from) > 5.0, "away", str(player.vehicle.global_position.distance_to(from)))
	# Bare earth holds less than tarmac.
	check(FleetVehicle.surface(Vector3(-36.0, 3.2, 20.0)) == "tarmac" and FleetVehicle.surface(Vector3(-66.0, 3.2, 82.0)) == "tarmac" and FleetVehicle.surface(Vector3(-66.0, 3.2, 20.0)) == "earth", "knows road from bare ground")
	var danfo: FleetVehicle = player.vehicle
	danfo.global_position = Vector3(-66.0, 3.6, 20.0)
	await frames(5)
	check(danfo.grip < 0.8, "a danfo loses grip off the road", str(danfo.grip))
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
