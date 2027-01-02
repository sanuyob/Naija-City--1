extends "res://tests/test_waterfront.gd"
## Office workers riding up to their desks, the car horn, and raiders who come
## after the operator by climbing and by lift.
##   godot --headless --fixed-fps 60 --path . -s tests/test_lifts.gd

func _run() -> void:
	root.size = Vector2i(1280, 720)
	Travel.destination = ""
	Travel.carried = {}
	Mission.calm = true
	seed(5)
	await load_district()
	# The navigation map takes a moment to come in.
	await frames(90)
	var crowd: Crowd = district.crowd
	var office: Array = crowd.people.filter(func(p): return p.work != null)
	check(office.size() > 0, "office workers have somewhere to work", str(office.size()))
	var someone: Civilian = office[0]
	var work: OfficeDay = someone.work
	var record: Dictionary = work.record
	var desk: Vector3 = district.desk_for(record, work.level)
	check(desk != Vector3.INF, "a clear desk upstairs in " + record.name, str(desk))
	# Stand by the building so that its lift is really there.
	player.global_position = work.outside() + Vector3(5, 0.1, 3)
	player.reset_fall()
	player.max_health = 100000
	player.health = 100000
	district.stream(true)
	crowd.set_physics_process(false)
	someone.global_position = work.outside()
	someone.state = "go"
	work.start()
	var seen := {}
	var rode := false
	var step := 1.0 / 60.0
	for i in 60 * 60:
		await physics_frame
		someone.advance(step)
		seen[work.phase] = true
		var lift: Lift = district.lift_of(record.name)
		if work.ride != null and work.ride.aboard() and lift != null and lift.moving():
			rode = true
		if work.phase == "work":
			break
	check(work.phase == "work", "gets to the desk", "%s %s" % [work.phase, someone.global_position])
	check(rode, "by riding the lift car")
	check(someone.global_position.distance_to(desk) < 0.6 and absf(someone.global_position.y - record.floors[work.level]) < 0.6, "sits on the right floor", str(someone.global_position))
	someone.advance(step)
	check(someone.shown_clip == "sit" and someone.visible, "sitting and working")
	crowd.sound("gunshot", someone.global_position + Vector3(3, 0, 0))
	someone.advance(step)
	check(someone.state == "office" and someone.shown_clip == "cower", "gunfire puts them down by the desk, still upstairs")
	var used := {}
	for i in 60 * 140:
		await physics_frame
		someone.advance(step)
		used[someone.shown_clip] = true
		if work.phase == "":
			break
	check(used.has("phone") and used.has("talk"), "takes a call and has a word", str(used.keys()))
	check(work.phase == "" and someone.global_position.distance_to(work.outside()) < 3.0, "rides down and leaves", "%s %s" % [work.phase, someone.global_position])

	# The horn.
	var bystander: Civilian = crowd.people.filter(func(p): return p.work == null)[0]
	bystander.state = "do"
	bystander.global_position = Vector3(-40, 3.18, 41)
	var before := bystander.global_position
	crowd.horn(before + Vector3(-8, 0, 0), Vector3(1, 0, 0))
	check(bystander.global_position.distance_to(before) > 0.7, "someone in front of a hooting car gets out of the way", "%.1f m" % bystander.global_position.distance_to(before))
	before = bystander.global_position
	crowd.horn(before + Vector3(0, 0, -15), Vector3(1, 0, 0))
	check(bystander.global_position.distance_to(before) < 0.1, "someone off to the side only looks")
	var traffic: Traffic = crowd.traffic
	var car: Traffic.TrafficCar = traffic.cars[0]
	var forward := -car.global_basis.z
	traffic.horn(car.global_position - forward * 10.0, forward)
	check(car.hurry > 0.0, "a car ahead gets a move on")
	player.is_driving = true
	player.vehicle = district.car
	hud.controls.visible = true
	hud.sound_horn()
	await frames(2)
	check(hud.controls.is_shown("horn"), "there is a horn button at the wheel")
	player.is_driving = false
	crowd.set_physics_process(true)

	# A raider follows up by lift.
	var raider := RaiderAI.new()
	raider.character = "Bala"
	raider.position = Vector3(record.door.x, record.door.y + 0.1, record.door.z + 2.0)
	raider.cover_points = []
	district.add_child(raider)
	raider.target = player
	district.enemies.append(raider)
	var top := 3
	var shaft: AABB = record.lifts[0]
	var up := Vector3(shaft.position.x + shaft.size.x * 0.5, record.floors[top], shaft.end.z + 2.5)
	player.global_position = up + Vector3(0, 0.1, 0)
	player.reset_fall()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await frames(30)
	raider.alert_to(up)
	var took := false
	var highest := 0.0
	for i in 60 * 45:
		raider.last_known = up
		raider._lost_time = 0.0
		if raider.state == RaiderAI.State.PATROL or raider.state == RaiderAI.State.SEARCH:
			raider.alert_to(up)
		await physics_frame
		took = took or raider.riding_lift()
		highest = maxf(highest, raider.global_position.y)
		if took and not raider.riding_lift() and raider.global_position.y > up.y - 1.0:
			break
	check(took, "the raider takes the lift")
	check(highest > up.y - 1.0, "and comes out on the operator's floor", "%.1f of %.1f" % [highest, up.y])
	raider.queue_free()
	district.enemies.erase(raider)

	# And climbs a wall after him.
	var climber := RaiderAI.new()
	climber.character = "Tunde"
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 2.4, 2)
	wall.add_child(shape)
	wall.position = Vector3(-100, 3.18 + 1.2, 90)
	district.add_child(wall)
	climber.position = Vector3(-100, 3.25, 92.0)
	district.add_child(climber)
	climber.target = player
	district.enemies.append(climber)
	player.global_position = Vector3(-100, 5.7, 89.6)
	await frames(30)
	climber.rotation.y = 0.0
	climber.alert_to(player.global_position)
	var vaulted := false
	for i in 300:
		climber.last_known = player.global_position
		await physics_frame
		vaulted = vaulted or not climber._vault.is_empty()
		if vaulted and climber._vault.is_empty():
			break
	check(vaulted and climber.global_position.y > 5.2, "an ordinary raider climbs up after him", str(climber.global_position))

	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
