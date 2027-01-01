extends "res://tests/test_waterfront.gd"
## Gets the real player into vehicles with the real buttons and drives them.
##   godot --headless --fixed-fps 60 --path . -s tests/test_fleet.gd

var fleet: Node3D

func find(model: String) -> FleetVehicle:
	for v in fleet.vehicles:
		if v is FleetVehicle and v.model == model:
			return v
	return null

func drive(y: float, x := 0.0, seconds := 2.0) -> void:
	stick(0, Vector2(x, y))
	await frames(int(seconds * 60))

## Puts him beside it and presses ENTER.
func board(model: String) -> FleetVehicle:
	var car := find(model)
	if player.is_driving:
		player.exit_vehicle()
	still()
	var beside: Vector3 = car.global_position + car.global_basis.x * -(car.size.x * 0.5 + 0.9)
	if car.kind == "boat":
		beside = Vector3(car.global_position.x, -1.25, 103.3)
	elif car.kind in ["heli", "plane"]:
		beside = car.global_position + car.global_basis.x * -2.0 + Vector3.BACK * 0.0
	await place(beside + Vector3.UP * 0.05)
	await frames(40)
	await press("car")
	check(player.is_driving and player.vehicle == car, "%s: ENTER puts him in" % model, "driving %s, vehicle %s, at %s car %s" % [player.is_driving, player.vehicle.name, player.global_position, car.global_position])
	await frames(40)
	return car

func leave(model: String) -> void:
	still()
	await frames(150)
	await press("exit_car")
	await frames(30)
	check(not player.is_driving and player.is_on_floor(), "%s: EXIT puts him down on his feet" % model, str(player.global_position))

