extends "res://tests/test_waterfront.gd"
## Mission 1 (raiders and a hostage, the shut road, the stars) and mission 2
## (the waterfront with its police).
##   godot --headless --fixed-fps 60 --path . -s tests/test_missions.gd

func load_alimosho() -> void:
	change_scene_to_file(Travel.HOME)
	await frames(30)
	game = current_scene
	player = game.player
	hud = game.hud
	pad = hud.controls
	pad.visible = true

func _run() -> void:
	root.size = Vector2i(1280, 720)
	Travel.destination = ""
	Travel.carried = {}
	Progress.forget()
	seed(11)
	# The rating.
	var best: Dictionary = Mission.rate(1, 200.0, 40, 22, 30, 0, false)
	check(best.stars == 5, "clean, quick and careful is five stars", str(best.stars))
	check(Mission.rate(1, 900.0, 100, 5, 300, 2, true).stars == 1, "scraping through is one")
	check(Mission.rate(1, 200.0, 40, 22, 30, 0, true).stars == 4, "hitting the hostage costs a star")
	await load_alimosho()
	var mission: Mission = game.mission
	var gate: DistrictGate = game.get_node("Waterfront_Gate")
	check(gate.locked, "the road to mission 2 is shut at first")
	check("HOSTILES 4" in mission.objective() and "HOSTAGE" in mission.objective(), "both things are asked for", mission.objective())
	var captive: Captive = mission.captive
	await frames(60)
	var shape := PhysicsShapeQueryParameters3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.3
	shape.shape.height = 1.4
	shape.transform.origin = captive.global_position + Vector3.UP * 0.85
	shape.collision_mask = Projectile.WORLD
	check(game.get_world_3d().direct_space_state.intersect_shape(shape).is_empty() and captive.is_on_floor(), "the hostage is in the open, on the ground", str(captive.global_position))
	var route := NavigationServer3D.map_get_path(game.get_world_3d().navigation_map, Vector3.ZERO, captive.global_position, true)
	check(route.size() > 1 and route[-1].distance_to(captive.global_position) < 1.5, "and can be walked to", str(route.size()))
	check(not captive.release(), "cannot be freed from across the street")
	for enemy in game.enemies:
		enemy.take_damage(9999, player.global_position)
	await frames(20)
	check(not mission.done and "HOSTILES" not in mission.objective(), "raiders down is only half", mission.objective())
	player.global_position = captive.global_position + Vector3(1.3, 0.05, 0.3)
	player.reset_fall()
	await frames(10)
	var pad: TouchControls = hud.controls
	pad.visible = true
	check(captive.in_reach() and pad.extra.has("rescue"), "a button appears by them")
	await press("rescue")
	await frames(10)
	check(captive.free_now and mission.done, "pressing it frees them and completes the mission")
	check(mission.stars == 5 and Progress.stars(1) == 5, "stars are given and kept", "%d %d" % [mission.stars, Progress.stars(1)])
	check(not gate.locked and gate.title == "LAGOS WATERFRONT", "and the road opens")
	var from: Vector3 = captive.global_position
	player.global_position = from + Vector3(0, 0.05, 12)
	player.reset_fall()
	await frames(240)
	check(captive.global_position.distance_to(player.global_position) < 6.0, "they follow him", "%.1f m" % captive.global_position.distance_to(player.global_position))

	Mission.calm = false
	change_scene_to_file(Travel.WATERFRONT)
	await frames(90)
	game = current_scene
	district = current_scene
	player = game.player
	hud = game.hud
	pad = hud.controls
	mission = district.mission
	check(mission != null and mission.number == 2, "mission 2 waits on the waterfront")
	check(district.enemies.size() >= 6 and district.officers.size() >= 2, "more raiders, and police", "%d raiders, %d officers" % [district.enemies.size(), district.officers.size()])
	player.max_health = 100000
	player.health = 100000
	var standing: Array = district.enemies.filter(func(e): return e.global_position.y > 2.9 and e.global_position.y < 3.6)
	check(standing.size() == district.enemies.size(), "they stand on the ground", str(district.enemies.map(func(e): return snappedf(e.global_position.y, 0.01))))
	var blue: PoliceOfficer = district.officers[0]
	var raider: RaiderAI = district.enemies[0]
	await place(raider.global_position + Vector3(-34, 0.05, 20))
	for i in district.officers.size():
		district.officers[i].global_position = raider.global_position + Vector3(-18, 0.05, i * 1.5 - 1.5)
	var health := 0
	for enemy in district.enemies:
		health += enemy.health
	var fought := false
	var raiders_shot := false
	for i in 900:
		await frames(1)
		fought = fought or district.officers.any(func(o): return o.shots_fired > 0)
		raiders_shot = raiders_shot or district.enemies.any(func(e): return e.shots_fired > 0)
	var after := 0
	for enemy in district.enemies:
		after += maxi(0, enemy.health)
	check(fought and after < health, "the police engage and wound them", "%d to %d" % [health, after])
	check(raiders_shot or district.enemies.any(func(e): return e.state != RaiderAI.State.PATROL), "and the raiders answer")
	for enemy in district.enemies:
		enemy.take_damage(9999, player.global_position)
	await frames(20)
	check(mission.done and Progress.done(2) and mission.stars >= 3, "clearing them completes mission 2", str(mission.stars))
	Progress.forget()
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