func _run() -> void:
	root.size = Vector2i(1280, 720)
	Travel.destination = ""
	Travel.carried = {}
	await load_district()
	fleet = district.fleet
	var land := 0
	for model: String in VehicleCatalog.MODELS:
		var car := find(model)
		if car:
			land += 1
	check(land >= 44, "every model that can be driven is in the district", str(land))
	# Every road vehicle: stands on its wheels, is boarded, pulls away, steers, stops.
	for model: String in VehicleCatalog.MODELS:
		if VehicleCatalog.folder(model) != "land":
			continue
		var car := await board(model)
		if not player.is_driving:
			continue
		# Out on to the open road to try it.
		car.global_position = Vector3(-300.0, 3.3, 82.0)
		car.global_basis = Basis(Vector3.UP, -PI * 0.5)
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		await frames(60)
		var start := car.global_position
		check(car.global_basis.y.y > 0.95 and car.global_position.y < 4.2, "%s: stands level on the road" % model, str(car.global_position))
		await drive(-1.0, 0.0, 3.0)
		var went: float = car.global_position.x - start.x
		var speed := car.get_speed_kph()
		check(went > (3.0 if car.kind == "tracked" else (5.0 if car.kind in ["truck", "bus"] else 8.0)), "%s: pulls away" % model, "%.1f m, %.0f km/h" % [went, speed])
		var before := car.global_basis.get_euler().y
		await drive(-0.6, 0.7, 1.5)
		var turned := wrapf(car.global_basis.get_euler().y - before, -PI, PI)
		check(turned < -0.12, "%s: steers right" % model, "%.2f rad" % turned)
		check(car.global_basis.y.y > 0.85, "%s: stays upright in the turn" % model, "%.2f" % car.global_basis.y.y)
		still()
		touch(1, pad.centre_of("brake"), true)
		await frames(360)
		check(car.get_speed_kph() < 4.0, "%s: stops" % model, "%.0f km/h" % car.get_speed_kph())
		touch(1, pad.centre_of("brake"), false)
		await frames(3)
		await leave(model)
		car.global_position = Vector3(-300.0 + 40.0, 3.3, -140.0)
		car.freeze = true
	# Boats.
	for model: String in fleet.BOATS:
		var boat := await board(model)
		if not player.is_driving:
			continue
		check(absf(boat.global_position.y - FleetBoat.WATER) < 0.7, "%s: floats" % model, str(boat.global_position.y))
		boat.global_position = Vector3(-60.0, FleetBoat.WATER, 300.0)
		await frames(90)
		var start := boat.global_position
		await drive(-1.0, 0.0, 5.0)
		check(boat.global_position.x - start.x > 5.0, "%s: makes way" % model, "%.1f m, %.0f km/h" % [boat.global_position.x - start.x, boat.get_speed_kph()])
		var before := boat.global_basis.get_euler().y
		await drive(-1.0, 0.8, 3.0)
		var turned := wrapf(boat.global_basis.get_euler().y - before, -PI, PI)
		check(turned < -0.15, "%s: answers the helm" % model, "%.2f rad at %.0f km/h" % [turned, boat.get_speed_kph()])
		check(boat.global_basis.y.y > 0.85 and absf(boat.global_position.y - FleetBoat.WATER) < 0.8, "%s: stays afloat and level" % model, str(boat.global_position))
		still()
		boat.global_position = Vector3(-60.0, FleetBoat.WATER, 300.0)
		player.exit_vehicle()
		check(player.is_driving, "%s: will not put him into open water" % model)
		player.is_driving = true
		boat.driver = null
		player.is_driving = false
		player.visual.visible = true
		player._collision.disabled = false
		boat.global_position = Vector3(-300.0 + fleet.BOATS.find(model) * 40.0, FleetBoat.WATER, 500.0)
		boat.freeze = true
	# Helicopters.
	for model: String in ["helicopter", "police_helicopter"]:
		var heli := await board(model)
		if not player.is_driving:
			continue
		var ground := heli.global_position.y
		touch(1, pad.centre_of("rise"), true)
		await frames(420)
		touch(1, pad.centre_of("rise"), false)
		check(heli.global_position.y > ground + 8.0, "%s: climbs" % model, "%.1f m" % (heli.global_position.y - ground))
		await frames(180)
		var held := heli.global_position.y
		await frames(180)
		check(absf(heli.global_position.y - held) < 1.0, "%s: hovers" % model, "%.2f m" % (heli.global_position.y - held))
		var start := heli.global_position
		await drive(-1.0, 0.0, 4.0)
		check(heli.global_position.x - start.x > 10.0, "%s: flies forward" % model, str(heli.global_position - start))
		var before := heli.global_basis.get_euler().y
		await drive(0.0, 0.8, 1.5)
		check(wrapf(heli.global_basis.get_euler().y - before, -PI, PI) < -0.4, "%s: turns" % model)
		still()
		await frames(300)
		heli.global_position = Vector3(-200.0, 8.0, 205.0)
		heli.linear_velocity = Vector3.ZERO
		touch(1, pad.centre_of("sink"), true)
		var waited := 0
		while heli.global_position.y > 3.5 and waited < 600:
			await frames(1)
			waited += 1
		await frames(60)
		touch(1, pad.centre_of("sink"), false)
		check(heli.global_position.y < 3.5 and heli.global_basis.y.y > 0.97, "%s: lands level" % model, str(heli.global_position))
		check(heli.condition > 90.0, "%s: a gentle landing does no harm" % model, str(heli.condition))
		await frames(240)
		await leave(model)
		heli.global_position.x = -150.0
		heli.freeze = true
	# Aeroplanes: along the runway, up, round, and level.
	for model: String in ["training_plane", "propeller_plane", "private_jet"]:
		var plane := await board(model)
		if not player.is_driving:
			continue
		plane.global_position = Vector3(-295.0, 3.35, 221.0)
		plane.global_basis = Basis(Vector3.UP, -PI * 0.5)
		plane.linear_velocity = Vector3.ZERO
		await frames(60)
		touch(1, pad.centre_of("rise"), true)
		var waited := 0
		while plane.get_speed_kph() < 130.0 and waited < 900:
			await frames(1)
			waited += 1
		check(plane.get_speed_kph() >= 130.0 and plane.global_position.x < 100.0, "%s: gathers speed within the runway" % model, "%.0f km/h at x %.0f" % [plane.get_speed_kph(), plane.global_position.x])
		stick(0, Vector2(0, 0.8))
		await frames(150)
		still()
		check(plane.global_position.y > 8.0, "%s: takes off" % model, str(plane.global_position))
		await frames(120)
		var before := plane.global_basis.get_euler().y
		await drive(0.1, 0.5, 2.0)
		still()
		await frames(60)
		check(absf(wrapf(plane.global_basis.get_euler().y - before, -PI, PI)) > 0.08, "%s: banks and turns" % model, str(wrapf(plane.global_basis.get_euler().y - before, -PI, PI)))
		check(plane.global_basis.y.y > 0.6, "%s: comes back towards level" % model, str(plane.global_basis.y.y))
		# Power off and nose up: it must stall, and recover when let go.
		plane.global_position.y += 120.0
		plane.global_basis = Basis(Vector3.UP, plane.global_basis.get_euler().y)
		plane.linear_velocity = -plane.global_basis.z * 40.0
		plane.angular_velocity = Vector3.ZERO
		touch(1, pad.centre_of("rise"), false)
		touch(1, pad.centre_of("sink"), true)
		var stalled := false
		stick(0, Vector2(0, 1.0))
		for i in 600:
			await frames(1)
			stalled = stalled or plane.stalled
		check(stalled, "%s: stalls when held nose up without power" % model)
		still()
		touch(1, pad.centre_of("sink"), false)
		touch(1, pad.centre_of("rise"), true)
		await frames(360)
		check(not plane.stalled, "%s: recovers" % model, str(plane.angle_of_attack()))
		touch(1, pad.centre_of("rise"), false)
		plane.driver = null
		player.is_driving = false
		player.visual.visible = true
		player._collision.disabled = false
		plane.global_position = Vector3(-150.0, 3.3, 200.0)
		plane.linear_velocity = Vector3.ZERO
		plane.freeze = true
	# Damage follows where and how hard it is hit.
	var car := find("sedan")
	car.global_position = Vector3(-200.0, 3.3, 35.0)
	car.global_basis = Basis(Vector3.UP, -PI * 0.5)
	car.freeze = false
	await place(Vector3(-196.0, 3.25, 41.0))
	car.condition = 100.0
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1, 3, 8)
	wall.add_child(shape)
	wall.position = Vector3(-188.0, 4.6, 35.0)
	district.add_child(wall)
	await frames(30)
	car.linear_velocity = Vector3(3.0, 0, 0)
	await frames(240)
	check(car.condition >= 99.0, "a nudge does no damage", str(car.condition))
	car.global_position = Vector3(-215.0, 3.3, 35.0)
	await frames(10)
	car.linear_velocity = Vector3(22.0, 0, 0)
	await frames(120)
	check(car.condition < 75.0, "a crash does", str(car.condition))
	print("  broke ", car.damage.broken, " at ", car.to_local(car.last_impact_point), " ", car.last_impact_intensity)
	check(car.damage.engine < 1.0, "a blow to the front hurts the engine", str(car.damage.engine))
	check(car.damage.broken.size() > 0 or car.parts.Bumper_F.rotation.z != 0.0, "something gives", str(car.damage.broken))
	print("  rear ", car.parts.Glass_B.visible, car.parts.Glass_B.material_override, car.damage._hits)
	check(car.parts.Glass_B.visible and car.parts.Glass_B.material_override == null, "the rear window, far from the blow, is whole")
	car.crash(Vector3(-0.9, 1.1, 0.7), 7.0)
	var glass: MeshInstance3D = car.parts.Glass_BL
	check(glass.material_override != null and glass.visible, "a knock by a window cracks it")
	car.crash(Vector3(-0.9, 1.1, 0.7), 9.0)
	check(not glass.visible, "another breaks it")
	for i in 6:
		car.crash(Vector3(0, 0.5, -2.2), 14.0)
	check("Bumper_F" in car.damage.broken, "the bumper comes off")
	check(car.condition <= 0.0 and car.get_engine_status() in ["DISABLED", "OPTIMAL"], "enough of it wrecks the car", str(car.condition))
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
